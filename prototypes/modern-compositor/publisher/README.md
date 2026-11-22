# First actual composed publisher: isolated, default off

0008 applies to exact 0006 sample renderer, not controller 0007/0009. Its new
`ORVEX_COMPOSED_PUBLISHER` defaults to 0. Enabled compilation requires owned
preparation/shadow and excludes stock-PiP evidence/fixture modes. The controller
must separately implement the 0009 typed drain preparing protocol. No current
RN drawable implements this publisher's explicit context opt-in, and no app or
framework is built here. This is not a subtitle-capable package announcement.

## Real source path

* `VLCSampleBufferDisplay::initWithVoutDisplay` queries immutable session and
  generation from the explicit drawable protocol, before CreatePipController.
  The test checks **actual iOS preprocessed** enclosing implementation and
  initializer, including the single reachable context assignment. The first
  attempted textual anchor landed in a TV-only matcher initializer; compilation
  alone missed that. This has been corrected and the reachability check retained.
* Actual `prepareDisplay` makes a fresh publisher and hides its newly created SPU
  sibling before any output. It invokes typed formalPrepare with its UUID/session
  and waits for `pipDrainWillBindBinding:` to validate the actual AVKit controller,
  layer and current renderer. A missing factory/binding is fail-closed.
* Actual `RenderPicture` composes the current image and current rendered SPU,
  preserving the original CMSampleTimingInfo, then stages its owned sample. It
  returns without stock enqueue for this explicitly selected mode. Unsupported,
  early-return and exception paths synchronously revoke. Normal non-opt-in
  frames skip shadow composition in publisher-enabled builds and retain stock
  enqueue. Gate-zero behavior remains the preceding source.
* Actual `RenderSubpicture` returns in composed mode, including cue gaps. An old
  queued sibling draw checks close/mode/captured view before touching anything.
  For ordinary stock mode the original latest `sys.subpicture` draw is retained;
  it is not replaced with a differently timed captured cue.

## Commit and ownership

The existing epoch mailbox still allows one pending and one in-flight tuple.
`claimLatestForSession` adds a main-only claim using the same identity/busy gates
without requiring its separate readiness notification to have run. This avoids
losing the latest frame when a producer queues a new readiness block behind an
already queued commit. The original host-only `claimReady` contract is unchanged.

One publisher main block consumes the latest tuple, checks exact current owner
and controller/contentSource identity, admits a commit under a short lock, then
hides the captured sibling and enqueues the owned sample on the captured layer.
No external callback, AVKit or UIKit action is performed under the lock. Failed
layers revoke; no automatic flush or old layer reuse occurs. Healthy foreground
notifications do not revoke. Both tuple completion and local ownership release
are required before another tuple can be claimed.

Revocation prevents new admissions. A frame already admitted on main may finish
on its captured **old** visual binding after concurrent/reentrant revoke. This
is one bounded in-flight operation, not a guarantee of zero operations after
revoke returns. It never authorizes touching a newer layer. Exact typed detach
revokes and releases this binding; old binding callbacks cannot affect a new one.
No restoring stock output, success simulation, decoder stop or timeout is added.

The existing RenderPicture clock remains the only clock: `date - vlc_tick_now()`
is mapped onto `CACurrentMediaTime()` and used as the original sample PTS. The
publisher copies that timing exactly; it does not use media position as host PTS,
create another timebase, or retime a late frame. Main dispatch and synchronous CI
can cause lateness/drops. Those latency characteristics are not measured here.

## Evidence and remaining limits

The host extracts the actual context, prepare and submit fragments plus the
whole RenderSubpicture function. It uses fake AVKit/views but the actual publisher,
owned mailbox, typed binding and existing real 420v/ARGB compositor on synthetic
colors/cues. Tests cover current cue pixels, gap, exact timing, 100-frame
coalescing within the real pool, old queued cue, changed owner/view, unsupported,
failed layer, reentrant revoke, exact/wrong detach and notification interleaving.
The script also checks full actual renderer iOS gates 0/1, a forbidden macro
combination, and compiles renderer/publisher/mailbox arm64 objects.

Still not done: RN opt-in, selected-track revision binding, real libass conversion,
initial forced-preroll admission, seek/reconfiguration, actual AVKit transitions,
nonterminal visual fallback, device latency and reliable restart. Strict current
adapter rejection may revoke during preroll; this source must not be advertised
as ready for arbitrary local files. It provides no PiP start eligibility signal.
Unsupported input freezes this isolated fresh visual path rather than writing
stock back into an attached PiP layer. The user-facing app cannot select it yet.

Existing effective709 restrictions and two compositor pools remain. A display
layer may retain additional enqueued samples; host fake-layer retention and the
mailbox's bounded tuples do not prove the real AVFoundation renderer's queue
bound or throughput. That is a separate runtime validation prerequisite.
