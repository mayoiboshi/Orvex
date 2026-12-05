export type LibraryImportMenuProps = {
  dark: boolean;
  tintColor: string;
  embedded?: boolean;
  onImportVideo: () => void;
  onImportFolder: () => void;
  onManageMediaServers?: () => void;
};
