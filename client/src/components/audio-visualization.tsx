import { useState } from "react";
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip";
import type { AudioSegment } from "@shared/schema";

interface AudioVisualizationProps {
  segments: AudioSegment[];
}

export default function AudioVisualization({ segments }: AudioVisualizationProps) {
  const [selectedSegment, setSelectedSegment] = useState<number | null>(null);

  const getConfidenceColor = (confidence: number) => {
    if (confidence >= 90) return "bg-confidence-high";
    if (confidence >= 75) return "bg-confidence-medium";
    return "bg-confidence-low";
  };

  const getConfidenceLabel = (confidence: number) => {
    if (confidence >= 90) return "High";
    if (confidence >= 75) return "Medium";
    return "Low";
  };

  const getSegmentWidth = (text: string) => {
    // Calculate width based on text length, with min/max constraints
    const baseWidth = Math.max(24, Math.min(120, text.length * 8));
    return `${baseWidth}px`;
  };

  return (
    <div className="space-y-2">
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

      {/* Audio segments */}
      <div className="flex flex-wrap gap-1 justify-end">
        {segments.map((segment) => (
          <Tooltip key={segment.id}>
            <TooltipTrigger asChild>
              <button
                className={`
                  h-6 rounded-md relative confidence-block cursor-pointer
                  ${getConfidenceColor(segment.confidence)}
                  ${selectedSegment === segment.id ? 'ring-2 ring-primary ring-offset-1' : ''}
                `}
                style={{ width: getSegmentWidth(segment.text) }}
                onClick={() => setSelectedSegment(
                  selectedSegment === segment.id ? null : segment.id
                )}
              >
                <span className="sr-only">
                  {segment.text} ({segment.confidence}% confidence)
                </span>
              </button>
            </TooltipTrigger>
            <TooltipContent side="top" className="max-w-xs">
              <div className="space-y-1">
                <p className="font-medium">"{segment.text}"</p>
                <p className="text-xs opacity-80">
                  {segment.confidence}% confidence • {getConfidenceLabel(segment.confidence)}
                </p>
                <p className="text-xs opacity-60">
                  {(segment.startTime / 1000).toFixed(1)}s - {(segment.endTime / 1000).toFixed(1)}s
                </p>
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
              <span>
                Selected: "{segment.text}" ({segment.confidence}% confidence)
              </span>
            ) : null;
          })()}
        </div>
      )}
    </div>
  );
}
