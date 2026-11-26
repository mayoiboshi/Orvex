import type {PlaybackRecord} from './libraryState';

/** Display only: never influences the existing playlist's unplayed predicate or queue. */
export function playbackHistoryCaption(mediaId: string, history: PlaybackRecord[]): string {
  const row = history.filter(item => item.mediaId === mediaId && Number.isFinite(item.updatedAtMs))
    .sort((a, b) => b.updatedAtMs - a.updatedAtMs)[0];
  if (!row) return history.some(item => item.mediaId === mediaId) ? '' : '未播放';
  if (!Number.isFinite(row.positionMs) || row.positionMs < 0 || !Number.isFinite(row.durationMs) || row.durationMs <= 0) return '';
  if (row.completed) return '已观看';
  if (row.positionMs === 0) return '未播放';
  return row.positionMs >= row.durationMs ? '已观看' : '观看中';
}
