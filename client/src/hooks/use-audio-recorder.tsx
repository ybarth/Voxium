import { useState, useRef, useCallback, useEffect } from "react";
import { getAudioLevel, analyzeTone, detectPhraseBoundary, type ToneAnalysis } from "@/lib/audio-utils";

interface LiveAudioSegment {
  id: string;
  startTime: number;
  endTime?: number;
  averageLevel: number;
  estimatedConfidence: number;
  isActive: boolean;
  toneAnalysis: {
    pitch: number;
    energy: number;
    spectralCentroid: number;
    isRising: boolean;
    isFalling: boolean;
  };
  pauseData: {
    precedingPauseMs: number;
    followingPauseMs?: number;
    isPhraseEnd: boolean;
    isSentenceEnd: boolean;
  };
  chunkReason: 'pause' | 'tone_drop' | 'pitch_fall' | 'energy_dip' | 'spectral_shift' | 'forced_length';
}

interface UseAudioRecorderReturn {
  isRecording: boolean;
  isPaused: boolean;
  audioLevel: number;
  duration: number;
  startRecording: () => Promise<void>;
  stopRecording: () => Promise<Blob | null>;
  pauseRecording: () => void;
  resumeRecording: () => void;
  audioBlob: Blob | null;
  resetRecording: () => void;
  liveSegments: LiveAudioSegment[];
}

