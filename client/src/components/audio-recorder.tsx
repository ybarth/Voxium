import { useState } from "react";
import { Card } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { useToast } from "@/hooks/use-toast";
import useAudioRecorder from "@/hooks/use-audio-recorder";
import { Mic, Square, Pause, Play, Upload, FileAudio } from "lucide-react";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import type { AudioSegment } from "@shared/schema";
import LiveAudioVisualization from "@/components/live-audio-visualization";
import SensitivitySlider from "@/components/sensitivity-slider";
import FileUpload from "@/components/file-upload";

interface AudioRecorderProps {
  onSendMessage: (content: string, audioSegments?: AudioSegment[]) => void;
  disabled?: boolean;
}

export default function AudioRecorder({ onSendMessage, disabled }: AudioRecorderProps) {
  const [transcription, setTranscription] = useState<{
    text: string;
    segments: AudioSegment[];
  } | null>(null);
  const [isTranscribing, setIsTranscribing] = useState(false);
  const [recordingError, setRecordingError] = useState<string | null>(null);
  const [inputMode, setInputMode] = useState<'record' | 'upload'>('record');
  const [selectedFile, setSelectedFile] = useState<File | null>(null);
  const { toast } = useToast();

  const {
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
    sensitivity,
    setSensitivity,
    applyRetroactiveSensitivity
  } = useAudioRecorder();

  // Retroactive reanalysis function for existing transcriptions
  const handleReanalyzeTranscription = async () => {
    if (!transcription?.segments) return;
    
    const reanalyzedSegments = applyRetroactiveSensitivity(transcription.segments);
    setTranscription({
      text: reanalyzedSegments.map(seg => seg.text).join(' '),
      segments: reanalyzedSegments
    });
    
    toast({
      title: "Transcription Reanalyzed",
      description: `Applied ${sensitivity}% sensitivity to existing chunks`
    });
  };

  // Handle file upload selection
  const handleFileSelect = (file: File) => {
    setSelectedFile(file);
    setRecordingError(null);
    // Reset any existing transcription when new file is selected
    setTranscription(null);
  };

  // Transcribe uploaded file
  const transcribeUploadedFile = async () => {
    if (!selectedFile) return;
    
    await transcribeAudio(selectedFile, selectedFile.name);
  };

  const transcribeAudio = async (blob: Blob, filename?: string) => {
    console.log('Starting transcription for blob:', blob.size, 'bytes');
    setIsTranscribing(true);
    try {
      const formData = new FormData();
      formData.append('audio', blob, filename || 'recording.webm');

      console.log('Sending transcription request...');
      const response = await fetch('/api/transcribe', {
        method: 'POST',
        body: formData,
      });

      console.log('Transcription response status:', response.status);
      if (!response.ok) {
        const errorText = await response.text();
        console.error('Transcription error response:', errorText);
        throw new Error(`Transcription failed: ${response.status} ${errorText}`);
      }

      const result = await response.json();
      console.log('Transcription result:', result);
      
      setTranscription({
        text: result.text,
        segments: result.segments || []
      });
    } catch (error) {
      console.error('Transcription error:', error);
      toast({
        title: "Transcription Failed",
        description: error instanceof Error ? error.message : "Unable to transcribe audio. Please try again.",
        variant: "destructive",
      });
    } finally {
      setIsTranscribing(false);
    }
  };

  const handleStartRecording = async () => {
    try {
      setRecordingError(null);
      await startRecording();
    } catch (error) {
      console.error('Failed to start recording:', error);
      setRecordingError(error instanceof Error ? error.message : 'Failed to start recording');
      toast({
        title: "Recording Failed",
        description: "Could not access microphone. Please check permissions and try again.",
        variant: "destructive",
      });
    }
  };

  const handleStopRecording = async () => {
    console.log('Handle stop recording called');
    const blob = await stopRecording();
    console.log('Got blob from stopRecording:', blob?.size || 0, 'bytes');
    if (blob) {
      await transcribeAudio(blob);
    }
  };

  const handleSendTranscription = () => {
    if (transcription) {
      onSendMessage(transcription.text, transcription.segments);
      setTranscription(null);
      resetRecording();
    }
  };

  const handleDiscardRecording = () => {
    setTranscription(null);
    resetRecording();
  };

  const formatDuration = (seconds: number) => {
    const mins = Math.floor(seconds / 60);
    const secs = seconds % 60;
    return `${mins}:${secs.toString().padStart(2, '0')}`;
  };

  return (
    <div className="space-y-4">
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
        {!isRecording && !transcription ? (
          <Button
            size="lg"
            className="w-12 h-12 rounded-full bg-red-500 hover:bg-red-600"
            onClick={handleStartRecording}
            disabled={disabled}
          >
            <Mic className="w-5 h-5" />
          </Button>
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
              onClick={handleSendTranscription}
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

      {/* Live Audio Visualization with Real-time Colored Blocks */}
      {isRecording && (
        <Card className="min-h-12 bg-card p-3 mb-3">
          <div className="flex flex-wrap gap-1 min-h-[32px] items-center">
            {liveSegments.length === 0 ? (
              <div className="flex items-center justify-center w-full h-8 text-xs text-muted-foreground">
                Start speaking to see live segments...
              </div>
            ) : (
              liveSegments.map((segment) => {
                const getConfidenceColor = (confidence: number) => {
                  if (confidence >= 85) return 'bg-confidence-high text-green-800';
                  if (confidence >= 70) return 'bg-confidence-medium text-blue-800';
                  return 'bg-confidence-low text-red-800';
                };
                
                const getChunkReasonIcon = (reason: string) => {
                  switch (reason) {
                    case 'pause': return '⏸';
                    case 'tone_drop': return '↘';
                    case 'pitch_fall': return '↯';
                    case 'energy_dip': return '◢';
                    case 'spectral_shift': return '◆';
                    case 'phrase_boundary': return '|';
                    case 'forced_length': return '✂';
                    default: return '●';
                  }
                };
                
                const getBorderColor = () => {
                  if (segment.pauseData?.isSentenceEnd) return 'border-red-400';
                  if (segment.pauseData?.isPhraseEnd) return 'border-yellow-400';
                  if (segment.toneAnalysis?.isFalling) return 'border-blue-400';
                  if (segment.toneAnalysis?.isRising) return 'border-green-400';
                  return 'border-transparent';
                };
                
                const segmentWidth = Math.max(30, Math.min(150, 
                  segment.averageLevel * 1.5 + (segment.toneAnalysis?.energy || 0) * 0.3
                ));
                
                return (
                  <div
                    key={segment.id}
                    className={`inline-block px-2 py-1 text-xs rounded border transition-all duration-200 ${
                      getConfidenceColor(segment.estimatedConfidence)
                    } ${getBorderColor()} ${segment.isActive ? 'animate-pulse shadow-lg' : 'shadow-sm'}`}
                    style={{ 
                      minWidth: `${segmentWidth}px`,
                      opacity: segment.isActive ? 1 : 0.85,
                      transform: segment.isActive ? 'scale(1.02)' : 'scale(1)'
                    }}
                    title={`Chunk: ${segment.chunkReason} | Confidence: ${Math.round(segment.estimatedConfidence)}% | ${
                      segment.toneAnalysis ? `Pitch: ${Math.round(segment.toneAnalysis.pitch)}Hz, Voice: ${Math.round(segment.toneAnalysis.voiceActivity)}%` : ''
                    }`}
                  >
                    <div className="flex items-center justify-between">
                      <span className="text-[10px]">
                        {segment.isActive ? getChunkReasonIcon(segment.chunkReason) : `${Math.round(segment.estimatedConfidence)}%`}
                      </span>
                      {segment.pauseData?.isPhraseEnd && <span className="text-[8px] ml-1">|</span>}
                      {segment.pauseData?.isSentenceEnd && <span className="text-[8px] ml-1">‖</span>}
                    </div>
                  </div>
                );
              })
            )}
          </div>
          
          {/* Audio level indicator */}
          <div className="flex items-end justify-center space-x-1 h-6 mt-2">
            {Array.from({ length: 8 }).map((_, i) => (
              <div
                key={i}
                className={`w-1 rounded-full transition-all duration-100 ${
                  audioLevel > i * 12.5 ? 'bg-primary' : 'bg-muted'
                }`}
                style={{
                  height: `${Math.max(4, (audioLevel > i * 12.5 ? audioLevel / 8 : 1) * 16)}px`
                }}
              />
            ))}
          </div>
        </Card>
      )}

      {/* Transcription Preview */}
      <Card className="bg-white p-3 min-h-[60px]">
        <div className="text-xs text-muted-foreground mb-1">
          {isTranscribing ? "Transcribing..." : transcription ? "Transcription" : "Live transcription"}
        </div>
        {isTranscribing ? (
          <div className="space-y-2">
            <Skeleton className="h-4 w-3/4" />
            <Skeleton className="h-4 w-1/2" />
          </div>
        ) : transcription ? (
          <div className="space-y-2">
            <p className="text-sm font-medium">{transcription.text}</p>
            <div className="flex flex-wrap gap-1">
              {transcription.segments.map((segment) => (
                <span
                  key={segment.order}
                  className={`inline-block px-2 py-1 text-xs rounded ${
                    segment.confidence >= 90
                      ? 'bg-confidence-high text-green-800'
                      : segment.confidence >= 75
                      ? 'bg-confidence-medium text-yellow-800'
                      : 'bg-confidence-low text-red-800'
                  }`}
                >
                  {segment.text}
                </span>
              ))}
            </div>
          </div>
        ) : (
          <p className="text-sm text-muted-foreground italic">
            Transcription will appear here as you speak...
          </p>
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

            {/* File Upload Component */}
            <FileUpload
              onFileSelect={handleFileSelect}
              disabled={disabled || isTranscribing}
            />

            {/* Upload Controls */}
            {selectedFile && !transcription && (
              <div className="mt-4 flex justify-center">
                <Button
                  onClick={transcribeUploadedFile}
                  disabled={disabled || isTranscribing}
                  className="w-full max-w-xs"
                >
                  {isTranscribing ? (
                    <>
                      <Upload className="w-4 h-4 mr-2 animate-spin" />
                      Transcribing...
                    </>
                  ) : (
                    <>
                      <Upload className="w-4 h-4 mr-2" />
                      Transcribe Audio File
                    </>
                  )}
                </Button>
              </div>
            )}
          </Card>
        </TabsContent>

        {/* Transcription Preview - Common for both tabs */}
        <Card className="bg-white p-3 min-h-[60px]">
          <div className="text-xs text-muted-foreground mb-1">
            {isTranscribing ? "Transcribing..." : transcription ? "Transcription" : "Transcription will appear here"}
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
                  <div className="flex flex-wrap gap-1">
                    {transcription.segments.map((segment) => (
                      <div
                        key={segment.id}
                        className={`inline-block px-2 py-1 text-xs rounded ${
                          segment.confidence >= 90 ? "bg-confidence-high text-white" :
                          segment.confidence >= 75 ? "bg-confidence-medium text-white" :
                          "bg-confidence-low text-gray-800"
                        }`}
                        title={`${segment.confidence}% confidence`}
                      >
                        {segment.text}
                      </div>
                    ))}
                  </div>
                </div>
              )}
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

        {/* Send Message Button - Common for both tabs */}
        {transcription && (
          <div className="flex justify-end">
            <Button
              onClick={handleSendMessage}
              disabled={disabled || isTranscribing}
              className="min-w-[120px]"
            >
              Send Message
            </Button>
          </div>
        )}
      </Tabs>
    </div>
  );
}
