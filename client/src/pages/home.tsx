import { useState } from "react";
import ChatPanel from "@/components/chat-panel";
import CanvasPanel from "@/components/canvas-panel";
import { Button } from "@/components/ui/button";
import { Palette } from "lucide-react";

export default function Home() {
  const [showCanvas, setShowCanvas] = useState(true);
  const [currentConversationId, setCurrentConversationId] = useState<number | null>(null);

  return (
    <div className="flex h-screen overflow-hidden bg-background">
      <ChatPanel 
        conversationId={currentConversationId}
        onConversationChange={setCurrentConversationId}
      />
      
      {/* Canvas Panel - Hidden on mobile, toggle with button */}
      <div className={`lg:flex ${showCanvas ? 'flex' : 'hidden'} w-full lg:w-2/5`}>
        <CanvasPanel conversationId={currentConversationId} />
      </div>

      {/* Mobile Canvas Toggle */}
      <div className="lg:hidden fixed bottom-4 right-4 z-50">
        <Button
          size="lg"
          className="w-12 h-12 rounded-full bg-secondary hover:bg-secondary/90 shadow-lg"
          onClick={() => setShowCanvas(!showCanvas)}
        >
          <Palette className="h-5 w-5" />
        </Button>
      </div>
    </div>
  );
}
