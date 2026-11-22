# ASS producer provenance, default off

0020 replays against four hashed pinned VLC core files. At real SSA/ASS
decoder output allocation it stamps the decoder instance's unique opaque number
and epoch after completed core codec flush. Neither raw pointers, paths,
selected-track acknowledgments, channel numbers, nor freshly sampled renderer
state are ownership. Lifetime is tied to the actual subpicture; assigning a
new owner to an old subpicture is not allowed. No-updater subpictures lazily
allocate the same initialized private core backing; allocation failure stays
unmarked and playback continues. Ordinary ungated code retains the public ABI.

The real SPU mixer aggregates the identity of every rendered region it
actually inserts. Multiple regions from one decoder/epoch are permitted;
unknown ownership, OSD, mixed decoders or epochs, or insertion failure makes
the whole batch ineligible for provenance. No region means no proof. The
aggregate is stored in the private trailing storage of the batch the core
allocated; it does not add fields to either published VLC structure. The
getter is only safe on a batch allocated by this exact core with this gate
enabled, never on a stack/fake or mixed-binary instance.

Producer epoch tracks completed **core** decoder flush, including the
synchronous branch; it is not a universal stream discontinuity epoch, does
not cover module-internal reset/reload by itself, and does not prove a cue
belongs to the currently selected source. Consumer admission must revoke at
seek/selection request, not wait for decoder flush; track/source/reload/renderer
replacement must also invalidate existing publication. Next bind the actual
selected ES within the live input to the exact producer instance and expected
applied revision, then compare that immutable evidence at renderer staging
and commit. Do not allow arbitrary owners, infer legal subtitle gaps from
absent proof, or turn the batch into a fallback grant. No renderer or app
currently consumes this metadata or enables PiP from it.

The hashed zero-context patch replays only on the exact manifest sources.
`scripts/test-ass-producer-provenance.py --vlc <pinned source>` runs extracted
real stamp/allocation/delete and aggregation functions with small C stand-ins
and concurrent serial generation, mixed/unknown/OSD/late epoch, insertion
failure and counter exhaustion; it also syntax-checks all three actual core
translation units with the iPhoneOS SDK at gates 0 and 1 and confirms inputs
weren't changed. No real media decoder run, packaging, link or device test.

## 0021: bind batch proof to the actual selected decoder

An ordinary playback SSA decoder now has a ref-counted core lease, initially
ineligible. Only the actual primary, direct SPU selection of the running
program arms it in `EsOutSelectEs`; no ACK, path, renderer state, or decoder
pointer is stored in the lease. Recording/packetizing and secondary paths do
not arm proof. The lease contains immutable decoder identity and an atomic
eligible epoch. Each stamped subtitle and aggregated batch retains it, so a
queued batch can detect revocation after the actual decoder has been deleted.

Core flush revokes eligibility while holding the decoder FIFO, before dropping
queued blocks. Applying the module flush advances the epoch, then reopens it
only if the decoder is still selected. Unselect/destruction revoke it before
releasing decoder state; a retired decoder never re-arms. Unrelated visible
regions still veto the whole batch. The check is a snapshot and not a
publication fence: compositor staging and main-thread enqueue still need to
retain the proof with the owned sample, check the exact app session, renderer
and selected track at staging/admission, and recheck at commit. Longer future
handoffs must not let a snapshot survive revocation. Command-level seek or
track-switch initiation can precede core processing and remains a separate
upstream gate; a core flush is not a claim about the user request time.
Ordinary metadata still does not distinguish embedded from every external
source or prove gap/absence. No PiP start eligibility or publication behavior
changes with this patch alone.

`scripts/test-live-selected-ass-lease.py --vlc <pinned source>` runs both
hashed replays, compiles the real gated core sources against iPhoneOS arm64,
and exercises actual lease/stamping/aggregation/selection snippets under
ASan with a stand-in FIFO plus tests for preselection, pending flush, stale
batch, new epoch, permanent retirement and destruction lifetime. Source
anchors check lifecycle call sites; no actual VLC media run, no link or app.

### Consumer handoff (next patch)

* In renderer `RenderPicture` (0008), capture a retained opaque proof from
  the actual `subpic` synchronously before it is deleted by VLC. Proposed
  private API is `orvex_AssProofRetain(render, expectedDecoder, expectedEpoch)`,
  `orvex_AssProofMatches(proof, expectedDecoder, expectedEpoch)`, and
  `orvex_AssProofRelease(proof)`. It must retain the lease itself, not
  `vlc_render_subpicture` or transient raw owner. No valid proof or empty
  batch must remain non-admitting until a separately verified gap contract.
* Pass this proof together with the candidate to `submitSample` and
  `OrvexOwnedCompositionEpoch.stageSample`; each owned tuple carries one
  strong lease hold and exact immutable proof identity. Re-check after
  `claimLatestForSession` at the existing short `_committing` admission
  lock in `commitLatest`, along with original session, renderer and layer.
  Release with the sample on mailbox replacement, completion or revoke.
  An operation admitted before a concurrent revoke must not touch any newer
  renderer or route and must not contribute any new eligibility.
* Under the same app/renderer admission fence, revoke eligibility before
  dispatching a validated source/seek/text command, not after a future VLC
  callback. Current experimental native `updateProps` discriminates session
  and generation before dispatch; its text branches (`embeddedTextOnce` and
  `subtitle`) are the early revoke points. System seek enters
  `OrvexModernSession.seekBy:completion:` and must revoke before moving VLC
  time, not from its timeout/seek completion. Source replacement and recycle
  retire the owner; main-thread scene restore cannot reuse pre-revoke proof.