export default function useAudioRecorder(): UseAudioRecorderReturn {
  const [isRecording, setIsRecording] = useState(false);
  const [isPaused, setIsPaused] = useState(false);
  const [audioLevel, setAudioLevel] = useState(0);
  const [duration, setDuration] = useState(0);
  const [audioBlob, setAudioBlob] = useState<Blob | null>(null);
  const [liveSegments, setLiveSegments] = useState<LiveAudioSegment[]>([]);

  const mediaRecorderRef = useRef<MediaRecorder | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const audioContextRef = useRef<AudioContext | null>(null);
  const analyserRef = useRef<AnalyserNode | null>(null);
  const animationRef = useRef<number | null>(null);
  const startTimeRef = useRef<number>(0);
  const pausedDurationRef = useRef<number>(0);
  const audioChunksRef = useRef<Blob[]>([]);
  
  // Live segment tracking
  const currentSegmentRef = useRef<LiveAudioSegment | null>(null);
  const lastVoiceActivityRef = useRef<number>(0);
  const lastSilenceStartRef = useRef<number>(0);
  const silenceThresholdRef = useRef<number>(500); // 500ms of silence to end segment
  const voiceThresholdRef = useRef<number>(15); // Minimum audio level to consider as voice
  const toneHistoryRef = useRef<ToneAnalysis[]>([]);
  const maxSegmentDurationRef = useRef<number>(8000); // Force segment break after 8 seconds

  // Use useEffect for timer updates instead of callback dependencies
  const timerRef = useRef<NodeJS.Timeout | null>(null);
  
  // Timer effect for duration updates
  useEffect(() => {
    if (isRecording && !isPaused) {
      timerRef.current = setInterval(() => {
        if (startTimeRef.current > 0) {
          const elapsed = (Date.now() - startTimeRef.current - pausedDurationRef.current) / 1000;
          setDuration(Math.floor(elapsed));
        }
      }, 100); // Update every 100ms for smooth timer
      
      return () => {
        if (timerRef.current) {
          clearInterval(timerRef.current);
          timerRef.current = null;
        }
      };
    } else {
      if (timerRef.current) {
        clearInterval(timerRef.current);
        timerRef.current = null;
      }
    }
  }, [isRecording, isPaused]);

  const updateAudioLevel = useCallback(() => {
    // Update audio level if analyzer is available
    if (analyserRef.current && audioContextRef.current && isRecording && !isPaused) {
      const level = getAudioLevel(analyserRef.current);
      setAudioLevel(level);
      
      // Advanced tone analysis
      const currentTone = analyzeTone(analyserRef.current, audioContextRef.current.sampleRate);
      
      // Update tone history for trend analysis
      toneHistoryRef.current.push(currentTone);
      if (toneHistoryRef.current.length > 20) {
        toneHistoryRef.current.shift(); // Keep only recent history
      }
      
      // Determine pitch trends
      if (toneHistoryRef.current.length >= 3) {
        const recent = toneHistoryRef.current.slice(-3);
        const pitchTrend = (recent[2].pitch - recent[0].pitch) / Math.max(recent[0].pitch, 1);
        currentTone.isRising = pitchTrend > 0.1;
        currentTone.isFalling = pitchTrend < -0.1;
      }
      
      const currentTime = Date.now();
      const isVoiceActive = level > voiceThresholdRef.current && currentTone.voiceActivity > 20;
      
      // Track silence periods
      if (!isVoiceActive && lastSilenceStartRef.current === 0) {
        lastSilenceStartRef.current = currentTime;
      } else if (isVoiceActive) {
        lastSilenceStartRef.current = 0;
      }
      
      const silenceDuration = lastSilenceStartRef.current > 0 ? currentTime - lastSilenceStartRef.current : 0;
      
      if (isVoiceActive) {
        lastVoiceActivityRef.current = currentTime;
        
        // Start new segment if none exists
        if (!currentSegmentRef.current) {
          const precedingPause = silenceDuration;
          
          const newSegment: LiveAudioSegment = {
            id: `segment_${currentTime}`,
            startTime: currentTime,
            averageLevel: level,
            estimatedConfidence: Math.min(95, Math.max(40, currentTone.voiceActivity + level * 0.5)),
            isActive: true,
            toneAnalysis: { ...currentTone },
            pauseData: {
              precedingPauseMs: precedingPause,
              isPhraseEnd: false,
              isSentenceEnd: false
            },
            chunkReason: precedingPause > 800 ? 'pause' : 'forced_length'
          };
          
          currentSegmentRef.current = newSegment;
          setLiveSegments(prev => [...prev, newSegment]);
        } else {
          // Update current segment with new tone data
          const updatedLevel = (currentSegmentRef.current.averageLevel + level) / 2;
          const updatedConfidence = Math.min(95, Math.max(40, 
            (currentSegmentRef.current.estimatedConfidence + currentTone.voiceActivity + level * 0.5) / 2
          ));
          
          // Check for phrase boundary conditions
          const boundary = detectPhraseBoundary(currentTone, toneHistoryRef.current.slice(0, -1), silenceDuration);
          
          // Force segment break on various conditions
          const segmentDuration = currentTime - currentSegmentRef.current.startTime;
          const shouldBreakSegment = 
            boundary.isPhraseEnd || 
            boundary.isSentenceEnd || 
            segmentDuration > maxSegmentDurationRef.current ||
            (currentTone.isFalling && boundary.confidence > 60) ||
            (silenceDuration > 400 && boundary.confidence > 50);
          
          if (shouldBreakSegment) {
            // End current segment
            currentSegmentRef.current.endTime = currentTime;
            currentSegmentRef.current.isActive = false;
            currentSegmentRef.current.pauseData.followingPauseMs = silenceDuration;
            currentSegmentRef.current.pauseData.isPhraseEnd = boundary.isPhraseEnd;
            currentSegmentRef.current.pauseData.isSentenceEnd = boundary.isSentenceEnd;
            currentSegmentRef.current.chunkReason = boundary.reason as any || 'tone_analysis';
            
            setLiveSegments(prev => prev.map(seg => 
              seg.id === currentSegmentRef.current!.id 
                ? { ...currentSegmentRef.current! }
                : seg
            ));
            
            // Start new segment immediately if voice is still active
            const newSegment: LiveAudioSegment = {
              id: `segment_${currentTime}_new`,
              startTime: currentTime,
              averageLevel: level,
              estimatedConfidence: Math.min(95, Math.max(40, currentTone.voiceActivity + level * 0.5)),
              isActive: true,
              toneAnalysis: { ...currentTone },
              pauseData: {
                precedingPauseMs: 0,
                isPhraseEnd: false,
                isSentenceEnd: false
              },
              chunkReason: boundary.reason as any || 'phrase_boundary'
            };
            
            currentSegmentRef.current = newSegment;
            setLiveSegments(prev => [...prev, newSegment]);
          } else {
            // Update existing segment
            currentSegmentRef.current.averageLevel = updatedLevel;
            currentSegmentRef.current.estimatedConfidence = updatedConfidence;
            currentSegmentRef.current.toneAnalysis = { ...currentTone };
            
            setLiveSegments(prev => prev.map(seg => 
              seg.id === currentSegmentRef.current!.id 
                ? { ...currentSegmentRef.current! }
                : seg
            ));
          }
        }
      } else if (currentSegmentRef.current && silenceDuration > silenceThresholdRef.current) {
        // End current segment due to extended silence
        const boundary = detectPhraseBoundary(currentTone, toneHistoryRef.current, silenceDuration);
        
        currentSegmentRef.current.endTime = currentTime;
        currentSegmentRef.current.isActive = false;
        currentSegmentRef.current.pauseData.followingPauseMs = silenceDuration;
        currentSegmentRef.current.pauseData.isPhraseEnd = boundary.isPhraseEnd;
        currentSegmentRef.current.pauseData.isSentenceEnd = boundary.isSentenceEnd;
        currentSegmentRef.current.chunkReason = 'pause';
        
        setLiveSegments(prev => prev.map(seg => 
          seg.id === currentSegmentRef.current!.id 
            ? { ...currentSegmentRef.current! }
            : seg
        ));
        
        currentSegmentRef.current = null;
      }
    }
    
    // Continue animation loop if recording
    if (isRecording) {
      animationRef.current = requestAnimationFrame(updateAudioLevel);
    }
  }, [isRecording, isPaused]);

  const startRecording = useCallback(async () => {
    try {
      console.log('Starting audio recording...');
      
      // Check if media devices are supported
      if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
        throw new Error('Media devices not supported in this browser');
      }

      // Request microphone access with simpler constraints first
      const stream = await navigator.mediaDevices.getUserMedia({ 
        audio: true
      });
      
      console.log('Got media stream:', stream);
      streamRef.current = stream;

      // Check if stream has audio tracks
      const audioTracks = stream.getAudioTracks();
      if (audioTracks.length === 0) {
        throw new Error('No audio tracks found in media stream');
      }
      console.log('Audio tracks:', audioTracks);

      // Set up audio analysis
      try {
        audioContextRef.current = new (window.AudioContext || (window as any).webkitAudioContext)();
        console.log('Audio context created:', audioContextRef.current.state);
        
        if (audioContextRef.current.state === 'suspended') {
          await audioContextRef.current.resume();
        }
        
        const source = audioContextRef.current.createMediaStreamSource(stream);
        analyserRef.current = audioContextRef.current.createAnalyser();
        analyserRef.current.fftSize = 256;
        source.connect(analyserRef.current);
        console.log('Audio analysis setup complete');
      } catch (audioError) {
        console.warn('Audio analysis setup failed:', audioError);
        // Continue without audio visualization
      }

      // Determine supported MIME type
      let mimeType = 'audio/webm;codecs=opus';
      const supportedTypes = [
        'audio/webm;codecs=opus',
        'audio/webm',
        'audio/mp4',
        'audio/wav'
      ];
      
      for (const type of supportedTypes) {
        if (MediaRecorder.isTypeSupported(type)) {
          mimeType = type;
          break;
        }
      }
      console.log('Using MIME type:', mimeType);

      // Set up media recorder
      const mediaRecorder = new MediaRecorder(stream, { mimeType });
      console.log('Media recorder created:', mediaRecorder.state);
      
      mediaRecorderRef.current = mediaRecorder;
      audioChunksRef.current = [];

      mediaRecorder.ondataavailable = (event) => {
        console.log('Data available:', event.data.size, 'bytes');
        if (event.data.size > 0) {
          audioChunksRef.current.push(event.data);
        }
      };

      mediaRecorder.onstop = () => {
        console.log('Recording stopped, creating blob from', audioChunksRef.current.length, 'chunks');
        const blob = new Blob(audioChunksRef.current, { type: mimeType });
        console.log('Created blob:', blob.size, 'bytes');
        setAudioBlob(blob);
      };

      mediaRecorder.onerror = (event) => {
        console.error('MediaRecorder error:', event);
      };

      // Start recording
      mediaRecorder.start(1000); // Collect data every second
      console.log('Recording started, state:', mediaRecorder.state);
      
      setIsRecording(true);
      setIsPaused(false);
      startTimeRef.current = Date.now();
      pausedDurationRef.current = 0;
      setDuration(0);
      
      // Start audio level monitoring
      updateAudioLevel();
      console.log('Audio recording initialization complete');
    } catch (error) {
      console.error('Error starting recording:', error);
      setIsRecording(false);
      setIsPaused(false);
      throw error;
    }
  }, [updateAudioLevel]);

  const stopRecording = useCallback(() => {
    return new Promise<Blob | null>((resolve) => {
      if (mediaRecorderRef.current && isRecording) {
        console.log('Stopping recording...');
        
        // Set up the onstop handler to resolve with the blob
        mediaRecorderRef.current.onstop = () => {
          console.log('Recording stopped, creating blob from', audioChunksRef.current.length, 'chunks');
          const blob = new Blob(audioChunksRef.current, { type: 'audio/webm' });
          console.log('Created blob:', blob.size, 'bytes');
          setAudioBlob(blob);
          resolve(blob);
        };
        
        mediaRecorderRef.current.stop();
        setIsRecording(false);
        setIsPaused(false);
        setAudioLevel(0);
        
        // Clean up
        if (streamRef.current) {
          streamRef.current.getTracks().forEach(track => track.stop());
          streamRef.current = null;
        }
        
        if (audioContextRef.current) {
          audioContextRef.current.close();
          audioContextRef.current = null;
        }
        
        if (animationRef.current) {
          cancelAnimationFrame(animationRef.current);
          animationRef.current = null;
        }
      } else {
        resolve(null);
      }
    });
  }, [isRecording]);

  const pauseRecording = useCallback(() => {
    if (mediaRecorderRef.current && isRecording && !isPaused) {
      mediaRecorderRef.current.pause();
      setIsPaused(true);
      setAudioLevel(0);
    }
  }, [isRecording, isPaused]);

  const resumeRecording = useCallback(() => {
    if (mediaRecorderRef.current && isRecording && isPaused) {
      mediaRecorderRef.current.resume();
      setIsPaused(false);
      
      // Update paused duration tracking
      const pauseDuration = Date.now() - startTimeRef.current - pausedDurationRef.current - (duration * 1000);
      pausedDurationRef.current += pauseDuration;
    }
  }, [isRecording, isPaused, duration]);

  const resetRecording = useCallback(() => {
    setAudioBlob(null);
    setDuration(0);
    setAudioLevel(0);
    setLiveSegments([]);
    audioChunksRef.current = [];
    pausedDurationRef.current = 0;
    currentSegmentRef.current = null;
    lastVoiceActivityRef.current = 0;
    lastSilenceStartRef.current = 0;
    toneHistoryRef.current = [];
  }, []);

  return {
    isRecording,
    isPaused,
    audioLevel,
    duration,
    startRecording,
    stopRecording,
    pauseRecording,
    resumeRecording,
    audioBlob,
    resetRecording,
    liveSegments,
  };
}
