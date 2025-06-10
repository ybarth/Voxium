import { useEffect, useState } from "react";

interface RecordingWaveformProps {
  isRecording: boolean;
  audioLevel: number;
  isPaused: boolean;
}

export default function RecordingWaveform({ isRecording, audioLevel, isPaused }: RecordingWaveformProps) {
  const [waveformData, setWaveformData] = useState<number[]>(Array(50).fill(0));

  useEffect(() => {
    if (!isRecording || isPaused) return;

    const interval = setInterval(() => {
      setWaveformData(prev => {
        const newData = [...prev];
        newData.shift(); // Remove first element
        newData.push(audioLevel * 100); // Add new level
        return newData;
      });
    }, 50); // Update every 50ms for smooth animation

    return () => clearInterval(interval);
  }, [isRecording, audioLevel, isPaused]);

  if (!isRecording) {
    return null;
  }

  return (
    <div className="flex items-center justify-center h-16 bg-gray-900/10 rounded-lg px-4">
      <div className="flex items-center gap-0.5 h-full">
        {waveformData.map((level, index) => (
          <div
            key={index}
            className={`bg-gradient-to-t rounded-full transition-all duration-75 ${
              isPaused 
                ? 'from-gray-400 to-gray-300' 
                : 'from-red-500 to-red-400'
            }`}
            style={{
              width: '2px',
              height: `${Math.max(2, Math.min(48, level))}px`,
              opacity: index > 40 ? 1 : 0.3 + (index / 40) * 0.7
            }}
          />
        ))}
        
        {/* Current level indicator */}
        <div
          className={`bg-gradient-to-t rounded-full w-1 transition-all duration-100 ${
            isPaused 
              ? 'from-gray-500 to-gray-400' 
              : 'from-red-600 to-red-500 animate-pulse'
          }`}
          style={{
            height: `${Math.max(4, Math.min(52, audioLevel * 120))}px`
          }}
        />
      </div>
    </div>
  );
}