import {NativeEventEmitter, NativeModules} from 'react-native';
import {useEffect, useState} from 'react';

export type DLNACastStateName =
  | 'idle'
  | 'discovering'
  | 'connecting'
  | 'playing'
  | 'paused'
  | 'buffering'
  | 'error'
  | 'disconnected';

export type DLNADevice = {
  udn: string;
  friendlyName: string;
  manufacturer: string;
  modelName: string;
  host: string;
  port: number;
  locationURL: string;
  avTransportControlURL: string;
  renderingControlURL: string;
  isCached: boolean;
  lastSeenMs: number;
};

export type DLNACastSnapshot = {
  active: boolean;
  discovering: boolean;
  state: DLNACastStateName;
  sessionId: string;
  mediaTitle: string;
  deviceName: string;
  deviceUdn: string;
  deviceHost: string;
  positionMs: number;
  durationMs: number;
  volume: number;
  error: string;
  devices: DLNADevice[];
};

export type HTTPByteRangeResult =
  | {ok: true; start: number; end: number}
  | {ok: false; unsatisfiable: boolean};

export const defaultDLNACastSnapshot = (): DLNACastSnapshot => ({
  active: false,
  discovering: false,
  state: 'idle',
  sessionId: '',
  mediaTitle: '',
  deviceName: '',
  deviceUdn: '',
  deviceHost: '',
  positionMs: 0,
  durationMs: 0,
  volume: 50,
  error: '',
  devices: [],
});

let memoryFallbackSnapshot: DLNACastSnapshot = defaultDLNACastSnapshot();
const listeners = new Set<(snapshot: DLNACastSnapshot) => void>();

function notifyListeners(snapshot: DLNACastSnapshot) {
  for (const listener of listeners) {
    listener(snapshot);
  }
}

type NativeOrvexDLNACast = {
  getState?: () => Promise<unknown>;
  startDiscovery?: () => Promise<unknown>;
  stopDiscovery?: () => Promise<unknown>;
  probeManualHost?: (host: string) => Promise<unknown>;
  disconnect?: () => Promise<unknown>;
  togglePlayPause?: () => Promise<unknown>;
  seekToMs?: (positionMs: number) => Promise<unknown>;
  setVolume?: (volume: number) => Promise<unknown>;
  clearRecentDevices?: () => Promise<unknown>;
  addListener?: (eventName: string) => void;
  removeListeners?: (count: number) => void;
};

function nativeCastModule(): NativeOrvexDLNACast | undefined {
  return (NativeModules as {OrvexDLNACast?: NativeOrvexDLNACast}).OrvexDLNACast;
}

