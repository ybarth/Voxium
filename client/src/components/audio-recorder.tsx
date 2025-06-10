import { useState } from "react";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { Skeleton } from "@/components/ui/skeleton";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Mic, Square, Play, Pause, Upload, FileAudio, ChevronDown, Eye, EyeOff } from "lucide-react";
import useAudioRecorder from "@/hooks/use-audio-recorder";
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
  const [showRecordingTabs, setShowRecordingTabs] = useState(true);
  const [showVoiceRecording, setShowVoiceRecording] = useState(true);
  const [showViewSection, setShowViewSection] = useState(true);
  const [showChunkingParams, setShowChunkingParams] = useState(true);
  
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
        let insertionPoint: number;
        
        switch (insertionType) {
          case 'before':
            insertionPoint = timelineCursorPosition;
            break;
          case 'after':
            insertionPoint = Math.min(timelineCursorPosition + 1, allSegments.length);
            break;
          case 'at':
          default:
            insertionPoint = timelineCursorPosition;
            break;
        }
        
        console.log(`Timeline ${insertionType} insertion at position: ${insertionPoint} (cursor: ${timelineCursorPosition})`);
        
        // Split existing segments at insertion point
        const segmentsBefore = allSegments.slice(0, insertionPoint);
        const segmentsAfter = allSegments.slice(insertionPoint);
        
        console.log(`Segments before: ${segmentsBefore.length}, after: ${segmentsAfter.length}`);
        
        // Create new segments with proper ordering
        const insertedSegments = newSegments.map((seg: AudioSegment, index: number) => ({
          ...seg,
          order: insertionPoint + index,
          id: `${insertionType}_insert_${Date.now()}_${index}_${seg.id}`
        }));
        
        // Reorder segments that come after insertion point
        const reorderedAfterSegments = segmentsAfter.map(seg => ({
          ...seg,
          order: seg.order + newSegments.length
        }));
        
        // Combine all segments in proper order
        updatedSegments = [...segmentsBefore, ...insertedSegments, ...reorderedAfterSegments];
        
        // Reconstruct complete text from all segments
        const orderedSegments = updatedSegments.sort((a, b) => a.order - b.order);
        appendedText = orderedSegments.map(seg => seg.text.trim()).join(' ');
        
        console.log(`${insertionType} insertion complete. Final order: ${orderedSegments.map(s => s.order).join(', ')}`);
        
        // Update append history
        const updatedHistory = [...appendHistory];
        if (insertionPoint < updatedHistory.length) {
          updatedHistory.splice(insertionPoint, 0, newText);
        } else {
          updatedHistory.push(newText);
        }
        setAppendHistory(updatedHistory);
      } else {
        // First transcription or simple append
        updatedSegments = [...allSegments, ...newSegments.map((seg: AudioSegment, index: number) => ({
          ...seg,
          order: allSegments.length + index
        }))];
        
        appendedText = isAppendMode && combinedText ? 
          `${combinedText.trim()} ${newText}` : newText;
        
        setAppendHistory(isAppendMode ? prev => [...prev, newText] : [newText]);
        setIsAppendMode(false);
      }
      
      setAllSegments(updatedSegments);
      setCombinedText(appendedText);
      
      setTranscription({
        text: appendedText,
        segments: updatedSegments
      });
      
      // Reset append mode after transcription
      setIsAppendMode(false);
    } catch (error) {
      console.error('Transcription error:', error);
      setRecordingError(error instanceof Error ? error.message : 'Failed to transcribe audio');
    } finally {
      setIsTranscribing(false);
    }
  };

  const handleStartRecording = async () => {
    setRecordingError(null);
    // Auto-switch to waveform view when recording starts
    setCurrentView('waveform');
    try {
      await startRecording();
    } catch (error) {
      setRecordingError(error instanceof Error ? error.message : 'Failed to start recording');
    }
  };

  const handleStopRecording = async () => {
    try {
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

  const handleReanalyzeTranscription = () => {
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
  };

  const handleDiscardRecording = () => {
    handleClearAll();
  };

  // Timeline handlers
  const handleTimelineSegmentsReorder = (newSegments: AudioSegment[]) => {
    setAllSegments(newSegments);
    const newText = newSegments.map(seg => seg.text.trim()).join(' ');
    setCombinedText(newText);
    console.log('Timeline segments reordered:', newSegments.map(s => s.order));
  };

  const handleTimelineInsertAt = (position: number) => {
    setIsAppendMode(true);
    console.log('Timeline insert triggered at position:', position);
  };

  const handleTimelineCursorPositionChange = (position: number) => {
    setTimelineCursorPosition(position);
    console.log('Timeline cursor moved to position:', position);
  };

  const handleTextToSpeechSegmentChange = (segmentIndex: number) => {
    setTimelineCursorPosition(segmentIndex);
    console.log('Text-to-speech segment changed to:', segmentIndex);
  };

  const handleChunkingConfigChange = (newConfig: ChunkingConfig) => {
    console.log('Changing chunking mode from', chunkingConfig.mode, 'to', newConfig.mode);
    console.log('New config:', newConfig);
    
    // Clear base segments when switching away from custom mode to force reprocessing
    if (chunkingConfig.mode === 'custom' && newConfig.mode !== 'custom') {
      newConfig.custom.baseSegments = [];
      console.log('Cleared base segments when leaving custom mode');
    }
    
    // When switching TO custom mode, clear base segments to force fresh cadence processing
    if (chunkingConfig.mode !== 'custom' && newConfig.mode === 'custom') {
      newConfig.custom.baseSegments = [];
      console.log('Cleared base segments when entering custom mode');
    }
    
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
    }
  };

  const handleTimelinePlayFromPosition = (position: number) => {
    setTimelineCursorPosition(position);
    setIsPlayingFromCursor(true);
    console.log('Timeline play from position:', position);
    // TODO: Implement actual audio playback from position
  };

  // Dual view system handlers
  const handleViewChange = (view: ViewMode) => {
    setCurrentView(view);
    console.log('Switched to view:', view);
  };

  const handleSegmentSelect = (segmentIndex: number) => {
    setSelectedSegmentIndex(segmentIndex);
    setTimelineCursorPosition(segmentIndex);
    console.log('Selected segment:', segmentIndex);
  };

  const handleWaveformPlayFromPosition = (position: number) => {
    console.log('Waveform play from position:', position);
    // Implement audio playback from specific time position
  };

  const handleWaveformInsertAt = (position: number, insertType: 'replace' | 'between') => {
    console.log('Waveform insert at position:', position, 'type:', insertType);
    
    if (insertType === 'replace') {
      // Replace segment at position
      setTimelineCursorPosition(position);
      setInsertionType('at');
    } else {
      // Insert between segments
      setTimelineCursorPosition(position);
      setInsertionType('after');
    }
    
    // Start recording in append mode
    setIsAppendMode(true);
    setTranscription(null);
  };

  return (
    <div className="space-y-4">
      {/* Interface Visibility Controls */}
      <div className="flex items-center justify-end space-x-2 p-2 bg-muted/30 rounded-lg">
        <span className="text-xs text-muted-foreground mr-2">Interface Controls:</span>
        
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
                    <SelectItem value="at">Insert At</SelectItem>
                    <SelectItem value="before">Insert Before</SelectItem>
                    <SelectItem value="after">Insert After</SelectItem>
                  </SelectContent>
                </Select>
                <Button
                  onClick={() => {
                    setIsAppendMode(true);
                    console.log(`Setting append mode: ${insertionType} at timeline cursor position:`, timelineCursorPosition);
                    setTranscription(null);
                  }}
                  disabled={disabled || isTranscribing}
                  className="bg-red-500 hover:bg-red-600 text-white font-bold px-6"
                >
                  Record
                </Button>
              </div>
              <div className="flex items-center space-x-2 px-3 py-2 bg-blue-100 border border-blue-300 rounded-lg">
                <div className="w-2 h-2 bg-blue-500 rounded-full animate-pulse"></div>
                <span className="text-sm font-medium text-blue-800">
                  {transcription?.segments && timelineCursorPosition < transcription.segments.length ? 
                    `Chunk ${timelineCursorPosition + 1}` : 
                    'End of timeline'}
                </span>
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
              <div className="flex items-center space-x-2">
                <div className="flex items-center space-x-1 text-xs text-muted-foreground">
                  <div className="w-2 h-2 bg-confidence-high rounded-full"></div>
                  <span>High</span>
                  <div className="w-2 h-2 bg-confidence-medium rounded-full"></div>
                  <span>Med</span>
                  <div className="w-2 h-2 bg-confidence-low rounded-full"></div>
                  <span>Low</span>
                </div>
              </div>
            </div>

            {/* Error Display */}
            {recordingError && (
              <div className="mb-3 p-2 bg-destructive/10 border border-destructive/20 rounded text-sm text-destructive">
                {recordingError}
              </div>
            )}

            {/* View Switcher */}
            <div className="mb-4">
              <ViewSwitcher
                currentView={currentView}
                onViewChange={handleViewChange}
                hasAudio={!!audioBlob}
                isRecording={isRecording}
              />
            </div>

            {/* Chunking Parameters - Only show in chunks view */}
            {currentView === 'chunks' && (
              <div className="mb-4">
                <ChunkingParameters
                  config={chunkingConfig}
                  onConfigChange={handleChunkingConfigChange}
                  segments={transcription?.segments}
                  originalText={transcription?.text}
                  disabled={disabled || isRecording}
                />
              </div>
            )}

            {/* Recording Controls */}
            <div className="flex items-center justify-center space-x-4 mb-4">
              {!isRecording && (!transcription || isAppendMode) ? (
                <div className="flex flex-col items-center space-y-2">
                  <Button
                    size="lg"
                    className="w-12 h-12 rounded-full bg-red-500 hover:bg-red-600"
                    onClick={handleStartRecording}
                    disabled={disabled}
                  >
                    <Mic className="w-5 h-5" />
                  </Button>

                </div>
              ) : isRecording ? (
                <>
                  <Button
                    size="lg"
                    className="w-12 h-12 rounded-full bg-red-600"
                    onClick={handleStopRecording}
                    disabled={disabled}
                  >
                    <Square className="w-5 h-5" />
                  </Button>
                  <Button
                    size="default"
                    className="w-10 h-10 rounded-full"
                    variant="outline"
                    onClick={isPaused ? resumeRecording : pauseRecording}
                    disabled={disabled}
                  >
                    {isPaused ? <Play className="w-4 h-4" /> : <Pause className="w-4 h-4" />}
                  </Button>
                </>
              ) : (
                <div className="flex space-x-2">
                  <Button
                    onClick={handleSendMessage}
                    disabled={disabled}
                    className="bg-primary hover:bg-primary/90"
                  >
                    <Upload className="w-4 h-4 mr-2" />
                    Send Message
                  </Button>
                  <Button
                    variant="outline"
                    onClick={handleDiscardRecording}
                    disabled={disabled}
                  >
                    Discard
                  </Button>
                </div>
              )}
            </div>

            {/* Live Audio Visualization - Show based on current view */}
            {isRecording && (
              <div className="mb-4">
                {currentView === 'waveform' ? (
                  <AudioWaveformView
                    segments={[]}
                    audioBlob={null}
                    isRecording={true}
                    audioLevel={audioLevel}
                    onPlayFromPosition={() => {}}
                    onInsertAt={() => {}}
                    onSegmentSelect={() => {}}
                    selectedSegmentIndex={0}
                  />
                ) : (
                  <LiveAudioVisualization segments={liveSegments} />
                )}
              </div>
            )}
          </Card>
        </TabsContent>

        <TabsContent value="upload" className="space-y-4">
          <Card className="bg-muted/50 p-4">
            <div className="flex items-center justify-between mb-3">
              <div className="flex items-center space-x-2">
                <FileAudio className="w-4 h-4 text-primary" />
                <span className="text-sm font-medium">Upload Audio</span>
                <span className="text-xs text-muted-foreground">
                  {selectedFile ? `File: ${selectedFile.name}` : "No file selected"}
                </span>
              </div>
            </div>

            {/* Error Display */}
            {recordingError && (
              <div className="mb-3 p-2 bg-destructive/10 border border-destructive/20 rounded text-sm text-destructive">
                {recordingError}
              </div>
            )}

            {/* Chunking Parameters */}
            <div className="mb-4">
              <ChunkingParameters
                config={chunkingConfig}
                onConfigChange={handleChunkingConfigChange}
                segments={transcription?.segments}
                originalText={transcription?.text}
                disabled={disabled || isTranscribing}
              />
            </div>

            {/* File Upload Component */}
            <FileUpload
              onFileSelect={handleFileSelect}
              disabled={disabled || isTranscribing}
            />

            {/* Upload Controls - Always visible for debugging */}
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

              {/* Clear Selection Button */}
              {selectedFile && (
                <div className="flex justify-center">
                  <Button
                    onClick={() => {
                      setSelectedFile(null);
                      setTranscription(null);
                      setRecordingError(null);
                    }}
                    variant="outline"
                    size="sm"
                    className="text-xs"
                  >
                    Clear Selection
                  </Button>
                </div>
              )}
            </div>
          </Card>
        </TabsContent>

        {/* Text-to-Speech Player - Above transcription */}
        {transcription && transcription.segments && transcription.segments.length > 0 && (
          <div className="mb-2 max-h-[25vh] overflow-y-auto">
            <TextToSpeechPlayer
              segments={transcription.segments}
              isVisible={true}
              onClose={() => {}}
              onCurrentSegmentChange={handleTextToSpeechSegmentChange}
            />
          </div>
        )}



        

        {/* Transcription Preview - Common for both tabs */}
        <Card className={`bg-white p-3 transition-all duration-300 ${
          transcription && transcription.segments && transcription.segments.length > 0 
            ? 'min-h-[40px] max-h-[40vh] overflow-y-auto' 
            : 'min-h-[60px]'
        }`}>
          <div className="flex items-center justify-between mb-1">
            <div className="text-xs text-muted-foreground">
              {isTranscribing ? "Transcribing..." : 
               transcription ? `Transcription (${allSegments.length} segments)` : 
               "Transcription will appear here"}
            </div>
            {transcription && (
              <Button
                variant="ghost"
                size="sm"
                onClick={handleClearAll}
                className="h-6 px-2 text-xs text-red-600 hover:text-red-700 hover:bg-red-50"
              >
                Clear All
              </Button>
            )}
          </div>
          {isTranscribing ? (
            <div className="space-y-2">
              <Skeleton className="h-4 w-full" />
              <Skeleton className="h-4 w-3/4" />
            </div>
          ) : transcription ? (
            <div className="space-y-2">
              {/* Conditional view rendering based on currentView state */}
              {currentView === 'chunks' ? (
                <div className="space-y-2">
                  <p className="text-sm whitespace-pre-wrap">{transcription.text}</p>
                  {transcription.segments && transcription.segments.length > 0 && (
                    <div className="pt-2 border-t">
                      {chunkingConfig.mode === 'custom' ? (
                        <div>
                          <div className="mb-2 p-2 bg-purple-100 border border-purple-300 rounded text-sm text-purple-800">
                            Custom Editing Mode Active - Mode: {chunkingConfig.mode} - Segments: {transcription.segments.length} - Use buttons or keyboard shortcuts (Alt+← Alt+→ Alt+X)
                          </div>
                          <CustomAudioTimeline
                            segments={transcription.segments}
                            onSegmentsReorder={handleTimelineSegmentsReorder}
                            onInsertAt={handleTimelineInsertAt}
                            onPlayFromPosition={handleTimelinePlayFromPosition}
                            onCursorPositionChange={handleTimelineCursorPositionChange}
                            isPlaying={isPlayingFromCursor}
                            currentPlayPosition={timelineCursorPosition}
                            isCustomMode={true}
                          />
                        </div>
                      ) : (
                        <AudioTimeline
                          segments={transcription.segments}
                          onSegmentsReorder={handleTimelineSegmentsReorder}
                          onInsertAt={handleTimelineInsertAt}
                          onPlayFromPosition={handleTimelinePlayFromPosition}
                          onCursorPositionChange={handleTimelineCursorPositionChange}
                          isPlaying={isPlayingFromCursor}
                          currentPlayPosition={timelineCursorPosition}
                        />
                      )}
                    </div>
                  )}
                </div>
              ) : (
                <AudioWaveformView
                  segments={transcription.segments || []}
                  audioBlob={audioBlob}
                  isRecording={false}
                  audioLevel={audioLevel}
                  onPlayFromPosition={handleWaveformPlayFromPosition}
                  onInsertAt={handleWaveformInsertAt}
                  onSegmentSelect={handleSegmentSelect}
                  selectedSegmentIndex={selectedSegmentIndex}
                />
              )}

              {/* Final Action Buttons */}
              <div className="flex items-center justify-center space-x-3 mt-4 p-3 bg-gray-50 rounded-lg border-t">
                <Button
                  variant="outline"
                  onClick={handleClearAll}
                  disabled={disabled || isTranscribing}
                  className="text-red-600 hover:text-red-700 hover:bg-red-50 min-w-[100px]"
                >
                  🗑️ Discard
                </Button>
                
                <Button
                  onClick={handleSendMessage}
                  disabled={disabled || isTranscribing}
                  className="min-w-[120px] bg-primary text-white font-medium"
                >
                  📤 Send Message
                </Button>
              </div>
            </div>
          ) : (
            <p className="text-sm text-muted-foreground italic">
              {inputMode === 'record' 
                ? "Transcription will appear here as you speak..."
                : "Upload an audio file to see transcription here..."
              }
            </p>
          )}
        </Card>

        </Tabs>
      )}
    </div>
  );
}