import type {HomeModule} from '../homepage/homeModules';

export type HomeCustomizeMenuProps = {
  dark: boolean;
  tintColor: string;
  embedded?: boolean;
  modules: HomeModule[];
  loaded: boolean;
  onToggleModule: (id: string) => void;
  onOpenSheet: () => void;
};
