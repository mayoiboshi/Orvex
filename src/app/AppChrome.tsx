import React from 'react';
import {Pressable, StyleSheet, Text} from 'react-native';

import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {getOrvexTheme} from '../ui/designTokens';
import {styles} from '../ui/styles';

export type Tab = 'home' | 'library' | 'explore' | 'history' | 'settings';

export const APP_TABS: {id: Tab; label: string; icon: string; selectedIcon: string}[] = [
  {id: 'home', label: '首页', icon: 'house', selectedIcon: 'house.fill'},
  {id: 'library', label: '媒体库', icon: 'play.rectangle.on.rectangle', selectedIcon: 'play.rectangle.on.rectangle.fill'},
  {id: 'explore', label: '探索', icon: 'safari', selectedIcon: 'safari.fill'},
  {id: 'history', label: '播放记录', icon: 'clock.arrow.circlepath', selectedIcon: 'clock.arrow.circlepath'},
  {id: 'settings', label: '设置', icon: 'gearshape', selectedIcon: 'gearshape.fill'},
];

export function libraryPageInset(width: number): number {
  return width < 600 ? 20 : 36;
}

const HOME_WEEKDAYS = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'] as const;

export function formatHomeDateSubtitle(date: Date = new Date()): string {
  return `${HOME_WEEKDAYS[date.getDay()]} · ${date.getMonth() + 1} 月 ${date.getDate()} 日`;
}

export function HeaderAction({
  symbolName,
  label,
  tintHex,
  onPress,
}: {
  symbolName: string;
  label: string;
  tintHex: string;
  onPress: () => void;
}) {
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={label} onPress={onPress} style={styles.headerAction}>
      <OrvexGlassSurface style={StyleSheet.absoluteFill} />
      <OrvexSymbol
        accessibilityElementsHidden
        importantForAccessibility="no"
        symbolName={symbolName}
        pointSize={20}
        weight={2}
        tintHex={tintHex}
        style={styles.headerActionSymbol}
      />
    </Pressable>
  );
}

export function TabButton({
  item,
  selected,
  dark,
  foreground,
  accent,
  wide,
  largeText,
  onPress,
}: {
  item: (typeof APP_TABS)[number];
  selected: boolean;
  dark: boolean;
  foreground: string;
  accent: string;
  wide: boolean;
  largeText: boolean;
  onPress: () => void;
}) {
  const fillColor = getOrvexTheme(dark).fill;
  return (
    <Pressable
      testID={`tab-${item.id}`}
      accessibilityRole="tab"
      accessibilityLabel={item.label}
      accessibilityState={{selected}}
      onPress={onPress}
      style={[
        styles.tabButton,
        styles.tabButtonOverflow,
        wide && styles.tabButtonWide,
        selected && (wide ? styles.tabButtonWideSelected : styles.tabButtonCompactSelected),
        selected && {backgroundColor: fillColor},
      ]}
    >
      <OrvexSymbol
        accessibilityElementsHidden
        importantForAccessibility="no"
        symbolName={selected ? item.selectedIcon : item.icon}
        pointSize={wide ? 18 : 21}
        weight={selected ? 3 : 1}
        tintHex={selected ? accent : foreground}
        style={wide ? styles.tabIconWide : styles.tabIcon}
      />
      <Text
        numberOfLines={2}
        style={[
          styles.tabLabel,
          wide && styles.tabLabelWide,
          {color: selected ? accent : foreground},
          selected && styles.tabLabelSelected,
        ]}
      >
        {largeText && item.id === 'history' ? '播放\n记录' : item.label}
      </Text>
    </Pressable>
  );
}
