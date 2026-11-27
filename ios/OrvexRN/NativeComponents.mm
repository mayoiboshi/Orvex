//
// OrvexRN iOS Native Components Index
//
// Previously a monolithic compilation unit (12,336 lines); split into focused
// modules compiled directly by OrvexRN.xcodeproj:
//
// - Native/OrvexNativeCommon.{h,mm}       Shared feature macros, resume/seek helpers, color/glass/path utilities
// - Native/OrvexFolderAccess.{h,mm}       Folder & file security-scoped grants and document picker
// - Native/OrvexThumbnailCache.{h,mm}     Disk-cached video thumbnail extraction
// - Native/OrvexShellComponents.mm        RN dependency provider, system tabs, settings, glass/thumbnail/symbol views
// - Native/OrvexEdgeBackView.mm           Interactive edge-back gesture & retained glass presentation owner
// - Player/OrvexPlayerSupportingViews.{h,mm}  Fullscreen VC, scrims, episode cell, speed boost HUD, transport relay
// - Player/RCTOrvexVLCPlayer+Private.h    Player interface, @package ivars, internal category declarations
// - Player/RCTOrvexVLCPlayer.mm           Core lifecycle, Props/Commands dispatch, EOF/Resume/Progress state
// - Player/RCTOrvexVLCPlayer+GesturesAndHUD.mm      Double-tap, pan, long-press, volume/brightness/tap HUDs
// - Player/RCTOrvexVLCPlayer+ControlsAndPresentation.mm  Controls layout, fullscreen presentation, PiP buttons
// - Player/RCTOrvexVLCPlayer+EpisodePicker.mm       Fullscreen episode picker overlay & collection data source
// - Player/RCTOrvexVLCPlayer+Popovers.mm            Speed/Audio/Settings/Chapters/SleepTimer/PlaybackEndMode popovers
// - Player/RCTOrvexVLCPlayer+Enhancements.mm        Background audio/PiP, Now Playing, chapters, sleep timer, skip intro, scrub preview
// - Player/RCTOrvexVLCPlayer+SubtitlePanel.mm       Subtitle panel root & sub-page UI rendering
// - Player/RCTOrvexVLCPlayer+Subtitles.mm           Embedded/directory/online/AI/external subtitle tracks, fonts & live styling
//
