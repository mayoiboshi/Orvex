import type {FolderRootV1} from '../media/folderLibrary';
import type {ImportedMedia} from '../media/libraryState';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import {getConfirmedAnimeSubject} from '../metadata/metadataLibrary';
import {safeSubtitleParent} from './localSubtitleMatcher';

/** A confirmation is not a permission grant, and stores no bookmark or file URL. */
export type SubtitleDirectoryTrustScope = {
  rootId: string;
  rootIdentity: string;
  parent: string;
  workId: string;
};
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export function validSubtitleTrustScope(value: unknown): value is SubtitleDirectoryTrustScope {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false;
  const scope = value as SubtitleDirectoryTrustScope;
  return typeof scope.rootId === 'string' && uuid.test(scope.rootId) &&
    typeof scope.rootIdentity === 'string' &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}:[0-9]+$/i.test(scope.rootIdentity) &&
    typeof scope.parent === 'string' && scope.parent.length <= 4096 &&
    safeSubtitleParent(scope.parent ? `${scope.parent}/probe` : 'probe') === scope.parent &&
    typeof scope.workId === 'string' && /^bangumi:[1-9]\d*$/.test(scope.workId) &&
    Number.isSafeInteger(Number(scope.workId.slice(8)));
}

/** Accept only volume UUID + document ID, never native location:<path hash> fallback. */
/** Recreate after acquiring the existing grant, not from filename grouping or stale UI state. */
export function createSubtitleDirectoryTrustScope(input: {
  media: ImportedMedia;
  root: FolderRootV1 | undefined;
  acquiredRootIdentity: string | undefined;
  records: Record<string, AnimeMetadataRecord>;
}): SubtitleDirectoryTrustScope | undefined {
  const {media, root} = input;
  if (!root || !root.grant || media.folderRootId !== root.id || media.folderGrant !== root.grant ||
      !root.identity || input.acquiredRootIdentity !== root.identity || !media.folderPath) return undefined;
  const parent = safeSubtitleParent(media.folderPath);
  const subject = getConfirmedAnimeSubject(media, input.records);
  if (parent === undefined || !subject) return undefined;
  const scope = {rootId: root.id, rootIdentity: root.identity, parent, workId: `bangumi:${subject.id}`};
  return validSubtitleTrustScope(scope) ? scope : undefined;
}

/** Case and Unicode are preserved: never collapse two provider paths into one trust scope. */
export function subtitleTrustKey(scope: SubtitleDirectoryTrustScope): string {
  if (!validSubtitleTrustScope(scope)) throw new Error('Invalid subtitle directory trust scope');
  return JSON.stringify([scope.rootId, scope.rootIdentity, scope.parent, scope.workId]);
}
