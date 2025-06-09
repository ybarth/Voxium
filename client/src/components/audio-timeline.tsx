import { useState, useRef, useEffect } from 'react';
import { AudioSegment } from '@shared/schema';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Play, Pause, Plus } from 'lucide-react';
import { cn } from '@/lib/utils';

interface AudioTimelineProps {
  segments: AudioSegment[];
  onSegmentsReorder: (newSegments: AudioSegment[]) => void;
  onInsertAt: (position: number) => void;
  onPlayFromPosition: (position: number) => void;
  onCursorPositionChange: (position: number) => void;
  isPlaying?: boolean;
  currentPlayPosition?: number;
}

interface TimelineCursor {
  position: number; // Index in segments array
  isVisible: boolean;
}

export default function AudioTimeline({
  segments,
  onSegmentsReorder,
  onInsertAt,
  onPlayFromPosition,
  onCursorPositionChange,
  isPlaying = false,
  currentPlayPosition = 0
}: AudioTimelineProps) {
  const [cursor, setCursor] = useState<TimelineCursor>({ position: 0, isVisible: true });
  const [draggedSegment, setDraggedSegment] = useState<number | null>(null);
  const [dragOverPosition, setDragOverPosition] = useState<number | null>(null);
  const timelineRef = useRef<HTMLDivElement>(null);

  // Update cursor position based on playback
  useEffect(() => {
    if (isPlaying && currentPlayPosition < segments.length) {
      setCursor(prev => ({ ...prev, position: currentPlayPosition }));
    }
  }, [isPlaying, currentPlayPosition, segments.length]);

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
    
    // Remove dragged item
    newSegments.splice(draggedSegment, 1);
    
    // Insert at new position
    const insertIndex = draggedSegment < targetIndex ? targetIndex - 1 : targetIndex;
    newSegments.splice(insertIndex, 0, draggedItem);
    
    // Update order property for all segments
    const reorderedSegments = newSegments.map((segment, index) => ({
      ...segment,
      order: index
    }));
    
    onSegmentsReorder(reorderedSegments);
    
    // Update cursor if it was affected by the move
    if (cursor.position === draggedSegment) {
      setCursor(prev => ({ ...prev, position: insertIndex }));
    }
    
    setDraggedSegment(null);
    setDragOverPosition(null);
  };

  const handleCursorMove = (newPosition: number) => {
    const clampedPosition = Math.max(0, Math.min(newPosition, segments.length));
    setCursor({ position: clampedPosition, isVisible: true });
    // Notify parent component of cursor position change
    onCursorPositionChange(clampedPosition);
  };

  const handlePlayFromCursor = () => {
    onPlayFromPosition(cursor.position);
  };

  const handleInsertAtCursor = () => {
    onInsertAt(cursor.position);
  };

  const formatSegmentText = (text: string, maxLength: number = 50) => {
    return text.length > maxLength ? text.substring(0, maxLength) + '...' : text;
  };

  return (
    <div className="space-y-4">
      {/* Timeline Controls */}
      <div className="flex items-center justify-between p-3 bg-gray-50 rounded-lg">
        <div className="flex items-center space-x-3">
          <Button
            variant="outline"
            size="sm"
            onClick={handlePlayFromCursor}
            className="flex items-center space-x-1"
          >
            {isPlaying ? <Pause className="w-4 h-4" /> : <Play className="w-4 h-4" />}
            <span>Play from cursor</span>
          </Button>
          
          <Button
            variant="outline"
            size="sm"
            onClick={handleInsertAtCursor}
            className="flex items-center space-x-1 bg-blue-50 hover:bg-blue-100"
          >
            <Plus className="w-4 h-4" />
            <span>Insert here</span>
          </Button>
        </div>
        
        <div className="text-sm text-gray-600">
          Cursor at position: {cursor.position} / {segments.length}
        </div>
      </div>

      {/* Timeline */}
      <div ref={timelineRef} className="relative">
        <div className="flex flex-col space-y-2">
          {segments.map((segment, index) => (
            <div key={segment.id} className="relative">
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
                  currentPlayPosition === index && isPlaying && "ring-2 ring-green-400 bg-green-50"
                )}
                draggable
                onDragStart={(e) => handleSegmentDragStart(index, e)}
                onDragOver={(e) => handleSegmentDragOver(index, e)}
                onDrop={(e) => handleSegmentDrop(index, e)}
                onClick={() => handleCursorMove(index)}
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
                    </div>
                    
                    <p className="text-sm text-gray-800 leading-relaxed">
                      {formatSegmentText(segment.text)}
                    </p>
                    
                    {segment.text.length > 50 && (
                      <button
                        className="text-xs text-blue-600 hover:text-blue-800 mt-1"
                        onClick={(e) => {
                          e.stopPropagation();
                          // Toggle full text display
                        }}
                      >
                        Show full text
                      </button>
                    )}
                  </div>
                  
                  <div className="flex flex-col items-end space-y-1 ml-3">
                    <button
                      className="text-xs text-blue-600 hover:text-blue-800 px-2 py-1 rounded hover:bg-blue-50"
                      onClick={(e) => {
                        e.stopPropagation();
                        handleCursorMove(index + 1);
                        handleInsertAtCursor();
                      }}
                    >
                      Insert After
                    </button>
                  </div>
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
          
          {/* Final drop zone */}
          <div
            className={cn(
              "h-1 transition-all duration-200",
              dragOverPosition === segments.length && draggedSegment !== null
                ? "bg-blue-300 h-2"
                : "bg-transparent"
            )}
            onDragOver={(e) => handleSegmentDragOver(segments.length, e)}
            onDrop={(e) => handleSegmentDrop(segments.length, e)}
          />
        </div>
      </div>

      {/* Cursor Controls */}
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
    </div>
  );
}