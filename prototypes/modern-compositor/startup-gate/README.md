# ASS-only startup ordering (0014, Build 4 source candidate)

Derived from the frozen Build 3 first-failure replay. No ordinary-file behavior,
media/subtitle qualification, second decoder, or timeout-as-stop-ACK is added.
`ORVEX_ASS_STARTUP_GATE=0` by default; enabled only for the exact ASS context.
Mini's separate 0013 fixes the real controller's protocol conformance metadata.
This overlay retains the conformance gate and reports 122 when it fails.

Before the real main-queue prepare finishes, render callbacks drop at most 128
frames / 5 seconds. They do not attempt composition, submit, or the former
finally-revoke path; nothing grants eligibility during this wait. State is scalar
under the existing renderer synchronized lock. The actual synchronous prepare
returns/throws, then a binding snapshot determines finished/failed state.

A timeout is sticky. If main arrives later it skips native binding and retires the
publisher through the existing fallback owner. If timeout happens during native
prepare, any late real binding is revoked and `formalClose` requests real drain;
there is no fabricated detach, lease release or old-layer reuse. Waiting ends on
an input callback, not a timer. No input means no immediate replacement image.
Failures retain the existing one-way same-decoder new stock host behavior.

New numeric first-cause codes (same unchanged diagnostic ABI):
120 startup budget/previous abort; 121 prepare finished without accepted binding;
122 missing runtime typed protocol; 123 prepare exception; 124 live layer flush/
Failed notification; 125 current owner/contentSource mismatch; 126 no submission
at the earlier fallback-revoke site. 124 uses status for rendering status and
forced for requiresFlush. These are observations, not claims about device cause.
Normal closed/revoked paths do not overwrite a first diagnostic.

`python3 scripts/test-ass-startup-gate.py` replays exact renderer and publisher,
compiles focused ARM objects, and extracts actual main prepare and render startup
blocks into a Foundation host with fake binding/controller. 143 assertions cover
128/129 frames, clock budget, missing conformance, failed/throwing prepare, timeout
before and during bind, actual pre-bind drop/post-bind proceed, stale nil snapshot refresh, bound-then-throw and ordinary close.
No AVKit animation, visual fallback or device behavior is established by this host.

Outputs only `build/ass-startup-gate`:
- `samplebufferdisplay-ass.o`
- `OrvexComposedPublisher.o`
- `receipt.json` with full commands, source and object hashes.

Witness is unchanged: preserve Build 3's audited witness object. Archive assembly
must also consume the separately reviewed runtime-conforming controller, replace
existing member names, and preserve every other helper/base member. No wrapper,
App, archive, signing, device actions or commits are performed by this slice.
