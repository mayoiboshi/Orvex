# Exact fixed ASS asset mux timeline (0016)

Build 6 physical iPhone returned `ASS-304/0` before stage 1, raw tick
`1021334`, actual 512×288 BGRA composed output, region count 0. This got
farther than the earlier NV12 gate. It did not prove track selection ACK,
subtitle text, system PiP presentation, or any later cue.

A direct EBML read of pinned SHA `e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2`
finds audio track 2's CodecDelay 21,333,333ns, and no CodecDelay on AVC or ASS.
Frozen VLC `matroska_segment_parse.cpp:460–462,1226–1228` computes that maximum
delay in microseconds, then `mkv.cpp:568–569,904–905,918–919` adds it minus the
individual track delay to block PTS (on top of VLC_TICK_0=1). VT uses the
resulting compressed sample PTS and passes it through to the picture date
(`modules/codec/videotoolbox/decoder.c:1892–1900,2489`).
So both the video and subtitle A boundary begin at
`1 + 1,000,000 + 21,333 = 1,021,334`, not at VLC tick 1,000,001.

The exact asset places the 1.000s video packet before both 1.000s ASS
packets (positions 7254, 7370, 7434). `modules/codec/libass.c:376–429`
shows first chunk processing and only then subtitle queueing, with another
same-PTS chunk adding the marker later. Picture-to-system-clock SPU selection
uses separate render timing (`src/video_output/video_output.c:1256–1268`,
`vout_subpictures.c:835–849`). This makes an empty first boundary frame
consistent with live scheduling; the screenshot does not uniquely prove
which scheduling step or track decision left it empty.

0016 changes only the fixed witness's time comparison, not any original
tick, order, sample PTS, source metadata, decoder, binding, track ACK, or
identity gate. Raw ticks before origin 21,334 are rejected; its range is
half-open for the 12-second asset. One exactly aligned A-onset frame can pass
with zero live regions and exact all-empty witness probes. It remains a
neutral observation, so it can't satisfy or advance any stage. The original
empty video sample can enqueue unchanged. A same-tick neutral duplicate
after any strict A admission (including pending before enqueue) revokes
instead of replacing A. The next frame, A/B exits, B onset, and all marker
shapes otherwise require exact matching. No guessed tolerance, synthetic
subtitle, cached cue or timestamp rewrite is allowed.

`python3 scripts/test-ass-mux-timeline.py` hashes exact base/patch, derives
shift from the frozen MKV itself, builds one iOS arm64 witness object and
checks the disabled syntax. 40 host checks execute actual inspector, actual
Build 5/6 publisher and tuple ownership implementation with CPU synthetic BGRA
pixels and fake AVKit. Covers exact blank A onset without stage (with/without
ACK), next strict A, matching raw tuple/<->original CM PTS, strict gap/B/tail,
pre-origin, wrong/partial/stale classes, and neutral duplicate regressions.
Not an actual libass runtime or device pass.

Only replace existing archive member `OrvexASSWitness.o` with the exact
`build/ass-mux-timeline/OrvexASSWitness.o` named in its receipt. Keep all other
Build 5/6 archive members identical. No older build output is rewritten.
