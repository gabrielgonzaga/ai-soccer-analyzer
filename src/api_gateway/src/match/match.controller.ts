import { Controller, Post, Get, Body, Param, Query, HttpCode, HttpStatus, BadRequestException } from '@nestjs/common';
import { MatchService } from './match.service';
import { IsNotEmpty, IsNumber, IsString, IsArray, ValidateNested, IsBoolean, IsOptional } from 'class-validator';
import { Type } from 'class-transformer';

export class SectionDto {
  @IsNumber()
  sectionIndex: number;

  @IsString()
  @IsNotEmpty()
  name: string;

  @IsNumber()
  startTimeMs: number;

  @IsNumber()
  endTimeMs: number;

  @IsBoolean()
  @IsOptional()
  isOptional?: boolean;
}

export class CreateSectionsDto {
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => SectionDto)
  sections: SectionDto[];
}

@Controller('matches')
export class MatchController {
  constructor(private readonly matchService: MatchService) {}

  @Get('upload-url')
  async getUploadUrl(@Query('filename') filename: string) {
    if (!filename) {
      throw new BadRequestException('filename query parameter is required');
    }
    return this.matchService.createMatchAndGetUploadUrl(filename);
  }

  @Post(':id/sections')
  @HttpCode(HttpStatus.CREATED)
  async createSections(
    @Param('id') id: string,
    @Body() body: CreateSectionsDto,
  ) {
    const { sections } = body;

    if (!sections || !Array.isArray(sections) || sections.length === 0) {
      throw new BadRequestException('sections array is required and cannot be empty');
    }

    // 1. Assert each section has startTimeMs < endTimeMs
    for (const section of sections) {
      if (section.startTimeMs >= section.endTimeMs) {
        throw new BadRequestException(
          `Validation failed for section index ${section.sectionIndex}: start_time_ms (${section.startTimeMs}) must be strictly less than end_time_ms (${section.endTimeMs})`
        );
      }
    }

    // 2. Sort by sectionIndex to verify sequence and non-overlap
    const sortedSections = [...sections].sort((a, b) => a.sectionIndex - b.sectionIndex);

    // Verify sections are sequential and non-overlapping
    for (let i = 0; i < sortedSections.length; i++) {
      // Assert that sectionIndex is sequential (0, 1, 2, ...)
      if (sortedSections[i].sectionIndex !== i) {
        throw new BadRequestException(
          `Validation failed: sections are not sequential. Expected index ${i}, but got ${sortedSections[i].sectionIndex}`
        );
      }

      // Assert that sections do not overlap: start_time >= previous end_time
      if (i > 0) {
        const prevSection = sortedSections[i - 1];
        const currSection = sortedSections[i];
        if (currSection.startTimeMs < prevSection.endTimeMs) {
          throw new BadRequestException(
            `Validation failed: overlapping sections detected. Section ${currSection.sectionIndex} ("${currSection.name}") starts at ${currSection.startTimeMs}ms, which is before previous Section ${prevSection.sectionIndex} ("${prevSection.name}") ends at ${prevSection.endTimeMs}ms`
          );
        }
      }
    }

    // Save sections and trigger processing
    return this.matchService.saveSections(id, sortedSections);
  }
}
