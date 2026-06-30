import { Module } from '@nestjs/common';
import { MatchModule } from './match/match.module';
import { PrismaService } from './prisma.service';

@Module({
  imports: [MatchModule],
  providers: [PrismaService],
})
export class AppModule {}
