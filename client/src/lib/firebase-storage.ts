import { 
  collection, 
  doc, 
  addDoc, 
  updateDoc, 
  deleteDoc, 
  onSnapshot, 
  query, 
  where, 
  orderBy, 
  serverTimestamp,
  Timestamp 
} from 'firebase/firestore';
import { db } from './firebase';
import { useAuth } from '@/hooks/use-auth';

// User-specific collections for real-time features
export const getUserConversationsRef = (userId: string) => 
  collection(db, 'users', userId, 'conversations');

export const getUserMessagesRef = (userId: string, conversationId: string) => 
  collection(db, 'users', userId, 'conversations', conversationId, 'messages');

export const getUserArtifactsRef = (userId: string, conversationId: string) => 
  collection(db, 'users', userId, 'conversations', conversationId, 'artifacts');

// Real-time conversation management
export const createFirebaseConversation = async (userId: string, title: string) => {
  const conversationData = {
    title,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp()
  };
  
  const docRef = await addDoc(getUserConversationsRef(userId), conversationData);
  return docRef.id;
};

export const subscribeToUserConversations = (
  userId: string, 
  callback: (conversations: any[]) => void
) => {
  const q = query(
    getUserConversationsRef(userId),
    orderBy('updatedAt', 'desc')
  );
  
  return onSnapshot(q, (snapshot) => {
    const conversations = snapshot.docs.map(doc => ({
      id: doc.id,
      ...doc.data(),
      createdAt: doc.data().createdAt?.toDate?.() || new Date(),
      updatedAt: doc.data().updatedAt?.toDate?.() || new Date()
    }));
    callback(conversations);
  });
};

// Real-time message management
export const addFirebaseMessage = async (
  userId: string, 
  conversationId: string, 
  content: string, 
  isUser: boolean,
  audioSegments?: any[]
) => {
  const messageData = {
    content,
    isUser,
    audioSegments: audioSegments || [],
    createdAt: serverTimestamp()
  };
  
  // Add message to Firebase
  const docRef = await addDoc(getUserMessagesRef(userId, conversationId), messageData);
  
  // Update conversation timestamp
  const conversationRef = doc(getUserConversationsRef(userId), conversationId);
  await updateDoc(conversationRef, {
    updatedAt: serverTimestamp()
  });
  
  return docRef.id;
};

export const subscribeToConversationMessages = (
  userId: string,
  conversationId: string,
  callback: (messages: any[]) => void
) => {
  const q = query(
    getUserMessagesRef(userId, conversationId),
    orderBy('createdAt', 'asc')
  );
  
  return onSnapshot(q, (snapshot) => {
    const messages = snapshot.docs.map(doc => ({
      id: doc.id,
      ...doc.data(),
      createdAt: doc.data().createdAt?.toDate?.() || new Date()
    }));
    callback(messages);
  });
};

// Canvas artifact management
export const addFirebaseArtifact = async (
  userId: string,
  conversationId: string,
  title: string,
  content: string,
  type: string = 'html'
) => {
  const artifactData = {
    title,
    content,
    type,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp()
  };
  
  const docRef = await addDoc(getUserArtifactsRef(userId, conversationId), artifactData);
  return docRef.id;
};

export const updateFirebaseArtifact = async (
  userId: string,
  conversationId: string,
  artifactId: string,
  content: string,
  metadata?: Record<string, any>
) => {
  const artifactRef = doc(getUserArtifactsRef(userId, conversationId), artifactId);
  await updateDoc(artifactRef, {
    content,
    metadata,
    updatedAt: serverTimestamp()
  });
};

export const subscribeToConversationArtifacts = (
  userId: string,
  conversationId: string,
  callback: (artifacts: any[]) => void
) => {
  const q = query(
    getUserArtifactsRef(userId, conversationId),
    orderBy('createdAt', 'desc')
  );
  
  return onSnapshot(q, (snapshot) => {
    const artifacts = snapshot.docs.map(doc => ({
      id: doc.id,
      ...doc.data(),
      createdAt: doc.data().createdAt?.toDate?.() || new Date(),
      updatedAt: doc.data().updatedAt?.toDate?.() || new Date()
    }));
    callback(artifacts);
  });
};

// User preferences and settings
export const getUserPreferencesRef = (userId: string) => 
  doc(db, 'userPreferences', userId);

export const updateUserPreferences = async (userId: string, preferences: any) => {
  const prefsRef = getUserPreferencesRef(userId);
  await updateDoc(prefsRef, {
    ...preferences,
    updatedAt: serverTimestamp()
  });
};

export const subscribeToUserPreferences = (
  userId: string,
  callback: (preferences: any) => void
) => {
  return onSnapshot(getUserPreferencesRef(userId), (doc) => {
    if (doc.exists()) {
      callback(doc.data());
    }
  });
};