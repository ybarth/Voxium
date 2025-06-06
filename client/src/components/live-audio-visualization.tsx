import { useState } from "react";
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip";
import type { LiveAudioSegment } from "@/hooks/use-audio-recorder";

interface LiveAudioVisualizationProps {
  segments: LiveAudioSegment[];
}

export default function LiveAudioVisualization({ segments }: LiveAudioVisualizationProps) {
  const [selectedSegment, setSelectedSegment] = useState<string | null>(null);

  const getConfidenceColor = (confidence: number, isActive: boolean) => {
    let baseColor = "";
    if (confidence >= 90) baseColor = "bg-confidence-high";
    else if (confidence >= 75) baseColor = "bg-confidence-medium";
    else baseColor = "bg-confidence-low";
    
    // Add pulsing animation for active segments
    return isActive ? `${baseColor} animate-pulse` : baseColor;
  };

  const getMLBorderStyle = (segment: LiveAudioSegment) => {
    if (!segment.mlPrediction) return "";
    
    const { boundaryProbability, sentenceProbability, semanticImportance } = segment.mlPrediction;
    
    // High ML confidence gets special border styling
    if (boundaryProbability > 0.7) return "border-2 border-blue-400 shadow-blue-400/50 shadow-md";
    if (sentenceProbability > 0.7) return "border-2 border-purple-400 shadow-purple-400/50 shadow-md";
    if (semanticImportance > 0.6) return "border-2 border-yellow-400 shadow-yellow-400/50 shadow-md";
    
    return "";
  };

  const getChunkReasonIcon = (chunkReason: LiveAudioSegment['chunkReason']) => {
    switch (chunkReason) {
      case 'pause': return '⏸';
      case 'tone_drop': return '↯';
      case 'pitch_fall': return '↘';
      case 'energy_dip': return '⬇';
      case 'spectral_shift': return '〰';
      case 'forced_length': return '✂';
      case 'ml_boundary': return '🧠';
      case 'semantic_break': return '💡';
      default: return '○';
    }
  };

  const getChunkReasonTooltip = (segment: LiveAudioSegment) => {
    const { chunkReason, pauseData, toneAnalysis, mlPrediction } = segment;
    
    switch (chunkReason) {
      case 'pause':
        return `Pause break (${pauseData.precedingPauseMs}ms)`;
      case 'tone_drop':
        return `Tone drop (${toneAnalysis.pitch.toFixed(0)}Hz)`;
      case 'pitch_fall':
        return `Pitch falling (${toneAnalysis.pitch.toFixed(0)}Hz)`;
      case 'energy_dip':
        return `Energy dip (${toneAnalysis.energy.toFixed(0)})`;
      case 'spectral_shift':
        return `Spectral shift (${toneAnalysis.spectralCentroid.toFixed(0)}Hz)`;
      case 'forced_length':
        return 'Maximum length reached';
      case 'ml_boundary':
        return `ML phrase boundary (${((mlPrediction?.boundaryProbability || 0) * 100).toFixed(0)}% confidence)`;
      case 'semantic_break':
        return `Semantic break (${((mlPrediction?.semanticImportance || 0) * 100).toFixed(0)}% importance)`;
      default:
        return 'Voice activity detected';
    }
  };

  const getSegmentWidth = (segment: LiveAudioSegment) => {
    const duration = segment.endTime ? segment.endTime - segment.startTime : 1000;
    const baseWidth = Math.max(24, Math.min(120, duration / 20));
    return `${baseWidth}px`;
  };

  const getMLFeaturesTooltip = (segment: LiveAudioSegment) => {
    if (!segment.mlPrediction) return "";
    
    const { boundaryProbability, sentenceProbability, semanticImportance, confidence, features } = segment.mlPrediction;
    
    return `ML Analysis:
Boundary: ${(boundaryProbability * 100).toFixed(0)}%
Sentence: ${(sentenceProbability * 100).toFixed(0)}%
Semantic: ${(semanticImportance * 100).toFixed(0)}%
Confidence: ${(confidence * 100).toFixed(0)}%
Features: ${features.join(', ')}`;
  };

  return (
    <div className="space-y-2">
      {/* ML Analysis Legend */}
      <div className="flex items-center justify-end space-x-3 text-xs text-muted-foreground">
        <div className="flex items-center space-x-1">
          <div className="w-2 h-2 bg-blue-400 rounded-full"></div>
          <span>ML Boundary</span>
        </div>
        <div className="flex items-center space-x-1">
          <div className="w-2 h-2 bg-purple-400 rounded-full"></div>
          <span>ML Sentence</span>
        </div>
        <div className="flex items-center space-x-1">
          <div className="w-2 h-2 bg-yellow-400 rounded-full"></div>
          <span>Semantic</span>
        </div>
      </div>

      {/* Confidence legend */}
      <div className="flex items-center justify-end space-x-2 text-xs text-muted-foreground">
        <div className="flex items-center space-x-1">
          <div className="w-2 h-2 bg-confidence-high rounded-full"></div>
          <span>High</span>
        </div>
        <div className="flex items-center space-x-1">
          <div className="w-2 h-2 bg-confidence-medium rounded-full"></div>
          <span>Med</span>
        </div>
        <div className="flex items-center space-x-1">
          <div className="w-2 h-2 bg-confidence-low rounded-full"></div>
          <span>Low</span>
        </div>
      </div>

      {/* Live audio segments */}
      <div className="flex flex-wrap gap-1 justify-end">
        {segments.map((segment) => (
          <Tooltip key={segment.id}>
            <TooltipTrigger asChild>
              <button
                className={`
                  h-6 rounded-md relative confidence-block cursor-pointer transition-all duration-200
                  ${getConfidenceColor(segment.estimatedConfidence, segment.isActive)}
                  ${getMLBorderStyle(segment)}
                  ${selectedSegment === segment.id ? 'ring-2 ring-primary ring-offset-1' : ''}
                `}
                style={{ width: getSegmentWidth(segment) }}
                onClick={() => setSelectedSegment(
                  selectedSegment === segment.id ? null : segment.id
                )}
              >
                {/* Chunk reason indicator */}
                <span className="absolute -top-1 -right-1 text-xs opacity-80">
                  {getChunkReasonIcon(segment.chunkReason)}
                </span>
                
                {/* Phrase/sentence boundary indicators */}
                {segment.pauseData.isPhraseEnd && (
                  <span className="absolute -bottom-1 -left-1 text-xs text-blue-400">|</span>
                )}
                {segment.pauseData.isSentenceEnd && (
                  <span className="absolute -bottom-1 -right-1 text-xs text-purple-400">‖</span>
                )}
                
                <span className="sr-only">
                  Audio segment ({segment.estimatedConfidence}% confidence)
                </span>
              </button>
            </TooltipTrigger>
            <TooltipContent side="top" className="max-w-sm">
              <div className="space-y-1">
                <p className="font-medium">Live Audio Segment</p>
                <p className="text-xs opacity-80">
                  {segment.estimatedConfidence.toFixed(0)}% confidence • {segment.isActive ? 'Recording' : 'Complete'}
                </p>
                <p className="text-xs opacity-60">
                  Duration: {((segment.endTime || Date.now()) - segment.startTime)}ms
                </p>
                <p className="text-xs opacity-70">
                  {getChunkReasonTooltip(segment)}
                </p>
                
                {/* Advanced tone analysis */}
                <div className="text-xs opacity-60 space-y-1 border-t pt-1 mt-2">
                  <p>Pitch: {segment.toneAnalysis.pitch.toFixed(0)}Hz 
                    {segment.toneAnalysis.isRising && ' ↗'} 
                    {segment.toneAnalysis.isFalling && ' ↘'}
                  </p>
                  <p>Energy: {segment.toneAnalysis.energy.toFixed(0)}</p>
                  <p>Voice Activity: {segment.toneAnalysis.voiceActivity.toFixed(0)}%</p>
                  <p>Spectral: {segment.toneAnalysis.spectralCentroid.toFixed(0)}Hz</p>
                </div>

                {/* ML Prediction details */}
                {segment.mlPrediction && (
                  <div className="text-xs opacity-60 space-y-1 border-t pt-1 mt-2">
                    <p className="font-medium text-blue-400">ML Analysis:</p>
                    <p>Boundary: {(segment.mlPrediction.boundaryProbability * 100).toFixed(0)}%</p>
                    <p>Sentence: {(segment.mlPrediction.sentenceProbability * 100).toFixed(0)}%</p>
                    <p>Semantic: {(segment.mlPrediction.semanticImportance * 100).toFixed(0)}%</p>
                    <p>ML Confidence: {(segment.mlPrediction.confidence * 100).toFixed(0)}%</p>
                    {segment.mlPrediction.features.length > 0 && (
                      <p>Features: {segment.mlPrediction.features.slice(0, 3).join(', ')}</p>
                    )}
                  </div>
                )}
              </div>
            </TooltipContent>
          </Tooltip>
        ))}
      </div>

      {/* Selected segment details */}
      {selectedSegment && (
        <div className="text-xs text-muted-foreground text-right">
          {(() => {
            const segment = segments.find(s => s.id === selectedSegment);
            return segment ? (
              <div className="space-y-1">
                <span>Selected: {segment.estimatedConfidence.toFixed(0)}% confidence</span>
                {segment.mlPrediction && (
                  <div className="text-blue-400">
                    ML: {(segment.mlPrediction.boundaryProbability * 100).toFixed(0)}% boundary, 
                    {(segment.mlPrediction.semanticImportance * 100).toFixed(0)}% semantic
                  </div>
                )}
              </div>
            ) : null;
          })()}
        </div>
      )}
    </div>
  );
}