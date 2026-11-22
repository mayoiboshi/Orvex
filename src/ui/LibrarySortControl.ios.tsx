import React from 'react';
import {StyleSheet} from 'react-native';
import {Host, Menu, Picker, Text} from '@expo/ui/swift-ui';
import {accessibilityLabel, buttonStyle, controlSize, frame, menuStyle, pickerStyle, tag, tint} from '@expo/ui/swift-ui/modifiers';
import {useOrvexReduceTransparency} from '../native/OrvexGlassSurface';
import {libraryControlGeometry} from './libraryGeometry';
import type {LibrarySortControlProps} from './LibrarySortControl.types';

/** One system Menu, with native Picker selection/checkmarks. No persistence ownership. */
export function LibrarySortControl({sortField, sortDescending, onSortFieldChange, onSortDirectionChange, dark, foreground}: LibrarySortControlProps) {
  const reduceTransparency = useOrvexReduceTransparency();
  const summary = `${sortField === 'added' ? '最近添加' : '名称'} · ${sortDescending ? '降序' : '升序'}`;
  return <Host matchContents colorScheme={dark ? 'dark' : 'light'} ignoreSafeArea="container" style={s.host}>
    <Menu label={summary} systemImage="arrow.up.arrow.down"
      modifiers={[menuStyle('button'), buttonStyle(reduceTransparency ? 'borderedProminent' : 'glass'),
        controlSize('large'), tint(reduceTransparency ? '#334155' : foreground),
        frame({minWidth:libraryControlGeometry.minWidth,minHeight:libraryControlGeometry.minHeight}), accessibilityLabel(`排序：${summary}`)]}>
      <Picker label="排序方式" selection={sortField} modifiers={[pickerStyle('inline')]}
        onSelectionChange={(value: string) => {
          if ((value === 'added' || value === 'name') && value !== sortField) onSortFieldChange(value);
        }}>
        <Text modifiers={[tag('added')]}>最近添加</Text>
        <Text modifiers={[tag('name')]}>名称</Text>
      </Picker>
      <Picker label="排列方向" selection={sortDescending ? 'desc' : 'asc'} modifiers={[pickerStyle('inline')]}
        onSelectionChange={(value: string) => {
          if ((value === 'asc' || value === 'desc') && (value === 'desc') !== sortDescending) onSortDirectionChange();
        }}>
        <Text modifiers={[tag('asc')]}>升序</Text>
        <Text modifiers={[tag('desc')]}>降序</Text>
      </Picker>
    </Menu>
  </Host>;
}
const s = StyleSheet.create({host:{minHeight:libraryControlGeometry.minHeight,minWidth:libraryControlGeometry.minWidth,maxWidth:'100%',flexShrink:1}});
