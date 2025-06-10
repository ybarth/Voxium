import { useState, useEffect, useRef } from "react";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { Skeleton } from "@/components/ui/skeleton";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Mic, Square, Play, Pause, Upload, FileAudio, ChevronDown, Eye, EyeOff, Settings } from "lucide-react";
import useAudioRecorder from "@/hooks/use-audio-recorder";
import { useAudioSegmentManager } from "@/hooks/use-audio-segment-manager";
import FileUpload from "@/components/file-upload";
import ChunkingParameters from "@/components/chunking-parameters";
import LiveAudioVisualization from "@/components/live-audio-visualization";
import TextToSpeechPlayer from "@/components/text-to-speech-player";
import AudioTimeline from "@/components/audio-timeline";
import CustomAudioTimeline from "@/components/custom-audio-timeline";
import AudioWaveformView from "@/components/audio-waveform-view";
import ViewSwitcher, { type ViewMode } from "@/components/view-switcher";
import { formatDuration } from "@/lib/audio-utils";
import { ChunkAnalyzer } from "@/lib/chunk-analyzer";
import { ChunkingProcessor, DEFAULT_CHUNKING_CONFIG, type ChunkingConfig } from "@/lib/chunking-config";
import type { AudioSegment } from "@shared/schema";

interface AudioRecorderProps {
  onSendMessage: (content: string, audioSegments?: AudioSegment[]) => void;
  disabled?: boolean;
}

interface TranscriptionResult {
  text: string;
  segments?: AudioSegment[];
}

