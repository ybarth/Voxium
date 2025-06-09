import { useState, useRef, useEffect, useCallback } from 'react';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Play, Pause, Square, SkipBack, SkipForward, Volume2 } from 'lucide-react';
import { cn } from '@/lib/utils';
import type { AudioSegment } from '@shared/schema';

interface AudioWaveformViewProps {
  segments: AudioSegment[];
  audioBlob: Blob | null;
  isRecording: boolean;
  audioLevel: number;
  onPlayFromPosition: (position: number) => void;
  onInsertAt: (position: number, insertType: 'replace' | 'between') => void;
  onSegmentSelect: (segmentIndex: number) => void;
  selectedSegmentIndex?: number;
}

interface WaveformPoint {
  time: number;
  amplitude: number;
  isActive: boolean;
}

export default function AudioWaveformView({
  segments,
  audioBlob,
  isRecording,
  audioLevel,
  onPlayFromPosition,
  onInsertAt,
  onSegmentSelect,
  selectedSegmentIndex = 0
}: AudioWaveformViewProps) {
  const [isPlaying, setIsPlaying] = useState(false);
  const [currentTime, setCurrentTime] = useState(0);
  const [duration, setDuration] = useState(0);
  const [playheadPosition, setPlayheadPosition] = useState(0);
  const [waveformData, setWaveformData] = useState<WaveformPoint[]>([]);
  const [liveWaveformData, setLiveWaveformData] = useState<number[]>([]);
  
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const audioRef = useRef<HTMLAudioElement>(null);
  const animationFrameRef = useRef<number>();

  // Generate waveform data from audio blob
  const generateWaveformData = useCallback(async (blob: Blob) => {
    try {
      const audioContext = new AudioContext();
      const arrayBuffer = await blob.arrayBuffer();
      const audioBuffer = await audioContext.decodeAudioData(arrayBuffer);
      
      const channelData = audioBuffer.getChannelData(0);
      const samples = 500; // Number of waveform points
      const blockSize = Math.floor(channelData.length / samples);
      const waveform: WaveformPoint[] = [];
      
      for (let i = 0; i < samples; i++) {
        const start = i * blockSize;
        const end = start + blockSize;
        let sum = 0;
        
        for (let j = start; j < end && j < channelData.length; j++) {
          sum += Math.abs(channelData[j]);
        }
        
        const amplitude = sum / blockSize;
        const time = (i / samples) * audioBuffer.duration;
        
        waveform.push({
          time,
          amplitude,
          isActive: false
        });
      }
      
      setWaveformData(waveform);
      setDuration(audioBuffer.duration);
      audioContext.close();
    } catch (error) {
      console.error('Error generating waveform:', error);
    }
  }, []);

  // Update waveform data when audio blob changes
  useEffect(() => {
    if (audioBlob && !isRecording) {
      generateWaveformData(audioBlob);
    }
  }, [audioBlob, isRecording, generateWaveformData]);

  // Live waveform updates during recording
  useEffect(() => {
    if (isRecording) {
      setLiveWaveformData(prev => [...prev.slice(-200), audioLevel]);
    }
  }, [isRecording, audioLevel]);

  // Clear live waveform when recording stops
  useEffect(() => {
    if (!isRecording) {
      setLiveWaveformData([]);
    }
  }, [isRecording]);

  // Draw waveform on canvas
  const drawWaveform = useCallback(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;

    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const width = canvas.width;
    const height = canvas.height;
    const centerY = height / 2;

    // Clear canvas
    ctx.clearRect(0, 0, width, height);

    if (isRecording) {
      // Draw live waveform
      ctx.strokeStyle = '#3b82f6';
      ctx.lineWidth = 2;
      ctx.beginPath();

      liveWaveformData.forEach((amplitude, index) => {
        const x = (index / liveWaveformData.length) * width;
        const y = centerY - (amplitude * centerY * 0.8);
        
        if (index === 0) {
          ctx.moveTo(x, y);
        } else {
          ctx.lineTo(x, y);
        }
      });
      
      ctx.stroke();

      // Draw current level indicator
      const currentX = width - 2;
      const currentY = centerY - (audioLevel * centerY * 0.8);
      ctx.fillStyle = '#ef4444';
      ctx.fillRect(currentX, currentY - 2, 4, 4);
    } else if (waveformData.length > 0) {
      // Draw static waveform with segment highlighting
      waveformData.forEach((point, index) => {
        const x = (index / waveformData.length) * width;
        const amplitude = point.amplitude;
        const barHeight = amplitude * centerY * 0.8;
        
        // Determine color based on segment
        const segmentIndex = getSegmentAtTime(point.time);
        const isSelected = segmentIndex === selectedSegmentIndex;
        const isPlayhead = Math.abs(point.time - currentTime) < 0.1;
        
        ctx.fillStyle = isPlayhead ? '#ef4444' : 
                       isSelected ? '#8b5cf6' : 
                       segmentIndex >= 0 ? '#3b82f6' : '#94a3b8';
        
        ctx.fillRect(x - 1, centerY - barHeight, 2, barHeight * 2);
      });

      // Draw playhead
      if (duration > 0) {
        const playheadX = (currentTime / duration) * width;
        ctx.strokeStyle = '#ef4444';
        ctx.lineWidth = 2;
        ctx.beginPath();
        ctx.moveTo(playheadX, 0);
        ctx.lineTo(playheadX, height);
        ctx.stroke();
      }

      // Draw segment boundaries
      segments.forEach((segment, index) => {
        const segmentStartTime = getSegmentStartTime(index);
        const segmentEndTime = getSegmentEndTime(index);
        
        if (segmentStartTime >= 0 && duration > 0) {
          const startX = (segmentStartTime / duration) * width;
          const endX = (segmentEndTime / duration) * width;
          
          // Draw segment boundary lines
          ctx.strokeStyle = '#64748b';
          ctx.lineWidth = 1;
          ctx.setLineDash([2, 2]);
          ctx.beginPath();
          ctx.moveTo(startX, 0);
          ctx.lineTo(startX, height);
          ctx.stroke();
          
          // Draw segment label
          ctx.fillStyle = '#475569';
          ctx.font = '10px sans-serif';
          ctx.fillText(`${index + 1}`, startX + 2, 12);
        }
      });
      
      ctx.setLineDash([]);
    }
  }, [isRecording, liveWaveformData, audioLevel, waveformData, currentTime, duration, selectedSegmentIndex, segments]);

  // Get segment at specific time
  const getSegmentAtTime = (time: number): number => {
    for (let i = 0; i < segments.length; i++) {
      const startTime = getSegmentStartTime(i);
      const endTime = getSegmentEndTime(i);
      if (time >= startTime && time <= endTime) {
        return i;
      }
    }
    return -1;
  };

  // Calculate segment start time (approximate)
  const getSegmentStartTime = (segmentIndex: number): number => {
    if (duration === 0 || segments.length === 0) return 0;
    return (segmentIndex / segments.length) * duration;
  };

  // Calculate segment end time (approximate)
  const getSegmentEndTime = (segmentIndex: number): number => {
    if (duration === 0 || segments.length === 0) return 0;
    return ((segmentIndex + 1) / segments.length) * duration;
  };

  // Handle canvas click for playhead positioning
  const handleCanvasClick = (e: React.MouseEvent<HTMLCanvasElement>) => {
    const canvas = canvasRef.current;
    if (!canvas || duration === 0) return;

    const rect = canvas.getBoundingClientRect();
    const x = e.clientX - rect.left;
    const clickTime = (x / canvas.width) * duration;
    
    setCurrentTime(clickTime);
    
    // Determine if click is at segment boundary or within segment
    const segmentIndex = getSegmentAtTime(clickTime);
    const segmentStartTime = getSegmentStartTime(segmentIndex);
    const segmentEndTime = getSegmentEndTime(segmentIndex);
    const segmentDuration = segmentEndTime - segmentStartTime;
    
    // If click is near boundary (within 10% of segment duration), insert between
    const nearStart = Math.abs(clickTime - segmentStartTime) < (segmentDuration * 0.1);
    const nearEnd = Math.abs(clickTime - segmentEndTime) < (segmentDuration * 0.1);
    
    if (nearStart || nearEnd) {
      console.log('Insert between segments at boundary');
      onInsertAt(segmentIndex, 'between');
    } else {
      console.log('Insert replace within segment');
      onInsertAt(segmentIndex, 'replace');
    }
  };

  // Audio playback controls
  const handlePlay = () => {
    if (audioRef.current) {
      audioRef.current.currentTime = currentTime;
      audioRef.current.play();
      setIsPlaying(true);
    }
  };

  const handlePause = () => {
    if (audioRef.current) {
      audioRef.current.pause();
      setIsPlaying(false);
    }
  };

  const handleStop = () => {
    if (audioRef.current) {
      audioRef.current.pause();
      audioRef.current.currentTime = 0;
      setCurrentTime(0);
      setIsPlaying(false);
    }
  };

  // Update current time during playback
  useEffect(() => {
    if (audioRef.current && audioBlob) {
      const audio = audioRef.current;
      audio.src = URL.createObjectURL(audioBlob);
      
      const updateTime = () => {
        setCurrentTime(audio.currentTime);
      };
      
      const handleEnded = () => {
        setIsPlaying(false);
        setCurrentTime(0);
      };
      
      audio.addEventListener('timeupdate', updateTime);
      audio.addEventListener('ended', handleEnded);
      
      return () => {
        audio.removeEventListener('timeupdate', updateTime);
        audio.removeEventListener('ended', handleEnded);
        URL.revokeObjectURL(audio.src);
      };
    }
  }, [audioBlob]);

  // Animation frame for drawing
  useEffect(() => {
    const animate = () => {
      drawWaveform();
      animationFrameRef.current = requestAnimationFrame(animate);
    };
    
    animate();
    
    return () => {
      if (animationFrameRef.current) {
        cancelAnimationFrame(animationFrameRef.current);
      }
    };
  }, [drawWaveform]);

  // Segment navigation
  const handlePreviousSegment = () => {
    const newIndex = Math.max(0, selectedSegmentIndex - 1);
    onSegmentSelect(newIndex);
    const segmentTime = getSegmentStartTime(newIndex);
    setCurrentTime(segmentTime);
  };

  const handleNextSegment = () => {
    const newIndex = Math.min(segments.length - 1, selectedSegmentIndex + 1);
    onSegmentSelect(newIndex);
    const segmentTime = getSegmentStartTime(newIndex);
    setCurrentTime(segmentTime);
  };

  const formatTime = (time: number): string => {
    const minutes = Math.floor(time / 60);
    const seconds = Math.floor(time % 60);
    return `${minutes}:${seconds.toString().padStart(2, '0')}`;
  };

  return (
    <Card className="p-4 space-y-4">
      <div className="flex items-center justify-between">
        <h3 className="text-lg font-semibold">Audio Waveform View</h3>
        <div className="text-sm text-gray-600">
          {isRecording ? 'Recording...' : `${formatTime(currentTime)} / ${formatTime(duration)}`}
        </div>
      </div>

      {/* Waveform Canvas */}
      <div className="relative bg-gray-100 rounded-lg overflow-hidden">
        <canvas
          ref={canvasRef}
          width={800}
          height={150}
          className="w-full h-32 cursor-pointer"
          onClick={handleCanvasClick}
        />
        {isRecording && (
          <div className="absolute top-2 left-2 flex items-center space-x-2">
            <div className="w-2 h-2 bg-red-500 rounded-full animate-pulse" />
            <span className="text-xs text-red-600 font-medium">LIVE</span>
          </div>
        )}
      </div>

      {/* Playback Controls */}
      {!isRecording && audioBlob && (
        <div className="flex items-center justify-center space-x-4">
          <Button
            variant="outline"
            size="sm"
            onClick={handlePreviousSegment}
            disabled={selectedSegmentIndex === 0}
          >
            <SkipBack className="w-4 h-4" />
          </Button>

          {!isPlaying ? (
            <Button onClick={handlePlay} size="lg" className="rounded-full">
              <Play className="w-5 h-5 ml-1" />
            </Button>
          ) : (
            <Button onClick={handlePause} size="lg" className="rounded-full">
              <Pause className="w-5 h-5" />
            </Button>
          )}

          <Button variant="outline" size="sm" onClick={handleStop}>
            <Square className="w-4 h-4" />
          </Button>

          <Button
            variant="outline"
            size="sm"
            onClick={handleNextSegment}
            disabled={selectedSegmentIndex === segments.length - 1}
          >
            <SkipForward className="w-4 h-4" />
          </Button>
        </div>
      )}

      {/* Current Segment Info */}
      {segments.length > 0 && selectedSegmentIndex < segments.length && (
        <Card className="p-3 bg-blue-50 border-blue-200">
          <div className="flex items-center justify-between mb-2">
            <span className="text-sm font-medium text-blue-800">
              Segment {selectedSegmentIndex + 1} of {segments.length}
            </span>
            <span className="text-xs text-blue-600">
              {Math.round((segments[selectedSegmentIndex]?.confidence || 0) * 100)}% confidence
            </span>
          </div>
          <p className="text-sm text-gray-800">
            {segments[selectedSegmentIndex]?.text || 'No text available'}
          </p>
        </Card>
      )}

      {/* Hidden audio element for playback */}
      <audio ref={audioRef} className="hidden" />
    </Card>
  );
}