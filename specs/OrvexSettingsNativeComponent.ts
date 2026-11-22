import type {HostComponent, ViewProps, CodegenTypes} from 'react-native';
import {codegenNativeComponent} from 'react-native';
export interface NativeProps extends ViewProps {
  modelJson?: string;
  dark?: boolean;
  reduceTransparency?: boolean;
  bottomInset?: CodegenTypes.Double;
  detailBottomInset?: CodegenTypes.Double;
  onSettingsEvent?: CodegenTypes.DirectEventHandler<Readonly<{
    type: string;
    id: string;
    value: boolean;
    depth: CodegenTypes.Int32;
  }>>;
}
export default codegenNativeComponent<NativeProps>('OrvexSettings') as HostComponent<NativeProps>;
