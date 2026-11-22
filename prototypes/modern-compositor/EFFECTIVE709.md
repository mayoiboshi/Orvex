# Strict effective-Rec.709 420v color bridge: host proof

Separate `OrvexEffective709Bridge` leaves the previous BGRA compositor unchanged.
This is not ordinary-file eligibility: VLC may fill missing source primaries,
transfer and matrix with HD Rec.709, and YUV range with limited, before creating
CV attachments (`video_format_AdjustColorSpace`, `decoder.c` SetDecoderColorProperties).
Consistent vout/CV tags therefore mean **VLC-effective709**, not a stream-declared
709 source. No source provenance was invented or recovered by this bridge.

## Narrow color contract

Accept only actual video-range NV12 `420v`, two correctly sized/strided planes,
positive even fixed dimensions ≤1920×1080, exact typed 709 primaries/transfer/matrix,
and a positive integral square PAR dictionary. Unknown attachments in either mode
are rejected, as are crop/preferred crop, HDR, contradictory profiles and gamma.
Optional CG profile must equal Apple ITUR_709. Full-range 420f and P010 are rejected.
A caller still must validate direct CVPX/no-converter source/display/picture
ownership, matching full uncropped visible geometry, range, SAR and orientation.
The CV-only class does not make those VLC admission decisions.

Core Image decodes the actual 420v matrix/range once. `kCIImageColorSpace` overrides
only its RGB profile to Apple ITUR_709, NOT sRGB. The reusable context has linear
sRGB working space, outputs fixed sRGB BGRA, removes all prior output attachments,
and attaches only the new sRGB color space. There is no extra manual YUV matrix
on that CI image. Output pool threshold is three, with immediate PoolBusy rather
than unbounded output allocation. A per-frame autoreleasepool remains necessary:
downstream CI temporary input-image leases can keep earlier outputs alive. The
pool limit is not a total GPU/process-memory guarantee. This is a two-pass bridge
then existing compositor prototype, not a measured production pipeline.

## Actual local evidence and oracle limit

`python3 scripts/test-effective709.py` compiles a bounded Mac host and runs only
synthetic plane data. Latest **148 assertions**, requested software and explicit
Metal context; 8 asymmetric color blocks per mode. Both had maximum RGB byte error
0 against the reference at block centers (tolerance 3).

The independent reference applies BT.709 Y'CbCr inverse coefficients to the
quantized 219/224-range codes, then passes the resulting encoded RGB through the
SAME Apple ITUR_709 profile as implementation. It independently checks matrix,
range and channel ordering, **not the correctness of Apple's transfer/profile**.
This is not an independent validation of source transfer or actual decoded media.

Observed: code16 black→RGB0, code235 white→RGB255; code126 neutral→RGB121, not raw
sRGB128. This 121 is a local Apple-profile result, not a universal BT.709 equation.
Additional checks cover near-black, primary colors, UV-swapped wrong-color control,
ARGB half alpha once over normalized blue, transparent cue, cue gap, unchanged
input planes/tags, output-tag cleanup, three retained output limit/recovery,
missing/contradictory709 tags, non-square PAR, unknown/HDR/crop tags and 420f/P010.

Important fixture limit: CoreVideo refused to install Boolean PAR in this run.
The test reads the attachment back, records `malformedPARFixtureInstalled=false`,
and tests the resulting missing-PAR rejection. It does NOT claim to have executed
the malformed-type branch with a real CV buffer. Non-square dictionary installation
is separately confirmed. Type rejection is present in source and independently
reviewed. Captured results are in `effective709-results.json`.

No VLC execution, hardware video decode, iPhone test, ordinary PiP or app/framework
link. Existing shadow integration is still unchanged at the time of this proof;
next default-off connection must pass an explicit live no-converter snapshot and
validate all three CVPX format descriptors without relabeling provenance. Actual
libass RGBA→ARGB conversion, sample/SPU publication and stop-ack remain separate.
