import React from 'react';
import NativeEdgeBackView from '../../specs/OrvexEdgeBackViewNativeComponent';
import type {EdgeBackViewProps} from './OrvexEdgeBackView.types';
export function OrvexEdgeBackView({onBack, ...props}: EdgeBackViewProps) {
  return <NativeEdgeBackView {...props} onBackRequest={event => onBack(event.nativeEvent)} />;
}
