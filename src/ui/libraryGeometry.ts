import {orvexRadius} from './designTokens';

/** Shared library toolbar sizing. Minimums grow with Dynamic Type, never fixed heights. */
export const libraryControlGeometry = {
  minHeight: 52,
  minWidth: 44,
  paddingHorizontal: 14,
  paddingVertical: 10,
  borderRadius: orvexRadius.capsule,
  gap: 8,
} as const;

export const librarySearchMenuMinSize = 48;

/** Compute integer column widths for the Library poster grid so subpixel rounding never wraps early. */
export function libraryPosterGridMetrics(width: number) {
  const inset = width < 600 ? 20 : 36;
  const columns = width >= 768 ? 6 : 3;
  const gap = 12;
  const availableWidth = Math.floor(Math.max(0, Math.min(width, 1440) - inset * 2));
  const itemWidth = Math.max(0, Math.floor((availableWidth - gap * (columns - 1)) / columns));
  return {inset, columns, gap, availableWidth, itemWidth};
}
