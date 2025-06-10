import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Card } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { Palette, Download, Share, MoreVertical, Undo, Redo, Code, Eye, Plus, MessageCircle, EyeOff, Minus, ChevronLeft, ChevronRight } from "lucide-react";
import type { CanvasArtifact } from "@shared/schema";

interface CanvasPanelProps {
  conversationId: number | null;
  onToggleChat?: () => void;
  chatVisible?: boolean;
  layoutMode?: 'split' | 'chat-full' | 'canvas-full' | 'vertical';
}

export default function CanvasPanel({ conversationId, onToggleChat, chatVisible, layoutMode }: CanvasPanelProps) {
  const [activeTab, setActiveTab] = useState<string>("0");
  const [viewMode, setViewMode] = useState<"code" | "preview">("preview");
  const [canvasHeight, setCanvasHeight] = useState("60vh");
  const [showCanvas, setShowCanvas] = useState(true);

  // Fetch canvas artifacts for current conversation
  const { data: artifacts = [] } = useQuery<CanvasArtifact[]>({
    queryKey: ['/api/conversations', conversationId, 'artifacts'],
    enabled: !!conversationId,
  });

  const currentArtifact = artifacts[parseInt(activeTab)] || null;

  const adjustCanvasHeight = (direction: 'increase' | 'decrease') => {
    const currentValue = parseFloat(canvasHeight.replace('vh', ''));
    const delta = direction === 'increase' ? 5 : -5;
    const newValue = Math.max(20, Math.min(80, currentValue + delta));
    setCanvasHeight(`${newValue}vh`);
  };

  const setPresetCanvasHeight = (size: 'small' | 'medium' | 'large') => {
    const heights = {
      small: '40vh',
      medium: '60vh',
      large: '80vh'
    };
    setCanvasHeight(heights[size]);
  };

  const getCanvasStyle = () => {
    return { 
      height: canvasHeight,
      minHeight: '200px',
      maxHeight: '85vh'
    };
  };

  return (
    <div className="w-full bg-canvas border-l border-border flex flex-col">
      {/* Canvas Header */}
      <Card className="border-b rounded-none bg-card border-l-0 border-r-0 border-t-0">
        <div className="px-6 py-4 flex items-center justify-between">
          <div className="flex items-center space-x-3">
            <div className="w-8 h-8 bg-secondary rounded-lg flex items-center justify-center">
              <Palette className="text-secondary-foreground w-4 h-4" />
            </div>
            <div>
              <h2 className="text-lg font-semibold text-primary">Voxium Canvas</h2>
              <p className="text-sm text-muted-foreground">Interactive workspace</p>
            </div>
          </div>
          <div className="flex items-center space-x-2">
            {/* Canvas Show/Hide Toggle */}
            <Button 
              variant="ghost" 
              size="sm"
              onClick={() => setShowCanvas(!showCanvas)}
              title={showCanvas ? "Hide canvas content" : "Show canvas content"}
            >
              {showCanvas ? <ChevronLeft className="w-4 h-4" /> : <ChevronRight className="w-4 h-4" />}
            </Button>
            
            {onToggleChat && (
              <Button 
                variant="ghost" 
                size="sm"
                onClick={onToggleChat}
                title={chatVisible ? "Hide chat panel" : "Show chat panel"}
              >
                {chatVisible ? <EyeOff className="w-4 h-4" /> : <MessageCircle className="w-4 h-4" />}
              </Button>
            )}
            <Button variant="ghost" size="sm">
              <Download className="w-4 h-4" />
            </Button>
            <Button variant="ghost" size="sm">
              <Share className="w-4 h-4" />
            </Button>
            <Button variant="ghost" size="sm">
              <MoreVertical className="w-4 h-4" />
            </Button>
          </div>
        </div>
      </Card>

      {/* Canvas Tabs */}
      {showCanvas && artifacts.length > 0 && (
        <Card className="border-b rounded-none bg-card border-l-0 border-r-0 border-t-0">
          <div className="px-6 py-2">
            <Tabs value={activeTab} onValueChange={setActiveTab}>
              <TabsList className="bg-transparent p-0 h-auto space-x-1">
                {artifacts.map((artifact, index) => (
                  <TabsTrigger
                    key={artifact.id}
                    value={index.toString()}
                    className="px-3 py-2 text-sm font-medium data-[state=active]:bg-secondary/10 data-[state=active]:text-secondary border border-transparent data-[state=active]:border-secondary/20"
                  >
                    {artifact.title}
                  </TabsTrigger>
                ))}
                <Button variant="ghost" size="sm" className="px-3 py-2">
                  <Plus className="w-3 h-3 mr-1" />
                  New
                </Button>
              </TabsList>
            </Tabs>
          </div>
        </Card>
      )}

      {/* Canvas Content */}
      {showCanvas && (
        <div 
          className="border-t rounded-none bg-white border-l-0 border-r-0 border-b-0 shrink-0 transition-all duration-300 relative flex-1"
          style={getCanvasStyle()}
        >
          {/* Canvas Resize Controls */}
          <div className="absolute top-0 left-0 right-0 h-8 bg-muted/20 border-b border-border flex items-center justify-between px-2" style={{ zIndex: 20 }}>
            <div className="flex items-center space-x-1">
              <Button
                variant="ghost"
                size="sm"
                onClick={() => adjustCanvasHeight('decrease')}
                className="h-6 w-6 p-0"
                title="Decrease height"
              >
                <Minus className="w-3 h-3" />
              </Button>
              <Button
                variant="ghost"
                size="sm"
                onClick={() => adjustCanvasHeight('increase')}
                className="h-6 w-6 p-0"
                title="Increase height"
              >
                <Plus className="w-3 h-3" />
              </Button>
            </div>
            
            <div className="flex items-center space-x-1">
              <Button
                variant="ghost"
                size="sm"
                onClick={() => setPresetCanvasHeight('small')}
                className="h-6 px-2 text-xs"
                title="Small size"
              >
                S
              </Button>
              <Button
                variant="ghost"
                size="sm"
                onClick={() => setPresetCanvasHeight('medium')}
                className="h-6 px-2 text-xs"
                title="Medium size"
              >
                M
              </Button>
              <Button
                variant="ghost"
                size="sm"
                onClick={() => setPresetCanvasHeight('large')}
                className="h-6 px-2 text-xs"
                title="Large size"
              >
                L
              </Button>
            </div>
            
            <span className="text-xs text-muted-foreground">{canvasHeight}</span>
          </div>

          <div className="h-full overflow-hidden pt-8">
            {!conversationId ? (
              <div className="h-full flex items-center justify-center p-8">
                <div className="text-center">
                  <Palette className="w-12 h-12 text-muted-foreground mx-auto mb-4" />
                  <h3 className="text-lg font-semibold mb-2">Canvas Ready</h3>
                  <p className="text-muted-foreground">
                    Start a conversation to create and edit content together
                  </p>
                </div>
              </div>
            ) : artifacts.length === 0 ? (
              <div className="h-full flex items-center justify-center p-8">
                <div className="text-center">
                  <Code className="w-12 h-12 text-muted-foreground mx-auto mb-4" />
                  <h3 className="text-lg font-semibold mb-2">No artifacts yet</h3>
                  <p className="text-muted-foreground">
                    Ask the AI to create something and it will appear here
                  </p>
                </div>
              </div>
            ) : (
              <div className="h-full flex flex-col">
                {/* Canvas Toolbar */}
                <Card className="border-b rounded-none bg-muted/50 border-l-0 border-r-0 border-t-0">
                  <div className="px-4 py-2 flex items-center justify-between">
                    <div className="flex items-center space-x-2">
                      <Button variant="ghost" size="sm">
                        <Undo className="w-3 h-3" />
                      </Button>
                      <Button variant="ghost" size="sm">
                        <Redo className="w-3 h-3" />
                      </Button>
                      <div className="w-px h-4 bg-border"></div>
                      <Button 
                        variant={viewMode === "code" ? "default" : "ghost"} 
                        size="sm"
                        onClick={() => setViewMode("code")}
                      >
                        <Code className="w-3 h-3" />
                      </Button>
                      <Button 
                        variant={viewMode === "preview" ? "default" : "ghost"} 
                        size="sm"
                        onClick={() => setViewMode("preview")}
                      >
                        <Eye className="w-3 h-3" />
                      </Button>
                    </div>
                    <div className="flex items-center space-x-2">
                      <span className="text-xs text-muted-foreground">
                        {currentArtifact?.type?.toUpperCase() || "HTML/CSS"}
                      </span>
                      <div className="w-2 h-2 bg-green-400 rounded-full"></div>
                    </div>
                  </div>
                </Card>

                {/* Canvas Viewport */}
                <div className="flex-1 p-4 overflow-auto scrollbar-thin">
                  <Card className="min-h-full">
                    {currentArtifact ? (
                      viewMode === "preview" ? (
                        <div className="w-full h-full">
                          <iframe
                            srcDoc={currentArtifact.content}
                            className="w-full h-full min-h-[600px] border-0"
                            title={currentArtifact.title}
                            sandbox="allow-scripts allow-same-origin"
                          />
                        </div>
                      ) : (
                        <div className="p-4">
                          <pre className="text-sm overflow-auto bg-muted/30 p-4 rounded-lg">
                            <code>{currentArtifact.content}</code>
                          </pre>
                        </div>
                      )
                    ) : (
                      <div className="p-6 text-center text-muted-foreground">
                        Select an artifact to view or edit
                      </div>
                    )}
                  </Card>
                </div>
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
}