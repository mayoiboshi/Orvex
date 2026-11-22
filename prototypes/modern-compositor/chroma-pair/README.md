# Isolated ASS fixture: admit the observed exact Left pair (0015)

Build 4 physical iPhone first failure `ASS-110/1`, tick 71334, 512×288
to 960×540, `420v` with three matching VLC CVPX NV12 descriptors, no
subtitle regions yet. Attachment/descriptor masks `77c0f/3ff` decode to
both CoreVideo chroma-location keys set to `Left`, exact Rec.709 primaries,
transfer and matrix, positive square PAR, all tested format/geometry assertions
and no listed crop/HDR/unknown attachment. The frozen VLC decoder asks
VideoToolbox for this exact siting pair; original bridge necessarily rejected
it if reached. Earlier P0 permissive attachment code did not prove this gate.

0015 applies only over the reviewed 0014 renderer + exact bridge/adapter from
the 420v shadow. The compile switch is off by default. Its only route requires
the same live typed, non-revoked witness/context and exact startup binding. The
witness constructor separately checks pinned bundle SHA and exact track ID/codec
plus the publisher's session/generation; the app opens the route only after
validating its bundled resource. No ordinary file/mount enables it. The
adapter additionally requires 512×288/direct CVPX NV12; the bridge rechecks
the exact size, actual 420v, existing Rec.709/PAR/plane requirements and every
attachment entry in both modes. The previously allowed no-chroma-tag shape
is unchanged. The new shape is only a complete pair of exact CFString
`Left` values. Half, conflicting, malformed, other siting and arbitrary extras
remain rejected. The input bytes and tags are not copied/rewritten/stripped;
Core Image receives the actual buffer and its siting metadata. Output remains
sRGB BGRA. Track controls, stages, AVKit admission, fallback and stop ACK are
not changed.

`python3 scripts/test-ass-chroma-left-pair.py` replays the hashed exact five
base files, creates three isolated iOS ARM64 object files and checks gate-off
renderer syntax. A focused Mac host executes the actual extracted typed
attachment checks and scope helper against real CoreVideo buffers: 42
assertions, including both propagation dictionaries, exact pair, none,
malformed, mismatched / half pair, unchanged input bytes and tags, conflict
in color/PAR and unknown/crop rejection. The scope objects are stand-ins; the
actual renderer target also compiles with its typed declarations. Test extracts
the existing admission code; no Core Image pixels, Metal render, actual iOS
decoder or system PiP are claimed by this run.

The object outputs are only in `build/ass-chroma-left-pair`. A later isolated
archive must replace its existing renderer member and the existing
`OrvexVoutShadowAdapter.o` and `OrvexEffective709Bridge.o` by name, not append
duplicates. 0014 publisher/controller, unchanged witness, core VLC and asset
stay exact. The old archive and Build 4 App are not altered by this step.
