import type {HostComponent, ViewProps} from 'react-native';
import type {CodegenTypes} from 'react-native';
import {codegenNativeComponent} from 'react-native';

export interface NativeProps extends ViewProps {
  glyphCodePoint: CodegenTypes.Int32;
  pointSize: CodegenTypes.Int32;
  weight: CodegenTypes.Int32;
  tintHex: string;
}

export default codegenNativeComponent<NativeProps>(
  'OrvexSymbol',
) as HostComponent<NativeProps>;
