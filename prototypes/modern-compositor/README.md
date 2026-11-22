# Fixed-output compositor: host-only prototype

This is deliberately not linked into RN, VLC or AVKit. It renders synthetic Mac
pixels with actual Core Image, using either requested software rendering or an
explicit Metal device/context. It does not select subtitles or claim real-media
PiP support. No iOS package was rebuilt for this experiment.

One instance binds to its creating thread and fixed dimensions (at most
1920×1080), creates one reusable CIContext, and has a CVPixelBufferPool with an
allocation threshold of three. A fourth retained output fails immediately as
PoolBusy, and releases restore capacity. This bounds **output pool allocations**,
not Metal/Core Image private caches, total process memory, or a future queue.
Rendering waits for the actual CIRenderTask completion before borrowed input can
be released. No asynchronous block retains a VLC pointer.

Input scope is intentionally strict: explicit sRGB BGRA with no contradictory
transfer/primaries, YUV matrix, HDR, aperture or aspect metadata. NV12/P010, HDR,
rotation, aperture mapping and changing resolution are not implemented. Every
accepted frame, including no cue, is rendered to fresh/reused fixed BGRA sRGB
output. There is no original-sample fast path that switches pixel format.

The region helper copies padded/offset straight ARGB into owned premultiplied
BGRA, applies region opacity once, and maps top-left geometry. Clamping before
scaling then exact cropping prevents boundary-alpha dilution discovered by the
actual 1×1 half-alpha test. Regions must fit the canvas; no clipping or inferred
geometry. At most 16 regions and one 1080p total placed area; each source copy is
capped at 8 MiB. The eventual vout adapter must bound aggregate source bytes too.

## Actual host checks

Run `python3 scripts/test-fixed-compositor.py`. Compilation has a 60-second limit;
execution has a 90-second limit. Only generated colors/geometry/cues are used.

Latest run: **496 assertions**, software-requested and Metal modes, including:
- Four source corners and padded 2×2 ARGB cue corners with nonzero x/y offsets.
- Owned cue data survives mutation of the source bytes; partial alpha applied once.
- Cue/gap and transparent cue, top-left orientation, fixed BGRA every frame.
- Pool saturation/recovery and exactly one context per instance.
- Short byte buffer, bad alpha, infinite region, changed resolution, missing
  color metadata and contradictory PQ metadata rejected without input mutation.
- Every throughput frame changes an input pixel and verifies its output value.

`host-results.json` is the captured local run, not an iPhone benchmark. Five
warm-up frames are excluded; 30 measured frames alternate cue and no cue. At
1080p: requested software p50 1.27 ms/p95 2.56 ms/max 4.30 ms; Metal p50 1.44 ms/
p95 1.97 ms/max 4.39 ms. Context creation, decode, subtitle rasterization, AVKit,
full changing video, thermal soak and route transitions are not included.
These numbers justify a narrow next experiment, not a production latency budget.
