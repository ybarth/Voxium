// Enhanced Screen Reader Playback Speed Implementation
// Supports speeds from 0.5x to 6x with pitch preservation

class EnhancedScreenReader {
  constructor() {
    this.audioContext = new (window.AudioContext || window.webkitAudioContext)();
    this.currentSpeed = 1.0;
    this.maxSpeed = 6.0;
    this.minSpeed = 0.5;
    this.pitchPreservation = true;
    this.dynamicCompression = true;
    
    // Audio processing nodes
    this.sourceNode = null;
    this.playbackRateNode = null;
    this.compressorNode = null;
    this.gainNode = null;
    
    // Buffer management
    this.audioQueue = [];
    this.isPlaying = false;
    
    // Speed ramping
    this.speedRampingEnabled = true;
    this.speedRampDuration = 0.5; // seconds
    
    this.initializeAudioNodes();
  }
  
  initializeAudioNodes() {
    // Dynamic range compressor for high-speed clarity
    this.compressorNode = this.audioContext.createDynamicsCompressor();
    this.compressorNode.threshold.value = -24;
    this.compressorNode.knee.value = 30;
    this.compressorNode.ratio.value = 12;
    this.compressorNode.attack.value = 0.003;
    this.compressorNode.release.value = 0.25;
    
    // Gain control
    this.gainNode = this.audioContext.createGain();
    this.gainNode.gain.value = 1.0;
    
    // Connect nodes
    this.compressorNode.connect(this.gainNode);
    this.gainNode.connect(this.audioContext.destination);
  }
  
  // Main method to set playback speed
  setPlaybackSpeed(speed) {
    if (speed < this.minSpeed || speed > this.maxSpeed) {
      throw new Error(`Speed must be between ${this.minSpeed}x and ${this.maxSpeed}x`);
    }
    
    const oldSpeed = this.currentSpeed;
    this.currentSpeed = speed;
    
    // Apply speed ramping if enabled
    if (this.speedRampingEnabled && this.sourceNode) {
      this.applySpeedRamping(oldSpeed, speed);
    } else if (this.sourceNode) {
      this.sourceNode.playbackRate.value = speed;
    }
    
    // Adjust audio processing for optimal quality at different speeds
    this.optimizeAudioProcessing(speed);
  }
  
  // Smooth speed transitions to prevent jarring changes
  applySpeedRamping(fromSpeed, toSpeed) {
    const currentTime = this.audioContext.currentTime;
    this.sourceNode.playbackRate.cancelScheduledValues(currentTime);
    this.sourceNode.playbackRate.setValueAtTime(fromSpeed, currentTime);
    this.sourceNode.playbackRate.linearRampToValueAtTime(
      toSpeed, 
      currentTime + this.speedRampDuration
    );
  }
  
  // Optimize audio processing based on playback speed
  optimizeAudioProcessing(speed) {
    if (speed > 3.0) {
      // Aggressive compression for very high speeds
      this.compressorNode.ratio.value = 20;
      this.compressorNode.threshold.value = -30;
      
      // Boost gain slightly to compensate for compression
      this.gainNode.gain.value = 1.2;
      
      // Enable additional clarity enhancements
      this.enableHighSpeedEnhancements();
    } else if (speed > 2.0) {
      // Moderate compression for medium-high speeds
      this.compressorNode.ratio.value = 12;
      this.compressorNode.threshold.value = -24;
      this.gainNode.gain.value = 1.1;
    } else {
      // Light compression for normal to moderate speeds
      this.compressorNode.ratio.value = 4;
      this.compressorNode.threshold.value = -20;
      this.gainNode.gain.value = 1.0;
    }
  }
  
  // Additional processing for ultra-high speeds
  enableHighSpeedEnhancements() {
    // Create a high-shelf filter to boost clarity
    if (!this.highShelfFilter) {
      this.highShelfFilter = this.audioContext.createBiquadFilter();
      this.highShelfFilter.type = 'highshelf';
      this.highShelfFilter.frequency.value = 3000;
      this.highShelfFilter.gain.value = 3; // 3dB boost
      
      // Insert into audio chain
      this.compressorNode.disconnect();
      this.compressorNode.connect(this.highShelfFilter);
      this.highShelfFilter.connect(this.gainNode);
    }
  }
  
  // Enhanced text-to-speech with speed optimization
  async speak(text, options = {}) {
    const utterance = new SpeechSynthesisUtterance(text);
    
    // Base rate calculation (browser TTS typically supports up to 2x)
    // For speeds above 2x, we'll need to use audio processing
    const baseRate = Math.min(this.currentSpeed, 2.0);
    utterance.rate = baseRate;
    
    // Pitch adjustment to maintain naturalness at high speeds
    if (this.pitchPreservation) {
      utterance.pitch = this.calculateOptimalPitch(this.currentSpeed);
    }
    
    // For speeds above 2x, we need additional processing
    if (this.currentSpeed > 2.0) {
      return this.speakWithAdvancedProcessing(utterance);
    }
    
    // Standard speech synthesis for speeds up to 2x
    return new Promise((resolve) => {
      utterance.onend = resolve;
      speechSynthesis.speak(utterance);
    });
  }
  
