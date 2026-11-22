import React, {createContext, useContext, useMemo} from 'react';
import type {ViewProps} from 'react-native';

import NativeOrvexGlassSurface from '../../specs/OrvexGlassSurfaceNativeComponent';
import {getOrvexTheme} from '../ui/designTokens';

type GlassAppearance = {
  reduceTransparency: boolean;
  opaqueColor: string;
};

const GlassAppearanceContext = createContext<GlassAppearance>({
  reduceTransparency: false,
  opaqueColor: getOrvexTheme(false).surfaceElevated,
});

export function OrvexGlassSurfaceProvider({
  children,
  dark,
  reduceTransparency,
}: {
  children: React.ReactNode;
  dark: boolean;
  reduceTransparency: boolean;
}) {
  const value = useMemo<GlassAppearance>(
    () => ({
      reduceTransparency,
      opaqueColor: getOrvexTheme(dark).surfaceElevated,
    }),
    [dark, reduceTransparency],
  );
  return (
    <GlassAppearanceContext.Provider value={value}>
      {children}
    </GlassAppearanceContext.Provider>
  );
}

export function useOrvexReduceTransparency() {
  return useContext(GlassAppearanceContext).reduceTransparency;
}

export function OrvexGlassSurface(props: ViewProps) {
  const appearance = useContext(GlassAppearanceContext);
  return <NativeOrvexGlassSurface {...appearance} {...props} pointerEvents="none" accessible={false} accessibilityElementsHidden importantForAccessibility="no-hide-descendants" />;
}
