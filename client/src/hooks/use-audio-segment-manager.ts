import { useState, useEffect, useRef, useCallback } from "react";
import { AudioSlicer, type AudioSlice } from "@/lib/audio-slicer";
import { SegmentAudioPlayer } from "@/lib/segment-audio-player";
import type { AudioSegment } from "@shared/schema";

export interface UseAudioSegmentManagerReturn {
  audioSlices: Map<number, AudioSlice>;
  isSlicing: boolean;
  isPlayingSegment: number | null;
  loadAudio: (audioBlob: Blob) => Promise<void>;
  updateSegments: (segments: AudioSegment[]) => Promise<void>;
  playSegment: (segmentId: number) => Promise<void>;
  stopPlayback: () => void;
  getSegmentAudio: (segmentId: number) => AudioSlice | undefined;
  error: string | null;
}

export function useAudioSegmentManager(): UseAudioSegmentManagerReturn {
  const [audioSlices, setAudioSlices] = useState<Map<number, AudioSlice>>(new Map());
  const [isSlicing, setIsSlicing] = useState(false);
  const [isPlayingSegment, setIsPlayingSegment] = useState<number | null>(null);
  const [error, setError] = useState<string | null>(null);

  const slicerRef = useRef<AudioSlicer | null>(null);
  const playerRef = useRef<SegmentAudioPlayer | null>(null);

  // Initialize audio tools
  useEffect(() => {
    slicerRef.current = new AudioSlicer();
    playerRef.current = new SegmentAudioPlayer();

    return () => {
      slicerRef.current?.dispose();
      playerRef.current?.dispose();
    };
  }, []);

  const loadAudio = useCallback(async (audioBlob: Blob): Promise<void> => {
    if (!slicerRef.current) return;

    try {
      setError(null);
      setIsSlicing(true);
      await slicerRef.current.loadAudioFromBlob(audioBlob);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load audio');
      console.error('Failed to load audio:', err);
    } finally {
      setIsSlicing(false);
    }
  }, []);

  const updateSegments = useCallback(async (segments: AudioSegment[]): Promise<void> => {
    if (!slicerRef.current) return;

    try {
      setError(null);
      setIsSlicing(true);
      const newSlices = await slicerRef.current.createSegmentSlices(segments);
      setAudioSlices(new Map(newSlices));
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to slice audio');
      console.error('Failed to slice audio:', err);
    } finally {
      setIsSlicing(false);
    }
  }, []);

  const playSegment = useCallback(async (segmentId: number): Promise<void> => {
    if (!playerRef.current || !slicerRef.current) return;

    try {
      setError(null);
      
      // Stop any current playback
      playerRef.current.stop();
      setIsPlayingSegment(null);

      const audioSlice = slicerRef.current.getSlice(segmentId);
      if (!audioSlice) {
        throw new Error(`No audio slice found for segment ${segmentId}`);
      }

      setIsPlayingSegment(segmentId);
      console.log(`Playing segment ${segmentId}: duration ${audioSlice.duration.toFixed(2)}s`);
      
      await playerRef.current.playSegment(audioSlice);
      setIsPlayingSegment(null);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to play segment');
      setIsPlayingSegment(null);
      console.error('Failed to play segment:', err);
    }
  }, []);

  const stopPlayback = useCallback((): void => {
    if (playerRef.current) {
      playerRef.current.stop();
      setIsPlayingSegment(null);
    }
  }, []);

  const getSegmentAudio = useCallback((segmentId: number): AudioSlice | undefined => {
    return slicerRef.current?.getSlice(segmentId);
  }, []);

  return {
    audioSlices,
    isSlicing,
    isPlayingSegment,
    loadAudio,
    updateSegments,
    playSegment,
    stopPlayback,
    getSegmentAudio,
    error
  };
}