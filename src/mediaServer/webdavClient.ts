import {MediaServerApiError, type EmbyJellyfinClientOptions} from './embyJellyfinClient';
import {normalizeMediaServerBaseUrl} from './mediaServerStore';
import type {
  MediaServerConfig,
  RemoteTreeEntry,
  RemoteTreeSubtitleEntry,
} from './mediaServerTypes';
import {
  attachMatchedSubtitlesToTreeEntries,
  isRemoteSubtitleFilename,
  isRemoteVideoFilename,
  normalizeRemoteTreePath,
  sortTreeEntries,
} from './remoteTreeMediaUtils';

const DEFAULT_TIMEOUT_MS = 12_000;
const PROPFIND_BODY = `<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:">
  <d:prop>
    <d:displayname/>
    <d:resourcetype/>
    <d:getcontentlength/>
    <d:getlastmodified/>
  </d:prop>
</d:propfind>`;

/* eslint-disable no-bitwise */
function encodeUtf8Bytes(str: string): number[] {
  const bytes: number[] = [];
  for (let i = 0; i < str.length; i += 1) {
    let code = str.charCodeAt(i);
    if (code >= 0xd800 && code <= 0xdbff && i + 1 < str.length) {
      const next = str.charCodeAt(i + 1);
      if (next >= 0xdc00 && next <= 0xdfff) {
        code = ((code - 0xd800) << 10) + (next - 0xdc00) + 0x10000;
        i += 1;
      }
    }
    if (code < 0x80) {
      bytes.push(code);
    } else if (code < 0x800) {
      bytes.push(0xc0 | (code >> 6), 0x80 | (code & 0x3f));
    } else if (code < 0x10000) {
      bytes.push(0xe0 | (code >> 12), 0x80 | ((code >> 6) & 0x3f), 0x80 | (code & 0x3f));
    } else {
      bytes.push(
        0xf0 | (code >> 18),
        0x80 | ((code >> 12) & 0x3f),
        0x80 | ((code >> 6) & 0x3f),
        0x80 | (code & 0x3f),
      );
    }
  }
  return bytes;
}

const BASE64_ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

export function encodeBase64Utf8(input: string): string {
  const bytes = encodeUtf8Bytes(input);
  let out = '';
  for (let i = 0; i < bytes.length; i += 3) {
    const b0 = bytes[i];
    const has1 = i + 1 < bytes.length;
    const has2 = i + 2 < bytes.length;
    const b1 = has1 ? bytes[i + 1] : 0;
    const b2 = has2 ? bytes[i + 2] : 0;
    const triplet = (b0 << 16) | (b1 << 8) | b2;
    out += BASE64_ALPHABET[(triplet >> 18) & 0x3f];
    out += BASE64_ALPHABET[(triplet >> 12) & 0x3f];
    out += has1 ? BASE64_ALPHABET[(triplet >> 6) & 0x3f] : '=';
    out += has2 ? BASE64_ALPHABET[triplet & 0x3f] : '=';
  }
  return out;
}
/* eslint-enable no-bitwise */

export function buildWebdavBasicAuthHeader(username?: string, password?: string): string | undefined {
  if (!username && !password) return undefined;
  return `Basic ${encodeBase64Utf8(`${username ?? ''}:${password ?? ''}`)}`;
}

function decodeXmlEntities(text: string): string {
  return text
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;|&apos;/g, "'");
}

function extractFirstTagText(xml: string, localName: string): string | undefined {
  const re = new RegExp(`<(?:[A-Za-z0-9_-]+:)?${localName}\\b[^>]*>([\\s\\S]*?)<\\/(?:[A-Za-z0-9_-]+:)?${localName}>`, 'i');
  const match = xml.match(re);
  if (!match) return undefined;
  const cleaned = decodeXmlEntities(match[1].replace(/<[^>]+>/g, '').trim());
  return cleaned || undefined;
}

function encodeWebdavRelativePath(relPath: string): string {
  const segments = relPath
    .replace(/\\/g, '/')
    .split('/')
    .filter(seg => seg.length > 0 && seg !== '.' && seg !== '..');
  return segments.length === 0 ? '' : `/${segments.map(seg => encodeURIComponent(seg)).join('/')}`;
}

function safeDecodeURIComponent(segment: string): string {
  try {
    return decodeURIComponent(segment);
  } catch {
    return segment;
  }
}

