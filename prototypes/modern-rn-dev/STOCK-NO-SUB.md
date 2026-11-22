# Explicit local stock/no-subtitle development mode

Source-only next increment; no ordinary-file feature is shipped or enabled in the
existing app artifact. The renderer's separate 0005 experiment gate remains off
by default. This UI must not be described as subtitle PiP support.

The separate `pickSourceNoSubs` action uses the existing picker and the same
single-player session lifecycle. Local `fileURL` is checked before acquiring a
scope. Replacing a file still waits for the prior player to truly stop; this code
does not open another concurrent player or read the media for a probe.

Only this mode uses `spu`, `no-osd`, `sub-track=-1`, a slashless nonmatching
`sub-track-id`, and `no-sub-autodetect-file`. The pinned core generates track IDs
with `/`; explicit nonmatching selection returns before default selection. This
keeps the normal SPU infrastructure available without automatically selecting a
subtitle. Both sidecar picker and all subtitle selection commands are blocked.
Existing ordinary inline selection and the controlled sample hash path remain.

A dormant broker binds one exact renderer evidence token and controller/layer,
plus session/generation. Its weak main-thread app predicate verifies the current
owner, audio setup, no switching/close/pending picker or sidecar, and zero actual
selected text tracks. Empty rendered SPU alone is not evidence of no selected
track. Both the token and app predicate are read at snapshot/start/late didStart;
queued positive notifications are not reusable authorization. Revocation is
sticky. Opening another picker revokes this experiment immediately, and canceling
it does not restore eligibility. Choose a new explicit session to try again.

The renderer continues the stock sample and SPU path. Invalid evidence only
requests PiP stop; it never pauses/stops normal inline playback. `didStart` is the
only active confirmation, matching `didStop` is the stop acknowledgement. A stop
request, timeout, failed start or controller detach is not synthesized as stopped.
This is not the still-unimplemented composited sample/SPU ownership fence.

Host evidence: actual broker and forwarding methods with fake AVKit, actual
picker callback, actual app eligibility predicate, source contracts, JSX parsing,
and iOS arm64 syntax using the existing build command. No framework/app link,
actual AVKit, true-file playback, subtitle rendering, device or performance test
was performed for this increment. The renderer-side token/predicate review and
macro-on integration must be checked separately before any runtime claim.
