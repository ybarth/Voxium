import { useState, useEffect } from "react";
import ChatPanel from "@/components/chat-panel";
import CanvasPanel from "@/components/canvas-panel";
import { Button } from "@/components/ui/button";
import { Palette, Settings, Expand, Minimize2 } from "lucide-react";
import { Panel, PanelGroup, PanelResizeHandle } from "react-resizable-panels";
import { useIsMobile } from "@/hooks/use-mobile";

export default function Home() {
  const [showCanvas, setShowCanvas] = useState(true);
  const [currentConversationId, setCurrentConversationId] = useState<number | null>(null);
  const [showLayoutControls, setShowLayoutControls] = useState(false);
  const [panelSizes, setPanelSizes] = useState({ chat: 60, canvas: 40 });
  const isMobile = useIsMobile();

  // Auto-adjust panel sizes based on device
  useEffect(() => {
    if (isMobile) {
      setPanelSizes({ chat: 100, canvas: 0 });
      setShowCanvas(false);
    } else {
      setPanelSizes({ chat: 60, canvas: 40 });
      setShowCanvas(true);
    }
  }, [isMobile]);

  const handlePanelResize = (sizes: number[]) => {
    setPanelSizes({ chat: sizes[0], canvas: sizes[1] || 0 });
  };

  const toggleFullscreen = (panel: 'chat' | 'canvas') => {
    if (panel === 'chat') {
      if (panelSizes.chat >= 95) {
        setPanelSizes({ chat: 60, canvas: 40 });
        setShowCanvas(true);
      } else {
        setPanelSizes({ chat: 100, canvas: 0 });
        setShowCanvas(false);
      }
    } else {
      if (panelSizes.canvas >= 95) {
        setPanelSizes({ chat: 60, canvas: 40 });
      } else {
        setPanelSizes({ chat: 5, canvas: 95 });
        setShowCanvas(true);
      }
    }
  };

  const resetLayout = () => {
    setPanelSizes({ chat: 60, canvas: 40 });
    setShowCanvas(true);
  };

  return (
    <div className="h-screen overflow-hidden bg-background relative">
      {/* Layout Controls */}
      <div className="absolute top-2 right-2 z-50 flex items-center space-x-1">
        <Button
          variant="ghost"
          size="sm"
          onClick={() => setShowLayoutControls(!showLayoutControls)}
          className="h-8 w-8 p-0 bg-white/80 hover:bg-white/90 shadow-sm"
        >
          <Settings className="h-4 w-4" />
        </Button>
        
        {showLayoutControls && (
          <div className="flex items-center space-x-1 bg-white/90 backdrop-blur-sm rounded-md p-1 shadow-lg">
            <Button
              variant="ghost"
              size="sm"
              onClick={() => toggleFullscreen('chat')}
              className="h-7 px-2 text-xs"
              title="Toggle Chat Fullscreen"
            >
              <Expand className="h-3 w-3 mr-1" />
              Chat
            </Button>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => toggleFullscreen('canvas')}
              className="h-7 px-2 text-xs"
              title="Toggle Canvas Fullscreen"
            >
              <Expand className="h-3 w-3 mr-1" />
              Canvas
            </Button>
            <Button
              variant="ghost"
              size="sm"
              onClick={resetLayout}
              className="h-7 px-2 text-xs"
              title="Reset Layout"
            >
              <Minimize2 className="h-3 w-3" />
            </Button>
          </div>
        )}
      </div>

      {isMobile ? (
        // Mobile Layout - Stack panels
        <div className="h-full flex flex-col">
          <div className={`flex-1 ${showCanvas ? 'hidden' : 'block'}`}>
            <ChatPanel 
              conversationId={currentConversationId}
              onConversationChange={setCurrentConversationId}
            />
          </div>
          
          <div className={`flex-1 ${showCanvas ? 'block' : 'hidden'}`}>
            <CanvasPanel conversationId={currentConversationId} />
          </div>

          {/* Mobile Panel Toggle */}
          <div className="fixed bottom-4 right-4 z-50 flex flex-col space-y-2">
            <Button
              size="lg"
              variant={showCanvas ? "secondary" : "default"}
              className="w-12 h-12 rounded-full shadow-lg"
              onClick={() => setShowCanvas(false)}
            >
              💬
            </Button>
            <Button
              size="lg"
              variant={showCanvas ? "default" : "secondary"}
              className="w-12 h-12 rounded-full shadow-lg"
              onClick={() => setShowCanvas(true)}
            >
              <Palette className="h-5 w-5" />
            </Button>
          </div>
        </div>
      ) : (
        // Desktop Layout - Resizable panels
        <PanelGroup 
          direction="horizontal" 
          onLayout={handlePanelResize}
          className="h-full"
        >
          <Panel 
            defaultSize={panelSizes.chat}
            minSize={20}
            maxSize={95}
            className="relative"
          >
            <ChatPanel 
              conversationId={currentConversationId}
              onConversationChange={setCurrentConversationId}
            />
            
            {/* Chat Panel Controls */}
            <div className="absolute top-2 left-2 z-40">
              <Button
                variant="ghost"
                size="sm"
                onClick={() => toggleFullscreen('chat')}
                className="h-7 w-7 p-0 bg-white/80 hover:bg-white/90 shadow-sm"
                title="Toggle Chat Fullscreen"
              >
                <Expand className="h-3 w-3" />
              </Button>
            </div>
          </Panel>
          
          <PanelResizeHandle className="w-2 bg-border hover:bg-blue-200 transition-colors cursor-col-resize relative group">
            <div className="absolute inset-y-0 left-1/2 w-0.5 bg-gray-300 group-hover:bg-blue-500 transition-colors" />
          </PanelResizeHandle>
          
          {showCanvas && (
            <Panel 
              defaultSize={panelSizes.canvas}
              minSize={20}
              maxSize={80}
              className="relative"
            >
              <CanvasPanel conversationId={currentConversationId} />
              
              {/* Canvas Panel Controls */}
              <div className="absolute top-2 left-2 z-40">
                <Button
                  variant="ghost"
                  size="sm"
                  onClick={() => toggleFullscreen('canvas')}
                  className="h-7 w-7 p-0 bg-white/80 hover:bg-white/90 shadow-sm"
                  title="Toggle Canvas Fullscreen"
                >
                  <Expand className="h-3 w-3" />
                </Button>
              </div>
            </Panel>
          )}
        </PanelGroup>
      )}
    </div>
  );
}
