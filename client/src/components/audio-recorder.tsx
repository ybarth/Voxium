import { useState } from "react";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { Skeleton } from "@/components/ui/skeleton";
import { Mic, Square, Play, Pause, Upload, FileAudio } from "lucide-react";
import useAudioRecorder from "@/hooks/use-audio-recorder";
import FileUpload from "@/components/file-upload";
import SensitivitySlider from "@/components/sensitivity-slider";
import LiveAudioVisualization from "@/components/live-audio-visualization";
import TextToSpeechPlayer from "@/components/text-to-speech-player";
import AudioTimeline from "@/components/audio-timeline";
import { formatDuration } from "@/lib/audio-utils";
import { ChunkAnalyzer } from "@/lib/chunk-analyzer";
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
    sensitivity,
    setSensitivity,
    applyRetroactiveSensitivity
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
  const [selectedChunkIndex, setSelectedChunkIndex] = useState<number | null>(null);
  const [insertionMode, setInsertionMode] = useState<'end' | 'after-selected'>('end');
  const [timelineCursorPosition, setTimelineCursorPosition] = useState<number>(0);
  const [isPlayingFromCursor, setIsPlayingFromCursor] = useState(false);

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
        // Use timeline cursor position for insertion
        const insertionPoint = timelineCursorPosition;
        
        console.log(`Timeline cursor insertion at position: ${insertionPoint}`);
        
        // Split existing segments at cursor position
        const segmentsBefore = allSegments.slice(0, insertionPoint);
        const segmentsAfter = allSegments.slice(insertionPoint);
        
        console.log(`Segments before cursor: ${segmentsBefore.length}, after cursor: ${segmentsAfter.length}`);
        
        // Create new segments with proper ordering
        const insertedSegments = newSegments.map((seg: AudioSegment, index: number) => ({
          ...seg,
          order: insertionPoint + index,
          id: `timeline_insert_${Date.now()}_${index}_${seg.id}`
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
        
        console.log(`Timeline insertion complete. Final order: ${orderedSegments.map(s => s.order).join(', ')}`);
        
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
      
      // Maintain insertion context - don't reset if user made a focused insertion
      if (selectedChunkIndex === null) {
        setInsertionMode('end');
      }
      // Keep selectedChunkIndex for potential additional insertions at same position
    } catch (error) {
      console.error('Transcription error:', error);
      setRecordingError(error instanceof Error ? error.message : 'Failed to transcribe audio');
    } finally {
      setIsTranscribing(false);
    }
  };

  const handleStartRecording = async () => {
    setRecordingError(null);
    // Don't clear transcription - allow appending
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

    const reanalyzedSegments = chunkAnalyzer.reanalyzeSegments(
      transcription.segments,
      sensitivity
    );

    setTranscription({
      ...transcription,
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
    setSelectedChunkIndex(null);
    setInsertionMode('end');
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
    setTimelineCursorPosition(position);
    setIsAppendMode(true);
    console.log('Timeline insert triggered at position:', position);
  };

  const handleTimelinePlayFromPosition = (position: number) => {
    setTimelineCursorPosition(position);
    setIsPlayingFromCursor(true);
    console.log('Timeline play from position:', position);
    // TODO: Implement actual audio playback from position
  };

  return (
    <div className="space-y-4">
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
            <Button
              onClick={() => {
                setIsAppendMode(true);
                console.log('Setting append mode with timeline cursor at position:', timelineCursorPosition);
                setTranscription(null);
              }}
              disabled={disabled || isTranscribing}
              className="bg-red-500 hover:bg-red-600 text-white font-bold px-8"
            >
              {timelineCursorPosition < allSegments.length ? 
                `Insert at Position ${timelineCursorPosition}` : 
                'Add to Message'}
            </Button>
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

            {/* Sensitivity Slider */}
            <div className="mb-4">
              <SensitivitySlider
                value={sensitivity}
                onChange={setSensitivity}
                onReanalyze={transcription ? handleReanalyzeTranscription : undefined}
                disabled={disabled || isRecording}
                showReanalyze={!!transcription}
                vertical={false}
              />
            </div>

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
                  {isAppendMode && (
                    <div className="text-xs text-center text-blue-700 font-medium">
                      {selectedChunkIndex !== null ? 
                        `Recording will insert after chunk ${selectedChunkIndex + 1}` :
                        'Recording will append to end'
                      }
                    </div>
                  )}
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

            {/* Live Audio Visualization */}
            {isRecording && (
              <LiveAudioVisualization segments={liveSegments} />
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

            {/* Sensitivity Slider */}
            <div className="mb-4">
              <SensitivitySlider
                value={sensitivity}
                onChange={setSensitivity}
                onReanalyze={transcription ? handleReanalyzeTranscription : undefined}
                disabled={disabled || isTranscribing}
                showReanalyze={!!transcription}
                vertical={false}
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
            />
          </div>
        )}

        {/* Insertion Controls - Prominently placed when transcription exists */}
        {transcription && (
          <Card className="p-3 mb-2 bg-yellow-50 border-2 border-yellow-300"
            style={{ order: -1 }} // Force to top
          >
            <div className={`text-lg font-semibold mb-3 ${isAppendMode ? 'text-blue-800' : 'text-green-800'}`}>
              🎤 Add More Audio
            </div>
            
            <div className={`text-sm mb-3 ${isAppendMode ? 'text-blue-700' : 'text-green-700'}`}>
              {isAppendMode ? 
                (selectedChunkIndex !== null ? 
                  `✨ Insert Mode: Next recording will be inserted after chunk ${selectedChunkIndex + 1}` :
                  '📝 Append Mode: Next recording will be added to the end'
                ) :
                'Choose where to add your new audio recording:'
              }
            </div>
            
            {!isAppendMode && (
              <div className="flex flex-wrap gap-3 mb-3">
                <Button
                  onClick={() => {
                    setSelectedChunkIndex(null);
                    setIsAppendMode(true);
                    setInsertionMode('end');
                  }}
                  disabled={disabled}
                  size="default"
                  className="bg-green-600 hover:bg-green-700 text-white font-medium"
                >
                  ➕ Add to End
                </Button>
                {transcription.segments && transcription.segments.length > 0 && (
                  <Button
                    onClick={() => {
                      setSelectedChunkIndex(0);
                      setIsAppendMode(true);
                      setInsertionMode('after-selected');
                    }}
                    disabled={disabled}
                    size="default"
                    variant="outline"
                    className="border-green-600 text-green-700 hover:bg-green-50 font-medium"
                  >
                    ⬅️ Insert at Beginning
                  </Button>
                )}
              </div>
            )}

            {isAppendMode && (
              <div className="flex flex-wrap gap-3 mb-3">
                <Button
                  onClick={() => {
                    setIsAppendMode(false);
                    setSelectedChunkIndex(null);
                    setInsertionMode('end');
                  }}
                  size="default"
                  variant="outline"
                  className="border-blue-600 text-blue-700 hover:bg-blue-50 font-medium"
                >
                  ❌ Cancel Insert Mode
                </Button>
                <Button
                  onClick={() => {
                    setSelectedChunkIndex(null);
                    setInsertionMode('end');
                  }}
                  disabled={selectedChunkIndex === null}
                  size="default"
                  className="bg-blue-600 hover:bg-blue-700 text-white font-medium"
                >
                  🔄 Change to End
                </Button>
              </div>
            )}

            <div className={`text-sm font-medium p-2 rounded ${isAppendMode ? 'bg-blue-100 text-blue-800' : 'bg-green-100 text-green-800'}`}>
              {isAppendMode ? 
                '🎙️ Now start recording or upload audio to insert at the selected position' :
                '👆 Click any segment below to select an insertion point, or use buttons above'
              }
            </div>
          </Card>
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
              <p className="text-sm whitespace-pre-wrap">{transcription.text}</p>
              {transcription.segments && transcription.segments.length > 0 && (
                <div className="pt-2 border-t">
                  <div className="text-xs text-muted-foreground mb-2">
                    Audio Segments ({transcription.segments.length})
                  </div>
                  <div className="text-xs text-blue-600 mb-2">
                    Click a segment to select insertion point for new recordings
                  </div>
                  <div className="flex flex-wrap gap-1">
                    {transcription.segments
                      .sort((a, b) => a.order - b.order)
                      .map((segment, index) => (
                      <div
                        key={segment.id}
                        onClick={() => {
                          if (isAppendMode) {
                            // In append mode, just update selection
                            setSelectedChunkIndex(selectedChunkIndex === index ? null : index);
                          } else {
                            // Not in append mode, activate insertion
                            setSelectedChunkIndex(index);
                            setIsAppendMode(true);
                            setInsertionMode('after-selected');
                          }
                        }}
                        className={`inline-block px-2 py-1 text-xs rounded cursor-pointer transition-all relative ${
                          selectedChunkIndex === index 
                            ? "ring-2 ring-blue-500 bg-blue-100 text-blue-800" 
                            : segment.confidence >= 90 ? "bg-confidence-high text-white hover:bg-opacity-80" :
                              segment.confidence >= 75 ? "bg-confidence-medium text-white hover:bg-opacity-80" :
                              "bg-confidence-low text-gray-800 hover:bg-opacity-80"
                        }`}
                        title={`${segment.confidence}% confidence • Click to select insertion point`}
                      >
                        {segment.text}
                        {selectedChunkIndex === index && (
                          <div className="absolute -top-1 -right-1 w-3 h-3 bg-blue-500 rounded-full flex items-center justify-center">
                            <div className="w-1 h-1 bg-white rounded-full" />
                          </div>
                        )}
                      </div>
                    ))}
                  </div>
                  {selectedChunkIndex !== null && (
                    <div className="mt-2 p-3 bg-blue-100 border-l-4 border-blue-500 rounded">
                      <div className="text-sm font-semibold text-blue-800">
                        Insertion Point Selected
                      </div>
                      <div className="text-xs text-blue-700 mt-1">
                        New recording will be inserted after chunk {selectedChunkIndex + 1}: "{transcription.segments[selectedChunkIndex]?.text}"
                      </div>
                      <div className="text-xs text-blue-600 mt-2">
                        Click "Add to Message" button to record at this position
                      </div>
                    </div>
                  )}
                  {isAppendMode && (
                    <div className="mt-2 flex justify-center">
                      <Button
                        onClick={() => {
                          setIsAppendMode(false);
                          setSelectedChunkIndex(null);
                          setInsertionMode('end');
                        }}
                        size="sm"
                        variant="outline"
                        className="text-xs"
                      >
                        Cancel Insert Mode
                      </Button>
                    </div>
                  )}
                </div>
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
    </div>
  );
}