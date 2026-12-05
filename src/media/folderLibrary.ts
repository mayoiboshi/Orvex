import AsyncStorage from '@react-native-async-storage/async-storage';
import { naturalCompare } from './naturalCompare';

export { naturalCompare };

export type FolderRootV1 = {
  id: string;
  name: string;
  /** Opaque, base64 encoded Apple security-scoped bookmark. */
  grant: string;
  identity?: string;
  canonicalIdentity?: string;
  scannedAtMs?: number;
  issue?: string;
};

export type FolderEntryV1 = {
  /** Transient catalog join; entry identity remains independent. */
  mediaId?: string;
  id: string;
  rootId: string;
  /** Root-relative path; never an absolute filesystem path. */
  path: string;
  directory: boolean;
  identity?: string;
  canonicalIdentity?: string;
  size: number;
  modifiedAtMs: number;
  available: boolean;
};

export type FolderLibraryV1 = {
  schemaVersion: 1;
  roots: FolderRootV1[];
  entries: FolderEntryV1[];
};

export type ScannedFolderEntry = {
  name: string;
  directory: boolean;
  identity?: string;
  canonicalIdentity?: string;
  size?: number;
  modifiedAtMs?: number;
  error?: string;
};

export type RecursiveFolderScan = {
  entries: Array<{path: string; raw: ScannedFolderEntry}>;
  failedPaths: string[];
  foldersScanned: number;
  cancelled: boolean;
};

export type FolderListOperation = (handle: string, path: string) => Promise<ScannedFolderEntry[]>;

const FOLDER_LIBRARY_KEY = '@orvex/folders/v1';
const FOLDER_LIBRARY_BACKUP_KEY = '@orvex/folders/v1.backup';
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
let writeQueue: Promise<void> = Promise.resolve();

export const emptyFolderLibrary = (): FolderLibraryV1 => ({
  schemaVersion: 1,
  roots: [],
  entries: [],
});

export function validFolderRelativePath(value: unknown, allowEmpty = false): value is string {
  if (typeof value !== 'string') return false;
  if (value.length === 0) return allowEmpty;
  if (value.length > 4096 || value.startsWith('/') || value.includes('\\')) return false;
  return value.split('/').every(part =>
    part.length > 0 && part !== '.' && part !== '..' && !/[\p{Cc}]/u.test(part),
  );
}

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function validRoot(value: unknown): value is FolderRootV1 {
  return isObject(value) &&
    UUID_PATTERN.test(String(value.id ?? '')) &&
    typeof value.name === 'string' && value.name.length > 0 &&
    typeof value.grant === 'string' && value.grant.length > 0 &&
    (value.identity === undefined || typeof value.identity === 'string') &&
    (value.canonicalIdentity === undefined || typeof value.canonicalIdentity === 'string') &&
    (value.scannedAtMs === undefined || Number.isFinite(value.scannedAtMs)) &&
    (value.issue === undefined || typeof value.issue === 'string');
}

function validEntry(value: unknown, rootIds: Set<string>): value is FolderEntryV1 {
  return isObject(value) &&
    UUID_PATTERN.test(String(value.id ?? '')) &&
    typeof value.rootId === 'string' && rootIds.has(value.rootId) &&
    validFolderRelativePath(value.path) &&
    typeof value.directory === 'boolean' &&
    (value.identity === undefined || typeof value.identity === 'string') &&
    (value.canonicalIdentity === undefined || typeof value.canonicalIdentity === 'string') &&
    Number.isFinite(value.size) && (value.size as number) >= 0 &&
    Number.isFinite(value.modifiedAtMs) && (value.modifiedAtMs as number) >= 0 &&
    typeof value.available === 'boolean';
}

