/* eslint-env node */
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const IOS_ROOT = path.join(ROOT, 'ios/OrvexRN');

// Put implementations (.mm) before headers (.h) so method-slicing contract checks
// find implementation bodies before forward declarations.
const NATIVE_COMPONENT_PARTS = [
  'Native/OrvexNativeCommon.mm',
  'Native/OrvexFolderAccess.mm',
  'Native/OrvexThumbnailCache.mm',
  'Native/OrvexShellComponents.mm',
  'Player/OrvexPlayerSupportingViews.mm',
  'Player/RCTOrvexVLCPlayer.mm',
  'Player/RCTOrvexVLCPlayer+GesturesAndHUD.mm',
  'Player/RCTOrvexVLCPlayer+EpisodePicker.mm',
  'Player/RCTOrvexVLCPlayer+ControlsAndPresentation.mm',
  'Player/RCTOrvexVLCPlayer+Enhancements.mm',
  'Player/RCTOrvexVLCPlayer+Popovers.mm',
  'Player/RCTOrvexVLCPlayer+SubtitlePanel.mm',
  'Player/RCTOrvexVLCPlayer+Subtitles.mm',
  'Native/OrvexEdgeBackView.mm',
  'Native/OrvexNativeCommon.h',
  'Native/OrvexFolderAccess.h',
  'Native/OrvexThumbnailCache.h',
  'Player/OrvexPlayerSupportingViews.h',
  'Player/RCTOrvexVLCPlayer+Private.h',
];

function readNativeFile(relPath) {
  return fs.readFileSync(path.join(IOS_ROOT, relPath), 'utf8');
}

function readNativeComponentsSource() {
  return NATIVE_COMPONENT_PARTS.map(readNativeFile).join('\n');
}

function readPlaybackEnhancementsSource() {
  return `${readNativeFile('OrvexPlaybackEnhancements.h')}\n${readNativeFile('OrvexPlaybackEnhancements.mm')}`;
}

module.exports = {
  NATIVE_COMPONENT_PARTS,
  readNativeFile,
  readNativeComponentsSource,
  readPlaybackEnhancementsSource,
};
