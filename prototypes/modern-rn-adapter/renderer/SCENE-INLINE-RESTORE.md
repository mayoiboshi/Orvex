# Exact-route scene restoration probe

0019b is opt-in via `ORVEX_FORMAL_PIP_SCENE_RESTORE=1` in both the renderer
and isolated modern app. The checked-in default and all released build
configurations remain unchanged. 0019's visible-only probe remains available.

An actual AVKit Restore request goes through the exact bound renderer and
broker. If the same existing route is already foreground and visible, reply
success immediately. Otherwise, ask UIKit to activate only the existing
`UISceneSession` containing the current same-player window. No new window,
scene, player, playback, seek, or navigation is requested. The isolated
single-screen app keeps that route mounted; a missing or replaced route
is not restored by this probe.

Listen only to activation of that scene and key changes of that window;
a disconnect or error fails. Accept only after the original window, scene,
owner, session generation, output layer ancestry, and visible/key state still
match, and broker plus renderer still bind the same controller and layer.
No visibility is inferred just from requesting activation. One pending
attempt is allowed; stale/duplicate replies do not complete it again.
The UIKit observers are removed on completion or after 1.5 seconds;
the broker has an independent 2-second fail-closed deadline.
DidStop and retirement end the exact outstanding request, not any later one.
The system Close action does not enter this restoration method.

Checks: `python3 scripts/test-inline-pip-restore.py --scene` exercises the actual
patched delegate and broker with fake AVKit and activation results (97 checks),
including duplicate, unchanged hidden state, intervening Stop, replacement,
timeout and late response; it also syntax-checks the real renderer for iOS
arm64 at gates 0/1. The native app implementation separately passed iOS arm64
syntax in both modes. UIKit notification order, request acceptance, actual
scene activation, same-frame playback recovery, and navigation/retained route
behavior of the formal App are not device- or runtime-verified. No package
rebuild, signing, phone operation, or publication performed.
