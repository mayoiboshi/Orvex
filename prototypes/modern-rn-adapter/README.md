# Modern single-session RN integration (isolated developer target)

This source is now consumed by `prototypes/modern-rn-dev`, not by the stable app.
An unsigned arm64 iOS 26 development app has compiled and linked the actual RN
Fabric bridge, session, tracks, presentation broker and patched modern renderer.
This is **compile/package evidence, not device playback or working system PiP
acceptance**. Stable49, its Pods/default scheme and accepted P0 source remain
unchanged. No live VLC3-to-VLC4 handoff, second decoder or production rollout.

## Session and tracks

The RN bridge constructs one player with main/async serial event dispatch, assigns
one media, then gives its stopped player to `OrvexModernSession`. The session owns
that delegate exclusively. Numeric track tokens are session/generation scoped,
role separated, resolved against current string IDs; ambiguous, empty or removed
IDs cannot mutate selection. Snapshots report actual `isSelected`, not request
success. Subtitle off is -1. Requests emit pending, never fake applied success.

The session implements `VLCPictureInPictureMediaControlling` on that SAME player:
play/pause, time/duration, seekability, bounded seek with exactly-once completion.
Latest play/pause intent survives queued start and delayed pause. Retirement
invalidates commands/seeks immediately but retains the owner and security-scoped
leases until actual Stopped. Typed eos/error/user causes are independent of state;
Stopped alone is unknown, explicit retirement overrides EOF, error stays sticky.
The additive wrapper `playWithCompletion:` captures actual queued libvlc return,
including failure without state callbacks. Existing wrapper play is unchanged.
No timeout is treated as proof that decoding stopped.

The dev picker captures exact picker and expected live owner before obtaining a
scope. Late EOF/cancel/reuse callbacks cannot attach a subtitle or leak a lease.
A recycled Fabric view waits for actual retirement before accepting a new mount.

## Real presentation path, deliberately narrow gate

The broker owns no player and creates no AVKit controller. The renderer supplies
its actual controller and exact sample layer through a typed factory. Current
AVKit possibility gates each request; only genuine didStart makes state active.
Retired identities are rejected, cancellation handles late start, and failure
never stops inline playback. Same-session playback changes invalidate AVKit state.

The default-disabled reproducible patches in `renderer/` add typed forwarding,
main-thread AVKit teardown, and retained Objective-C controller/layer lifetime
instead of queued access to retired C structures. Formal compilation excludes
continuous and visible fixture modes. Only two renderer objects are recompiled
into a cloned thin archive; accepted P0 sources/binaries are never overwritten.
The ordinary inline renderer is preserved when the observer factory returns nil.

**Only the exact bundled synthetic clock/tone MP4 may obtain an observer.** It is
SHA-verified, has no subtitles, and is not customer media. Normal document-picker
sources get inline playback, no PiP. Adding a sidecar retires PiP first. Automatic
PiP is disabled. No-subtitle sample is NOT delivery of requested subtitle PiP.
The next renderer step must adapt accepted B12 compositing using the current
selected embedded/sidecar track, nonterminal unsupported-format fallback, and
same source/time without reusing proof-only termination behavior.

## Executed checks and limits

- Track adapter host: 19 actual-source assertions.
- Session host: 43 assertions, including both rapid intent orders and stale seeks.
- Broker: 23; extracted real renderer forwarding/close plus broker: 31.
- Picker: 7 extracted callback assertions including late nil-owner rejection.
- Complete patched controller and sample-layer SDK syntax, gates 0/1.
- Actual incremental wrapper and unsigned RN app build/link succeeded.
- Package checked: single VLCKit (no MobileVLCKit), actual RN/session/broker
  symbols, matching embedded wrapper/sample/JS hashes, no app signature/profile.

Host fakes and syntax cannot establish AVKit callback behavior, pixels, codecs,
audio route/interruption, foreground/background, return-to-app UI or hardware
performance. None of those device checks ran. Explicit stop/EOF and selected
subtitle preservation still need real device acceptance before broader enablement.

