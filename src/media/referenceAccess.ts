import type {ImportedMedia, LibraryStateV1} from './libraryState';
import type {FolderEntryV1, FolderLibraryV1} from './folderLibrary';
import type {FileReferenceGrant} from './fileReferenceStore';

/** Authorization is joined only to already-published catalog sources. */
export function attachReferenceAccess(media: ImportedMedia, library: LibraryStateV1, folders: FolderLibraryV1,
  grants: Record<string, FileReferenceGrant>): ImportedMedia {
  if (!media.sourceKind) return media; // Legacy copies are never identity candidates.
  const sources = (library.catalogSources ?? []).filter(source => source.mediaId === media.id);
  const reference = sources.find(source => source.kind === 'reference' && grants[source.sourceId]);
  const folderSources = sources.filter(source => source.kind === 'folder');
  const folder = folderSources.map(source => {
    const entry = folders.entries.find(row => row.rootId === source.rootId && row.id === source.entryId && !row.directory);
    const root = folders.roots.find(row => row.id === source.rootId);
    return {source, entry, root};
  }).find(row => row.entry?.available && row.root);
  const legacyRoot = media.sourceKind === 'folder' ? folders.roots.find(root => root.id === media.folderRootId) : undefined;
  const legacyEntry = legacyRoot ? folders.entries.find(entry => entry.rootId === legacyRoot.id && entry.id === (media.folderEntryId ?? media.id)) : undefined;
  const entry = folder?.entry ?? legacyEntry;
  const root = folder?.root ?? legacyRoot;
  const authorization = reference?.kind === 'reference' ? grants[reference.sourceId] : undefined;
  return {...media,
    fileGrant: authorization?.grant,
    fileIdentity: reference?.canonicalIdentity ?? folder?.source.canonicalIdentity ?? entry?.canonicalIdentity,
    ...(reference?.kind === 'reference' ? {referenceSourceId: reference.sourceId} : {}),
    folderGrant: entry?.available && root ? root.grant : undefined,
    folderPath: entry?.path, folderRootId: root?.id, folderEntryId: entry?.id,
    available: Boolean(authorization || (entry?.available && root)),
  };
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
