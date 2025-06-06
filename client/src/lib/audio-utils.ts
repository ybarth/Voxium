/**
 * Get the current audio level from an AnalyserNode
 * Returns a value between 0 and 100
 */
export function getAudioLevel(analyser: AnalyserNode): number {
  const bufferLength = analyser.frequencyBinCount;
  const dataArray = new Uint8Array(bufferLength);
  analyser.getByteFrequencyData(dataArray);
  
  // Calculate RMS (Root Mean Square) for better level detection
  let sum = 0;
  for (let i = 0; i < bufferLength; i++) {
    sum += (dataArray[i] / 255) * (dataArray[i] / 255);
  }
  
  const rms = Math.sqrt(sum / bufferLength);
  return Math.min(100, rms * 200); // Scale to 0-100 range
}

/**
 * Convert audio blob to base64 for API transmission
 */
export function blobToBase64(blob: Blob): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      const result = reader.result as string;
      // Remove data URL prefix to get just the base64 data
      const base64 = result.split(',')[1];
      resolve(base64);
    };
    reader.onerror = reject;
    reader.readAsDataURL(blob);
  });
}

/**
 * Check if the browser supports audio recording
 */
export function isAudioRecordingSupported(): boolean {
  return !!(navigator.mediaDevices && navigator.mediaDevices.getUserMedia);
}

/**
 * Get supported audio MIME types for recording
 */
export function getSupportedMimeTypes(): string[] {
  const types = [
    'audio/webm;codecs=opus',
    'audio/webm',
    'audio/mp4',
    'audio/wav'
  ];
  
  return types.filter(type => MediaRecorder.isTypeSupported(type));
}

/**
 * Format duration in seconds to MM:SS format
 */
export function formatDuration(seconds: number): string {
  const mins = Math.floor(seconds / 60);
  const secs = seconds % 60;
  return `${mins}:${secs.toString().padStart(2, '0')}`;
}

/**
 * Calculate confidence color class based on confidence percentage
 */
export function getConfidenceColorClass(confidence: number): string {
  if (confidence >= 90) return 'bg-confidence-high';
  if (confidence >= 75) return 'bg-confidence-medium';
  return 'bg-confidence-low';
}

/**
 * Generate a segment width based on text length
 */
export function calculateSegmentWidth(text: string): number {
  const baseWidth = 24; // Minimum width in pixels
  const maxWidth = 120; // Maximum width in pixels
  const charWidth = 8; // Approximate pixels per character
  
  return Math.max(baseWidth, Math.min(maxWidth, text.length * charWidth));
}

/**
 * Advanced tone analysis for speech segmentation
 */
export interface ToneAnalysis {
  pitch: number;
  energy: number;
  spectralCentroid: number;
  isRising: boolean;
  isFalling: boolean;
  voiceActivity: number;
  spectralRolloff: number;
  zeroCrossingRate: number;
}

export function analyzeTone(analyser: AnalyserNode, sampleRate: number = 44100): ToneAnalysis {
  const bufferLength = analyser.frequencyBinCount;
  const freqData = new Uint8Array(bufferLength);
  const timeData = new Uint8Array(analyser.fftSize);
  
  analyser.getByteFrequencyData(freqData);
  analyser.getByteTimeDomainData(timeData);

  // Calculate spectral centroid (brightness indicator)
  let weightedSum = 0;
  let magnitudeSum = 0;
  for (let i = 0; i < bufferLength; i++) {
    const frequency = (i * sampleRate) / (2 * bufferLength);
    const magnitude = freqData[i];
    weightedSum += frequency * magnitude;
    magnitudeSum += magnitude;
  }
  const spectralCentroid = magnitudeSum > 0 ? weightedSum / magnitudeSum : 0;

  // Calculate energy in different frequency bands
  const lowEnd = Math.floor(bufferLength * 0.1); // ~0-2kHz
  const midEnd = Math.floor(bufferLength * 0.4); // ~2-8kHz
  const highEnd = Math.floor(bufferLength * 0.8); // ~8-16kHz

  let lowEnergy = 0, midEnergy = 0, highEnergy = 0;
  for (let i = 0; i < lowEnd; i++) lowEnergy += freqData[i];
  for (let i = lowEnd; i < midEnd; i++) midEnergy += freqData[i];
  for (let i = midEnd; i < highEnd; i++) highEnergy += freqData[i];

  // Fundamental frequency estimation (pitch)
  const pitch = estimatePitch(timeData, sampleRate);

  // Calculate spectral rolloff (frequency below which 85% of energy is contained)
  const totalEnergy = freqData.reduce((sum, val) => sum + val, 0);
  let energySum = 0;
  let spectralRolloff = 0;
  for (let i = 0; i < bufferLength; i++) {
    energySum += freqData[i];
    if (energySum >= totalEnergy * 0.85) {
      spectralRolloff = (i * sampleRate) / (2 * bufferLength);
      break;
    }
  }

  // Zero crossing rate for voicing detection
  let zeroCrossings = 0;
  for (let i = 1; i < timeData.length; i++) {
    if ((timeData[i] >= 128) !== (timeData[i - 1] >= 128)) {
      zeroCrossings++;
    }
  }
  const zeroCrossingRate = zeroCrossings / timeData.length;

  // Voice activity detection based on energy distribution
  const voiceActivity = calculateVoiceActivity(lowEnergy, midEnergy, highEnergy, zeroCrossingRate);

  // Energy calculation
  const energy = Math.sqrt(freqData.reduce((sum, val) => sum + val * val, 0) / bufferLength);

  return {
    pitch,
    energy,
    spectralCentroid,
    isRising: false, // Will be determined by comparing with previous values
    isFalling: false, // Will be determined by comparing with previous values
    voiceActivity,
    spectralRolloff,
    zeroCrossingRate
  };
}