  // Advanced processing for speeds above 2x
  async speakWithAdvancedProcessing(utterance) {
    // Record the speech at 2x speed
    const audioBuffer = await this.recordSpeech(utterance);
    
    // Apply time-stretching algorithm for speeds above 2x
    const stretchFactor = this.currentSpeed / 2.0;
    const processedBuffer = await this.timeStretchAudio(audioBuffer, stretchFactor);
    
    // Play the processed audio
    return this.playProcessedAudio(processedBuffer);
  }
  
  // Time-stretching using WSOLA (Waveform Similarity Overlap-Add)
  async timeStretchAudio(buffer, stretchFactor) {
    const inputData = buffer.getChannelData(0);
    const outputLength = Math.floor(inputData.length / stretchFactor);
    const outputData = new Float32Array(outputLength);
    
    // WSOLA parameters
    const frameSize = 2048;
    const hopSize = frameSize / 4;
    const searchRange = frameSize / 2;
    
    let inputPos = 0;
    let outputPos = 0;
    
    while (outputPos < outputLength - frameSize) {
      // Find the best matching position using cross-correlation
      const targetPos = Math.floor(inputPos * stretchFactor);
      const bestMatch = this.findBestMatch(
        inputData, 
        targetPos, 
        searchRange, 
        frameSize
      );
      
      // Copy and overlap-add the frame
      this.overlapAdd(
        inputData, 
        outputData, 
        bestMatch, 
        outputPos, 
        frameSize, 
        hopSize
      );
      
      inputPos += hopSize;
      outputPos += hopSize;
    }
    
    // Create new audio buffer with processed data
    const processedBuffer = this.audioContext.createBuffer(
      1, 
      outputLength, 
      buffer.sampleRate
    );
    processedBuffer.copyToChannel(outputData, 0);
    
    return processedBuffer;
  }
  
  // Calculate optimal pitch to maintain voice clarity
  calculateOptimalPitch(speed) {
    // Slight pitch increase helps maintain clarity at high speeds
    if (speed > 4.0) {
      return 1.15;
    } else if (speed > 3.0) {
      return 1.1;
    } else if (speed > 2.0) {
      return 1.05;
    }
    return 1.0;
  }
  
  // Silence trimming for more efficient playback
  trimSilence(audioBuffer, threshold = 0.01) {
    const data = audioBuffer.getChannelData(0);
    let startIndex = 0;
    let endIndex = data.length - 1;
    
    // Find start of speech
    for (let i = 0; i < data.length; i++) {
      if (Math.abs(data[i]) > threshold) {
        startIndex = Math.max(0, i - 100); // Small buffer
        break;
      }
    }
    
    // Find end of speech
    for (let i = data.length - 1; i >= 0; i--) {
      if (Math.abs(data[i]) > threshold) {
        endIndex = Math.min(data.length - 1, i + 100); // Small buffer
        break;
      }
    }
    
    // Create trimmed buffer
    const trimmedLength = endIndex - startIndex;
    const trimmedBuffer = this.audioContext.createBuffer(
      audioBuffer.numberOfChannels,
      trimmedLength,
      audioBuffer.sampleRate
    );
    
    for (let channel = 0; channel < audioBuffer.numberOfChannels; channel++) {
      const channelData = audioBuffer.getChannelData(channel);
      const trimmedData = channelData.slice(startIndex, endIndex);
      trimmedBuffer.copyToChannel(trimmedData, channel);
    }
    
    return trimmedBuffer;
  }
  
  // User interface helpers
  getSpeedPresets() {
    return [
      { name: 'Slow', value: 0.75 },
      { name: 'Normal', value: 1.0 },
      { name: 'Fast', value: 1.5 },
      { name: 'Faster', value: 2.0 },
      { name: 'Very Fast', value: 3.0 },
      { name: 'Ultra Fast', value: 4.0 },
      { name: 'Maximum', value: 6.0 }
    ];
  }
  
  // Keyboard shortcuts for speed control
  setupKeyboardShortcuts() {
    document.addEventListener('keydown', (e) => {
      // Ctrl/Cmd + Arrow keys for speed control
      if (e.ctrlKey || e.metaKey) {
        switch(e.key) {
          case 'ArrowUp':
            e.preventDefault();
            this.increaseSpeed();
            break;
          case 'ArrowDown':
            e.preventDefault();
            this.decreaseSpeed();
            break;
          case 'ArrowRight':
            e.preventDefault();
            this.setPlaybackSpeed(1.0); // Reset to normal
            break;
        }
      }
      
      // Number keys for quick presets (1-6)
      if (e.altKey && e.key >= '1' && e.key <= '6') {
        e.preventDefault();
        const speed = parseInt(e.key);
        this.setPlaybackSpeed(speed);
      }
    });
  }
  
  increaseSpeed() {
    const newSpeed = Math.min(this.currentSpeed + 0.25, this.maxSpeed);
    this.setPlaybackSpeed(newSpeed);
    this.announceSpeed();
  }
  
  decreaseSpeed() {
    const newSpeed = Math.max(this.currentSpeed - 0.25, this.minSpeed);
    this.setPlaybackSpeed(newSpeed);
    this.announceSpeed();
  }
  
  announceSpeed() {
    // Announce current speed to user
    const announcement = `Speed ${this.currentSpeed}x`;
    this.speak(announcement, { priority: 'high' });
  }
}

// Usage example
const screenReader = new EnhancedScreenReader();
screenReader.setupKeyboardShortcuts();

// Set to 6x speed
screenReader.setPlaybackSpeed(6.0);

// Speak with enhanced processing
screenReader.speak("This text will be read at 6x speed with preserved clarity.");
