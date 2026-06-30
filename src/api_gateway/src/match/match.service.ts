import { Injectable, NotFoundException, InternalServerErrorException } from '@nestjs/common';
import { PrismaService } from '../prisma.service';
import { Storage } from '@google-cloud/storage';
import { CloudTasksClient } from '@google-cloud/tasks';

export interface SectionInput {
  sectionIndex: number;
  name: string;
  startTimeMs: number;
  endTimeMs: number;
}

@Injectable()
export class MatchService {
  private storage: Storage | null = null;
  private tasksClient: CloudTasksClient | null = null;

  constructor(private readonly prisma: PrismaService) {
    // Gracefully initialize GCP SDKs, falling back to null if credentials or configuration are missing
    try {
      if (process.env.NODE_ENV !== 'test') {
        this.storage = new Storage();
        this.tasksClient = new CloudTasksClient();
      }
    } catch (err) {
      console.warn('GCP SDKs failed to initialize. Running in mock/offline mode.', (err as any).message);
    }
  }

  async createMatchAndGetUploadUrl(filename: string): Promise<{ matchId: string; uploadUrl: string }> {
    // 1. Write the new Match record with PENDING_UPLOAD status to the DB
    const match = await this.prisma.match.create({
      data: {
        status: 'PENDING_UPLOAD',
      },
    });

    const matchId = match.id;
    const bucketName = process.env.GCS_BUCKET_NAME || 'soccer-cv-videos';
    const videoGcsPath = `matches/${matchId}/${filename}`;

    // Update match with the prospective videoGcsPath
    await this.prisma.match.update({
      where: { id: matchId },
      data: { videoGcsPath: `gs://${bucketName}/${videoGcsPath}` },
    });

    // 2. Generate GCS Signed URL
    let uploadUrl = `https://storage.googleapis.com/mock-bucket/${videoGcsPath}?signed=true`;

    if (this.storage) {
      try {
        const [url] = await this.storage
          .bucket(bucketName)
          .file(videoGcsPath)
          .getSignedUrl({
            version: 'v4',
            action: 'write',
            expires: Date.now() + 15 * 60 * 1000, // 15 minutes
            contentType: 'video/mp4',
          });
        uploadUrl = url;
      } catch (err) {
        console.warn('Failed to generate real GCS Signed URL, using mock URL.', (err as any).message);
      }
    }

    return { matchId, uploadUrl };
  }

  async saveSections(matchId: string, sections: SectionInput[]): Promise<any> {
    // 1. Verify match exists in DB
    const matchExists = await this.prisma.match.findUnique({
      where: { id: matchId },
    });

    if (!matchExists) {
      throw new NotFoundException(`Match with ID "${matchId}" not found`);
    }

    // 2. Execute transactional DB queries
    const result = await this.prisma.$transaction(async (tx) => {
      // Update match status to PENDING
      const updatedMatch = await tx.match.update({
        where: { id: matchId },
        data: {
          status: 'PENDING',
        },
      });

      // Delete any pre-existing sections (idempotency support)
      await tx.matchSection.deleteMany({
        where: { matchId },
      });

      // Bulk create new sections
      const createdSections = await Promise.all(
        sections.map((section) =>
          tx.matchSection.create({
            data: {
              matchId,
              sectionIndex: section.sectionIndex,
              name: section.name,
              startTimeMs: section.startTimeMs,
              endTimeMs: section.endTimeMs,
            },
          })
        )
      );

      return { match: updatedMatch, sections: createdSections };
    });

    // 3. Dispatch processing job to Cloud Tasks
    await this.scheduleCloudTask(matchId, result.match.videoGcsPath || '', sections);

    return result;
  }

  private async scheduleCloudTask(matchId: string, videoGcsPath: string, sections: SectionInput[]): Promise<void> {
    const project = process.env.GCP_PROJECT || 'my-project';
    const location = process.env.GCP_LOCATION || 'us-central1';
    const queue = process.env.GCP_QUEUE || 'soccer-cv-queue';
    const workerUrl = process.env.CV_WORKER_URL || 'https://cv-worker-url/process';

    if (this.tasksClient) {
      try {
        const parent = this.tasksClient.queuePath(project, location, queue);
        const payload = {
          matchId,
          videoGcsPath,
          sections,
        };

        const task = {
          httpRequest: {
            httpMethod: 'POST' as const,
            url: workerUrl,
            headers: {
              'Content-Type': 'application/json',
            },
            body: Buffer.from(JSON.stringify(payload)).toString('base64'),
          },
        };

        await this.tasksClient.createTask({ parent, task });
        console.log(`Cloud Task successfully created for match ${matchId}`);
      } catch (err) {
        console.warn(`Failed to dispatch real Cloud Task for match ${matchId}: ${(err as any).message}. Simulating task dispatch.`);
      }
    } else {
      console.log(`[Mock Cloud Task] Dispatched job for match ${matchId} to ${workerUrl}`);
    }
  }
}