/** Bad individual rows are isolated; roots and entries are never merged by title. */
export function parseFolderLibrary(value: unknown): FolderLibraryV1 {
  if (!isObject(value) || value.schemaVersion !== 1) return emptyFolderLibrary();
  const rootsById = new Map<string, FolderRootV1>();
  if (Array.isArray(value.roots)) {
    for (const candidate of value.roots) {
      if (!validRoot(candidate)) continue;
      rootsById.set(candidate.id, {
        id: candidate.id,
        name: candidate.name,
        grant: candidate.grant,
        ...(candidate.identity === undefined ? {} : {identity: candidate.identity}),
        ...(typeof candidate.canonicalIdentity === 'string' ? {canonicalIdentity: candidate.canonicalIdentity} : {}),
        ...(candidate.scannedAtMs === undefined ? {} : {scannedAtMs: candidate.scannedAtMs as number}),
        ...(candidate.issue === undefined ? {} : {issue: candidate.issue}),
      });
    }
  }
  const rootIds = new Set(rootsById.keys());
  const entriesById = new Map<string, FolderEntryV1>();
  if (Array.isArray(value.entries)) {
    for (const candidate of value.entries) {
      if (!validEntry(candidate, rootIds)) continue;
      const entry: FolderEntryV1 = {
        id: candidate.id,
        rootId: candidate.rootId,
        path: candidate.path,
        directory: candidate.directory,
        size: Math.floor(candidate.size as number),
        modifiedAtMs: Math.floor(candidate.modifiedAtMs as number),
        available: candidate.available,
        ...(candidate.identity === undefined ? {} : {identity: candidate.identity}),
        ...(typeof candidate.canonicalIdentity === 'string' ? {canonicalIdentity: candidate.canonicalIdentity} : {}),
      };
      entriesById.set(`${entry.rootId}:${entry.id}`, entry);
    }
  }
  return {
    schemaVersion: 1,
    roots: [...rootsById.values()],
    entries: [...entriesById.values()],
  };
}

function parseStoredFolderLibrary(raw: string | null): FolderLibraryV1 | undefined {
  if (raw === null) return undefined;
  try {
    const value: unknown = JSON.parse(raw);
    if (!isObject(value) || value.schemaVersion !== 1 ||
        !Array.isArray(value.roots) || !Array.isArray(value.entries)) return undefined;
    return parseFolderLibrary(value);
  } catch {
    return undefined;
  }
}

export async function loadFolderLibrary(): Promise<FolderLibraryV1> {
  const read = writeQueue.catch(() => undefined).then(async () => {
    const raw = await AsyncStorage.getItem(FOLDER_LIBRARY_KEY);
    const primary = parseStoredFolderLibrary(raw);
    if (primary) return primary;
    const backup = parseStoredFolderLibrary(await AsyncStorage.getItem(FOLDER_LIBRARY_BACKUP_KEY));
    return backup ?? emptyFolderLibrary();
  });
  writeQueue = read.then(() => undefined, () => undefined);
  return read;
}

export async function saveFolderLibrary(state: FolderLibraryV1): Promise<void> {
  const snapshot = JSON.stringify(parseFolderLibrary(state));
  const write = writeQueue
    .catch(() => undefined)
    .then(async () => {
      const raw = await AsyncStorage.getItem(FOLDER_LIBRARY_KEY);
      if (raw !== null) {
        let existing: unknown;
        try {
          existing = JSON.parse(raw) as unknown;
        } catch {
          existing = null;
        }
        if (isObject(existing) && existing.schemaVersion !== 1) {
          throw new Error('Folder library uses an unsupported schema; refusing to overwrite it.');
        }
      }
      const current = parseStoredFolderLibrary(raw);
      // Never replace the only recoverable copy with a corrupt/unknown primary.
      if (current) {
        await AsyncStorage.setItem(FOLDER_LIBRARY_BACKUP_KEY, JSON.stringify(current));
      }
      await AsyncStorage.setItem(FOLDER_LIBRARY_KEY, snapshot);
    });
  writeQueue = write;
  await write;
}

export function folderMediaRelativeId(rootId: string, entryId: string): string {
  return `Folders/${rootId}/${entryId}`;
}

export function findExistingFolderRoot(
  roots: FolderRootV1[],
  selection: {grant: string; identity?: string},
): FolderRootV1 | undefined {
  return roots.find(root => selection.identity && root.identity
    ? selection.identity === root.identity
    : selection.grant === root.grant,
  );
}

