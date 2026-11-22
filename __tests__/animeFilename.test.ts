import {
  animeDisplayTitle,
  normalizedAnimeTitle,
  parseAnimeFilename,
} from '../src/media/animeFilename';

describe('anime filename parsing', () => {
  it('removes release groups and technical tags while extracting CJK title and episode', () => {
    const parsed = parseAnimeFilename(
      '[ANi] 葬送的芙莉蓮 - 01 [1080P][Baha][WEB-DL][AAC AVC][CHT].mkv',
    );

    expect(parsed.title).toBe('葬送的芙莉蓮');
    expect(parsed.episode).toBe(1);
    expect(animeDisplayTitle('[ANi] 葬送的芙莉蓮 - 01 [1080P].mkv')).toBe(
      '葬送的芙莉蓮 · 第 1 集',
    );
  });

  it('uses the CJK title in bracket-only releases and reads bracket episodes', () => {
    expect(parseAnimeFilename('[字幕组][葬送的芙莉莲][02][1080p].mp4')).toEqual(
      {
        title: '葬送的芙莉莲',
        episode: 2,
        season: undefined,
        year: undefined,
      },
    );
  });

  it('parses season and four-digit episode forms without changing the source name', () => {
    const seasonal = parseAnimeFilename(
      '[SubsPlease] Sousou.no.Frieren.S02E03.1080p.mkv',
    );
    const fourDigit = parseAnimeFilename(
      '[Fabre–RAW] Detective Conan 0615 [NetflixJP] [1080p].mkv',
    );

    expect(seasonal).toMatchObject({
      title: 'Sousou no Frieren',
      season: 2,
      episode: 3,
    });
    expect(fourDigit).toMatchObject({ title: 'Detective Conan', episode: 615 });
    expect(animeDisplayTitle('Detective Conan 0615.mkv')).toBe(
      'Detective Conan · 第 615 集',
    );
    expect('Detective Conan 0615.mkv').toBe('Detective Conan 0615.mkv');
  });

  it('distinguishes a release year from an episode number', () => {
    expect(parseAnimeFilename('葬送的芙莉莲 (2023) - 04.mp4')).toMatchObject({
      title: '葬送的芙莉莲',
      episode: 4,
      year: 2023,
    });
    expect(parseAnimeFilename('Movie 2023.mkv')).toMatchObject({
      title: 'Movie 2023',
      episode: undefined,
      year: 2023,
    });
    expect(parseAnimeFilename('Movie [2023].mkv')).toMatchObject({
      title: 'Movie',
      year: 2023,
    });
    expect(parseAnimeFilename('Detective Conan E2023.mkv')).toMatchObject({
      title: 'Detective Conan',
      episode: 2023,
      year: undefined,
    });
  });

  it('keeps ordinary names readable when no episode is present and handles short titles', () => {
    expect(parseAnimeFilename('Some_movie.webm')).toMatchObject({
      title: 'Some movie',
      episode: undefined,
    });
    expect(animeDisplayTitle('Some_movie.webm')).toBe('Some movie');
    expect(parseAnimeFilename('A.mkv').title).toBe('');
    expect(animeDisplayTitle('A.mkv')).toBe('A');
    expect(animeDisplayTitle('/private/imports/A.mkv')).toBe('A');
    expect(animeDisplayTitle('The 100.mkv')).toBe('The 100');
    expect(animeDisplayTitle('Show 07.mkv')).toBe('Show 07');
  });

  it('normalizes season names for future metadata matching', () => {
    expect(normalizedAnimeTitle('某作品 第二季')).toBe('某作品season2');
    expect(normalizedAnimeTitle('Some Title 2nd Season')).toBe(
      'sometitleseason2',
    );
  });
});
