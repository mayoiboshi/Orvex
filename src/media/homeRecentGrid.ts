export type HomeRecentGridLayout = Readonly<{
  availableWidth: number;
  cardWidth: number;
  columns: number;
  gap: number;
}>;

/** HOME-V1.1: three phone/six tablet posters, fewer columns for large text and split view. */
export function homeRecentGridLayout(windowWidth: number, fontScale: number): HomeRecentGridLayout {
  const inset = Math.min(48, Math.max(16, windowWidth * 0.04));
  const availableWidth = Math.max(0, Math.min(windowWidth, 1440) - inset * 2);
  const largeText = fontScale >= 1.5;
  const gap = windowWidth < 380 ? 9 : windowWidth < 760 ? 12 : 20;
  const preferredColumns = windowWidth >= 760 ? (largeText ? 4 : 6) : (largeText ? 2 : 3);
  const minimumCardWidth = largeText ? 130 : 90;
  const columns = Math.max(1, Math.min(preferredColumns, Math.floor((availableWidth + gap) / (minimumCardWidth + gap))));
  return {availableWidth, cardWidth: Math.max(0, (availableWidth - (columns - 1) * gap) / columns), columns, gap};
}