* The app token must bind the selected ES on the live input to the specific
  lease earned by that input (plus applied epoch), not choose a matching
  track name/ID across inputs or accept any active lease. These are proposed
  integration points, not implementations in 0021.

## 0022: retained renderer-to-enqueue handoff

The default-off combination layers over the exact 0008 renderer and 0021
core. An explicit opt-in context must name the independently known expected
decoder serial and applied epoch for its session/generation. The actual
RenderPicture subtitle batch must match both, and lends a retained core
lease to an immutable closure. The bounded owned sample tuple copies that
closure. The mailbox checks in staging, the publisher checks under
`commitLatest` admission, and the publisher checks immediately before
enqueue (after any UI reentry). Mismatch/revocation denies output; coalescing,
abort and completion release the hold. The lease never retains the original
borrow or decoder object. No proof is accepted for an empty/unknown batch.
One enqueue admitted before a later concurrent revoke is not a teardown
acknowledgment and can finish only on the captured old binding. No new PiP
start evidence is reported here.

This is not an installable playback lane. No picker or RN app provides that
trusted expected identity yet, and normal cue gaps cannot be inferred from
an empty batch. Prototype composition must not be enabled for arbitrary
media until the current live selection is carried from the actual input,
App commands invalidate before movement/handoff, and cue gaps and fallback
have separate proof. Packaging must explicitly link the matching gated core
and verify cross-object symbols, format and fallbacks first. No app/phone
build, runtime or state changes were done as part of 0022.

`scripts/test-retained-ass-publication.py --vlc <pinned source>` replays the
hash-bound inputs, rechecks core and old publisher suites, exercises actual
C proof retention/release/revoke with ASan, and runs the actual renderer
capture/submit fragments with the actual Objective-C++ publisher/mailbox
and stand-in AVKit/core in separate targeted host checks. Arm64 iPhoneOS
syntax is tested for the gated vout, publisher, mailbox and core. Synthetic
CoreVideo uses the Mac SDK and needs access to its normal platform services;
no real media is used.

## 0023: expected identity comes from the real owning vout

The experimental renderer no longer reads caller-supplied decoder/epoch
numbers. The selected ASS decoder binds its lease when it actually registers
on the vout SPU channel. RenderPicture resolves the owning direct vout through
the exact wrapper and current display, then reads only the unique primary
clocked channel. The lookup does not inspect the candidate frame. Foreign,
superseded, empty, secondary or ambiguous owners fail closed; newly registered
competing channels retire old leases so queued frames cannot reappear after
a later flush. Moving this decoder away from its first vout retires its ASS
eligibility rather than transferring old frames to a new route. None of these
checks silently turns an unknown/empty subtitle batch into evidence.

VLC seek processing revokes selected subtitle proof at entry to
`EsOutChangePosition`, before its cache event and per-track flush loop.
The preflight gate also suppresses completed prior flush publication until
actual flush is requested. The existing per-decoder core flush and teardown
revocations remain. This is **core** seek timing; app command dispatch may
precede it and is not covered. The app still supplies only a deliberate
session/generation opt-in, and no RN target opts in. Cue gaps, App pre-command
seek/text/source invalidation, app visible-route flows, linking and runtime
proof are still required before any package or Test 50 change.

Replay the 0022 checks to obtain the exact pinned predecessors, then run
`scripts/test-direct-vout-ass-supplier.py --vlc <pinned source>`.
Actual extracted C validates direct/superseded/foreign owners, OSD, no-proof
competitors, pending core seek and irreversible lease retirement.
iPhoneOS arm64 syntax checks all six affected C units and the actual patched
renderer at gates 0/1. No real media or device was accessed.

### 0024: App owner fences live ASS before sending a modern seek

The existing isolated App's `OrvexModernSession seekBy:` is the AVKit media
controller entry. A validated seek closes an atomic latch on that exact owner
before calling the asynchronous VLCKit wrapper. Rejected input admission does
not close it; uncertain rejection from the wrapper, stop, and retirement leave
it closed. Renderer creation requires the original drawable's owner proof when
the live ASS publication gate is on; the retained exact owner and existing
decoder lease are both checked for each enqueue. This is not a timestamp or
track-ID claim made by the App and does not affect gate-off/fixture/stock or the
stable player. The existing app supplies the fence, not live ASS opt-in.

Run `python3 scripts/test-ass-command-fence.py` after replay 0023 with the local
Build 10 RN compile receipt. It checks the exact source replay, the wrapper
entry ordering in the actual session host (53 off / 61 on), the actual
drawable/renderer proof predicates, and iPhoneOS arm64 syntax for renderer,
session, and native player with the gate both off and on. No package or device.
Only the isolated modern seek and retiring owner are covered; normal formal
entry, track command dispatch and cue-free video continuity are not wired.
The gate must remain off until a fresh core-applied epoch correlated to the
current command and exact owner can safely re-arm the same session, without
admitting queued old frames or relying on wrapper completion alone.

### 0025: Clear the exact active composed output at a seek boundary

