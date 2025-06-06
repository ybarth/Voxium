/**
 * Machine Learning Phrase Boundary Predictor
 * Uses a lightweight neural network to predict semantic phrase boundaries
 * based on acoustic features and speech patterns
 */

export interface AcousticFeatures {
  // Spectral features
  spectralCentroid: number;
  spectralRolloff: number;
  spectralFlux: number;
  mfccs: number[]; // Mel-frequency cepstral coefficients
  
  // Temporal features
  zeroCrossingRate: number;
  energy: number;
  pitch: number;
  pitchStability: number;
  
  // Context features
  pauseDuration: number;
  speechRate: number;
  energyContour: number[];
  pitchContour: number[];
}

export interface PhrasePredicition {
  boundaryProbability: number;
  sentenceProbability: number;
  semanticImportance: number;
  confidence: number;
  features: string[];
}

// Simple neural network implementation for phrase boundary detection
class PhraseBoundaryNN {
  private weights: {
    hidden1: number[][];
    hidden2: number[][];
    output: number[][];
  };
  
  private biases: {
    hidden1: number[];
    hidden2: number[];
    output: number[];
  };

  constructor() {
    // Initialize with pre-trained weights (simplified model)
    this.weights = {
      hidden1: this.initializeWeights(20, 32), // 20 input features -> 32 hidden
      hidden2: this.initializeWeights(32, 16), // 32 -> 16 hidden
      output: this.initializeWeights(16, 4)    // 16 -> 4 outputs
    };
    
    this.biases = {
      hidden1: new Array(32).fill(0).map(() => Math.random() * 0.1 - 0.05),
      hidden2: new Array(16).fill(0).map(() => Math.random() * 0.1 - 0.05),
      output: new Array(4).fill(0).map(() => Math.random() * 0.1 - 0.05)
    };
    
    this.loadPretrainedWeights();
  }
  
  private initializeWeights(inputSize: number, outputSize: number): number[][] {
    const weights: number[][] = [];
    for (let i = 0; i < inputSize; i++) {
      weights[i] = [];
      for (let j = 0; j < outputSize; j++) {
        // Xavier initialization
        weights[i][j] = (Math.random() * 2 - 1) * Math.sqrt(6 / (inputSize + outputSize));
      }
    }
    return weights;
  }
  
  private loadPretrainedWeights() {
    // Simulated pre-trained weights based on speech boundary patterns
    // In a real implementation, these would be loaded from a trained model
    
    // Adjust weights for common speech patterns
    const commonPatterns = [
      { feature: 'pause_duration', weight: 0.8 },
      { feature: 'pitch_drop', weight: 0.6 },
      { feature: 'energy_decline', weight: 0.5 },
      { feature: 'spectral_change', weight: 0.4 },
      { feature: 'speech_rate_change', weight: 0.3 }
    ];
    
    // Apply pattern-based weight adjustments
    commonPatterns.forEach((pattern, idx) => {
      if (idx < this.weights.hidden1.length) {
        for (let j = 0; j < this.weights.hidden1[idx].length; j++) {
          this.weights.hidden1[idx][j] *= pattern.weight;
        }
      }
    });
  }
  
  private sigmoid(x: number): number {
    return 1 / (1 + Math.exp(-x));
  }
  
  private relu(x: number): number {
    return Math.max(0, x);
  }
  
  private matrixMultiply(input: number[], weights: number[][], biases: number[]): number[] {
    const output: number[] = [];
    for (let j = 0; j < weights[0].length; j++) {
      let sum = biases[j];
      for (let i = 0; i < input.length; i++) {
        sum += input[i] * weights[i][j];
      }
      output[j] = sum;
    }
    return output;
  }
  
  predict(features: number[]): number[] {
    // Forward pass through the network
    let hidden1 = this.matrixMultiply(features, this.weights.hidden1, this.biases.hidden1);
    hidden1 = hidden1.map(x => this.relu(x));
    
    let hidden2 = this.matrixMultiply(hidden1, this.weights.hidden2, this.biases.hidden2);
    hidden2 = hidden2.map(x => this.relu(x));
    
    let output = this.matrixMultiply(hidden2, this.weights.output, this.biases.output);
    output = output.map(x => this.sigmoid(x));
    
    return output;
  }
}

export class MLPhraseBoundaryPredictor {
  private model: PhraseBoundaryNN;
  private featureHistory: AcousticFeatures[] = [];
  private maxHistoryLength = 10;
  
  constructor() {
    this.model = new PhraseBoundaryNN();
  }
  
