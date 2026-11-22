import React from 'react';
import {View} from 'react-native';
import type {EdgeBackViewProps} from './OrvexEdgeBackView.types';
// No native gesture registration outside iOS. Keep the same content layout.
export function OrvexEdgeBackView({enabled: _enabled, playerClose: _playerClose, glassVisible: _glassVisible, edgeBackdropNativeId: _edgeBackdropNativeId, routeToken: _routeToken, excludedBottomInset: _excludedBottomInset, onBack: _onBack, ...props}: EdgeBackViewProps) {
  return <View {...props} />;
}
