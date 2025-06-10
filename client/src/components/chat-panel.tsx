import { useState, useEffect } from "react";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { apiRequest } from "@/lib/queryClient";
import ConversationThread from "./conversation-thread";
import AudioRecorder from "./audio-recorder";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { Card } from "@/components/ui/card";
import { Bot, Settings, MoreVertical, Send } from "lucide-react";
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
  const queryClient = useQueryClient();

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
        <div className="px-6 py-4 flex items-center justify-between">
          <div className="flex items-center space-x-3">
            <div className="w-8 h-8 bg-primary rounded-lg flex items-center justify-center">
              <Bot className="text-primary-foreground w-4 h-4" />
            </div>
            <div>
              <h1 className="text-lg font-semibold text-primary">Voxium</h1>
              <p className="text-sm text-muted-foreground">
                Voice & Canvas Ready
              </p>
            </div>
          </div>
          <div className="flex items-center space-x-2">
            <Button variant="ghost" size="sm">
              <Settings className="w-4 h-4" />
            </Button>
            <Button variant="ghost" size="sm">
              <MoreVertical className="w-4 h-4" />
            </Button>
          </div>
        </div>
      </Card>

      {/* Messages */}
      <div className="flex-1 overflow-y-auto">
        <ConversationThread 
          messages={messages} 
          isLoading={isLoading}
          conversationId={conversationId}
        />
      </div>

      {/* Input Area */}
      <Card className="border-t rounded-none bg-white border-l-0 border-r-0 border-b-0">
        <div className="px-6 py-4">
          {/* Text Input */}
          <div className="flex items-end space-x-3 mb-4">
            <div className="flex-1">
              <Textarea
                placeholder="Type a message or use voice recording below..."
                value={textInput}
                onChange={(e) => setTextInput(e.target.value)}
                onKeyDown={handleKeyPress}
                className="min-h-[44px] max-h-32 resize-none bg-muted/50"
                rows={1}
              />
            </div>
            <Button 
              onClick={handleTextSubmit}
              disabled={!textInput.trim() || sendMessageMutation.isPending}
              className="bg-primary hover:bg-primary/90"
            >
              <Send className="w-4 h-4" />
            </Button>
          </div>

          {/* Audio Recording Interface */}
          <AudioRecorder 
            onSendMessage={handleSendMessage}
            disabled={sendMessageMutation.isPending}
          />
        </div>
      </Card>
    </div>
  );
}