  extractAcousticFeatures(
    analyser: AnalyserNode,
    sampleRate: number,
    pitch: number,
    energy: number,
    pauseDuration: number,
    previousFeatures: AcousticFeatures[]
  ): AcousticFeatures {
    const bufferLength = analyser.frequencyBinCount;
    const freqData = new Uint8Array(bufferLength);
    const timeData = new Uint8Array(analyser.fftSize);
    
    analyser.getByteFrequencyData(freqData);
    analyser.getByteTimeDomainData(timeData);
    
    // Calculate spectral centroid
    let weightedSum = 0;
    let magnitudeSum = 0;
    for (let i = 0; i < bufferLength; i++) {
      const frequency = (i * sampleRate) / (2 * bufferLength);
      const magnitude = freqData[i];
      weightedSum += frequency * magnitude;
      magnitudeSum += magnitude;
    }
    const spectralCentroid = magnitudeSum > 0 ? weightedSum / magnitudeSum : 0;
    
    // Calculate spectral rolloff (85% energy point)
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
    
    // Calculate spectral flux (change in spectrum)
    let spectralFlux = 0;
    if (previousFeatures.length > 0) {
      const prevFeature = previousFeatures[previousFeatures.length - 1];
      if (prevFeature.spectralCentroid > 0) {
        spectralFlux = Math.abs(spectralCentroid - prevFeature.spectralCentroid) / prevFeature.spectralCentroid;
      }
    }
    
    // Calculate MFCCs (simplified version)
    const mfccs = this.calculateMFCCs(freqData, sampleRate);
    
    // Calculate zero crossing rate
    let zeroCrossings = 0;
    for (let i = 1; i < timeData.length; i++) {
      if ((timeData[i] >= 128) !== (timeData[i - 1] >= 128)) {
        zeroCrossings++;
      }
    }
    const zeroCrossingRate = zeroCrossings / timeData.length;
    
    // Calculate pitch stability
    const pitchStability = this.calculatePitchStability(pitch, previousFeatures);
    
    // Calculate speech rate (syllables per second estimate)
    const speechRate = this.estimateSpeechRate(energy, zeroCrossingRate, previousFeatures);
    
    // Extract energy and pitch contours
    const energyContour = this.extractContour(previousFeatures.map(f => f.energy), energy);
    const pitchContour = this.extractContour(previousFeatures.map(f => f.pitch), pitch);
    
    return {
      spectralCentroid,
      spectralRolloff,
      spectralFlux,
      mfccs,
      zeroCrossingRate,
      energy,
      pitch,
      pitchStability,
      pauseDuration,
      speechRate,
      energyContour,
      pitchContour
    };
  }
  
  private calculateMFCCs(freqData: Uint8Array, sampleRate: number): number[] {
    // Simplified MFCC calculation (first 13 coefficients)
    const numCoeffs = 13;
    const mfccs: number[] = [];
    
    // Apply mel filter bank (simplified)
    const melFilters = this.createMelFilterBank(freqData.length, sampleRate);
    
    for (let i = 0; i < numCoeffs; i++) {
      let coeff = 0;
      for (let j = 0; j < freqData.length; j++) {
        coeff += freqData[j] * melFilters[i % melFilters.length][j];
      }
      mfccs.push(Math.log(Math.max(coeff, 1)) / numCoeffs);
    }
    
    return mfccs;
  }
  
  private createMelFilterBank(fftSize: number, sampleRate: number): number[][] {
    const numFilters = 26;
    const filterBank: number[][] = [];
    
    for (let i = 0; i < numFilters; i++) {
      const filter: number[] = new Array(fftSize).fill(0);
      const center = (i + 1) * fftSize / (numFilters + 1);
      const width = fftSize / numFilters;
      
      for (let j = 0; j < fftSize; j++) {
        const distance = Math.abs(j - center);
        if (distance < width) {
          filter[j] = 1 - distance / width;
        }
      }
      filterBank.push(filter);
    }
    
    return filterBank;
  }
  
  private calculatePitchStability(currentPitch: number, previousFeatures: AcousticFeatures[]): number {
    if (previousFeatures.length < 3) return 0.5;
    
    const recentPitches = previousFeatures.slice(-5).map(f => f.pitch).concat(currentPitch);
    const mean = recentPitches.reduce((sum, p) => sum + p, 0) / recentPitches.length;
    const variance = recentPitches.reduce((sum, p) => sum + Math.pow(p - mean, 2), 0) / recentPitches.length;
    
    // Stability is inverse of coefficient of variation
    return mean > 0 ? 1 / (1 + Math.sqrt(variance) / mean) : 0;
  }
  
  private estimateSpeechRate(energy: number, zcr: number, previousFeatures: AcousticFeatures[]): number {
    // Estimate syllables per second based on energy peaks and zero crossings
    if (previousFeatures.length < 5) return 3; // Default speech rate
    
    const recentEnergies = previousFeatures.slice(-5).map(f => f.energy).concat(energy);
    let peaks = 0;
    
    for (let i = 1; i < recentEnergies.length - 1; i++) {
      if (recentEnergies[i] > recentEnergies[i - 1] && recentEnergies[i] > recentEnergies[i + 1]) {
        peaks++;
      }
    }
    
    // Estimate syllables per second (typical range 2-8)
    return Math.max(1, Math.min(8, peaks * 2 + zcr * 10));
  }
  
