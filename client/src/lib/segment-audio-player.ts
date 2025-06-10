import type { AudioSlice } from "./audio-slicer";

export class SegmentAudioPlayer {
  private currentAudio: HTMLAudioElement | null = null;
  private isPlaying: boolean = false;

  async playSegment(audioSlice: AudioSlice): Promise<void> {
    // Stop any currently playing audio
    this.stop();

    return new Promise((resolve, reject) => {
      try {
        const audioUrl = URL.createObjectURL(audioSlice.blob);
        this.currentAudio = new Audio(audioUrl);
        
        this.currentAudio.onended = () => {
          this.cleanup();
          resolve();
        };

        this.currentAudio.onerror = (error) => {
          this.cleanup();
          reject(error);
        };

        this.currentAudio.oncanplaythrough = () => {
          if (this.currentAudio) {
            this.isPlaying = true;
            this.currentAudio.play().catch(reject);
          }
        };

        this.currentAudio.load();
      } catch (error) {
        reject(error);
      }
    });
  }

  stop(): void {
    if (this.currentAudio) {
      this.currentAudio.pause();
      this.currentAudio.currentTime = 0;
      this.cleanup();
    }
  }

  private cleanup(): void {
    if (this.currentAudio) {
      URL.revokeObjectURL(this.currentAudio.src);
      this.currentAudio = null;
    }
    this.isPlaying = false;
  }

  getIsPlaying(): boolean {
    return this.isPlaying;
  }

  dispose(): void {
    this.stop();
  }
}

export const createSegmentAudioPlayer = () => new SegmentAudioPlayer();