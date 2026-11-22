# Built-in single-ASS proof route (source only)

This is a distinct development entry, `assFixture`, never an arbitrary file mode.
No existing package or embedded resource was changed. Project generation adds the
resource ONLY when `ORVEX_ASS_FIXTURE_RESOURCE` explicitly points to the exact
`single-ass-qa.mkv` SHA e24b8b98ba79fe573fda6402b779ff4597d773feda08a8056f9f26d0433f76f2.
Native loading independently enforces its bundle URL, <=1MiB size, and same hash.
`generate-local.py NEW_DIRECTORY` reproduces it with existing ffmpeg/ffprobe only.
No package generation/build or installation is authorized by this source change.
The repository prohibition on generated-media import to physical devices still
applies; a later baked-in test scope decision must be explicit.

## Track origin, not a list index guess
The exact fixture EBML TrackNumber 3 has TrackType17 and CodecID S_TEXT/ASS.
f7 matroska_segment_parse.cpp:288–290/1181 stores TrackNumber as map key;
matroska_segment.cpp:1106 uses that key as fmt.i_id. input.c:222 creates the master
source with NULL string ID. es_out.c:2364–2398/2440 produces stable `spu/3`.
Runtime is still required to report exactly ONE text track, `spu/3`, type text,
FOURCC 0x20617373 (`ssa `), selected, with a real text-selection ACK. No inference
from ffprobe's stream index, no scanning another URL or creating a second decoder.

Before the player starts, media options pin `sub-track-id=spu/3`, `sub-track=-1`,
`spu=true`, `no-osd`, `no-sub-autodetect-file`, empty `sub-source`/`sub-filter`.
The launch adapter is armed before start; absence of a not-yet-added track is
pending only. Unexpected/removed/duplicate track, changed codec/type/selection,
seek or retirement permanently revokes. Fixture text commands are rejected; AVKit
isMediaSeekable is false and seek completes without decoder jump. Other modes'
selection/audio behavior stays unchanged. The native drawable no longer overwrites
renderer subview geometry in this fixture mode only.

## Shared handshake
Immutable context (session, generation, asset SHA, spu/3, `ssa `) uses a lock for
pending/valid/revoked state. Only actual ACK plus live snapshot grants context valid.
Renderer calls DidCreateEvidence on main before formalPrepare. Existing real
controller observer factory consumes that SAME context/evidence once to create a
dormant broker. Exact controller/layer/evidence/context are checked on notification;
Start and late DidStart independently read the synchronous evidence token plus
current resident app state. A pending ACK does not itself revoke or grant.
Renderer owns pixel witness and publication; this component never sets token valid.
All app-side closures capture weak view/session; no extra decoder ownership.

Expected media windows: A [1,4), gap [4,7), B [7,11), EOF12s. Actual rendered
vector probes, same-tuple BGRA commit and producer isolation together are required;
ACK alone is still NOT queued-SPU provenance. A successful enqueue is not visible
AVKit presentation. Actual PiP text remains device visual acceptance, not host proof.

## Verification scope
Actual adapter/session host tests include launch dormancy, real ACK, text mutation
rejection, unavailable seek and completion. Actual context test includes 100
revoke-vs-ACK races. Exact RN arm64 compile arguments syntax-check native caller,
Session and adapter; only existing wrapper documentation warnings. Shared evidence
and renderer must independently pass their tests and whole-source review. No link,
App build, playback or device claim.
