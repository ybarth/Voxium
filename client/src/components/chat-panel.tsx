import { useState, useEffect } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { apiRequest } from "@/lib/queryClient";
import ConversationThread from "./conversation-thread";
import AudioRecorder from "./audio-recorder";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { Card } from "@/components/ui/card";
import { Bot, Settings, MoreVertical, Send, ChevronUp, ChevronDown, Maximize2, Minimize2, Palette, Eye, EyeOff, Type, X, ChevronLeft, ChevronRight, GripHorizontal, Plus, Minus } from "lucide-react";
import { useIsMobile } from "@/hooks/use-mobile";
import type { Message, AudioSegment } from "@shared/schema";

interface ChatPanelProps {
  conversationId: number | null;
  onConversationChange: (id: number) => void;
  onToggleCanvas?: () => void;
  canvasVisible?: boolean;
  layoutMode?: 'split' | 'chat-full' | 'canvas-full' | 'vertical';
}

interface MessageWithSegments extends Message {
  audioSegments?: AudioSegment[];
}

export default function ChatPanel({ conversationId, onConversationChange, onToggleCanvas, canvasVisible, layoutMode }: ChatPanelProps) {
  const [textInput, setTextInput] = useState("");
  const [inputAreaExpanded, setInputAreaExpanded] = useState(false);
  const [messagesHeight, setMessagesHeight] = useState<'normal' | 'expanded' | 'compact'>('normal');
  const [showTextInput, setShowTextInput] = useState(true);
  const [inputAreaHeight, setInputAreaHeight] = useState(300); // pixels
  const isMobile = useIsMobile();
  const queryClient = useQueryClient();

  const toggleInputArea = () => {
    setInputAreaExpanded(!inputAreaExpanded);
  };

  const cycleMessagesHeight = () => {
    const cycle = { normal: 'expanded', expanded: 'compact', compact: 'normal' } as const;
    setMessagesHeight(cycle[messagesHeight]);
  };

  const getMessagesContainerStyle = () => {
    // If no conversation, minimize space
    if (!conversationId) {
      return { height: 'auto', minHeight: '20px' };
    }
    
    if (isMobile) {
      if (inputAreaExpanded) return { height: '40vh' };
      return { height: '60vh' };
    }
    
    switch (messagesHeight) {
      case 'expanded': return { height: '70vh' };
      case 'compact': return { height: '40vh' };
      default: return { height: '55vh' };
    }
  };

  const getInputContainerStyle = () => {
    console.log('getInputContainerStyle called:', { conversationId, isMobile, inputAreaHeight });
    
    // If no conversation, expand input area to use available space
    if (!conversationId) {
      console.log('Using full height for no conversation');
      return { height: 'calc(100vh - 120px)' };
    }
    
    if (isMobile) {
      console.log('Using mobile height');
      if (inputAreaExpanded) return { height: '60vh' };
      return { height: '40vh' };
    }
    
    // Use custom height in pixels
    console.log('Using custom height:', `${inputAreaHeight}px`);
    return { height: `${inputAreaHeight}px`, minHeight: '200px', maxHeight: '80vh' };
  };

  // Fetch messages for current conversation
  const { data: messages = [], isLoading } = useQuery<MessageWithSegments[]>({
    queryKey: ['/api/conversations', conversationId, 'messages'],
    enabled: !!conversationId,
  });

  // Send message mutation
  const sendMessageMutation = useMutation({
    mutationFn: async (data: {
      conversationId?: number;
      content: string;
      audioSegments?: AudioSegment[];
    }) => {
      const response = await apiRequest("POST", "/api/messages", data);
      return response.json();
    },
    onSuccess: (result) => {
      if (!conversationId && result.conversation?.id) {
        onConversationChange(result.conversation.id);
      }
      queryClient.invalidateQueries({ 
        queryKey: ['/api/conversations', result.conversation?.id || conversationId, 'messages'] 
      });
      queryClient.invalidateQueries({ 
        queryKey: ['/api/conversations', result.conversation?.id || conversationId, 'artifacts'] 
      });
    },
  });

  const handleSendMessage = (content: string, audioSegments?: AudioSegment[]) => {
    if (!content.trim()) return;
    
    sendMessageMutation.mutate({
      conversationId: conversationId || undefined,
      content,
      audioSegments,
    });
    
    setTextInput("");
  };

  const handleTextSubmit = () => {
    handleSendMessage(textInput);
  };

  const handleKeyPress = (e: React.KeyboardEvent) => {
    if (e.key === 'Enter' && !e.shiftKey) {
      e.preventDefault();
      handleTextSubmit();
    }
  };

  const adjustHeight = (delta: number) => {
    const newHeight = Math.max(200, Math.min(800, inputAreaHeight + delta));
    console.log('Adjusting height from', inputAreaHeight, 'to', newHeight);
    setInputAreaHeight(newHeight);
  };

  const setPresetHeight = (height: number) => {
    console.log('Setting preset height to', height);
    setInputAreaHeight(height);
  };

  return (
    <div className="flex-1 flex flex-col min-w-0">
      {/* Header */}
      <Card className="border-b rounded-none bg-card border-l-0 border-r-0 border-t-0 shrink-0">
        <div className="px-4 sm:px-6 py-3 sm:py-4 flex items-center justify-between">
          <div className="flex items-center space-x-2 sm:space-x-3">
            <div className="w-6 h-6 sm:w-8 sm:h-8 bg-primary rounded-lg flex items-center justify-center">
              <Bot className="text-primary-foreground w-3 h-3 sm:w-4 sm:h-4" />
            </div>
            <div>
              <h1 className="text-base sm:text-lg font-semibold text-primary">Voxium</h1>
              <p className="text-xs sm:text-sm text-muted-foreground">
                Voice & Canvas Ready
              </p>
            </div>
          </div>
          <div className="flex items-center space-x-1 sm:space-x-2">
            {onToggleCanvas && !isMobile && (
              <Button 
                variant="ghost" 
                size="sm"
                onClick={onToggleCanvas}
                className="h-7 w-7 sm:h-8 sm:w-8 p-0"
                title={canvasVisible ? "Hide canvas panel" : "Show canvas panel"}
              >
                {canvasVisible ? <EyeOff className="w-3 h-3 sm:w-4 sm:h-4" /> : <Palette className="w-3 h-3 sm:w-4 sm:h-4" />}
              </Button>
            )}

            <Button 
              variant="ghost" 
              size="sm"
              onClick={cycleMessagesHeight}
              className="h-7 w-7 sm:h-8 sm:w-8 p-0"
              title={`Messages: ${messagesHeight}`}
            >
              {messagesHeight === 'expanded' ? <Maximize2 className="w-3 h-3 sm:w-4 sm:h-4" /> : 
               messagesHeight === 'compact' ? <Minimize2 className="w-3 h-3 sm:w-4 sm:h-4" /> :
               <ChevronUp className="w-3 h-3 sm:w-4 sm:h-4" />}
            </Button>
            <Button 
              variant="ghost" 
              size="sm"
              onClick={toggleInputArea}
              className="h-7 w-7 sm:h-8 sm:w-8 p-0"
              title={inputAreaExpanded ? "Collapse input area" : "Expand input area"}
            >
              {inputAreaExpanded ? <ChevronDown className="w-3 h-3 sm:w-4 sm:h-4" /> : <ChevronUp className="w-3 h-3 sm:w-4 sm:h-4" />}
            </Button>
            <Button variant="ghost" size="sm" className="h-7 w-7 sm:h-8 sm:w-8 p-0">
              <Settings className="w-3 h-3 sm:w-4 sm:h-4" />
            </Button>
            <Button variant="ghost" size="sm" className="h-7 w-7 sm:h-8 sm:w-8 p-0">
              <MoreVertical className="w-3 h-3 sm:w-4 sm:h-4" />
            </Button>
          </div>
        </div>
      </Card>

      {/* Messages */}
      <div 
        className="overflow-y-auto transition-all duration-300"
        style={getMessagesContainerStyle()}
      >
        <ConversationThread 
          messages={messages} 
          isLoading={isLoading}
          conversationId={conversationId}
        />
      </div>

      {/* Input Area */}
      <Card 
        className="border-t rounded-none bg-white border-l-0 border-r-0 border-b-0 shrink-0 transition-all duration-300 relative"
        style={getInputContainerStyle()}
      >
        {/* Resize Controls */}
        <div className="absolute top-0 left-0 right-0 h-8 bg-muted/20 border-b border-border flex items-center justify-between px-2" style={{ zIndex: 20 }}>
          <div className="flex items-center space-x-1">
            <Button
              variant="ghost"
              size="sm"
              onClick={() => adjustHeight(-50)}
              className="h-6 w-6 p-0"
              title="Decrease height"
            >
              <Minus className="w-3 h-3" />
            </Button>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => adjustHeight(50)}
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
              onClick={() => setPresetHeight(250)}
              className="h-6 px-2 text-xs"
              title="Small size"
            >
              S
            </Button>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => setPresetHeight(350)}
              className="h-6 px-2 text-xs"
              title="Medium size"
            >
              M
            </Button>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => setPresetHeight(500)}
              className="h-6 px-2 text-xs"
              title="Large size"
            >
              L
            </Button>
          </div>
          
          <span className="text-xs text-muted-foreground">{inputAreaHeight}px</span>
        </div>

        <div className="px-4 sm:px-6 py-3 sm:py-4 h-full flex flex-col pt-10">
          {/* Debug Info */}
          <div className="text-xs text-red-500 mb-2">
            Debug: Height={inputAreaHeight}px, ConvID={conversationId}, Mobile={String(isMobile)}
          </div>
          
          {/* Text Input Toggle Button */}
          <div className="flex items-center mb-2">
            <Button 
              variant="ghost" 
              size="sm"
              onClick={() => setShowTextInput(!showTextInput)}
              className="h-6 w-6 p-0 mr-2"
              title={showTextInput ? "Hide text input" : "Show text input"}
            >
              {showTextInput ? <ChevronLeft className="w-3 h-3" /> : <ChevronRight className="w-3 h-3" />}
            </Button>
            <span className="text-xs text-muted-foreground">
              {showTextInput ? "Hide text input" : "Show text input"}
            </span>
          </div>

          {/* Text Input */}
          {showTextInput && (
            <div className="flex items-end space-x-2 sm:space-x-3 mb-3 sm:mb-4 shrink-0 transition-all duration-300">
              <div className="flex-1">
                <Textarea
                  placeholder="Type a message or use voice recording below..."
                  value={textInput}
                  onChange={(e) => setTextInput(e.target.value)}
                  onKeyDown={handleKeyPress}
                  className="min-h-[40px] sm:min-h-[44px] max-h-24 sm:max-h-32 resize-none bg-muted/50 text-sm sm:text-base"
                  rows={1}
                />
              </div>
              <Button 
                onClick={handleTextSubmit}
                disabled={!textInput.trim() || sendMessageMutation.isPending}
                className="bg-primary hover:bg-primary/90 h-10 w-10 sm:h-11 sm:w-11 p-0"
              >
                <Send className="w-3 h-3 sm:w-4 sm:h-4" />
              </Button>
            </div>
          )}

          {/* Audio Recording Interface */}
          <div className="flex-1 min-h-0">
            <AudioRecorder 
              onSendMessage={handleSendMessage}
              disabled={sendMessageMutation.isPending}
            />
          </div>
        </div>
      </Card>
    </div>
  );
}
