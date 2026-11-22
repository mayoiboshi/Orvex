# Prepared owned composition: source/host experiment only

`0006-owned-composition-preparation.patch` replays on the exact reviewed 0005
renderer. It inserts preparation at the existing synchronous shadow adapter
return, using the actual `RenderPicture` picture/SPU/sample borrow. Default
`ORVEX_OWNED_COMPOSITION_PREPARATION=0`; enabling requires shadow=1 and excludes
stock evidence and proof output. There is deliberately **no factory or app
binding**. The ivar remains nil in the renderer, so this patch is directly
compilable at its intended insertion point but cannot start publishing frames.

## What is owned

The already-composed CMSampleBuffer retains its output pixel buffer. The tuple
retains that sample and copies the complete original CMSampleTimingInfo, picture
tick, SPU presence/order/region count, immutable session/generation and unique
renderer epoch UUID. The sample contains the rendered cue pixels; only SPU
scalars are copied, not raw SPU structures, text-track IDs, text or region bytes.
No borrowed VLC pointer escapes. Composition and region copy stay synchronous
while all borrows are live; asynchronous work never accesses them.

The same original timing must match candidate timing field-for-field, including
CMTime flags and epoch. Backward PTS or a CMTime epoch change revokes this epoch:
a future seek/replacement protocol must establish a fresh one. Equal PTS is
allowed. No timestamps are synthesized or rewritten. Gaps are explicit composed
frames with no current cue, not reuse of a previous subtitle sample.

## Ownership and queue fence

The epoch weakly identifies the exact renderer, layer and controller, and fixes
session/generation/UUID once. A stage checks all identities synchronously. One
pending owned tuple can be replaced, and one main preparation block is pending
at most (a running block may coexist with its next scheduled block). That block
only marks readiness under the mailbox lock; it calls no outside code. There is
no observer callback, AVKit operation, sample enqueue or subtitle ownership
change under the lock or outside it.

Main-only claim checks the current caller-supplied session/generation and exact
renderer/layer/controller again. It removes the pending tuple and returns owned
sample access, **not a right to output**. Only one in-flight tuple can exist.
Completion must match that tuple and epoch UUID, and a further claim also waits
for that tuple to deallocate. Completion without releasing it cannot overrun
the pool; release without completion fails closed until the epoch is retired.
Matching completion is intentionally idempotent, including after invalidation:
it only closes ownership accounting, not a one-shot business event, stop ACK or
permission to publish. The sample getter is borrowed from its tuple and may not outlive the tuple.
Consumers must not independently retain sample/pixel buffers to bypass this
budget. This requirement is not enforced against a malicious consumer.

Invalidate synchronously drops pending work and prohibits any further claims.
A previously claimed tuple still owns its pixels until the claimant releases
it; invalidation is not a revocation of memory ownership or permission to send
those pixels anywhere. No callback can start late because none exists. A fresh
UUID prevents completing a newer epoch's tuple with an older epoch handle.
All bounds are per epoch; a future factory must prevent overlapping live epochs.

The existing compositor output pool has three surfaces: one claimed, one pending,
and one newly composed replacement can coexist. Replacing pending releases the
old tuple. The effective709 bridge has its own separate pool of three, and CI
has additional internal resources; this is not a total-memory bound. Preparation
adds no pixel copy or new output pool. It does retain up to two composed output
surfaces beyond the producer's transient candidate.

## Source wiring and unresolved transition

The exact splice stages the owned candidate only after a successful composition.
It captures the epoch before work, checks actual current layer/controller at
stage, and revokes on unsupported input, early return or exception. Close also
invalidates pending work, but remains **not** a stop acknowledgment. It leaves
original stock enqueue, sibling SPU ownership and controller teardown intact.

Read-only stop-fence investigation confirmed that current `formalClose` marks
closed, clears the delegate and detaches contentSource; `formalAccepts` rejects
closed callbacks. Neither close return nor a broker poll proves AVKit's stop
animation finished. A future independent stop-drain owner must preserve exact
controller/layer delegate identity through real didStop, then acknowledge on
the renderer's owner queue before any replacement/output ownership transition.
Starting-but-not-active cancellation, missing callback recovery and safe detach
remain device-sensitive and unproved. No timer or synthetic didStop is supplied.

Before actual output, the binding factory must prove session/renderer exclusivity,
serialize its install/removal with render ownership, retain old stop-drain state
as needed, and validate the current selected track. Claims here do not solve
that boundary. An output API would also need a real atomic epoch fence at its
side effect; a prior successful claim cannot authorize a later enqueue.

## Reproduce

```
python3 scripts/test-owned-composition.py --vlc /path/to/frozen/vlc
```

The script pins and replays actual renderer source, compiles its enabled iOS
syntax with gate 0/1 plus forbidden shadow-off negative, and the mailbox arm64 object, extracts the actual splice into a host
fixture, and links the existing real compositor/420v adapter with exact VLC
struct headers. Tests use only locally generated colors/cues. Mac graphics
capability access is required for CoreVideo/CI; sandbox allocation failure is
not a semantic test result. Host tests cover cue mutation after composition,
cue gap, complete timing, backward/changed-epoch rejection, 100 replacements
within real pool capacity, one-in-flight backpressure, wrong completion,
late revoke, identity replacement, weak owner and fresh-epoch ABA. They do not
run a VLC engine, actual AVKit, an app, device playback or selected libass tracks.
