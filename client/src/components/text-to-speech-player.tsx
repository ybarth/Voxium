import { useState, useEffect, useCallback } from "react";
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
  Zap
} from "lucide-react";
import { EnhancedSpeechEngine, type SpeedPreset } from "@/lib/enhanced-speech-engine";
import type { AudioSegment } from "@shared/schema";

interface TextToSpeechPlayerProps {
  segments: AudioSegment[];
  isVisible: boolean;
  onClose: () => void;
  onCurrentSegmentChange?: (segmentIndex: number) => void;
}

interface VoiceSettings {
  voiceId: string;
  rate: number;
  pitch: number;
  volume: number;
}

export default function TextToSpeechPlayer({ segments, isVisible, onClose, onCurrentSegmentChange }: TextToSpeechPlayerProps) {
  const [isPlaying, setIsPlaying] = useState(false);
  const [currentSegmentIndex, setCurrentSegmentIndex] = useState(0);
  const [availableVoices, setAvailableVoices] = useState<SpeechSynthesisVoice[]>([]);
  const [showSettings, setShowSettings] = useState(false);
  const [speechSynthesis, setSpeechSynthesis] = useState<SpeechSynthesis | null>(null);
  const [currentUtterance, setCurrentUtterance] = useState<SpeechSynthesisUtterance | null>(null);

  const [voiceSettings, setVoiceSettings] = useState<VoiceSettings>({
    voiceId: '',
    rate: 1.0,
    pitch: 1.0,
    volume: 0.8
  });

  // Initialize speech synthesis and load voices
  useEffect(() => {
    if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
      setSpeechSynthesis(window.speechSynthesis);
      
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
      };
    }
  }, []);

  // Stop current speech when component unmounts or becomes invisible
  useEffect(() => {
    if (!isVisible && speechSynthesis && isPlaying) {
      speechSynthesis.cancel();
      setIsPlaying(false);
      setCurrentUtterance(null);
    }
  }, [isVisible, speechSynthesis, isPlaying]);

  const speakSegment = useCallback((segmentIndex: number) => {
    if (!speechSynthesis || !segments[segmentIndex]) return;

    // Cancel any ongoing speech
    speechSynthesis.cancel();

    const segment = segments[segmentIndex];
    const utterance = new SpeechSynthesisUtterance(segment.text);
    
    // Find selected voice
    const selectedVoice = availableVoices.find(voice => voice.name === voiceSettings.voiceId);
    if (selectedVoice) {
      utterance.voice = selectedVoice;
    }

    // Apply voice settings
    utterance.rate = voiceSettings.rate;
    utterance.pitch = voiceSettings.pitch;
    utterance.volume = voiceSettings.volume;

    // Set up event handlers
    utterance.onstart = () => {
      setIsPlaying(true);
      setCurrentSegmentIndex(segmentIndex);
      onCurrentSegmentChange?.(segmentIndex);
    };

    utterance.onend = () => {
      setIsPlaying(false);
      setCurrentUtterance(null);
      
      // Auto-advance to next segment
      if (segmentIndex < segments.length - 1) {
        setTimeout(() => {
          speakSegment(segmentIndex + 1);
        }, 500); // Brief pause between segments
      }
    };

    utterance.onerror = (event) => {
      console.error('Speech synthesis error:', event);
      setIsPlaying(false);
      setCurrentUtterance(null);
    };

    setCurrentUtterance(utterance);
    speechSynthesis.speak(utterance);
  }, [speechSynthesis, segments, availableVoices, voiceSettings]);

  const handlePlay = () => {
    if (!isPlaying) {
      speakSegment(currentSegmentIndex);
    }
  };

  const handlePause = () => {
    if (speechSynthesis && isPlaying) {
      speechSynthesis.pause();
      setIsPlaying(false);
    }
  };

  const handleStop = () => {
    if (speechSynthesis) {
      speechSynthesis.cancel();
      setIsPlaying(false);
      setCurrentUtterance(null);
    }
  };

  const handlePrevious = () => {
    const prevIndex = Math.max(0, currentSegmentIndex - 1);
    setCurrentSegmentIndex(prevIndex);
    onCurrentSegmentChange?.(prevIndex);
    if (isPlaying) {
      speakSegment(prevIndex);
    }
  };

  const handleNext = () => {
    const nextIndex = Math.min(segments.length - 1, currentSegmentIndex + 1);
    setCurrentSegmentIndex(nextIndex);
    onCurrentSegmentChange?.(nextIndex);
    if (isPlaying) {
      speakSegment(nextIndex);
    }
  };

  const handleSegmentClick = (index: number) => {
    setCurrentSegmentIndex(index);
    onCurrentSegmentChange?.(index);
    if (isPlaying) {
      speakSegment(index);
    }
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

            {/* Speed Control */}
            <div>
              <label className="text-xs text-gray-600 mb-1 block">
                Speed: {voiceSettings.rate.toFixed(1)}x
              </label>
              <Slider
                value={[voiceSettings.rate]}
                onValueChange={handleRateChange}
                min={0.5}
                max={2.0}
                step={0.1}
                className="w-full"
              />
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
          </div>
        </Card>
      )}

      {/* Current Segment Display */}
      <Card className="mb-4 p-3 bg-white border border-gray-200">
        <div className="text-xs text-gray-500 mb-1">Currently reading:</div>
        <p className="text-sm text-gray-900 leading-relaxed">
          {currentSegment?.text || "No segment selected"}
        </p>
        <div className="flex items-center mt-2 space-x-2">
          <Badge 
            variant={currentSegment?.confidence >= 90 ? "default" : 
                    currentSegment?.confidence >= 75 ? "secondary" : "destructive"}
            className="text-xs"
          >
            {currentSegment?.confidence}% confidence
          </Badge>
        </div>
      </Card>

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

      {/* Segment Navigation */}
      <div className="space-y-2">
        <div className="text-xs text-gray-600 mb-2">Audio Segments:</div>
        <div className="max-h-40 overflow-y-auto space-y-1">
          {segments.map((segment, index) => (
            <div
              key={`tts-segment-${segment.id}-${index}`}
              onClick={() => handleSegmentClick(index)}
              className={`p-2 rounded-lg border cursor-pointer transition-all ${
                index === currentSegmentIndex
                  ? 'bg-blue-100 border-blue-300 shadow-sm'
                  : 'bg-gray-50 border-gray-200 hover:bg-gray-100'
              }`}
            >
              <div className="flex items-center justify-between">
                <span className="text-sm text-gray-900 truncate flex-1">
                  {segment.text}
                </span>
                <Badge 
                  variant={segment.confidence >= 90 ? "default" : 
                          segment.confidence >= 75 ? "secondary" : "destructive"}
                  className="text-xs ml-2"
                >
                  {segment.confidence}%
                </Badge>
              </div>
            </div>
          ))}
        </div>
      </div>
    </Card>
  );
}