import type {
  SearchResultItem,
  SearchSortMode,
  SearchSourceConfig,
  SearchSourceStatus,
} from './downloadTypes';
import {extractInfoHashFromMagnet} from './manualLinkParser';

function decodeXmlEntities(raw: string): string {
  return raw
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;|&apos;/g, "'")
    .trim();
}

function readTagValue(block: string, tagNames: string[]): string | undefined {
  for (const tag of tagNames) {
    const escaped = tag.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const re = new RegExp(`<${escaped}(?:\\s[^>]*)?>([\\s\\S]*?)<\\/${escaped}>`, 'i');
    const match = block.match(re);
    if (match) {
      const value = decodeXmlEntities(match[1]);
      if (value) return value;
    }
  }
  return undefined;
}

function readTagAttr(block: string, tag: string, attr: string): string | undefined {
  const tagEsc = tag.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const attrEsc = attr.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const tagRe = new RegExp(`<${tagEsc}\\s+([^>]*?)/?>`, 'gi');
  let m: RegExpExecArray | null;
  while ((m = tagRe.exec(block)) !== null) {
    const attrs = m[1];
    const attrRe = new RegExp(`(?:^|\\s)${attrEsc}=["']([^"']*)["']`, 'i');
    const am = attrs.match(attrRe);
    if (am) return decodeXmlEntities(am[1]);
  }
  return undefined;
}

function readTorznabAttrs(block: string): Record<string, string> {
  const result: Record<string, string> = {};
  const attrRe = /<torznab:attr\s+([^>]*?)\/?>/gi;
  let match: RegExpExecArray | null;
  while ((match = attrRe.exec(block)) !== null) {
    const nameMatch = match[1].match(/name=["']([^"']+)["']/i);
    const valMatch = match[1].match(/value=["']([^"']*)["']/i);
    if (nameMatch && valMatch) {
      result[nameMatch[1].toLowerCase()] = decodeXmlEntities(valMatch[1]);
    }
  }
  return result;
}

export function extractFansubAndResolution(title: string): {fansub?: string; resolution?: string} {
  const fansubMatch = title.match(/^\s*(?:\[([^\]]{1,40})\]|【([^】]{1,40})】)/);
  const fansub = fansubMatch ? (fansubMatch[1] ?? fansubMatch[2])?.trim() : undefined;
  const resMatch = title.match(/\b(2160p|4K|1080p|720p|480p)\b/i);
  const resolution = resMatch ? resMatch[1].toUpperCase() : undefined;
  return {
    ...(fansub ? {fansub} : {}),
    ...(resolution ? {resolution} : {}),
  };
}

export function parseHumanSizeToBytes(raw?: string | number): number | undefined {
  if (typeof raw === 'number' && Number.isFinite(raw) && raw > 0) return Math.round(raw);
  if (typeof raw !== 'string') return undefined;
  const trimmed = raw.trim();
  if (/^\d+$/.test(trimmed)) {
    const n = Number(trimmed);
    return Number.isFinite(n) && n > 0 ? n : undefined;
  }
  const m = trimmed.match(/^([\d.]+)\s*(B|KB|KiB|MB|MiB|GB|GiB|TB|TiB)$/i);
  if (!m) return undefined;
  const num = Number(m[1]);
  if (!Number.isFinite(num) || num <= 0) return undefined;
  const unit = m[2].toLowerCase();
  const mult =
    unit.startsWith('t') ? 1024 ** 4 :
    unit.startsWith('g') ? 1024 ** 3 :
    unit.startsWith('m') ? 1024 ** 2 :
    unit.startsWith('k') ? 1024 : 1;
  return Math.round(num * mult);
}

