import React from 'react';
import {Pressable, StyleSheet, Text, View, type ViewStyle} from 'react-native';

import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {getOrvexTheme, orvexDarkPalette, orvexLightPalette, orvexRadius, orvexSpace, orvexType} from './designTokens';

export type TopActionItem = {
  key: string;
  label: string;
  symbolName?: string;
  tintHex?: string;
  disabled?: boolean;
  onPress?: () => void;
  testID?: string;
  customSlot?: React.ReactNode;
};

/** V2 top-right Liquid Glass circle (1 action) or merged horizontal capsule (2+ actions). */
export function TopActionCapsule({
  items,
  dark,
  clearOnMedia = false,
  style,
}: {
  items: TopActionItem[];
  dark: boolean;
  clearOnMedia?: boolean;
  style?: ViewStyle;
}) {
  const theme = getOrvexTheme(dark);
  const iconColor = clearOnMedia ? orvexDarkPalette.onMedia : theme.label;
  const surfaceStyle = clearOnMedia ? v2Styles.clearGlass : !dark ? v2Styles.lightGlass : undefined;
  const glassDark = clearOnMedia ? true : undefined;
  if (items.length === 0) return null;
  if (items.length === 1) {
    const item = items[0];
    if (item.customSlot) {
      return <View testID={item.testID} style={[v2Styles.circle, surfaceStyle, style]}>{item.customSlot}</View>;
    }
    return (
      <Pressable
        testID={item.testID}
        accessibilityRole="button"
        accessibilityLabel={item.label}
        accessibilityState={{disabled: Boolean(item.disabled)}}
        disabled={item.disabled}
        onPress={item.onPress}
        style={[v2Styles.circle, surfaceStyle, item.disabled && v2Styles.disabled, style]}
      >
        <OrvexGlassSurface dark={glassDark} style={StyleSheet.absoluteFill} />
        {item.symbolName ? (
          <OrvexSymbol
            accessibilityElementsHidden
            importantForAccessibility="no"
            symbolName={item.symbolName}
            pointSize={19}
            weight={2}
            tintHex={item.tintHex ?? iconColor}
            style={v2Styles.glyph}
          />
        ) : null}
      </Pressable>
    );
  }
  return (
    <View style={[v2Styles.capsule, surfaceStyle, style]}>
      <OrvexGlassSurface dark={glassDark} style={StyleSheet.absoluteFill} />
      {items.map((item, index) => (
        <React.Fragment key={item.key}>
          {index > 0 ? <View style={[v2Styles.divider, {backgroundColor: theme.separator}]} /> : null}
          {item.customSlot ? (
            <View testID={item.testID} style={v2Styles.capsuleItem}>
              {item.customSlot}
            </View>
          ) : (
            <Pressable
              testID={item.testID}
              accessibilityRole="button"
              accessibilityLabel={item.label}
              accessibilityState={{disabled: Boolean(item.disabled)}}
              disabled={item.disabled}
              onPress={item.onPress}
              style={[v2Styles.capsuleItem, item.disabled && v2Styles.disabled]}
            >
              {item.symbolName ? (
                <OrvexSymbol
                  accessibilityElementsHidden
                  importantForAccessibility="no"
                  symbolName={item.symbolName}
                  pointSize={19}
                  weight={2}
                  tintHex={item.tintHex ?? iconColor}
                  style={v2Styles.glyph}
                />
              ) : null}
            </Pressable>
          )}
        </React.Fragment>
      ))}
    </View>
  );
}

/** V2 root page header: 34pt largeTitle + subhead + right Liquid Glass actions. */
export function PageHeaderV2({
  title,
  titleTestID,
  subtitle,
  dark,
  right,
}: {
  title: string;
  titleTestID?: string;
  subtitle?: string;
  dark: boolean;
  right?: React.ReactNode;
}) {
  const theme = getOrvexTheme(dark);
  return (
    <View testID="orvex-page-header" style={v2Styles.pageHead}>
      <View style={v2Styles.pageHeadCopy}>
        <Text testID={titleTestID} accessibilityRole="header" style={[v2Styles.largeTitle, {color: theme.label}]}>
          {title}
        </Text>
        {subtitle ? (
          <Text style={[v2Styles.pageSubhead, {color: theme.labelSecondary}]}>
            {subtitle}
          </Text>
        ) : null}
      </View>
      {right ? <View style={v2Styles.pageHeadRight}>{right}</View> : null}
    </View>
  );
}

