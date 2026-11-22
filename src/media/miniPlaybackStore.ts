import {useSyncExternalStore} from 'react';
import type {PlaybackEvent} from '../../specs/OrvexVLCPlayerNativeComponent';

let currentFrame: PlaybackEvent | null = null;
const listeners = new Set<() => void>();

export function getMiniPlaybackFrame(): PlaybackEvent | null {
  return currentFrame;
}

export function setMiniPlaybackFrame(frame: PlaybackEvent | null): void {
  if (currentFrame === frame) return;
  currentFrame = frame;
  listeners.forEach(listener => listener());
}

export function subscribeMiniPlaybackFrame(listener: () => void): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

export function useMiniPlaybackFrame(sessionId: string | null): PlaybackEvent | null {
  const frame = useSyncExternalStore(
    subscribeMiniPlaybackFrame,
    getMiniPlaybackFrame,
    getMiniPlaybackFrame,
  );
  return sessionId && frame?.sessionId === sessionId ? frame : null;
}
