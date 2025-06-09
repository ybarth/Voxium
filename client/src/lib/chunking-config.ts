/**
 * Chunking Configuration System
 * Provides multiple chunking modes: cadence, grammar, and custom
 */

import type { AudioSegment } from "@shared/schema";

export type ChunkingMode = 'cadence' | 'grammar' | 'custom';

export interface CadenceSettings {
  sensitivity: number; // 0-100, existing sensitivity system
  pauseThreshold: number; // milliseconds
  energyThreshold: number;
  pitchThreshold: number;
}

export interface GrammarSettings {
  level: 'clause' | 'sentence' | 'paragraph';
  strictness: number; // 0-100, how strictly to follow grammar rules
}

export interface CustomSettings {
  editingEnabled: boolean;
  baseSegments: AudioSegment[]; // Original cadence-based segments to work from
}

export interface ChunkingConfig {
  mode: ChunkingMode;
  cadence: CadenceSettings;
  grammar: GrammarSettings;
  custom: CustomSettings;
}

export const DEFAULT_CHUNKING_CONFIG: ChunkingConfig = {
  mode: 'cadence',
  cadence: {
    sensitivity: 50,
    pauseThreshold: 800,
    energyThreshold: 25,
    pitchThreshold: 30
  },
  grammar: {
    level: 'sentence',
    strictness: 70
  },
  custom: {
    editingEnabled: true,
    baseSegments: []
  }
};

export class ChunkingProcessor {
  constructor(private config: ChunkingConfig) {}

  updateConfig(newConfig: ChunkingConfig) {
    console.log('ChunkingProcessor: Updating config from', this.config.mode, 'to', newConfig.mode);
    this.config = newConfig;
  }

  processSegments(segments: AudioSegment[], originalText: string): AudioSegment[] {
    switch (this.config.mode) {
      case 'cadence':
        return this.processCadenceChunking(segments);
      case 'grammar':
        return this.processGrammarChunking(segments, originalText);
      case 'custom':
        return this.processCustomChunking(segments, originalText);
      default:
        return segments;
    }
  }

  private processCadenceChunking(segments: AudioSegment[]): AudioSegment[] {
    // Use existing cadence-based chunking logic
    const { sensitivity, pauseThreshold, energyThreshold, pitchThreshold } = this.config.cadence;
    
    return segments.filter(segment => {
      // Apply sensitivity-based filtering
      const confidenceThreshold = (100 - sensitivity) / 100;
      return segment.confidence >= confidenceThreshold;
    });
  }

  private processGrammarChunking(segments: AudioSegment[], originalText: string): AudioSegment[] {
    const { level, strictness } = this.config.grammar;
    
    // Split text based on grammar rules
    let boundaries: number[] = [];
    
    switch (level) {
      case 'clause':
        boundaries = this.findClauseBoundaries(originalText);
        break;
      case 'sentence':
        boundaries = this.findSentenceBoundaries(originalText);
        break;
      case 'paragraph':
        boundaries = this.findParagraphBoundaries(originalText);
        break;
    }
    
    return this.createSegmentsFromBoundaries(segments, originalText, boundaries);
  }

  private processCustomChunking(segments: AudioSegment[], originalText: string): AudioSegment[] {
    const { baseSegments } = this.config.custom;
    
    // If we have base segments from custom editing, use those
    if (baseSegments.length > 0) {
      console.log('Using stored base segments for custom mode:', baseSegments.length);
      return baseSegments;
    }
    
    // Otherwise, fall back to cadence-based processing as starting point
    console.log('No base segments, falling back to cadence processing for custom mode');
    const cadenceSegments = this.processCadenceChunking(segments);
    
    // Store these as base segments for custom editing
    this.config.custom.baseSegments = cadenceSegments;
    
    return cadenceSegments;
  }

  private findClauseBoundaries(text: string): number[] {
    // Find clause boundaries using punctuation and conjunctions
    const clauseMarkers = /[,;:]|\b(and|but|or|because|since|while|although|if|when|where|that|which)\b/gi;
    const boundaries: number[] = [0];
    let match;
    
    while ((match = clauseMarkers.exec(text)) !== null) {
      boundaries.push(match.index);
    }
    
    boundaries.push(text.length);
    return boundaries.sort((a, b) => a - b);
  }

  private findSentenceBoundaries(text: string): number[] {
    // Find sentence boundaries using punctuation
    const sentenceMarkers = /[.!?]+\s+/g;
    const boundaries: number[] = [0];
    let match;
    
    while ((match = sentenceMarkers.exec(text)) !== null) {
      boundaries.push(match.index + match[0].length);
    }
    
    boundaries.push(text.length);
    return boundaries.sort((a, b) => a - b);
  }

  private findParagraphBoundaries(text: string): number[] {
    // Find paragraph boundaries using double line breaks
    const paragraphMarkers = /\n\s*\n/g;
    const boundaries: number[] = [0];
    let match;
    
    while ((match = paragraphMarkers.exec(text)) !== null) {
      boundaries.push(match.index + match[0].length);
    }
    
    boundaries.push(text.length);
    return boundaries.sort((a, b) => a - b);
  }

  private createSegmentsFromBoundaries(
    originalSegments: AudioSegment[], 
    text: string, 
    boundaries: number[]
  ): AudioSegment[] {
    const newSegments: AudioSegment[] = [];
    
    for (let i = 0; i < boundaries.length - 1; i++) {
      const start = boundaries[i];
      const end = boundaries[i + 1];
      const chunkText = text.slice(start, end).trim();
      
      if (chunkText.length > 0) {
        newSegments.push({
          id: Math.floor(Date.now() + i + Math.random() * 1000),
          text: chunkText,
          confidence: 1.0,
          order: i,
          startTime: 0,
          endTime: 0,
          messageId: originalSegments[0]?.messageId || 0
        });
      }
    }
    
    return newSegments;
  }
}