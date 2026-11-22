import React from 'react';
import {StyleSheet, Text, View, type StyleProp, type ViewStyle} from 'react-native';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {getOrvexTheme, orvexHairline, orvexRadius, orvexSpace, orvexType} from './designTokens';

/**
 * Solid content container (Orvex Glass V2).
 * Content surfaces stay solid and high-contrast; Liquid Glass is reserved for navigation/floating controls.
 */
export function SurfaceCard({
  dark,
  children,
  style,
  contentStyle,
  testID,
}: {
  dark: boolean;
  children: React.ReactNode;
  style?: StyleProp<ViewStyle>;
  contentStyle?: StyleProp<ViewStyle>;
  testID?: string;
}) {
  const theme = getOrvexTheme(dark);
  return (
    <View
      testID={testID}
      style={[
        surfaceStyles.card,
        {backgroundColor: theme.surface, borderColor: theme.separator},
        style,
      ]}
    >
      {contentStyle ? <View style={contentStyle}>{children}</View> : children}
    </View>
  );
}

/**
 * Unified root page header: Large Title (34pt) + optional subtitle on the left,
 * optional trailing Liquid Glass action capsule on the right.
 */
export function PageHeader({
  title,
  subtitle,
  dark,
  trailing,
  testID,
}: {
  title: string;
  subtitle?: string;
  dark: boolean;
  trailing?: React.ReactNode;
  testID?: string;
}) {
  const theme = getOrvexTheme(dark);
  return (
    <View testID={testID} style={surfaceStyles.headerRow}>
      <View style={surfaceStyles.headerCopy}>
        <Text accessibilityRole="header" style={[orvexType.largeTitle, {color: theme.label}]}>
          {title}
        </Text>
        {subtitle ? (
          <Text style={[orvexType.subhead, {color: theme.labelSecondary}]}>{subtitle}</Text>
        ) : null}
      </View>
      {trailing ? <View style={surfaceStyles.headerTrailing}>{trailing}</View> : null}
    </View>
  );
}

/**
 * Floating Liquid Glass capsule for top-right action groups (44pt minimum touch targets).
 */
export function GlassActionCapsule({
  children,
  style,
  testID,
}: {
  children: React.ReactNode;
  style?: StyleProp<ViewStyle>;
  testID?: string;
}) {
  return (
    <View testID={testID} style={[surfaceStyles.capsule, style]}>
      <OrvexGlassSurface style={StyleSheet.absoluteFill} />
      {children}
    </View>
  );
}

const surfaceStyles = StyleSheet.create({
  card: {
    borderRadius: orvexRadius.l,
    borderWidth: orvexHairline,
    overflow: 'hidden',
  },
  headerRow: {
    flexDirection: 'row',
    alignItems: 'flex-end',
    justifyContent: 'space-between',
    gap: orvexSpace[3],
    minHeight: 44,
  },
  headerCopy: {
    flex: 1,
    minWidth: 0,
    gap: 2,
  },
  headerTrailing: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: orvexSpace[2],
    flexShrink: 0,
  },
  capsule: {
    minHeight: 44,
    borderRadius: orvexRadius.capsule,
    flexDirection: 'row',
    alignItems: 'center',
    paddingHorizontal: orvexSpace[1],
    overflow: 'hidden',
  },
});
