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
