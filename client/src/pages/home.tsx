import { useState, useEffect } from "react";
import ChatPanel from "@/components/chat-panel";
import CanvasPanel from "@/components/canvas-panel";
import { Button } from "@/components/ui/button";
import { Palette, Settings, Maximize2, Minimize2, SplitSquareHorizontal, SplitSquareVertical } from "lucide-react";
import { useIsMobile } from "@/hooks/use-mobile";

export default function Home() {
  const [showCanvas, setShowCanvas] = useState(true);
  const [currentConversationId, setCurrentConversationId] = useState<number | null>(null);
  const [layoutMode, setLayoutMode] = useState<'split' | 'chat-full' | 'canvas-full'>('split');
  const [showLayoutControls, setShowLayoutControls] = useState(false);
  const isMobile = useIsMobile();

  // Auto-adjust layout for mobile
  useEffect(() => {
    if (isMobile) {
      setShowCanvas(false);
      setLayoutMode('chat-full');
    } else {
      setShowCanvas(true);
      setLayoutMode('split');
    }
  }, [isMobile]);

  const handleLayoutChange = (mode: 'split' | 'chat-full' | 'canvas-full') => {
    setLayoutMode(mode);
    if (mode === 'canvas-full') {
      setShowCanvas(true);
    } else if (mode === 'chat-full') {
      setShowCanvas(false);
    } else {
      setShowCanvas(true);
    }
  };

  const getLayoutClasses = () => {
    if (isMobile) {
      return "flex flex-col h-full";
    }
    
    switch (layoutMode) {
      case 'chat-full':
        return "grid grid-cols-1 h-full";
      case 'canvas-full':
        return "grid grid-cols-1 h-full";
      case 'split':
      default:
        return "grid grid-cols-3 lg:grid-cols-5 h-full";
    }
  };

  const getChatClasses = () => {
    if (isMobile) {
      return showCanvas ? "hidden" : "flex-1";
    }
    
    switch (layoutMode) {
      case 'chat-full':
        return "col-span-1";
      case 'canvas-full':
        return "hidden";
      case 'split':
      default:
        return "col-span-2 lg:col-span-3";
    }
  };

  const getCanvasClasses = () => {
    if (isMobile) {
      return showCanvas ? "flex-1" : "hidden";
    }
    
    switch (layoutMode) {
      case 'chat-full':
        return "hidden";
      case 'canvas-full':
        return "col-span-1";
      case 'split':
      default:
        return "col-span-1 lg:col-span-2";
    }
  };

  return (
    <div className="h-screen overflow-hidden bg-background relative">
      {/* Layout Controls */}
      <div className="absolute top-2 right-2 z-50 flex items-center space-x-1">
        <Button
          variant="ghost"
          size="sm"
          onClick={() => setShowLayoutControls(!showLayoutControls)}
          className="h-8 w-8 p-0 bg-white/80 hover:bg-white/90 shadow-sm rounded-md"
        >
          <Settings className="h-4 w-4" />
        </Button>
        
        {showLayoutControls && !isMobile && (
          <div className="flex items-center space-x-1 bg-white/95 backdrop-blur-sm rounded-md p-1 shadow-lg border">
            <Button
              variant={layoutMode === 'split' ? "default" : "ghost"}
              size="sm"
              onClick={() => handleLayoutChange('split')}
              className="h-7 px-2 text-xs"
              title="Split View"
            >
              <SplitSquareVertical className="h-3 w-3 mr-1" />
              Split
            </Button>
            <Button
              variant={layoutMode === 'chat-full' ? "default" : "ghost"}
              size="sm"
              onClick={() => handleLayoutChange('chat-full')}
              className="h-7 px-2 text-xs"
              title="Chat Only"
            >
              <Maximize2 className="h-3 w-3 mr-1" />
              Chat
            </Button>
            <Button
              variant={layoutMode === 'canvas-full' ? "default" : "ghost"}
              size="sm"
              onClick={() => handleLayoutChange('canvas-full')}
              className="h-7 px-2 text-xs"
              title="Canvas Only"
            >
              <Palette className="h-3 w-3 mr-1" />
              Canvas
            </Button>
          </div>
        )}
      </div>

      <div className={getLayoutClasses()}>
        {/* Chat Panel */}
        <div className={getChatClasses()}>
          <ChatPanel 
            conversationId={currentConversationId}
            onConversationChange={setCurrentConversationId}
            onToggleCanvas={() => handleLayoutChange(layoutMode === 'chat-full' ? 'split' : 'canvas-full')}
            canvasVisible={showCanvas || layoutMode === 'canvas-full'}
            layoutMode={layoutMode}
          />
        </div>
        
        {/* Canvas Panel */}
        {(showCanvas || layoutMode === 'canvas-full') && (
          <div className={getCanvasClasses()}>
            <CanvasPanel 
              conversationId={currentConversationId}
              onToggleChat={() => handleLayoutChange(layoutMode === 'canvas-full' ? 'split' : 'chat-full')}
              chatVisible={layoutMode !== 'canvas-full'}
              layoutMode={layoutMode}
            />
          </div>
        )}
      </div>

      {/* Mobile Toggle Buttons */}
      {isMobile && (
        <div className="fixed bottom-4 right-4 z-50 flex flex-col space-y-2">
          <Button
            size="lg"
            variant={!showCanvas ? "default" : "secondary"}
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
      )}
    </div>
  );
}
