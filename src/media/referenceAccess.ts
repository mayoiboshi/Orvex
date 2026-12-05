import type {CatalogSource, ImportedMedia, LibraryStateV1} from './libraryState';
import type {FolderEntryV1, FolderLibraryV1, FolderRootV1} from './folderLibrary';
import type {FileReferenceGrant} from './fileReferenceStore';

export type ReferenceAccessIndex = {
  sourcesByMediaId: Map<string, CatalogSource[]>;
  entryByKey: Map<string, FolderEntryV1>;
  rootById: Map<string, FolderRootV1>;
};

/** Pre-indexes catalog sources and folder entries so per-media access projection stays O(1). */
export function createReferenceAccessIndex(
  catalogSources: readonly CatalogSource[] | undefined,
  folders: FolderLibraryV1,
): ReferenceAccessIndex {
  const sourcesByMediaId = new Map<string, CatalogSource[]>();
  for (const source of catalogSources ?? []) {
    const existing = sourcesByMediaId.get(source.mediaId);
    if (existing) {
      existing.push(source);
    } else {
      sourcesByMediaId.set(source.mediaId, [source]);
    }
  }
  const entryByKey = new Map<string, FolderEntryV1>();
  for (const entry of folders.entries) {
    if (!entry.directory) {
      entryByKey.set(`${entry.rootId}:${entry.id}`, entry);
    }
  }
  const rootById = new Map<string, FolderRootV1>();
  for (const root of folders.roots) {
    rootById.set(root.id, root);
  }
  return {sourcesByMediaId, entryByKey, rootById};
}

export function attachReferenceAccessIndexed(
  media: ImportedMedia,
  index: ReferenceAccessIndex,
  grants: Record<string, FileReferenceGrant>,
): ImportedMedia {
  if (!media.sourceKind || media.sourceKind === 'remote') return media; // Legacy copies and remote streams are never local reference-access candidates.
  const sources = index.sourcesByMediaId.get(media.id) ?? [];
  const reference = sources.find(source => source.kind === 'reference' && grants[source.sourceId]);
  let matchedFolder: {source: CatalogSource; entry: FolderEntryV1; root: FolderRootV1} | undefined;
  for (const source of sources) {
    if (source.kind !== 'folder') continue;
    const entry = index.entryByKey.get(`${source.rootId}:${source.entryId}`);
    const root = index.rootById.get(source.rootId);
    if (entry?.available && root) {
      matchedFolder = {source, entry, root};
      break;
    }
  }
  const legacyRoot = media.sourceKind === 'folder' && media.folderRootId
    ? index.rootById.get(media.folderRootId)
    : undefined;
  const legacyEntry = legacyRoot
    ? index.entryByKey.get(`${legacyRoot.id}:${media.folderEntryId ?? media.id}`)
    : undefined;
  const entry = matchedFolder?.entry ?? legacyEntry;
  const root = matchedFolder?.root ?? legacyRoot;
  const authorization = reference?.kind === 'reference' ? grants[reference.sourceId] : undefined;
  return {
    ...media,
    fileGrant: authorization?.grant,
    fileIdentity: reference?.canonicalIdentity ?? matchedFolder?.source.canonicalIdentity ?? entry?.canonicalIdentity,
    ...(reference?.kind === 'reference' ? {referenceSourceId: reference.sourceId} : {}),
    folderGrant: entry?.available && root ? root.grant : undefined,
    folderPath: entry?.path,
    folderRootId: root?.id,
    folderEntryId: entry?.id,
    available: Boolean(authorization || (entry?.available && root)),
  };
}

/** Authorization is joined only to already-published catalog sources. */
export function attachReferenceAccess(media: ImportedMedia, library: LibraryStateV1, folders: FolderLibraryV1,
  grants: Record<string, FileReferenceGrant>): ImportedMedia {
  if (!media.sourceKind || media.sourceKind === 'remote') return media; // Legacy copies and remote streams are never local reference-access candidates.
  return attachReferenceAccessIndexed(media, createReferenceAccessIndex(library.catalogSources, folders), grants);
}
export function mediaForFolderEntry(media: ImportedMedia[], entry: FolderEntryV1): ImportedMedia | undefined {
  const row = media.find(item => item.id === (entry.mediaId ?? entry.id));
  // Keep authorization and its relative path inseparable. The directory entry
  // provides UI context only; playback uses the already-resolved source pair.
  return row;
}
export function uniqueCanonicalQueue(media: ImportedMedia[]): ImportedMedia[] {
  return media.filter((item, index) => media.findIndex(other => other.id === item.id) === index);
}

/** Old scanner child IDs only: a hint, never live authority for merging. */
export function folderCanonicalHint(entry: Pick<FolderEntryV1, 'canonicalIdentity' | 'identity'>): string | undefined {
  if (entry.canonicalIdentity) return entry.canonicalIdentity;
  return entry.identity && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}:[0-9]+$/i.test(entry.identity)
    ? `v1:document:${entry.identity}` : undefined;
}