/** Matches the app-managed downloads root strictly by stable identity or exact bookmark grant, never by display name. */
export function findManagedDownloadsRoot(
  roots: FolderRootV1[],
  selection: {grant: string; managedGrant?: string; identity?: string},
): FolderRootV1 | undefined {
  if (selection.identity) {
    const byIdentity = roots.find(root => root.identity === selection.identity);
    if (byIdentity) return byIdentity;
    return roots.find(
      root =>
        !root.identity &&
        (root.grant === selection.grant ||
          (selection.managedGrant !== undefined && root.grant === selection.managedGrant)),
    );
  }
  return roots.find(
    root =>
      root.grant === selection.grant ||
      (selection.managedGrant !== undefined && root.grant === selection.managedGrant),
  );
}

export function canReauthorizeFolderRoot(
  root: FolderRootV1,
  selection: {grant: string; identity?: string},
): boolean {
  return root.identity && selection.identity
    ? root.identity === selection.identity
    : root.grant === selection.grant;
}

export function createStableFolderId(random = Math.random): string {
  // This is an identity, not a secret; generate a UUID without adding a native
  // dependency so generated roots/files remain compatible with library v1.
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, token => {
    const value = Math.floor(random() * 16);
    return (token === 'x' ? value : value % 4 + 8).toString(16);
  });
}



const VIDEO_EXTENSIONS = new Set(['mp4', 'mkv', 'mov', 'm4v', 'webm', 'avi', 'ts']);

export function isFolderVideoName(name: string): boolean {
  const dot = name.lastIndexOf('.');
  return dot >= 0 && VIDEO_EXTENSIONS.has(name.slice(dot + 1).toLowerCase());
}

/** Breadth-first root scan; scope lifetime is owned by the caller. */
export async function scanFolderTree(
  handle: string,
  list: FolderListOperation,
  isCancelled: () => boolean = () => false,
  onFolderScanned?: (count: number, discoveredVideos: number) => void,
): Promise<RecursiveFolderScan> {
  const pending = [''];
  const entries: RecursiveFolderScan['entries'] = [];
  const failedPaths: string[] = [];
  let foldersScanned = 0;
  let discoveredVideos = 0;
  let cursor = 0;
  while (cursor < pending.length) {
    if (isCancelled()) return {entries, failedPaths, foldersScanned, cancelled: true};
    const path = pending[cursor++];
    let children: ScannedFolderEntry[];
    try {
      children = await list(handle, path);
    } catch {
      failedPaths.push(path);
      onFolderScanned?.(++foldersScanned, discoveredVideos);
      continue;
    }
    if (isCancelled()) return {entries, failedPaths, foldersScanned, cancelled: true};
    for (const child of children) {
      const name = child.name;
      if (!name || !validFolderRelativePath(name)) continue;
      const childPath = path.length === 0 ? name : `${path}/${name}`;
      if (!validFolderRelativePath(childPath)) continue;
      if (child.error) {
        failedPaths.push(childPath);
        continue;
      }
      if (child.directory) {
        entries.push({path: childPath, raw: child});
        pending.push(childPath);
      } else if (isFolderVideoName(name)) {
        entries.push({path: childPath, raw: child});
        discoveredVideos++;
      }
    }
    foldersScanned++;
    onFolderScanned?.(foldersScanned, discoveredVideos);
    await new Promise<void>(resolve => setTimeout(resolve, 0));
  }
  return {entries, failedPaths, foldersScanned, cancelled: false};
}