export function validateManualDLNAHost(
  raw: string,
): {ok: true; normalized: string} | {ok: false; error: string} {
  const trimmed = raw.trim();
  if (!trimmed) {
    return {ok: false, error: '请输入电视局域网 IP 或描述 URL'};
  }
  if (/[\s\r\n<>"]/.test(trimmed)) {
    return {ok: false, error: '地址不能包含空格或非法字符'};
  }
  if (/^https?:\/\//i.test(trimmed)) {
    try {
      const parsed = new URL(trimmed);
      if (!parsed.hostname || parsed.username || parsed.password) {
        return {ok: false, error: 'URL 格式无效'};
      }
      return {ok: true, normalized: parsed.toString()};
    } catch {
      return {ok: false, error: 'URL 格式无效'};
    }
  }
  const parts = trimmed.split(':');
  if (parts.length > 2) {
    return {ok: false, error: '请输入有效的 IPv4 地址（例如 192.168.1.50）'};
  }
  const host = parts[0];
  if (parts.length === 2) {
    const port = Number(parts[1]);
    if (!Number.isInteger(port) || port <= 0 || port > 65535) {
      return {ok: false, error: '端口号必须在 1 至 65535 之间'};
    }
  }
  const ipv4 =
    /^((25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)$/;
  if (ipv4.test(host) || (host.toLowerCase().endsWith('.local') && host.length > 6)) {
    return {ok: true, normalized: trimmed};
  }
  return {ok: false, error: '请输入有效的局域网 IP 或 .local 主机名'};
}

export function formatDLNATime(seconds: number): string {
  const safe = Number.isFinite(seconds) && seconds > 0 ? Math.floor(seconds) : 0;
  const hrs = Math.floor(safe / 3600);
  const mins = Math.floor((safe % 3600) / 60);
  const secs = safe % 60;
  return `${String(hrs).padStart(2, '0')}:${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
}

export function parseDLNATime(raw: string): number {
  const trimmed = raw.trim().toUpperCase();
  if (!trimmed || trimmed === 'NOT_IMPLEMENTED' || trimmed === 'UNKNOWN') return 0;
  const parts = trimmed.split(':').map(Number);
  if (parts.some(v => !Number.isFinite(v) || v < 0)) return 0;
  if (parts.length === 3) return parts[0] * 3600 + parts[1] * 60 + parts[2];
  if (parts.length === 2) return parts[0] * 60 + parts[1];
  return 0;
}

export function parseHttpByteRange(rangeHeader: string | null | undefined, fileSize: number): HTTPByteRangeResult {
  if (!rangeHeader || !rangeHeader.trim()) {
    return {ok: false, unsatisfiable: false};
  }
  const eqIdx = rangeHeader.indexOf('=');
  if (eqIdx <= 0) return {ok: false, unsatisfiable: false};
  const unit = rangeHeader.slice(0, eqIdx).trim().toLowerCase();
  if (unit !== 'bytes') return {ok: false, unsatisfiable: false};
  if (!Number.isInteger(fileSize) || fileSize <= 0) {
    return {ok: false, unsatisfiable: true};
  }
  const firstSpec = rangeHeader.slice(eqIdx + 1).split(',')[0].trim();
  const dashIdx = firstSpec.indexOf('-');
  if (dashIdx < 0) return {ok: false, unsatisfiable: true};
  const startRaw = firstSpec.slice(0, dashIdx).trim();
  const endRaw = firstSpec.slice(dashIdx + 1).trim();

  if (!startRaw) {
    if (!/^\d+$/.test(endRaw)) return {ok: false, unsatisfiable: true};
    const suffix = Number(endRaw);
    if (!Number.isSafeInteger(suffix) || suffix <= 0) return {ok: false, unsatisfiable: true};
    const start = suffix >= fileSize ? 0 : fileSize - suffix;
    return {ok: true, start, end: fileSize - 1};
  }
  if (!/^\d+$/.test(startRaw)) return {ok: false, unsatisfiable: true};
  const start = Number(startRaw);
  if (!Number.isSafeInteger(start) || start < 0 || start >= fileSize) {
    return {ok: false, unsatisfiable: true};
  }
  if (!endRaw) {
    return {ok: true, start, end: fileSize - 1};
  }
  if (!/^\d+$/.test(endRaw)) return {ok: false, unsatisfiable: true};
  const parsedEnd = Number(endRaw);
  if (!Number.isSafeInteger(parsedEnd) || parsedEnd < start) {
    return {ok: false, unsatisfiable: true};
  }
  return {ok: true, start, end: Math.min(fileSize - 1, parsedEnd)};
}

function normalizeDevice(raw: unknown): DLNADevice | null {
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) return null;
  const r = raw as Record<string, unknown>;
  const locationURL = typeof r.locationURL === 'string' ? r.locationURL : '';
  const avTransportControlURL = typeof r.avTransportControlURL === 'string' ? r.avTransportControlURL : '';
  if (!locationURL || !avTransportControlURL) return null;
  return {
    udn: typeof r.udn === 'string' ? r.udn : '',
    friendlyName: typeof r.friendlyName === 'string' && r.friendlyName ? r.friendlyName : 'DLNA 设备',
    manufacturer: typeof r.manufacturer === 'string' ? r.manufacturer : '',
    modelName: typeof r.modelName === 'string' ? r.modelName : '',
    host: typeof r.host === 'string' ? r.host : '',
    port: typeof r.port === 'number' && Number.isFinite(r.port) ? r.port : 0,
    locationURL,
    avTransportControlURL,
    renderingControlURL: typeof r.renderingControlURL === 'string' ? r.renderingControlURL : '',
    isCached: Boolean(r.isCached),
    lastSeenMs: typeof r.lastSeenMs === 'number' && Number.isFinite(r.lastSeenMs) ? r.lastSeenMs : 0,
  };
}

export function normalizeDLNACastSnapshot(raw: unknown): DLNACastSnapshot {
  const base = defaultDLNACastSnapshot();
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) return base;
  const r = raw as Record<string, unknown>;
  const validStates: readonly DLNACastStateName[] = [
    'idle',
    'discovering',
    'connecting',
    'playing',
    'paused',
    'buffering',
    'error',
    'disconnected',
  ];
  const state = typeof r.state === 'string' && validStates.includes(r.state as DLNACastStateName)
    ? (r.state as DLNACastStateName)
    : base.state;
  const devicesRaw = Array.isArray(r.devices) ? r.devices : [];
  const devices = devicesRaw.map(normalizeDevice).filter((d): d is DLNADevice => d !== null);
  return {
    active: Boolean(r.active),
    discovering: Boolean(r.discovering),
    state,
    sessionId: typeof r.sessionId === 'string' ? r.sessionId : '',
    mediaTitle: typeof r.mediaTitle === 'string' ? r.mediaTitle : '',
    deviceName: typeof r.deviceName === 'string' ? r.deviceName : '',
    deviceUdn: typeof r.deviceUdn === 'string' ? r.deviceUdn : '',
    deviceHost: typeof r.deviceHost === 'string' ? r.deviceHost : '',
    positionMs: typeof r.positionMs === 'number' && Number.isFinite(r.positionMs) ? Math.max(0, r.positionMs) : 0,
    durationMs: typeof r.durationMs === 'number' && Number.isFinite(r.durationMs) ? Math.max(0, r.durationMs) : 0,
    volume: typeof r.volume === 'number' && Number.isFinite(r.volume) ? Math.max(0, Math.min(100, r.volume)) : 50,
    error: typeof r.error === 'string' ? r.error : '',
    devices,
  };
}

export async function getDLNACastState(): Promise<DLNACastSnapshot> {
  const mod = nativeCastModule();
  if (typeof mod?.getState === 'function') {
    const next = normalizeDLNACastSnapshot(await mod.getState());
    memoryFallbackSnapshot = next;
    notifyListeners(next);
    return next;
  }
  return memoryFallbackSnapshot;
}

export async function disconnectDLNACast(): Promise<DLNACastSnapshot> {
  const mod = nativeCastModule();
  if (typeof mod?.disconnect === 'function') {
    const next = normalizeDLNACastSnapshot(await mod.disconnect());
    memoryFallbackSnapshot = next;
    notifyListeners(next);
    return next;
  }
  memoryFallbackSnapshot = defaultDLNACastSnapshot();
  notifyListeners(memoryFallbackSnapshot);
  return memoryFallbackSnapshot;
}

export async function toggleDLNACastPlayPause(): Promise<DLNACastSnapshot> {
  const mod = nativeCastModule();
  if (typeof mod?.togglePlayPause === 'function') {
    const next = normalizeDLNACastSnapshot(await mod.togglePlayPause());
    memoryFallbackSnapshot = next;
    notifyListeners(next);
    return next;
  }
  const nextState: DLNACastStateName =
    memoryFallbackSnapshot.state === 'playing' ? 'paused' : 'playing';
  memoryFallbackSnapshot = {...memoryFallbackSnapshot, state: nextState};
  notifyListeners(memoryFallbackSnapshot);
  return memoryFallbackSnapshot;
}

export function setMemoryDLNACastFallbackForTests(patch?: Partial<DLNACastSnapshot>): void {
  memoryFallbackSnapshot = {...defaultDLNACastSnapshot(), ...patch};
  notifyListeners(memoryFallbackSnapshot);
}

export function useDLNACastState(): DLNACastSnapshot {
  const [snapshot, setSnapshot] = useState<DLNACastSnapshot>(() => memoryFallbackSnapshot);

  useEffect(() => {
    const listener = (next: DLNACastSnapshot) => setSnapshot(next);
    listeners.add(listener);
    const mod = nativeCastModule();
    let sub: {remove: () => void} | null = null;
    if (typeof mod?.getState === 'function') {
      mod
        .getState()
        .then(raw => {
          const parsed = normalizeDLNACastSnapshot(raw);
          memoryFallbackSnapshot = parsed;
          setSnapshot(parsed);
        })
        .catch(() => undefined);
    }
    if (mod && typeof mod.addListener === 'function') {
      const emitter = new NativeEventEmitter(mod as Required<Pick<NativeOrvexDLNACast, 'addListener' | 'removeListeners'>>);
      sub = emitter.addListener('orvexDLNACastStateChanged', raw => {
        const parsed = normalizeDLNACastSnapshot(raw);
        memoryFallbackSnapshot = parsed;
        setSnapshot(parsed);
      });
    }
    return () => {
      listeners.delete(listener);
      sub?.remove();
    };
  }, []);

  return snapshot;
}
