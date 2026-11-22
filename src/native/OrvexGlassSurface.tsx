import React, {createContext, useContext} from 'react';
import type {ViewProps} from 'react-native';

import NativeOrvexGlassSurface from '../../specs/OrvexGlassSurfaceNativeComponent';

type GlassAppearance = {
  reduceTransparency: boolean;
  opaqueColor: string;
};

const GlassAppearanceContext = createContext<GlassAppearance>({
  reduceTransparency: false,
  opaqueColor: '#FFFFFF',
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
  return (
    <GlassAppearanceContext.Provider
      value={{
        reduceTransparency,
        opaqueColor: dark ? '#151C28' : '#FFFFFF',
      }}
    >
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
