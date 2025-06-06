import { useState } from "react";
import { Card } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import AudioVisualization from "./audio-visualization";
import TextToSpeechPlayer from "./text-to-speech-player";
import { Bot, Copy, ThumbsUp, Mic, Palette, Volume2 } from "lucide-react";
import type { Message, AudioSegment } from "@shared/schema";

interface MessageWithSegments extends Message {
  audioSegments?: AudioSegment[];
}

interface ConversationThreadProps {
  messages: MessageWithSegments[];
  isLoading: boolean;
  conversationId: number | null;
}

export default function ConversationThread({ 
  messages, 
  isLoading, 
  conversationId 
}: ConversationThreadProps) {
  const [speechPlayerVisible, setSpeechPlayerVisible] = useState(false);
  const [currentSpeechSegments, setCurrentSpeechSegments] = useState<AudioSegment[]>([]);
  if (isLoading) {
    return (
      <div className="px-6 py-4 space-y-4">
        {Array.from({ length: 3 }).map((_, i) => (
          <div key={i} className="flex items-start space-x-3">
            <Skeleton className="w-8 h-8 rounded-full" />
            <div className="flex-1 space-y-2">
              <Skeleton className="h-4 w-3/4" />
              <Skeleton className="h-4 w-1/2" />
            </div>
          </div>
        ))}
      </div>
    );
  }

  if (!conversationId) {
    return (
      <div className="h-full flex items-center justify-center p-8">
        <div className="text-center max-w-md">
          <Bot className="w-16 h-16 text-primary mx-auto mb-6" />
          <h2 className="text-2xl font-semibold mb-4">Welcome to Voxium</h2>
          <p className="text-muted-foreground mb-6">
            I'm your multimodal AI assistant. You can talk to me using voice recording, 
            type messages, or create content together in the canvas. Try recording a 
            voice message to get started!
          </p>
          <div className="flex items-center justify-center space-x-4 text-sm text-muted-foreground">
            <div className="flex items-center space-x-1">
              <Mic className="w-4 h-4" />
              <span>Voice input</span>
            </div>
            <div className="flex items-center space-x-1">
              <Palette className="w-4 h-4" />
              <span>Canvas creation</span>
            </div>
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className="px-6 py-4 space-y-4 scrollbar-thin">
      {messages.map((message) => (
        <div
          key={message.id}
          className={`flex items-start space-x-3 ${
            message.role === "user" ? "justify-end" : ""
          }`}
        >
          {message.role === "assistant" && (
            <div className="w-8 h-8 bg-primary rounded-full flex items-center justify-center flex-shrink-0">
              <Bot className="text-white w-4 h-4" />
            </div>
          )}
          
          <div className={`flex-1 min-w-0 ${message.role === "user" ? "flex flex-col items-end" : ""}`}>
            {/* Audio visualization for user messages with audio */}
            {message.role === "user" && message.audioSegments && message.audioSegments.length > 0 && (
              <div className="mb-2 max-w-md">
                <div className="text-xs text-muted-foreground mb-1 text-right">
                  Audio transcription
                </div>
                <AudioVisualization segments={message.audioSegments} />
              </div>
            )}
            
            {/* Message content */}
            <Card className={`px-4 py-3 ${
              message.role === "user" 
                ? "bg-primary text-primary-foreground max-w-md" 
                : "bg-card"
            }`}>
              <p className="whitespace-pre-wrap">{message.content}</p>
            </Card>
            
            {/* Message actions */}
            <div className="flex items-center justify-between mt-2 text-xs text-muted-foreground">
              <div className="flex items-center space-x-2">
                <span>
                  {new Date(message.createdAt).toLocaleTimeString([], { 
                    hour: '2-digit', 
                    minute: '2-digit' 
                  })}
                </span>
                
                {message.role === "user" && message.audioSegments && (
                  <>
                    <Mic className="w-3 h-3 text-primary" />
                    <span>Voice message</span>
                  </>
                )}
              </div>

              <div className="flex items-center space-x-1">
                {message.role === "assistant" && (
                  <>
                    <Button 
                      variant="ghost" 
                      size="sm" 
                      className="h-6 px-2 text-xs hover:bg-blue-50"
                      onClick={() => {
                        // Create audio segments from message content for TTS
                        const ttsSegments: AudioSegment[] = [{
                          id: message.id,
                          messageId: message.id,
                          text: message.content,
                          confidence: 100,
                          startTime: 0,
                          endTime: 5000,
                          order: 0
                        }];
                        setCurrentSpeechSegments(ttsSegments);
                        setSpeechPlayerVisible(true);
                      }}
                    >
                      <Volume2 className="w-3 h-3 mr-1" />
                      Listen
                    </Button>
                    <Button variant="ghost" size="sm" className="h-6 px-2 text-xs">
                      <Copy className="w-3 h-3 mr-1" />
                      Copy
                    </Button>
                    <Button variant="ghost" size="sm" className="h-6 px-2 text-xs">
                      <ThumbsUp className="w-3 h-3 mr-1" />
                      Like
                    </Button>
                    {message.canvasData && (
                      <Button variant="ghost" size="sm" className="h-6 px-2 text-xs text-purple-600">
                        <Palette className="w-3 h-3 mr-1" />
                        Canvas
                      </Button>
                    )}
                  </>
                )}

                {message.role === "user" && message.audioSegments && message.audioSegments.length > 0 && (
                  <Button 
                    variant="ghost" 
                    size="sm" 
                    className="h-6 px-2 text-xs hover:bg-blue-50"
                    onClick={() => {
                      setCurrentSpeechSegments(message.audioSegments || []);
                      setSpeechPlayerVisible(true);
                    }}
                  >
                    <Volume2 className="w-3 h-3 mr-1" />
                    Replay
                  </Button>
                )}
              </div>
            </div>
          </div>
          
          {message.role === "user" && (
            <div className="w-8 h-8 bg-primary rounded-full flex items-center justify-center flex-shrink-0">
              <span className="text-primary-foreground text-sm font-medium">U</span>
            </div>
          )}
        </div>
      ))}
      
      {/* Text-to-Speech Player */}
      <TextToSpeechPlayer
        segments={currentSpeechSegments}
        isVisible={speechPlayerVisible}
        onClose={() => setSpeechPlayerVisible(false)}
      />
    </div>
  );
}
