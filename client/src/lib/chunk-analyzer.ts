/**
 * Dynamic Chunk Analyzer
 * Provides retroactive analysis and re-chunking of audio segments
 * based on user-defined sensitivity levels
 */

import type { LiveAudioSegment } from "@/hooks/use-audio-recorder";
import type { AudioSegment } from "@shared/schema";
import { MLPhraseBoundaryPredictor, type AcousticFeatures, type PhrasePredicition } from "@/lib/ml-phrase-predictor";

export interface ChunkingSensitivity {
  level: number; // 0-100
  name: string;
  description: string;
  thresholds: {
    pauseMs: number;
    confidenceMin: number;
    mlBoundaryThreshold: number;
    mlSemanticThreshold: number;
    energyChangeThreshold: number;
    pitchChangeThreshold: number;
    maxSegmentDuration: number;
  };
}

export const SENSITIVITY_PRESETS: ChunkingSensitivity[] = [
  {
    level: 10,
    name: "Very Low",
    description: "Minimal chunking - only on long pauses",
    thresholds: {
      pauseMs: 1500,
      confidenceMin: 80,
      mlBoundaryThreshold: 0.9,
      mlSemanticThreshold: 0.8,
      energyChangeThreshold: 40,
      pitchChangeThreshold: 50,
      maxSegmentDuration: 15000
    }
  },
  {
    level: 25,
    name: "Low",
    description: "Conservative chunking - clear boundaries only",
    thresholds: {
      pauseMs: 1000,
      confidenceMin: 70,
      mlBoundaryThreshold: 0.8,
      mlSemanticThreshold: 0.7,
      energyChangeThreshold: 30,
      pitchChangeThreshold: 40,
      maxSegmentDuration: 12000
    }
  },
  {
    level: 50,
    name: "Medium",
    description: "Balanced chunking - natural speech patterns",
    thresholds: {
      pauseMs: 500,
      confidenceMin: 60,
      mlBoundaryThreshold: 0.7,
      mlSemanticThreshold: 0.6,
      energyChangeThreshold: 20,
      pitchChangeThreshold: 30,
      maxSegmentDuration: 8000
    }
  },
  {
    level: 75,
    name: "High",
    description: "Detailed chunking - frequent boundaries",
    thresholds: {
      pauseMs: 300,
      confidenceMin: 50,
      mlBoundaryThreshold: 0.6,
      mlSemanticThreshold: 0.5,
      energyChangeThreshold: 15,
      pitchChangeThreshold: 20,
      maxSegmentDuration: 5000
    }
  },
  {
    level: 90,
    name: "Very High",
    description: "Maximum chunking - every subtle change",
    thresholds: {
      pauseMs: 200,
      confidenceMin: 40,
      mlBoundaryThreshold: 0.5,
      mlSemanticThreshold: 0.4,
      energyChangeThreshold: 10,
      pitchChangeThreshold: 15,
      maxSegmentDuration: 3000
    }
  }
];

export class ChunkAnalyzer {
  private mlPredictor: MLPhraseBoundaryPredictor;
  
  constructor() {
    this.mlPredictor = new MLPhraseBoundaryPredictor();
  }
  
  /**
   * Get sensitivity configuration for a given level
   */
  getSensitivityConfig(level: number): ChunkingSensitivity {
    // Find closest preset or interpolate
    const closest = SENSITIVITY_PRESETS.reduce((prev, curr) => 
      Math.abs(curr.level - level) < Math.abs(prev.level - level) ? curr : prev
    );
    
    if (Math.abs(closest.level - level) <= 5) {
      return closest;
    }
    
    // Interpolate between presets
    const lower = SENSITIVITY_PRESETS.filter(p => p.level <= level).pop();
    const upper = SENSITIVITY_PRESETS.find(p => p.level > level);
    
    if (!lower || !upper) return closest;
    
    const ratio = (level - lower.level) / (upper.level - lower.level);
    
    return {
      level,
      name: `Custom (${level})`,
      description: "Custom sensitivity level",
      thresholds: {
        pauseMs: Math.round(lower.thresholds.pauseMs + ratio * (upper.thresholds.pauseMs - lower.thresholds.pauseMs)),
        confidenceMin: Math.round(lower.thresholds.confidenceMin + ratio * (upper.thresholds.confidenceMin - lower.thresholds.confidenceMin)),
        mlBoundaryThreshold: lower.thresholds.mlBoundaryThreshold + ratio * (upper.thresholds.mlBoundaryThreshold - lower.thresholds.mlBoundaryThreshold),
        mlSemanticThreshold: lower.thresholds.mlSemanticThreshold + ratio * (upper.thresholds.mlSemanticThreshold - lower.thresholds.mlSemanticThreshold),
        energyChangeThreshold: Math.round(lower.thresholds.energyChangeThreshold + ratio * (upper.thresholds.energyChangeThreshold - lower.thresholds.energyChangeThreshold)),
        pitchChangeThreshold: Math.round(lower.thresholds.pitchChangeThreshold + ratio * (upper.thresholds.pitchChangeThreshold - lower.thresholds.pitchChangeThreshold)),
        maxSegmentDuration: Math.round(lower.thresholds.maxSegmentDuration + ratio * (upper.thresholds.maxSegmentDuration - lower.thresholds.maxSegmentDuration))
      }
    };
  }
  
