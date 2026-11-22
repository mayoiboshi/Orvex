# One-way same-decoder visual fallback (0010, default off)

This source experiment adds `ORVEX_VISUAL_FALLBACK=0` by default on exact 0008.
It does not opt any RN/user source into composition, build an app, or prove actual
AVKit behavior. The new path is intentionally one-way for the renderer lifetime.

## Actual flow

Actual prepareDisplay installs a visual observer before typed controller binding.
A rejected composed frame, early return, failed layer or other publisher revoke
requests fallback. If a usable original sample exists in that RenderPicture call,
it and an owned copy of that call's current rendered SPU form one pending item.
Further frames skip composition and replace that pending item. A gap carries nil
cue explicitly. An unsupported/malformed cue also clears rather than reusing the
previous cue; it does not imply that unsupported subtitles render correctly.

Main requests **only the ObjC PiP controller's formalClose**, not renderer close,
player pause/stop, seek or media replacement. It allocates at most one new stock
video/subtitle host and consumes original samples on that host. The old PiP
contentSource is never pointed at the new layer. New stock does not prepare or
reserve another PiP controller. All views and immutable identity are captured;
queued work does not read raw vout pointers. The ordinary non-opt-in path remains
stock. When no native PiP controller exists at renderer creation, no composed
binding/output ever existed and the renderer keeps the original stock path.

The original RenderPicture date-to-CACurrentMediaTime mapping is preserved byte
for byte; original sample timing is not rewritten. The fallback retains the exact
stock sample, not a second decode, file request or screenshot. Main dispatch can
make a frame late. If the next usable input is absent, there is no promise of an
immediate replacement image. The new host may show its black background while
waiting. Failed new-host allocation is attempted once and remains fail-closed.

## Old visual lease versus VLC window lifetime

A bound old publisher/controller/layer and old view objects survive until the
exact typed DidStop or distinct NeverStarted cleanup callback. The old visual
lease explicitly keeps the publisher's weak controller sink alive even if the
renderer is destroyed first. With no callback, this one binding stays retained;
no timeout or synthetic acknowledgment releases it. A wrong binding cannot
clean up it or a newer host. The existing global controller reservation prohibits
another authorized PiP binding while this one is draining.

**Retaining an old view object does not mean leaving it attached to VLC's window.**
Review found that distinction was initially missing: VLCVideoUIView.disable
asserts that its child count is zero. On source close, main removes both old and
new view children before the queued window Disable, but keeps bound old view/
layer objects and AVKit source alive until the typed callback. Removing a view
from its superview is not an AVKit stop/detach acknowledgment. Its visual effect
on an active real PiP still requires device testing.

The exact frozen core order is StopDisplay → ReleaseDisplay → display close,
then DisableWindow. Renderer close and the C window Disable enqueue onto main
in that order. The fallback closes synchronously for new submissions and queues
its view removal before Disable. Main-queue reentrancy during host creation is
checked; partially attached children are removed on failed installation. A source
that never bound performs ordinary view destruction on close without inventing
a typed stop result. Bound lease object release remains callback-only.

## Bounds and cue fidelity

There is one new host, one pending original sample/cue, and at most one consuming
item. A cue copy has at most 16 ARGB regions and 32 MiB of tightly copied bytes;
padding and x/y offsets are checked. Core Graphics owns those copied bytes after
VLC borrows end. Existing stock CG image/alpha/backing-geometry semantics are
retained. No text-track identity is inferred from SPU order or region count.

These limits are not a whole-process memory bound. The currently displayed cue,
one consuming cue, pending cue and producer copy can coexist. AVFoundation may
retain enqueued samples; its real queue depth is not established by fake-layer
host tests. No buffering indefinitely while waiting for didStop is added: new
inline frames continue independently while only the old visual binding drains.
A failed new stock layer/background resource recovery is not implemented here;
that is a remaining runtime behavior check, not an excuse to flush the old layer.

## Verification

`python3 scripts/test-visual-fallback.py --vlc /path/to/frozen/vlc` replays exact
0010, checks actual iOS preprocessed factory and offer callsites, compiles gate
0/1 plus arm64 renderer/fallback/publisher/mailbox objects, and extracts the real
prepare/create/offer/close/RenderSubpicture source into a synthetic host. It also
extracts actual VLCVideoUIView add/remove/enable/disable and C Disable wrapper,
with assertions enabled, to test no-ACK main/background source teardown.

Host cases cover original sample/PTS, owned cue mutation, padded offsets, cue gap,
100-frame coalescing, old-layer isolation, no-input waiting, wrong/late/reentrant
ACK, renderer destruction before ACK, normal stock, queued host cancellation,
partial attach failure and close-during-attach. AVKit and UIKit drawing are fake;
no successful device playback, selected ASS provenance or subtitle-capable app
package is claimed. Parent 0008/owned regressions are rerun when helper APIs change.
