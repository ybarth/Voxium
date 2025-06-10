import { useState, useRef, useEffect } from 'react';
import { AudioSegment } from '@shared/schema';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Play, Pause, Plus, Split, Merge, Scissors } from 'lucide-react';
import { cn } from '@/lib/utils';
import { ChunkAnalyzer } from '@/lib/chunk-analyzer';

interface CustomAudioTimelineProps {
  segments: AudioSegment[];
  onSegmentsReorder: (newSegments: AudioSegment[]) => void;
  onInsertAt: (position: number) => void;
  onPlayFromPosition: (position: number) => void;
  onCursorPositionChange: (position: number) => void;
  isPlaying?: boolean;
  currentPlayPosition?: number;
  isCustomMode?: boolean;
}

interface TimelineCursor {
  position: number;
  isVisible: boolean;
}

export default function CustomAudioTimeline({
  segments,
  onSegmentsReorder,
  onInsertAt,
  onPlayFromPosition,
  onCursorPositionChange,
  isPlaying = false,
  currentPlayPosition = 0,
  isCustomMode = false
}: CustomAudioTimelineProps) {
  // Debug logging
  console.log('CustomAudioTimeline render:', { isCustomMode, segmentsCount: segments.length });
  const [draggedSegment, setDraggedSegment] = useState<number | null>(null);
  const [dragOverPosition, setDragOverPosition] = useState<number | null>(null);
  const [focusedSegment, setFocusedSegment] = useState<number | null>(null);
  const timelineRef = useRef<HTMLDivElement>(null);
  const chunkAnalyzer = new ChunkAnalyzer();

  const cursor = { position: currentPlayPosition, isVisible: true };

  // Keyboard shortcuts for custom mode
  useEffect(() => {
    if (!isCustomMode) {
      console.log('Custom mode disabled, no keyboard shortcuts');
      return;
    }

    const handleKeyDown = (e: KeyboardEvent) => {
      console.log('Key pressed:', e.key, 'Alt:', e.altKey, 'Focused segment:', focusedSegment);
      
      if (!e.altKey || focusedSegment === null) return;

      switch (e.key) {
        case 'ArrowLeft':
          e.preventDefault();
          console.log('Executing merge previous for segment', focusedSegment);
          handleMergePrevious(focusedSegment);
          break;
        case 'ArrowRight':
          e.preventDefault();
          console.log('Executing merge next for segment', focusedSegment);
          handleMergeNext(focusedSegment);
          break;
        case 'x':
        case 'X':
          e.preventDefault();
          console.log('Executing split for segment', focusedSegment);
          handleSplitSegment(focusedSegment);
          break;
      }
    };

    console.log('Attaching keyboard shortcuts for custom mode');
    document.addEventListener('keydown', handleKeyDown);
    return () => {
      console.log('Removing keyboard shortcuts');
      document.removeEventListener('keydown', handleKeyDown);
    };
  }, [isCustomMode, focusedSegment, segments]);

  const handleCursorMove = (newPosition: number) => {
    const clampedPosition = Math.max(0, Math.min(newPosition, segments.length));
    onCursorPositionChange(clampedPosition);
  };

  const handleSegmentFocus = (index: number) => {
    setFocusedSegment(index);
    handleCursorMove(index);
  };

  const handleSplitSegment = (segmentIndex: number) => {
    const segment = segments[segmentIndex];
    if (!segment) return;

    // Use cadence algorithm to find best split point
    const splitPoint = findBestSplitPoint(segment.text);
    
    if (splitPoint > 0 && splitPoint < segment.text.length) {
      const firstPart = segment.text.slice(0, splitPoint).trim();
      const secondPart = segment.text.slice(splitPoint).trim();

      if (firstPart.length > 0 && secondPart.length > 0) {
        const newSegments = [...segments];
        
        // Update first segment
        newSegments[segmentIndex] = {
          ...segment,
          text: firstPart
        };

        // Insert second segment
        const secondSegment: AudioSegment = {
          id: Date.now() + Math.random() * 1000,
          text: secondPart,
          confidence: segment.confidence,
          order: segment.order + 0.5,
          startTime: segment.startTime,
          endTime: segment.endTime,
          messageId: segment.messageId
        };

        newSegments.splice(segmentIndex + 1, 0, secondSegment);

        // Reorder all segments
        const reorderedSegments = newSegments.map((seg, idx) => ({
          ...seg,
          order: idx
        }));

        onSegmentsReorder(reorderedSegments);
        console.log(`Split segment ${segmentIndex + 1} into two parts`);
      }
    }
  };

  const handleMergePrevious = (segmentIndex: number) => {
    if (segmentIndex <= 0) return;

    const currentSegment = segments[segmentIndex];
    const previousSegment = segments[segmentIndex - 1];

    if (currentSegment && previousSegment) {
      const newSegments = [...segments];
      
      // Merge texts
      newSegments[segmentIndex - 1] = {
        ...previousSegment,
        text: `${previousSegment.text} ${currentSegment.text}`.trim()
      };

      // Remove current segment
      newSegments.splice(segmentIndex, 1);

      // Reorder
      const reorderedSegments = newSegments.map((seg, idx) => ({
        ...seg,
        order: idx
      }));

      onSegmentsReorder(reorderedSegments);
      setFocusedSegment(segmentIndex - 1);
      console.log(`Merged segment ${segmentIndex + 1} with previous segment`);
    }
  };

  const handleMergeNext = (segmentIndex: number) => {
    if (segmentIndex >= segments.length - 1) return;

    const currentSegment = segments[segmentIndex];
    const nextSegment = segments[segmentIndex + 1];

    if (currentSegment && nextSegment) {
      const newSegments = [...segments];
      
      // Merge texts
      newSegments[segmentIndex] = {
        ...currentSegment,
        text: `${currentSegment.text} ${nextSegment.text}`.trim()
      };

      // Remove next segment
      newSegments.splice(segmentIndex + 1, 1);

      // Reorder
      const reorderedSegments = newSegments.map((seg, idx) => ({
        ...seg,
        order: idx
      }));

      onSegmentsReorder(reorderedSegments);
      console.log(`Merged segment ${segmentIndex + 1} with next segment`);
    }
  };

  const findBestSplitPoint = (text: string): number => {
    // Simple heuristic: look for sentence boundaries, then clause boundaries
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

  const handleSegmentDragStart = (index: number, e: React.DragEvent) => {
    setDraggedSegment(index);
    e.dataTransfer.effectAllowed = 'move';
    e.dataTransfer.setData('text/plain', index.toString());
  };

  const handleSegmentDragOver = (index: number, e: React.DragEvent) => {
    e.preventDefault();
    e.dataTransfer.dropEffect = 'move';
    setDragOverPosition(index);
  };

  const handleSegmentDrop = (targetIndex: number, e: React.DragEvent) => {
    e.preventDefault();
    
    if (draggedSegment === null) return;
    
    const newSegments = [...segments];
    const draggedItem = newSegments[draggedSegment];
    
    newSegments.splice(draggedSegment, 1);
    const insertIndex = draggedSegment < targetIndex ? targetIndex - 1 : targetIndex;
    newSegments.splice(insertIndex, 0, draggedItem);
    
    const reorderedSegments = newSegments.map((segment, index) => ({
      ...segment,
      order: index
    }));
    
    onSegmentsReorder(reorderedSegments);
    
    if (cursor.position === draggedSegment) {
      onCursorPositionChange(insertIndex);
    }
    
    setDraggedSegment(null);
    setDragOverPosition(null);
  };

  const formatSegmentText = (text: string, maxLength: number = 50) => {
    return text.length > maxLength ? text.substring(0, maxLength) + '...' : text;
  };

  return (
    <div className="space-y-4 h-full">
      {/* Timeline Controls - Fixed header */}
      <div className="flex items-center justify-between p-3 bg-gray-50 rounded-lg flex-shrink-0">
        <div className="flex items-center space-x-3">
          <Button
            variant="outline"
            size="sm"
            onClick={() => onPlayFromPosition(cursor.position)}
            className="flex items-center space-x-1"
          >
            {isPlaying ? <Pause className="w-4 h-4" /> : <Play className="w-4 h-4" />}
            <span>Play from cursor</span>
          </Button>
          
          <Button
            variant="outline"
            size="sm"
            onClick={() => onInsertAt(cursor.position)}
            className="flex items-center space-x-1 bg-blue-50 hover:bg-blue-100"
          >
            <Plus className="w-4 h-4" />
            <span>Insert here</span>
          </Button>

          {isCustomMode && (
            <div className="text-xs text-gray-500">
              {focusedSegment !== null ? `Focused: Chunk ${focusedSegment + 1}` : 'Click a chunk to focus'}
            </div>
          )}
        </div>
        
        <div className="text-sm text-gray-600">
          Cursor at position: {cursor.position} / {segments.length}
        </div>
      </div>

      {/* Timeline - Scrollable content */}
      <div ref={timelineRef} className="relative flex-1 overflow-y-auto">
        <div className="flex flex-col space-y-2 pb-4">
          {segments.map((segment, index) => (
            <div key={`segment-${segment.id}-${index}`} className="relative">
              {/* Cursor indicator */}
              {cursor.position === index && cursor.isVisible && (
                <div className="absolute -left-1 top-0 w-1 h-full bg-blue-500 rounded z-10">
                  <div className="absolute -left-2 top-2 w-5 h-5 bg-blue-500 rounded-full border-2 border-white shadow-lg" />
                </div>
              )}
              
              {/* Drag drop zone before segment */}
              <div
                className={cn(
                  "h-1 transition-all duration-200",
                  dragOverPosition === index && draggedSegment !== null && draggedSegment !== index
                    ? "bg-blue-300 h-2"
                    : "bg-transparent"
                )}
                onDragOver={(e) => handleSegmentDragOver(index, e)}
                onDrop={(e) => handleSegmentDrop(index, e)}
              />
              
              {/* Audio Segment */}
              <Card
                className={cn(
                  "p-4 cursor-move transition-all duration-200 hover:shadow-md",
                  draggedSegment === index && "opacity-50 rotate-1",
                  dragOverPosition === index && "ring-2 ring-blue-300",
                  currentPlayPosition === index && isPlaying && "ring-2 ring-green-400 bg-green-50",
                  focusedSegment === index && isCustomMode && "ring-2 ring-purple-400 bg-purple-50"
                )}
                draggable
                onDragStart={(e) => handleSegmentDragStart(index, e)}
                onDragOver={(e) => handleSegmentDragOver(index, e)}
                onDrop={(e) => handleSegmentDrop(index, e)}
                onClick={() => handleSegmentFocus(index)}
                tabIndex={0}
                onKeyDown={(e) => {
                  if (e.key === 'Enter' || e.key === ' ') {
                    handleSegmentFocus(index);
                  }
                }}
              >
                <div className="flex items-start justify-between">
                  <div className="flex-1">
                    <div className="flex items-center space-x-2 mb-2">
                      <span className="text-xs font-medium text-gray-500 bg-gray-100 px-2 py-1 rounded">
                        Segment {index + 1}
                      </span>
                      <span className="text-xs text-gray-400">
                        {segment.confidence ? `${Math.round(segment.confidence * 100)}% confidence` : ''}
                      </span>
                      {focusedSegment === index && isCustomMode && (
                        <span className="text-xs text-purple-600 bg-purple-100 px-2 py-1 rounded">
                          Focused
                        </span>
                      )}
                    </div>
                    
                    <p className="text-sm text-gray-800 leading-relaxed">
                      {formatSegmentText(segment.text)}
                    </p>
                  </div>
                  
                  {/* Custom mode editing controls */}
                  {isCustomMode && (
                    <div className="flex flex-col space-y-1 ml-3 bg-purple-50 border border-purple-200 rounded p-1">
                      <div className="text-xs text-purple-600 mb-1">Edit</div>
                      <Button
                        variant="ghost"
                        size="sm"
                        onClick={(e) => {
                          e.stopPropagation();
                          console.log('Split button clicked for segment', index);
                          handleSplitSegment(index);
                        }}
                        className="text-xs px-2 py-1 h-6 bg-white hover:bg-purple-100"
                        title="Split chunk (Alt+X)"
                      >
                        <Scissors className="w-3 h-3" />
                      </Button>
                      
                      {index > 0 && (
                        <Button
                          variant="ghost"
                          size="sm"
                          onClick={(e) => {
                            e.stopPropagation();
                            console.log('Merge previous button clicked for segment', index);
                            handleMergePrevious(index);
                          }}
                          className="text-xs px-2 py-1 h-6 bg-white hover:bg-purple-100"
                          title="Merge with previous (Alt+←)"
                        >
                          ← Merge
                        </Button>
                      )}
                      
                      {index < segments.length - 1 && (
                        <Button
                          variant="ghost"
                          size="sm"
                          onClick={(e) => {
                            e.stopPropagation();
                            console.log('Merge next button clicked for segment', index);
                            handleMergeNext(index);
                          }}
                          className="text-xs px-2 py-1 h-6 bg-white hover:bg-purple-100"
                          title="Merge with next (Alt+→)"
                        >
                          Merge →
                        </Button>
                      )}
                    </div>
                  )}
                </div>
              </Card>
            </div>
          ))}
          
          {/* End cursor position */}
          {cursor.position === segments.length && cursor.isVisible && (
            <div className="relative">
              <div className="absolute -left-1 top-0 w-1 h-8 bg-blue-500 rounded">
                <div className="absolute -left-2 top-2 w-5 h-5 bg-blue-500 rounded-full border-2 border-white shadow-lg" />
              </div>
              <div className="h-8 flex items-center text-sm text-gray-500 ml-8">
                End of timeline
              </div>
            </div>
          )}
        </div>
      </div>

      {/* Cursor Controls and Keyboard Shortcuts */}
      <div className="space-y-2 flex-shrink-0">
        <div className="flex items-center justify-center space-x-2 p-2 bg-gray-50 rounded">
          <Button
            variant="outline"
            size="sm"
            onClick={() => handleCursorMove(cursor.position - 1)}
            disabled={cursor.position <= 0}
          >
            ← Prev
          </Button>
          
          <span className="text-sm font-medium px-3">
            Position: {cursor.position}
          </span>
          
          <Button
            variant="outline"
            size="sm"
            onClick={() => handleCursorMove(cursor.position + 1)}
            disabled={cursor.position >= segments.length}
          >
            Next →
          </Button>
        </div>

        {/* Keyboard Shortcuts Help */}
        {isCustomMode && (
          <div className="text-xs text-gray-600 bg-blue-50 p-2 rounded border border-blue-200">
            <div className="font-medium mb-1">Keyboard Shortcuts (focus a chunk first):</div>
            <div className="space-y-0.5">
              <div><kbd className="px-1 py-0.5 bg-gray-200 rounded text-xs">Alt + ←</kbd> Merge with previous chunk</div>
              <div><kbd className="px-1 py-0.5 bg-gray-200 rounded text-xs">Alt + →</kbd> Merge with next chunk</div>
              <div><kbd className="px-1 py-0.5 bg-gray-200 rounded text-xs">Alt + X</kbd> Split chunk in half</div>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}