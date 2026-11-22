# ASS first-failure instrumentation (0012, default off)

Instrumentation only, derived from exact Build 1/2 ASS source. No eligibility,
composition timing, decode/track, fallback, or stop-ack condition is relaxed.
`ORVEX_ASS_FIRST_FAILURE=0` by default. New output is `build/ass-first-failure`;
prior source replay, receipts, archives and apps are not overwritten.

The existing immutable ASS context optionally conforms to `OrvexASSFailureSink`.
It must atomically retain the first by-value numeric record, and independently
perform current-session checks and main-queue UI delivery. Renderer, publisher and
witness invoke it outside their own locks. A sink exception is swallowed so
telemetry cannot change playback decisions. There is no logging/upload/path,
subtitle text, pixel bytes or user media capture.

Reason map is the enum in `OrvexASSFirstFailure.h`:
- 101 witness construction; 102 forced-preroll budget exhausted.
- 110 candidate/compositor rejection; 112 final attempted frame not submitted.
- 201 mailbox rejection; 202 unavailable/failed layer before enqueue;
  203 **actual publisher submit rejected while binding was absent**;
  204 Failed observed after enqueue; 205 publisher commit exception.
- 301 witness input/tick/count; 302 output format/dimensions; 303 CV lock return;
  304 wrong/missing marker pixels at the current media tick; 305 order rejection.
- 111, 200 and 306 are reserved, not emitted. In particular normal revoke/EOF
  does not emit generic 200. Renderer generic diagnostics skip nil publisher,
  already-revoked publishers and closed renderers. More-specific reports happen
  before generic fallback; sink first-wins keeps them intact.

The 203 check is the actual synchronized submit rejection snapshot, not a racy
preflight read. Its callback runs only after releasing the lock. The context is
stored before publishing the publisher reference, solely for telemetry; binding
still happens at the old point. No pre-bind delay/fix is included.

Payload attachment bits examine actual CVBuffer attachments in both modes:
left chroma top/bottom presence and exact value; clean/preferred aperture;
field-count/gamma/CG-profile presence; unknown key; three effective709 presence/
exact values; PAR presence and square numeric value; selected wrong value types.
No arbitrary key/value is exported. These positive observations are NOT a
complete validation or stream-declared metadata proof. descriptorMask bits 0–2:
picture/source/output effective709+limited; 3–5: respective square positive SAR;
6–8: respective full uncropped dimensions matching the actual pixel buffer;
9: actual converter==NULL. Chroma/fourcc and place geometry remain separate.
`osStatus` is the actual CVPixelBuffer lock error for 303; zero elsewhere means
not captured, not a guarantee of OS success.

`python3 scripts/test-ass-first-failure.py` replays four exact files, compiles
three ARM objects with diagnostics 1 and checks syntax with diagnostics 0.
Focused synthetic host runs actual publisher/witness: original 29 checks plus
first-wins, actual left chroma attachment readback, unknown/709 bits, actual203
rejection and quiet ordinary retirement. AVKit remains fake. No device inference
can be drawn from these tests. Root reviews and owns any later package assembly.