  /**
   * Retroactively reanalyze audio segments with new sensitivity
   */
  reanalyzeSegments(
    segments: AudioSegment[],
    sensitivityLevel: number,
    originalAudioData?: {
      totalDuration: number;
      averageLevel: number;
      toneData?: any[];
    }
  ): AudioSegment[] {
    const config = this.getSensitivityConfig(sensitivityLevel);
    
    if (segments.length === 0) return segments;
    
    // Sort segments by start time
    const sortedSegments = [...segments].sort((a, b) => a.startTime - b.startTime);
    
    // Determine if we need to merge or split
    const shouldMerge = sensitivityLevel < 40;
    const shouldSplit = sensitivityLevel > 60;
    
    if (shouldMerge) {
      return this.mergeSegments(sortedSegments, config);
    } else if (shouldSplit) {
      return this.splitSegments(sortedSegments, config);
    }
    
    // Medium sensitivity - refilter existing segments
    return this.refilterSegments(sortedSegments, config);
  }
  
  /**
   * Merge segments based on lower sensitivity
   */
  private mergeSegments(segments: AudioSegment[], config: ChunkingSensitivity): AudioSegment[] {
    const merged: AudioSegment[] = [];
    let currentMerge: AudioSegment | null = null;
    
    for (const segment of segments) {
      if (!currentMerge) {
        currentMerge = { ...segment };
        continue;
      }
      
      const timeDiff = segment.startTime - currentMerge.endTime;
      const shouldMerge = 
        timeDiff < config.thresholds.pauseMs ||
        segment.confidence < config.thresholds.confidenceMin ||
        (currentMerge.endTime - currentMerge.startTime) < config.thresholds.maxSegmentDuration / 2;
      
      if (shouldMerge) {
        // Merge segments
        currentMerge.text += " " + segment.text;
        currentMerge.endTime = segment.endTime;
        currentMerge.confidence = Math.round((currentMerge.confidence + segment.confidence) / 2);
      } else {
        merged.push(currentMerge);
        currentMerge = { ...segment };
      }
    }
    
    if (currentMerge) {
      merged.push(currentMerge);
    }
    
    return merged;
  }
  
  /**
   * Split segments based on higher sensitivity
   */
  private splitSegments(segments: AudioSegment[], config: ChunkingSensitivity): AudioSegment[] {
    const split: AudioSegment[] = [];
    
    for (const segment of segments) {
      const duration = segment.endTime - segment.startTime;
      
      // Split long segments
      if (duration > config.thresholds.maxSegmentDuration) {
        const words = segment.text.split(' ');
        const wordsPerChunk = Math.max(1, Math.floor(words.length * config.thresholds.maxSegmentDuration / duration));
        
        for (let i = 0; i < words.length; i += wordsPerChunk) {
          const chunkWords = words.slice(i, i + wordsPerChunk);
          const chunkStart = segment.startTime + (i / words.length) * duration;
          const chunkEnd = segment.startTime + ((i + wordsPerChunk) / words.length) * duration;
          
          split.push({
            id: parseInt(segment.id.toString()) + i + 1,
            messageId: segment.messageId,
            text: chunkWords.join(' '),
            startTime: Math.round(chunkStart),
            endTime: Math.round(chunkEnd),
            confidence: segment.confidence - (chunkWords.length > 4 ? 0 : 10), // Slight confidence reduction for very short chunks
            order: segment.order || 0
          });
        }
      } else {
        // Check for natural split points in longer text
        const sentences = segment.text.split(/[.!?]+/).filter(s => s.trim());
        
        if (sentences.length > 1 && config.thresholds.mlSemanticThreshold < 0.6) {
          const timePerSentence = duration / sentences.length;
          
          sentences.forEach((sentence, idx) => {
            if (sentence.trim()) {
              split.push({
                id: parseInt(segment.id.toString()) + idx + 100,
                messageId: segment.messageId,
                text: sentence.trim(),
                startTime: Math.round(segment.startTime + idx * timePerSentence),
                endTime: Math.round(segment.startTime + (idx + 1) * timePerSentence),
                confidence: Math.max(40, segment.confidence - 5), // Slight reduction for split segments
                order: segment.order || 0
              });
            }
          });
        } else {
          split.push(segment);
        }
      }
    }
    
    return split;
  }
  
  /**
   * Refilter segments based on confidence and ML thresholds
   */
  private refilterSegments(segments: AudioSegment[], config: ChunkingSensitivity): AudioSegment[] {
    return segments.filter(segment => {
      // Filter out segments that don't meet confidence threshold
      if (segment.confidence < config.thresholds.confidenceMin) {
        return false;
      }
      
      // Filter out very short segments unless high sensitivity
      const duration = segment.endTime - segment.startTime;
      if (duration < 500 && config.level < 70) {
        return false;
      }
      
      return true;
    }).map(segment => ({
      ...segment,
      // Adjust confidence based on sensitivity
      confidence: Math.min(95, segment.confidence + (config.level > 50 ? -5 : +5))
    }));
  }
  
  /**
   * Apply real-time sensitivity to live segments
   */
  applyLiveSensitivity(
    segments: LiveAudioSegment[],
    sensitivityLevel: number
  ): LiveAudioSegment[] {
    const config = this.getSensitivityConfig(sensitivityLevel);
    
    return segments.filter(segment => {
      // Apply sensitivity-based filtering
      if (segment.estimatedConfidence < config.thresholds.confidenceMin) {
        return false;
      }
      
      if (segment.mlPrediction) {
        const { boundaryProbability, semanticImportance } = segment.mlPrediction;
        
        if (boundaryProbability < config.thresholds.mlBoundaryThreshold &&
            semanticImportance < config.thresholds.mlSemanticThreshold) {
          return false;
        }
      }
      
      return true;
    });
  }
  
  /**
   * Get optimal thresholds for current sensitivity level
   */
  getThresholdsForSensitivity(level: number) {
    return this.getSensitivityConfig(level).thresholds;
  }
}