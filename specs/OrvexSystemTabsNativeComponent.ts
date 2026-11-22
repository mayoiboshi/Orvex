import type {HostComponent, ViewProps, CodegenTypes} from 'react-native';
import {codegenNativeComponent} from 'react-native';

export interface NativeProps extends ViewProps {
  selectedIndex?: CodegenTypes.Int32;
  itemsJson?: string;
  barHidden?: boolean;
  dark?: boolean;
  tintHex?: string;
  onTabEvent?: CodegenTypes.DirectEventHandler<Readonly<{
    type: string;
    index: CodegenTypes.Int32;
    bottomInset: CodegenTypes.Double;
  }>>;
}
export default codegenNativeComponent<NativeProps>('OrvexSystemTabs') as HostComponent<NativeProps>;