Replay scripts: `prepare-modern-stopping-patch.py`,
`test-modern-stopping-callback.py`, `test-modern-track-adapter.sh`,
`test-modern-session.sh`, `check-formal-pip-controller.py`,
`test-modern-pip-presentation.sh`, `test-formal-pip-forwarding.py`,
`test-modern-dev-picker.py`. See the sibling dev README for target/package scope.

### Production-compatible track ownership (candidate source only)

`OrvexModernProductionTracks` adapts actual modern VLCKit audio/text
inventory to the production Fabric schema's integer row IDs without treating
list positions or the textual backend ID as persisted numbers. It is not
added to the legacy or current product target and cannot change Test 50.
The future product owner must create it after assigning the exact player and
media, invalidate before any media replacement/recycle (including reuse of
the same media object), and route matching track removal notifications to
`forgetTrackID`. The facade does not own VLC playback objects and has no
ASS fixture or PiP opt-in methods.

Selection submission resolves a previously issued token against a fresh typed
list. Missing/duplicate IDs are not actionable; an ID lost to removal or
ambiguity cannot revive its old token. Track Off submits the actual typed
deselect method. Readback remains separate: a matching fresh selection
notification, current media/session/generation and readback are needed
before an App command can emit `controlApplied` or persist anything.
Nothing here proves parsed intrinsic/sidecar identity or connects the
production App's asynchronous ACK/persistence lifecycle yet. In particular,
the modern live opaque track ID must not be joined to typed parsed media
tracks by guessing that its numeric suffix equals the parsed integer ID.

Run `bash scripts/test-modern-production-tracks.sh` for actual-source
macOS ASan/UBSan with stub VLC classes and iPhoneOS arm64 syntax against
the staged modern wrapper headers. No linking or device claims.

### Production track command receipts (isolated, disabled by default)

`OrvexModernProductionTrackCommands` consumes the canonical Fabric
`audioTrack`, `subtitleTrack`, `audioAuto`, and `subtitleAuto` command shape
under `ORVEX_MODERN_PRODUCTION_TRACK_COMMANDS=1`. It owns one main-thread
request at a time, checks the exact weak player/media and host generation,
and emits the canonical outcome fields only from a later typed selected-track
readback or an explicit failure. A timeout closes this lane until the host
replaces the playback owner, since an earlier VLC update can arrive late.
The lane never writes preferences. Its future host must serialize competing
track mutations, keep intrinsic/sidecar authorization and default-track capture
outside this lane, and invalidate it before retiring the mounted owner. This
patch does not register or activate it in the canonical player or establish
metadata/intrinsic-sidecar identity parity.

Check with `bash scripts/test-modern-production-tracks.sh`: stable gate-off
facade checks, gate-on host receipt tests against a substitute VLC player, and
real pinned VLCKit headers with both iPhoneOS arm64 syntax gates. No full app or
device validation is implied.

### Existing native host: candidate-local parse

`ORVEX_MODERN_PRODUCTION_MEDIA_PARSE=1` switches the isolated canonical
`NativeComponents.mm` translation unit to modern headers and the private
`OrvexModernProductionMediaParse.mm` source (include the latter in that
candidate only). The default target remains on MobileVLCKit. The actual
subtitle inventory request now queues a local `VLCMediaParser` attempt and
requires its exact relay, media, session, and generation before forwarding a
terminal result. The per-source grant follows the actual parser lifetime.
Queue rejection and cancellation are not completion; a cancelled same-media
attempt must drain before retry. Only the current successful parse can mark
metadata read-ready, not necessarily the typed embedded/sidecar identity or
proof that the inventory is empty. Those mappings and the other modern API
clusters remain separate; this is not yet a buildable modern canonical target.

`bash scripts/test-modern-production-media-parse.sh` exercises the real helper
with a stand-in parser under host ASan/UBSan and syntax-checks it against the
pinned real iPhoneOS arm64 headers. NativeComponents also passed the existing
stock iPhoneOS arm64 comparator; the modern candidate comparator eliminated
the three parse API diagnostics, leaving the separate track/metadata, thumbnail,
crop and EOF diagnostics. Neither check linked or ran the app.