export default function AudioRecorder({ onSendMessage, disabled }: AudioRecorderProps) {
  const {
    isRecording,
    isPaused,
    audioLevel,
    duration,
    startRecording,
    stopRecording,
    pauseRecording,
    resumeRecording,
    resetRecording,
    liveSegments,
    audioBlob: hookAudioBlob
  } = useAudioRecorder();

  const {
    audioSlices,
    isSlicing,
    isPlayingSegment,
    loadAudio,
    updateSegments,
    playSegment,
    stopPlayback,
    getSegmentAudio,
    error: audioSlicingError
  } = useAudioSegmentManager();

  const [transcription, setTranscription] = useState<TranscriptionResult | null>(null);
  const [isTranscribing, setIsTranscribing] = useState(false);
  const [recordingError, setRecordingError] = useState<string | null>(null);
  const [selectedFile, setSelectedFile] = useState<File | null>(null);
  const [inputMode, setInputMode] = useState<'record' | 'upload'>('record');
  const [allSegments, setAllSegments] = useState<AudioSegment[]>([]);
  const [combinedText, setCombinedText] = useState("");
  const [isAppendMode, setIsAppendMode] = useState(false);
  const [appendHistory, setAppendHistory] = useState<string[]>([]);

  const [timelineCursorPosition, setTimelineCursorPosition] = useState<number>(0);
  const [isPlayingFromCursor, setIsPlayingFromCursor] = useState(false);
  const [insertionType, setInsertionType] = useState<'at' | 'before' | 'after'>('at');
  const [chunkingConfig, setChunkingConfig] = useState<ChunkingConfig>(DEFAULT_CHUNKING_CONFIG);
  const [chunkingProcessor] = useState(() => new ChunkingProcessor(chunkingConfig));
  
  // Dual view system state
  const [currentView, setCurrentView] = useState<ViewMode>('chunks');
  const [selectedSegmentIndex, setSelectedSegmentIndex] = useState<number>(0);
  
  // Visibility state for interface sections
  const [showInterfaceControls, setShowInterfaceControls] = useState(false);
  const [showRecordingTabs, setShowRecordingTabs] = useState(true);
  const [showVoiceRecording, setShowVoiceRecording] = useState(true);
  const [showViewSection, setShowViewSection] = useState(true);
  const [showChunkingParams, setShowChunkingParams] = useState(false);
  
  // Text-to-speech state
  const [speechPlayerVisible, setSpeechPlayerVisible] = useState(false);
  const [currentSpeechSegments, setCurrentSpeechSegments] = useState<AudioSegment[]>([]);
  const [currentSegmentIndex, setCurrentSegmentIndex] = useState(0);
  
  // Ref for scrollable area to enable keyboard navigation
  const scrollableAreaRef = useRef<HTMLDivElement>(null);
  
  // Use audio blob from hook, but maintain local state for file uploads
  const audioBlob = hookAudioBlob || selectedFile;

  const chunkAnalyzer = new ChunkAnalyzer();

  const transcribeAudio = async (blob: Blob, filename?: string) => {
    setIsTranscribing(true);
    setRecordingError(null);

    try {
      const formData = new FormData();
      formData.append('audio', blob, filename || 'recording.webm');

      const response = await fetch('/api/transcribe-audio', {
        method: 'POST',
        body: formData,
      });

      if (!response.ok) {
        const errorData = await response.json();
        throw new Error(errorData.message || 'Transcription failed');
      }

      const result = await response.json();
      
      // Handle new transcription with insertion support
      const newText = result.text;
      const newSegments = result.segments || [];
      
      let updatedSegments: AudioSegment[];
      let appendedText: string;
      
      if (isAppendMode && allSegments.length > 0) {
        // Calculate insertion point based on cursor position and insertion type
        let insertIndex = timelineCursorPosition;
        
        if (insertionType === 'before') {
          insertIndex = Math.max(0, timelineCursorPosition);
        } else if (insertionType === 'after') {
          insertIndex = Math.min(allSegments.length, timelineCursorPosition + 1);
        } else { // 'at' - replace
          insertIndex = timelineCursorPosition;
        }
        
        const insertedSegments = newSegments.map((seg: AudioSegment, index: number) => ({
          ...seg,
          id: `${Date.now()}-${index}`,
          segmentIndex: insertIndex + index,
          isInserted: true,
          insertionType: insertionType
        }));
        
        if (insertionType === 'at' && timelineCursorPosition < allSegments.length) {
          // Replace the segment at cursor position
          updatedSegments = [
            ...allSegments.slice(0, insertIndex),
            ...insertedSegments,
            ...allSegments.slice(insertIndex + 1)
          ];
        } else {
          // Insert at position (before or after)
          updatedSegments = [
            ...allSegments.slice(0, insertIndex),
            ...insertedSegments,
            ...allSegments.slice(insertIndex)
          ];
        }
        
        // Update segment indices
        updatedSegments = updatedSegments.map((seg, index) => ({
          ...seg,
          segmentIndex: index
        }));
        
        appendedText = updatedSegments.map(seg => seg.text.trim()).join(' ');
        
        // Add to append history
        setAppendHistory(prev => [...prev, `${insertionType} ${insertIndex}: ${newText}`]);
        console.log(`Appended at ${insertionType} position ${insertIndex}:`, newText);
      } else {
        // First transcription or not in append mode
        const insertedSegments = newSegments.map((seg: AudioSegment, index: number) => ({
          ...seg,
          id: `${Date.now()}-${index}`,
          segmentIndex: index
        }));
        
        updatedSegments = [...allSegments, ...newSegments.map((seg: AudioSegment, index: number) => ({
          ...seg,
          id: `${Date.now()}-${index}`,
          segmentIndex: allSegments.length + index
        }))];
        
        appendedText = updatedSegments.map(seg => seg.text.trim()).join(' ');
        
        if (isAppendMode) {
          setAppendHistory(prev => [...prev, `Initial: ${newText}`]);
        }
      }
      
      // Store all segments for reprocessing
      setAllSegments(updatedSegments);
      setCombinedText(appendedText);
      
      // Use chunking processor for intelligent segmentation
      const processedSegments = chunkingProcessor.processSegments(updatedSegments, appendedText);
      
      setTranscription({
        text: processedSegments.map(seg => seg.text.trim()).join(' '),
        segments: processedSegments
      });
      
      // Turn off append mode after successful transcription
      setIsAppendMode(false);
      
      // Auto-hide voice recording after successful transcription
      setShowVoiceRecording(false);
      
      console.log('Transcription completed:', {
        segments: processedSegments.length,
        appendMode: isAppendMode,
        insertionType: insertionType,
        cursorPosition: timelineCursorPosition
      });

      // Load and slice audio for precise segment playback
      if (blob) {
        try {
          await loadAudio(blob);
          await updateSegments(processedSegments);
        } catch (error) {
          console.error('Failed to process audio segments:', error);
        }
      }
      
    } catch (error) {
      setRecordingError(error instanceof Error ? error.message : 'Transcription failed');
      console.error('Transcription error:', error);
    } finally {
      setIsTranscribing(false);
    }
  };

  const handleStartRecording = async () => {
    try {
      setRecordingError(null);
      await startRecording();
    } catch (error) {
      setRecordingError(error instanceof Error ? error.message : 'Failed to start recording');
    }
  };

  const handleStopRecording = async () => {
    try {
      setRecordingError(null);
      const blob = await stopRecording();
      if (blob) {
        await transcribeAudio(blob);
        // Auto-switch to chunks view when transcription is complete
        setCurrentView('chunks');
      }
    } catch (error) {
      setRecordingError(error instanceof Error ? error.message : 'Failed to stop recording');
    }
  };

  const handleFileSelect = (file: File) => {
    setSelectedFile(file);
    setTranscription(null);
    setRecordingError(null);
  };

  const transcribeUploadedFile = async () => {
    if (!selectedFile) return;
    await transcribeAudio(selectedFile, selectedFile.name);
  };

  const handleReanalyzeTranscription = async () => {
    if (!transcription?.segments) return;

    // Use chunking processor to reanalyze
    const reanalyzedSegments = chunkingProcessor.processSegments(
      transcription.segments, 
      transcription.text
    );

    setTranscription({
      text: reanalyzedSegments.map(seg => seg.text.trim()).join(' '),
      segments: reanalyzedSegments
    });

    // Update audio slices to match reanalyzed segments
    try {
      await updateSegments(reanalyzedSegments);
    } catch (error) {
      console.error('Failed to update audio segments after reanalysis:', error);
    }
  };

  const handleSendMessage = () => {
    if (transcription) {
      onSendMessage(transcription.text, transcription.segments);
      handleClearAll();
    }
  };

  const handleClearAll = () => {
    setTranscription(null);
    setAllSegments([]);
    setCombinedText("");
    setSelectedFile(null);
    setIsAppendMode(false);
    setAppendHistory([]);
    setTimelineCursorPosition(0);
    setIsPlayingFromCursor(false);
    resetRecording();
    
    // Show voice recording window if it's hidden
    if (!showVoiceRecording) {
      setShowVoiceRecording(true);
    }
  };

  const handleSegmentsReorder = async (newSegments: AudioSegment[]) => {
    if (!transcription) return;
    
    setTranscription({
      ...transcription,
      segments: newSegments,
      text: newSegments.map(seg => seg.text.trim()).join(' ')
    });
    
    // Update audio slices to match new segment order
    try {
      await updateSegments(newSegments);
    } catch (error) {
      console.error('Failed to update audio segments after reorder:', error);
    }
  };

  const handleInsertAt = (position: number) => {
    setTimelineCursorPosition(position);
    setIsAppendMode(true);
    setTranscription(null);
    console.log('Insert at timeline position:', position);
  };

  const handleChunkingConfigChange = async (newConfig: ChunkingConfig) => {
    setChunkingConfig(newConfig);
    chunkingProcessor.updateConfig(newConfig);
    
    // Use the original segments for reprocessing to avoid corrupted state
    if (transcription && allSegments.length > 0) {
      console.log('Reprocessing from original segments:', allSegments.length);
      const reprocessedSegments = chunkingProcessor.processSegments(
        allSegments, 
        combinedText || transcription.text
      );
      
      setTranscription({
        text: reprocessedSegments.map(seg => seg.text).join(' '),
        segments: reprocessedSegments
      });
      
      console.log('Chunking config changed, reprocessed segments:', reprocessedSegments.length);

      // Update audio slices to match new chunking configuration
      try {
        await updateSegments(reprocessedSegments);
      } catch (error) {
        console.error('Failed to update audio segments after chunking config change:', error);
      }
    }
  };

  const handleTimelinePlayFromPosition = (position: number) => {
    setTimelineCursorPosition(position);
    setIsPlayingFromCursor(true);
    console.log('Timeline play from position:', position);
  };

  // Dual view system handlers
  const handleViewChange = (view: ViewMode) => {
    setCurrentView(view);
    console.log('Switched to view:', view);
  };

  const handleTextToSpeechSegmentChange = (segmentIndex: number) => {
    setCurrentSegmentIndex(segmentIndex);
  };

  // Reset current segment index when transcription changes
  useEffect(() => {
    if (transcription?.segments && transcription.segments.length > 0) {
      setCurrentSegmentIndex(0);
      // Auto-focus the scrollable area for keyboard navigation
      setTimeout(() => {
        scrollableAreaRef.current?.focus();
      }, 100);
    }
  }, [transcription?.segments?.length]);

  const handleOpenTextToSpeech = () => {
    if (transcription?.segments && transcription.segments.length > 0) {
      setCurrentSpeechSegments(transcription.segments);
      setSpeechPlayerVisible(true);
    }
  };

  const handlePlaySegmentBack = async (segmentIndex?: number) => {
    if (!transcription?.segments || transcription.segments.length === 0) {
      console.warn('No segments available for playback');
      return;
    }

    // Use provided index or fall back to current segment
    const targetIndex = segmentIndex !== undefined ? segmentIndex : currentSegmentIndex;
    const currentSegment = transcription.segments[targetIndex];
    if (!currentSegment) {
      console.warn('No segment selected for playback');
      return;
    }

    try {
      // Use the audio segment manager for precise playback
      await playSegment(currentSegment.id.toString());
      console.log(`Playing segment ${targetIndex + 1}: "${currentSegment.text}" (${currentSegment.startTime}s - ${currentSegment.endTime}s)`);
    } catch (error) {
      console.error('Error playing segment audio:', error);
    }
  };

  const handleSegmentSelect = (segmentIndex: number) => {
    setSelectedSegmentIndex(segmentIndex);
    setTimelineCursorPosition(segmentIndex);
    console.log('Selected segment:', segmentIndex);
  };

  const handleReanalyzeSegment = (segmentIndex: number) => {
    if (!transcription?.segments) {
      console.log('No segments available for reanalysis');
      return;
    }

    console.log('Reanalyzing segment:', segmentIndex);
    // Trigger a reanalysis of the entire transcription with current chunking settings
    handleReanalyzeTranscription();
  };

  const handleWaveformPlayFromPosition = (position: number) => {
    console.log('Waveform play from position:', position);
  };

  const handleWaveformInsertAt = (position: number, insertType: 'replace' | 'between') => {
    console.log('Waveform insert at position:', position, 'type:', insertType);
    
    if (insertType === 'replace') {
      setTimelineCursorPosition(position);
      setInsertionType('at');
    } else {
      setTimelineCursorPosition(position);
      setInsertionType('after');
    }
    
    setIsAppendMode(true);
    setTranscription(null);
  };

  return (
    <div className="flex flex-col h-full space-y-4">
      {/* Interface Visibility Controls */}
      {!showInterfaceControls ? (
        /* Single toggle button when controls are hidden */
        <div className="flex justify-start">
          <Button
            variant="ghost"
            size="sm"
            onClick={() => setShowInterfaceControls(true)}
            className="h-8 px-3 flex items-center space-x-2 bg-muted/40 hover:bg-muted/60 border border-muted"
            title="Open interface controls"
          >
            <Settings className="h-3 w-3" />
            <Eye className="h-3 w-3" />
            <span className="text-xs">Controls</span>
          </Button>
        </div>
      ) : (
        /* Full controls bar when expanded */
        <div className="flex items-center justify-between space-x-2 p-2 bg-muted/30 rounded-lg">
          <div className="flex items-center space-x-2">
            <span className="text-xs text-muted-foreground">Interface Controls:</span>
            
            <Button
              variant="ghost"
              size="sm"
              onClick={() => setShowRecordingTabs(!showRecordingTabs)}
              className="h-6 w-6 p-0"
              title={showRecordingTabs ? "Hide Live/Upload tabs" : "Show Live/Upload tabs"}
            >
              {showRecordingTabs ? <Eye className="h-3 w-3" /> : <EyeOff className="h-3 w-3" />}
            </Button>
            <span className="text-xs text-muted-foreground">Live/Upload</span>
            
            <Button
              variant="ghost"
              size="sm"
              onClick={() => setShowVoiceRecording(!showVoiceRecording)}
              className="h-6 w-6 p-0"
              title={showVoiceRecording ? "Hide voice recording" : "Show voice recording"}
            >
              {showVoiceRecording ? <Eye className="h-3 w-3" /> : <EyeOff className="h-3 w-3" />}
            </Button>
            <span className="text-xs text-muted-foreground">Recording</span>
            
            <Button
              variant="ghost"
              size="sm"
              onClick={() => setShowViewSection(!showViewSection)}
              className="h-6 w-6 p-0"
              title={showViewSection ? "Hide view section" : "Show view section"}
            >
              {showViewSection ? <Eye className="h-3 w-3" /> : <EyeOff className="h-3 w-3" />}
            </Button>
            <span className="text-xs text-muted-foreground">View</span>
            
            <Button
              variant="ghost"
              size="sm"
              onClick={() => setShowChunkingParams(!showChunkingParams)}
              className="h-6 w-6 p-0"
              title={showChunkingParams ? "Hide chunking parameters" : "Show chunking parameters"}
            >
              {showChunkingParams ? <Eye className="h-3 w-3" /> : <EyeOff className="h-3 w-3" />}
            </Button>
            <span className="text-xs text-muted-foreground">Chunking</span>
          </div>
          
          {/* Close button */}
          <Button
            variant="ghost"
            size="sm"
            onClick={() => setShowInterfaceControls(false)}
            className="h-6 w-6 p-0 ml-2"
            title="Hide interface controls"
          >
            <ChevronDown className="h-3 w-3" />
          </Button>
        </div>
      )}

      {/* Prominent Action Buttons - Always at top when transcription exists */}
      {transcription && (
        <div className="sticky top-0 z-10 bg-white p-4 border-2 border-red-300 rounded-lg shadow-lg">
          <div className="text-center text-sm font-semibold text-red-800 mb-3">
            Transcription Complete - Choose Next Action
          </div>
          <div className="flex justify-center space-x-4">
            <Button
              variant="outline"
              onClick={handleClearAll}
              disabled={disabled || isTranscribing}
              className="text-red-600 hover:text-red-700 border-red-300"
            >
              Discard
            </Button>
            <div className="flex items-center space-x-3">
              <div className="flex items-center space-x-2">
                <Select value={insertionType} onValueChange={(value: 'at' | 'before' | 'after') => setInsertionType(value)}>
                  <SelectTrigger className="w-[130px] h-9">
                    <SelectValue />
                  </SelectTrigger>
                  <SelectContent>
                    <SelectItem value="at">Insert As Overwrite</SelectItem>
                    <SelectItem value="before">Insert Before</SelectItem>
                    <SelectItem value="after">Insert After</SelectItem>
                  </SelectContent>
                </Select>
                <Button
                  onClick={async () => {
                    setIsAppendMode(true);
                    setShowVoiceRecording(true);
                    console.log(`Setting append mode: ${insertionType} at timeline cursor position:`, timelineCursorPosition);
                    setTranscription(null);
                    
                    // Automatically start recording after a brief delay
                    setTimeout(async () => {
                      await handleStartRecording();
                    }, 100);
                  }}
                  disabled={disabled || isTranscribing}
                  className="bg-red-500 hover:bg-red-600 text-white font-bold px-6"
                >
                  Record
                </Button>
              </div>
            </div>
            <Button
              onClick={handleSendMessage}
              disabled={disabled || isTranscribing}
              className="bg-blue-600 hover:bg-blue-700 text-white px-6"
            >
              Send Message
            </Button>
          </div>
        </div>
      )}

      {/* Input Mode Tabs */}
      {showRecordingTabs && (
        <Tabs value={inputMode} onValueChange={(value) => setInputMode(value as 'record' | 'upload')}>
          <TabsList className="grid w-full grid-cols-2">
            <TabsTrigger value="record" className="flex items-center space-x-2">
              <Mic className="w-4 h-4" />
              <span>Live Recording</span>
            </TabsTrigger>
            <TabsTrigger value="upload" className="flex items-center space-x-2">
              <FileAudio className="w-4 h-4" />
              <span>Upload Audio</span>
            </TabsTrigger>
          </TabsList>

          <TabsContent value="record" className="space-y-4">
            {/* Voice Recording Section */}
            {showVoiceRecording && (
              <Card className="bg-muted/50 p-4">
                <div className="flex items-center justify-between mb-3">
                  <div className="flex items-center space-x-2">
                    <Mic className="w-4 h-4 text-primary" />
                    <span className="text-sm font-medium">Voice Recording</span>
                    <span className="text-xs text-muted-foreground">
                      {isRecording 
                        ? isPaused 
                          ? `Paused • ${formatDuration(duration)}`
                          : `Recording • ${formatDuration(duration)}`
                        : transcription 
                          ? "Ready to send"
                          : "Ready"
                      }
                    </span>
                  </div>
                </div>

                {/* Live visualization */}
                <div className="mb-2">
                  <LiveAudioVisualization 
                    segments={liveSegments} 
                    currentAudioLevel={audioLevel}
                    isRecording={isRecording}
                  />
                </div>

                {/* Recording Controls */}
                <div className="flex items-center justify-center space-x-2">
                  {!isRecording ? (
                    <Button
                      onClick={handleStartRecording}
                      disabled={disabled || isTranscribing}
                      size="lg"
                      className="bg-red-500 hover:bg-red-600 text-white px-8 py-3"
                    >
                      <Mic className="w-5 h-5 mr-2" />
                      Start Recording
                    </Button>
                  ) : (
                    <div className="flex items-center space-x-3">
                      <Button
                        onClick={isPaused ? resumeRecording : pauseRecording}
                        variant="outline"
                        size="lg"
                        className="px-6"
                      >
                        {isPaused ? <Play className="w-5 h-5" /> : <Pause className="w-5 h-5" />}
                      </Button>
                      <Button
                        onClick={handleStopRecording}
                        disabled={disabled || isTranscribing}
                        size="lg"
                        className="bg-primary hover:bg-primary/90 px-8"
                      >
                        <Square className="w-5 h-5 mr-2" />
                        Stop & Transcribe
                      </Button>
                    </div>
                  )}
                </div>
              </Card>
            )}

            {/* Chunking Parameters Section */}
            {showChunkingParams && (
              <div className="space-y-2">
                <ChunkingParameters
                  config={chunkingConfig}
                  onConfigChange={handleChunkingConfigChange}
                  segments={transcription?.segments}
                  originalText={transcription?.text}
                  disabled={disabled || isTranscribing}
                />
              </div>
            )}
          </TabsContent>

          <TabsContent value="upload" className="space-y-4">
            {/* File Upload Component */}
            <FileUpload
              onFileSelect={handleFileSelect}
              disabled={disabled || isTranscribing}
            />

            {/* Upload Controls */}
            <div className="mt-4 space-y-3">
              {/* File Status Display */}
              {selectedFile && (
                <div className="p-3 bg-blue-50 border border-blue-200 rounded-lg">
                  <div className="flex items-center justify-between">
                    <div className="flex items-center space-x-2">
                      <FileAudio className="w-4 h-4 text-blue-600" />
                      <span className="text-sm font-medium text-blue-900">
                        {selectedFile.name}
                      </span>
                    </div>
                    <span className="text-xs text-blue-600">
                      {(selectedFile.size / (1024 * 1024)).toFixed(2)} MB
                    </span>
                  </div>
                </div>
              )}

              {/* Transcription Button */}
              {selectedFile && !transcription && (
                <div className="flex justify-center">
                  <Button
                    onClick={transcribeUploadedFile}
                    disabled={disabled || isTranscribing}
                    className="w-full max-w-sm bg-primary hover:bg-primary/90 text-white py-3"
                    size="lg"
                  >
                    {isTranscribing ? (
                      <>
                        <Upload className="w-5 h-5 mr-2 animate-spin" />
                        Transcribing Audio...
                      </>
                    ) : (
                      <>
                        <Upload className="w-5 h-5 mr-2" />
                        Transcribe Audio File
                      </>
                    )}
                  </Button>
                </div>
              )}

              {/* Chunking Parameters for Upload */}
              {showChunkingParams && selectedFile && (
                <div className="space-y-2">
                  <ChunkingParameters
                    config={chunkingConfig}
                    onConfigChange={handleChunkingConfigChange}
                    segments={transcription?.segments}
                    originalText={transcription?.text}
                    disabled={disabled || isTranscribing}
                  />
                </div>
              )}
            </div>
          </TabsContent>
        </Tabs>
      )}

      {/* View Section - Full height */}
      {showViewSection && transcription && (
        <div className="flex-1 flex flex-col min-h-0">
          <Card className="flex-1 flex flex-col p-4 min-h-0 focus-within:ring-2 focus-within:ring-blue-500 focus-within:border-blue-500 transition-all">
            <div className="flex flex-col h-full min-h-0">
              {/* View Switcher - Fixed at top with keyboard navigation */}
              <div className="flex-shrink-0 mb-4">
                <div className="flex items-center justify-between">
                  <ViewSwitcher
                    currentView={currentView}
                    onViewChange={handleViewChange}
                    hasAudio={!!audioBlob}
                    isRecording={isRecording}
                  />
                  <div className="text-xs text-muted-foreground">
                    Use ↑↓ to navigate, Enter to select
                  </div>
                </div>
              </div>

              {/* Scrollable content area with improved navigation */}
              <div 
                ref={scrollableAreaRef}
                className="flex-1 min-h-0 overflow-y-scroll space-y-4 focus:outline-none focus:ring-2 focus:ring-blue-500 focus:ring-inset rounded-md p-1"
                tabIndex={0}
                onClick={(e) => {
                  // Focus the scrollable area when clicked
                  e.currentTarget.focus();
                }}
                onKeyDown={(e) => {
                  const segments = transcription?.segments || [];
                  if (segments.length === 0) return;

                  if (e.key === 'ArrowUp') {
                    e.preventDefault();
                    // Simulate Previous button press
                    const newIndex = Math.max(0, currentSegmentIndex - 1);
                    setCurrentSegmentIndex(newIndex);
                    handleTextToSpeechSegmentChange(newIndex);
                  }
                  if (e.key === 'ArrowDown') {
                    e.preventDefault();
                    // Simulate Next button press
                    const newIndex = Math.min(segments.length - 1, currentSegmentIndex + 1);
                    setCurrentSegmentIndex(newIndex);
                    handleTextToSpeechSegmentChange(newIndex);
                  }
                  if (e.key === 'Enter') {
                    e.preventDefault();
                    handlePlaySegmentBack(currentSegmentIndex);
                  }
                  if (e.key === ' ') {
                    e.preventDefault();
                    handlePlaySegmentBack(currentSegmentIndex);
                  }
                }}
              >
                {/* Text-to-Speech Player - Always visible when segments exist */}
                {transcription?.segments && transcription.segments.length > 0 && (
                  <div className="flex-shrink-0 scroll-mt-4" id="text-to-speech-player">
                    <TextToSpeechPlayer
                      segments={transcription.segments}
                      isVisible={true}
                      onClose={() => {}}
                      onCurrentSegmentChange={handleTextToSpeechSegmentChange}
                      onSegmentsReorder={handleSegmentsReorder}
                      onPlaySegmentBack={handlePlaySegmentBack}
                      onReanalyzeSegment={handleReanalyzeSegment}
                      currentSegmentIndex={currentSegmentIndex}
                    />
                  </div>
                )}

                {/* Navigation quick actions */}
                {transcription?.segments && transcription.segments.length > 1 && (
                  <div className="flex-shrink-0 sticky top-0 z-10 bg-white/95 backdrop-blur-sm border rounded-lg p-2">
                    <div className="flex items-center justify-between text-xs">
                      <div className="flex items-center space-x-2">
                        <button
                          onClick={() => {
                            const newIndex = Math.max(0, currentSegmentIndex - 1);
                            setCurrentSegmentIndex(newIndex);
                            handleTextToSpeechSegmentChange(newIndex);
                          }}
                          disabled={currentSegmentIndex === 0}
                          className="px-2 py-1 bg-blue-500 text-white rounded disabled:bg-gray-300 hover:bg-blue-600 transition-colors"
                        >
                          ← Prev
                        </button>
                        <span className="text-muted-foreground">
                          {currentSegmentIndex + 1} of {transcription.segments?.length || 0}
                        </span>
                        <button
                          onClick={() => {
                            const segments = transcription?.segments || [];
                            const newIndex = Math.min(segments.length - 1, currentSegmentIndex + 1);
                            setCurrentSegmentIndex(newIndex);
                            handleTextToSpeechSegmentChange(newIndex);
                          }}
                          disabled={currentSegmentIndex === (transcription?.segments?.length || 1) - 1}
                          className="px-2 py-1 bg-blue-500 text-white rounded disabled:bg-gray-300 hover:bg-blue-600 transition-colors"
                        >
                          Next →
                        </button>
                      </div>
                      <button
                        onClick={() => handlePlaySegmentBack(currentSegmentIndex)}
                        className="px-3 py-1 bg-green-500 text-white rounded hover:bg-green-600 transition-colors"
                      >
                        Play Current
                      </button>
                    </div>
                  </div>
                )}

                {/* Content based on current view */}
                <div className="flex-shrink-0 scroll-mt-4" id="timeline-content">
                  {currentView === 'chunks' ? (
                    transcription.segments && transcription.segments.length > 0 ? (
                      <CustomAudioTimeline
                        segments={transcription.segments}
                        onSegmentsReorder={handleSegmentsReorder}
                        onInsertAt={handleInsertAt}
                        onPlayFromPosition={handleTimelinePlayFromPosition}
                        onCursorPositionChange={setTimelineCursorPosition}
                        isPlaying={isPlayingFromCursor}
                        currentPlayPosition={timelineCursorPosition}
                        isCustomMode={true}
                      />
                    ) : (
                      <div className="text-center text-muted-foreground py-8">
                        No audio segments available. Start recording or upload a file.
                      </div>
                    )
                  ) : (
                    audioBlob && (
                      <AudioWaveformView
                        segments={transcription.segments || []}
                        audioBlob={audioBlob}
                        isRecording={isRecording}
                        audioLevel={audioLevel}
                        onPlayFromPosition={handleWaveformPlayFromPosition}
                        onInsertAt={handleWaveformInsertAt}
                        onSegmentSelect={handleSegmentSelect}
                        selectedSegmentIndex={selectedSegmentIndex}
                      />
                    )
                  )}
                </div>
              </div>
            </div>
          </Card>
        </div>
      )}

      {/* Error Display */}
      {(recordingError || audioSlicingError) && (
        <Card className="p-4 border-red-200 bg-red-50">
          <div className="space-y-2">
            {recordingError && (
              <p className="text-red-600 text-sm">{recordingError}</p>
            )}
            {audioSlicingError && (
              <p className="text-red-600 text-sm">Audio processing error: {audioSlicingError}</p>
            )}
          </div>
        </Card>
      )}

      {/* Audio Processing Status */}
      {(isSlicing || isPlayingSegment !== null) && (
        <Card className="p-4 border-blue-200 bg-blue-50">
          <div className="flex items-center space-x-2">
            <div className="w-4 h-4 border-2 border-blue-600 border-t-transparent rounded-full animate-spin"></div>
            <p className="text-blue-600 text-sm">
              {isSlicing ? 'Processing audio segments...' : `Playing segment ${isPlayingSegment}`}
            </p>
          </div>
        </Card>
      )}


    </div>
  );
}