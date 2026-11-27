import pathlib

NATIVE_COMPONENT_PARTS = [
    "Native/OrvexNativeCommon.h",
    "Native/OrvexNativeCommon.mm",
    "Native/OrvexFolderAccess.h",
    "Native/OrvexFolderAccess.mm",
    "Native/OrvexThumbnailCache.h",
    "Native/OrvexThumbnailCache.mm",
    "Native/OrvexShellComponents.mm",
    "Player/OrvexPlayerSupportingViews.h",
    "Player/OrvexPlayerSupportingViews.mm",
    "Player/RCTOrvexVLCPlayer+Private.h",
    "Player/RCTOrvexVLCPlayer.mm",
    "Player/RCTOrvexVLCPlayer+GesturesAndHUD.mm",
    "Player/RCTOrvexVLCPlayer+EpisodePicker.mm",
    "Player/RCTOrvexVLCPlayer+ControlsAndPresentation.mm",
    "Player/RCTOrvexVLCPlayer+Enhancements.mm",
    "Player/RCTOrvexVLCPlayer+Popovers.mm",
    "Player/RCTOrvexVLCPlayer+SubtitlePanel.mm",
    "Player/RCTOrvexVLCPlayer+Subtitles.mm",
    "Native/OrvexEdgeBackView.mm",
]


def read_native_file(root: pathlib.Path, rel_path: str) -> str:
    return (root / "ios/OrvexRN" / rel_path).read_text(encoding="utf-8")


def read_native_components_source(root: pathlib.Path) -> str:
    return "\n".join(read_native_file(root, rel) for rel in NATIVE_COMPONENT_PARTS)


def read_native_components_implementations(root: pathlib.Path) -> str:
    return "\n".join(
        read_native_file(root, rel)
        for rel in NATIVE_COMPONENT_PARTS
        if rel.endswith(".mm")
    )
