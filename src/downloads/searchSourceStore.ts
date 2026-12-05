import AsyncStorage from '@react-native-async-storage/async-storage';

import {deleteSecret, getSecret, setSecret} from '../settings/secureStore';
import type {JsonSelectorConfig, SearchProtocol, SearchSourceConfig} from './downloadTypes';

export const DOWNLOAD_SOURCES_STORAGE_KEY = '@orvex/download-sources/v1';
let writes: Promise<void> = Promise.resolve();

function sourceApiKeySecret(id: string): string {
  return `download.source.apiKey.${id}`;
}

function stripSourceApiKey(source: SearchSourceConfig): SearchSourceConfig {
  const copy = {...source};
  delete copy.apiKey;
  return copy;
}

const SAFE_PATH_SEGMENT = /^[a-zA-Z0-9_.\-[\]]+$/;

export const DEFAULT_PRESET_SOURCES: SearchSourceConfig[] = [
  {
    id: 'preset-mikan',
    name: 'Mikan 蜜柑计划',
    protocol: 'rss',
    urlTemplate: 'https://mikanani.me/RSS/Search?searchstr={query}',
    enabled: true,
    builtin: true,
  },
  {
    id: 'preset-nyaa',
    name: 'Nyaa Anime',
    protocol: 'rss',
    urlTemplate: 'https://nyaa.si/?page=rss&q={query}&c=1_0&f=0',
    enabled: true,
    builtin: true,
  },
  {
    id: 'preset-dmhy',
    name: '动漫花园 DMHY',
    protocol: 'rss',
    urlTemplate: 'https://share.dmhy.org/topics/rss/rss.xml?keyword={query}',
    enabled: true,
    builtin: true,
  },
];