/** Reconcile a completed scan without identifying files by title or size alone. */
export function reconcileFolderScan(
  rootId: string,
  previous: FolderEntryV1[],
  scanned: Array<{path: string; raw: ScannedFolderEntry}>,
  failedPaths: string[] = [],
  idFactory = createStableFolderId,
  preserveUnseen = false,
): FolderEntryV1[] {
  const old = previous.filter(entry => entry.rootId === rootId);
  const oldIdentityCounts = new Map<string, number>();
  const oldByUniqueIdentity = new Map<string, FolderEntryV1>();
  const oldByUnidentifiedKey = new Map<string, FolderEntryV1[]>();
  const scannedIdentityCounts = new Map<string, number>();
  old.forEach(entry => {
    if (entry.identity) {
      oldIdentityCounts.set(entry.identity, (oldIdentityCounts.get(entry.identity) ?? 0) + 1);
      oldByUniqueIdentity.set(entry.identity, entry);
    } else {
      const key = `${entry.directory ? 1 : 0}\0${entry.path}\0${entry.size}\0${entry.modifiedAtMs}`;
      const bucket = oldByUnidentifiedKey.get(key);
      if (bucket) bucket.push(entry);
      else oldByUnidentifiedKey.set(key, [entry]);
    }
  });
  scanned.forEach(candidate => {
    if (candidate.raw.identity) {
      scannedIdentityCounts.set(candidate.raw.identity, (scannedIdentityCounts.get(candidate.raw.identity) ?? 0) + 1);
    }
  });
  const used = new Set<string>();
  const seen: FolderEntryV1[] = [];
  for (const candidate of scanned) {
    if (!validFolderRelativePath(candidate.path)) continue;
    const {raw, path} = candidate;
    if (raw.error) continue;
    const size = Math.max(0, Math.floor(raw.size ?? 0));
    const modifiedAtMs = Math.max(0, Math.floor(raw.modifiedAtMs ?? 0));
    const identity = raw.identity;
    let existing: FolderEntryV1 | undefined;
    if (identity !== undefined) {
      const identityIsUnique = oldIdentityCounts.get(identity) === 1 && scannedIdentityCounts.get(identity) === 1;
      if (identityIsUnique) {
        const matched = oldByUniqueIdentity.get(identity);
        const locationMatchValid = !identity.startsWith('location:') ||
          (matched !== undefined && matched.size === size && matched.modifiedAtMs === modifiedAtMs);
        if (matched && !used.has(matched.id) && matched.directory === raw.directory && locationMatchValid) {
          existing = matched;
        }
      }
    } else {
      const bucket = oldByUnidentifiedKey.get(`${raw.directory ? 1 : 0}\0${path}\0${size}\0${modifiedAtMs}`);
      const matches = bucket?.filter(entry => !used.has(entry.id));
      if (matches && matches.length === 1) {
        existing = matches[0];
      }
    }
    const id = existing?.id ?? idFactory();
    used.add(id);
    seen.push({
      id,
      rootId,
      path,
      directory: raw.directory,
      size,
      modifiedAtMs,
      available: true,
      ...(identity === undefined ? {} : {identity}),
      ...(raw.canonicalIdentity ? {canonicalIdentity: raw.canonicalIdentity} : {}),
    });
  }

  const failedPathSet = new Set(failedPaths);
  const hasRootFailure = failedPathSet.has('');
  const hasFailedAncestor = (path: string) => {
    if (hasRootFailure) return true;
    let current = path;
    while (current.length > 0) {
      if (failedPathSet.has(current)) return true;
      const slash = current.lastIndexOf('/');
      current = slash < 0 ? '' : current.slice(0, slash);
    }
    return false;
  };
  const retained = old
    .filter(entry => !used.has(entry.id) && (preserveUnseen || hasFailedAncestor(entry.path)));
  return [
    ...previous.filter(entry => entry.rootId !== rootId),
    ...seen,
    ...retained,
  ];
}

/** Explicit catalog reset only: never rotate the old source list into a backup. */
export async function resetFolderLibrary(): Promise<void> {
  const write = writeQueue.catch(() => undefined).then(async () => {
    const empty = JSON.stringify(emptyFolderLibrary());
    await AsyncStorage.setItem(FOLDER_LIBRARY_KEY, empty);
    await AsyncStorage.removeItem(FOLDER_LIBRARY_BACKUP_KEY);
    if (await AsyncStorage.getItem(FOLDER_LIBRARY_KEY) !== empty ||
        await AsyncStorage.getItem(FOLDER_LIBRARY_BACKUP_KEY) !== null) throw new Error('Folder reset verification failed');
  });
  writeQueue = write;
  await write;
}
