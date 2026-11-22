import React from 'react';
import {Pressable, StyleSheet, Text} from 'react-native';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {styles} from './styles';
import type {LibrarySortControlProps} from './LibrarySortControl.types';

/** Original RN controls retained unchanged on platforms without SwiftUI. */
export function LibrarySortControl({sortField, sortDescending, onSortFieldChange, onSortDirectionChange, foreground, secondary, accent}: LibrarySortControlProps) {
  return <>
          {([
            ['added', '最近添加'],
            ['name', '名称'],
          ] as const).map(([field, label]) => {
            const selected = sortField === field;
            return (
              <Pressable
                key={field}
                accessibilityRole="button"
                accessibilityLabel={`按${label}排序`}
                accessibilityState={{selected}}
                onPress={() => onSortFieldChange(field)}
                style={[
                  styles.librarySortButton,
                  selected && styles.librarySortButtonSelected,
                ]}
              >
                <OrvexGlassSurface style={StyleSheet.absoluteFill} />
                <Text
                  style={[
                    styles.unplayedFilterLabel,
                    {color: selected ? accent : foreground},
                  ]}
                >
                  {label}
                </Text>
              </Pressable>
            );
          })}
          <Pressable
            accessibilityRole="button"
            accessibilityLabel={
              sortDescending
                ? '当前降序，切换为升序'
                : '当前升序，切换为降序'
            }
            accessibilityValue={{
              text: sortDescending ? '降序' : '升序',
            }}
            onPress={onSortDirectionChange}
            style={styles.librarySortButton}
          >
            <OrvexGlassSurface style={StyleSheet.absoluteFill} />
            <OrvexSymbol
              accessibilityElementsHidden
              importantForAccessibility="no"
              symbolName={sortDescending ? 'arrow.down' : 'arrow.up'}
              pointSize={17}
              weight={2}
              tintHex={secondary}
              style={styles.unplayedFilterSymbol}
            />
            <Text style={[styles.unplayedFilterLabel, {color: foreground}]}>
              {sortDescending ? '降序' : '升序'}
            </Text>
          </Pressable>
  </>;
}