After the validated App seek latches off the old owner and before it calls the
wrapper, a one-shot main-lane callback reaches the actual composed publisher.
It is installed only after successful typed prepare and retains neither the
drawable nor the exact accepted binding. A new owner, a retired publisher, an
inactive PiP, or a stale binding/content layer does not clear any layer. The
accepted path revokes the publisher and invalidates its mailbox, then calls
`flushAndRemoveImage` on the same legacy layer (no API mixing); completion of
the call is not a displayed-image acknowledgement. A raised clear failure
stays closed. No fixture, gap, normal frame, or stock clear is added.
This is deliberately a terminal boundary, not same-session rearm. The next
slice must wait for independently correlated fresh output and implement video
continuation; the live publication gate remains off and no App opts in.

`python3 scripts/test-ass-seek-discontinuity.py` verifies 0025 replay and
concrete publisher/mailbox behavior with a separate fake for AVFoundation
pending frames and its currently displayed image, then arm64 syntax gates.
It also runs 0024's App ordering assertions against the current session.
No app link, runtime AVKit, package, or device evidence.

### 0026: Input-thread receipt for an exact tracked seek

On the isolated pinned VLC input thread, a dedicated armed control travels
through the real time-seek FIFO; the existing core locks allocate a nonzero
per-input generation only on successful insertion. Receipt advances only
after the existing decoder reset request and successful demux time control
(including the existing supported position fallback), and only if this exact
generation is still latest for the same held input. Coalescing/dropped work,
failed or recording-blocked demux, superseding seek/discontinuity/track/source
commands and stop cannot be mistaken for the old seek succeeding. Calls on a
full/stopped queue or generation exhaustion fail closed. Ordinary playback
control path and ABI are unchanged with the new macro unset. No registration,
clock readback or receipt substitutes for a fresh selected-decoder lease.

`python3 scripts/test-ass-tracked-seek.py --vlc <pinned source>` verifies exact
patch replay, source-extracted real FIFO and Control branch against stubbed
scheduler/demux, with ASan/UBSan, and actual input core and unchanged player
input iPhoneOS arm64 syntax gates 0/1. This is a core receipt only: no wrapper,
App, renderer re-arm consumer, correlated applied decoder epoch, cue-gap proof,
whole link/package or device test. Next wire exact old-owner App dispatch
through a held player input, and only rearm after correlating this receipt
with fresh selected ASS output and the same renderer binding. A successful
wrapper callback or a matching timestamp by itself conveys neither.

### 0027: private isolated App → tracked input bridge

0027 consists of an exact-pinned libVLC and same-VLCKit wrapper source patch,
with the matching caller in the isolated `OrvexModernSession`. Both
`ORVEX_LIVE_ASS_PUBLICATION` and `ORVEX_ASS_TRACKED_SEEK` must be enabled to
select the App route. The wrapper and libVLC archive need matching tracked
gates; 0026 must be present in the same core. No stock or stable path changes.

After the existing owner fence and exact-layer clear, the isolated owner
submits its bounded absolute target and exact current media to the private
wrapper selector on main. The wrapper verifies object identity and integer
range. Under the VLC player lock, the bridge validates the live current
playing/paused, seekable input and exact media item, then enters the 0026
input FIFO before releasing the player lock. No legacy fallback if the
private selector is absent, the owner/media do not match, or VLC rejects it.
A nonzero result is admission to that one input FIFO. The existing AVKit
completion is discharged once, on main, on immediate failure or after
admitted dispatch. It is not a demux, renderer or presentation completion.

The publication fence intentionally remains closed after seek. Re-arm
requires an exact input-context receipt, still-current applied seek, fresh
decoder epoch for that same seek, and exact current output and App owner;
the per-input numeric generation alone must never authorize it. Cue-free
video continuity and track/source command admission remain separate. No
linked archive/framework/app, device, or signed artifact is claimed.

Run `python3 scripts/test-ass-tracked-seek-bridge.py --vlc <pinned source>
--reference-build <existing modern RN ASS build with native compiler logs>`
for exact replay, actual core boundary host checks under ASan/UBSan, actual
session caller checks with fake wrapper, prior tracked input FIFO checks, and
real iPhoneOS arm64 core/wrapper/App syntax checks with both gates off/on.

## 0028: exact direct SPU empty-selection witness (core only)

This default-off slice only observes the subtitle selection that the current
direct display already receives for this frame. It does not certify unread file
packets, demux progress, or all zero-region outcomes. With the existing SPU
lock held, it snapshots the unique clocked primary ASS decoder's live lease,
requires a successful selection yielding no entries and valid evaluated
dates, then checks the same lease/epoch again before retaining it. No proof
from OSD suppression, pending/retired or ambiguous selection, allocation
failure, selected entries whose updater/renderer happened to produce zero
regions, missing SPU, forced/paused display, software/snapshot bypass, or a
non-current picture. A later arriving cue still follows normal inline
selection. The decoder normally registers its SPU channel when it first
produces a subpicture; a cue-free head without the live lease is not covered.

The private positive result is available only in the exact synchronous
prepare callback on its render thread and requires exact direct wrapper owner,
display and picture. The normal renderer argument stays NULL in the gap, so
other modules' behavior is unchanged. A claimant receives a retained lease
and must release it and keep rechecking its recorded epoch at admission and
actual enqueue; never queue the callback's raw VLC objects. No renderer or
publisher consumes this witness yet. Positive gap admission requires a fresh
ordinary video sample with zero overlay, distinct from unknown/failure; never
clear the layer or enqueue EmptyMedia on a normal gap. The post-seek fresh
mailbox epoch and same-command re-arm remain separate.

