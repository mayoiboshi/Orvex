export type ParsedAnimeFilename = {
  title: string;
  episode?: number;
  season?: number;
  year?: number;
};

const groupPattern = /raws|subs?|字幕|汉化|漢化|^ani$|^vcb|^ember$|^baha$/i;
const technicalPattern =
  /\b(?:\d{3,4}[pi]|4k|8k|web[ .-]?dl|webrip|bluray|bdrip|bd|hdr10?|dv|hevc|avc|x26[45]|h[ .]?26[45]|aac|flac|opus|10bit|8bit|chs|cht|jpn|eng|multi|baha|bilibili|netflix|v2|v3)\b|简繁|簡繁|简中|繁中|内封|內封|字幕/gi;

/**
 * Extracts display-only title and episode information from common release
 * filenames. Callers must keep using the original filename and UUID for file
 * identity, search, playback, and storage.
 */
export function parseAnimeFilename(filename: string): ParsedAnimeFilename {
  let text = filename.replace(/\.[a-z0-9]{2,5}$/i, '');
  text = text.replaceAll('【', '[').replaceAll('】', ']');
  const bracketTitles: string[] = [];
  let bracketEpisode: number | undefined;
  let bracketSeason: number | undefined;
  let bracketYear: number | undefined;
  text = text.replace(/\[([^\]]+)\]/g, (_match, rawValue: string) => {
    const value = rawValue.trim();
    if (/^(19|20)\d{2}$/.test(value)) {
      bracketYear = Number.parseInt(value, 10);
      return ' ';
    }
    const seasonEpisode = /^S(\d{1,2})E(\d{1,4})$/i.exec(value);
    if (seasonEpisode) {
      bracketSeason = Number.parseInt(seasonEpisode[1], 10);
      bracketEpisode = Number.parseInt(seasonEpisode[2], 10);
      return ' ';
    }
    if (/^\d{1,4}(?:v\d+)?$/.test(value)) {
      bracketEpisode = Number.parseInt(value.split('v')[0], 10);
    }
    if (!technicalPattern.test(value) && !/^\d+(?:v\d+)?$/.test(value)) {
      bracketTitles.push(value);
    }
    technicalPattern.lastIndex = 0;
    return ' ';
  });

  // Bracket-only releases often put the group before the title. Prefer a CJK
  // title, otherwise the last meaningful bracket after the group.
  if (text.trim().length === 0 || /^[-\s\d.v]+$/.test(text)) {
    const possible = bracketTitles.filter(value => !groupPattern.test(value));
    const cjk = possible.find(value =>
      /[\u3040-\u30ff\u3400-\u9fff]/u.test(value),
    );
    if (cjk) text = cjk;
    else if (possible.length > 0) text = possible[possible.length - 1];
  }

  text = text.replaceAll('_', ' ').replace(/(?<=[a-zA-Z])\.(?=[a-zA-Z])/g, ' ');
  const seasonEpisode = /\bS(\d{1,2})\s*E(\d{1,4})(?:v\d)?\b/i.exec(text);
  const episodeMatch =
    /(?:\s+-\s*|\bEP?\s*|第\s*)(\d{1,4})(?:v\d)?(?:\s*[集话話])?(?=\s|$|[-(])/i.exec(
      text,
    );
  // Bare zero-padded trailing numbers are common release episode labels
  // (for example Detective Conan 0615). Ordinary trailing numbers are often
  // part of a title (The 100, Show 07), so require explicit syntax for those.
  const trailingCandidate = /\s+(0\d{2,3})(?:v\d)?\s*$/.exec(text);
  const trailingEpisode =
    trailingCandidate && !/^(?:19|20)\d{2}$/.test(trailingCandidate[1])
      ? trailingCandidate
      : undefined;
  const episode =
    parseNumber(
      seasonEpisode?.[2] ?? episodeMatch?.[1] ?? trailingEpisode?.[1],
    ) ?? bracketEpisode;
  const season = parseNumber(seasonEpisode?.[1]) ?? bracketSeason;
  const titlePortion = text.slice(
    0,
    seasonEpisode?.index ??
      episodeMatch?.index ??
      trailingEpisode?.index ??
      text.length,
  );
  const yearMatch = /\b((?:19|20)\d{2})\b/.exec(titlePortion);
  const year = parseNumber(yearMatch?.[1]) ?? bracketYear;

  if (seasonEpisode) text = text.slice(0, seasonEpisode.index);
  else if (episodeMatch) text = text.slice(0, episodeMatch.index);
  else if (trailingEpisode) text = text.slice(0, trailingEpisode.index);
  text = text
    .replace(/\((?:19|20)\d{2}\)/g, ' ')
    .replace(technicalPattern, ' ')
    .replace(/^[\s-]+|[\s-]+$/g, '')
    .replace(/\s+/g, ' ')
    .trim();

  if (text.length < 2 || /^\d+$/.test(text)) text = '';
  return { title: text, episode, season, year };
}

export function normalizedAnimeTitle(value: string): string {
  const numerals: Record<string, string> = {
    一: '1',
    二: '2',
    三: '3',
    四: '4',
    五: '5',
    六: '6',
    七: '7',
    八: '8',
    九: '9',
    十: '10',
  };
  return value
    .toLowerCase()
    .replace(
      /第([一二三四五六七八九十\d]+)[季期]/g,
      (_match, number: string) => `season${numerals[number] ?? number}`,
    )
    .replace(
      /(\d+)(?:st|nd|rd|th)\s*season/g,
      (_match, number: string) => `season${number}`,
    )
    .replace(/[\s\p{P}\p{S}]/gu, '');
}

function parseNumber(value: string | undefined): number | undefined {
  if (value === undefined) return undefined;
  const parsed = Number.parseInt(value, 10);
  return Number.isFinite(parsed) ? parsed : undefined;
}

export function animeDisplayTitle(filename: string): string {
  const basename = filename.split(/[\\/]/).pop() ?? filename;
  const parsed = parseAnimeFilename(basename);
  const title = parsed.title || basename.replace(/\.[a-z0-9]{2,5}$/i, '');
  return parsed.episode === undefined
    ? title
    : `${title} · 第 ${parsed.episode} 集`;
}
