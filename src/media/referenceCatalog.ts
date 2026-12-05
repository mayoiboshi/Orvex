import {parseLibraryState, validCanonicalIdentity, type CatalogSource, type ImportedMedia, type LibraryStateV1} from './libraryState';

type CommonInput = {name: string; importedAtMs: number; canonicalIdentity?: string; verifiedMatchMediaId?: string};
export type ReferenceInput = CommonInput & {sourceId: string; proposedMediaId: string};
export type FolderMediaInput = CommonInput & {rootId: string; entryId: string; path: string; available: boolean};
export type CatalogResult = {state: LibraryStateV1; mediaId: string};

export function buildFolderMediaIdLookup(
  media: readonly ImportedMedia[],
  catalogSources?: readonly CatalogSource[],
): Map<string, string> {
  const lookup = new Map<string, string>();
  for (const row of media) {
    if (row.sourceKind !== 'folder') continue;
    const rootId = row.folderRootId ?? row.relativePath.split('/')[1];
    const entryId = row.folderEntryId ?? row.relativePath.split('/')[2];
    if (rootId && entryId) {
      const key = `${rootId}:${entryId}`;
      if (!lookup.has(key)) lookup.set(key, row.id);
    }
  }
  for (const source of catalogSources ?? []) {
    if (source.kind === 'folder') {
      lookup.set(`${source.rootId}:${source.entryId}`, source.mediaId);
    }
  }
  return lookup;
}

export function resolveFolderMediaId(state: LibraryStateV1, rootId: string, entryId: string): string | undefined {
  const source = state.catalogSources?.find(row => row.kind === 'folder' && row.rootId === rootId && row.entryId === entryId);
  if (source) return source.mediaId;
  return state.media.find(row => row.sourceKind === 'folder' && (row.folderRootId ?? row.relativePath.split('/')[1]) === rootId &&
    (row.folderEntryId ?? row.relativePath.split('/')[2]) === entryId)?.id;
}

/** Candidates are hints only: caller must re-open an authorized source before passing verifiedMatchMediaId. */
export function canonicalCandidates(state: LibraryStateV1, identity: string | undefined): string[] {
  if (!validCanonicalIdentity(identity)) return [];
  return [...new Set((state.catalogSources ?? []).filter(source => source.canonicalIdentity === identity &&
    state.media.some(media => media.id === source.mediaId && Boolean(media.sourceKind))).map(source => source.mediaId))];
}

function applyIngest(
  state: LibraryStateV1,
  input: CommonInput,
  source: CatalogSource,
  media: ImportedMedia,
  existingId?: string,
): {draft: LibraryStateV1; mediaId: string} {
  const identity = validCanonicalIdentity(input.canonicalIdentity) ? input.canonicalIdentity : undefined;
  const previous = state.catalogSources?.find(row => source.kind === 'reference'
    ? row.kind === 'reference' && row.sourceId === source.sourceId
    : row.kind === 'folder' && row.rootId === source.rootId && row.entryId === source.entryId);
  if (previous?.canonicalIdentity && identity && previous.canonicalIdentity !== identity) throw new Error('Source identity changed');
  const candidates = canonicalCandidates(state, identity);
  const verified = input.verifiedMatchMediaId && candidates.length === 1 && candidates[0] === input.verifiedMatchMediaId
    ? input.verifiedMatchMediaId : undefined;
  const mediaId = previous?.mediaId ?? existingId ?? verified ?? media.id;
  const oldMedia = state.media.find(row => row.id === mediaId);
  if (oldMedia && !oldMedia.sourceKind) throw new Error('Legacy copy cannot be rebound');
  if (oldMedia && !previous && !existingId && !verified) throw new Error('Canonical ID collision');
  const expectedIdentity = identity ?? previous?.canonicalIdentity;
  const nextSource: CatalogSource = {...source, mediaId, ...(expectedIdentity ? {canonicalIdentity: expectedIdentity} : {})};
  const sources = (state.catalogSources ?? []).filter(row => row !== previous);
  const updatedMedia = oldMedia ? (oldMedia.sourceKind === 'folder' && source.kind === 'folder' &&
    (oldMedia.folderRootId ?? oldMedia.relativePath.split('/')[1]) === source.rootId &&
    (oldMedia.folderEntryId ?? oldMedia.relativePath.split('/')[2]) === source.entryId
    ? {...oldMedia, name: media.name, relativePath: media.relativePath, folderPath: media.folderPath, available: media.available} : oldMedia) : media;
  const nextMedia = oldMedia ? state.media.map(row => row.id === mediaId ? {...updatedMedia, id: mediaId} : row)
    : [...state.media, {...updatedMedia, id: mediaId}];
  return {
    draft: {...state, media: nextMedia, catalogSources: [...sources, nextSource]},
    mediaId,
  };
}

function ingest(state: LibraryStateV1, input: CommonInput, source: CatalogSource, media: ImportedMedia, existingId?: string): CatalogResult {
  const {draft, mediaId} = applyIngest(state, input, source, media, existingId);
  const next = parseLibraryState(draft);
  if (!next.media.some(row => row.id === mediaId)) throw new Error('Invalid reference catalog input');
  return {state: next, mediaId};
}