export function isValidSourceUrlTemplate(raw: string): boolean {
  const trimmed = raw.trim();
  if (!trimmed || trimmed.length > 2048) return false;
  if (!/^https?:\/\//i.test(trimmed)) return false;
  if (/[\s\r\n<>"']/.test(trimmed)) return false;
  try {
    const check = new URL(trimmed.replace(/\{query\}/g, 'test'));
    return check.protocol === 'http:' || check.protocol === 'https:';
  } catch {
    return false;
  }
}

function validSelectorPath(path?: string): path is string {
  return Boolean(path && path.length <= 160 && SAFE_PATH_SEGMENT.test(path));
}

function sanitizeJsonConfig(raw: unknown): JsonSelectorConfig | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const obj = raw as Record<string, unknown>;
  const itemsPath = typeof obj.itemsPath === 'string' ? obj.itemsPath.trim() : '';
  const titlePath = typeof obj.titlePath === 'string' ? obj.titlePath.trim() : '';
  const downloadUrlPath = typeof obj.downloadUrlPath === 'string' ? obj.downloadUrlPath.trim() : '';
  if (!validSelectorPath(itemsPath) || !validSelectorPath(titlePath) || !validSelectorPath(downloadUrlPath)) {
    return undefined;
  }
  const optional = (key: keyof JsonSelectorConfig) => {
    const val = typeof obj[key] === 'string' ? (obj[key] as string).trim() : '';
    return validSelectorPath(val) ? val : undefined;
  };
  return {
    itemsPath,
    titlePath,
    downloadUrlPath,
    ...(optional('magnetUrlPath') ? {magnetUrlPath: optional('magnetUrlPath')} : {}),
    ...(optional('pageUrlPath') ? {pageUrlPath: optional('pageUrlPath')} : {}),
    ...(optional('sizePath') ? {sizePath: optional('sizePath')} : {}),
    ...(optional('seedersPath') ? {seedersPath: optional('seedersPath')} : {}),
    ...(optional('leechersPath') ? {leechersPath: optional('leechersPath')} : {}),
    ...(optional('publishedAtPath') ? {publishedAtPath: optional('publishedAtPath')} : {}),
    ...(optional('infoHashPath') ? {infoHashPath: optional('infoHashPath')} : {}),
  };
}

export function validateSearchSource(raw: unknown): SearchSourceConfig | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const obj = raw as Record<string, unknown>;
  const id = typeof obj.id === 'string' ? obj.id.trim() : '';
  const name = typeof obj.name === 'string' ? obj.name.trim() : '';
  const protocol = obj.protocol as SearchProtocol;
  const urlTemplate = typeof obj.urlTemplate === 'string' ? obj.urlTemplate.trim() : '';
  if (!id || !name || !['rss', 'torznab', 'custom-json'].includes(protocol)) return null;
  if (!isValidSourceUrlTemplate(urlTemplate)) return null;
  const jsonConfig = protocol === 'custom-json' ? sanitizeJsonConfig(obj.jsonConfig) : undefined;
  if (protocol === 'custom-json' && !jsonConfig) return null;
  const apiKey = typeof obj.apiKey === 'string' && obj.apiKey.trim().length > 0 ? obj.apiKey.trim() : undefined;
  return {
    id,
    name: name.slice(0, 64),
    protocol,
    urlTemplate,
    enabled: obj.enabled !== false,
    ...(obj.builtin === true ? {builtin: true} : {}),
    ...(apiKey ? {apiKey} : {}),
    ...(jsonConfig ? {jsonConfig} : {}),
  };
}

export function ensureUniqueSearchSourceIds(
  sources: SearchSourceConfig[],
  existing: SearchSourceConfig[] = [],
): SearchSourceConfig[] {
  const seen = new Set(existing.map(s => s.id));
  return sources.map((src, idx) => {
    let candidateId = src.id;
    if (seen.has(candidateId)) {
      let suffix = 1;
      const base = candidateId.startsWith('builtin-') ? `custom-${candidateId}` : candidateId;
      while (seen.has(`${base}-${suffix}`)) suffix += 1;
      candidateId = `${base}-${suffix}`;
    } else if (src.builtin !== true && existing.some(e => e.id === candidateId) && idx >= 0) {
      candidateId = `${candidateId}-${Date.now()}-${idx}`;
    }
    seen.add(candidateId);
    return candidateId === src.id ? src : {...src, id: candidateId, builtin: false};
  });
}

export function parseCustomSourcesJson(rawJson: string): {ok: true; sources: SearchSourceConfig[]} | {ok: false; error: string} {
  let parsed: unknown;
  try {
    parsed = JSON.parse(rawJson);
  } catch {
    return {ok: false, error: 'JSON 格式无效，请检查括号与引号'};
  }
  const list = Array.isArray(parsed) ? parsed : [parsed];
  const validated: SearchSourceConfig[] = [];
  for (let i = 0; i < list.length; i += 1) {
    const item = list[i];
    if (item && typeof item === 'object' && !Array.isArray(item)) {
      const candidate = validateSearchSource({
        ...(item as Record<string, unknown>),
        id: typeof (item as Record<string, unknown>).id === 'string'
          ? (item as Record<string, unknown>).id
          : `custom-${Date.now()}-${i}`,
        builtin: false,
      });
      if (candidate) validated.push(candidate);
    }
  }
  if (validated.length === 0) {
    return {ok: false, error: '未找到有效的搜索源配置（需包含 name、protocol、http(s) urlTemplate 及合法字段规则）'};
  }
  return {ok: true, sources: validated};
}

export async function loadSearchSources(): Promise<SearchSourceConfig[]> {
  await writes.catch(() => undefined);
  let sources: SearchSourceConfig[];
  let hasPlaintextApiKeys = false;
  try {
    const raw = await AsyncStorage.getItem(DOWNLOAD_SOURCES_STORAGE_KEY);
    if (!raw) {
      sources = DEFAULT_PRESET_SOURCES.map(item => ({...item}));
    } else {
      const parsed = JSON.parse(raw);
      if (!Array.isArray(parsed)) {
        sources = DEFAULT_PRESET_SOURCES.map(item => ({...item}));
      } else {
        const validated = parsed.map(validateSearchSource).filter((item): item is SearchSourceConfig => item !== null);
        if (validated.length === 0) {
          sources = DEFAULT_PRESET_SOURCES.map(item => ({...item}));
        } else {
          hasPlaintextApiKeys = validated.some(item => Boolean(item.apiKey));
          const byId = new Map(validated.map(item => [item.id, item]));
          for (const preset of DEFAULT_PRESET_SOURCES) {
            if (!byId.has(preset.id)) validated.push({...preset});
          }
          sources = validated;
        }
      }
    }
  } catch {
    sources = DEFAULT_PRESET_SOURCES.map(item => ({...item}));
  }

  if (hasPlaintextApiKeys) {
    const migrate = writes.catch(() => undefined).then(async () => {
      await Promise.all(
        sources
          .filter(s => Boolean(s.apiKey))
          .map(s => setSecret(sourceApiKeySecret(s.id), s.apiKey!)),
      );
      await AsyncStorage.setItem(
        DOWNLOAD_SOURCES_STORAGE_KEY,
        JSON.stringify(sources.map(stripSourceApiKey)),
      );
    });
    writes = migrate;
    await migrate;
  }

  return Promise.all(
    sources.map(async s => {
      const stored = await getSecret(sourceApiKeySecret(s.id));
      const apiKey = stored ?? s.apiKey;
      return apiKey ? {...s, apiKey} : stripSourceApiKey(s);
    }),
  );
}

export async function saveSearchSources(sources: SearchSourceConfig[]): Promise<SearchSourceConfig[]> {
  const deduped: SearchSourceConfig[] = [];
  const usedIds = new Set<string>();
  for (const rawItem of sources) {
    const valid = validateSearchSource(rawItem);
    if (!valid) continue;
    let id = valid.id;
    if (usedIds.has(id)) {
      let suffix = 1;
      while (usedIds.has(`${id}-${suffix}`)) suffix += 1;
      id = `${id}-${suffix}`;
    }
    usedIds.add(id);
    deduped.push(id === valid.id ? valid : {...valid, id, builtin: false});
  }
  const sanitized = deduped;
  const write = writes.catch(() => undefined).then(async () => {
    const rawPrev = await AsyncStorage.getItem(DOWNLOAD_SOURCES_STORAGE_KEY);
    let prevIds: string[] = [];
    if (rawPrev) {
      try {
        const parsed = JSON.parse(rawPrev);
        if (Array.isArray(parsed)) {
          prevIds = parsed
            .map(validateSearchSource)
            .filter((item): item is SearchSourceConfig => item !== null)
            .map(item => item.id);
        }
      } catch {
        prevIds = [];
      }
    }
    const nextIds = new Set(sanitized.map(item => item.id));
    await Promise.all([
      ...prevIds.filter(id => !nextIds.has(id)).map(id => deleteSecret(sourceApiKeySecret(id))),
      ...sanitized.map(item =>
        item.apiKey ? setSecret(sourceApiKeySecret(item.id), item.apiKey) : deleteSecret(sourceApiKeySecret(item.id)),
      ),
    ]);
    await AsyncStorage.setItem(
      DOWNLOAD_SOURCES_STORAGE_KEY,
      JSON.stringify(sanitized.map(stripSourceApiKey)),
    );
  });
  writes = write;
  await write;
  return sanitized;
}

export async function resetDefaultSearchSources(): Promise<SearchSourceConfig[]> {
  const defaults = DEFAULT_PRESET_SOURCES.map(item => ({...item}));
  await saveSearchSources(defaults);
  return defaults;
}
