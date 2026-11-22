import type {HostComponent, ViewProps} from 'react-native';
import {codegenNativeComponent} from 'react-native';

export interface NativeProps extends ViewProps {
  reduceTransparency?: boolean;
  opaqueColor?: string;
}

export default codegenNativeComponent<NativeProps>(
  'OrvexGlassSurface',
) as HostComponent<NativeProps>;
