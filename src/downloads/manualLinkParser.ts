import type {ManualLinkParseResult} from './downloadTypes';

const MAGNET_HASH_RE = /(?:^|[?&])xt=urn:btih:([a-fA-F0-9]{40}|[a-zA-Z2-7]{32})(?:&|$)/i;
const MAGNET_NAME_RE = /(?:^|[?&])dn=([^&]+)/i;

export function extractInfoHashFromMagnet(uri: string): string | undefined {
  const match = uri.match(MAGNET_HASH_RE);
  return match ? match[1].toLowerCase() : undefined;
}

function decodeTitleHint(raw: string): string | undefined {
  try {
    const decoded = decodeURIComponent(raw.replace(/\+/g, ' ')).trim();
    return decoded.length > 0 ? decoded : undefined;
  } catch {
    return raw.trim() || undefined;
  }
}

export function parseManualDownloadInput(rawInput: string): ManualLinkParseResult {
  const trimmed = rawInput.trim();
  if (!trimmed) {
    return {ok: false, error: '请输入磁力链接或 HTTP(S) 下载地址'};
  }

  if (/^magnet:/i.test(trimmed)) {
    const infoHash = extractInfoHashFromMagnet(trimmed);
    if (!infoHash) {
      return {ok: false, error: '磁力链接缺少有效的 urn:btih 特征哈希'};
    }
    const nameMatch = trimmed.match(MAGNET_NAME_RE);
    const titleHint = nameMatch ? decodeTitleHint(nameMatch[1]) : undefined;
    return {
      ok: true,
      kind: 'magnet',
      uri: trimmed,
      infoHash,
      ...(titleHint ? {titleHint} : {}),
    };
  }

  if (/^https?:\/\//i.test(trimmed)) {
    let parsed: URL;
    try {
      parsed = new URL(trimmed);
    } catch {
      return {ok: false, error: 'HTTP(S) 链接格式无效'};
    }
    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
      return {ok: false, error: '仅支持 http://、https:// 或 magnet: 协议'};
    }
    const lastSeg = parsed.pathname.split('/').filter(Boolean).pop();
    const titleHint = lastSeg ? decodeTitleHint(lastSeg) : undefined;
    if (/\.torrent(?:$|[?#])/i.test(trimmed)) {
      return {
        ok: true,
        kind: 'torrent',
        uri: trimmed,
        ...(titleHint ? {titleHint} : {}),
      };
    }
    if (/\.m3u8(?:$|[?#])/i.test(trimmed)) {
      return {
        ok: true,
        kind: 'hls',
        uri: trimmed,
        ...(titleHint ? {titleHint} : {}),
      };
    }
    const hasMediaExt = /\.(?:mp4|mkv|m4v|mov|avi|ts|m2ts|webm|flv|wmv|zip|rar|7z)(?:$|[?#])/i.test(parsed.pathname);
    const likelyWebPage = !hasMediaExt && (/\.html?(?:$|[?#])/i.test(parsed.pathname) || parsed.pathname === '/' || !parsed.pathname.includes('.'));
    return {
      ok: true,
      kind: 'http',
      uri: trimmed,
      ...(titleHint ? {titleHint} : {}),
      ...(likelyWebPage ? {likelyWebPage: true} : {}),
    };
  }

  return {ok: false, error: '不支持的链接协议（仅支持 magnet:? 与 http(s)://）'};
}
