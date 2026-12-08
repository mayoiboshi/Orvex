import type {RemoteTreeEntry, RemoteTreeSubtitleEntry} from './mediaServerTypes';

const VIDEO_EXTENSIONS = new Set([
  '.mp4',
  '.mkv',
  '.mov',
  '.m4v',
  '.avi',
  '.webm',
  '.ts',
  '.m2ts',
  '.flv',
  '.wmv',
  '.rmvb',
  '.iso',
]);

const SUBTITLE_EXTENSIONS = new Set(['.ass', '.ssa', '.srt', '.vtt', '.sub']);

export function getLowerExtension(filename: string): string {
  const dot = filename.lastIndexOf('.');
  if (dot <= 0) return '';
  return filename.slice(dot).toLowerCase();
}

export function stripExtension(filename: string): string {
  const dot = filename.lastIndexOf('.');
  if (dot <= 0) return filename;
  return filename.slice(0, dot);
}

export function isRemoteVideoFilename(filename: string): boolean {
  return VIDEO_EXTENSIONS.has(getLowerExtension(filename));
}

export function isRemoteSubtitleFilename(filename: string): boolean {
  return SUBTITLE_EXTENSIONS.has(getLowerExtension(filename));
}

export function normalizeRemoteTreePath(raw?: string): string {
  if (typeof raw !== 'string') return '/';
  const segments = raw
    .trim()
    .replace(/\\/g, '/')
    .split('/')
    .filter(seg => seg.length > 0 && seg !== '.' && seg !== '..');
  return segments.length === 0 ? '/' : `/${segments.join('/')}`;
}

export function joinRemoteTreePath(dirPath: string, name: string): string {
  const base = normalizeRemoteTreePath(dirPath);
  const cleanName = name.replace(/^\/+|\/+$/g, '');
  if (!cleanName) return base;
  return base === '/' ? `/${cleanName}` : `${base}/${cleanName}`;
}

export function parentRemoteTreePath(path: string): string {
  const normalized = normalizeRemoteTreePath(path);
  if (normalized === '/') return '/';
  const idx = normalized.lastIndexOf('/');
  return idx <= 0 ? '/' : normalized.slice(0, idx);
}

/** Match same-directory subtitles whose basename equals or prefixes the video stem. */
export function attachMatchedSubtitlesToTreeEntries(
  entries: RemoteTreeEntry[],
  subtitles: RemoteTreeSubtitleEntry[],
): RemoteTreeEntry[] {
  if (subtitles.length === 0) return entries;
  return entries.map(entry => {
    if (entry.isDir || !entry.isVideo) return entry;
    const stem = stripExtension(entry.name).toLowerCase();
    const matched = subtitles.filter(sub => {
      const subStem = stripExtension(sub.name).toLowerCase();
      return (
        subStem === stem ||
        subStem.startsWith(`${stem}.`) ||
        subStem.startsWith(`${stem}_`) ||
        subStem.startsWith(`${stem}-`) ||
        subStem.startsWith(`${stem} `)
      );
    });
    if (matched.length === 0) return entry;
    const existing = entry.subtitleEntries ?? [];
    const seen = new Set(existing.map(item => item.path));
    const merged = [...existing, ...matched.filter(item => !seen.has(item.path))];
    return {...entry, subtitleEntries: merged};
  });
}

export function sortTreeEntries(entries: RemoteTreeEntry[]): RemoteTreeEntry[] {
  return [...entries].sort((a, b) => {
    if (a.isDir !== b.isDir) return a.isDir ? -1 : 1;
    return a.name.localeCompare(b.name, undefined, {numeric: true, sensitivity: 'base'});
  });
}
