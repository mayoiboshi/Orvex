import type {
  ExtractedMediaResult,
  ExtractorHint,
  RemoteBackendConfig,
} from './downloadTypes';
import {getOpenListFileDirectUrl} from './remoteRpcClient';

const MAX_EXTRACTOR_RESPONSE_BYTES = 4 * 1024 * 1024;

function isLoopbackOrLinkLocalHost(hostname: string): boolean {
  const host = hostname.replace(/^\[|\]$/g, '').toLowerCase();
  if (host === 'localhost' || host === '::1' || host === '0.0.0.0' || host.endsWith('.localhost')) {
    return true;
  }
  return /^127\./.test(host) || /^169\.254\./.test(host);
}

function isSafeHttpUrl(raw: string): boolean {
  try {
    const parsed = new URL(raw);
    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') return false;
    return !isLoopbackOrLinkLocalHost(parsed.hostname);
  } catch {
    return false;
  }
}

function resolveCandidateUrl(raw: string, baseUrl: string): string | undefined {
  const cleaned = raw.replace(/\\\//g, '/').replace(/&amp;/g, '&').trim();
  if (!cleaned) return undefined;
  try {
    const resolved = new URL(cleaned, baseUrl).toString();
    return isSafeHttpUrl(resolved) ? resolved : undefined;
  } catch {
    return undefined;
  }
}

function decodeTitle(raw?: string): string | undefined {
  if (!raw) return undefined;
  const cleaned = raw.replace(/<[^>]*>/g, '').replace(/\s+/g, ' ').trim();
  return cleaned.length > 0 ? cleaned.slice(0, 120) : undefined;
}

/**
 * Clean-room, eval-free media URL sniffer for anime streaming pages (M3U8 & direct MP4/MKV).
 */
export async function extractFromHtmlMediaPage(
  pageUrl: string,
  fetchImpl: typeof fetch = fetch,
): Promise<ExtractedMediaResult> {
  if (!isSafeHttpUrl(pageUrl)) {
    throw new Error('仅支持提取 http:// 或 https:// 网页链接');
  }
  const controller = typeof AbortController !== 'undefined' ? new AbortController() : null;
  const timer = controller ? setTimeout(() => controller.abort(), 10000) : null;
  let html: string;
  try {
    const res = await fetchImpl(pageUrl, {
      method: 'GET',
      headers: {
        Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        Referer: pageUrl,
      },
      ...(controller ? {signal: controller.signal} : {}),
    });
    if (!res.ok) {
      throw new Error(`网页请求失败（HTTP ${res.status}）`);
    }
    const contentLength = Number(res.headers?.get?.('content-length') ?? 0);
    if (Number.isFinite(contentLength) && contentLength > MAX_EXTRACTOR_RESPONSE_BYTES) {
      throw new Error('网页响应体积过大，已拒绝提取');
    }
    const rawHtml = await res.text();
    if (rawHtml.length > MAX_EXTRACTOR_RESPONSE_BYTES) {
      throw new Error('网页响应体积过大，已拒绝提取');
    }
    html = rawHtml;
  } finally {
    if (timer) clearTimeout(timer);
  }

  const titleMatch = html.match(/<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']+)["']/i) ||
    html.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
  const titleHint = decodeTitle(titleMatch?.[1]);

  const hlsPatterns = [
    /<source[^>]+src=["']([^"']+\.m3u8[^"']*)["']/i,
    /<video[^>]+src=["']([^"']+\.m3u8[^"']*)["']/i,
    /<meta[^>]+property=["']og:video(?::url)?["'][^>]+content=["']([^"']+\.m3u8[^"']*)["']/i,
    /["']((?:https?:\\?\/\\?\/|\/)[^"'\s<>]+\.m3u8(?:\?[^"'\s<>]*)?)["']/i,
  ];
  for (const re of hlsPatterns) {
    const m = html.match(re);
    const resolved = m?.[1] ? resolveCandidateUrl(m[1], pageUrl) : undefined;
    if (resolved) {
      return {
        kind: 'hls',
        uri: resolved,
        titleHint: titleHint ? `${titleHint}.ts` : undefined,
        headers: {Referer: pageUrl},
        extractorHint: {extractorId: 'html-sniffer', pageUrl},
      };
    }
  }

  const directPatterns = [
    /<meta[^>]+property=["']og:video(?::url)?["'][^>]+content=["']([^"']+)["']/i,
    /<source[^>]+src=["']([^"']+\.(?:mp4|mkv|webm|m4v)[^"']*)["']/i,
    /<video[^>]+src=["']([^"']+\.(?:mp4|mkv|webm|m4v)[^"']*)["']/i,
    /["']((?:https?:\\?\/\\?\/|\/)[^"'\s<>]+\.(?:mp4|mkv|webm|m4v)(?:\?[^"'\s<>]*)?)["']/i,
  ];
  for (const re of directPatterns) {
    const m = html.match(re);
    const resolved = m?.[1] ? resolveCandidateUrl(m[1], pageUrl) : undefined;
    if (resolved) {
      return {
        kind: 'http',
        uri: resolved,
        titleHint,
        headers: {Referer: pageUrl},
        extractorHint: {extractorId: 'html-sniffer', pageUrl},
      };
    }
  }

  throw new Error('未在该网页中检测到可下载的 .m3u8 或视频直链');
}

export async function extractFromOpenListFile(
  backend: RemoteBackendConfig,
  remotePath: string,
  fetchImpl: typeof fetch = fetch,
): Promise<ExtractedMediaResult> {
  const detail = await getOpenListFileDirectUrl(backend, remotePath, fetchImpl);
  if (!isSafeHttpUrl(detail.rawUrl)) {
    throw new Error('OpenList 返回了无效的直链地址');
  }
  const kind: 'http' | 'hls' = /\.m3u8(?:$|[?#])/i.test(detail.rawUrl) ? 'hls' : 'http';
  return {
    kind,
    uri: detail.rawUrl,
    titleHint: detail.name,
    ...(detail.headers ? {headers: detail.headers} : {}),
    extractorHint: {
      extractorId: 'openlist',
      backendId: backend.id,
      remotePath,
    },
  };
}

/** Re-runs idempotent URL extraction for automatic Relink on 403/410 expiry. */
export async function runIdempotentExtract(
  hint: ExtractorHint,
  backends: RemoteBackendConfig[],
  fetchImpl: typeof fetch = fetch,
): Promise<ExtractedMediaResult> {
  if (hint.extractorId === 'html-sniffer') {
    return extractFromHtmlMediaPage(hint.pageUrl, fetchImpl);
  }
  const backend = backends.find(b => b.id === hint.backendId);
  if (!backend) {
    throw new Error('未找到对应的 OpenList 后端配置，无法自动刷新直链');
  }
  return extractFromOpenListFile(backend, hint.remotePath, fetchImpl);
}
