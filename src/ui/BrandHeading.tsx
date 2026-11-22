import React from 'react';
import {Image, StyleSheet, Text, View} from 'react-native';

const orbitMarkAsset = require('../../assets/brand/orbit-mark.png');

/** Shared brand asset; tab roots use the compact icon + page title. */
export function BrandHeading({accent, color, pageTitle, titleTestID}: {accent: string; color: string; pageTitle?: string; titleTestID?: string}) {
  const compact = Boolean(pageTitle);
  return (
    <View testID="orvex-brand-heading" style={[brandStyles.row, compact && brandStyles.homeRow]}>
      <View testID="orvex-brand-container" style={[brandStyles.mark, compact && brandStyles.homeMark]}>
        <Image
          testID="orvex-brand-mark-home"
          accessibilityElementsHidden
          importantForAccessibility="no"
          source={orbitMarkAsset}
          resizeMode="contain"
          tintColor={accent}
          style={[brandStyles.image, compact && brandStyles.homeImage]}
        />
      </View>
      {compact ? <Text testID={titleTestID} accessibilityRole="header" style={[brandStyles.homeTitle, {color}]}>{pageTitle}</Text> : <Text testID="orvex-brand-wordmark" style={[brandStyles.wordmark, {color}]}>
        O R V E X
      </Text>}
    </View>
  );
}

const brandStyles = StyleSheet.create({
  row: {flexDirection: 'row', alignItems: 'center', gap: 8},
  homeRow: {gap: 10},
  homeMark: {width: 36, height: 36, borderRadius: 11, flexShrink: 0},
  homeImage: {width: 24, height: 24},
  homeTitle: {fontSize: 30, fontWeight: '700', flexShrink: 1},
  mark: {
    width: 28,
    height: 28,
    alignItems: 'center',
    justifyContent: 'center',
    borderRadius: 9,
    borderWidth: 1,
    borderColor: 'rgba(145,181,255,0.38)',
    backgroundColor: 'rgba(145,181,255,0.12)',
  },
  image: {width: 18, height: 18},
  wordmark: {fontSize: 10, fontWeight: '700', letterSpacing: 2.2},
});
