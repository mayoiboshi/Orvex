# Proposed next vout splice, not applied

The accepted source checkpoint is `e661e689f1f24b6eb26392fc027f36a1805ada51`.
This prototype changes no renderer, native bridge, dev target or P0 artifact.

## Actual insertion boundary

The pinned P0 `VLCSampleBufferDisplay.m` already passes the current
`vlc_render_subpicture *fixtureSpu` to RenderPicture. Its existing fixture-only
call near line 1518 invokes `OrvexCreateFixtureSample`. The original function
returns the original sample on cue gaps (line 169), otherwise builds BGRA with a
new context/device. Its caller terminates the proof endpoint on unsupported
formats. Neither that output fast path nor that terminal policy may be reused.

A practical replacement is a separate formal-gated branch **before enqueue**:

1. Capture the current original sample timing, source/layout format scalars,
   exact layer identity and current session/renderer generation while the core
   lease is live. Never asynchronously access `vd`, picture or rendered regions.
2. Validate a reviewed source-format conversion. This prototype accepts only
   sRGB BGRA; actual decoder NV12/P010 require explicit range/transfer/primaries
   validation and conversion tests before connection, not relabeling attachments.
3. Map each current rendered ARGB region through the accepted B12 viewport and
   aperture mapping. Copy during the callback with aggregate byte/area bounds.
   These regions come from the current VLC-selected embedded or external track;
   do not ask RN to recreate ASS or maintain a second track selection cache.
4. One compositor per renderer epoch produces BGRA even with zero regions.
   Wrap its completed output in a sample preserving the original presentation
   timing. Publish only to the captured layer if owner/generation still match.
   No second decoder or source/time replacement. No app-visible feature yet.
5. Suppress the separate inline subtitle overlay only on frames actually using
   the composited output, otherwise the subtitle is drawn twice. Restore the
   normal overlay together with normal original-frame enqueue on inline fallback.

## Failure and PiP-to-inline fence still required

Unsupported format, allocation pressure or rendering failure must never stop the
player/audio, mark natural EOF, or invoke a proof terminal endpoint. Before PiP is
requested, keep upstream inline rendering and report PiP unavailable.

If PiP is active/starting, do not put an uncomposited replacement into the shared
layer while the system window can still show it. Request stop through the exact
broker/controller generation and await its genuine didStop (or an independently
verified closed/non-startable controller state). A stop request alone is not an
acknowledgment. Ignore stale acknowledgments and stop late starts.

Render thread must not block on main/AVKit: while pending, retain at most one
latest original sample for inline restoration, replacing/releasing older leases;
keep audio untouched. Last good composite may remain displayed. On confirmed
stop, atomically restore the current renderer's normal sample/overlay path and
make PiP unavailable for that epoch. Never let a retired callback flush a newer
layer. Current broker has no typed renderer stop-ack notification, so this is an
explicit integration task, not implemented by this host prototype.

If stop acknowledgment never arrives, audio still must not be paused and memory
must not grow. A real, tested controller-detach/close fallback is necessary before
shipping; a timer cannot pretend stop succeeded. This unresolved presentation
case is why the host compositor alone does not make normal-source PiP safe.

## Required next evidence

- B12 geometry/padding/crop and selected embedded/sidecar cue changes passed into
  this actual compositor, including cue gaps and no selected subtitle.
- Real source-format conversion (initially bounded SDR709 NV12) with known color
  vectors and metadata; P010/HDR/rotation outside scope until separately tested.
- Sample timing and output pool leases under renderer backpressure.
- Host state tests: unsupported-before-start, unsupported-during-start/active,
  late didStart, real didStop, failed stop/detach, replacement epoch, recycle/EOF.
- Separately authorized iPhone runtime: pixels, latency, audio continuing during
  fallback, actual selected ASS styling, foreground/background and restore UI.

Do not open the previous proof macros or remove the current synthetic-source
eligibility gate until those source and runtime prerequisites are met.