function estimatePitch(timeData: Uint8Array, sampleRate: number): number {
  // Simple autocorrelation-based pitch detection
  const minPeriod = Math.floor(sampleRate / 800); // 800 Hz max
  const maxPeriod = Math.floor(sampleRate / 80);  // 80 Hz min
  
  let bestPeriod = 0;
  let bestCorrelation = 0;
  
  for (let period = minPeriod; period < maxPeriod && period < timeData.length / 2; period++) {
    let correlation = 0;
    for (let i = 0; i < timeData.length - period; i++) {
      correlation += Math.abs((timeData[i] - 128) * (timeData[i + period] - 128));
    }
    
    if (correlation > bestCorrelation) {
      bestCorrelation = correlation;
      bestPeriod = period;
    }
  }
  
  return bestPeriod > 0 ? sampleRate / bestPeriod : 0;
}

function calculateVoiceActivity(lowEnergy: number, midEnergy: number, highEnergy: number, zcr: number): number {
  // Voice typically has more mid-frequency energy and lower zero-crossing rate
  const totalEnergy = lowEnergy + midEnergy + highEnergy;
  if (totalEnergy === 0) return 0;
  
  const midRatio = midEnergy / totalEnergy;
  const voiceScore = midRatio * (1 - Math.min(zcr * 10, 1)); // Lower ZCR indicates voice
  return Math.min(100, voiceScore * 100);
}

/**
 * Determine if current tone indicates a phrase boundary
 */
export function detectPhraseBoundary(
  currentTone: ToneAnalysis,
  previousTones: ToneAnalysis[],
  silenceDuration: number
): {
  isPhraseEnd: boolean;
  isSentenceEnd: boolean;
  confidence: number;
  reason: string;
} {
  if (previousTones.length === 0) {
    return { isPhraseEnd: false, isSentenceEnd: false, confidence: 0, reason: 'insufficient_data' };
  }

  let phraseEndScore = 0;
  let sentenceEndScore = 0;
  let reasons: string[] = [];

  // Silence-based detection
  if (silenceDuration > 300) {
    phraseEndScore += 0.4;
    reasons.push('pause');
    if (silenceDuration > 800) {
      sentenceEndScore += 0.5;
      reasons.push('long_pause');
    }
  }

  // Pitch falling pattern (typical at phrase/sentence end)
  const recentTones = previousTones.slice(-5);
  const pitchTrend = calculatePitchTrend(recentTones);
  if (pitchTrend < -0.3) {
    phraseEndScore += 0.3;
    sentenceEndScore += 0.2;
    reasons.push('pitch_fall');
  }

  // Energy drop
  const avgPreviousEnergy = recentTones.reduce((sum, t) => sum + t.energy, 0) / recentTones.length;
  if (currentTone.energy < avgPreviousEnergy * 0.7) {
    phraseEndScore += 0.2;
    reasons.push('energy_drop');
  }

  // Spectral characteristics change
  const avgSpectralCentroid = recentTones.reduce((sum, t) => sum + t.spectralCentroid, 0) / recentTones.length;
  if (Math.abs(currentTone.spectralCentroid - avgSpectralCentroid) > avgSpectralCentroid * 0.2) {
    phraseEndScore += 0.1;
    reasons.push('spectral_shift');
  }

  // Voice activity decrease
  if (currentTone.voiceActivity < 30) {
    phraseEndScore += 0.1;
    reasons.push('voice_activity_low');
  }

  const isPhraseEnd = phraseEndScore > 0.5;
  const isSentenceEnd = sentenceEndScore > 0.4;
  const confidence = Math.min(100, Math.max(phraseEndScore, sentenceEndScore) * 100);

  return {
    isPhraseEnd,
    isSentenceEnd,
    confidence,
    reason: reasons.join(', ') || 'no_boundary'
  };
}

function calculatePitchTrend(tones: ToneAnalysis[]): number {
  if (tones.length < 2) return 0;
  
  let trend = 0;
  for (let i = 1; i < tones.length; i++) {
    const change = (tones[i].pitch - tones[i - 1].pitch) / Math.max(tones[i - 1].pitch, 1);
    trend += change;
  }
  
  return trend / (tones.length - 1);
}
