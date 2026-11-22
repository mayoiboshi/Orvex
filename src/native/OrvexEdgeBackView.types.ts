import type {ViewProps} from 'react-native';
export type EdgeBackRequest = {routeToken: string; gestureId: number};
export type EdgeBackViewProps = ViewProps & {
  enabled: boolean;
  playerClose?: boolean;
  glassVisible?: boolean;
  edgeBackdropNativeId?: string;
  routeToken: string;
  excludedBottomInset: number;
  onBack: (event: EdgeBackRequest) => void;
};
