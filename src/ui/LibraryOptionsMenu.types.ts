import type {LibrarySortField} from '../media/librarySort';

export type LibraryOptionsFolder = Readonly<{
  id: string;
  name: string;
  count: number;
  issue?: string;
  active?: boolean;
}>;

export type LibraryOptionsMenuProps = {
  size?: number;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  libraryReady: boolean;
  hasMedia: boolean;
  workView: boolean;
  onWorkViewChange: (value: boolean) => void;
  onlyUnplayed: boolean;
  onOnlyUnplayedChange: (value: boolean) => void;
  compactLibrary: boolean;
  onCompactLibraryChange: (value: boolean) => void;
  sortField: LibrarySortField;
  onSortFieldChange: (value: LibrarySortField) => void;
  sortDescending: boolean;
  onSortDirectionChange: () => void;
  folders: readonly LibraryOptionsFolder[];
  folderBusy: boolean;
  onBrowseFolder: (id: string) => void;
  onScanFolder: (id: string) => void;
  onReauthorizeFolder: (id: string) => void;
  onRemoveFolder?: (id: string) => void;
};
