import type { Express, Request } from "express";
import { createServer, type Server } from "http";
import { writeFileSync, unlinkSync, createReadStream } from "fs";
import { join } from "path";
import { storage } from "./storage";
import OpenAI from "openai";
import multer from "multer";
import { ElevenLabsApi } from "elevenlabs";
import { 
  transcribeAudioSchema, 
  sendMessageSchema, 
  createArtifactSchema,
  insertConversationSchema 
} from "@shared/schema";

const openai = new OpenAI({ 
  apiKey: process.env.OPENAI_API_KEY || process.env.OPENAI_API_KEY_ENV_VAR || "default_key"
});

const elevenlabs = new ElevenLabs({
  apiKey: process.env.ELEVENLABS_API_KEY
});

// Configure multer for audio file uploads
const upload = multer({ 
  storage: multer.memoryStorage(),
  limits: { fileSize: 25 * 1024 * 1024 } // 25MB limit
});

export async function registerRoutes(app: Express): Promise<Server> {
  // Get all conversations
  app.get("/api/conversations", async (req, res) => {
    try {
      const conversations = await storage.getConversations();
      res.json(conversations);
    } catch (error) {
      res.status(500).json({ error: "Failed to fetch conversations" });
    }
  });

  // Create new conversation
  app.post("/api/conversations", async (req, res) => {
    try {
      const data = insertConversationSchema.parse(req.body);
      const conversation = await storage.createConversation(data);
      res.json(conversation);
    } catch (error) {
      res.status(400).json({ error: "Invalid conversation data" });
    }
  });

  // Get messages for a conversation
  app.get("/api/conversations/:id/messages", async (req, res) => {
    try {
      const conversationId = parseInt(req.params.id);
      const messages = await storage.getMessages(conversationId);
      
      // Get audio segments for each message
      const messagesWithSegments = await Promise.all(
        messages.map(async (message) => {
          const segments = await storage.getAudioSegments(message.id);
          return { ...message, audioSegments: segments };
        })
      );
      
      res.json(messagesWithSegments);
    } catch (error) {
      res.status(500).json({ error: "Failed to fetch messages" });
    }
  });

  // Transcribe audio using Whisper
  app.post("/api/transcribe-audio", upload.single('audio'), async (req: Request & { file?: Express.Multer.File }, res) => {
    try {
      if (!req.file) {
        return res.status(400).json({ error: "No audio file provided" });
      }

      console.log('Received audio file:', req.file.originalname, req.file.size, 'bytes', req.file.mimetype);

      // Write buffer to temporary file with correct extension
      const fileExtension = req.file.originalname.split('.').pop() || 'audio';
      const tempFileName = `temp_audio_${Date.now()}.${fileExtension}`;
      const tempFilePath = join(process.cwd(), tempFileName);
      writeFileSync(tempFilePath, req.file.buffer);

      console.log('Created temporary file:', tempFilePath);

      let transcription;
      try {
        // the newest OpenAI model is "gpt-4o" which was released May 13, 2024. do not change this unless explicitly requested by the user
        transcription = await openai.audio.transcriptions.create({
          file: createReadStream(tempFilePath),
          model: "whisper-1",
          response_format: "verbose_json",
          timestamp_granularities: ["word"]
        });
      } finally {
        // Clean up temporary file
        try {
          unlinkSync(tempFilePath);
        } catch (cleanupError) {
          console.warn('Failed to clean up temp file:', cleanupError);
        }
      }

      // Process words into segments with confidence simulation
      // Note: Whisper doesn't provide confidence scores, so we simulate based on context
      const words = (transcription as any).words || [];
      const segments = [];
      let currentSegment = { words: [] as any[], text: "", startTime: 0, endTime: 0 };
      
      for (let i = 0; i < words.length; i++) {
        const word = words[i] as any;
        currentSegment.words.push(word);
        currentSegment.text += (currentSegment.text ? " " : "") + (word.word || word.text || "");
        
        if (i === 0) currentSegment.startTime = (word.start || 0) * 1000;
        currentSegment.endTime = (word.end || 0) * 1000;
        
        // Create segment breaks on punctuation or every 5-8 words
        const wordText = word.word || word.text || "";
        const shouldBreak = 
          wordText.match(/[.!?]/) || 
          currentSegment.words.length >= 5 + Math.random() * 3;
          
        if (shouldBreak || i === words.length - 1) {
          // Simulate confidence based on word length and common patterns
          const avgWordLength = currentSegment.words.reduce((sum, w) => sum + (w.word || w.text || "").length, 0) / currentSegment.words.length;
          const hasCommonWords = currentSegment.words.some(w => 
            ['the', 'and', 'or', 'but', 'in', 'on', 'at', 'to', 'for', 'of', 'with', 'by'].includes((w.word || w.text || "").toLowerCase())
          );
          
          let confidence = 85; // Base confidence
          if (avgWordLength > 6) confidence += 10; // Longer words tend to be clearer
          if (hasCommonWords) confidence += 5; // Common words are usually clear
          if (currentSegment.words.length < 3) confidence -= 10; // Very short segments less reliable
          
          confidence = Math.min(100, Math.max(60, confidence + Math.random() * 20 - 10));
          
          segments.push({
            text: currentSegment.text.trim(),
            confidence: Math.round(confidence),
            startTime: Math.round(currentSegment.startTime),
            endTime: Math.round(currentSegment.endTime),
            order: segments.length
          });
          
          currentSegment = { words: [], text: "", startTime: 0, endTime: 0 };
        }
      }

      res.json({
        text: transcription.text,
        segments: segments,
        duration: transcription.duration
      });
    } catch (error) {
      console.error("Transcription error:", error);
      res.status(500).json({ error: "Failed to transcribe audio" });
    }
  });

  // Get available ElevenLabs voices
  app.get("/api/voices", async (req, res) => {
    try {
      const voices = await elevenlabs.voices.getAll();
      res.json(voices.voices || []);
    } catch (error) {
      console.error("Error fetching voices:", error);
      res.status(500).json({ error: "Failed to fetch voices" });
    }
  });

  // Generate speech from text using ElevenLabs
  app.post("/api/generate-speech", async (req, res) => {
    try {
      const { text, voiceId, stability, similarityBoost, speed } = req.body;

      if (!text) {
        return res.status(400).json({ error: "Text is required" });
      }

      const audioBuffer = await elevenlabs.generate({
        voice: voiceId || "21m00Tcm4TlvDq8ikWAM", // Default voice
        text: text,
        model_id: "eleven_multilingual_v2",
        voice_settings: {
          stability: stability || 0.5,
          similarity_boost: similarityBoost || 0.8,
          style: 0.0,
          use_speaker_boost: true
        }
      });

      // Convert async iterator to buffer
      const chunks = [];
      for await (const chunk of audioBuffer) {
        chunks.push(chunk);
      }
      const buffer = Buffer.concat(chunks);

      res.set({
        'Content-Type': 'audio/mpeg',
        'Content-Length': buffer.length.toString(),
      });
      
      res.send(buffer);
    } catch (error) {
      console.error("Speech generation error:", error);
      res.status(500).json({ error: "Failed to generate speech" });
    }
  });

  // Send message and get AI response
  app.post("/api/messages", async (req, res) => {
    try {
      const data = sendMessageSchema.parse(req.body);
      
      let conversationId = data.conversationId;
      
      // Create new conversation if none exists
      if (!conversationId) {
        const conversation = await storage.createConversation({
          title: data.content.slice(0, 50) + (data.content.length > 50 ? "..." : "")
        });
        conversationId = conversation.id;
      }

      // Save user message
      const userMessage = await storage.createMessage({
        conversationId,
        role: "user",
        content: data.content,
        audioData: data.audioSegments ? { segments: data.audioSegments } : null,
        canvasData: null
      });

      // Save audio segments if provided
      if (data.audioSegments) {
        for (const segment of data.audioSegments) {
          await storage.createAudioSegment({
            messageId: userMessage.id,
            ...segment
          });
        }
      }

      // Get conversation history for context
      const messages = await storage.getMessages(conversationId);
      const conversationHistory = messages.map(msg => ({
        role: msg.role as "user" | "assistant",
        content: msg.content
      }));

      // Generate AI response
      // the newest OpenAI model is "gpt-4o" which was released May 13, 2024. do not change this unless explicitly requested by the user
      const completion = await openai.chat.completions.create({
        model: "gpt-4o",
        messages: [
          {
            role: "system",
            content: "You are Voxium, a helpful AI assistant with multimodal capabilities. You can help with text conversations, analyze audio input, and create content for the integrated canvas. When appropriate, suggest creating or updating canvas artifacts like websites, documents, or visual content. Be concise but helpful."
          },
          ...conversationHistory
        ],
        max_tokens: 1000
      });

      const aiResponse = completion.choices[0].message.content || "I apologize, but I couldn't generate a response.";

      // Save AI response
      const assistantMessage = await storage.createMessage({
        conversationId,
        role: "assistant",
        content: aiResponse,
        audioData: null,
        canvasData: null
      });

      // Check if response suggests creating canvas content
      const shouldCreateCanvas = aiResponse.toLowerCase().includes("canvas") || 
                                aiResponse.toLowerCase().includes("create") ||
                                aiResponse.toLowerCase().includes("website") ||
                                aiResponse.toLowerCase().includes("template");

      let canvasArtifact = null;
      if (shouldCreateCanvas && aiResponse.toLowerCase().includes("website")) {
        // Create a basic website template
        const websiteContent = `<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Your Website</title>
    <style>
        body { font-family: system-ui, sans-serif; margin: 0; padding: 20px; background: #f7f7f8; }
        .container { max-width: 1200px; margin: 0 auto; }
        header { text-align: center; margin-bottom: 40px; }
        .hero { background: white; padding: 60px 20px; border-radius: 12px; text-align: center; margin-bottom: 40px; }
        .features { display: grid; grid-template-columns: repeat(auto-fit, minmax(300px, 1fr)); gap: 20px; margin-bottom: 40px; }
        .feature { background: white; padding: 30px; border-radius: 12px; text-align: center; }
        .cta { background: #10A37F; color: white; padding: 40px; border-radius: 12px; text-align: center; }
        button { background: #10A37F; color: white; border: none; padding: 12px 24px; border-radius: 8px; cursor: pointer; }
        button:hover { background: #0d8f6c; }
    </style>
</head>
<body>
    <div class="container">
        <header>
            <h1>Welcome to Your Website</h1>
            <p>Built with AI assistance</p>
        </header>
        
        <div class="hero">
            <h2>Create Something Amazing</h2>
            <p>This is your starting template. Customize it to match your vision.</p>
            <button>Get Started</button>
        </div>
        
        <div class="features">
            <div class="feature">
                <h3>🚀 Fast</h3>
                <p>Lightning quick performance for the best user experience</p>
            </div>
            <div class="feature">
                <h3>🔒 Secure</h3>
                <p>Enterprise-grade security to protect your data</p>
            </div>
            <div class="feature">
                <h3>📈 Scalable</h3>
                <p>Grows with your business needs and requirements</p>
            </div>
        </div>
        
        <div class="cta">
            <h2>Ready to Get Started?</h2>
            <p>Join thousands of satisfied customers today</p>
            <button>Sign Up Now</button>
        </div>
    </div>
</body>
</html>`;

        canvasArtifact = await storage.createCanvasArtifact({
          conversationId,
          title: "Website Template",
          type: "website",
          content: websiteContent,
          metadata: { language: "html", framework: "vanilla" }
        });
      }

      res.json({
        conversation: { id: conversationId },
        userMessage,
        assistantMessage,
        canvasArtifact
      });
    } catch (error) {
      console.error("Message error:", error);
      res.status(500).json({ error: "Failed to process message" });
    }
  });

  // Get canvas artifacts for a conversation
  app.get("/api/conversations/:id/artifacts", async (req, res) => {
    try {
      const conversationId = parseInt(req.params.id);
      const artifacts = await storage.getCanvasArtifacts(conversationId);
      res.json(artifacts);
    } catch (error) {
      res.status(500).json({ error: "Failed to fetch canvas artifacts" });
    }
  });

  // Create canvas artifact
  app.post("/api/artifacts", async (req, res) => {
    try {
      const data = createArtifactSchema.parse(req.body);
      const artifact = await storage.createCanvasArtifact(data);
      res.json(artifact);
    } catch (error) {
      res.status(400).json({ error: "Invalid artifact data" });
    }
  });

  // Update canvas artifact
  app.put("/api/artifacts/:id", async (req, res) => {
    try {
      const id = parseInt(req.params.id);
      const { content, metadata } = req.body;
      const artifact = await storage.updateCanvasArtifact(id, content, metadata);
      res.json(artifact);
    } catch (error) {
      res.status(500).json({ error: "Failed to update artifact" });
    }
  });

  const httpServer = createServer(app);
  return httpServer;
}