function parseHrefToRelativePath(hrefRaw: string, baseUrl: string): string | null {
  const trimmed = decodeXmlEntities(hrefRaw).trim();
  if (!trimmed) return null;
  let basePath = '';
  let hrefPath = '';
  try {
    const parsedBase = new URL(baseUrl);
    basePath = parsedBase.pathname.replace(/\/+$/, '');
    const parsedHref = new URL(trimmed, parsedBase);
    hrefPath = parsedHref.pathname;
  } catch {
    hrefPath = trimmed;
  }
  const decodedBaseSegments = basePath
    .split('/')
    .filter(Boolean)
    .map(safeDecodeURIComponent);
  const decodedHrefSegments = hrefPath
    .split('/')
    .filter(Boolean)
    .map(safeDecodeURIComponent);

  let relSegments = decodedHrefSegments;
  if (
    decodedBaseSegments.length > 0 &&
    decodedHrefSegments.length >= decodedBaseSegments.length &&
    decodedBaseSegments.every((seg, i) => decodedHrefSegments[i] === seg)
  ) {
    relSegments = decodedHrefSegments.slice(decodedBaseSegments.length);
  }
  const cleanSegments = relSegments.filter(seg => seg.length > 0 && seg !== '.' && seg !== '..');
  return cleanSegments.length === 0 ? '/' : `/${cleanSegments.join('/')}`;
}

export function parseWebdavMultistatusXml(
  xml: string,
  baseUrl: string,
  currentDirPath: string,
): RemoteTreeEntry[] {
  const normalizedCurrent = normalizeRemoteTreePath(currentDirPath);
  const responseRe = /<(?:[A-Za-z0-9_-]+:)?response\b[^>]*>([\s\S]*?)<\/(?:[A-Za-z0-9_-]+:)?response>/gi;
  const entries: RemoteTreeEntry[] = [];
  const subtitles: RemoteTreeSubtitleEntry[] = [];
  const seenPaths = new Set<string>();

  let match: RegExpExecArray | null;
  while ((match = responseRe.exec(xml)) !== null) {
    const block = match[1];
    const href = extractFirstTagText(block, 'href');
    if (!href) continue;
    const relPath = parseHrefToRelativePath(href, baseUrl);
    if (!relPath || relPath === normalizedCurrent || seenPaths.has(relPath)) continue;
    seenPaths.add(relPath);

    const resourceTypeMatch = block.match(
      /<(?:[A-Za-z0-9_-]+:)?resourcetype\b[^>]*>([\s\S]*?)<\/(?:[A-Za-z0-9_-]+:)?resourcetype>/i,
    );
    const resourceInner = resourceTypeMatch?.[1] ?? '';
    const isDir =
      /<(?:[A-Za-z0-9_-]+:)?collection\b/i.test(resourceInner) ||
      href.trim().endsWith('/');

    const displayName = extractFirstTagText(block, 'displayname');
    const pathLeaf = relPath.split('/').filter(Boolean).pop() ?? '';
    const name = (pathLeaf || displayName || '').trim();
    if (!name) continue;

    const lengthRaw = extractFirstTagText(block, 'getcontentlength');
    const size = lengthRaw && Number.isFinite(Number(lengthRaw)) ? Math.max(0, Number(lengthRaw)) : 0;
    const modRaw = extractFirstTagText(block, 'getlastmodified');
    const parsedMod = modRaw ? Date.parse(modRaw) : NaN;
    const modifiedMs = Number.isFinite(parsedMod) ? parsedMod : undefined;

    if (!isDir && isRemoteSubtitleFilename(name)) {
      subtitles.push({
        name,
        path: relPath,
        url: buildCleanWebdavUrl(baseUrl, relPath),
      });
      continue;
    }

    const isVideo = !isDir && isRemoteVideoFilename(name);
    entries.push({
      id: relPath,
      name,
      path: relPath,
      isDir,
      size,
      ...(modifiedMs !== undefined ? {modifiedMs} : {}),
      isVideo,
    });
  }

  return sortTreeEntries(attachMatchedSubtitlesToTreeEntries(entries, subtitles));
}

function buildCleanWebdavUrl(baseUrl: string, filePath: string): string {
  const cleanBase = baseUrl.replace(/\/+$/, '');
  const encodedRel = encodeWebdavRelativePath(filePath);
  return `${cleanBase}${encodedRel || '/'}`;
}

