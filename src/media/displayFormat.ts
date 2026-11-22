export function formatTime(milliseconds: number): string {
  const totalSeconds = Math.floor(Math.max(0, milliseconds) / 1000);
  const seconds = totalSeconds % 60;
  const minutes = Math.floor(totalSeconds / 60) % 60;
  const hours = Math.floor(totalSeconds / 3600);
  return hours > 0
    ? `${hours}:${String(minutes).padStart(2, '0')}:${String(seconds).padStart(2, '0')}`
    : `${minutes}:${String(seconds).padStart(2, '0')}`;
}

export function localMediaCaption(filename: string): string {
  const extensionStart = filename.lastIndexOf('.');
  const extension = extensionStart > 0 && extensionStart < filename.length - 1
    ? filename.slice(extensionStart + 1).trim().toUpperCase()
    : '';
  return extension ? `${extension} · 本地视频` : '本地视频';
}
