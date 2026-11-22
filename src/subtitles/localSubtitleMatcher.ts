/** Pure matching only. The native caller owns permission, listing and load validation. */
export type LocalSubtitleCandidate = {
  id: string; name: string; relativePath: string; rootId: string; confirmedWorkId?: string;
};
export type LocalSubtitleAnalysis = {
  candidates: Array<{id: string; name: string; rank: 0 | 1 | 2 | 3; reason: string; autoEligible: boolean}>;
  autoCandidateId?: string;
};

const subtitleExtension = /\.(?:srt|ass|ssa|vtt)$/i;
const languageSuffix = /(?:[. _-](?:zh(?:[-_](?:hans|hant|cn|tw))?|chs|cht|sc|tc|en|eng|ja|jpn|简体|繁体|简中|繁中|双语|中文字幕)|\[(?:chs|cht|sc|tc|zh-hans|zh-hant|简体|繁体|简中|繁中|双语)\])$/i;
const stem = (name: string) => name.replace(/\.[^.]+$/, '').trim().toLowerCase();
function stripLanguage(value: string): string {
  let previous: string;
  do { previous = value; value = value.replace(languageSuffix, '').trim(); } while (value !== previous);
  return value;
}
/** Reject aliases/traversal rather than normalizing them into permission scope. */
export function safeSubtitleParent(path: string): string | undefined {
  if (!path || path.startsWith('/') || (path.includes('\\') || [...path].some(c => c.charCodeAt(0) < 32 || c.charCodeAt(0) === 127)) || path.includes(':')) return undefined;
  const parts = path.split('/');
  if (parts.some(part => !part || part === '.' || part === '..' || /%(?:2e|2f|5c|00)/i.test(part))) return undefined;
  return parts.slice(0, -1).join('/');
}

function episodeInfo(name: string) {
  const value = stripLanguage(stem(name)).replace(/【/g, '[').replace(/】/g, ']');
  // Ordinary episodes only. Ranges, specials, dates and fractional episodes
  // cannot be reduced to one integer; keep them visible for a manual choice.
  const ambiguityValue = value
    .replace(/\bs\d{1,2}(?=$|[\s_.-])|第\s*\d{1,2}\s*季/g, ' ')
    .replace(/\b(?:ddp?|dd\+|dts(?:-hd)?|aac|truehd)[ .]?\d+\.\d+\b|\b\d+\.\d+(?:fps|hz)\b/g, ' ');
  const ambiguous = [
    /\d\s*(?:-|~|～|–|至|到|&|\+)\s*(?:e|ep)?\s*\d/,
    /\d\s*[集话話]\s*(?:-|~|～|–|至|到|&|\+)\s*\d/,
    /\d+\.\d+|e\d+e\d+|\d\s*[,/]\s*(?:ep?)?\s*\d|\d+\s*[集话話]\s*[,、]\s*\d+/,
    /\b(?:sp|ova|oad|special|movie|ncop|nced)\s*\d*\b|特别篇|特別篇|剧场版|劇場版|总集篇|總集篇|合集/,
    /\b(?:19|20)\d{2}[._/-]\d{1,2}[._/-]\d{1,2}\b/,
  ].some(pattern => pattern.test(ambiguityValue));
  const ordinaryNumber = (number: string) => Number(number) > 0 &&
    !/^(?:19|20)\d{2}$/.test(number) && !['480', '720', '1080', '2160', '4320'].includes(String(Number(number)));
  const episodes = new Set<number>();
  const seasons = new Set<number>();
  let titleEnd = value.length;
  for (const m of value.matchAll(/(?:\bs(\d{1,2})(?=e|$|[\s_.-])|第\s*(\d{1,2})\s*季)/g)) seasons.add(Number(m[1] ?? m[2]));
  const add = (match: RegExpMatchArray, number: string, season?: string) => {
    episodes.add(Number(number));
    if (season !== undefined) seasons.add(Number(season));
    titleEnd = Math.min(titleEnd, match.index ?? 0);
  };
  for (const m of value.matchAll(/\bs(\d{1,2})\s*e(\d{1,4})(?:v\d+)?(?=$|[^\da-z])/g)) add(m, m[2], m[1]);
  for (const m of value.matchAll(/(?:\bep?\s*|第\s*)(\d{1,4})(?:v\d+)?(?:\s*[集话話])?(?=$|[\s[\]()_.-])/g)) add(m, m[1]);
  for (const m of value.matchAll(/\[(\d{1,4})(?:v\d+)?\]/g)) {
    if (ordinaryNumber(m[1])) add(m, m[1]);
  }
  const heading = value.match(/^(\d{1,4})\s*(?:集|话|話)(?=\D|$)/) ?? value.match(/^(\d{1,4})\s+(?=[\u3400-\u9fff])/);
  if (heading && Number(heading[1]) > 0) add(heading, heading[1]);
  // Release names often have " - 0614 [1080p]" or "Conan 0614".
  const withoutTags = value.replace(/\[[^\]]*\]/g, ' ').replace(/\b(?:\d{3,4}[pi]|4k|8k|x26[45]|h[ .]?26[45]|hevc|avc|aac|flac|web[ .-]?dl|bluray|10bit|8bit)\b/g, ' ').trim();
  const trailing = withoutTags.match(/(?:^|[\s_-])(\d{1,4})(?:v\d+)?\s*$/);
  if (trailing && ordinaryNumber(trailing[1])) {
    // Once an explicit episode exists, an unlabelled trailing title number is not another episode.
    if (episodes.size === 0) {
      episodes.add(Number(trailing[1]));
      const original = value.lastIndexOf(trailing[1]);
      titleEnd = Math.min(titleEnd, original);
    }
  }
  const title = value.slice(0, titleEnd).replace(/\[[^\]]*\]/g, ' ')
    .replace(/\b(?:\d{3,4}[pi]|4k|8k|x26[45]|h[ .]?26[45]|hevc|avc|aac|flac|web[ .-]?dl|bluray|10bit|8bit)\b/g, ' ')
    .replace(/[\s_.-]+/g, ' ').trim();
  return {episode: episodes.size === 1 ? [...episodes][0] : undefined,
    season: seasons.size === 1 ? [...seasons][0] : undefined,
    conflict: ambiguous || seasons.has(0) || episodes.has(0) || episodes.size > 1 || seasons.size > 1,
    title: /[a-z\u3040-\u30ff\u3400-\u9fff]/.test(title) ? title : ''};
}

