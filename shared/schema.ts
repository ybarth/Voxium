import { pgTable, text, serial, integer, boolean, timestamp, jsonb } from "drizzle-orm/pg-core";
import { createInsertSchema } from "drizzle-zod";
import { z } from "zod";

export const conversations = pgTable("conversations", {
  id: serial("id").primaryKey(),
  title: text("title").notNull(),
  createdAt: timestamp("created_at").defaultNow().notNull(),
});

export const messages = pgTable("messages", {
  id: serial("id").primaryKey(),
  conversationId: integer("conversation_id").references(() => conversations.id).notNull(),
  role: text("role").notNull(), // 'user' | 'assistant'
  content: text("content").notNull(),
  audioData: jsonb("audio_data"), // For storing audio transcription segments and confidence
  canvasData: jsonb("canvas_data"), // For storing canvas/artifact content
  createdAt: timestamp("created_at").defaultNow().notNull(),
});

export const audioSegments = pgTable("audio_segments", {
  id: serial("id").primaryKey(),
  messageId: integer("message_id").references(() => messages.id).notNull(),
  text: text("text").notNull(),
  confidence: integer("confidence").notNull(), // 0-100
  startTime: integer("start_time").notNull(), // milliseconds
  endTime: integer("end_time").notNull(), // milliseconds
  order: integer("order").notNull(),
});

export const canvasArtifacts = pgTable("canvas_artifacts", {
  id: serial("id").primaryKey(),
  conversationId: integer("conversation_id").references(() => conversations.id).notNull(),
  title: text("title").notNull(),
  type: text("type").notNull(), // 'website', 'document', 'image', etc.
  content: text("content").notNull(),
  metadata: jsonb("metadata"),
  createdAt: timestamp("created_at").defaultNow().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().notNull(),
});

// Insert schemas
export const insertConversationSchema = createInsertSchema(conversations).omit({
  id: true,
  createdAt: true,
});

export const insertMessageSchema = createInsertSchema(messages).omit({
  id: true,
  createdAt: true,
});

export const insertAudioSegmentSchema = createInsertSchema(audioSegments).omit({
  id: true,
});

export const insertCanvasArtifactSchema = createInsertSchema(canvasArtifacts).omit({
  id: true,
  createdAt: true,
  updatedAt: true,
});

// Types
export type Conversation = typeof conversations.$inferSelect;
export type InsertConversation = z.infer<typeof insertConversationSchema>;

export type Message = typeof messages.$inferSelect;
export type InsertMessage = z.infer<typeof insertMessageSchema>;

export type AudioSegment = typeof audioSegments.$inferSelect;
export type InsertAudioSegment = z.infer<typeof insertAudioSegmentSchema>;

export type CanvasArtifact = typeof canvasArtifacts.$inferSelect;
export type InsertCanvasArtifact = z.infer<typeof insertCanvasArtifactSchema>;

// API schemas
export const transcribeAudioSchema = z.object({
  audioBlob: z.string(), // base64 encoded audio
});

export const sendMessageSchema = z.object({
  conversationId: z.number().optional(),
  content: z.string(),
  audioSegments: z.array(z.object({
    text: z.string(),
    confidence: z.number().min(0).max(100),
    startTime: z.number(),
    endTime: z.number(),
    order: z.number(),
  })).optional(),
});

export const createArtifactSchema = z.object({
  conversationId: z.number(),
  title: z.string(),
  type: z.string(),
  content: z.string(),
  metadata: z.record(z.any()).optional(),
});
