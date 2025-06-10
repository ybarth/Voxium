import { useState, useEffect, useCallback, useRef } from "react";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Slider } from "@/components/ui/slider";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Badge } from "@/components/ui/badge";
import { 
  Play, 
  Pause, 
  Square, 
  SkipBack, 
  SkipForward, 
  Volume2,
  Settings,
  ChevronLeft,
  ChevronRight,
  Zap,
  Scissors,
  Merge,
  RotateCcw
} from "lucide-react";
import { EnhancedSpeechEngine, type SpeedPreset } from "@/lib/enhanced-speech-engine";
import type { AudioSegment } from "@shared/schema";

interface TextToSpeechPlayerProps {
  segments: AudioSegment[];
  isVisible: boolean;
  onClose: () => void;
  onCurrentSegmentChange?: (segmentIndex: number) => void;
  onSegmentsReorder?: (newSegments: AudioSegment[]) => void;
  onPlaySegmentBack?: (segmentIndex: number) => void;
  onReanalyzeSegment?: (segmentIndex: number) => void;
  currentSegmentIndex?: number;
}

interface VoiceSettings {
  voiceId: string;
  rate: number;
  pitch: number;
  volume: number;
}

export default function TextToSpeechPlayer({ segments, isVisible, onClose, onCurrentSegmentChange, onSegmentsReorder, onPlaySegmentBack, onReanalyzeSegment, currentSegmentIndex: externalCurrentSegmentIndex }: TextToSpeechPlayerProps) {
  const [isPlaying, setIsPlaying] = useState(false);
  const currentSegmentIndex = externalCurrentSegmentIndex ?? 0;
  const [availableVoices, setAvailableVoices] = useState<SpeechSynthesisVoice[]>([]);
  const [showSettings, setShowSettings] = useState(false);
  const [enhancedEngine, setEnhancedEngine] = useState<EnhancedSpeechEngine | null>(null);
  const [speedPresets] = useState<SpeedPreset[]>([]);
  const [showWPM, setShowWPM] = useState(false);
  const segmentRefs = useRef<(HTMLDivElement | null)[]>([]);

  const [voiceSettings, setVoiceSettings] = useState<VoiceSettings>({
    voiceId: '',
    rate: 6.0, // 900 WPM default (6x speed)
    pitch: 1.0,
    volume: 0.8
  });

  // Initialize enhanced speech engine and load voices
  useEffect(() => {
    if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
      // Initialize enhanced speech engine
      const engine = new EnhancedSpeechEngine();
      setEnhancedEngine(engine);
      
      const loadVoices = () => {
        const voices = window.speechSynthesis.getVoices();
        setAvailableVoices(voices);
        
        // Set default voice (prefer English voices)
        if (voices.length > 0 && !voiceSettings.voiceId) {
          const englishVoice = voices.find(voice => voice.lang.startsWith('en')) || voices[0];
          setVoiceSettings(prev => ({ ...prev, voiceId: englishVoice.name }));
        }
      };

      // Load voices immediately if available
      loadVoices();
      
      // Also listen for voiceschanged event (some browsers load voices asynchronously)
      window.speechSynthesis.addEventListener('voiceschanged', loadVoices);
      
      return () => {
        window.speechSynthesis.removeEventListener('voiceschanged', loadVoices);
        engine.stop();
      };
    }
  }, []);

  // Stop current speech when component unmounts or becomes invisible
  useEffect(() => {
    if (!isVisible && enhancedEngine && isPlaying) {
      enhancedEngine.stop();
      setIsPlaying(false);
    }
  }, [isVisible, enhancedEngine, isPlaying]);

  // Initialize refs array when segments change
  useEffect(() => {
    segmentRefs.current = segmentRefs.current.slice(0, segments.length);
  }, [segments.length]);

  // Auto-scroll to current segment whenever it changes
  useEffect(() => {
    if (segmentRefs.current[currentSegmentIndex]) {
      const currentSegmentElement = segmentRefs.current[currentSegmentIndex];
      if (currentSegmentElement) {
        currentSegmentElement.scrollIntoView({
          behavior: 'smooth',
          block: 'center',
          inline: 'nearest'
        });
      }
    }
  }, [currentSegmentIndex]);

  const speakSegment = useCallback(async (segmentIndex: number) => {
    if (!enhancedEngine || !segments[segmentIndex]) return;

    // Stop any ongoing speech
    enhancedEngine.stop();

    const segment = segments[segmentIndex];
    
    // Find selected voice
    const selectedVoice = availableVoices.find(voice => voice.name === voiceSettings.voiceId);
    
    // Set the speed on the enhanced engine
    enhancedEngine.setSpeed(voiceSettings.rate);

    try {
      setIsPlaying(true);
      onCurrentSegmentChange?.(segmentIndex);

      // Speak using enhanced engine with 6x speed support
      await enhancedEngine.speak(segment.text, selectedVoice);
      
      setIsPlaying(false);
      
      // Auto-advance to next segment
      if (segmentIndex < segments.length - 1) {
        setTimeout(() => {
          speakSegment(segmentIndex + 1);
        }, 500); // Brief pause between segments
      }
    } catch (error) {
      console.error('Speech synthesis error:', error);
      setIsPlaying(false);
    }
  }, [enhancedEngine, segments, availableVoices, voiceSettings, onCurrentSegmentChange]);

  const handlePlay = () => {
    if (!isPlaying) {
      speakSegment(currentSegmentIndex);
    }
  };

  const handlePause = () => {
    if (enhancedEngine && isPlaying) {
      enhancedEngine.pause();
      setIsPlaying(false);
    }
  };

  const handleStop = () => {
    if (enhancedEngine) {
      enhancedEngine.stop();
      setIsPlaying(false);
    }
  };

  const handlePrevious = () => {
    const prevIndex = Math.max(0, currentSegmentIndex - 1);
    onCurrentSegmentChange?.(prevIndex);
    
    if (isPlaying) {
      speakSegment(prevIndex);
    }
  };

  const handleNext = () => {
    const nextIndex = Math.min(segments.length - 1, currentSegmentIndex + 1);
    onCurrentSegmentChange?.(nextIndex);
    
    if (isPlaying) {
      speakSegment(nextIndex);
    }
  };

  const handleSegmentClick = (index: number) => {
    onCurrentSegmentChange?.(index);
    
    if (isPlaying) {
      speakSegment(index);
    }
  };

  const handleSplitSegment = (segmentIndex: number) => {
    if (!onSegmentsReorder) return;
    
    const segment = segments[segmentIndex];
    if (!segment) return;

    // Find best split point using simple heuristics
    const text = segment.text;
    const splitPoint = findBestSplitPoint(text);
    
    if (splitPoint > 0 && splitPoint < text.length) {
      const firstPart = text.substring(0, splitPoint).trim();
      const secondPart = text.substring(splitPoint).trim();
      
      if (firstPart && secondPart) {
        const newSegments = [...segments];
        const originalSegment = newSegments[segmentIndex];
        
        // Create two new segments
        const firstSegment: AudioSegment = {
          ...originalSegment,
          text: firstPart,
          id: Math.floor(Math.random() * 1000000)
        };
        
        const secondSegment: AudioSegment = {
          ...originalSegment,
          text: secondPart,
          id: Math.floor(Math.random() * 1000000) + 1,
          order: originalSegment.order + 1
        };
        
        // Replace original with split segments
        newSegments.splice(segmentIndex, 1, firstSegment, secondSegment);
        
        // Update order for subsequent segments
        const reorderedSegments = newSegments.map((seg, idx) => ({
          ...seg,
          order: idx
        }));
        
        onSegmentsReorder(reorderedSegments);
      }
    }
  };

  const handleMergeWithNext = (segmentIndex: number) => {
    if (!onSegmentsReorder || segmentIndex >= segments.length - 1) return;
    
    const newSegments = [...segments];
    const currentSegment = newSegments[segmentIndex];
    const nextSegment = newSegments[segmentIndex + 1];
    
    if (currentSegment && nextSegment) {
      const mergedSegment: AudioSegment = {
        ...currentSegment,
        text: `${currentSegment.text} ${nextSegment.text}`.trim(),
        id: Math.floor(Math.random() * 1000000)
      };
      
      // Replace both segments with merged one
      newSegments.splice(segmentIndex, 2, mergedSegment);
      
      // Update order
      const reorderedSegments = newSegments.map((seg, idx) => ({
        ...seg,
        order: idx
      }));
      
      onSegmentsReorder(reorderedSegments);
      
      // Adjust current index if needed
      if (currentSegmentIndex >= segmentIndex) {
        onCurrentSegmentChange?.(Math.max(0, currentSegmentIndex - 1));
      }
    }
  };

  const handleMergeWithPrevious = (segmentIndex: number) => {
    if (!onSegmentsReorder || segmentIndex <= 0) return;
    
    const newSegments = [...segments];
    const previousSegment = newSegments[segmentIndex - 1];
    const currentSegment = newSegments[segmentIndex];
    
    if (previousSegment && currentSegment) {
      const mergedSegment: AudioSegment = {
        ...previousSegment,
        text: `${previousSegment.text} ${currentSegment.text}`.trim(),
        id: Math.floor(Math.random() * 1000000)
      };
      
      // Replace both segments with merged one
      newSegments.splice(segmentIndex - 1, 2, mergedSegment);
      
      // Update order
      const reorderedSegments = newSegments.map((seg, idx) => ({
        ...seg,
        order: idx
      }));
      
      onSegmentsReorder(reorderedSegments);
      
      // Adjust current index
      if (currentSegmentIndex >= segmentIndex) {
        onCurrentSegmentChange?.(Math.max(0, currentSegmentIndex - 1));
      }
    }
  };

  const findBestSplitPoint = (text: string): number => {
    const sentenceMarkers = /[.!?]\s+/g;
    const clauseMarkers = /[,;:]\s+/g;
    
    let match;
    const boundaries: number[] = [];
    
    // Find sentence boundaries
    while ((match = sentenceMarkers.exec(text)) !== null) {
      boundaries.push(match.index + match[0].length);
    }
    
    // If no sentence boundaries, find clause boundaries
    if (boundaries.length === 0) {
      while ((match = clauseMarkers.exec(text)) !== null) {
        boundaries.push(match.index + match[0].length);
      }
    }
    
    // If still no boundaries, split at roughly the middle
    if (boundaries.length === 0) {
      const words = text.split(' ');
      if (words.length > 2) {
        const midPoint = Math.floor(words.length / 2);
        return words.slice(0, midPoint).join(' ').length + 1;
      }
    }
    
    // Return the boundary closest to the middle
    if (boundaries.length > 0) {
      const middle = text.length / 2;
      return boundaries.reduce((closest, boundary) => {
        return Math.abs(boundary - middle) < Math.abs(closest - middle) ? boundary : closest;
      });
    }
    
    return Math.floor(text.length / 2);
  };

  const handleVoiceChange = (voiceName: string) => {
    setVoiceSettings(prev => ({ ...prev, voiceId: voiceName }));
  };

  const handleRateChange = (value: number[]) => {
    setVoiceSettings(prev => ({ ...prev, rate: value[0] }));
  };

  const handlePitchChange = (value: number[]) => {
    setVoiceSettings(prev => ({ ...prev, pitch: value[0] }));
  };

  const handleVolumeChange = (value: number[]) => {
    setVoiceSettings(prev => ({ ...prev, volume: value[0] }));
  };

  const handlePlaySegmentBack = (segmentIndex: number) => {
    if (onPlaySegmentBack) {
      onPlaySegmentBack(segmentIndex);
    }
  };

  const handleReanalyzeSegment = (segmentIndex: number) => {
    if (onReanalyzeSegment) {
      onReanalyzeSegment(segmentIndex);
    }
  };

  // Calculate background color based on confidence level (bright silver to dark grey gradient)
  const getConfidenceBackgroundColor = (confidence: number) => {
    // Normalize confidence to 0-1 range
    const normalizedConfidence = Math.max(0, Math.min(100, confidence)) / 100;
    
    // Calculate RGB values for extreme contrast: bright silver to dark grey
    // Bright Silver: rgb(220, 220, 220) - Dark Grey: rgb(80, 80, 80)
    const brightSilverValue = 220;
    const darkGreyValue = 80;
    const colorValue = Math.round(darkGreyValue + (brightSilverValue - darkGreyValue) * normalizedConfidence);
    
    return `rgb(${colorValue}, ${colorValue}, ${colorValue})`;
  };

  // WPM conversion utilities (assuming base reading speed of 150 WPM)
  const BASE_WPM = 150;
  const speedToWPM = (speed: number) => Math.round(speed * BASE_WPM);
  const wpmToSpeed = (wpm: number) => wpm / BASE_WPM;
  
  const formatSpeedDisplay = (speed: number) => {
    if (showWPM) {
      return `${speedToWPM(speed)} WPM`;
    }
    return `${speed.toFixed(1)}x`;
  };

  const getSpeedLabel = (speed: number) => {
    if (showWPM) {
      const wpm = speedToWPM(speed);
      if (wpm >= 900) return 'ULTRA';
      if (wpm >= 600) return 'FAST';
      if (wpm >= 300) return 'QUICK';
      return 'NORMAL';
    }
    return speed >= 6.0 ? 'MAX' : 
           speed >= 4.0 ? 'ULTRA' : 
           speed >= 3.0 ? 'FAST' : 
           speed >= 2.0 ? 'QUICK' : 'NORMAL';
  };

  // Keyboard shortcuts for speed control
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if (!isVisible || showSettings) return;
      
      // Only trigger if not typing in an input field
      if (e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement) return;
      
      switch (e.key) {
        case 'ArrowUp':
          if (e.ctrlKey || e.metaKey) {
            e.preventDefault();
            const newSpeed = Math.min(voiceSettings.rate + 0.25, 6.0);
            setVoiceSettings(prev => ({ ...prev, rate: newSpeed }));
          }
          break;
        case 'ArrowDown':
          if (e.ctrlKey || e.metaKey) {
            e.preventDefault();
            const newSpeed = Math.max(voiceSettings.rate - 0.25, 0.5);
            setVoiceSettings(prev => ({ ...prev, rate: newSpeed }));
          }
          break;
        case '1':
        case '2':
        case '3':
        case '4':
        case '5':
        case '6':
          if (e.altKey) {
            e.preventDefault();
            const speed = parseInt(e.key);
            setVoiceSettings(prev => ({ ...prev, rate: speed }));
          }
          break;
        case ' ':
          e.preventDefault();
          if (isPlaying) {
            handlePause();
          } else {
            handlePlay();
          }
          break;
        case 'Escape':
          e.preventDefault();
          handleStop();
          break;
      }
    };

    document.addEventListener('keydown', handleKeyDown);
    return () => document.removeEventListener('keydown', handleKeyDown);
  }, [isVisible, showSettings, voiceSettings.rate, isPlaying]);

  if (!isVisible || segments.length === 0) {
    return null;
  }

  const currentSegment = segments[currentSegmentIndex];

  return (
    <Card className="p-3 bg-gradient-to-br from-blue-50 to-purple-50 border-blue-200">
      <div className="flex items-center justify-between mb-3">
        <div className="flex items-center space-x-2">
          <Volume2 className="w-4 h-4 text-blue-600" />
          <h3 className="text-sm font-medium text-gray-900">Text-to-Speech</h3>
          <Badge variant="secondary" className="text-xs">
            {currentSegmentIndex + 1} / {segments.length}
          </Badge>
        </div>
        <div className="flex items-center space-x-2">
          <Button
            variant="ghost"
            size="sm"
            onClick={() => setShowSettings(!showSettings)}
            className="text-gray-600"
          >
            <Settings className="w-4 h-4" />
          </Button>
          <Button
            variant="ghost"
            size="sm"
            onClick={onClose}
            className="text-gray-600"
          >
            ×
          </Button>
        </div>
      </div>

      {/* Settings Panel */}
      {showSettings && (
        <Card className="mb-4 p-3 bg-white border border-gray-200">
          <h4 className="text-sm font-medium mb-3">Voice Settings</h4>
          
          {/* Voice Selection */}
          <div className="space-y-3">
            <div>
              <label className="text-xs text-gray-600 mb-1 block">Voice</label>
              <Select value={voiceSettings.voiceId} onValueChange={handleVoiceChange}>
                <SelectTrigger className="w-full">
                  <SelectValue placeholder="Select a voice" />
                </SelectTrigger>
                <SelectContent>
                  {availableVoices.map((voice) => (
                    <SelectItem key={voice.name} value={voice.name}>
                      {voice.name} ({voice.lang})
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            </div>

            {/* Enhanced Speed Control */}
            <div>
              <div className="flex items-center justify-between mb-2">
                <div className="flex items-center space-x-2">
                  <label className="text-xs text-gray-600">
                    Speed: {formatSpeedDisplay(voiceSettings.rate)}
                  </label>
                  <Button
                    variant="ghost"
                    size="sm"
                    onClick={() => setShowWPM(!showWPM)}
                    className="text-xs px-2 py-1 h-5 text-blue-600 hover:text-blue-700"
                    title={`Switch to ${showWPM ? 'multiplier' : 'WPM'} view`}
                  >
                    {showWPM ? 'x' : 'WPM'}
                  </Button>
                </div>
                <div className="flex items-center space-x-1">
                  <Zap className="w-3 h-3 text-amber-500" />
                  <span className="text-xs text-amber-600 font-medium">
                    {getSpeedLabel(voiceSettings.rate)}
                  </span>
                </div>
              </div>
              
              {/* Speed Slider with 6x support */}
              <Slider
                value={[voiceSettings.rate]}
                onValueChange={handleRateChange}
                min={0.5}
                max={6.0}
                step={0.25}
                className="w-full mb-2"
              />
              
              {/* Speed Presets */}
              <div className="grid grid-cols-4 gap-1 mt-2">
                {enhancedEngine?.getSpeedPresets().map((preset) => (
                  <Button
                    key={preset.value}
                    variant={Math.abs(voiceSettings.rate - preset.value) < 0.1 ? "default" : "outline"}
                    size="sm"
                    className={`text-xs p-1 h-6 ${preset.value === 6.0 ? 'bg-gradient-to-r from-red-500 to-orange-500 text-white hover:from-red-600 hover:to-orange-600' : ''}`}
                    onClick={() => setVoiceSettings(prev => ({ ...prev, rate: preset.value }))}
                    title={`${preset.description} (${showWPM ? speedToWPM(preset.value) + ' WPM' : preset.value + 'x'})`}
                  >
                    {showWPM ? speedToWPM(preset.value) : `${preset.value}x`}
                  </Button>
                ))}
              </div>
              
              {/* Speed warning for ultra-high speeds */}
              {voiceSettings.rate >= 4.0 && (
                <div className="mt-2 p-2 bg-amber-50 border border-amber-200 rounded text-xs text-amber-700">
                  <div className="flex items-center space-x-1">
                    <Zap className="w-3 h-3" />
                    <span className="font-medium">
                      Ultra-High Speed {showWPM ? `(${speedToWPM(voiceSettings.rate)} WPM)` : `(${voiceSettings.rate.toFixed(1)}x)`}
                    </span>
                  </div>
                  <div className="mt-1">
                    Requires advanced processing. Best for experienced speed readers.
                  </div>
                </div>
              )}
              
              {/* WPM Reference Guide */}
              {showWPM && (
                <div className="mt-2 p-2 bg-blue-50 border border-blue-200 rounded text-xs text-blue-700">
                  <div className="font-medium mb-1">WPM Reference</div>
                  <div className="space-y-1">
                    <div>150 WPM: Average reading speed</div>
                    <div>300 WPM: Fast reader</div>
                    <div>600 WPM: Speed reader</div>
                    <div>900 WPM: Expert level</div>
                  </div>
                </div>
              )}
            </div>

            {/* Pitch Control */}
            <div>
              <label className="text-xs text-gray-600 mb-1 block">
                Pitch: {voiceSettings.pitch.toFixed(1)}
              </label>
              <Slider
                value={[voiceSettings.pitch]}
                onValueChange={handlePitchChange}
                min={0.5}
                max={2.0}
                step={0.1}
                className="w-full"
              />
            </div>

            {/* Volume Control */}
            <div>
              <label className="text-xs text-gray-600 mb-1 block">
                Volume: {Math.round(voiceSettings.volume * 100)}%
              </label>
              <Slider
                value={[voiceSettings.volume]}
                onValueChange={handleVolumeChange}
                min={0.1}
                max={1.0}
                step={0.1}
                className="w-full"
              />
            </div>
            
            {/* Keyboard Shortcuts Help */}
            <div className="mt-4 p-3 bg-gray-50 border border-gray-200 rounded text-xs">
              <h5 className="font-medium text-gray-700 mb-2">Keyboard Shortcuts</h5>
              <div className="grid grid-cols-2 gap-2 text-gray-600">
                <div>Space: Play/Pause</div>
                <div>Esc: Stop</div>
                <div>Ctrl+↑: Speed Up</div>
                <div>Ctrl+↓: Speed Down</div>
                <div>Alt+1-6: Quick Speed</div>
                <div>←/→: Navigate</div>
              </div>
              <div className="mt-2 pt-2 border-t border-gray-300">
                <div className="text-gray-500">
                  Click "{showWPM ? 'x' : 'WPM'}" button to toggle between {showWPM ? 'multiplier' : 'WPM'} and {showWPM ? 'WPM' : 'multiplier'} display
                </div>
              </div>
            </div>
          </div>
        </Card>
      )}



      {/* Playback Controls */}
      <div className="flex items-center justify-center space-x-4 mb-4">
        <Button
          variant="outline"
          size="sm"
          onClick={handlePrevious}
          disabled={currentSegmentIndex === 0}
          className="w-10 h-10 rounded-full"
        >
          <SkipBack className="w-4 h-4" />
        </Button>

        <Button
          variant="outline"
          size="sm"
          onClick={handlePrevious}
          disabled={currentSegmentIndex === 0}
          className="w-8 h-8 rounded-full"
        >
          <ChevronLeft className="w-3 h-3" />
        </Button>

        {!isPlaying ? (
          <Button
            onClick={handlePlay}
            size="lg"
            className="w-12 h-12 rounded-full bg-blue-600 hover:bg-blue-700"
          >
            <Play className="w-5 h-5 ml-1" />
          </Button>
        ) : (
          <Button
            onClick={handlePause}
            size="lg"
            className="w-12 h-12 rounded-full bg-blue-600 hover:bg-blue-700"
          >
            <Pause className="w-5 h-5" />
          </Button>
        )}

        <Button
          variant="outline"
          size="sm"
          onClick={handleStop}
          className="w-10 h-10 rounded-full"
        >
          <Square className="w-4 h-4" />
        </Button>

        <Button
          variant="outline"
          size="sm"
          onClick={handleNext}
          disabled={currentSegmentIndex === segments.length - 1}
          className="w-8 h-8 rounded-full"
        >
          <ChevronRight className="w-3 h-3" />
        </Button>

        <Button
          variant="outline"
          size="sm"
          onClick={handleNext}
          disabled={currentSegmentIndex === segments.length - 1}
          className="w-10 h-10 rounded-full"
        >
          <SkipForward className="w-4 h-4" />
        </Button>
      </div>

      {/* Audio Segments with Current Segment Highlight */}
      <Card className="p-3 bg-white border border-gray-200">
        <div className="flex items-center justify-between mb-3">
          <div className="text-xs text-gray-600">Audio Segments:</div>
          <div className="text-xs text-gray-500">
            Currently reading: Segment {currentSegmentIndex + 1}
          </div>
        </div>
        <div className="space-y-1">
          {segments.map((segment, index) => (
            <div
              key={`tts-segment-${segment.id}-${index}`}
              ref={(el) => (segmentRefs.current[index] = el)}
              className={`p-3 rounded-lg border transition-all ${
                index === currentSegmentIndex
                  ? 'border-blue-300 shadow-sm ring-1 ring-blue-200'
                  : 'border-gray-300 hover:brightness-110'
              }`}
              style={{
                backgroundColor: index === currentSegmentIndex 
                  ? '#dbeafe' // Light blue for current segment
                  : getConfidenceBackgroundColor(segment.confidence)
              }}
            >
              {/* Current segment gets special treatment */}
              {index === currentSegmentIndex && (
                <div className="text-xs text-blue-600 font-medium mb-2 flex items-center gap-1">
                  <div className="w-2 h-2 bg-blue-500 rounded-full animate-pulse"></div>
                  Currently Reading
                </div>
              )}
              
              <div className="flex items-start justify-between gap-2">
                <span 
                  className={`text-sm flex-1 cursor-pointer leading-relaxed ${
                    index === currentSegmentIndex 
                      ? 'text-gray-900 font-medium' 
                      : 'text-gray-700'
                  }`}
                  onClick={() => handleSegmentClick(index)}
                >
                  {segment.text}
                </span>
                <div className="flex items-center gap-1 flex-shrink-0">
                  <span className="text-xs text-gray-600 font-medium px-2 py-1 bg-white/70 rounded">
                    {segment.confidence}%
                  </span>
                  {/* Primary action buttons */}
                  <Button
                    variant="ghost"
                    size="sm"
                    onClick={(e) => {
                      e.stopPropagation();
                      if (onPlaySegmentBack) {
                        onPlaySegmentBack(index);
                      }
                    }}
                    className="w-6 h-6 p-0 text-black hover:text-white hover:bg-black"
                    title="Play segment back"
                  >
                    <Play className="w-3 h-3" />
                  </Button>
                  <Button
                    variant="ghost"
                    size="sm"
                    onClick={(e) => {
                      e.stopPropagation();
                      if (onReanalyzeSegment) {
                        onReanalyzeSegment(index);
                      }
                    }}
                    className="w-6 h-6 p-0 text-black hover:text-white hover:bg-black"
                    title="Reanalyze segment"
                  >
                    <RotateCcw className="w-3 h-3" />
                  </Button>
                  {/* Edit buttons */}
                  <Button
                    variant="ghost"
                    size="sm"
                    onClick={(e) => {
                      e.stopPropagation();
                      handleSplitSegment(index);
                    }}
                    className="w-6 h-6 p-0 text-black hover:text-white hover:bg-black"
                    title="Split segment"
                  >
                    <Scissors className="w-3 h-3" />
                  </Button>
                  {index < segments.length - 1 && (
                    <Button
                      variant="ghost"
                      size="sm"
                      onClick={(e) => {
                        e.stopPropagation();
                        handleMergeWithNext(index);
                      }}
                      className="w-6 h-6 p-0 text-black hover:text-white hover:bg-black"
                      title="Merge with next"
                    >
                      <Merge className="w-3 h-3" />
                    </Button>
                  )}
                </div>
              </div>
            </div>
          ))}
        </div>
      </Card>
    </Card>
  );
}