Run `python3 scripts/test-ass-direct-gap-witness.py --vlc <pinned source>`
after replaying 0023. It hash-checks baselines and outputs in a disposable
directory, runs real selector/policy/callback functions under host ASan/UBSan
with stand-ins, and syntax-checks the three real core units for iPhoneOS
arm64 with the provenance gate 0 and 1. No linking, playback, package or
device evidence.

## 0029: publish fresh video for a proven ASS gap (default off)

A live direct renderer selects an explicit cue or gap kind. Non-NULL renders
still require the real nonempty owner proof; zero-region, mixed, or failed
renders cannot be relabeled. A NULL render is eligible only with the 0028
current prepare witness for this display/picture and the independently
expected selected ASS decoder/epoch. The witness's held lease travels through
the real renderer's command gate to the owned mailbox and publisher, with
shape/lease checks at stage, commit, and again immediately before enqueue on
the exact current renderer/binding/layer. No borrowed VLC pointer crosses to
the main lane. A proven natural gap uses the existing compositor's fresh
ordinary video candidate (no regions) with its original sample timing. No
flush, marker, cached cue, sample fallback, or automatic resume is used.
Unknown/failure (including the pre-first-cue absence of a registered live
lease), revoked proof, disabled command, stale/replaced binding, failed
composition, or misshaped tuple still fail closed.

`python3 scripts/test-ass-live-gap-publication.py --vlc <pinned source>` uses
existing verified 0022/0023/0025 source replay baselines, reapplies 0028/0029
with pinned hashes in disposable scratch, and checks the exact extracted
renderer submission/retaining splice plus real mailbox/publisher against
a fake AV layer and stub VLC witness. It exercises three fresh cue/gap/cue
samples without flush as well as missing/mixed/zero-region, wrong frame or
display, stale, pending command, composition failure, layer/owner change,
and final proof revoked at enqueue. The separate 0028 host validates the
actual core selection/witness. Exact arm64 iPhoneOS renderer, publisher, and
mailbox syntax passes with live publication gate 0 and 1. It does not link
an App, enable production, handle same-command seek recovery, or show actual
displayed pixels/device behavior.

### 0030: exact retained tracked-seek receipt in the core

On top of 0026 and still behind `ORVEX_ASS_TRACKED_SEEK`, this lets the actual
input FIFO return an opaque, ref-counted receipt for one admitted command.
It stores no input or media pointer, survives input destruction while a
caller retains it, and is never inferred from time or compared by bare
generation across inputs. Only the same current generation's successful
tracked demux operation can make its receipt report applied. A newer
discontinuity, same-time seek, coalescing, queue rejection of a superseding
command, demux rejection, recording restriction, stop, natural end, and
destruction do not grant or may revoke that result. Admission without an
opaque receipt still uses the original internal 0026/0027 path.

This does not change the App and wrapper bridge to request this receipt
yet. The receipt's applied state is not ES reset or decoder epoch proof.
`ES_OUT_RESET_PCR` is shared with unrelated rebuffering and can be queued
by timeshift; a future producer must carry the exact retained receipt only
through an actual tracked reset (no positive delayed fallback), and bind
it to the selected decoder's actual applied flush/lease and the same
output. No publication re-arm, target build, device, or signing result.

`python3 scripts/test-ass-opaque-seek-receipt.py --vlc <pinned source>`
checks predecessor replay, exact 0030 pinning, actual input branches on the
host with stub demux, ASan/UBSan retained lifetime and stale/cross-input
controls, plus real iPhoneOS arm64 input/player syntax in both gate states.

### 0031: same-command synchronous tracked EsOut reset

For a current opaque receipt from 0030, the actual tracked time-control
branch takes a reference under the input lock and hands it to a private
synchronous EsOut reset. The timeshift wrapper forwards it only if not
delayed and not dispatched from another source. The active main EsOut
stops frame stepping and executes the existing position/decoder-state reset
before atomically marking the same receipt. Delayed, not active, missing,
and unmatched cases fall through to the existing untagged PCR reset for
playback, which does not confer receipt proof. Supersession/retirement during
the direct call cannot restore the older receipt.

Both the direct-reset and demux-success bits must coexist in one atomic
snapshot on a current retained handle. This does not attest asynchronous
decoder flush application, newly selected ASS epoch, output identity or
AVKit presentation. The 0027 App/wrapper route still does not hold the
opaque receipt. Do not enable publication based on this reset milestone.

With the exact 0023 direct supplier source already replayed, run
`python3 scripts/test-ass-tracked-esout-reset.py --vlc <pinned source>`
for exact 0026/0030/0031 replay, actual private direct/delayed input branches
under ASan/UBSan with mocked position/demux completion, and actual iPhoneOS
arm64 input/direct/timeshift syntax with both gate combinations 0/1.

### 0032: same receipt through the selected ASS decoder flush

The tracked 0031 position reset attaches the exact opaque receipt only
when there is one eligible primary-program direct subtitle decoder
candidate. The real decoder FIFO only retains it for a live selected ASS
lease and a distinct idle asynchronous flush. Overlap/coalescing with
another tracked or ordinary flush destroys correlation rather than
ascribing the previous module flush to a new request. A competing
selection, output loss/replacement, module reload, preflight pause, or
retirement also removes tracked confirmation.

Only once the decoder actually invokes a module flush callback, that
callback returns, and a fresh lease epoch is published does the decoder
retain the receipt/epoch pair. The core-private lookup additionally needs
the same live lease and combined direct-reset/demux-applied receipt. It
requires an already-owned decoder lifetime and is not yet called by the
App or renderer. It does not authorize publication or prove a frame,
same display, App session, timing, or installation; 0027 still uses its
numeric queue admission route.

