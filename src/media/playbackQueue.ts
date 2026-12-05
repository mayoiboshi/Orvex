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
