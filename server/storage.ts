import {
  conversations,
  messages,
  audioSegments,
  canvasArtifacts,
  type Conversation,
  type Message,
  type AudioSegment,
  type CanvasArtifact,
  type InsertConversation,
  type InsertMessage,
  type InsertAudioSegment,
  type InsertCanvasArtifact,
} from "@shared/schema";
import { db } from "./db";
import { eq } from "drizzle-orm";

export interface IStorage {
  // Conversations
  createConversation(conversation: InsertConversation): Promise<Conversation>;
  getConversation(id: number): Promise<Conversation | undefined>;
  getConversations(): Promise<Conversation[]>;
  
  // Messages
  createMessage(message: InsertMessage): Promise<Message>;
  getMessages(conversationId: number): Promise<Message[]>;
  
  // Audio segments
  createAudioSegment(segment: InsertAudioSegment): Promise<AudioSegment>;
  getAudioSegments(messageId: number): Promise<AudioSegment[]>;
  
  // Canvas artifacts
  createCanvasArtifact(artifact: InsertCanvasArtifact): Promise<CanvasArtifact>;
  getCanvasArtifacts(conversationId: number): Promise<CanvasArtifact[]>;
  updateCanvasArtifact(id: number, content: string, metadata?: Record<string, any>): Promise<CanvasArtifact>;
}

export class DatabaseStorage implements IStorage {
  async getConversation(id: number): Promise<Conversation | undefined> {
    const [conversation] = await db.select().from(conversations).where(eq(conversations.id, id));
    return conversation || undefined;
  }

  async getConversations(): Promise<Conversation[]> {
    return await db.select().from(conversations).orderBy(conversations.createdAt);
  }

  async createConversation(insertConversation: InsertConversation): Promise<Conversation> {
    const [conversation] = await db
      .insert(conversations)
      .values(insertConversation)
      .returning();
    return conversation;
  }

  async createMessage(insertMessage: InsertMessage): Promise<Message> {
    const [message] = await db
      .insert(messages)
      .values({
        ...insertMessage,
        audioData: insertMessage.audioData || null,
        canvasData: insertMessage.canvasData || null,
      })
      .returning();
    return message;
  }

  async getMessages(conversationId: number): Promise<Message[]> {
    return await db
      .select()
      .from(messages)
      .where(eq(messages.conversationId, conversationId))
      .orderBy(messages.createdAt);
  }

  async createAudioSegment(insertSegment: InsertAudioSegment): Promise<AudioSegment> {
    const [segment] = await db
      .insert(audioSegments)
      .values(insertSegment)
      .returning();
    return segment;
  }

  async getAudioSegments(messageId: number): Promise<AudioSegment[]> {
    return await db
      .select()
      .from(audioSegments)
      .where(eq(audioSegments.messageId, messageId))
      .orderBy(audioSegments.order);
  }

  async createCanvasArtifact(insertArtifact: InsertCanvasArtifact): Promise<CanvasArtifact> {
    const [artifact] = await db
      .insert(canvasArtifacts)
      .values({
        ...insertArtifact,
        metadata: insertArtifact.metadata || null,
      })
      .returning();
    return artifact;
  }

  async getCanvasArtifacts(conversationId: number): Promise<CanvasArtifact[]> {
    return await db
      .select()
      .from(canvasArtifacts)
      .where(eq(canvasArtifacts.conversationId, conversationId))
      .orderBy(canvasArtifacts.updatedAt);
  }

  async updateCanvasArtifact(id: number, content: string, metadata?: Record<string, any>): Promise<CanvasArtifact> {
    const [artifact] = await db
      .update(canvasArtifacts)
      .set({
        content,
        metadata: metadata || null,
        updatedAt: new Date(),
      })
      .where(eq(canvasArtifacts.id, id))
      .returning();

    if (!artifact) {
      throw new Error("Canvas artifact not found");
    }

    return artifact;
  }
}

export const storage = new DatabaseStorage();
