export type SettingsOptionItem = {
  value: string;
  label: string;
  selected: boolean;
};

export type SettingsOptionMenuProps = {
  title: string;
  value: string;
  options: SettingsOptionItem[];
  dark: boolean;
  tintColor: string;
  disabled?: boolean;
  onSelect: (value: string) => void;
};
