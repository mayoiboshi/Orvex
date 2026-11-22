# Real local video, no-text PiP candidate (Build 1)

This separate app is **Orvex 本地 PiP** (`dev.orvex.orvex.rn.real-local-pip-dev`).
It has no bundled sample and does not update Test 50 or the accepted ASS Dev.
It accepts a user-selected local MP4, M4V, MOV or MKV, leases the picker URL,
and drives the same ongoing decoder/audio session into AVKit, when the live
renderer/controller binding and format qualify. There is no extra decoder.
The system button follows the live phase and native availability, at the
right of the title's second row, and is not the existing mini-player.
Selection of another file is blocked through actual starting/active/stopping.
The screen is a scoped dev player, not a migration of the Orvex media library.

This explicit test mode starts with no subtitle rendering and no automatic
sidecar scan. These options are set **before** LibVLC owns the media. If any
subtitle track is discovered, even unselected, local PiP stays or becomes
unavailable; the file can continue the no-subtitle inline test. Unsupported
video formats also fall back inline. The pinned stock engine only supplies
strict 420v proof, so a file extension alone does not confer eligibility;
use a video with no embedded text for the device check. There is no claim
of embedded ASS/PGS, user-file subtitle composition or formal UI parity.
General subtitles need a robust, live current-track and composed output
identity and lifecycle proof, not the accepted named ASS sample witness.

## Offline unsigned reproduction

Use a new `build/modern-rn-real-local` output. Source generator independently
checks the frozen stock archive's final-package manifest and wrapper Mach-O,
and references that framework directly; no engine/wrapper build/clone.
Set `ORVEX_MODERN_DEV_VARIANT=real-local ORVEX_ASS_DEV_BUILD=1`, keep the
cached RN folder/products variables from the normal modern developer build.
Run `scripts/bundle-modern-dev-offline.py --variant real-local` with the
existing React Native node_modules, run the Ruby generator and wire helper,
then generic iPhoneOS arm64 Release with code signing off and max two jobs.
Use the same single build lock, with at least 45 GiB free. Run
`python3 scripts/verify-real-local-pip-package.py` to check embedded framework
tree provenance, one engine only, UUID matching dSYM, no media and no signature
profile files, and to produce the hash-pinned final package manifest.

The local automated checks are not a physical device pass. No signing,
installation, or launch was executed. If separately authorized, use two files
you own:

1. A local SDR Rec.709 H.264 MP4, 8-bit, square pixels and **no subtitle
   tracks**. Open it from Files and wait for the upper-right action. A tap
   requests a real AVKit start but does not declare success. Observe the
   floating picture, switch to another app, then use the system float's
   return/close action. Check position/audio did not jump or restart and
   inline playback remains usable on return. Switching apps, restoring or
   failed restoration are not device-verified. This single-screen app does
   not drive a fake navigation restoration; if Apple does not foreground
   it, return manually. Real matching `didStop` returns the inline state;
   a start failure does not stop or replace the existing decoder.
2. A locally selected video with even one dormant embedded subtitle
   track. Inline video in this intentionally no-text preview may play
   without text, but the system button must not become usable. Repeat
   separately with an incompatible video format if available; the
   documented expected result also omits the button.
