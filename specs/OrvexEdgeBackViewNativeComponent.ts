import type {HostComponent, ViewProps, CodegenTypes} from 'react-native';
import {codegenNativeComponent} from 'react-native';

export interface NativeProps extends ViewProps {
  enabled?: boolean;
  playerClose?: boolean;
  glassVisible?: boolean;
  edgeBackdropNativeId?: string;
  routeToken?: string;
  excludedBottomInset?: CodegenTypes.Double;
  onBackRequest?: CodegenTypes.DirectEventHandler<Readonly<{
    routeToken: string;
    gestureId: CodegenTypes.Int32;
  }>>;
}

export default codegenNativeComponent<NativeProps>(
  'OrvexEdgeBackView',
) as HostComponent<NativeProps>;
