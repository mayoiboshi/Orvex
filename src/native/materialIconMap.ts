/**
 * The small, explicit subset of Flutter Material Icons used by RN screens.
 * Values are copied from the matching Icons.* constants in Flutter's generated
 * packages/flutter/lib/src/material/icons.dart and rendered by the vendored
 * Flutter MaterialIcons-Regular font.
 */
export const ORVEX_MATERIAL_ICON_MAP = {
  'ellipsis': {name: 'more_horiz_rounded', codePoint: 0xf8d9},
  'magnifyingglass': {name: 'search_rounded', codePoint: 0xf013d},
  'plus': {name: 'add_rounded', codePoint: 0xf537},
  'xmark': {name: 'close_rounded', codePoint: 0xf647},
  'play.fill': {name: 'play_arrow_rounded', codePoint: 0xf00a0},
  'pause.fill': {name: 'pause_rounded', codePoint: 0xf0056},
  'info.circle': {name: 'info_outline_rounded', codePoint: 0xf815},
  'info.circle.fill': {name: 'info_rounded', codePoint: 0xf816},
  'play.rectangle.on.rectangle': {name: 'video_library_outlined', codePoint: 0xf488},
  'play.rectangle.on.rectangle.fill': {name: 'video_library_rounded', codePoint: 0xf027a},
  'folder.badge.plus': {name: 'create_new_folder_outlined', codePoint: 0xef8c},
  'folder': {name: 'folder_rounded', codePoint: 0xf77e},
  'folder.outline': {name: 'folder_outlined', codePoint: 0xf091},
  'chevron.right': {name: 'chevron_right_rounded', codePoint: 0xf63b},
  'chevron.left': {name: 'chevron_left_rounded', codePoint: 0xf63a},
  'trash': {name: 'delete_outline_rounded', codePoint: 0xf696},
  'sparkles': {name: 'auto_awesome_rounded', codePoint: 0xf596},
  'paintbrush': {name: 'palette_rounded', codePoint: 0xf0041},
  'circle.lefthalf.filled': {name: 'contrast_rounded', codePoint: 0xf02f1},
  'eye': {name: 'visibility_rounded', codePoint: 0xf0293},
  'hand.tap': {name: 'touch_app_rounded', codePoint: 0xf0245},
  'speedometer': {name: 'speed_rounded', codePoint: 0xf01b5},
  'aspectratio': {name: 'aspect_ratio_rounded', codePoint: 0xf581},
  'forward.end': {name: 'skip_next_rounded', codePoint: 0xf0192},
  'slider.horizontal.3': {name: 'tune_rounded', codePoint: 0xf0258},
  'arrow.up.arrow.down': {name: 'sort_rounded', codePoint: 0xf01a8},
  'checkmark': {name: 'check_rounded', codePoint: 0xf636},
  'captions.bubble': {name: 'subtitles_rounded', codePoint: 0xf01ef},
  'clock': {name: 'restore_rounded', codePoint: 0xf010b},
  'rectangle.stack': {name: 'view_carousel_rounded', codePoint: 0xf0283},
  'doc.text': {name: 'layers_clear_rounded', codePoint: 0xf846},
  'music.note': {name: 'audiotrack_outlined', codePoint: 0xeea6},
  'checkmark.circle.fill': {name: 'check_circle_outline_rounded', codePoint: 0xf634},
  'circle': {name: 'radio_button_unchecked', codePoint: 0xe504},
  'arrow.down': {name: 'arrow_downward_rounded', codePoint: 0xf575},
  'arrow.up': {name: 'arrow_upward_rounded', codePoint: 0xf57e},
  'square.grid.2x2': {name: 'grid_view_rounded', codePoint: 0xf7c4},
  'list.bullet': {name: 'view_list_rounded', codePoint: 0xf028a},
  'clock.arrow.circlepath': {name: 'history_rounded', codePoint: 0xf7ef},
  'house': {name: 'home_outlined', codePoint: 0xf107},
  'house.fill': {name: 'home_rounded', codePoint: 0xf7f5},
  'gearshape': {name: 'settings_outlined', codePoint: 0xf36e},
  'gearshape.fill': {name: 'settings_rounded', codePoint: 0xf0164},
  'safari': {name: 'explore_outlined', codePoint: 0xf037},
  'safari.fill': {name: 'explore_rounded', codePoint: 0xf724},
  'arrow.down.circle': {name: 'download_rounded', codePoint: 0xf6df},
  'arrow.clockwise': {name: 'refresh_rounded', codePoint: 0xf00e9},
  'link': {name: 'link_rounded', codePoint: 0xf85a},
  'film': {name: 'video_library_rounded', codePoint: 0xf027a},
} as const;

export type OrvexMaterialSymbolName = keyof typeof ORVEX_MATERIAL_ICON_MAP;

export function materialIconCodePoint(symbolName: string): number | undefined {
  return ORVEX_MATERIAL_ICON_MAP[symbolName as OrvexMaterialSymbolName]?.codePoint;
}