export function analyzeLocalSubtitles(input: {
  videoName: string; videoPath: string; authorizedRootId: string;
  candidates: LocalSubtitleCandidate[]; confirmedWorkId?: string;
}): LocalSubtitleAnalysis {
  const parent = safeSubtitleParent(input.videoPath);
  if (parent === undefined || !input.authorizedRootId || !input.videoName || /[/\\]/.test(input.videoName)) return {candidates: []};
  const video = episodeInfo(input.videoName);
  const ids = new Map<string, number>();
  for (const c of input.candidates) ids.set(c.id, (ids.get(c.id) ?? 0) + 1);
  const paths = new Map<string, number>();
  for (const c of input.candidates) {
    const key = JSON.stringify([c.rootId, c.relativePath]);
    paths.set(key, (paths.get(key) ?? 0) + 1);
  }
  const candidates: LocalSubtitleAnalysis['candidates'] = [];
  for (const c of input.candidates) {
    if (!c.id || ids.get(c.id) !== 1 || c.rootId !== input.authorizedRootId ||
        safeSubtitleParent(c.relativePath) !== parent || !subtitleExtension.test(c.name) ||
        c.relativePath.split('/').at(-1) !== c.name || paths.get(JSON.stringify([c.rootId, c.relativePath])) !== 1) continue;
    const sub = episodeInfo(c.name);
    let rank: 0 | 1 | 2 | 3 = 0;
    let reason = '其他本地字幕';
    let autoEligible = false;
    const workConflict = !!input.confirmedWorkId && !!c.confirmedWorkId && input.confirmedWorkId !== c.confirmedWorkId;
    const seasonConflict = video.season !== undefined && sub.season !== undefined && video.season !== sub.season;
    const episodeConflict = video.episode !== undefined && sub.episode !== undefined && video.episode !== sub.episode;
    if (workConflict || seasonConflict || episodeConflict || video.conflict || sub.conflict) {
      reason = '作品、季数或集数冲突，请手动核对';
    } else if (stem(input.videoName) === stem(c.name)) {
      rank = 3; reason = '完整名称匹配'; autoEligible = true;
    } else if (stripLanguage(stem(input.videoName)) === stripLanguage(stem(c.name))) {
      rank = 2; reason = '名称匹配（语言后缀）'; autoEligible = true;
    } else if (video.episode !== undefined && video.episode === sub.episode) {
      const sameTitle = !!video.title && video.title === sub.title;
      // A different nonempty release title is not evidence of the same series.
      if (video.title && sub.title && !sameTitle) {
        reason = '片名不同，请手动核对';
      } else {
        rank = 1; autoEligible = true;
        reason = '同目录集数匹配';
      }
    }
    candidates.push({id: c.id, name: c.name, rank, reason, autoEligible});
  }
  candidates.sort((a, b) => b.rank - a.rank || a.name.localeCompare(b.name, undefined, {numeric: true}));
  // Ranking is presentation only: never choose a language/format/release by rank
  // when multiple candidates could belong to this episode.
  const matches = candidates.filter(c => c.rank > 0);
  return {candidates, ...(matches.length === 1 && matches[0].autoEligible ? {autoCandidateId: matches[0].id} : {})};
}
