import React, {createContext, useContext, useMemo} from 'react';
import type {ViewProps} from 'react-native';

import NativeOrvexGlassSurface from '../../specs/OrvexGlassSurfaceNativeComponent';
import {getOrvexTheme} from '../ui/designTokens';

type GlassAppearance = {
  reduceTransparency: boolean;
  opaqueColor: string;
  dark: boolean;
};

const GlassAppearanceContext = createContext<GlassAppearance>({
  reduceTransparency: false,
  opaqueColor: getOrvexTheme(false).surfaceElevated,
  dark: false,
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
      dark,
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

export function OrvexGlassSurface({dark, ...rest}: ViewProps & {dark?: boolean}) {
  const appearance = useContext(GlassAppearanceContext);
  return (
    <NativeOrvexGlassSurface
      {...appearance}
      dark={dark ?? appearance.dark}
      {...rest}
      pointerEvents="none"
      accessible={false}
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants"
    />
  );
}