After verifying the existing 0023 supplier and 0026 input replay, run
`python3 scripts/test-ass-tracked-decoder-apply.py --vlc <pinned source>`.
It verifies the exact 0030/31/32 patch chain, host ASan/UBSan of actual
candidate selection, module-callback dispatch and receipt/lease helpers
with stub engine boundaries, and actual iPhoneOS arm64 syntax of the
decoder/EsOut TUs at both gate values.

## Prepared ordinary ASS owner intent (isolated app, default off)

The modern isolated drawable may prepare a separate immutable
`OrvexPreparedASSOwnerContext` after the fresh stopped player has acquired
its media and its exact `OrvexModernSession`/callbacks are installed,
immediately before asking the owner to start. In this pinned VLC source,
setMedia allocates and configures the input, while the later player start
launches the input thread. No media options, queue timing, or change in
existing fixture, stock no-subtitle, sample, or gate-off playback is intended.

The context exposes only the copied session/generation and recheckable
liveness. A weak exact owner/drawable predicate and main-only irreversible
retirement prevent reused/numeric identities or stale cleanup from granting
another session. Preparation needs the existing local-file/audio lease and
ordinary mode; source replacement, embedded/sidecar subtitle commands, and
teardown retire it, while the live command guard also closes on pending seek.
It asserts no supported subtitle track, selected decoder, AVKit readiness,
or eligibility. It does not implement the legacy composed drawable protocol;
no renderer consumes this prepared intent, and no project generator enables
the gate. This is not a live opt-in. Future warm-up must keep ordinary video
and the SPU sibling running under the same decoder until a separate exact
composed binding, fresh proof-backed sample and manually startable AVKit
route are established. It must not use intent as permission to suppress
stock playback or promote on the first missing subtitle lease.

`python3 scripts/test-ass-prepared-owner-intent.py` extracts the actual
identity/drawable implementation for host lifetime tests and syntax-checks
the actual isolated RN Fabric translation unit with intent/live gates
0/0, 0/1 and 1/1. No App link, runtime or device assertion.

## 0033: isolated owner retains the pending tracked seek

The independent default-off `ORVEX_ASS_RETAINED_SEEK` gate (with tracked seek
and, in the isolated App, live ASS publication) replaces numeric admission
with the 0030 opaque request. The actual player lock still checks the current
running/paused, seekable input against the expected media item before enqueue.
The wrapper ARC box owns one C reference; the App holds only this box on the
main queue for its exact current owner/media/command. Rejected admissions
have no legacy fallback. A newer admitted-to-dispatch App command drops the
prior box, and synchronous reentrancy, retirement and Stopped are covered.
The core separately revokes on input/command invalidation even if a box lives
longer. The AVKit API completion is still just an acknowledgment; the
publication fence stays closed and no renderer borrows the input or receipt.

Run `scripts/test-ass-retained-app-seek.py --vlc ... --reference-build ...` via
Python for exact pinned replay, ASan/UBSan on the real core boundary with a
stub FIFO, actual ARC wrapper/session host paths, and real arm64 iPhoneOS
syntax checks for tracked/retained 0/0, 1/0, 1/1. This is not a wrapper/archive
link or device test. The next step binds this exact request to a fresh 0032
lease through the current renderer/output without lending raw decoder
pointers, and rechecks that binding through publication before any re-arm.

## Prepared-owner dormant real-frame probe (isolated renderer, default off)

`ORVEX_DORMANT_ASS_WARM_PROBE` requires the prepared owner and live ASS
witness gates. It discovers the exact recheckable typed context at actual
renderer construction only when no exclusive composed context exists.
On the same renderer lane it may make one scratch composition attempt,
only for exact direct-CVPX cue or positively witnessed gap proof. The same
context and live lease are rechecked after composition; the candidate and
dedicated scratch adapter are discarded in this call. A stale context,
unknown subtitle selection, malformed cue/gap, composition failure or
exception yields no result. This attempt does not affect the stock video
enqueue, SPU sibling, renderer binding, or AVKit status in either direction.

The probe never installs, warms or reports a ready AV layer, carries a
sample out of the render callback, or allows a start. The distinct dedicated
layer, exact binding/ready signal, and manual same-player handoff remain
unimplemented. No project enables the new switch.

`python3 scripts/test-ass-dormant-warm-probe.py` checks the 0028/0029 and
new renderer file fingerprints, tests the actual context/proof/scratch
helpers with substitutes on macOS, checks that the stock/SPU path remains
untouched at source level, and syntax-checks the actual iPhoneOS arm64
renderer with live/warm flags 0/0, 1/0, 1/1. It does not link or run on-device.

### 0035: exact direct-output lookup of the applied tracked seek

Once the real 0032 selected decoder has applied its module flush and
published the new live epoch, it associates the retained seek receipt with
that lease and exact epoch. No decoder/input pointer is stored there. The
association is cleared on decoder-side invalidation (including reload),
lease publication, retirement or destruction. The lease mutex never takes
the input, decoder FIFO or SPU lock. The receipt must still independently
prove both the direct reset and demux apply at every lookup.

The private core accessor is valid only during the actual owning
`prepare(display, picture)` callback. It requires that exact current
display/picture and independently verifies the SPU's unique primary
selected lease against the caller's separately retained cue/gap frame
proof. It is not proof of frame content, an App owner/queue binding, or a
later enqueue. No renderer or App consumer/rearm is wired here.