export class WebdavClient {
  private readonly fetcher: typeof fetch;
  private readonly timeoutMs: number;

  constructor(options: EmbyJellyfinClientOptions = {}) {
    this.fetcher = options.fetcher ?? fetch;
    this.timeoutMs = options.timeoutMs ?? DEFAULT_TIMEOUT_MS;
  }

  private async propfind(
    baseUrl: string,
    relPath: string,
    depth: '0' | '1',
    username?: string,
    password?: string,
    signal?: AbortSignal,
  ): Promise<string> {
    const cleanBase = normalizeMediaServerBaseUrl(baseUrl);
    if (!cleanBase) {
      throw new MediaServerApiError('WebDAV 服务器地址无效。', 'invalidResponse');
    }
    const normalizedPath = normalizeRemoteTreePath(relPath);
    const targetUrl =
      normalizedPath === '/'
        ? `${cleanBase}/`
        : `${cleanBase}${encodeWebdavRelativePath(normalizedPath)}/`;
    const authHeader = buildWebdavBasicAuthHeader(username, password);
    const controller = new AbortController();
    const onExternalAbort = () => controller.abort();
    if (signal) {
      if (signal.aborted) controller.abort();
      else signal.addEventListener('abort', onExternalAbort, {once: true});
    }
    const timer = setTimeout(() => controller.abort(), this.timeoutMs);

    try {
      const res = await this.fetcher(targetUrl, {
        method: 'PROPFIND',
        headers: {
          Depth: depth,
          'Content-Type': 'application/xml; charset=utf-8',
          ...(authHeader ? {Authorization: authHeader} : {}),
        },
        body: PROPFIND_BODY,
        signal: controller.signal,
      });
      if (res.status === 401 || res.status === 403) {
        throw new MediaServerApiError('WebDAV 用户名或密码认证失败。', 'unauthorized', res.status);
      }
      if (res.status === 404) {
        throw new MediaServerApiError('WebDAV 目标路径不存在。', 'notFound', res.status);
      }
      if (!res.ok) {
        throw new MediaServerApiError(`WebDAV 请求失败（HTTP ${res.status}）`, 'unavailable', res.status);
      }
      return await res.text();
    } catch (err) {
      if (err instanceof MediaServerApiError) throw err;
      if (signal?.aborted) {
        throw new MediaServerApiError('请求已取消。', 'cancelled');
      }
      if (err instanceof Error && err.name === 'AbortError') {
        throw new MediaServerApiError('连接 WebDAV 超时。', 'timeout');
      }
      throw new MediaServerApiError(
        err instanceof Error ? err.message : '无法连接 WebDAV 服务器。',
        'network',
      );
    } finally {
      clearTimeout(timer);
      signal?.removeEventListener('abort', onExternalAbort);
    }
  }

  async testConnection(
    config: Pick<MediaServerConfig, 'baseUrl' | 'username' | 'accessToken' | 'rootPath'>,
    signal?: AbortSignal,
  ): Promise<{serverName: string; version: string}> {
    const rootPath = normalizeRemoteTreePath(config.rootPath);
    try {
      await this.propfind(config.baseUrl, rootPath, '0', config.username, config.accessToken, signal);
    } catch (err) {
      if (err instanceof MediaServerApiError && (err.kind === 'unauthorized' || err.kind === 'cancelled')) {
        throw err;
      }
      // Some WebDAV servers reject Depth: 0; fall back to Depth: 1.
      await this.propfind(config.baseUrl, rootPath, '1', config.username, config.accessToken, signal);
    }
    return {serverName: 'WebDAV', version: 'WebDAV'};
  }

  async listDirectory(
    server: MediaServerConfig,
    dirPath: string,
    signal?: AbortSignal,
  ): Promise<RemoteTreeEntry[]> {
    const normalizedDir = normalizeRemoteTreePath(dirPath);
    const xml = await this.propfind(
      server.baseUrl,
      normalizedDir,
      '1',
      server.username,
      server.accessToken,
      signal,
    );
    return parseWebdavMultistatusXml(xml, server.baseUrl, normalizedDir);
  }

  /** Construct a clean credential-free HTTP(S) URL for a WebDAV file. */
  buildWebdavFileUrl(server: MediaServerConfig, filePath: string): string {
    return buildCleanWebdavUrl(server.baseUrl, normalizeRemoteTreePath(filePath));
  }
}
