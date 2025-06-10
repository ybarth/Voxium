import { useState, useEffect } from "react";
import ChatPanel from "@/components/chat-panel";
import CanvasPanel from "@/components/canvas-panel";
import { Button } from "@/components/ui/button";
import { Palette, Settings, Maximize2, Minimize2, SplitSquareHorizontal, SplitSquareVertical, PanelLeftClose, PanelRightClose, Columns2, ArrowUpDown, ArrowLeftRight } from "lucide-react";
import { useIsMobile } from "@/hooks/use-mobile";

export default function Home() {
  const [showCanvas, setShowCanvas] = useState(true);
  const [currentConversationId, setCurrentConversationId] = useState<number | null>(null);
  const [layoutMode, setLayoutMode] = useState<'split' | 'chat-full' | 'canvas-full' | 'vertical'>('split');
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

  // Keyboard shortcuts for panel toggling
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      // Only handle shortcuts when not in input fields
      if (e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement) {
        return;
      }

      if (e.ctrlKey || e.metaKey) {
        switch (e.key) {
          case '1':
            e.preventDefault();
            handleLayoutChange('chat-full');
            break;
          case '2':
            e.preventDefault();
            handleLayoutChange('split');
            break;
          case '3':
            e.preventDefault();
            handleLayoutChange('canvas-full');
            break;
          case '4':
            e.preventDefault();
            handleLayoutChange('vertical');
            break;
          case 'h':
            e.preventDefault();
            if (layoutMode === 'split') {
              handleLayoutChange('chat-full');
            } else if (layoutMode === 'chat-full') {
              handleLayoutChange('split');
            }
            break;
        }
      }
    };

    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [layoutMode]);

  const handleLayoutChange = (mode: 'split' | 'chat-full' | 'canvas-full' | 'vertical') => {
    setLayoutMode(mode);
    if (mode === 'canvas-full') {
      setShowCanvas(true);
    } else if (mode === 'chat-full') {
      setShowCanvas(false);
    } else {
      setShowCanvas(true);
    }
    // Auto-close the layout controls after selection
    setShowLayoutControls(false);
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
      case 'vertical':
        return "flex flex-col h-full";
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
      case 'vertical':
        return "flex-1 min-h-0 overflow-hidden";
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
      case 'vertical':
        return "flex-1 min-h-0 overflow-hidden";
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
              variant="ghost"
              size="sm"
              onClick={() => handleLayoutChange('split')}
              className={`h-7 px-2 text-xs ${
                layoutMode === 'split' 
                  ? 'bg-green-100 text-green-800 hover:bg-green-200 border border-green-300' 
                  : 'hover:bg-muted'
              }`}
              title="Horizontal Split (Ctrl+2)"
            >
              <SplitSquareVertical className="h-3 w-3 mr-1" />
              Horizontal Split
            </Button>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => handleLayoutChange('vertical')}
              className={`h-7 px-2 text-xs ${
                layoutMode === 'vertical' 
                  ? 'bg-green-100 text-green-800 hover:bg-green-200 border border-green-300' 
                  : 'hover:bg-muted'
              }`}
              title="Vertical Split (Ctrl+4)"
            >
              <SplitSquareHorizontal className="h-3 w-3 mr-1" />
              Vertical Split
            </Button>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => handleLayoutChange('chat-full')}
              className={`h-7 px-2 text-xs ${
                layoutMode === 'chat-full' 
                  ? 'bg-green-100 text-green-800 hover:bg-green-200 border border-green-300' 
                  : 'hover:bg-muted'
              }`}
              title="Chat Only (Ctrl+1)"
            >
              <PanelLeftClose className="h-3 w-3 mr-1" />
              Chat
            </Button>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => handleLayoutChange('canvas-full')}
              className={`h-7 px-2 text-xs ${
                layoutMode === 'canvas-full' 
                  ? 'bg-green-100 text-green-800 hover:bg-green-200 border border-green-300' 
                  : 'hover:bg-muted'
              }`}
              title="Canvas Only (Ctrl+3)"
            >
              <PanelRightClose className="h-3 w-3 mr-1" />
              Canvas
            </Button>
          </div>
        )}
      </div>

      {/* Layout Toggle Button - At Top Between Panels */}
      {(layoutMode === 'split' || layoutMode === 'vertical') && !isMobile && (
        <div className="absolute top-16 left-1/2 transform -translate-x-1/2 z-40">
          <Button
            variant="outline"
            size="sm"
            onClick={() => handleLayoutChange(layoutMode === 'split' ? 'vertical' : 'split')}
            className="h-8 w-8 p-0 bg-white/95 hover:bg-white shadow-md border-2"
            title={layoutMode === 'split' ? 'Switch to vertical layout' : 'Switch to horizontal layout'}
          >
            {layoutMode === 'split' ? (
              <ArrowUpDown className="w-4 h-4" />
            ) : (
              <ArrowLeftRight className="w-4 h-4" />
            )}
          </Button>
        </div>
      )}

      <div className={getLayoutClasses()}>
        {/* Chat Panel */}
        <div className={getChatClasses()}>
          <ChatPanel 
            conversationId={currentConversationId}
            onConversationChange={setCurrentConversationId}
            onToggleCanvas={() => handleLayoutChange(layoutMode === 'chat-full' ? 'split' : 'canvas-full')}
            canvasVisible={showCanvas || layoutMode === 'canvas-full' || layoutMode === 'vertical'}
            layoutMode={layoutMode}
          />
        </div>
        
        {/* Vertical Layout Separator */}
        {layoutMode === 'vertical' && (
          <div className="border-t border-border bg-muted/30 h-1 flex-shrink-0"></div>
        )}
        
        {/* Canvas Panel */}
        {(showCanvas || layoutMode === 'canvas-full' || layoutMode === 'vertical') && (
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
