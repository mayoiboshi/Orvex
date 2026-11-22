import React from 'react';
import type {ViewProps} from 'react-native';

import NativeOrvexSymbol from '../../specs/OrvexSymbolNativeComponent';
import {materialIconCodePoint} from './materialIconMap';

type Props = ViewProps & {
  symbolName: string;
  pointSize: number;
  weight: number;
  tintHex: string;
};

export function OrvexSymbol({
  symbolName,
  pointSize,
  weight,
  tintHex,
  ...viewProps
}: Props) {
  return (
    <NativeOrvexSymbol
      {...viewProps}
      glyphCodePoint={materialIconCodePoint(symbolName) ?? 0}
      pointSize={pointSize}
      weight={weight}
      tintHex={tintHex}
    />
  );
}
