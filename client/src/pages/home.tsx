import { useState, useEffect, useRef } from "react";
import ChatPanel from "@/components/chat-panel";
import CanvasPanel from "@/components/canvas-panel";
import { VoxiumResponsiveUI } from "@/lib/voxium-responsive-ui";
import { VoxiumPortal } from "@/components/voxium-portal";
import { Button } from "@/components/ui/button";
import { Palette, Menu, Settings, Mic } from "lucide-react";

export default function Home() {
  const [currentConversationId, setCurrentConversationId] = useState<number | null>(null);
  const [voxiumUI, setVoxiumUI] = useState<VoxiumResponsiveUI | null>(null);
  const [deviceInfo, setDeviceInfo] = useState<any>(null);
  const [isUIReady, setIsUIReady] = useState(false);

  useEffect(() => {
    // Initialize Voxium Responsive UI system
    const ui = new VoxiumResponsiveUI();
    setVoxiumUI(ui);
    setDeviceInfo(ui.getDeviceInfo());

    // Listen for UI events with proper typing
    const handleLayoutChange = (e: Event) => {
      const customEvent = e as CustomEvent;
      console.log('Layout changed:', customEvent.detail);
    };

    const handlePanelResize = (e: Event) => {
      const customEvent = e as CustomEvent;
      console.log('Panel resized:', customEvent.detail);
    };

    const handleReady = () => {
      setIsUIReady(true);
      
      // Add navigation content
      const navContent = document.getElementById('navigation-content');
      if (navContent) {
        navContent.innerHTML = `
          <div class="p-4 space-y-4">
            <div class="flex items-center space-x-2 text-sm font-medium text-gray-700">
              <svg class="w-4 h-4" fill="currentColor" viewBox="0 0 24 24">
                <path d="M12 2c1.1 0 2 .9 2 2v6c0 1.1-.9 2-2 2s-2-.9-2-2V4c0-1.1.9-2 2-2zm0 14c-3.03 0-5.5-2.47-5.5-5.5H5c0 3.53 2.61 6.43 6 6.92V21h2v-3.08c3.39-.49 6-3.39 6-6.92h-1.5c0 3.03-2.47 5.5-5.5 5.5z"/>
              </svg>
              <span>Voxium Audio Interface</span>
            </div>
            <div class="text-xs text-gray-500">
              Device: ${ui.getDeviceInfo().type} • ${ui.getDeviceInfo().os}
            </div>
            <div class="text-xs text-blue-600">
              Screen: ${ui.getScreenInfo().viewport.width}×${ui.getScreenInfo().viewport.height}
            </div>
          </div>
        `;
      }
    };

    ui.addEventListener('voxium:layoutChange', handleLayoutChange);
    ui.addEventListener('voxium:panelResize', handlePanelResize);
    ui.addEventListener('voxium:ready', handleReady);

    return () => {
      ui.removeEventListener('voxium:layoutChange', handleLayoutChange);
      ui.removeEventListener('voxium:panelResize', handlePanelResize);
      ui.removeEventListener('voxium:ready', handleReady);
    };
  }, []);

  // Render traditional layout for React components
  const renderTraditionalLayout = () => (
    <div className="flex h-screen overflow-hidden bg-background">
      <ChatPanel 
        conversationId={currentConversationId}
        onConversationChange={setCurrentConversationId}
      />
      
      <div className="flex w-full lg:w-2/5">
        <CanvasPanel conversationId={currentConversationId} />
      </div>
    </div>
  );

  return (
    <div className="voxium-container">
      {/* Main Chat Interface in Content Panel */}
      {isUIReady && (
        <VoxiumPortal 
          targetId="content-content"
          fallback={
            <div className="flex h-screen overflow-hidden bg-background">
              <ChatPanel 
                conversationId={currentConversationId}
                onConversationChange={setCurrentConversationId}
              />
            </div>
          }
        >
          <div className="h-full">
            <ChatPanel 
              conversationId={currentConversationId}
              onConversationChange={setCurrentConversationId}
            />
          </div>
        </VoxiumPortal>
      )}

      {/* Canvas in Transcript Panel */}
      {isUIReady && (
        <VoxiumPortal 
          targetId="transcript-content"
          fallback={
            <div className="w-full lg:w-2/5">
              <CanvasPanel conversationId={currentConversationId} />
            </div>
          }
        >
          <div className="h-full">
            <CanvasPanel conversationId={currentConversationId} />
          </div>
        </VoxiumPortal>
      )}

      {/* Mobile Controls */}
      {deviceInfo?.type === 'phone' && (
        <div className="fixed bottom-4 right-4 z-50 flex flex-col space-y-2">
          <Button
            size="lg"
            className="w-12 h-12 rounded-full bg-blue-600 hover:bg-blue-700 shadow-lg"
            onClick={() => voxiumUI?.showPanel('navigation')}
          >
            <Menu className="h-5 w-5 text-white" />
          </Button>
          <Button
            size="lg"
            className="w-12 h-12 rounded-full bg-purple-600 hover:bg-purple-700 shadow-lg"
            onClick={() => voxiumUI?.showPanel('transcript')}
          >
            <Palette className="h-5 w-5 text-white" />
          </Button>
        </div>
      )}

      {/* Desktop Panel Controls */}
      {deviceInfo && ['desktop', 'laptop'].includes(deviceInfo.type) && (
        <div className="fixed top-4 right-4 z-50 flex space-x-2">
          <Button
            variant="outline"
            size="sm"
            onClick={() => voxiumUI?.togglePanel('navigation')}
            className="bg-white/90 backdrop-blur-sm"
          >
            <Menu className="h-4 w-4 mr-2" />
            Navigation
          </Button>
          <Button
            variant="outline"
            size="sm"
            onClick={() => voxiumUI?.togglePanel('transcript')}
            className="bg-white/90 backdrop-blur-sm"
          >
            <Palette className="h-4 w-4 mr-2" />
            Canvas
          </Button>
        </div>
      )}

      {/* Responsive Status Indicator */}
      {deviceInfo && (
        <div className="fixed bottom-4 left-4 z-40 bg-black/70 text-white text-xs px-3 py-2 rounded-lg backdrop-blur-sm">
          {deviceInfo.type} • {deviceInfo.orientation} • {voxiumUI?.getScreenInfo().viewport.width}×{voxiumUI?.getScreenInfo().viewport.height}
        </div>
      )}
    </div>
  );
}
