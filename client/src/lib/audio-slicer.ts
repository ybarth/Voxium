import type { AudioSegment } from "@shared/schema";

export interface AudioSlice {
  id: string;
  blob: Blob;
  startTime: number;
  endTime: number;
  duration: number;
  segmentId: string;
}

export class AudioSlicer {
  private audioContext: AudioContext;
  private originalAudioBuffer: AudioBuffer | null = null;
  private audioSlices: Map<string, AudioSlice> = new Map();

  constructor() {
    this.audioContext = new (window.AudioContext || (window as any).webkitAudioContext)();
  }

  async loadAudioFromBlob(blob: Blob): Promise<void> {
    try {
      const arrayBuffer = await blob.arrayBuffer();
      this.originalAudioBuffer = await this.audioContext.decodeAudioData(arrayBuffer);
    } catch (error) {
      console.error('Failed to load audio:', error);
      throw error;
    }
  }

  async createSegmentSlices(segments: AudioSegment[]): Promise<Map<string, AudioSlice>> {
    if (!this.originalAudioBuffer) {
      throw new Error('No audio buffer loaded');
    }

    this.audioSlices.clear();

    for (const segment of segments) {
      try {
        const slice = await this.sliceAudio(segment);
        this.audioSlices.set(segment.id.toString(), slice);
      } catch (error) {
        console.error(`Failed to create slice for segment ${segment.id}:`, error);
      }
    }

    return this.audioSlices;
  }

  private async sliceAudio(segment: AudioSegment): Promise<AudioSlice> {
    if (!this.originalAudioBuffer) {
      throw new Error('No audio buffer loaded');
    }

    const sampleRate = this.originalAudioBuffer.sampleRate;
    const startSample = Math.floor(segment.startTime * sampleRate);
    const endSample = Math.floor(segment.endTime * sampleRate);
    const duration = segment.endTime - segment.startTime;
    
    // Ensure we don't exceed buffer bounds
    const clampedStartSample = Math.max(0, startSample);
    const clampedEndSample = Math.min(this.originalAudioBuffer.length, endSample);
    const sliceLength = clampedEndSample - clampedStartSample;

    // Create new audio buffer for this slice
    const sliceBuffer = this.audioContext.createBuffer(
      this.originalAudioBuffer.numberOfChannels,
      sliceLength,
      sampleRate
    );

    // Copy audio data for each channel
    for (let channel = 0; channel < this.originalAudioBuffer.numberOfChannels; channel++) {
      const originalChannelData = this.originalAudioBuffer.getChannelData(channel);
      const sliceChannelData = sliceBuffer.getChannelData(channel);
      
      for (let i = 0; i < sliceLength; i++) {
        sliceChannelData[i] = originalChannelData[clampedStartSample + i];
      }
    }

    // Convert buffer to blob
    const blob = await this.audioBufferToBlob(sliceBuffer);

    return {
      id: `slice-${segment.id}`,
      blob,
      startTime: segment.startTime,
      endTime: segment.endTime,
      duration,
      segmentId: segment.id.toString()
    };
  }

  private async audioBufferToBlob(buffer: AudioBuffer): Promise<Blob> {
    const numberOfChannels = buffer.numberOfChannels;
    const length = buffer.length;
    const sampleRate = buffer.sampleRate;

    // Create WAV file
    const arrayBuffer = new ArrayBuffer(44 + length * numberOfChannels * 2);
    const view = new DataView(arrayBuffer);

    // WAV header
    const writeString = (offset: number, string: string) => {
      for (let i = 0; i < string.length; i++) {
        view.setUint8(offset + i, string.charCodeAt(i));
      }
    };

    writeString(0, 'RIFF');
    view.setUint32(4, 36 + length * numberOfChannels * 2, true);
    writeString(8, 'WAVE');
    writeString(12, 'fmt ');
    view.setUint32(16, 16, true);
    view.setUint16(20, 1, true);
    view.setUint16(22, numberOfChannels, true);
    view.setUint32(24, sampleRate, true);
    view.setUint32(28, sampleRate * numberOfChannels * 2, true);
    view.setUint16(32, numberOfChannels * 2, true);
    view.setUint16(34, 16, true);
    writeString(36, 'data');
    view.setUint32(40, length * numberOfChannels * 2, true);

    // Convert float samples to 16-bit PCM
    let offset = 44;
    for (let i = 0; i < length; i++) {
      for (let channel = 0; channel < numberOfChannels; channel++) {
        const sample = Math.max(-1, Math.min(1, buffer.getChannelData(channel)[i]));
        view.setInt16(offset, sample * 0x7FFF, true);
        offset += 2;
      }
    }

    return new Blob([arrayBuffer], { type: 'audio/wav' });
  }

  getSlice(segmentId: string): AudioSlice | undefined {
    return this.audioSlices.get(segmentId.toString());
  }

  getAllSlices(): AudioSlice[] {
    return Array.from(this.audioSlices.values());
  }

  async updateSlicesForSegments(segments: AudioSegment[]): Promise<void> {
    await this.createSegmentSlices(segments);
  }

  dispose(): void {
    this.audioSlices.clear();
    if (this.audioContext.state !== 'closed') {
      this.audioContext.close();
    }
  }
}

export const createAudioSlicer = () => new AudioSlicer();