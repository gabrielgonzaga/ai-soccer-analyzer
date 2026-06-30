import { Test, TestingModule } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import * as request from 'supertest';
import { AppModule } from '../src/app.module';
import { PrismaService } from '../src/prisma.service';
import { execSync } from 'child_process';
import * as path from 'path';

describe('Match API (Integration)', () => {
  let app: INestApplication;
  let prisma: PrismaService;

  beforeAll(async () => {
    // Synchronize Prisma schema with local SQLite file database before tests
    try {
      const cwd = path.resolve(__dirname, '..');
      execSync('npx prisma db push --accept-data-loss --skip-generate', { cwd, stdio: 'inherit' });
    } catch (err) {
      console.error('Failed to sync Prisma DB schema:', (err as any).message);
    }

    const moduleFixture: TestingModule = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    app = moduleFixture.createNestApplication();
    app.useGlobalPipes(new ValidationPipe({ transform: true }));
    await app.init();

    prisma = moduleFixture.get<PrismaService>(PrismaService);
  });

  afterAll(async () => {
    if (prisma) {
      await prisma.matchSection.deleteMany({});
      await prisma.match.deleteMany({});
      await prisma.$disconnect();
    }
    await app.close();
  });

  beforeEach(async () => {
    await prisma.matchSection.deleteMany({});
    await prisma.match.deleteMany({});
  });

  describe('GET /matches/upload-url', () => {
    it('should create a match record and return a signed upload URL', async () => {
      const response = await request(app.getHttpServer())
        .get('/matches/upload-url')
        .query({ filename: 'liverpool_vs_city.mp4' })
        .expect(200);

      expect(response.body).toHaveProperty('matchId');
      expect(response.body).toHaveProperty('uploadUrl');
      expect(response.body.uploadUrl).toContain('liverpool_vs_city.mp4');

      // Verify DB record
      const match = await prisma.match.findUnique({
        where: { id: response.body.matchId },
      });
      expect(match).toBeDefined();
      expect(match?.status).toBe('PENDING_UPLOAD');
    });

    it('should return 400 Bad Request if filename query parameter is missing', async () => {
      await request(app.getHttpServer())
        .get('/matches/upload-url')
        .expect(400);
    });
  });

  describe('POST /matches/:id/sections', () => {
    let matchId: string;

    beforeEach(async () => {
      const match = await prisma.match.create({
        data: {
          status: 'PENDING_UPLOAD',
          videoGcsPath: 'gs://soccer-cv-videos/matches/test/game.mp4',
        },
      });
      matchId = match.id;
    });

    it('should successfully create sections when payload is sequential and non-overlapping', async () => {
      const payload = {
        sections: [
          {
            sectionIndex: 0,
            name: 'First Half',
            startTimeMs: 0,
            endTimeMs: 2700000,
          },
          {
            sectionIndex: 1,
            name: 'Second Half',
            startTimeMs: 3600000,
            endTimeMs: 6300000,
          },
        ],
      };

      const response = await request(app.getHttpServer())
        .post(`/matches/${matchId}/sections`)
        .send(payload)
        .expect(201); // Custom NestJS Post response defaults to 201 Created

      expect(response.body).toHaveProperty('match');
      expect(response.body.match.status).toBe('PENDING');
      expect(response.body.sections).toHaveLength(2);

      const sectionsInDb = await prisma.matchSection.findMany({
        where: { matchId },
        orderBy: { sectionIndex: 'asc' },
      });
      expect(sectionsInDb).toHaveLength(2);
      expect(sectionsInDb[0].name).toBe('First Half');
      expect(sectionsInDb[1].name).toBe('Second Half');
    });

    it('should return 400 Bad Request if a section has startTimeMs greater than or equal to endTimeMs', async () => {
      const payload = {
        sections: [
          {
            sectionIndex: 0,
            name: 'Invalid Section',
            startTimeMs: 5000,
            endTimeMs: 3000,
          },
        ],
      };

      const response = await request(app.getHttpServer())
        .post(`/matches/${matchId}/sections`)
        .send(payload)
        .expect(400);

      expect(response.body.message).toContain('start_time_ms');
      expect(response.body.message).toContain('must be strictly less than end_time_ms');
    });

    it('should return 400 Bad Request if sections overlap', async () => {
      const payload = {
        sections: [
          {
            sectionIndex: 0,
            name: 'First Half',
            startTimeMs: 0,
            endTimeMs: 2700000,
          },
          {
            sectionIndex: 1,
            name: 'Second Half',
            startTimeMs: 2500000,
            endTimeMs: 5200000,
          },
        ],
      };

      const response = await request(app.getHttpServer())
        .post(`/matches/${matchId}/sections`)
        .send(payload)
        .expect(400);

      expect(response.body.message).toContain('overlapping sections detected');
    });

    it('should return 400 Bad Request if section indices are not sequential', async () => {
      const payload = {
        sections: [
          {
            sectionIndex: 0,
            name: 'First Half',
            startTimeMs: 0,
            endTimeMs: 2700000,
          },
          {
            sectionIndex: 2,
            name: 'Second Half',
            startTimeMs: 3000000,
            endTimeMs: 5700000,
          },
        ],
      };

      const response = await request(app.getHttpServer())
        .post(`/matches/${matchId}/sections`)
        .send(payload)
        .expect(400);

      expect(response.body.message).toContain('sections are not sequential');
    });

    it('should return 404 Not Found if match id does not exist', async () => {
      const payload = {
        sections: [
          {
            sectionIndex: 0,
            name: 'First Half',
            startTimeMs: 0,
            endTimeMs: 2700000,
          },
        ],
      };

      const nonExistentId = '00000000-0000-0000-0000-000000000000';
      await request(app.getHttpServer())
        .post(`/matches/${nonExistentId}/sections`)
        .send(payload)
        .expect(404);
    });
  });
});
