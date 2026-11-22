# Default-off effective709 420v RenderPicture shadow integration

This supersedes only the format-blocking part of the earlier `VOUT-SHADOW.md`.
The old `08d2b8e` checkpoint and `0003` patch remain independently replayable.
No app/framework link, actual VLC run, selected-track acceptance or ordinary-file
PiP enablement is included. `ORVEX_FORMAL_VOUT_SHADOW` still defaults to zero.
Original enqueue and subtitle sibling content/ownership remain unchanged.

## Trusted call-site boundary

`0004-effective709-shadow.patch` is applied after exact `0003` bytes. It captures
`sys->converter == NULL` on the live vout owner **before** dst creation/conversion
and release. The real shadow call passes that value to a new explicit adapter
entry. The old entry supplies NO and cannot silently infer direct CVPX access.
The checker pins both patch hashes, checks snapshot/call order in the replayed
source, and compiles complete renderer gate 0/1. This is source evidence, not a
running converter or decoder test.

For the new route, picture, source and display descriptors must ALL be
CVPX_NV12, effective Rec.709 primaries/transfer/matrix, limited range, full coded=
visible=actual CV dimensions, zero offsets, square positive SAR, normal
orientation, rectangular 2D and no HDR metadata. The direct snapshot must be true;
actual CV FourCC must be 420v. The separately reviewed bridge then checks actual
plane geometry, typed709 attachments, square PAR and a strict attachment allowlist.
420f, converter outputs, raw NV12, crop, conflicting range/colors and unknown
metadata do not fall through to a permissive route. Existing packed-BGRA admission
is unchanged; CVPX_BGRA was not added.

This evidence remains **VLC-effective709, not source-declared709**. VLC can default
unknown source properties before filling CV tags. No original-file provenance is
inferred from matching vout and CV flags. No admission flag reaches the PiP broker.

## Actual current-SPU and ownership path

The same live RenderPicture sample and current rendered ARGB SPU enter the
existing synchronous bounded region-copy path. The new bridge produces owned
sRGB BGRA; only that owned pixel buffer enters the unchanged fixed compositor.
No source format struct or input buffer attachment is relabeled or overwritten.
Normalized buffer is released in `@finally` after actual compositor completion.
The candidate uses original sample timing unchanged and owns its composed pixels.
The renderer releases it without publishing. Original libass RGBA-to-ARGB
conversion is still not run or proven here.

Two sequential synchronous CI render waits can delay the later original enqueue
and RenderSubpicture when this debug gate is enabled. No claim of zero timing
impact, production latency or automatic fallback is made.

## Allocation accounting

Per renderer adapter, with per-frame autoreleasepool at the actual call site:

- Original CVPX frame/sample is borrowed, not copied or queued.
- **Additional bridge pool:** at most three normalized BGRA pixel buffers.
- **Existing compositor pool:** at most three composed BGRA pixel buffers.
- At most one explicit normalized +1 lease is held by a synchronous adapter call;
  `@finally` releases it on success, unsupported, pressure or thrown compositor.
- Region source-plane validation caps aggregate borrowed bytes at 32 MiB; owned
  cropped ARGB→premultiplied copies are bounded by that plus existing per-region,
  count and placed-area limits. They are released with the synchronous graph.
- Candidate sample/format-description wrappers do not create another pixel plane;
  retaining candidate output consumes a compositor pool slot. No pending queue.
- Two cached CIContexts are used for the 420v route (one bridge, one compositor).
  Temporary Core Image/Metal graphs, driver memory and cache internals are NOT
  bounded by the six-surface limit. Padded row strides are not assumed to equal
  width×4. This is not a total-memory guarantee.

Output pressure returns PoolBusy; there is no allocation retry/wait loop. The
original inline path proceeds after the shadow attempt. Tests hold three composed
candidates, reject a fourth, then release one and successfully recover.

## Executed checks

With `--vlc` pointing to the pinned existing configured source:

- `python3 scripts/check-vout-shadow.py --vlc <source>`: exact patch replay and
  trusted snapshot ordering; complete renderer syntax gate 0/1; four standalone
  iOS arm64 objects. `nm` verifies renderer→adapter→effective709 bridge references.
  **No archive/framework/app link.**
- `python3 scripts/test-vout420.py --vlc <source>`: **84 assertions**, actual VLC
  struct types with generated CV420v pixels and ARGB cue in software-requested and
  Metal modes. Covers old-entry/no-direct rejection, current cue/gap/change, exact
  timing/epoch/invalid DTS, output cleanup, pool pressure/recovery, independent
  source/display/picture range/transfer/chroma/geometry conflicts, crop/rotation/
  HDR/PAR, actual420f despite limited descriptors, source immutability and recovery.
- `python3 scripts/test-vout-shadow.py --vlc <source>`: previous **66** BGRA/region/
  timing/rejection assertions still pass.
- The independent `f78f29e` color proof's **148** assertions are rerun unchanged.
  Its oracle shares Apple's RGB profile and does not independently validate that
  transfer profile or the original stream. This increment does not expand it.

Ignored receipts: `build/vout-shadow/{compile-receipt,host-receipt,host420-receipt}.json`
and `build/effective709/results.json`. No real media or device input.

Next gates remain actual controlled VLC execution and format compatibility,
atomic sample/SPU publication, same-layer/epoch fencing, genuine stop acknowledgment,
inline restoration, actual selected subtitle conversion and device pixels/audio.
No visible rendering switch or presentation code is changed by this checkpoint.
