import type {HostComponent, ViewProps} from 'react-native';
import type {CodegenTypes} from 'react-native';
import {codegenNativeComponent} from 'react-native';

export type ThumbnailEvent = Readonly<{mediaId: string}>;

export interface NativeProps extends ViewProps {
  mediaId: string;
  relativePath: string;
  folderGrant?: string;
  folderPath?: string;
  fileGrant?: string;
  fileIdentity?: string;
  visible: boolean;
  onThumbnailReady?: CodegenTypes.DirectEventHandler<ThumbnailEvent>;
}

export default codegenNativeComponent<NativeProps>(
  'OrvexThumbnail',
) as HostComponent<NativeProps>;
