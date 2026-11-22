# Default-off stock-frame evidence (0005)

This is an opt-in renderer observation path, not compositor output takeover or a
production PiP enablement. `ORVEX_STOCK_FRAME_EVIDENCE` defaults to zero. Enabled
builds require the formal observer and reject simultaneous shadow/proof output.
The original stock sample is enqueued on the captured stock layer; no pixels are
copied and no extra output surfaces are allocated. Original SPU rendering and
controller teardown remain in place.

## Narrow admission

The actual metadata predicate requires direct/no-converter CVPX NV12, actual
420v with matching planes, complete uncropped geometry, square SAR/PAR, bounded
equal-aspect viewport, and mutually consistent effective Rec.709 limited-range
VLC descriptors and typed CV attachments. Unknown/crop/HDR/extra metadata and
any current SPU region reject. These flags can have been normalized by VLC;
they do not prove source-declared color, hardware decoding or visual correctness.
A forced frame alone is not rejected if its actual sample is ready with numeric
PTS and meets every other predicate.

Empty SPU is not proof that subtitles are disabled: the app must independently
require no selected text track and no pending subtitle operation, including at
requestStart and confirmed didStart. A cue gap cannot grant permission by itself.

The captured layer is checked for `Failed` immediately before and after the
unchanged enqueue. Either observation synchronously revokes the token. Positive
evidence means only an enqueue attempt returned on a nonnil layer without an
observed failure, not presented pixels. A later asynchronous layer failure is
not covered by those two checks; subsequent frames/existing events must revoke.
No new layer-status observer or stop acknowledgment is implemented here.

## Lifetime and delayed callbacks

Each successful stock factory gets one dormant token, permanently bound to that
controller/layer. Its synchronized getters are authoritative; main-queue
notifications are coalesced and carry the token, not a captured boolean. One
pending delivery is bounded (an executing delivery may coexist with the next
queued delivery). Owner references are weak. Any observed rejection, including
the first, permanently revokes that token. A later valid frame cannot resurrect
it. Close revokes synchronously before existing delayed teardown. Main callback
checks binding again. No raw renderer pointer or sample is retained by a block.

A nil factory no longer marks prepare successful: a validated later call can
retry with a new dormant token. Explicit stock factory refusal never falls back
to the sample factory. Preparation reentrancy and close-during-factory are gated.
Normal legacy factory behavior is retained. This does not guarantee zero-time
transitions or immediate disappearance of already active PiP: in-flight didStart
must recheck token and app state, stop, and await a genuine didStop.

## Reproduce and boundaries

From the formal worktree, with the frozen audited VLC tree:

```
python3 scripts/check-stock-evidence.py --vlc /path/to/frozen/vlc
python3 scripts/test-stock-evidence.py --vlc /path/to/frozen/vlc
```

The checker pins base/patched sources, helpers, shared header and VLC headers;
replays only into `build/stock-evidence`; compiles actual controller and renderer
translation units with gate 0 and 1, checks incompatible macro combinations
fail, and emits exactly two arm64 iOS objects. Target iOS26 / SDK27.2, ARC,
`-fvisibility=hidden -O2 -g` match the previous bounded candidate. Intentional
changes are stock=1, explicit shadow=0, helper include paths and patched sources.
It performs no archive modification, engine build, wrapper/app link or device work.
The root-owned assembler maps `pictureinpicturecontroller.o` and
`samplebufferdisplay.o` to the exact two frozen archive member names, using a
new `build/modern-rn-stock-dev` output. Existing sample package evidence is not
replaced.

Host checks extract the actual token/controller methods and enqueue status
block (fake AVKit, real main dispatch): 24 assertions cover nil retry, dormant,
sticky/first rejection, delayed-positive race, weak owner, wrong layer, close,
and failed-before/failed-during enqueue without suppressing inline enqueue.
Another 31 assertions exercise the actual pure metadata predicate on synthetic
CoreVideo samples and exact VLC structs. CoreVideo allocation needs host graphics
capability access; sandbox allocation failure is not a predicate result. These
are not an actual AVKit controller, scheduler latency measurement or VLC runtime
test. Existing baseline deprecated layer API warnings remain visible.
