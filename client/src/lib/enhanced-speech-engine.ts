/**
 * Enhanced Speech Engine for 6x Speed Playback
 * Implements advanced speed control for text-to-speech
 */

export interface SpeedPreset {
  name: string;
  value: number;
  description: string;
}

export class EnhancedSpeechEngine {
  private currentSpeed: number = 1.0;
  private maxSpeed: number = 6.0;
  private minSpeed: number = 0.5;
  private currentUtterance: SpeechSynthesisUtterance | null = null;
  private pitchPreservation: boolean = true;
  private isPlaying: boolean = false;

  constructor() {
    // Initialize speech synthesis
  }

  public setSpeed(speed: number): void {
    if (speed < this.minSpeed || speed > this.maxSpeed) {
      throw new Error(`Speed must be between ${this.minSpeed}x and ${this.maxSpeed}x`);
    }
    
    this.currentSpeed = speed;
    
    // If currently speaking, update the utterance
    if (this.currentUtterance && this.isPlaying) {
      this.currentUtterance.rate = this.calculateEffectiveRate(speed);
      if (this.pitchPreservation) {
        this.currentUtterance.pitch = this.calculateOptimalPitch(speed);
      }
    }
  }

  public async speak(text: string, voice?: SpeechSynthesisVoice): Promise<void> {
    // Stop any current speech
    this.stop();
    
    const utterance = new SpeechSynthesisUtterance(text);
    
    if (voice) {
      utterance.voice = voice;
    }
    
    // Configure utterance for high-speed playback
    utterance.rate = this.calculateEffectiveRate(this.currentSpeed);
    utterance.volume = 1.0;
    
    if (this.pitchPreservation) {
      utterance.pitch = this.calculateOptimalPitch(this.currentSpeed);
    }
    
    this.currentUtterance = utterance;
    
    return new Promise((resolve, reject) => {
      utterance.onstart = () => {
        this.isPlaying = true;
      };
      
      utterance.onend = () => {
        this.isPlaying = false;
        this.currentUtterance = null;
        resolve();
      };
      
      utterance.onerror = (error) => {
        this.isPlaying = false;
        this.currentUtterance = null;
        reject(error);
      };
      
      speechSynthesis.speak(utterance);
    });
  }

  private calculateEffectiveRate(speed: number): number {
    // Browser speech synthesis typically supports up to 10, but quality degrades
    // We use a logarithmic scaling to maintain quality at high speeds
    if (speed <= 2.0) {
      return speed;
    } else if (speed <= 4.0) {
      // Gradual increase for mid-range speeds
      return 2.0 + (speed - 2.0) * 1.5; // Maps 2-4x to 2-5 browser rate
    } else {
      // Maximum browser rate for ultra-high speeds
      return Math.min(10, 5 + (speed - 4.0) * 2.5); // Maps 4-6x to 5-10 browser rate
    }
  }

  private calculateOptimalPitch(speed: number): number {
    // Slightly increase pitch to maintain clarity at high speeds
    if (speed > 4.0) {
      return 1.2;
    } else if (speed > 3.0) {
      return 1.15;
    } else if (speed > 2.0) {
      return 1.1;
    }
    return 1.0;
  }

  public getSpeedPresets(): SpeedPreset[] {
    return [
      { name: 'Very Slow', value: 0.5, description: '0.5x speed - Very slow for learning' },
      { name: 'Slow', value: 0.75, description: '0.75x speed - Slow and clear' },
      { name: 'Normal', value: 1.0, description: '1x speed - Natural pace' },
      { name: 'Fast', value: 1.5, description: '1.5x speed - Slightly faster' },
      { name: 'Faster', value: 2.0, description: '2x speed - Double pace' },
      { name: 'Very Fast', value: 3.0, description: '3x speed - Rapid reading' },
      { name: 'Ultra Fast', value: 4.0, description: '4x speed - Expert level' },
      { name: 'Speed Reader', value: 5.0, description: '5x speed - Speed reading' },
      { name: 'Maximum', value: 6.0, description: '6x speed - Maximum velocity' }
    ];
  }

  public getCurrentSpeed(): number {
    return this.currentSpeed;
  }

  public stop(): void {
    if (this.isPlaying) {
      speechSynthesis.cancel();
      this.isPlaying = false;
      this.currentUtterance = null;
    }
  }

  public pause(): void {
    if (this.isPlaying) {
      speechSynthesis.pause();
    }
  }

  public resume(): void {
    if (speechSynthesis.paused) {
      speechSynthesis.resume();
    }
  }

  public isPaused(): boolean {
    return speechSynthesis.paused;
  }

  public isCurrentlyPlaying(): boolean {
    return this.isPlaying;
  }

  public setPitchPreservation(enabled: boolean): void {
    this.pitchPreservation = enabled;
  }

  public getPitchPreservation(): boolean {
    return this.pitchPreservation;
  }

  // Utility methods for keyboard shortcuts
  public increaseSpeed(increment: number = 0.25): number {
    const newSpeed = Math.min(this.currentSpeed + increment, this.maxSpeed);
    this.setSpeed(newSpeed);
    return newSpeed;
  }

  public decreaseSpeed(decrement: number = 0.25): number {
    const newSpeed = Math.max(this.currentSpeed - decrement, this.minSpeed);
    this.setSpeed(newSpeed);
    return newSpeed;
  }

  public resetSpeed(): void {
    this.setSpeed(1.0);
  }
}