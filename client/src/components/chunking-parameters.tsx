import { useState, useEffect } from "react";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Slider } from "@/components/ui/slider";
import { Textarea } from "@/components/ui/textarea";
import { Badge } from "@/components/ui/badge";
import { Separator } from "@/components/ui/separator";
import { 
  Settings2, 
  Zap, 
  FileText, 
  Edit3,
  ChevronDown,
  RotateCcw
} from "lucide-react";
import { 
  ChunkingConfig, 
  ChunkingMode, 
  DEFAULT_CHUNKING_CONFIG,
  ChunkingProcessor 
} from "@/lib/chunking-config";
import type { AudioSegment } from "@shared/schema";

interface ChunkingParametersProps {
  config: ChunkingConfig;
  onConfigChange: (config: ChunkingConfig) => void;
  segments?: AudioSegment[];
  originalText?: string;
  disabled?: boolean;
}

export default function ChunkingParameters({
  config,
  onConfigChange,
  segments = [],
  originalText = "",
  disabled = false
}: ChunkingParametersProps) {
  const [isExpanded, setIsExpanded] = useState(true); // Start expanded to show options
  const [processor] = useState(() => new ChunkingProcessor(config));

  // Update processor when config changes
  useEffect(() => {
    processor.updateConfig(config);
  }, [config, processor]);

  // Auto-expand when mode changes to show relevant settings
  useEffect(() => {
    setIsExpanded(true);
  }, [config.mode]);

  const handleModeChange = (mode: ChunkingMode) => {
    console.log('Changing chunking mode from', config.mode, 'to', mode);
    const newConfig = { ...config, mode };
    onConfigChange(newConfig);
    setIsExpanded(true); // Ensure settings are visible after mode change
  };

  const handleCadenceChange = (field: keyof typeof config.cadence, value: number) => {
    const newConfig = {
      ...config,
      cadence: { ...config.cadence, [field]: value }
    };
    onConfigChange(newConfig);
  };

  const handleGrammarChange = (field: keyof typeof config.grammar, value: any) => {
    const newConfig = {
      ...config,
      grammar: { ...config.grammar, [field]: value }
    };
    onConfigChange(newConfig);
  };

  const handleCustomTextChange = (text: string) => {
    // Parse custom text into chunks (split by double line breaks for now)
    const chunks = text.split('\n\n').filter(chunk => chunk.trim().length > 0);
    const manualChunks = chunks.map((chunk, index) => ({
      startIndex: 0,
      endIndex: chunk.length,
      text: chunk.trim()
    }));

    const newConfig = {
      ...config,
      custom: { manualChunks }
    };
    onConfigChange(newConfig);
  };

  const handleReset = () => {
    onConfigChange(DEFAULT_CHUNKING_CONFIG);
  };

  const getModeIcon = (mode: ChunkingMode) => {
    switch (mode) {
      case 'cadence': return <Zap className="w-4 h-4" />;
      case 'grammar': return <FileText className="w-4 h-4" />;
      case 'custom': return <Edit3 className="w-4 h-4" />;
    }
  };

  const getModeDescription = (mode: ChunkingMode) => {
    switch (mode) {
      case 'cadence': return 'Chunk based on speech rhythm and pauses';
      case 'grammar': return 'Chunk based on grammatical structure';
      case 'custom': return 'Manually define your own chunks';
    }
  };

  return (
    <Card className="p-4 bg-gradient-to-br from-slate-50 to-blue-50 border-slate-200">
      <div className="flex items-center justify-between mb-3">
        <div className="flex items-center space-x-2">
          <Settings2 className="w-4 h-4 text-slate-600" />
          <span className="text-sm font-medium text-slate-700">Chunking Parameters</span>
          <Badge variant="outline" className="text-xs">
            {config.mode}
          </Badge>
        </div>
        <div className="flex items-center space-x-2">
          <Button
            variant="ghost"
            size="sm"
            onClick={handleReset}
            disabled={disabled}
            className="h-8 px-2"
          >
            <RotateCcw className="w-3 h-3" />
          </Button>
          <Button
            variant="ghost"
            size="sm"
            onClick={() => setIsExpanded(!isExpanded)}
            disabled={disabled}
            className="h-8 px-2"
          >
            <ChevronDown className={`w-4 h-4 transition-transform ${isExpanded ? 'rotate-180' : ''}`} />
          </Button>
        </div>
      </div>

      {/* Mode Selection */}
      <div className="mb-4">
        <Select
          value={config.mode}
          onValueChange={(value) => handleModeChange(value as ChunkingMode)}
          disabled={disabled}
        >
          <SelectTrigger className="w-full">
            <SelectValue>
              <div className="flex items-center space-x-2">
                {getModeIcon(config.mode)}
                <span className="capitalize">{config.mode}-Based</span>
              </div>
            </SelectValue>
          </SelectTrigger>
          <SelectContent>
            <SelectItem value="cadence">
              <div className="flex items-center space-x-2">
                <Zap className="w-4 h-4" />
                <div>
                  <div>Cadence-Based</div>
                  <div className="text-xs text-muted-foreground">Speech rhythm & pauses</div>
                </div>
              </div>
            </SelectItem>
            <SelectItem value="grammar">
              <div className="flex items-center space-x-2">
                <FileText className="w-4 h-4" />
                <div>
                  <div>Grammar-Based</div>
                  <div className="text-xs text-muted-foreground">Grammatical structure</div>
                </div>
              </div>
            </SelectItem>
            <SelectItem value="custom">
              <div className="flex items-center space-x-2">
                <Edit3 className="w-4 h-4" />
                <div>
                  <div>Custom</div>
                  <div className="text-xs text-muted-foreground">Manual chunks</div>
                </div>
              </div>
            </SelectItem>
          </SelectContent>
        </Select>
        <p className="text-xs text-muted-foreground mt-1">
          {getModeDescription(config.mode)}
        </p>
      </div>

      {/* Mode-Specific Settings */}
      {isExpanded && (
        <div className="space-y-4">
          <Separator />
          
          {config.mode === 'cadence' && (
            <div className="space-y-4">
              <div>
                <label className="text-sm font-medium text-slate-700 mb-2 block">
                  Sensitivity: {config.cadence.sensitivity}%
                </label>
                <Slider
                  value={[config.cadence.sensitivity]}
                  onValueChange={(value) => handleCadenceChange('sensitivity', value[0])}
                  max={100}
                  step={5}
                  disabled={disabled}
                  className="w-full"
                />
                <p className="text-xs text-muted-foreground mt-1">
                  Higher values create more chunks
                </p>
              </div>

              <div>
                <label className="text-sm font-medium text-slate-700 mb-2 block">
                  Pause Threshold: {config.cadence.pauseThreshold}ms
                </label>
                <Slider
                  value={[config.cadence.pauseThreshold]}
                  onValueChange={(value) => handleCadenceChange('pauseThreshold', value[0])}
                  min={200}
                  max={2000}
                  step={100}
                  disabled={disabled}
                  className="w-full"
                />
              </div>

              <div>
                <label className="text-sm font-medium text-slate-700 mb-2 block">
                  Energy Threshold: {config.cadence.energyThreshold}%
                </label>
                <Slider
                  value={[config.cadence.energyThreshold]}
                  onValueChange={(value) => handleCadenceChange('energyThreshold', value[0])}
                  max={100}
                  step={5}
                  disabled={disabled}
                  className="w-full"
                />
              </div>
            </div>
          )}

          {config.mode === 'grammar' && (
            <div className="space-y-4">
              <div>
                <label className="text-sm font-medium text-slate-700 mb-2 block">
                  Grammar Level
                </label>
                <Select
                  value={config.grammar.level}
                  onValueChange={(value) => handleGrammarChange('level', value as 'clause' | 'sentence' | 'paragraph')}
                  disabled={disabled}
                >
                  <SelectTrigger>
                    <SelectValue placeholder="Select grammar level">
                      <span className="capitalize">{config.grammar.level}</span>
                    </SelectValue>
                  </SelectTrigger>
                  <SelectContent>
                    <SelectItem value="clause">
                      <div>
                        <div>Clause</div>
                        <div className="text-xs text-muted-foreground">Split at commas, conjunctions</div>
                      </div>
                    </SelectItem>
                    <SelectItem value="sentence">
                      <div>
                        <div>Sentence</div>
                        <div className="text-xs text-muted-foreground">Split at periods, exclamations</div>
                      </div>
                    </SelectItem>
                    <SelectItem value="paragraph">
                      <div>
                        <div>Paragraph</div>
                        <div className="text-xs text-muted-foreground">Split at paragraph breaks</div>
                      </div>
                    </SelectItem>
                  </SelectContent>
                </Select>
                <p className="text-xs text-muted-foreground mt-1">
                  {config.grammar.level === 'clause' && 'Split at commas, conjunctions, and clauses'}
                  {config.grammar.level === 'sentence' && 'Split at sentence boundaries (periods, exclamations)'}
                  {config.grammar.level === 'paragraph' && 'Split at paragraph breaks'}
                </p>
              </div>

              <div>
                <label className="text-sm font-medium text-slate-700 mb-2 block">
                  Grammar Strictness: {config.grammar.strictness}%
                </label>
                <Slider
                  value={[config.grammar.strictness]}
                  onValueChange={(value) => handleGrammarChange('strictness', value[0])}
                  max={100}
                  step={10}
                  disabled={disabled}
                  className="w-full"
                />
                <p className="text-xs text-muted-foreground mt-1">
                  How strictly to follow grammar rules vs natural speech patterns
                </p>
              </div>
            </div>
          )}

          {config.mode === 'custom' && (
            <div className="space-y-4">
              <div>
                <label className="text-sm font-medium text-slate-700 mb-2 block">
                  Custom Chunks
                </label>
                <Textarea
                  placeholder="Enter your text with double line breaks between chunks..."
                  value={config.custom.manualChunks.map(chunk => chunk.text).join('\n\n')}
                  onChange={(e) => handleCustomTextChange(e.target.value)}
                  disabled={disabled}
                  className="min-h-[120px] resize-none"
                />
                <p className="text-xs text-muted-foreground mt-1">
                  Separate chunks with double line breaks. {config.custom.manualChunks.length} chunks defined.
                </p>
              </div>

              {config.custom.manualChunks.length > 0 && (
                <div className="space-y-2">
                  <label className="text-sm font-medium text-slate-700">Preview:</label>
                  <div className="space-y-1 max-h-32 overflow-y-auto">
                    {config.custom.manualChunks.map((chunk, index) => (
                      <div key={index} className="p-2 bg-white rounded border text-xs">
                        <Badge variant="secondary" className="text-xs mb-1">
                          Chunk {index + 1}
                        </Badge>
                        <div className="text-slate-600 line-clamp-2">
                          {chunk.text}
                        </div>
                      </div>
                    ))}
                  </div>
                </div>
              )}
            </div>
          )}
        </div>
      )}
    </Card>
  );
}