`python3 scripts/test-ass-applied-seek-direct-output.py --vlc <pinned source>`
replays the pinned 0028, 0030–0032 prerequisites and 0035, tests actual
extracted receipt/lease/refcount, decoder apply and callback functions
with host stand-ins and ASan/UBSan, and tests syntax of the five modified
iPhoneOS arm64 C units with all four provenance/tracked gate combinations.
No link, package or device verification.

### 0036: detached private ASS warm publisher (default off)

`ORVEX_PRIVATE_ASS_WARM_LAYER` extends only the gated dormant scratch probe.
After real direct cue/gap composition it can reserve one independent candidate;
the asynchronous main transaction retains the sample and exact revocable
proof, and rechecks prepared owner/proof before allocation and immediately
before enqueue on the brand new detached display layer. Renderer close retires
the private publisher without synchronously dispatching onto main. Nothing is
attached to the stock video or SPU view. This is not a presentation binding,
controller, readiness event, continuous warm feed, or production enable.
There is no AVKit, user-media playback, framework link, package or device evidence.

`scripts/test-ass-private-warm-layer.py` pins exact 0028/0029/0034/0036
and checks actual extracted stage/commit/retire with a substitute layer:
one reservation, owned sample, old owner/proof, retirement and final proof
loss, attached/unready/failed layer and enqueue exception. The actual patched
renderer is checked with the production iPhoneOS arm64 syntax command under
four gate combinations; stock video enqueue and SPU source are unchanged.

### 0037: observe the exact current renderer's pending seek receipt

The separate default-off `ORVEX_ASS_RENDERER_SEEK_MATCH` gate adds a private
typed ARC snapshot. The App pins the supplier to its original drawable owner,
immutable session and generation; replacement, retirement, later seeks or
a missing typed wrapper cannot supply the original box. At the real composed
`RenderPicture` callback, a proven cue/gap candidate and the same already
accepted renderer/layer binding are required before the 0035 exact direct
display/picture query. The renderer can hold a witness owning only the box
and revocable lease; its later inspection is main-only and rechecks exact
binding, owner/receipt and applied epoch. No picture, vout or decoder is
borrowed outside the original callback. No request time is read.

This is observational only, on the existing explicit composed lane, not an
App opt-in, a detached warm-layer join, a completed clear acknowledgement or
a publish authorization. Existing terminal revocation (and possible
fallback/detachment) is unchanged; publisher does not consume this witness yet.
Re-arm still requires a same-binding completed-discontinuity handshake and a
fresh per-seek mailbox/timing epoch with final enqueue revalidation; ordinary
inline and the private warm layer do not change. The two new renderer C
references are private cross-object references inside one planned isolated
framework aggregate (0035 definitions, 0037 declarations); no public export,
wrapper/app link, built package, or device run has been verified.

`python3 scripts/test-ass-renderer-seek-match.py` replays exact 0027/0028/0029/
0033/0034/0036/0037 pins. It runs actual extracted receipt-box, drawable
supplier and render witness logic with host substitutes for VLC and AV and
checks real App session, Fabric view, patched wrapper and renderer iPhoneOS
arm64 syntax in 0/0/0/0, 1/1/1/0, 1/1/1/1 gate combinations.

### 0038: exact detached warm-layer observation (default off)

After 0037's exact renderer replay, 0038 can record a completed 0036 warm enqueue
on the same immutable prepared App owner, behind `ORVEX_ASS_WARM_OWNER_EXPORT`.
The observation borrows no decoder, renderer or picture pointer. It weakly names
the original owner and dedicated layer and keeps the revocable same-frame proof.
It only returns that layer on main, for the exact still-current owner, with
live proof, while detached and healthy. Renderer retirement invalidates the
observation before releasing the layer; an equal session name and generation on
another object do not authorize lookup, and owner retirement separately closes
access. Nothing mounts, actuates, shares the inline queue, changes stock/SPU, or
advertises manual or AVKit readiness. A one-shot enqueue is not continuous feed,
visibility, or a device candidate.

Run `scripts/test-ass-warm-owner-export.py` on the original Mac: exact patched
renderer hashes, actual owner/publisher helper host tests with fake AV layer,
and arm64 syntax for the renderer and isolated Fabric App (also both new gates
on together). No whole-App linking, signing, device, or playback test.

### 0039 - Bounded hold after a successful seek clear

Replay 0039 after the 0038 renderer pin and the 0029 publisher sources
using `python3 scripts/test-ass-seek-reservation.py`. Default-off
`ORVEX_ASS_SEEK_RESERVATION` requires the existing live/receipt renderer
gates for its App hook. The exact already active controller/layer/binding
is eligible for one hold after clearing the same layer on main. During
the hold the old mailbox is invalidated, stage and commit cannot publish,
and the renderer can observe 0037 without treating the closed command
gate as immediate terminal fallback. Replacement/retirement/failure or
a second admitted seek terminate the reservation; it also expires after
two seconds on main. This is a bounded fail-closed hold, not recovery or
a display acknowledgement. The ordinary one-shot clear is unchanged
with the new gate off. The next lane must consume the same reservation
and the exact same-command 0037 witness in one main transaction, replace
the mailbox/timing epoch, then revalidate at final enqueue. If fallback
already won the race there is no binding to recover.

