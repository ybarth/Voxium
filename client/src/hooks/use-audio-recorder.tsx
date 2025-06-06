import { useState, useRef, useCallback, useEffect } from "react";
import { getAudioLevel } from "@/lib/audio-utils";

interface LiveAudioSegment {
  id: string;
  startTime: number;
  endTime?: number;
  averageLevel: number;
  estimatedConfidence: number;
  isActive: boolean;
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
  const silenceThresholdRef = useRef<number>(500); // 500ms of silence to end segment
  const voiceThresholdRef = useRef<number>(15); // Minimum audio level to consider as voice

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
    if (analyserRef.current && isRecording && !isPaused) {
      const level = getAudioLevel(analyserRef.current);
      setAudioLevel(level);
      
      // Live segment tracking based on audio level
      const currentTime = Date.now();
      const isVoiceActive = level > voiceThresholdRef.current;
      
      if (isVoiceActive) {
        lastVoiceActivityRef.current = currentTime;
        
        // Start new segment if none exists
        if (!currentSegmentRef.current) {
          const newSegment: LiveAudioSegment = {
            id: `segment_${currentTime}`,
            startTime: currentTime,
            averageLevel: level,
            estimatedConfidence: Math.min(95, Math.max(50, level * 1.2)), // Estimate confidence from audio level
            isActive: true
          };
          currentSegmentRef.current = newSegment;
          setLiveSegments(prev => [...prev, newSegment]);
        } else {
          // Update current segment
          const updatedLevel = (currentSegmentRef.current.averageLevel + level) / 2;
          const updatedConfidence = Math.min(95, Math.max(50, updatedLevel * 1.2));
          
          currentSegmentRef.current.averageLevel = updatedLevel;
          currentSegmentRef.current.estimatedConfidence = updatedConfidence;
          
          setLiveSegments(prev => prev.map(seg => 
            seg.id === currentSegmentRef.current!.id 
              ? { ...seg, averageLevel: updatedLevel, estimatedConfidence: updatedConfidence }
              : seg
          ));
        }
      } else if (currentSegmentRef.current && 
                 currentTime - lastVoiceActivityRef.current > silenceThresholdRef.current) {
        // End current segment due to silence
        currentSegmentRef.current.endTime = currentTime;
        currentSegmentRef.current.isActive = false;
        
        setLiveSegments(prev => prev.map(seg => 
          seg.id === currentSegmentRef.current!.id 
            ? { ...seg, endTime: currentTime, isActive: false }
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
