import type { LiveAudioSegment } from "@/hooks/use-audio-recorder";

interface LiveAudioVisualizationProps {
  segments: LiveAudioSegment[];
}

export default function LiveAudioVisualization({ segments }: LiveAudioVisualizationProps) {
  if (!segments || segments.length === 0) {
    return (
      <div className="flex justify-center py-3">
        <div className="flex items-center gap-1">
          {Array.from({ length: 8 }).map((_, index) => (
            <div
              key={index}
              className="w-1 h-1 bg-gray-300 rounded-full opacity-50"
            />
          ))}
        </div>
      </div>
    );
  }

  return (
    <div className="flex justify-center py-3">
      <div className="flex items-center gap-0.5">
        {segments.slice(-12).map((segment, index) => (
          <div
            key={segment.id}
            className={`rounded-full transition-all duration-300 ${
              segment.isActive ? 'animate-pulse' : ''
            }`}
            style={{
              width: '3px',
              height: `${Math.max(3, Math.min(16, segment.averageLevel * 20))}px`,
              backgroundColor: segment.isActive ? '#3b82f6' : '#9ca3af'
            }}
          />
        ))}
      </div>
    </div>
  );
}