function classifyDownloadUrl(url: string, enclosureType?: string): 'magnet' | 'torrent' | 'http' | null {
  if (/^magnet:\?xt=urn:btih:/i.test(url)) return 'magnet';
  if (/^https?:\/\//i.test(url)) {
    if (enclosureType?.toLowerCase().includes('bittorrent') || /\.torrent(?:$|[?#])/i.test(url)) {
      return 'torrent';
    }
    return 'http';
  }
  return null;
}

function readAtomLinks(block: string): {
  enclosureUrl?: string;
  enclosureType?: string;
  enclosureLength?: string;
  pageUrl?: string;
} {
  const linkRe = /<link\s+([^>]*?)\/?>/gi;
  let m: RegExpExecArray | null;
  let enclosureUrl: string | undefined;
  let enclosureType: string | undefined;
  let enclosureLength: string | undefined;
  let pageUrl: string | undefined;
  const pickAttr = (attrs: string, name: string): string | undefined => {
    const am = attrs.match(new RegExp(`(?:^|\\s)${name}=["']([^"']*)["']`, 'i'));
    return am ? decodeXmlEntities(am[1]) : undefined;
  };
  while ((m = linkRe.exec(block)) !== null) {
    const attrs = m[1];
    const href = pickAttr(attrs, 'href');
    if (!href) continue;
    const rel = pickAttr(attrs, 'rel')?.toLowerCase();
    const type = pickAttr(attrs, 'type')?.toLowerCase();
    const length = pickAttr(attrs, 'length');
    const isMediaMime = Boolean(
      type && (type.includes('bittorrent') || type.startsWith('video/') || type.startsWith('application/octet-stream')),
    );
    const isMediaUrl = /^magnet:/i.test(href) || /\.torrent(?:$|[?#])/i.test(href);
    if (rel === 'enclosure' || isMediaMime || isMediaUrl) {
      if (!enclosureUrl) {
        enclosureUrl = href;
        enclosureType = type;
        enclosureLength = length;
      }
    } else if (!pageUrl && /^https?:\/\//i.test(href)) {
      pageUrl = href;
    }
  }
  return {enclosureUrl, enclosureType, enclosureLength, pageUrl};
}

export function validateFeedResponseText(
  text: string,
  protocol: SearchSourceConfig['protocol'],
): {ok: true} | {ok: false; error: string} {
  const trimmed = text.trimStart().toLowerCase();
  if (!trimmed) return {ok: false, error: '搜索源返回空响应'};
  if (trimmed.startsWith('<!doctype html') || trimmed.startsWith('<html')) {
    return {ok: false, error: '搜索源返回了网页或登录页而非订阅数据'};
  }
  if (protocol !== 'custom-json' && !/<(?:rss|feed|rdf:rdf)\b/i.test(text)) {
    return {ok: false, error: '搜索源未返回有效的 RSS / Atom 订阅内容'};
  }
  return {ok: true};
}

export function parseRssOrTorznabXml(xmlText: string, source: SearchSourceConfig): SearchResultItem[] {
  const itemBlocks: string[] = [];
  const itemRe = /<(?:item|entry)\b[^>]*>([\s\S]*?)<\/(?:item|entry)>/gi;
  let m: RegExpExecArray | null;
  while ((m = itemRe.exec(xmlText)) !== null) {
    itemBlocks.push(m[1]);
  }

  const results: SearchResultItem[] = [];
  for (let idx = 0; idx < itemBlocks.length; idx += 1) {
    const block = itemBlocks[idx];
    const title = readTagValue(block, ['title']);
    if (!title) continue;

    const torznab = readTorznabAttrs(block);
    const encUrl = readTagAttr(block, 'enclosure', 'url');
    const encType = readTagAttr(block, 'enclosure', 'type');
    const encLength = readTagAttr(block, 'enclosure', 'length');
    const atomLinks = readAtomLinks(block);
    const linkText = readTagValue(block, ['link', 'guid']);

    const magnetCandidate = torznab.magneturl || readTagValue(block, ['nyaa:magnetUrl', 'magnetURI']);
    const rawDownloadUrl =
      (magnetCandidate && /^magnet:/i.test(magnetCandidate) ? magnetCandidate : undefined) ||
      encUrl ||
      atomLinks.enclosureUrl ||
      (linkText && (/^magnet:/i.test(linkText) || /\.torrent(?:$|[?#])/i.test(linkText)) ? linkText : undefined) ||
      linkText;
    if (!rawDownloadUrl) continue;

    const effectiveType = encUrl ? encType : atomLinks.enclosureType;
    const downloadKind = classifyDownloadUrl(rawDownloadUrl, effectiveType);
    if (!downloadKind) continue;

    const infoHash =
      (downloadKind === 'magnet' ? extractInfoHashFromMagnet(rawDownloadUrl) : undefined) ||
      torznab.infohash?.toLowerCase() ||
      readTagValue(block, ['nyaa:infoHash'])?.toLowerCase();

    const sizeBytes =
      parseHumanSizeToBytes(torznab.size) ??
      parseHumanSizeToBytes(readTagValue(block, ['nyaa:size', 'torrent:contentLength'])) ??
      parseHumanSizeToBytes(encLength ?? atomLinks.enclosureLength);

    const seedersRaw = torznab.seeders ?? readTagValue(block, ['nyaa:seeders']);
    const leechersRaw = torznab.leechers ?? readTagValue(block, ['nyaa:leechers']);
    const seeders = seedersRaw && /^\d+$/.test(seedersRaw) ? Number(seedersRaw) : undefined;
    const leechers = leechersRaw && /^\d+$/.test(leechersRaw) ? Number(leechersRaw) : undefined;

    const pubRaw = readTagValue(block, ['pubDate', 'published', 'updated']);
    const pubTime = pubRaw ? Date.parse(pubRaw) : NaN;
    const publishedAtMs = Number.isFinite(pubTime) ? pubTime : undefined;
    const pageUrl = linkText && /^https?:\/\//i.test(linkText) && linkText !== rawDownloadUrl
      ? linkText
      : (atomLinks.pageUrl && atomLinks.pageUrl !== rawDownloadUrl ? atomLinks.pageUrl : undefined);

    const meta = extractFansubAndResolution(title);
    results.push({
      id: `${source.id}:${infoHash ?? idx}:${title.slice(0, 24)}`,
      sourceId: source.id,
      sourceName: source.name,
      title,
      ...meta,
      downloadUrl: rawDownloadUrl,
      downloadKind,
      ...(infoHash ? {infoHash} : {}),
      ...(sizeBytes ? {sizeBytes} : {}),
      ...(seeders !== undefined ? {seeders} : {}),
      ...(leechers !== undefined ? {leechers} : {}),
      ...(publishedAtMs !== undefined ? {publishedAtMs} : {}),
      ...(pageUrl ? {pageUrl} : {}),
    });
  }
  return results;
}

export function readDeclarativeJsonPath(root: unknown, path: string): unknown {
  if (!path) return undefined;
  const parts = path.split('.').filter(Boolean);
  let cur: unknown = root;
  for (const part of parts) {
    if (cur === null || cur === undefined || typeof cur !== 'object') return undefined;
    if (/^\d+$/.test(part) && Array.isArray(cur)) {
      cur = cur[Number(part)];
    } else if (!Array.isArray(cur)) {
      cur = (cur as Record<string, unknown>)[part];
    } else {
      return undefined;
    }
  }
  return cur;
}

export function parseCustomJsonResponse(jsonPayload: unknown, source: SearchSourceConfig): SearchResultItem[] {
  const cfg = source.jsonConfig;
  if (!cfg) return [];
  const list = readDeclarativeJsonPath(jsonPayload, cfg.itemsPath);
  if (!Array.isArray(list)) return [];

  const results: SearchResultItem[] = [];
  for (let idx = 0; idx < list.length; idx += 1) {
    const row = list[idx];
    const titleVal = readDeclarativeJsonPath(row, cfg.titlePath);
    const title = typeof titleVal === 'string' ? titleVal.trim() : '';
    if (!title) continue;

    const magnetRaw = cfg.magnetUrlPath ? readDeclarativeJsonPath(row, cfg.magnetUrlPath) : undefined;
    const dlRaw = readDeclarativeJsonPath(row, cfg.downloadUrlPath);
    const rawUrl =
      (typeof magnetRaw === 'string' && /^magnet:/i.test(magnetRaw.trim()) ? magnetRaw.trim() : undefined) ||
      (typeof dlRaw === 'string' ? dlRaw.trim() : '');
    if (!rawUrl) continue;

    const downloadKind = classifyDownloadUrl(rawUrl);
    if (!downloadKind) continue;

    const hashRaw = cfg.infoHashPath ? readDeclarativeJsonPath(row, cfg.infoHashPath) : undefined;
    const infoHash =
      (downloadKind === 'magnet' ? extractInfoHashFromMagnet(rawUrl) : undefined) ||
      (typeof hashRaw === 'string' && hashRaw.trim().length > 0 ? hashRaw.trim().toLowerCase() : undefined);

    const sizeRaw = cfg.sizePath ? readDeclarativeJsonPath(row, cfg.sizePath) : undefined;
    const sizeBytes = parseHumanSizeToBytes(typeof sizeRaw === 'number' || typeof sizeRaw === 'string' ? sizeRaw : undefined);

    const seedRaw = cfg.seedersPath ? readDeclarativeJsonPath(row, cfg.seedersPath) : undefined;
    const leechRaw = cfg.leechersPath ? readDeclarativeJsonPath(row, cfg.leechersPath) : undefined;
    const seeders = typeof seedRaw === 'number' ? seedRaw : (typeof seedRaw === 'string' && /^\d+$/.test(seedRaw) ? Number(seedRaw) : undefined);
    const leechers = typeof leechRaw === 'number' ? leechRaw : (typeof leechRaw === 'string' && /^\d+$/.test(leechRaw) ? Number(leechRaw) : undefined);

    const pubRaw = cfg.publishedAtPath ? readDeclarativeJsonPath(row, cfg.publishedAtPath) : undefined;
    const pubMs = typeof pubRaw === 'number' ? pubRaw : (typeof pubRaw === 'string' ? Date.parse(pubRaw) : NaN);
    const pageRaw = cfg.pageUrlPath ? readDeclarativeJsonPath(row, cfg.pageUrlPath) : undefined;
    const pageUrl = typeof pageRaw === 'string' && /^https?:\/\//i.test(pageRaw.trim()) ? pageRaw.trim() : undefined;

    const meta = extractFansubAndResolution(title);
    results.push({
      id: `${source.id}:${infoHash ?? idx}:${title.slice(0, 24)}`,
      sourceId: source.id,
      sourceName: source.name,
      title,
      ...meta,
      downloadUrl: rawUrl,
      downloadKind,
      ...(infoHash ? {infoHash} : {}),
      ...(sizeBytes ? {sizeBytes} : {}),
      ...(seeders !== undefined ? {seeders} : {}),
      ...(leechers !== undefined ? {leechers} : {}),
      ...(Number.isFinite(pubMs) ? {publishedAtMs: pubMs} : {}),
      ...(pageUrl ? {pageUrl} : {}),
    });
  }
  return results;
}

export function buildSourceSearchUrl(source: SearchSourceConfig, query: string): string {
  const encoded = encodeURIComponent(query.trim());
  let url = source.urlTemplate.includes('{query}')
    ? source.urlTemplate.replace(/\{query\}/g, encoded)
    : `${source.urlTemplate}${source.urlTemplate.includes('?') ? '&' : '?'}q=${encoded}`;
  if (source.protocol === 'torznab' && source.apiKey && !/[?&]apikey=/i.test(url)) {
    url = `${url}${url.includes('?') ? '&' : '?'}apikey=${encodeURIComponent(source.apiKey)}`;
  }
  return url;
}

export function sortSearchResults(items: SearchResultItem[], mode: SearchSortMode): SearchResultItem[] {
  if (mode === 'default') return items;
  return [...items].sort((a, b) => {
    if (mode === 'seeders') return (b.seeders ?? -1) - (a.seeders ?? -1);
    if (mode === 'newest') return (b.publishedAtMs ?? 0) - (a.publishedAtMs ?? 0);
    if (mode === 'size') return (b.sizeBytes ?? 0) - (a.sizeBytes ?? 0);
    return 0;
  });
}

export async function searchSingleSource(
  source: SearchSourceConfig,
  query: string,
  options: {timeoutMs?: number; fetchImpl?: typeof fetch} = {},
): Promise<{items: SearchResultItem[]; status: SearchSourceStatus}> {
  const timeoutMs = options.timeoutMs ?? 8000;
  const fetchFn = options.fetchImpl ?? fetch;
  const url = buildSourceSearchUrl(source, query);
  const controller = typeof AbortController !== 'undefined' ? new AbortController() : null;
  const timer = controller ? setTimeout(() => controller.abort(), timeoutMs) : null;
  try {
    const response = await fetchFn(url, {
      method: 'GET',
      headers: {Accept: 'application/rss+xml, application/xml, application/json, text/xml'},
      ...(controller ? {signal: controller.signal} : {}),
    });
    if (!response.ok) {
      return {
        items: [],
        status: {sourceId: source.id, sourceName: source.name, ok: false, count: 0, error: `HTTP ${response.status}`},
      };
    }
    const MAX_SEARCH_RESPONSE_BYTES = 4 * 1024 * 1024;
    const contentLength = Number(response.headers?.get?.('content-length') ?? 0);
    if (Number.isFinite(contentLength) && contentLength > MAX_SEARCH_RESPONSE_BYTES) {
      return {
        items: [],
        status: {sourceId: source.id, sourceName: source.name, ok: false, count: 0, error: '搜索响应体积过大'},
      };
    }
    const text = await response.text();
    if (text.length > MAX_SEARCH_RESPONSE_BYTES) {
      return {
        items: [],
        status: {sourceId: source.id, sourceName: source.name, ok: false, count: 0, error: '搜索响应体积过大'},
      };
    }
    const validFeed = validateFeedResponseText(text, source.protocol);
    if (!validFeed.ok) {
      return {
        items: [],
        status: {sourceId: source.id, sourceName: source.name, ok: false, count: 0, error: validFeed.error},
      };
    }
    let items: SearchResultItem[];
    if (source.protocol === 'custom-json') {
      const json = JSON.parse(text);
      const list = source.jsonConfig ? readDeclarativeJsonPath(json, source.jsonConfig.itemsPath) : undefined;
      if (!Array.isArray(list)) {
        return {
          items: [],
          status: {sourceId: source.id, sourceName: source.name, ok: false, count: 0, error: 'JSON 搜索源返回格式异常'},
        };
      }
      items = parseCustomJsonResponse(json, source);
    } else {
      items = parseRssOrTorznabXml(text, source);
    }
    return {
      items,
      status: {sourceId: source.id, sourceName: source.name, ok: true, count: items.length},
    };
  } catch (err) {
    const msg = err instanceof Error && err.name === 'AbortError'
      ? '请求超时'
      : (err instanceof Error ? err.message : '搜索请求失败');
    return {
      items: [],
      status: {sourceId: source.id, sourceName: source.name, ok: false, count: 0, error: msg},
    };
  } finally {
    if (timer) clearTimeout(timer);
  }
}

export async function searchAcrossSources(
  query: string,
  sources: SearchSourceConfig[],
  options: {timeoutMs?: number; fetchImpl?: typeof fetch; sortMode?: SearchSortMode} = {},
): Promise<{items: SearchResultItem[]; statuses: SearchSourceStatus[]}> {
  const trimmed = query.trim();
  if (!trimmed) return {items: [], statuses: []};
  const enabled = sources.filter(s => s.enabled);
  const settled = await Promise.allSettled(
    enabled.map(source => searchSingleSource(source, trimmed, options)),
  );
  const merged: SearchResultItem[] = [];
  const statuses: SearchSourceStatus[] = [];
  const seenKeys = new Set<string>();

  for (let i = 0; i < settled.length; i += 1) {
    const res = settled[i];
    const source = enabled[i];
    if (res.status === 'fulfilled') {
      statuses.push(res.value.status);
      for (const item of res.value.items) {
        const dedupeKey = item.infoHash
          ? `hash:${item.infoHash}`
          : `url:${item.downloadUrl}`;
        if (seenKeys.has(dedupeKey)) continue;
        seenKeys.add(dedupeKey);
        merged.push(item);
      }
    } else {
      statuses.push({
        sourceId: source.id,
        sourceName: source.name,
        ok: false,
        count: 0,
        error: '源查询异常',
      });
    }
  }
  return {
    items: sortSearchResults(merged, options.sortMode ?? 'default'),
    statuses,
  };
}