export function ingestReference(state: LibraryStateV1, input: ReferenceInput): CatalogResult {
  return ingest(state, input, {kind: 'reference', sourceId: input.sourceId, mediaId: input.proposedMediaId}, {
    id: input.proposedMediaId, relativePath: `References/${input.proposedMediaId}`, name: input.name,
    importedAtMs: input.importedAtMs, sourceKind: 'reference', referenceSourceId: input.sourceId,
  });
}

function folderSourceAndMedia(input: FolderMediaInput): {source: CatalogSource; media: ImportedMedia} {
  return {
    source: {kind: 'folder', rootId: input.rootId, entryId: input.entryId, mediaId: input.entryId},
    media: {
      id: input.entryId, relativePath: `Folders/${input.rootId}/${input.entryId}`, name: input.name,
      importedAtMs: input.importedAtMs, sourceKind: 'folder', folderRootId: input.rootId,
      folderEntryId: input.entryId, folderPath: input.path, available: input.available,
    },
  };
}

export function reconcileFolderMedia(state: LibraryStateV1, input: FolderMediaInput): CatalogResult {
  const {source, media} = folderSourceAndMedia(input);
  return ingest(state, input, source, media, resolveFolderMediaId(state, input.rootId, input.entryId));
}

/** Reconcile a batch of folder media inputs and run parseLibraryState once at the end. */
export function reconcileFolderMediaBatch(
  state: LibraryStateV1,
  inputs: readonly FolderMediaInput[],
): {state: LibraryStateV1; mediaIds: Map<string, string>} {
  const mediaIds = new Map<string, string>();
  if (inputs.length === 0) return {state, mediaIds};

  const mediaById = new Map<string, ImportedMedia>();
  const legacyFolderLookup = new Map<string, string>();
  for (const row of state.media) {
    mediaById.set(row.id, row);
    if (row.sourceKind === 'folder') {
      const rId = row.folderRootId ?? row.relativePath.split('/')[1];
      const eId = row.folderEntryId ?? row.relativePath.split('/')[2];
      if (rId && eId && !legacyFolderLookup.has(`${rId}:${eId}`)) {
        legacyFolderLookup.set(`${rId}:${eId}`, row.id);
      }
    }
  }

  const sources: CatalogSource[] = [...(state.catalogSources ?? [])];
  const folderSourceIndex = new Map<string, number>();
  const sourcesByIdentity = new Map<string, Set<CatalogSource>>();
  for (let i = 0; i < sources.length; i += 1) {
    const s = sources[i];
    if (s.kind === 'folder') {
      const key = `${s.rootId}:${s.entryId}`;
      if (!folderSourceIndex.has(key)) folderSourceIndex.set(key, i);
    }
    if (validCanonicalIdentity(s.canonicalIdentity)) {
      let bucket = sourcesByIdentity.get(s.canonicalIdentity);
      if (!bucket) {
        bucket = new Set();
        sourcesByIdentity.set(s.canonicalIdentity, bucket);
      }
      bucket.add(s);
    }
  }

  for (const input of inputs) {
    const {source, media} = folderSourceAndMedia(input);
    const folderKey = `${input.rootId}:${input.entryId}`;
    const prevIdx = folderSourceIndex.get(folderKey);
    const previous = prevIdx !== undefined ? sources[prevIdx] : undefined;
    const existingId = previous?.mediaId ?? legacyFolderLookup.get(folderKey);

    const identity = validCanonicalIdentity(input.canonicalIdentity) ? input.canonicalIdentity : undefined;
    if (previous?.canonicalIdentity && identity && previous.canonicalIdentity !== identity) {
      throw new Error('Source identity changed');
    }

    const candidates: string[] = [];
    if (identity) {
      const seenCandidate = new Set<string>();
      for (const s of sourcesByIdentity.get(identity) ?? []) {
        const m = mediaById.get(s.mediaId);
        if (m && Boolean(m.sourceKind) && !seenCandidate.has(s.mediaId)) {
          seenCandidate.add(s.mediaId);
          candidates.push(s.mediaId);
        }
      }
    }
    const verified = input.verifiedMatchMediaId && candidates.length === 1 && candidates[0] === input.verifiedMatchMediaId
      ? input.verifiedMatchMediaId : undefined;
    const mediaId = previous?.mediaId ?? existingId ?? verified ?? media.id;
    const oldMedia = mediaById.get(mediaId);
    if (oldMedia && !oldMedia.sourceKind) throw new Error('Legacy copy cannot be rebound');
    if (oldMedia && !previous && !existingId && !verified) throw new Error('Canonical ID collision');

    const expectedIdentity = identity ?? previous?.canonicalIdentity;
    const nextSource: CatalogSource = {...source, mediaId, ...(expectedIdentity ? {canonicalIdentity: expectedIdentity} : {})};
    if (prevIdx !== undefined && previous) {
      if (previous.canonicalIdentity) {
        sourcesByIdentity.get(previous.canonicalIdentity)?.delete(previous);
      }
      sources[prevIdx] = nextSource;
    } else {
      folderSourceIndex.set(folderKey, sources.length);
      sources.push(nextSource);
    }
    if (expectedIdentity) {
      let bucket = sourcesByIdentity.get(expectedIdentity);
      if (!bucket) {
        bucket = new Set();
        sourcesByIdentity.set(expectedIdentity, bucket);
      }
      bucket.add(nextSource);
    }

    const updatedMedia = oldMedia ? (oldMedia.sourceKind === 'folder' &&
      (oldMedia.folderRootId ?? oldMedia.relativePath.split('/')[1]) === input.rootId &&
      (oldMedia.folderEntryId ?? oldMedia.relativePath.split('/')[2]) === input.entryId
      ? {...oldMedia, name: media.name, relativePath: media.relativePath, folderPath: media.folderPath, available: media.available} : oldMedia) : media;
    mediaById.set(mediaId, {...updatedMedia, id: mediaId});
    mediaIds.set(input.entryId, mediaId);
  }

  const parsed = parseLibraryState({
    ...state,
    media: [...mediaById.values()],
    catalogSources: sources,
  });
  const parsedIds = new Set(parsed.media.map(row => row.id));
  for (const mediaId of mediaIds.values()) {
    if (!parsedIds.has(mediaId)) throw new Error('Invalid reference catalog input');
  }
  return {state: parsed, mediaIds};
}

