import type {LibrarySortField} from '../media/librarySort';
export type LibrarySortControlProps = {
  sortField: LibrarySortField;
  sortDescending: boolean;
  onSortFieldChange: (field: LibrarySortField) => void;
  onSortDirectionChange: () => void;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
};
