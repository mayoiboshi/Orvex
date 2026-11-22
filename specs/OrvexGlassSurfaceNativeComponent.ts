import type {HostComponent, ViewProps} from 'react-native';
import {codegenNativeComponent} from 'react-native';

export interface NativeProps extends ViewProps {
  reduceTransparency?: boolean;
  opaqueColor?: string;
  dark?: boolean;
}

export default codegenNativeComponent<NativeProps>(
  'OrvexGlassSurface',
) as HostComponent<NativeProps>;
