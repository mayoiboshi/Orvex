# Exact single-ASS fixture witness (0011, default off, in progress)

This experiment ONLY accepts the locally authored SHA
`e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2`,
512×288, exact launch ES ID `spu/3`, runtime codec `ssa ` (trailing space).
The app context must remain dormant until genuine selected-track ACK plus live
unique selection. It must revoke on any source, track, seek or session change.
The renderer cannot verify an arbitrary file's source track from merged SPU order.
This is not authorization to enable user-file composition or install generated media.

0011 replays on the reviewed 0010 renderer and publisher source. Original files
are not modified: generated publisher headers and implementation belong to the
new isolated object recipe, not the prior package's inputs. Prepare registers one
dormant token before the existing native controller factory, which attaches the
actual AVKit delegate broker. No second player/controller or polling fake callback.

The actual same-playback owned tuple already contains current composed cue pixels
and same-RenderPicture SPU presence/count. Before staging, 3×3 interior probes of
the known A/yellow and B/magenta vector shapes and their asymmetric cutouts check
512×288 BGRA output against media tick. Empty periods require zero current regions
and no marker pixels. Pixels are read under a read-only CV lock, not copied or
queued separately. Font text correctness is NOT inferred from vector probes.
The original tuple/sample PTS is unchanged; enqueue success without observed
Failed is NOT proof that AVKit displayed that frame.

A token becomes eligible only after that same A tuple reaches actual publisher
enqueue and the app's ACK context is valid. The next gap and B advance diagnostic
stages. Wrong-time/stale/missing marker, input reversal, wrong shape/format,
context invalidation or publisher retirement synchronously remove eligibility.
Existing main broker must re-read this token and its app predicate at start and
actual didStart. Notifications alone never authorize start. Ordinary gaps are
frames with no cue, not stop ACKs or evidence that a subtitle track is selected.

Only pre-first-output forced preroll may wait, at most 64 calls/5 seconds, with no
sample submission or evidence. After that, normal rejection goes to 0010's
one-way same-decoder visual fallback. No first frame is promised if input stops.
No changes to audio, decoding, seek, player state or old controller ownership.

Current verification is synthetic pixels through the actual patched publisher,
plus replayed renderer iOS syntax and object compilation. Actual VLC libass pixel
geometry, startup timing, system PiP appearance, queue budget and device behavior
remain NOT TESTED. This is not yet independently reviewed or a package recipe GO.

## Exact local replay / future package inputs (not a build authorization)

Run `python3 scripts/test-ass-fixture-witness.py` only after the verified 0010
replay exists in `build/visual-fallback`. The new manifest pins all three base
files and patched hashes. It writes only `build/ass-witness`, never the old
publisher source, sample package, archive or frozen VLC. Resulting renderer macro
set must be: formal shadow=1, owned preparation=1, composed publisher=1,
visual fallback=1, ASS witness=1, stock evidence=0, visible fixture policy=0.
The actual codec/audio/demux engine is unchanged.

A later isolated archive must replace the original renderer member with this
renderer object, NOT append another definition. All publisher consumers must
include `build/ass-witness/publisher` before the original publisher directory and
compile with ASS witness=1. Link exactly one generated ComposedPublisher plus
one each of ASSWitness, OwnedComposition, VisualFallback and the established
strict shadow/color/fixed-compositor dependencies. The exact 0009 typed-drain
controller stays unchanged. Do not mix old publisher objects or enable the P0
visible fixture terminal policy. Root owns immutable archive assembly and final
single-engine / symbol / package provenance verification; this script does none.

New output qualification still depends on runtime decoding producing supported
actual CVPX/420v effective Rec.709 and libass converting to supported regions.
We have not substituted a source-built binary or assumed those runtime outputs.
