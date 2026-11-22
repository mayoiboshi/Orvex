import type { ImportedMedia, PlaybackRecord } from './libraryState';
import { animeDisplayTitle } from './animeFilename';

/**
 * Filters catalog rows by their source filename, derived local title/episode,
 * and optional playback history. A history row marks an item as played even
 * when its completed position is 0.
 */
export function filterLibraryMedia(
  media: ImportedMedia[],
  history: PlaybackRecord[],
  query: string,
  onlyUnplayed: boolean,
): ImportedMedia[] {
  const queryLower = query.trim().toLocaleLowerCase();
  const playedIds = onlyUnplayed
    ? new Set(history.map(record => record.mediaId))
    : undefined;

  return media.filter(
    item =>
      (!playedIds || !playedIds.has(item.id)) &&
      (!queryLower ||
        `${item.name} ${animeDisplayTitle(item.name)}`
          .toLocaleLowerCase()
          .includes(queryLower)),
  );
}
