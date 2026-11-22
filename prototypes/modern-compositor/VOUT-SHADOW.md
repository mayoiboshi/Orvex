# RenderPicture shadow-consumption increment

This stage wires and compiles the actual modern renderer call site for its live
`picture_t` and current `vlc_render_subpicture`, **without publishing a result**.
Only synthetic exact-structure host fixtures have produced a candidate; no VLC
execution has occurred, and the normal VT path is currently rejected (below).
It does not toggle the subtitle sibling, replace enqueue, create a layer/player,
stop playback, or widen PiP eligibility. Parent approved this narrower stage
because atomic sample/SPU ownership and confirmed stop fallback are unresolved.

`renderer/0003-formal-vout-shadow.patch` applies after the pinned layer-lifetime
patch. Default `ORVEX_FORMAL_VOUT_SHADOW=0`; combining it with the terminal fixture
renderer is a compile error. At RenderPicture's completed original sample, the
opt-in branch creates a renderer-owned adapter on the vout thread, synchronously
attempts to copy current regions and create a candidate, then releases any result. All original enqueue
and RenderSubpicture statements remain unchanged. A rejected shadow operation does not change the logical image/player/PiP
path. However, when enabled, region copying and synchronous GPU completion run
before original enqueue and RenderSubpicture, so they can delay inline rendering.
This is a timing perturbation, not a claim of zero side effects. This branch was
compiled, NOT run in VLC.

## Adapter contract and actual checks

The adapter compiles against the exact existing VLC headers, not hand-written
struct mocks. Six principal ABI/structure headers are pinned in the manifest;
this is not a full transitive ABI audit. Host fixtures initialize the real VLC
struct types and render synthetic owned pixels through actual Core Image and
Core Media, without linking an engine.

Accepted input is deliberately narrow: full-size uncropped BGRA sRGB, full range,
square SAR, normal orientation, 2D, no HDR/Dolby metadata, equal-aspect bounded
viewport. All three source/display/picture format descriptors must agree.
This does NOT yet accept typical decoder NV12/P010. Timing must be one ready
image sample with numeric presentation time; duration/DTS validity is preserved.
Unsupported sample attachments (including DisplayImmediately) fail closed.
There is no fabricated PTS progression rule: repeat timestamps are not rewritten.

Each current rendered region must be valid one-plane ARGB with positive pitch,
bounded rows/offsets and valid alpha. B12's bounded equal-aspect mapping is reused
in top-left coordinates; clipping is rejected, never guessed. Total borrowed
source-plane bytes are capped at 32 MiB, in addition to the compositor's region,
copy and placed-area bounds. No raw frame/SPU pointer survives the synchronous
call; output sample owns its pixels and exactly preserves timing value, scale,
flags and epoch. No stale track cache is consulted when the current SPU changes.

Executed:
- `python3 scripts/test-vout-shadow.py --vlc <pinned configured source>`: 66
  actual-structure/pixel/timing assertions, requested software and Metal.
  Covers padded/offset four-corner alpha, changed/absent current SPU, owned output,
  exact timing/epoch/invalid DTS, forced frame, invalid media tick, clipping,
  nonuniform viewport including gap, invalid vector, wrong packing/pitch,
  HDR/range/aperture/rotation and sample-attachment rejection, no original sample
  mutation, and recovery after rejection without a terminal state.
- `python3 scripts/check-vout-shadow.py --vlc <pinned configured source>`: complete
  patched renderer SDK syntax gate 0/1 and three arm64 iOS objects. `nm` confirms
  the renderer references the real adapter class. No archive/framework/app link.

Ignored evidence: `build/vout-shadow/{host-receipt,compile-receipt}.json` and logs.
A sandboxed graphics run failed before candidate production; the authorized local
Core Image/Metal run with IOSurface input completed. This does not establish an
iPhone renderer run. Existing 496 compositor host checks remain a separate test.

## Normal VideoToolbox route is still blocked

The stock RenderPicture adds a PixelAspectRatio dictionary even for 1:1 SAR
(original lines 1457–1468). The unchanged fixed compositor rejects that attachment.
VideoToolbox decoder output uses `VLC_CODEC_CVPX_NV12` and `VLC_CODEC_CVPX_BGRA`
(`modules/codec/videotoolbox/decoder.c` lines 2370/2383), whereas this shadow adapter
currently requires the packed `VLC_CODEC_BGRA` descriptor. Therefore normal VT
frames cannot yet produce a candidate here, even though the real call site and
adapter reference compile. This is an intentionally fail-closed source checkpoint,
not a working live subtitle extraction or a successful VT render test.

The next separately coordinated slice must distinguish CVPX ownership from raw
plane formats, validate square PAR instead of blindly stripping it, and establish
explicit source color/range conversion. Do not loosen these checks wholesale.

## Normal libass format boundary

The pinned `modules/codec/libass.c` emits **RGBA** (lines 297/503). This adapter
rejects raw RGBA, verified explicitly by the host negative test; it reads only
straight ARGB. The actual Apple renderer advertises only `VLC_CODEC_ARGB` through
`vd->info.subpicture_chromas` (original renderer lines 1829–1834). Core
`src/video_output/vout_subpictures.c` checks the requested chroma list and asks
its scaling/conversion filter for `chroma_list[0]` (lines 1144–1222), then uses
that converted cached region if valid (lines 1244–1247).

Thus successful normal core conversion is the **expected source route** from
libass RGBA to the render-time ARGB borrow, not a conversion performed here.
Neither libass nor that conversion filter was run in these host tests. If raw
RGBA still reaches RenderPicture, this candidate fails closed and original inline
rendering proceeds. Normal ASS/embedded/external subtitle support is NOT proven.

## Remaining blockers, not bypassed

1. Validated source conversion for actual SDR709 NV12 and clean aperture; no HDR,
   P010 or orientation expansion without color/geometry evidence.
2. Atomically owned sample+SPU output mode for one exact layer and epoch. Never
   asynchronously flip the sibling per frame; shadow currently leaves it alone.
3. Typed genuine stop acknowledgment / late-start fencing before inline fallback;
   normal audio must not be stopped, pending sample ownership must remain bounded.
4. A dormant broker or verified same-epoch retry: current formalPrepare marks itself
   prepared before a nil observer factory result. Shadow does not modify that code.
5. Controlled runtime, latency/pixels/current selected embedded and external
   subtitles, lifecycle/route testing under separate device authorization.

No full wrapper rebuild, app change, device action or ordinary-file PiP exposure.