Verified exact replay, nine real publisher/owned-mailbox host scenarios
(fake layer/controller), and actual publisher, VLC renderer and isolated
App session iPhoneOS arm64 syntax at gate combinations 0/0/0, 1/1/0,
1/1/1 (live/match/reservation). No source enablement, link, app bundle,
installation, device or stable target changes.

### 0040: bounded renewal of the detached ASS warm surface

`ORVEX_ASS_WARM_RENEW` defaults off and requires 0038 exact-owner export.
The real non-exclusive renderer now attempts only the current proven direct
cue/gap, at most four times per second before synthesis. Busy main work drops
new attempts rather than retaining additional samples. A pending candidate and
its published observation both expire after 750 ms and must still carry valid
owner and ASS proof. Main renewals invalidate the old observation, clear only
the still-healthy detached scratch layer and enqueue one fresh sample on that
same layer. Failure/attachment/retirement does not touch stock output. This is
prefill sampling, not a continuous-playback frame rate or permission to attach,
activate, start AVKit, or show a right-top button. A permanently failed scratch
layer stays unavailable. No second decoder or stock/SPU path changes.

`python3 scripts/test-ass-warm-owner-export.py --renew` replays 0039 and 0040
with exact fingerprints and exercises the actual publisher and owner against
fake AV layer (rate, one pending task, stale dispatch/observation, same-layer
renewal, attached refusal, and retirement during flush), plus actual iPhoneOS
arm64 renderer gates. Default invocation still verifies 0038 independently.
Existing legacy AV layer operation diagnostics are not an AVKit runtime or
device result. Full linkage, packaging, actual media, and Test 50 were not run.

### 0041 - Apply the matching frame on a new seek mailbox

Replay 0041 after the 0040 renderer and 0039 publisher pins with
`python3 scripts/test-ass-matched-seek-recovery.py`. Default-off
`ORVEX_ASS_SEEK_RECOVERY` uses the actual 0037 per-frame direct ASS
witness, not a wrapper completion, timestamp or new playback session.
At most one candidate handoff is retained. Main checks the same active
typed binding, renderer, AV layer, reservation identity and still-valid
receipt/lease, then replaces the invalidated mailbox with a fresh epoch
before admitting the first frame. The next cue or proven gap can start
at an earlier PTS. Continued publication uses exact per-frame recovery
witnesses; the App's broader ASS command fence remains closed. Another
clear starts a distinct reservation only after the prior hold resolved;
superseding a pending hold, invalid proof, retirement or changed AV
binding never gains the new epoch. The existing publisher checks the
witness again at mailbox stage, admission, and immediately before enqueue.

Host runs the actual publisher/mailbox against fake AV objects and checks
backward PTS, cue and proven gap, stale and superseded work, old queued
tuple discard, replacement, retirement and failure at final proof check.
Exact replay and iPhoneOS arm64 syntax cover default-off, reservation
without recovery, recovery only, and cumulative warm gates. This is still
the existing gated composed path; detached warm handoff, manual formal
entry, real playback and full device presentation remain separate. No
build/link, signing, installation, device or stable target changes.

### 0042: exact-owner hidden adoption of the warmed surface

`ORVEX_ASS_WARM_HIDDEN_ADOPTION` defaults off. The App offers only the
backing layer of the exact current prepared drawable, and only while its
window exists. After a proven sample enqueue and owner registration, the
same warmed surface may attach **hidden** to that host; there is no stock
or SPU suppression, and no other layer is inserted, moved, or shown. Exact
owner, hidden parent identity and live proof must continue to match for the
same scratch surface to renew. This is still a paced prefill layer, not the
active publication queue. App owner retirement or renderer retirement removes
only the same owned, hidden child. A changed host cannot adopt or republish
that surface. It is neither a PiP readiness signal nor an AVKit operation;
there is no availability, start, or restore path here.

`python3 scripts/test-ass-warm-owner-export.py --adopt` verifies cumulative
0041→0042 fingerprints, actual extracted publisher/owner checks on host
(real CALayer hierarchy; substitute AV renderer), and actual iPhoneOS arm64
renderer and App front-end checks. Retains separate off/default and renewal
tests. No actual display timing, AVKit/device result, link, package, or
Test 50 change; manual availability must bind to a real controller and
continuously fed verified active publisher before showing an entry.

### 0043: continuous typed feed for the same adopted hidden layer

`ORVEX_ASS_HIDDEN_CONTINUOUS` defaults off. After a verified 0042 hidden
adoption on main, the old scratch writer is permanently spent before its
one exact-layer clear. The real renderer switches to the ordinary
`OrvexComposedPublisher` / `OrvexOwnedCompositionEpoch` mailbox with a
dedicated composition adapter, not a faster scratch loop. Only same-owner
direct cue/gap evidence is staged or enqueued. The one-latest mailbox
preserves real timing and compositor output; main drops under AV
backpressure and rechecks the exact still-hidden mount and cue/gap proof.
Retirement revokes the continuous publisher and removes only the exact
hidden layer. No stock video, SPU, second decoder, or availability change.

The hidden mode has no synthetic AVKit binding and accepts none until an
actual handover is built. This keeps the matched seek recovery path's real
binding semantics separate. Manual activation still needs a typed transition
to the actual controller/restore path on this same layer, active-frame
continuity and confirmed on-device timing. This is not enablement.

