import {StyleSheet} from 'react-native';
import {libraryControlGeometry} from '../src/ui/libraryGeometry';
import {styles} from '../src/ui/styles';

test('library controls share accessible minimum geometry without fixed heights', () => {
  for (const style of [styles.librarySortButton, styles.libraryViewToggle, styles.libraryFilterChip]) {
    expect(StyleSheet.flatten(style)).toMatchObject(libraryControlGeometry);
    expect(StyleSheet.flatten(style)).not.toHaveProperty('height');
  }
  expect(libraryControlGeometry.minHeight).toBeGreaterThanOrEqual(44);
  expect(StyleSheet.flatten(styles.unplayedFilter)).toMatchObject({minHeight: 42}); // Player unchanged.
});
