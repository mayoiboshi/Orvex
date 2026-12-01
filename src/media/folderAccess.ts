import {NativeModules} from 'react-native';

export type FolderPickerSelection = {
  name: string;
  /** Opaque base64-encoded security-scoped bookmark, never a filesystem path. */
  grant: string;
  identity?: string;
};

export type FileReferenceSelection = {
  name: string;
  /** Opaque base64 bookmark; keep in the private grant store, never log it. */
  grant: string;
  /** Namespaced persistent candidate; absence must not fall back to path or name. */
  canonicalIdentity?: string;
};

export type FolderAccessLease = {
  handle: string;
  grant?: string;
  identity?: string;
  isAppContainer?: boolean;
};

export type FolderDirectoryEntry = {
  name: string;
  directory: boolean;
  identity?: string;
  size: number;
  modifiedAtMs: number;
  error?: string;
  canonicalIdentity?: string;
};

type NativeFolderAccess = {
  pickFolder: () => Promise<FolderPickerSelection | null>;
  pickFileReference: () => Promise<FileReferenceSelection | null>;
  inspectFileReference: (grant: string, expectedIdentity: string) => Promise<FileReferenceSelection>;
  acquireFolder: (grant: string) => Promise<FolderAccessLease>;
  listFolder: (handle: string, path: string) => Promise<FolderDirectoryEntry[]>;
  releaseFolder: (handle: string) => Promise<void>;
};

function native(): NativeFolderAccess {
  const bridge = NativeModules.OrvexFolderAccess as NativeFolderAccess | undefined;
  if (!bridge) throw new Error('此版本尚未提供原生文件夹访问');
  return bridge;
}

export const folderAccess = {
  pick: (): Promise<FolderPickerSelection | null> => native().pickFolder(),
  pickFileReference: (): Promise<FileReferenceSelection | null> => native().pickFileReference(),
  inspectFileReference: (grant: string, expectedIdentity = ''): Promise<FileReferenceSelection> =>
    native().inspectFileReference(grant, expectedIdentity),
  acquire: (grant: string): Promise<FolderAccessLease> => native().acquireFolder(grant),
  list: (handle: string, path: string): Promise<FolderDirectoryEntry[]> =>
    native().listFolder(handle, path),
  release: (handle: string): Promise<void> => native().releaseFolder(handle),
};
