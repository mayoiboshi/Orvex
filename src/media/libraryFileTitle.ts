import type {ImportedMedia} from './libraryState';
import type {AnimeSubject} from '../metadata/animeModels';
import {animeDisplayTitle, parseAnimeFilename} from './animeFilename';

/** Library Files only: describe this file, never borrow another episode or list position. */
export function libraryFileTitle(media: ImportedMedia, subject: AnimeSubject | null): string {
  if (!subject) return animeDisplayTitle(media.name);
  const title = subject.nameCn || subject.name;
  const parsed = parseAnimeFilename(media.name);
  const tv = /\btv\b|电视|電視/i.test(subject.platform) && !/movie|film|剧场|劇場|电影|電影/i.test(subject.platform);
  if (!tv) return title;
  if (parsed.episode !== undefined && Number.isInteger(parsed.episode) && parsed.episode >= 0) {
    const episode = `第 ${parsed.episode} 集`;
    const base = title.replace(/\s*·?\s*第\s*\d+\s*[集话話]\s*$/, '').trim();
    return `${base || title} · ${episode}`;
  }
  // The exact filename is a truthful discriminator when no episode is known.
  return title === media.name ? title : `${title} · ${media.name}`;
}
