import { useState, useEffect } from 'react';
import { useAuth } from './use-auth';
import { 
  subscribeToUserConversations, 
  createFirebaseConversation,
  subscribeToConversationMessages,
  addFirebaseMessage,
  subscribeToConversationArtifacts 
} from '@/lib/firebase-storage';

export function useFirebaseConversations() {
  const { user } = useAuth();
  const [conversations, setConversations] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    if (!user) {
      setConversations([]);
      setLoading(false);
      return;
    }

    const unsubscribe = subscribeToUserConversations(user.uid, (conversations) => {
      setConversations(conversations);
      setLoading(false);
    });

    return unsubscribe;
  }, [user]);

  const createConversation = async (title: string) => {
    if (!user) return null;
    return await createFirebaseConversation(user.uid, title);
  };

  return {
    conversations,
    loading,
    createConversation
  };
}

export function useFirebaseMessages(conversationId: string | null) {
  const { user } = useAuth();
  const [messages, setMessages] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    if (!user || !conversationId) {
      setMessages([]);
      setLoading(false);
      return;
    }

    const unsubscribe = subscribeToConversationMessages(
      user.uid, 
      conversationId, 
      (messages) => {
        setMessages(messages);
        setLoading(false);
      }
    );

    return unsubscribe;
  }, [user, conversationId]);

  const addMessage = async (content: string, isUser: boolean, audioSegments?: any[]) => {
    if (!user || !conversationId) return null;
    return await addFirebaseMessage(user.uid, conversationId, content, isUser, audioSegments);
  };

  return {
    messages,
    loading,
    addMessage
  };
}

export function useFirebaseArtifacts(conversationId: string | null) {
  const { user } = useAuth();
  const [artifacts, setArtifacts] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    if (!user || !conversationId) {
      setArtifacts([]);
      setLoading(false);
      return;
    }

    const unsubscribe = subscribeToConversationArtifacts(
      user.uid,
      conversationId,
      (artifacts) => {
        setArtifacts(artifacts);
        setLoading(false);
      }
    );

    return unsubscribe;
  }, [user, conversationId]);

  return {
    artifacts,
    loading
  };
}