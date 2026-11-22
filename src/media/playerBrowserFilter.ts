import type {ImportedMedia, PlaybackRecord} from './libraryState';
import {animeDisplayTitle, parseAnimeFilename} from './animeFilename';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import {getConfirmedAnimeSubject} from '../metadata/metadataLibrary';

/** Flutter folderMediaTitle parity, limited to confirmed metadata. */
export function playerBrowserMediaTitle(media: ImportedMedia, records: Record<string, AnimeMetadataRecord>): string {
  const subject = getConfirmedAnimeSubject(media, records);
  const episode = parseAnimeFilename(media.name).episode;
  return subject
    ? `${subject.nameCn || subject.name}${episode == null ? '' : ` · 第 ${episode} 集`}`
    : animeDisplayTitle(media.name);
}

/** Filters only presentation rows. Callers retain their full queue and original indexes. */
export function createPlayerBrowserPredicate(
  history: PlaybackRecord[], query: string, onlyUnplayed: boolean,
  records: Record<string, AnimeMetadataRecord>,
): (media: ImportedMedia) => boolean {
  const needle = query.trim().toLowerCase();
  const played = new Set(history.map(record => record.mediaId));
  return media => (!onlyUnplayed || !played.has(media.id)) &&
    (!needle || `${media.name} ${playerBrowserMediaTitle(media, records)}`.toLowerCase().includes(needle));
}