function rebindRetainedMediaRow(
  row: ImportedMedia,
  remainingSources: readonly CatalogSource[],
): ImportedMedia {
  if (row.sourceKind === 'folder') {
    const rowRootId = row.folderRootId ?? row.relativePath.split('/')[1];
    const rowEntryId = row.folderEntryId ?? row.relativePath.split('/')[2];
    const stillFolderBacked = remainingSources.some(
      source => source.kind === 'folder' && source.rootId === rowRootId && source.entryId === rowEntryId,
    );
    if (stillFolderBacked) return row;
  } else if (row.sourceKind === 'reference' && row.referenceSourceId) {
    const stillReferenceBacked = remainingSources.some(
      source => source.kind === 'reference' && source.sourceId === row.referenceSourceId,
    );
    if (stillReferenceBacked) return row;
  }
  const surviving = remainingSources.find(source => source.mediaId === row.id);
  if (!surviving) return row;
  if (surviving.kind === 'reference') {
    return {
      id: row.id,
      relativePath: `References/${row.id}`,
      name: row.name,
      importedAtMs: row.importedAtMs,
      sourceKind: 'reference',
      referenceSourceId: surviving.sourceId,
    };
  }
  return {
    id: row.id,
    relativePath: `Folders/${surviving.rootId}/${surviving.entryId}`,
    name: row.name,
    importedAtMs: row.importedAtMs,
    sourceKind: 'folder',
    folderRootId: surviving.rootId,
    folderEntryId: surviving.entryId,
    folderPath: row.folderPath ?? row.name,
    available: row.available ?? true,
  };
}

/** Remove folder-backed catalog sources and media rows whose entries were deleted from disk. */
export function pruneRemovedFolderEntries(
  state: LibraryStateV1,
  rootId: string,
  activeEntryIds: ReadonlySet<string>,
): LibraryStateV1 {
  const previousSources = state.catalogSources ?? [];
  const remainingSources = previousSources.filter(
    source => !(source.kind === 'folder' && source.rootId === rootId && !activeEntryIds.has(source.entryId)),
  );
  const referencedMediaIds = new Set(remainingSources.map(source => source.mediaId));
  const nextMedia = state.media
    .filter(row => {
      if (row.sourceKind !== 'folder') return true;
      const rowRootId = row.folderRootId ?? row.relativePath.split('/')[1];
      if (rowRootId !== rootId) return true;
      const rowEntryId = row.folderEntryId ?? row.relativePath.split('/')[2];
      if (activeEntryIds.has(rowEntryId)) return true;
      return referencedMediaIds.has(row.id);
    })
    .map(row => rebindRetainedMediaRow(row, remainingSources));
  if (
    remainingSources.length === previousSources.length &&
    nextMedia.length === state.media.length &&
    nextMedia.every((row, index) => row === state.media[index])
  ) {
    return state;
  }
  return parseLibraryState({
    ...state,
    media: nextMedia,
    catalogSources: remainingSources,
  });
}

/** Remove a dead single-file reference source and its media row unless another source backs it. */
export function removeReferenceSource(
  state: LibraryStateV1,
  mediaId: string,
  sourceId?: string,
): LibraryStateV1 {
  const remainingSources = (state.catalogSources ?? []).filter(
    source => !(source.kind === 'reference' && (sourceId ? source.sourceId === sourceId : source.mediaId === mediaId)),
  );
  if (remainingSources.length === (state.catalogSources ?? []).length) {
    return state;
  }
  const referencedMediaIds = new Set(remainingSources.map(source => source.mediaId));
  const nextMedia = state.media
    .filter(row => row.id !== mediaId || referencedMediaIds.has(row.id))
    .map(row => rebindRetainedMediaRow(row, remainingSources));
  return parseLibraryState({
    ...state,
    media: nextMedia,
    catalogSources: remainingSources,
  });
}
