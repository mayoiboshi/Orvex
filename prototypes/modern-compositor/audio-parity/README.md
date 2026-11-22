# Modern VLC exact-quad stereo parity

Test 50's VLC 3.7.5 fix (Orvex commit `9310f64`) is intentionally
replayed byte-for-byte against the pinned P0 modern VLC `f7caf792…` source.
This independent one-patch queue does not overlap the ASS/video patches.
The previous modern framework does not contain this fix.

The patch changes exact FL/FR/RL/RR FL32 to ordinary stereo at equal
rates, matching before stripping LFE. The scalar output is
`0.58578644 * front + 0.41421356 * rear` on each side. Other masks
and existing optimization paths are unchanged. In the modern tree,
the four-channel FLAC mapping has exactly that layout;
`audiounit_ios.m` requests the non-spatial format via
`avas_PrepareFormat`, which requests stereo on two-channel sinks;
`src/audio_output/filters.c` remixes in FL32 before resampling. The
simple converter has score 10, compared with trivial at 1. This traces
the intended route; it is not a run-time module selection claim.

```sh
python3 scripts/test-modern-quad-parity.py
# For a later aggregate build: choose a new, unused feature build directory.
python3 scripts/test-modern-quad-parity.py --output build/modern-quad-parity
```

The test fingerprints and replays the actual modern source in scratch,
exercises exact coefficients, channel impulses, clipping boundaries,
silence, canaries, format/rate checks and 261,121 mask pairs with the
pre/post modern dispatch under ASan/UBSan and optimized clang. It
then compiles an iOS arm64 replacement with the frozen module recipe's
actual expanded flags, changing only output/dependency paths and the
scratch source path. It requires the same four public module symbols
and the new local kernel. Optional output includes the object and its
SHA-256 receipt, including frozen source and compile command identity.
Frozen source, original object and Makefile are rechecked after the run.

**Aggregate integration still required.** Start from the frozen modern
archive, prove its existing single `libsimple_channel_mixer_plugin_la-simple.o`
matches the manifest, and replace only that member for audio, together
with the independently verified new video/core objects in the single
candidate build. Check member order/count, extracted object bytes,
static module symbols and the actually linked final framework/app.
Do not substitute the old Test 50 framework or alter either frozen
baseline. No aggregate or framework link, app build, device operation
or listening test is performed by this script. For a later authorized
route check, a synthetic four-channel FLAC with separate impulses or
tones can check rear energy on the stereo sink and actual module
selection without accessing user media.
