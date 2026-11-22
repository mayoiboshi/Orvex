# Hidden one-shot text control gate (source/host only)

This slice is directly consumed by the existing native RN session, not the renderer.
No JS button, new player, URL access, publisher option or PiP eligibility is added.
The hidden `embeddedTextOnce` command uses the existing session/generation and numeric
track token. It rejects stock/sample/PiP sessions, pending source/picker transitions
and sidecar scopes. Normal audio and subtitle requests keep their original behavior.

Opt-in accepts only one live, unique text ID with one of the f7 SSA/subt/TEXT/tx3g/wvtt
codecs, and requires no currently selected text. Identity is installed before issuing
exclusive selection. A list refresh alone cannot ACK. The actual serial-main engine
`mediaPlayerTrackSelected` callback delivers text ID to the adapter synchronously;
confirmation also requires the current snapshot to have exactly that unique ID,
same codec/type, and exactly one selected text track. Revision starts at 1; removal,
identity/codec/type change, deselection, ambiguity, ordinary subtitle commands,
picker, seek or session retirement sticky-revoke it once to revision 2. Audio ACKs
cannot confirm text. Repeated requests are denied, never re-arm.

**Not media provenance:** engine selection callbacks carry no request revision.
A callback received after a request plus a matching live list is control-state
acknowledgement only, not proof of causality or of queued SPU ownership. There is
no proven association between this revision and an already queued subtitle image.
`rendererReady` is always false. The composed publisher does not consume this state;
no consumer may grant Start from `acknowledged`. A future renderer contract must
capture and validate an applied configuration revision with the actual produced
SPU/sample and invalidate outstanding work when it changes. Existing ordinary-file
inline playback remains intact, including any preexisting rendered text.

Checks: actual adapter host (108 checks), actual session callbacks (48), existing
stock policy (12 + 5 contracts). Actual iOS arm64 syntax for native caller, session,
adapter passes using the recorded RN compile arguments (two existing wrapper
header documentation warnings). No full app build, device, AVKit or media test.