/** V2 pill segmented control matching `.segmented` in design-language-v2. */
export function SegmentedControlV2<T extends string>({
  options,
  value,
  dark,
  onChange,
}: {
  options: Array<{value: T; label: string; testID?: string}>;
  value: T;
  dark: boolean;
  onChange: (next: T) => void;
}) {
  const theme = getOrvexTheme(dark);
  return (
    <View accessibilityRole="tablist" style={[v2Styles.segmented, {backgroundColor: theme.fill}]}>
      {options.map(option => {
        const selected = option.value === value;
        return (
          <Pressable
            key={option.value}
            testID={option.testID}
            accessibilityRole="tab"
            accessibilityLabel={option.label}
            accessibilityState={{selected}}
            onPress={() => onChange(option.value)}
            style={[
              v2Styles.segmentedButton,
              selected && [
                v2Styles.segmentedSelected,
                {backgroundColor: theme.surfaceElevated},
                !dark && v2Styles.segmentedLightShadow,
              ],
            ]}
          >
            <Text
              style={[
                v2Styles.segmentedText,
                {color: selected ? theme.label : theme.labelSecondary},
              ]}
            >
              {option.label}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

/** V2 rounded pill filter chip matching `.chip` in design-language-v2. */
export function FilterChipV2({
  label,
  selected,
  dark,
  onPress,
  testID,
}: {
  label: string;
  selected: boolean;
  dark: boolean;
  onPress: () => void;
  testID?: string;
}) {
  const theme = getOrvexTheme(dark);
  return (
    <Pressable
      testID={testID}
      accessibilityRole="button"
      accessibilityLabel={label}
      accessibilityState={{selected}}
      onPress={onPress}
      style={[
        v2Styles.chip,
        {backgroundColor: selected ? theme.accentSoft : theme.fill},
      ]}
    >
      {selected ? (
        <OrvexSymbol
          accessibilityElementsHidden
          importantForAccessibility="no"
          symbolName="checkmark"
          pointSize={14}
          weight={2}
          tintHex={theme.accent}
          style={v2Styles.chipIcon}
        />
      ) : null}
      <Text style={[v2Styles.chipLabel, {color: selected ? theme.accent : theme.label}]}>
        {label}
      </Text>
    </Pressable>
  );
}

/** V2 solid rounded-22 inset-grouped container. */
export function GroupedListV2({
  dark,
  style,
  children,
}: {
  dark: boolean;
  style?: ViewStyle;
  children: React.ReactNode;
}) {
  const theme = getOrvexTheme(dark);
  return (
    <View style={[v2Styles.group, {backgroundColor: theme.surface}, !dark && v2Styles.groupLightShadow, style]}>
      {children}
    </View>
  );
}

/** 30x30 rounded-square tinted icon badge for inset-grouped rows. */
export function GroupedRowIcon({
  symbolName,
  dark,
  destructive = false,
}: {
  symbolName: string;
  dark: boolean;
  destructive?: boolean;
}) {
  const theme = getOrvexTheme(dark);
  return (
    <View
      style={[
        v2Styles.rowIcon,
        {backgroundColor: destructive ? theme.dangerSoft : theme.accentSoft},
      ]}
    >
      <OrvexSymbol
        accessibilityElementsHidden
        importantForAccessibility="no"
        symbolName={symbolName}
        pointSize={17}
        weight={2}
        tintHex={destructive ? theme.danger : theme.accent}
        style={v2Styles.rowIconGlyph}
      />
    </View>
  );
}

export function GroupedRowDivider({
  dark,
  hasIcon = true,
}: {
  dark: boolean;
  hasIcon?: boolean;
}) {
  const theme = getOrvexTheme(dark);
  return (
    <View
      style={[
        v2Styles.rowDivider,
        hasIcon ? v2Styles.rowDividerInset : v2Styles.rowDividerCompact,
        {backgroundColor: theme.separator},
      ]}
    />
  );
}

const v2Styles = StyleSheet.create({
  circle: {
    width: 44,
    height: 44,
    borderRadius: orvexRadius.capsule,
    alignItems: 'center',
    justifyContent: 'center',
    overflow: 'hidden',
  },
  capsule: {
    height: 44,
    borderRadius: orvexRadius.capsule,
    flexDirection: 'row',
    alignItems: 'center',
    paddingHorizontal: 4,
    overflow: 'hidden',
  },
  clearGlass: {
    backgroundColor: 'rgba(20, 26, 38, 0.34)',
  },
  lightGlass: {
    backgroundColor: 'rgba(255, 255, 255, 0.72)',
    borderWidth: StyleSheet.hairlineWidth,
    borderColor: 'rgba(20, 30, 60, 0.08)',
  },
  capsuleItem: {
    height: 44,
    minWidth: 44,
    paddingHorizontal: 6,
    alignItems: 'center',
    justifyContent: 'center',
    borderRadius: orvexRadius.capsule,
  },
  divider: {
    width: StyleSheet.hairlineWidth,
    height: 20,
  },
  glyph: {
    width: 20,
    height: 20,
  },
  disabled: {
    opacity: 0.4,
  },
  pageHead: {
    flexDirection: 'row',
    alignItems: 'flex-end',
    justifyContent: 'space-between',
    gap: 12,
    paddingBottom: 6,
  },
  pageHeadCopy: {
    flex: 1,
    minWidth: 0,
    gap: 2,
  },
  pageHeadRight: {
    flexShrink: 0,
    flexDirection: 'row',
    alignItems: 'center',
    gap: 8,
    paddingBottom: 2,
  },
  largeTitle: {
    ...orvexType.largeTitle,
  },
  pageSubhead: {
    ...orvexType.subhead,
  },
  segmented: {
    minHeight: 44,
    borderRadius: orvexRadius.capsule,
    padding: 3,
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
  },
  segmentedButton: {
    minHeight: 38,
    paddingHorizontal: 16,
    paddingVertical: 6,
    borderRadius: orvexRadius.capsule,
    alignItems: 'center',
    justifyContent: 'center',
  },
  segmentedSelected: {
    elevation: 2,
  },
  segmentedLightShadow: {
    shadowColor: orvexLightPalette.label,
    shadowOpacity: 0.12,
    shadowRadius: 6,
    shadowOffset: {width: 0, height: 2},
  },
  segmentedText: {
    ...orvexType.footnote,
    fontWeight: '600',
  },
  chip: {
    minHeight: 44,
    paddingHorizontal: 14,
    paddingVertical: 8,
    borderRadius: orvexRadius.capsule,
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
  },
  chipIcon: {
    width: 15,
    height: 15,
  },
  chipLabel: {
    ...orvexType.footnote,
    fontWeight: '600',
  },
  group: {
    borderRadius: orvexRadius.l,
    overflow: 'hidden',
  },
  groupLightShadow: {
    shadowColor: orvexLightPalette.label,
    shadowOpacity: 0.05,
    shadowRadius: 12,
    shadowOffset: {width: 0, height: 4},
  },
  rowIcon: {
    width: 30,
    height: 30,
    borderRadius: orvexRadius.xs,
    alignItems: 'center',
    justifyContent: 'center',
    flexShrink: 0,
  },
  rowIconGlyph: {
    width: 17,
    height: 17,
  },
  rowDivider: {
    height: StyleSheet.hairlineWidth,
  },
  rowDividerInset: {
    marginLeft: 60,
  },
  rowDividerCompact: {
    marginLeft: 16,
  },
  sheetHeader: {
    minHeight: 58,
    paddingHorizontal: orvexSpace[4],
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: orvexSpace[2],
    borderBottomWidth: StyleSheet.hairlineWidth,
  },
  sheetHeaderAction: {
    minWidth: 72,
    minHeight: 44,
    justifyContent: 'center',
  },
  sheetHeaderActionRight: {
    alignItems: 'flex-end',
  },
  sheetHeaderActionText: {
    ...orvexType.callout,
    fontWeight: '600',
  },
  sheetHeaderTitle: {
    ...orvexType.headline,
    flex: 1,
    textAlign: 'center',
  },
  sheetButton: {
    minHeight: 44,
    paddingHorizontal: orvexSpace[4],
    borderRadius: orvexRadius.s,
    alignItems: 'center',
    justifyContent: 'center',
  },
  sheetButtonText: {
    ...orvexType.subhead,
    fontWeight: '600',
  },
});

export type SheetHeaderAction = {
  label: string;
  accessibilityLabel?: string;
  disabled?: boolean;
  onPress: () => void;
  tone?: 'secondary' | 'accent' | 'danger';
};

/** Unified pageSheet header bar across modals (58pt minHeight, 44pt side actions, centered 17pt headline). */
export function SheetHeaderV2({
  title,
  titleTestID,
  dark,
  leftAction,
  rightAction,
  leftSlot,
  rightSlot,
}: {
  title: string;
  titleTestID?: string;
  dark: boolean;
  leftAction?: SheetHeaderAction;
  rightAction?: SheetHeaderAction;
  leftSlot?: React.ReactNode;
  rightSlot?: React.ReactNode;
}) {
  const theme = getOrvexTheme(dark);
  const actionColor = (action: SheetHeaderAction, defaultTone: 'secondary' | 'accent') => {
    if (action.disabled) return theme.labelTertiary;
    const tone = action.tone ?? defaultTone;
    if (tone === 'danger') return theme.danger;
    if (tone === 'accent') return theme.accent;
    return theme.labelSecondary;
  };
  return (
    <View style={[v2Styles.sheetHeader, {borderBottomColor: theme.separator}]}>
      {leftSlot ? (
        <View style={v2Styles.sheetHeaderAction}>{leftSlot}</View>
      ) : leftAction ? (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={leftAction.accessibilityLabel ?? leftAction.label}
          accessibilityState={{disabled: Boolean(leftAction.disabled)}}
          disabled={leftAction.disabled}
          onPress={leftAction.onPress}
          style={v2Styles.sheetHeaderAction}
        >
          <Text style={[v2Styles.sheetHeaderActionText, {color: actionColor(leftAction, 'secondary')}]}>
            {leftAction.label}
          </Text>
        </Pressable>
      ) : (
        <View style={v2Styles.sheetHeaderAction} />
      )}
      <Text testID={titleTestID} numberOfLines={1} accessibilityRole="header" style={[v2Styles.sheetHeaderTitle, {color: theme.label}]}>
        {title}
      </Text>
      {rightSlot ? (
        <View style={[v2Styles.sheetHeaderAction, v2Styles.sheetHeaderActionRight]}>{rightSlot}</View>
      ) : rightAction ? (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={rightAction.accessibilityLabel ?? rightAction.label}
          accessibilityState={{disabled: Boolean(rightAction.disabled)}}
          disabled={rightAction.disabled}
          onPress={rightAction.onPress}
          style={[v2Styles.sheetHeaderAction, v2Styles.sheetHeaderActionRight]}
        >
          <Text style={[v2Styles.sheetHeaderActionText, {color: actionColor(rightAction, 'accent')}]}>
            {rightAction.label}
          </Text>
        </Pressable>
      ) : (
        <View style={[v2Styles.sheetHeaderAction, v2Styles.sheetHeaderActionRight]} />
      )}
    </View>
  );
}

/** Unified primary/secondary/danger button for pageSheet modal bodies. */
export function SheetButtonV2({
  label,
  dark,
  onPress,
  variant = 'primary',
  disabled = false,
  accessibilityLabel,
  testID,
  style,
}: {
  label: string;
  dark: boolean;
  onPress: () => void;
  variant?: 'primary' | 'secondary' | 'danger';
  disabled?: boolean;
  accessibilityLabel?: string;
  testID?: string;
  style?: ViewStyle;
}) {
  const theme = getOrvexTheme(dark);
  const bg = variant === 'primary' ? theme.accent : variant === 'danger' ? theme.dangerSoft : theme.fillSecondary;
  const fg = variant === 'primary' ? theme.onAccent : variant === 'danger' ? theme.danger : theme.label;
  return (
    <Pressable
      testID={testID}
      accessibilityRole="button"
      accessibilityLabel={accessibilityLabel ?? label}
      accessibilityState={{disabled}}
      disabled={disabled}
      onPress={onPress}
      style={[v2Styles.sheetButton, {backgroundColor: bg}, disabled && v2Styles.disabled, style]}
    >
      <Text style={[v2Styles.sheetButtonText, {color: fg}]}>{label}</Text>
    </Pressable>
  );
}
