import { useEffect, useState } from "react";
import type { LiveAudioSegment } from "@/hooks/use-audio-recorder";

interface LiveAudioVisualizationProps {
  segments: LiveAudioSegment[];
  currentAudioLevel?: number;
  isRecording?: boolean;
}

export default function LiveAudioVisualization({ segments, currentAudioLevel = 0, isRecording = false }: LiveAudioVisualizationProps) {
  const [animatedLevels, setAnimatedLevels] = useState<number[]>(Array(12).fill(0));

  useEffect(() => {
    if (!isRecording) {
      // Reset animation when not recording
      setAnimatedLevels(Array(12).fill(0));
      return;
    }

    const interval = setInterval(() => {
      setAnimatedLevels(prev => {
        const newLevels = [...prev];
        newLevels.shift(); // Remove first element
        newLevels.push(currentAudioLevel * 100 + Math.random() * 20); // Add current level with slight variation
        return newLevels;
      });
    }, 100); // Update every 100ms

    return () => clearInterval(interval);
  }, [currentAudioLevel, isRecording]);

  if (!isRecording && (!segments || segments.length === 0)) {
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
        {isRecording ? (
          // Show live animated dots during recording
          animatedLevels.map((level, index) => (
            <div
              key={index}
              className="rounded-full transition-all duration-100"
              style={{
                width: '3px',
                height: `${Math.max(3, Math.min(16, level / 5))}px`,
                backgroundColor: level > 10 ? '#ef4444' : '#9ca3af',
                opacity: 0.4 + (index / animatedLevels.length) * 0.6
              }}
            />
          ))
        ) : (
          // Show segment-based visualization when not recording
          segments.slice(-12).map((segment, index) => (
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
          ))
        )}
      </div>
    </div>
  );
}