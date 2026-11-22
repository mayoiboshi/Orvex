import {isContinuingPlayback, type ImportedMedia, type PlaybackRecord} from '../media/libraryState';
import {buildRecentWorks} from '../metadata/metadataLibrary';
import type {AnimeMetadataRecord} from '../metadata/animeModels';

/** Read-only projection. Never repairs or writes persisted library/history data. */
export function buildHomeViewModel(
  media: ImportedMedia[],
  history: PlaybackRecord[],
  records: Record<string, AnimeMetadataRecord>,
  showContinue: boolean,
) {
  const byId = new Map<string, ImportedMedia>();
  for (const item of media) if (!byId.has(item.id)) byId.set(item.id, item);
  const uniqueMedia = [...byId.values()];
  const newestHistory = new Map<string, PlaybackRecord>();
  for (const record of history) {
    if (!byId.has(record.mediaId) || !Number.isFinite(record.updatedAtMs)) continue;
    const previous = newestHistory.get(record.mediaId);
    if (!previous || record.updatedAtMs > previous.updatedAtMs) newestHistory.set(record.mediaId, record);
  }
  const continuing = showContinue ? [...newestHistory.values()]
    .filter(record => Number.isFinite(record.positionMs) && Number.isFinite(record.durationMs) && isContinuingPlayback(record))
    .sort((a, b) => b.updatedAtMs - a.updatedAtMs)
    .map(record => ({record, media: byId.get(record.mediaId)!})) : [];
  // Aggregate the entire library before limiting the recent section; counts are not capped at 8.
  const works = buildRecentWorks(uniqueMedia, records, uniqueMedia.length);
  return {
    media: uniqueMedia,
    fileCount: uniqueMedia.length,
    workCount: works.length,
    continuing,
    featured: continuing[0],
    compactContinues: continuing.slice(1, 3),
    recentWorks: works.slice(0, 8),
  };
}
export type HomeViewModel = ReturnType<typeof buildHomeViewModel>;

/** Only replace the floating controls when an equivalent visible home resume action exists. */
export function homeReplacesMiniPlayer(model: HomeViewModel, activeMediaId: string | undefined, homeVisible: boolean): boolean {
  return Boolean(homeVisible && activeMediaId && model.continuing.slice(0, 3).some(row => row.media.id === activeMediaId));
}
