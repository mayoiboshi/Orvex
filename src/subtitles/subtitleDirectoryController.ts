import type {ImportedMedia} from '../media/libraryState';
import type {FolderRootV1} from '../media/folderLibrary';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import {getConfirmedAnimeSubject} from '../metadata/metadataLibrary';
import {folderAccess} from '../media/folderAccess';
import {safeSubtitleParent} from './localSubtitleMatcher';
import {analyzeSubtitleDirectory} from './subtitleDirectoryAnalysis';

export type SubtitleScanOptions = {smartEnabled: boolean; explicitIntent: 'none' | 'manual' | 'off'};
export type SubtitleDirectoryContext = {
  sessionId?: string; generation: string | null; visible: boolean;
  media?: ImportedMedia; root?: FolderRootV1; records?: Record<string, AnimeMetadataRecord>;
};
function knownWork(context: SubtitleDirectoryContext): string | undefined {
  const subject = context.media && context.records ? getConfirmedAnimeSubject(context.media, context.records) : undefined;
  return subject ? `bangumi:${subject.id}` : undefined;
}
/** Private comparison only; never publish this key, which contains a permission bookmark. */
export function subtitleDirectoryContextKey(context: SubtitleDirectoryContext): string {
  const {media, root} = context;
  return JSON.stringify([context.sessionId, context.generation, context.visible, media?.id, media?.name,
    media?.folderRootId, media?.folderPath, media?.folderGrant, media?.fileIdentity,
    root?.id, root?.identity, root?.grant, knownWork(context)]);
}
export type SubtitleDirectoryResult = {
  token: string; items: ReturnType<typeof analyzeSubtitleDirectory>['candidates']; automaticId?: string; error?: string;
};
/** Permission is the current folder lease and direct parent, not metadata or saved trust. */
export class SubtitleDirectoryController {
  private revision = 0;
  private active = false;
  constructor(private current: () => SubtitleDirectoryContext) {}
  invalidate() {const active = this.active; this.active = false; this.revision += 1; return active;}
  async scan(token: string, options: SubtitleScanOptions): Promise<SubtitleDirectoryResult | null> {
    const context = this.current();
    const contextKey = subtitleDirectoryContextKey(context);
    const attempt = ++this.revision;
    this.active = true;
    try {
      const current = () => this.revision === attempt && this.current().visible && subtitleDirectoryContextKey(this.current()) === contextKey;
      const {media, sessionId, generation, root} = context;
      if (!token || !media || !sessionId || !generation || !current()) return null;
      const parent = media.folderPath ? safeSubtitleParent(media.folderPath) : undefined;
      const errorResult = (error: string) => current() ? {token, items: [], error} : null;
      if (!media.folderGrant || !media.folderRootId || parent === undefined) return errorResult('没有所在文件夹权限，请从文件手动导入字幕');
      if (!root || root.id !== media.folderRootId || root.grant !== media.folderGrant) return errorResult('目录授权已变化，请重新打开视频');
      const run = async (): Promise<SubtitleDirectoryResult | null> => {
        let handle: string | undefined;
        try {
          const lease = await folderAccess.acquire(media.folderGrant!); handle = lease.handle;
          if (!current()) return null;
          if (root.identity && lease.identity && root.identity !== lease.identity) return errorResult('目录身份已变化，请在媒体库重新扫描该文件夹，或从文件手动导入字幕');
          const videoName = media.folderPath!.split('/').at(-1) ?? '';
          const nativeSubtitles = typeof folderAccess.listSubtitles === 'function'
            ? await folderAccess.listSubtitles(handle, parent, videoName, 1000)
            : null;
          if (!current()) return null;
          let videoRows: Array<{name: string; canonicalIdentity?: string}>;
          let supported: Array<{name: string}>;
          let truncated: boolean;
          let hasEntryError: boolean;
          if (nativeSubtitles) {
            videoRows = nativeSubtitles.videoRows;
            supported = nativeSubtitles.candidates;
            truncated = nativeSubtitles.truncated;
            hasEntryError = nativeSubtitles.hasError;
          } else {
            const entries = await folderAccess.list(handle, parent);
            if (!current()) return null;
            videoRows = entries.filter(entry => entry.name === videoName && !entry.directory && !entry.error);
            const allSupported = entries.filter(entry => !entry.directory && !entry.error && /\.(srt|ass|ssa|vtt)$/i.test(entry.name));
            truncated = allSupported.length > 1000;
            supported = allSupported.slice(0, 1000);
            hasEntryError = entries.some(entry => entry.error);
          }
          if (videoRows.length !== 1 || (media.fileIdentity && videoRows[0].canonicalIdentity !== media.fileIdentity)) {
            return errorResult('当前视频的目录位置或身份已变化，请手动导入字幕');
          }
          const duplicateNames = new Set(supported.map(entry => entry.name)).size !== supported.length;
          const complete = !truncated && !duplicateNames && !hasEntryError;
          const candidates = supported.map(entry => ({id: entry.name, name: entry.name, rootId: media.folderRootId!, relativePath: parent ? `${parent}/${entry.name}` : entry.name}));
          const result = analyzeSubtitleDirectory({videoName: media.name, videoPath: media.folderPath!, authorizedRootId: media.folderRootId!,
            candidates, confirmedWorkId: knownWork(context), scanComplete: complete, ...options});
          return {token, items: result.candidates, automaticId: result.autoCandidateId,
            ...(truncated ? {error: '字幕过多，仅显示前 1000 项；请手动选择，不自动匹配'} : !complete ? {error: '部分目录条目无法读取或身份重复；请手动选择，不自动匹配'} : {}),
          };
        } catch {
          return errorResult('目录无法访问或授权已失效，请手动导入字幕');
        } finally {
          if (handle) {try {await folderAccess.release(handle);} catch { /* Lease disposal cannot revive stale results. */ }}
        }
      };
      const result = await run();
      // Release itself may suspend; recheck the session/intent revision after it too.
      return current() ? result : null;
    } finally {
      if (this.revision === attempt) {
        this.active = false;
      }
    }
  }
}
