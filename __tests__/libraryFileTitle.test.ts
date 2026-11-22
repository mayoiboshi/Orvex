import {libraryFileTitle} from '../src/media/libraryFileTitle';
import type {AnimeSubject} from '../src/metadata/animeModels';
const subject: AnimeSubject = {id: 1, type: 2, name: 'Frieren', nameCn: '葬送的芙莉莲', platform: 'TV', summary: '', date: '', totalEpisodes: 28, score: null, rank: null, aliases: [], posterUrl: null};
const file = (name: string) => ({id: name, name, relativePath: '', importedAtMs: 0});
test('matched TV files use per-file episodes and never list position', () => {
  expect(libraryFileTitle(file('Frieren S01E02.mkv'), subject)).toBe('葬送的芙莉莲 · 第 2 集');
  expect(libraryFileTitle(file('Frieren S01E01.mkv'), subject)).toBe('葬送的芙莉莲 · 第 1 集');
  expect(libraryFileTitle(file('Frieren E02.mkv'), {...subject, nameCn: '葬送的芙莉莲 · 第 2 集'})).toBe('葬送的芙莉莲 · 第 2 集');
});
test('unknown TV episodes use filenames while matched movies keep their title', () => {
  expect(libraryFileTitle(file('Frieren 2024.mkv'), subject)).toBe('葬送的芙莉莲 · Frieren 2024.mkv');
  expect(libraryFileTitle(file('Movie 0002.mkv'), {...subject, platform: '剧场版'})).toBe('葬送的芙莉莲');
  expect(libraryFileTitle(file('Frieren S01E02.mkv'), null)).toBe('Frieren · 第 2 集');
});
