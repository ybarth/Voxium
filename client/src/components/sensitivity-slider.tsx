import { useState } from "react";
import { Slider } from "@/components/ui/slider";
import { Button } from "@/components/ui/button";
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip";
import { RotateCcw, Settings } from "lucide-react";
import { SENSITIVITY_PRESETS, ChunkAnalyzer } from "@/lib/chunk-analyzer";

interface SensitivitySliderProps {
  value: number;
  onChange: (value: number) => void;
  onReanalyze?: () => void;
  disabled?: boolean;
  showReanalyze?: boolean;
  vertical?: boolean;
}

export default function SensitivitySlider({ 
  value, 
  onChange, 
  onReanalyze, 
  disabled = false,
  showReanalyze = false,
  vertical = false 
}: SensitivitySliderProps) {
  const [isReanalyzing, setIsReanalyzing] = useState(false);
  
  const currentPreset = SENSITIVITY_PRESETS.find(preset => 
    Math.abs(preset.level - value) <= 5
  );
  
  const handleReanalyze = async () => {
    if (!onReanalyze) return;
    
    setIsReanalyzing(true);
    try {
      await onReanalyze();
    } finally {
      setIsReanalyzing(false);
    }
  };
  
  const getSliderMarks = () => {
    return SENSITIVITY_PRESETS.map(preset => ({
      value: preset.level,
      label: preset.name
    }));
  };
  
  return (
    <div className={`space-y-3 ${vertical ? 'h-48' : 'w-full'}`}>
      {/* Slider Header */}
      <div className="flex items-center justify-between">
        <div className="flex items-center space-x-2">
          <Settings className="w-4 h-4 text-muted-foreground" />
          <span className="text-sm font-medium">Chunking Sensitivity</span>
        </div>
        
        {showReanalyze && (
          <Tooltip>
            <TooltipTrigger asChild>
              <Button
                variant="ghost"
                size="sm"
                onClick={handleReanalyze}
                disabled={disabled || isReanalyzing}
                className="h-8 px-2"
              >
                <RotateCcw className={`w-3 h-3 ${isReanalyzing ? 'animate-spin' : ''}`} />
              </Button>
            </TooltipTrigger>
            <TooltipContent>
              <p>Reanalyze existing chunks with new sensitivity</p>
            </TooltipContent>
          </Tooltip>
        )}
      </div>
      
      {/* Current Setting Display */}
      <div className="text-xs text-muted-foreground">
        <div className="font-medium">
          {currentPreset ? currentPreset.name : `Custom (${value})`}
        </div>
        <div className="text-[10px] opacity-75">
          {currentPreset ? currentPreset.description : "Custom sensitivity level"}
        </div>
      </div>
      
      {/* Slider */}
      <div className={`relative ${vertical ? 'h-32' : 'w-full'}`}>
        <Slider
          value={[value]}
          onValueChange={(values) => onChange(values[0])}
          min={10}
          max={90}
          step={5}
          disabled={disabled}
          orientation={vertical ? "vertical" : "horizontal"}
          className={vertical ? "h-full" : "w-full"}
        />
        
        {/* Preset Markers */}
        <div className={`absolute ${vertical ? 'left-6 top-0 h-full flex flex-col justify-between' : 'top-6 left-0 w-full flex justify-between'}`}>
          {SENSITIVITY_PRESETS.map((preset) => (
            <Tooltip key={preset.level}>
              <TooltipTrigger asChild>
                <button
                  onClick={() => onChange(preset.level)}
                  disabled={disabled}
                  className={`
                    w-2 h-2 rounded-full border-2 transition-all duration-200
                    ${Math.abs(value - preset.level) <= 5 
                      ? 'bg-primary border-primary scale-125' 
                      : 'bg-background border-muted-foreground/50 hover:border-muted-foreground hover:scale-110'
                    }
                    ${disabled ? 'opacity-50 cursor-not-allowed' : 'cursor-pointer'}
                  `}
                />
              </TooltipTrigger>
              <TooltipContent side={vertical ? "right" : "top"}>
                <div className="space-y-1">
                  <p className="font-medium">{preset.name} ({preset.level})</p>
                  <p className="text-xs opacity-80">{preset.description}</p>
                  <div className="text-xs opacity-60 space-y-0.5">
                    <p>Pause threshold: {preset.thresholds.pauseMs}ms</p>
                    <p>ML boundary: {(preset.thresholds.mlBoundaryThreshold * 100).toFixed(0)}%</p>
                    <p>Max duration: {(preset.thresholds.maxSegmentDuration / 1000).toFixed(1)}s</p>
                  </div>
                </div>
              </TooltipContent>
            </Tooltip>
          ))}
        </div>
      </div>
      
      {/* Sensitivity Scale */}
      <div className="flex justify-between text-[10px] text-muted-foreground">
        <span>Less chunks</span>
        <span>More chunks</span>
      </div>
      
      {/* Current Thresholds Preview */}
      {!vertical && (
        <div className="text-[10px] text-muted-foreground bg-muted/50 rounded p-2">
          <div className="grid grid-cols-2 gap-x-4 gap-y-1">
            {(() => {
              const analyzer = new ChunkAnalyzer();
              const config = analyzer.getSensitivityConfig(value);
              return (
                <>
                  <div>Pause: {config.thresholds.pauseMs}ms</div>
                  <div>ML Boundary: {(config.thresholds.mlBoundaryThreshold * 100).toFixed(0)}%</div>
                  <div>Confidence: {config.thresholds.confidenceMin}%</div>
                  <div>Max Duration: {(config.thresholds.maxSegmentDuration / 1000).toFixed(1)}s</div>
                </>
              );
            })()}
          </div>
        </div>
      )}
    </div>
  );
}