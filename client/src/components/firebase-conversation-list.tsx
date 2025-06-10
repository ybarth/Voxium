import { useState } from "react";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Badge } from "@/components/ui/badge";
import { ScrollArea } from "@/components/ui/scroll-area";
import { useFirebaseConversations } from "@/hooks/use-firebase-conversations";
import { MessageCircle, Plus, Search, Clock } from "lucide-react";
import { formatDistanceToNow } from "date-fns";

interface FirebaseConversationListProps {
  selectedConversationId: string | null;
  onConversationSelect: (id: string) => void;
}

export default function FirebaseConversationList({ 
  selectedConversationId, 
  onConversationSelect 
}: FirebaseConversationListProps) {
  const { conversations, loading, createConversation } = useFirebaseConversations();
  const [searchTerm, setSearchTerm] = useState("");
  const [isCreating, setIsCreating] = useState(false);

  const filteredConversations = conversations.filter(conv =>
    conv.title.toLowerCase().includes(searchTerm.toLowerCase())
  );

  const handleCreateConversation = async () => {
    setIsCreating(true);
    try {
      const title = `Conversation ${conversations.length + 1}`;
      const newConversationId = await createConversation(title);
      if (newConversationId) {
        onConversationSelect(newConversationId);
      }
    } catch (error) {
      console.error('Failed to create conversation:', error);
    } finally {
      setIsCreating(false);
    }
  };

  if (loading) {
    return (
      <Card className="border-r rounded-none bg-muted/30 border-l-0 border-t-0 border-b-0 h-full">
        <div className="p-4 flex items-center justify-center h-full">
          <div className="flex flex-col items-center space-y-2">
            <div className="w-6 h-6 border-2 border-primary border-t-transparent rounded-full animate-spin"></div>
            <p className="text-sm text-muted-foreground">Loading conversations...</p>
          </div>
        </div>
      </Card>
    );
  }

  return (
    <Card className="border-r rounded-none bg-muted/30 border-l-0 border-t-0 border-b-0 h-full flex flex-col">
      {/* Header */}
      <div className="p-4 border-b">
        <div className="flex items-center justify-between mb-3">
          <h2 className="font-semibold text-sm">Conversations</h2>
          <Button 
            size="sm" 
            onClick={handleCreateConversation}
            disabled={isCreating}
            className="h-7 w-7 p-0"
          >
            <Plus className="w-3 h-3" />
          </Button>
        </div>
        
        {/* Search */}
        <div className="relative">
          <Search className="absolute left-2 top-2 h-3 w-3 text-muted-foreground" />
          <Input
            placeholder="Search conversations..."
            value={searchTerm}
            onChange={(e) => setSearchTerm(e.target.value)}
            className="h-7 pl-7 text-xs"
          />
        </div>
      </div>

      {/* Conversation List */}
      <ScrollArea className="flex-1">
        <div className="p-2 space-y-1">
          {filteredConversations.length === 0 ? (
            <div className="p-4 text-center">
              <MessageCircle className="w-8 h-8 text-muted-foreground mx-auto mb-2" />
              <p className="text-xs text-muted-foreground">
                {searchTerm ? "No conversations found" : "No conversations yet"}
              </p>
              {!searchTerm && (
                <Button 
                  size="sm" 
                  variant="outline" 
                  onClick={handleCreateConversation}
                  disabled={isCreating}
                  className="mt-2 h-7"
                >
                  Start chatting
                </Button>
              )}
            </div>
          ) : (
            filteredConversations.map((conversation) => (
              <button
                key={conversation.id}
                onClick={() => onConversationSelect(conversation.id)}
                className={`w-full text-left p-2 rounded-md transition-colors hover:bg-accent ${
                  selectedConversationId === conversation.id 
                    ? 'bg-accent border border-accent-foreground/20' 
                    : 'border border-transparent'
                }`}
              >
                <div className="flex items-start justify-between">
                  <div className="flex-1 min-w-0">
                    <h3 className="font-medium text-xs truncate">
                      {conversation.title}
                    </h3>
                    <div className="flex items-center space-x-1 mt-1">
                      <Clock className="w-2 h-2 text-muted-foreground" />
                      <span className="text-xs text-muted-foreground">
                        {formatDistanceToNow(conversation.updatedAt, { addSuffix: true })}
                      </span>
                    </div>
                  </div>
                  {selectedConversationId === conversation.id && (
                    <Badge variant="secondary" className="h-4 text-xs">
                      Active
                    </Badge>
                  )}
                </div>
              </button>
            ))
          )}
        </div>
      </ScrollArea>
    </Card>
  );
}