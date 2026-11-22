import {StyleSheet} from 'react-native';
import {libraryControlGeometry, libraryPosterGridMetrics} from '../src/ui/libraryGeometry';
import {styles} from '../src/ui/styles';

test('library controls share accessible minimum geometry without fixed heights', () => {
  for (const style of [styles.librarySortButton, styles.libraryViewToggle, styles.libraryFilterChip]) {
    expect(StyleSheet.flatten(style)).toMatchObject(libraryControlGeometry);
    expect(StyleSheet.flatten(style)).not.toHaveProperty('height');
  }
  expect(libraryControlGeometry.minHeight).toBeGreaterThanOrEqual(44);
  expect(StyleSheet.flatten(styles.unplayedFilter)).toMatchObject({minHeight: 42}); // Player unchanged.
});

test('library poster grid computes integer column widths that fit inside available width', () => {
  for (const width of [375, 390, 393, 430, 440, 768, 1024, 1500]) {
    const metrics = libraryPosterGridMetrics(width);
    expect(Number.isInteger(metrics.itemWidth)).toBe(true);
    expect(metrics.itemWidth).toBeGreaterThan(0);
    expect(metrics.columns * metrics.itemWidth + metrics.gap * (metrics.columns - 1)).toBeLessThanOrEqual(
      metrics.availableWidth,
    );
  }
});

test('library poster grid wraps items top-aligned without collapsing auto-height pressables', () => {
  expect(StyleSheet.flatten(styles.libraryGrid)).toMatchObject({
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'flex-start',
    alignContent: 'flex-start',
    columnGap: 12,
    rowGap: 18,
  });
  expect(StyleSheet.flatten(styles.thumbnailItemPressable)).not.toHaveProperty('flex');
});
