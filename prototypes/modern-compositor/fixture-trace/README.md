# Fixed fixture-only ASS flow diagnostics (0017)

Build 7 rejected the first strict A frame at raw 1071334 with zero
merged vout subtitle regions. That count alone does not distinguish a
missing ASS track, a decoder that never receives the packet, a decoder
that fails to allocate/queue, or a nonempty libass result lost before
renderer Prepare. This diagnostic change does not relax the witness or
add a retry. No raw messages, logs, files, paths, cue payload or pixels
are copied by this trace.

## Exact run ownership

The app resolves `OrvexASSFixtureTraceRegistry` with typed class API after
it verifies the fixed bundled SHA and arms the exact embedded track. One
monotonically increasing token per process (up to 2^31 - 1, never reused)
is passed in a media option and in an immutable typed fixture context.
The libass plugin declares its own integer config, default 0, then reads
the inherited value at actual decoder Create. The renderer separately
gets that same token from the existing exact fixture drawable context,
not from a global current session or guessed input number. It checks
protocol identity, exact SHA, track ID, codec, and the existing context's
session and generation. No ordinary playback route allocates a token.
The app must hold and release it with that same playback owner and
save the returned final snapshot before dropping the owner. Unsupported
frameworks have no runtime registry class.

The registry uses one bounded numeric slot. The tiny lock only updates
or copies C scalars, no ObjC methods, timers, JS, logging or engine calls.
Both decoder/renderer entrypoints drop mismatched/closed tokens. Finish
captures the active slot by value before closing; a late callback cannot
change it or contaminate a new generation. No readiness check reads any
diagnostic value. `OrvexASSNoteTrace` is hidden inside the same framework.

## Snapshot interpretation

- `attempt/opened/openFailures` distinguish actual libass plugin Create.
- Each A/B window reports real input packets seen by libass, positive
  parsed event delta (`n_events` under the existing decoder lock), new
  SPU allocation failures and calls that attempted QueueSub. Queue is
  not proof the vout accepted it; core may still discard by preroll.
- `assEmpty/assNonempty/assImageMax/firstAssTick` report actual
  `ass_render_frame` results by reconstructed stream tick. Positive
  means the image list was non-null, not that the graphics survived
  conversion or reached output. Max reports at most 64 list entries.
- `prepareNull/prepareEmpty/prepareNonempty/firstPrepareTick` come from
  timed non-forced frames in the actual renderer Prepare, before any
  composition/readiness gates, including after witness revoke and
  visual fallback. This path distinguishes null SPU pointer from a
  present struct with zero merged regions. It does not prove enqueue,
  presentation or user-visible subtitle content.
- All counters saturate at 255; ticks are first positive observations or
  0, never copied raw packet content. Windows are fixed raw A/B intervals
  [1021334,4021334) and [7021334,11021334) from 0016's verified mux origin.
  No timer, sampling beyond the two authored windows, or synthetic cue.

Source replay: `python3 scripts/test-ass-fixture-trace.py`; adding
`--compile` explicitly builds the two iOS ARM64 objects, checks gate-off
syntax and verifies plugin/cross-object symbols, and runs bounded
registry host tests. Both old sources and build outputs remain frozen.
Replace existing renderer and `liblibass_plugin_la-libass.o` exactly in
the dedicated B7 archive; do not append duplicates. Keep witness,
other framework objects, fixed bundled asset and formal app untouched.
A host proof does not exercise iPhone playback, timing, or media options.
