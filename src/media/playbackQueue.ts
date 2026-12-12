import {buildAnimeLibraryWorks} from '../metadata/metadataLibrary';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import type {PlaybackEndMode} from '../settings/playerPreferenceStore';
import {parseAnimeFilename} from './animeFilename';
import type {ImportedMedia} from './libraryState';

function normalizedWorkTitle(title: string): string {
  return title.trim().toLocaleLowerCase();
}

/**
 * Find the only safe automatic successor in an already confirmed work queue.
 * Manual previous/next may still move through any item in the queue.
 */
export function nextExplicitEpisodeIndex(
  queue: ImportedMedia[],
  currentIndex: number,
): number | null {
  if (currentIndex < 0 || currentIndex >= queue.length - 1) return null;
  const current = parseAnimeFilename(queue[currentIndex].name);
  const currentTitle = normalizedWorkTitle(current.title);
  if (!currentTitle || current.episode === undefined || current.episode <= 0) return null;
  const season = current.season ?? 1;
  const immediate = parseAnimeFilename(queue[currentIndex + 1].name);
  const immediateTitle = normalizedWorkTitle(immediate.title);
  if (!immediateTitle || immediateTitle !== currentTitle || immediate.episode === undefined || immediate.episode <= 0) return null;
  const immediateSeason = immediate.season ?? 1;
  const expectedEpisode = immediateSeason === season
    ? current.episode + 1
    : immediateSeason === season + 1
      ? 1
      : null;
  if (expectedEpisode === null || immediate.episode !== expectedEpisode) return null;
  const matches = queue.flatMap((media, index) => {
    const parsed = parseAnimeFilename(media.name);
    if (normalizedWorkTitle(parsed.title) !== currentTitle || parsed.episode === undefined || parsed.episode <= 0) return [];
    const candidateSeason = parsed.season ?? 1;
    return candidateSeason === immediateSeason && parsed.episode === expectedEpisode ? [index] : [];
  });
  return matches.length === 1 ? matches[0] : null;
}

function parentFolderDirectory(folderPath?: string): string {
  return (folderPath ?? '').split('/').slice(0, -1).join('/');
}

/**
 * Resolve the automatic next episode in an active queue.
 * Prefers explicit episode-number matching, then allows confirmed multi-episode
 * collections, remote server queues, and same-folder directory sequences to advance.
 */
export function resolveAutoNextIndex(
  queue: ImportedMedia[],
  currentIndex: number,
  options?: {queueKind?: 'collection' | 'folder-directory'; isRemote?: boolean},
): number | null {
  const explicit = nextExplicitEpisodeIndex(queue, currentIndex);
  if (explicit !== null) return explicit;
  if (currentIndex < 0 || currentIndex >= queue.length - 1) return null;
  if (options?.queueKind === 'collection' || options?.isRemote) {
    return currentIndex + 1;
  }
  if (options?.queueKind === 'folder-directory') {
    const current = queue[currentIndex];
    const next = queue[currentIndex + 1];
    if (
      current.folderRootId &&
      next.folderRootId === current.folderRootId &&
      parentFolderDirectory(current.folderPath) === parentFolderDirectory(next.folderPath)
    ) {
      return currentIndex + 1;
    }
  }
  return null;
}

/**
 * Resolve the target playback request when a media item naturally ends.
 */
export function resolveEndPlaybackTarget(params: {
  endMode: PlaybackEndMode;
  media: ImportedMedia;
  queue?: ImportedMedia[];
  queueIndex?: number;
  queueKind?: 'folder-directory' | 'collection';
  isRemote: boolean;
  availableMedia: () => ImportedMedia[];
  metadataRecords: Record<string, AnimeMetadataRecord>;
}): {
  media: ImportedMedia;
  positionMs: number | undefined;
  queue?: ImportedMedia[];
  queueIndex?: number;
  queueKind?: 'folder-directory' | 'collection';
} | null {
  if (params.endMode === 'pause') return null;
  let effectiveQueue = params.queue;
  let effectiveQueueIndex = params.queueIndex;
  let effectiveQueueKind = params.queueKind;
  if ((!effectiveQueue || effectiveQueueIndex === undefined) && !params.isRemote) {
    const mediaList = params.availableMedia();
    const workMatches = buildAnimeLibraryWorks(
      mediaList,
      params.metadataRecords,
      {groupLocalEpisodes: true},
    ).filter(work => work.files.some(item => item.id === params.media.id));
    if (workMatches.length === 1 && workMatches[0].files.length >= 2) {
      const workFiles = workMatches[0].files;
      effectiveQueue = workFiles;
      effectiveQueueIndex = workFiles.findIndex(item => item.id === params.media.id);
      effectiveQueueKind = 'collection';
    } else if (params.media.folderRootId && params.media.folderPath) {
      const parentDir = parentFolderDirectory(params.media.folderPath);
      const siblings = mediaList
        .filter(item =>
          item.folderRootId === params.media.folderRootId &&
          parentFolderDirectory(item.folderPath) === parentDir)
        .sort((a, b) => a.name.localeCompare(b.name, undefined, {numeric: true, sensitivity: 'base'}));
      const siblingIndex = siblings.findIndex(item => item.id === params.media.id);
      if (siblings.length >= 2 && siblingIndex >= 0) {
        effectiveQueue = siblings;
        effectiveQueueIndex = siblingIndex;
        effectiveQueueKind = 'folder-directory';
      }
    }
  }
  if (params.endMode === 'singleLoop') {
    return {media: params.media, positionMs: 0, queue: effectiveQueue, queueIndex: effectiveQueueIndex, queueKind: effectiveQueueKind};
  }
  if (params.endMode === 'next' && effectiveQueue && effectiveQueueIndex !== undefined) {
    const nextIndex = resolveAutoNextIndex(effectiveQueue, effectiveQueueIndex, {
      queueKind: effectiveQueueKind,
      isRemote: params.isRemote,
    });
    if (nextIndex !== null) {
      return {media: effectiveQueue[nextIndex], positionMs: undefined, queue: effectiveQueue, queueIndex: nextIndex, queueKind: effectiveQueueKind};
    }
    return null;
  }
  if (params.endMode === 'listLoop') {
    if (effectiveQueue && effectiveQueueIndex !== undefined && effectiveQueue.length > 0) {
      const nextIndex = resolveAutoNextIndex(effectiveQueue, effectiveQueueIndex, {
        queueKind: effectiveQueueKind,
        isRemote: params.isRemote,
      });
      if (nextIndex !== null) {
        return {media: effectiveQueue[nextIndex], positionMs: undefined, queue: effectiveQueue, queueIndex: nextIndex, queueKind: effectiveQueueKind};
      }
      const nextFallback = effectiveQueueIndex + 1 < effectiveQueue.length ? effectiveQueueIndex + 1 : 0;
      const pos = nextFallback === 0 ? 0 : undefined;
      return {media: effectiveQueue[nextFallback], positionMs: pos, queue: effectiveQueue, queueIndex: nextFallback, queueKind: effectiveQueueKind};
    }
    return {media: params.media, positionMs: 0, queue: params.queue, queueIndex: params.queueIndex, queueKind: params.queueKind};
  }
  return null;
}
