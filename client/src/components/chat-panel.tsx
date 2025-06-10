import { useState, useEffect } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { apiRequest } from "@/lib/queryClient";
import ConversationThread from "./conversation-thread";
import AudioRecorder from "./audio-recorder";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { Card } from "@/components/ui/card";
import { Bot, Settings, MoreVertical, Send, ChevronUp, ChevronDown } from "lucide-react";
import { Panel, PanelGroup, PanelResizeHandle } from "react-resizable-panels";
import { useIsMobile } from "@/hooks/use-mobile";
import type { Message, AudioSegment } from "@shared/schema";

interface ChatPanelProps {
  conversationId: number | null;
  onConversationChange: (id: number) => void;
}

interface MessageWithSegments extends Message {
  audioSegments?: AudioSegment[];
}

export default function ChatPanel({ conversationId, onConversationChange }: ChatPanelProps) {
  const [textInput, setTextInput] = useState("");
  const [inputAreaExpanded, setInputAreaExpanded] = useState(false);
  const [panelSizes, setPanelSizes] = useState({ messages: 70, input: 30 });
  const isMobile = useIsMobile();
  const queryClient = useQueryClient();

  // Auto-adjust panel sizes based on device
  useEffect(() => {
    if (isMobile) {
      setPanelSizes({ messages: 65, input: 35 });
    } else {
      setPanelSizes({ messages: 70, input: 30 });
    }
  }, [isMobile]);

  const toggleInputArea = () => {
    if (inputAreaExpanded) {
      setPanelSizes({ messages: 70, input: 30 });
    } else {
      setPanelSizes({ messages: 40, input: 60 });
    }
    setInputAreaExpanded(!inputAreaExpanded);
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

  return (
    <div className="flex-1 flex flex-col min-w-0 lg:w-3/5">
      {/* Header */}
      <Card className="border-b rounded-none bg-card border-l-0 border-r-0 border-t-0">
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

      {/* Resizable Content */}
      <PanelGroup direction="vertical" className="flex-1">
        {/* Messages Panel */}
        <Panel 
          defaultSize={panelSizes.messages}
          minSize={30}
          maxSize={85}
          className="flex flex-col"
        >
          <div className="flex-1 overflow-y-auto">
            <ConversationThread 
              messages={messages} 
              isLoading={isLoading}
              conversationId={conversationId}
            />
          </div>
        </Panel>

        <PanelResizeHandle className="h-1 bg-border hover:bg-blue-200 transition-colors cursor-row-resize relative group">
          <div className="absolute inset-x-0 top-1/2 h-0.5 bg-gray-300 group-hover:bg-blue-500 transition-colors" />
        </PanelResizeHandle>

        {/* Input Panel */}
        <Panel 
          defaultSize={panelSizes.input}
          minSize={15}
          maxSize={70}
          className="flex flex-col"
        >
          <Card className="flex-1 border-t rounded-none bg-white border-l-0 border-r-0 border-b-0">
            <div className="px-4 sm:px-6 py-3 sm:py-4">
              {/* Text Input */}
              <div className="flex items-end space-x-2 sm:space-x-3 mb-3 sm:mb-4">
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

              {/* Audio Recording Interface */}
              <div className={`transition-all duration-300 ${inputAreaExpanded ? 'opacity-100' : 'opacity-90'}`}>
                <AudioRecorder 
                  onSendMessage={handleSendMessage}
                  disabled={sendMessageMutation.isPending}
                />
              </div>
            </div>
          </Card>
        </Panel>
      </PanelGroup>
    </div>
  );
}
