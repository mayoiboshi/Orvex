import React from 'react';
import type {ViewProps} from 'react-native';
import NativeSystemTabs from '../../specs/OrvexSystemTabsNativeComponent';
import {materialIconCodePoint} from './materialIconMap';

export type SystemTabItem = {id: string; label: string; icon: string; selectedIcon: string};
export function OrvexSystemTabs({items, selected, hidden, dark, accent, onSelect, onBottomInset, ...props}: ViewProps & {
  items: SystemTabItem[]; selected: string; hidden: boolean; dark: boolean; accent: string;
  onSelect: (id: string) => void; onBottomInset: (height: number) => void;
}) {
  return <NativeSystemTabs {...props} selectedIndex={Math.max(0, items.findIndex(item => item.id === selected))}
    barHidden={hidden} dark={dark} tintHex={accent}
    itemsJson={JSON.stringify(items.map(item => ({title: item.label, icon: materialIconCodePoint(item.icon) ?? 0, selectedIcon: materialIconCodePoint(item.selectedIcon) ?? 0})))}
    onTabEvent={event => {
      const value = event.nativeEvent;
      if (value.type === 'select' && !hidden && Number.isInteger(value.index) && items[value.index]) onSelect(items[value.index].id);
      if (value.type === 'layout' && Number.isFinite(value.bottomInset) && value.bottomInset >= 0 && value.bottomInset < 400) onBottomInset(value.bottomInset);
    }} />;
}
