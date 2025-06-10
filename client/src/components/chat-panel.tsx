import { useState, useEffect } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { apiRequest } from "@/lib/queryClient";
import ConversationThread from "./conversation-thread";
import AudioRecorder from "./audio-recorder";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { Card } from "@/components/ui/card";
import { Bot, Settings, MoreVertical, Send, ChevronUp, ChevronDown, Maximize2, Minimize2, Palette, Eye, EyeOff, Type, X, ChevronLeft, ChevronRight, GripHorizontal, Plus, Minus, MessageSquare, MessageSquareOff, Mic, MicOff } from "lucide-react";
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
  const [showTextInput, setShowTextInput] = useState(false);
  const [showMessages, setShowMessages] = useState(true);
  const [messagesAreaHeight, setMessagesAreaHeight] = useState(55); // percentage
  const [inputAreaHeight, setInputAreaHeight] = useState(45); // percentage
  const [isDraggingMessages, setIsDraggingMessages] = useState(false);
  const [isDraggingInput, setIsDraggingInput] = useState(false);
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
    // If no conversation, expand input area to use available space
    if (!conversationId) {
      return { height: 'calc(100vh - 120px)' };
    }
    
    if (isMobile) {
      if (inputAreaExpanded) return { height: '60vh' };
      return { height: '40vh' };
    }
    
    // Use custom height when set
    return { height: `${inputAreaHeight}vh` };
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

  // Resize functionality for messages area
  const handleMessagesResizeStart = (e: React.MouseEvent) => {
    e.preventDefault();
    setIsDraggingMessages(true);
    
    const startY = e.clientY;
    const startHeight = messagesAreaHeight;
    
    const handleMouseMove = (e: MouseEvent) => {
      const deltaY = e.clientY - startY;
      const containerHeight = window.innerHeight;
      const deltaPercent = (deltaY / containerHeight) * 100;
      const newHeight = Math.max(20, Math.min(80, startHeight + deltaPercent));
      setMessagesAreaHeight(newHeight);
      setInputAreaHeight(100 - newHeight);
    };
    
    const handleMouseUp = () => {
      setIsDraggingMessages(false);
      document.removeEventListener('mousemove', handleMouseMove);
      document.removeEventListener('mouseup', handleMouseUp);
    };
    
    document.addEventListener('mousemove', handleMouseMove);
    document.addEventListener('mouseup', handleMouseUp);
  };

  // Resize functionality for input area
  const handleInputResizeStart = (e: React.MouseEvent) => {
    e.preventDefault();
    setIsDraggingInput(true);
    
    const startY = e.clientY;
    const startHeight = inputAreaHeight;
    
    const handleMouseMove = (e: MouseEvent) => {
      const deltaY = e.clientY - startY;
      const containerHeight = window.innerHeight;
      const deltaPercent = (deltaY / containerHeight) * 100;
      const newHeight = Math.max(20, Math.min(80, startHeight - deltaPercent));
      setInputAreaHeight(newHeight);
      setMessagesAreaHeight(100 - newHeight);
    };
    
    const handleMouseUp = () => {
      setIsDraggingInput(false);
      document.removeEventListener('mousemove', handleMouseMove);
      document.removeEventListener('mouseup', handleMouseUp);
    };
    
    document.addEventListener('mousemove', handleMouseMove);
    document.addEventListener('mouseup', handleMouseUp);
  };

  const adjustMessagesHeight = (delta: number) => {
    const newHeight = Math.max(20, Math.min(80, messagesAreaHeight + delta));
    setMessagesAreaHeight(newHeight);
    setInputAreaHeight(100 - newHeight);
  };

  const adjustInputHeight = (delta: number) => {
    const newHeight = Math.max(20, Math.min(80, inputAreaHeight + delta));
    setInputAreaHeight(newHeight);
    setMessagesAreaHeight(100 - newHeight);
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
              onClick={() => setShowMessages(!showMessages)}
              className="h-7 w-7 sm:h-8 sm:w-8 p-0"
              title={showMessages ? "Hide messages" : "Show messages"}
            >
              {showMessages ? <Eye className="w-3 h-3 sm:w-4 sm:h-4" /> : <EyeOff className="w-3 h-3 sm:w-4 sm:h-4" />}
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

      {/* Messages Area */}
      {showMessages && (
        <div 
          className="overflow-y-auto transition-all duration-300 relative"
          style={{ height: `${messagesAreaHeight}%` }}
        >
          {/* Messages Resize Handle */}
          <div 
            className={`absolute bottom-0 left-0 right-0 h-2 bg-muted/30 hover:bg-muted/50 cursor-ns-resize flex items-center justify-center group z-10 ${
              isDraggingMessages ? 'bg-primary/30' : ''
            }`}
            onMouseDown={handleMessagesResizeStart}
            title="Drag to resize messages area"
          >
            <GripHorizontal className="w-4 h-4 text-muted-foreground group-hover:text-foreground transition-colors" />
          </div>

          {/* Messages Size Controls */}
          <div className="absolute bottom-1 right-2 flex items-center space-x-1 z-20">
            <Button
              variant="ghost"
              size="sm"
              onClick={() => adjustMessagesHeight(-5)}
              className="h-4 w-4 p-0 opacity-50 hover:opacity-100"
              title="Decrease messages height"
            >
              <Minus className="w-2 h-2" />
            </Button>
            <span className="text-xs text-muted-foreground px-1">{Math.round(messagesAreaHeight)}%</span>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => adjustMessagesHeight(5)}
              className="h-4 w-4 p-0 opacity-50 hover:opacity-100"
              title="Increase messages height"
            >
              <Plus className="w-2 h-2" />
            </Button>
          </div>

          <ConversationThread 
            messages={messages} 
            isLoading={isLoading}
            conversationId={conversationId}
          />
        </div>
      )}

      {/* Input Area */}
      <Card 
        className="border-t rounded-none bg-white border-l-0 border-r-0 border-b-0 shrink-0 transition-all duration-300 relative"
        style={getInputContainerStyle()}
      >
        {/* Resize Handle */}
        <div 
          className={`absolute top-0 left-0 right-0 h-2 bg-muted/30 hover:bg-muted/50 cursor-ns-resize flex items-center justify-center group ${
            isDraggingInput ? 'bg-primary/30' : ''
          }`}
          onMouseDown={handleInputResizeStart}
          title="Drag to resize input area"
        >
          <GripHorizontal className="w-4 h-4 text-muted-foreground group-hover:text-foreground transition-colors" />
        </div>

        {/* Size Controls */}
        <div className="absolute top-1 right-2 flex items-center space-x-1 z-10">
          <Button
            variant="ghost"
            size="sm"
            onClick={() => adjustInputHeight(-5)}
            className="h-4 w-4 p-0 opacity-50 hover:opacity-100"
            title="Decrease height"
          >
            <Minus className="w-2 h-2" />
          </Button>
          <span className="text-xs text-muted-foreground px-1">{Math.round(inputAreaHeight)}%</span>
          <Button
            variant="ghost"
            size="sm"
            onClick={() => adjustInputHeight(5)}
            className="h-4 w-4 p-0 opacity-50 hover:opacity-100"
            title="Increase height"
          >
            <Plus className="w-2 h-2" />
          </Button>
        </div>

        <div className="px-4 sm:px-6 py-3 sm:py-4 h-full flex flex-col pt-8">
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
