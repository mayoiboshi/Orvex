# Fixed ASS-only transient CV pool pressure (0018)

Build 9 selected its exact ASS track and reached stage 1 with a live-ready
PiP entry, then reported `ASS-110/2` (CV pixel buffer allocation threshold)
around A at raw tick 1221334. This did not show an actual PiP start. Two
three-buffer pools were indistinguishable at that point. The adapter now
distinguishes normalization from final subtitle composition pressure; no
pool grows or changes API.

The gate defaults off. Only the exact witness/typed controller binding,
verified fixed ASS context, direct 512×288 420v route and allocation
threshold status enter the soft path. Unsupported pixel/format/cue,
failed layer, timing, controller, and renderer failures are still terminal.
The skip is separate from submitted/enqueued. It publishes no sample,
fake subtitle, stage increment or old/stock cue to the current layer.

At most two distinct timed frames per episode and eight over the entire
generation may be skipped. A duplicate raw tick is not another distinct
frame but does not move the clock deadline. The hold uses monotonic uptime
and one main deadline per episode (at most 150ms); a recovered/retired/old
epoch cannot be revoked by a late task. Genuine timeout/skip exhaustion
uses the original publisher revoke + same-decoder visual fallback, with
terminal `ASS-501/1` for normalization and `ASS-501/2` for composition
(the first pressure source of that episode). A recovered episode does
not consume first-terminal diagnostics.

Pending pressure is separate from witness validity/revocation. Main
publication checks the exact binding and drops queued raw ticks no newer
than the latest skip. An in-flight frame already admitted to the exact
layer may finish; if pressure is newer it cannot restore availability or
advance proof. Only the normal successful enqueue witness callback for a
strictly newer correctly re-inspected non-neutral frame with valid ACK
clears the provisional hold. If no frame arrives, the wall deadline still
terminates the publisher. The separately gated broker reads the pending
flag to prohibit new stale starts; registry diagnostics do not authorize
start. No timebase, AVKit controller, track, or audio changes here.

`python3 scripts/test-ass-pool-pressure.py --compile` validates exact
B9 replay; builds four new ARM64 objects including gate-off syntax; and
runs 43 focused actual witness/publisher host and policy checks against
synthetic pixel buffers and fake AVKit. Checks include old pending tuple,
recovery, neutral A, missing ACK, stale deadline, third busy, 8 total and
silent stream timeout. This is not a device test of actual pool occupancy
or public AVKit completion. Replace only the renderer, adapter,
publisher and witness members in the isolated archive; all other code
including trace/libass, actual pools and asset remain unchanged.
