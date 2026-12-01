import type {DownloadState} from './downloadTypes';

export function formatByteSize(bytes?: number): string {
  if (!bytes || !Number.isFinite(bytes) || bytes <= 0) return '未知大小';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  let val = bytes;
  let idx = 0;
  while (val >= 1024 && idx < units.length - 1) {
    val /= 1024;
    idx += 1;
  }
  return `${val >= 100 || idx === 0 ? Math.round(val) : val.toFixed(val >= 10 ? 1 : 2)} ${units[idx]}`;
}

export function formatTransferRate(bps?: number): string {
  if (!bps || !Number.isFinite(bps) || bps <= 0) return '0 KB/s';
  return `${formatByteSize(bps)}/s`;
}

export function downloadStateLabel(state: DownloadState): string {
  switch (state) {
    case 'metadata': return '获取元数据';
    case 'queued': return '等待中';
    case 'downloading': return '下载中';
    case 'paused': return '已暂停';
    case 'completed': return '已完成';
    case 'expired': return '链接已过期';
    case 'error': return '异常';
  }
}