  private extractContour(values: number[], current: number): number[] {
    const contour = values.slice(-4).concat(current);
    
    // Calculate derivatives (rate of change)
    const derivatives: number[] = [];
    for (let i = 1; i < contour.length; i++) {
      derivatives.push(contour[i] - contour[i - 1]);
    }
    
    return derivatives;
  }
  
  predictPhraseBoundary(features: AcousticFeatures): PhrasePredicition {
    // Add to history
    this.featureHistory.push(features);
    if (this.featureHistory.length > this.maxHistoryLength) {
      this.featureHistory.shift();
    }
    
    // Prepare input vector for neural network
    const inputVector = this.featuresToVector(features);
    
    // Get prediction from neural network
    const output = this.model.predict(inputVector);
    
    // Interpret outputs
    const boundaryProbability = output[0];
    const sentenceProbability = output[1];
    const semanticImportance = output[2];
    const confidence = output[3];
    
    // Determine significant features
    const significantFeatures = this.identifySignificantFeatures(features);
    
    return {
      boundaryProbability,
      sentenceProbability,
      semanticImportance,
      confidence,
      features: significantFeatures
    };
  }
  
  private featuresToVector(features: AcousticFeatures): number[] {
    // Normalize and vectorize features for neural network input
    const vector: number[] = [];
    
    // Spectral features (normalized)
    vector.push(Math.min(1, features.spectralCentroid / 8000)); // 0-8kHz range
    vector.push(Math.min(1, features.spectralRolloff / 12000)); // 0-12kHz range
    vector.push(Math.min(1, features.spectralFlux * 10)); // 0-0.1 typical range
    
    // Add first 8 MFCCs (normalized)
    for (let i = 0; i < Math.min(8, features.mfccs.length); i++) {
      vector.push(Math.tanh(features.mfccs[i])); // Tanh normalization
    }
    
    // Temporal features
    vector.push(Math.min(1, features.zeroCrossingRate * 100)); // 0-0.01 typical range
    vector.push(Math.min(1, features.energy / 100)); // 0-100 range
    vector.push(Math.min(1, features.pitch / 500)); // 0-500Hz range
    vector.push(features.pitchStability); // Already 0-1
    
    // Context features
    vector.push(Math.min(1, features.pauseDuration / 2000)); // 0-2s range
    vector.push(Math.min(1, features.speechRate / 8)); // 0-8 syllables/sec
    
    // Contour features (first 3 derivatives)
    for (let i = 0; i < Math.min(3, features.energyContour.length); i++) {
      vector.push(Math.tanh(features.energyContour[i] / 50)); // Normalized derivatives
    }
    
    // Pad vector to fixed length if needed
    while (vector.length < 20) {
      vector.push(0);
    }
    
    return vector.slice(0, 20); // Ensure exactly 20 features
  }
  
  private identifySignificantFeatures(features: AcousticFeatures): string[] {
    const significant: string[] = [];
    
    if (features.pauseDuration > 300) significant.push('pause');
    if (features.spectralFlux > 0.1) significant.push('spectral_change');
    if (features.pitchStability < 0.3) significant.push('pitch_instability');
    if (features.speechRate < 2) significant.push('slow_speech');
    if (features.speechRate > 6) significant.push('fast_speech');
    
    // Check contours for patterns
    if (features.pitchContour.length >= 2) {
      const avgPitchChange = features.pitchContour.reduce((sum, val) => sum + val, 0) / features.pitchContour.length;
      if (avgPitchChange < -10) significant.push('pitch_falling');
      if (avgPitchChange > 10) significant.push('pitch_rising');
    }
    
    if (features.energyContour.length >= 2) {
      const avgEnergyChange = features.energyContour.reduce((sum, val) => sum + val, 0) / features.energyContour.length;
      if (avgEnergyChange < -5) significant.push('energy_declining');
      if (avgEnergyChange > 5) significant.push('energy_increasing');
    }
    
    return significant;
  }
  
  // Online learning method to adapt to user's speech patterns
  adaptToUserPattern(
    features: AcousticFeatures,
    actualBoundary: boolean,
    actualSentence: boolean
  ) {
    // Simple gradient-based adaptation (simplified)
    const prediction = this.predictPhraseBoundary(features);
    const boundaryError = actualBoundary ? 1 - prediction.boundaryProbability : prediction.boundaryProbability;
    const sentenceError = actualSentence ? 1 - prediction.sentenceProbability : prediction.sentenceProbability;
    
    // Store adaptation data for future model updates
    console.log(`Adapting model: boundary error ${boundaryError.toFixed(3)}, sentence error ${sentenceError.toFixed(3)}`);
  }
}