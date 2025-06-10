import {
  collection,
  doc,
  addDoc,
  getDoc,
  getDocs,
  updateDoc,
  deleteDoc,
  query,
  where,
  orderBy,
  limit,
  Timestamp,
  onSnapshot
} from 'firebase/firestore';
import { db } from '@/lib/firebase';
import type { Conversation, Message, AudioSegment, CanvasArtifact } from '@shared/schema';

// Firestore collection references
export const conversationsRef = collection(db, 'conversations');
export const messagesRef = collection(db, 'messages');
export const audioSegmentsRef = collection(db, 'audioSegments');
export const canvasArtifactsRef = collection(db, 'canvasArtifacts');
export const usersRef = collection(db, 'users');

// Conversation services
export const createConversation = async (userId: string, title: string) => {
  const conversationData = {
    userId,
    title,
    createdAt: Timestamp.now(),
    updatedAt: Timestamp.now()
  };
  
  const docRef = await addDoc(conversationsRef, conversationData);
  return { id: docRef.id, ...conversationData };
};

export const getConversation = async (id: string) => {
  const docRef = doc(db, 'conversations', id);
  const docSnap = await getDoc(docRef);
  
  if (docSnap.exists()) {
    return { id: docSnap.id, ...docSnap.data() };
  }
  return null;
};

export const getUserConversations = async (userId: string) => {
  const q = query(
    conversationsRef,
    where('userId', '==', userId),
    orderBy('updatedAt', 'desc')
  );
  
  const querySnapshot = await getDocs(q);
  return querySnapshot.docs.map(doc => ({
    id: doc.id,
    ...doc.data()
  }));
};

export const updateConversation = async (id: string, data: Partial<Conversation>) => {
  const docRef = doc(db, 'conversations', id);
  await updateDoc(docRef, {
    ...data,
    updatedAt: Timestamp.now()
  });
};

export const deleteConversation = async (id: string) => {
  const docRef = doc(db, 'conversations', id);
  await deleteDoc(docRef);
};

// Message services
export const createMessage = async (conversationId: string, content: string, isUser: boolean, userId: string) => {
  const messageData = {
    conversationId,
    content,
    isUser,
    userId,
    createdAt: Timestamp.now()
  };
  
  const docRef = await addDoc(messagesRef, messageData);
  
  // Update conversation's updatedAt timestamp
  await updateConversation(conversationId, {});
  
  return { id: docRef.id, ...messageData };
};

export const getConversationMessages = async (conversationId: string) => {
  const q = query(
    messagesRef,
    where('conversationId', '==', conversationId),
    orderBy('createdAt', 'asc')
  );
  
  const querySnapshot = await getDocs(q);
  return querySnapshot.docs.map(doc => ({
    id: doc.id,
    ...doc.data()
  }));
};

export const subscribeToMessages = (conversationId: string, callback: (messages: any[]) => void) => {
  const q = query(
    messagesRef,
    where('conversationId', '==', conversationId),
    orderBy('createdAt', 'asc')
  );
  
  return onSnapshot(q, (querySnapshot) => {
    const messages = querySnapshot.docs.map(doc => ({
      id: doc.id,
      ...doc.data()
    }));
    callback(messages);
  });
};

// Audio segment services
export const createAudioSegment = async (messageId: string, segmentData: Omit<AudioSegment, 'id' | 'messageId'>) => {
  const audioSegmentData = {
    messageId,
    ...segmentData,
    createdAt: Timestamp.now()
  };
  
  const docRef = await addDoc(audioSegmentsRef, audioSegmentData);
  return { id: docRef.id, ...audioSegmentData };
};

export const getMessageAudioSegments = async (messageId: string) => {
  const q = query(
    audioSegmentsRef,
    where('messageId', '==', messageId),
    orderBy('startTime', 'asc')
  );
  
  const querySnapshot = await getDocs(q);
  return querySnapshot.docs.map(doc => ({
    id: doc.id,
    ...doc.data()
  }));
};

// Canvas artifact services
export const createCanvasArtifact = async (conversationId: string, artifactData: Omit<CanvasArtifact, 'id' | 'conversationId'>) => {
  const canvasArtifactData = {
    conversationId,
    ...artifactData,
    createdAt: Timestamp.now(),
    updatedAt: Timestamp.now()
  };
  
  const docRef = await addDoc(canvasArtifactsRef, canvasArtifactData);
  return { id: docRef.id, ...canvasArtifactData };
};

export const getConversationArtifacts = async (conversationId: string) => {
  const q = query(
    canvasArtifactsRef,
    where('conversationId', '==', conversationId),
    orderBy('createdAt', 'desc')
  );
  
  const querySnapshot = await getDocs(q);
  return querySnapshot.docs.map(doc => ({
    id: doc.id,
    ...doc.data()
  }));
};

export const updateCanvasArtifact = async (id: string, content: string, metadata?: Record<string, any>) => {
  const docRef = doc(db, 'canvasArtifacts', id);
  await updateDoc(docRef, {
    content,
    metadata,
    updatedAt: Timestamp.now()
  });
};

// User profile services
export const createUserProfile = async (userId: string, profileData: any) => {
  const userDocRef = doc(db, 'users', userId);
  const userData = {
    ...profileData,
    createdAt: Timestamp.now(),
    updatedAt: Timestamp.now()
  };
  
  await updateDoc(userDocRef, userData);
  return userData;
};

export const getUserProfile = async (userId: string) => {
  const docRef = doc(db, 'users', userId);
  const docSnap = await getDoc(docRef);
  
  if (docSnap.exists()) {
    return { id: docSnap.id, ...docSnap.data() };
  }
  return null;
};

export const updateUserProfile = async (userId: string, profileData: Partial<any>) => {
  const docRef = doc(db, 'users', userId);
  await updateDoc(docRef, {
    ...profileData,
    updatedAt: Timestamp.now()
  });
};