`python3 scripts/test-ass-matched-seek-recovery.py --continuous` exercises
the actual publisher and mailbox on host (AV stand-ins): one-latest tuples,
pressure, revocation, bad provenance, attachment and owner retirement. It
also retains the 0041 matched-seek checks and verifies the actual publisher,
renderer and App owner arm64 gate matrix with exact 0042→0043 replay. No
linkage, packaging, AVKit screen playback, installation, or Test 50 change.

### 0044: real typed controller preparation on the hidden continuous ASS layer

Opt-in source gate `ORVEX_ASS_WARM_TYPED_BIND` defaults off and requires
the hidden continuous publisher and native typed drain. After the first
successful proof-bound continuous enqueue, one main-lane transaction offers
that same layer to the existing VLC native AVKit preparer as the real sample
buffer content source. The exact mounted owner scopes its observer factory to
this one layer during synchronous preparation. The returned observer is
initially ineligible and does not populate the App's manual PiP broker.
The publisher accepts a genuine typed controller only inside that transaction,
checking the still-current frame proof, renderer, layer, source, session,
generation and renderer epoch. The hidden writer and timestamp history persist;
natural inline video/SPU stay unchanged. A wrong detach is ignored; genuine
detach and mismatched content sources fail closed. This does not start PiP,
show that layer, claim availability, or set up restoration for ordinary ASS.

Verification: `python3 scripts/test-ass-matched-seek-recovery.py --typed-controller`
and `python3 scripts/test-ass-warm-owner-export.py --typed-scope`, exact
patch replay, actual source host harnesses with fake AVKit and real iPhoneOS
arm64 syntax, plus the actual existing typed native controller source syntax
in gates 0/1. No linking, App execution, installation or device evidence.

### 0045: Gated native manual entry, still isolated

On the isolated modern view only, `ORVEX_ASS_WARM_MANUAL_START` wires a native
safe-area upper-right button to the existing broker’s real AVKit manual start.
The control requires the foreground original window/drawable/session, the
exact native typed drain binding and layer, a successful recent continuous
enqueue whose lease is still current, and AVKit's live possibility getter.
The publisher exports only a weakly scoped predicate, not its sample or any
VLC pointer. The one permitted submission consumes the binding's manual entry;
only the matching real didStart can report active. Fixture and general dev
command routes cannot start this binding. No stock/SPU visibility changes,
automatic start, or generator flags are introduced. If the hidden source does
not become possible on a device, it stays unavailable.

`python3 scripts/test-ass-matched-seek-recovery.py --manual-start` replays
and pins 0045, exercises the real publisher predicate and presentation broker
with stand-ins, and syntax-checks the renderer, publisher, Fabric view, broker
and session with actual iPhoneOS arm64 flags. The ordinary no-flag script
remains the matched-seek regression. This is not proof of AVKit presenter
visibility, repeated availability, or an end-to-end recovery on the new
hidden route. Native return/restore, active layer ownership/seek transition,
linking, and real device acceptance remain pending.

### Isolated manual ASS return to the original inline output

Default-off `ORVEX_ASS_WARM_MANUAL_RESTORE` adds the App route to the
existing 0019/0019b AVKit restore forwarder. Use with the manual route
and `ORVEX_FORMAL_PIP_SCENE_RESTORE=1` (the inline-only variant can only
confirm an already-visible route). A manual request captures the
original window, scene, and unique ordinary video child before asking
AVKit to start. Restore validates the original controller, hidden ASS
source layer, current immutable owner and mounted ordinary video. It
can wait passively for up to 1.5 seconds for that exact original route
to become foreground, key, visible, and rendering. It does not ask
UIKit to activate a scene or alter the route, start a player, change
selection, or seek. Normal video and the subtitle sibling remain
untouched; the PiP-only layer is not exposed over them. The genuine
delegate and broker still do the final binding/stop checks.

Checks: `python3 scripts/test-ass-warm-manual-restore.py` (extracted
real route with stand-in UIKit and AVKit), `python3
scripts/test-inline-pip-restore.py --scene` (exact native delegate
replay and broker), and `python3
scripts/test-ass-matched-seek-recovery.py --manual-restore` (pinned
renderer replay and actual iOS arm64 sources, compile gates off/on).
This is not a packaged or on-device result. The warm manual route
still needs separate active seek/typed producer integration, as the
existing seek recovery exercise is for the exclusive composed lane.

### Active seek on the typed manual ASS source (0046)

Default-off `ORVEX_ASS_WARM_ACTIVE_SEEK` connects the exact warm,
manually-started controller to the retained 0041 seek path. The
existing owner sends its private seek receipt only after revoking
ordinary submission and clearing the active layer. The hidden warm
host identity may survive this command fence but no frame is admitted
by structural ownership alone. The real renderer correlates the
pending receipt with the actual direct ASS cue/gap frame and its
applied decoder lease; the main publisher uses a fresh PTS queue on
the same adoption identity and verifies the exact active controller,
layer and lease again before enqueue. No fallback to unproved video,
stock layer mutations or added decoder. Wrong/replaced/retired source
cannot publish; an unresolved or superseded seek retires and stops
only its matching active PiP source. The original inline route can
still be restored after a seek without reopening it.

`python3 scripts/test-ass-matched-seek-recovery.py --warm-active-seek`
checks exact 0046 replay, real publisher with simulated AVKit
(clearing, missing receipt, backward PTS, same layer and terminal
stop), broker checks and actual iOS arm64 syntax. The restore host
also runs with the active-seek gate on and off. No link/package or
device playback evidence is claimed.
