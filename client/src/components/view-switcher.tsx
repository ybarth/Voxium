import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { AudioLines, FileText } from 'lucide-react';
import { cn } from '@/lib/utils';

export type ViewMode = 'chunks' | 'waveform';

interface ViewSwitcherProps {
  currentView: ViewMode;
  onViewChange: (view: ViewMode) => void;
  hasAudio: boolean;
  isRecording: boolean;
}

export default function ViewSwitcher({ 
  currentView, 
  onViewChange, 
  hasAudio, 
  isRecording 
}: ViewSwitcherProps) {
  return (
    <Card className="p-2 bg-gradient-to-r from-blue-50 to-purple-50 border border-blue-200">
      <div className="flex items-center space-x-2">
        <span className="text-sm font-medium text-gray-700">View:</span>
        
        <Button
          variant={currentView === 'chunks' ? 'default' : 'outline'}
          size="sm"
          onClick={() => onViewChange('chunks')}
          disabled={isRecording}
          className={cn(
            "flex items-center space-x-2",
            currentView === 'chunks' && "bg-blue-600 hover:bg-blue-700"
          )}
        >
          <FileText className="w-4 h-4" />
          <span>Text Chunks</span>
        </Button>
        
        <Button
          variant={currentView === 'waveform' ? 'default' : 'outline'}
          size="sm"
          onClick={() => onViewChange('waveform')}
          disabled={!hasAudio && !isRecording}
          className={cn(
            "flex items-center space-x-2",
            currentView === 'waveform' && "bg-purple-600 hover:bg-purple-700"
          )}
        >
          <AudioLines className="w-4 h-4" />
          <span>Audio Waveform</span>
        </Button>
        
        {isRecording && (
          <div className="flex items-center space-x-2 ml-4 px-3 py-1 bg-red-100 rounded-full">
            <div className="w-2 h-2 bg-red-500 rounded-full animate-pulse" />
            <span className="text-xs text-red-600 font-medium">Recording - Waveform View Active</span>
          </div>
        )}
        
        {!hasAudio && !isRecording && (
          <span className="text-xs text-gray-500 ml-2">
            Record or upload audio to enable waveform view
          </span>
        )}
      </div>
    </Card>
  );
}