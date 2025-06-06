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

export class MemStorage implements IStorage {
  private conversations: Map<number, Conversation> = new Map();
  private messages: Map<number, Message> = new Map();
  private audioSegments: Map<number, AudioSegment> = new Map();
  private canvasArtifacts: Map<number, CanvasArtifact> = new Map();
  
  private conversationIdCounter = 1;
  private messageIdCounter = 1;
  private audioSegmentIdCounter = 1;
  private canvasArtifactIdCounter = 1;

  // Conversations
  async createConversation(insertConversation: InsertConversation): Promise<Conversation> {
    const id = this.conversationIdCounter++;
    const conversation: Conversation = {
      ...insertConversation,
      id,
      createdAt: new Date(),
    };
    this.conversations.set(id, conversation);
    return conversation;
  }

  async getConversation(id: number): Promise<Conversation | undefined> {
    return this.conversations.get(id);
  }

  async getConversations(): Promise<Conversation[]> {
    return Array.from(this.conversations.values()).sort((a, b) => 
      b.createdAt.getTime() - a.createdAt.getTime()
    );
  }

  // Messages
  async createMessage(insertMessage: InsertMessage): Promise<Message> {
    const id = this.messageIdCounter++;
    const message: Message = {
      ...insertMessage,
      id,
      createdAt: new Date(),
    };
    this.messages.set(id, message);
    return message;
  }

  async getMessages(conversationId: number): Promise<Message[]> {
    return Array.from(this.messages.values())
      .filter(msg => msg.conversationId === conversationId)
      .sort((a, b) => a.createdAt.getTime() - b.createdAt.getTime());
  }

  // Audio segments
  async createAudioSegment(insertSegment: InsertAudioSegment): Promise<AudioSegment> {
    const id = this.audioSegmentIdCounter++;
    const segment: AudioSegment = {
      ...insertSegment,
      id,
    };
    this.audioSegments.set(id, segment);
    return segment;
  }

  async getAudioSegments(messageId: number): Promise<AudioSegment[]> {
    return Array.from(this.audioSegments.values())
      .filter(segment => segment.messageId === messageId)
      .sort((a, b) => a.order - b.order);
  }

  // Canvas artifacts
  async createCanvasArtifact(insertArtifact: InsertCanvasArtifact): Promise<CanvasArtifact> {
    const id = this.canvasArtifactIdCounter++;
    const now = new Date();
    const artifact: CanvasArtifact = {
      ...insertArtifact,
      id,
      createdAt: now,
      updatedAt: now,
    };
    this.canvasArtifacts.set(id, artifact);
    return artifact;
  }

  async getCanvasArtifacts(conversationId: number): Promise<CanvasArtifact[]> {
    return Array.from(this.canvasArtifacts.values())
      .filter(artifact => artifact.conversationId === conversationId)
      .sort((a, b) => b.updatedAt.getTime() - a.updatedAt.getTime());
  }

  async updateCanvasArtifact(id: number, content: string, metadata?: Record<string, any>): Promise<CanvasArtifact> {
    const artifact = this.canvasArtifacts.get(id);
    if (!artifact) {
      throw new Error("Canvas artifact not found");
    }
    
    const updated: CanvasArtifact = {
      ...artifact,
      content,
      metadata: metadata || artifact.metadata,
      updatedAt: new Date(),
    };
    
    this.canvasArtifacts.set(id, updated);
    return updated;
  }
}

export const storage = new MemStorage();
