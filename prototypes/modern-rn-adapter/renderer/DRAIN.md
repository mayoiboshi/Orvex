# Default-off formal PiP shutdown/drain prototype

`0007` applies only after exact `0005`, with `ORVEX_FORMAL_PIP_DRAIN=0`
by default. It does not alter the verified a1eff34 app/framework, stable RN50,
renderer enqueue, audio, media selection or decoder. No app/wrapper was built.

One global reservation holds at most one original ObjC delegate/controller/layer.
A second binding is refused while it exists. The actual broker registers start
synchronously before calling AVKit; the controller only accepts a bindable
observer. Automatic-inline start remains disabled. Untracked willStart/didStart
is rejected with another stop and cannot become a never-started success.
This experimental binding permits one start only, even after a normal stop.

Core close synchronously marks closed, revokes the start gate and existing stock
readiness evidence, then dispatches main drain. Media callbacks remain closed;
matching start/stop callbacks still reach the retained delegate. Late start asks
stop again. Genuine didStop is forwarded to the broker before owner cleanup.
Main cleanup then removes the observer/delegate and content source and releases
the reserved slot. The callbacks never use raw C vout/pip pointers.

Never-started is a distinct outcome only if no registered or observed start
occurred. A genuine stop already observed for this one-shot binding can complete
later close. A failed start, no callback, timeout, possible=false, or content
source assignment is NOT synthesized as a stopped outcome. There is no timeout
or polling. A missing callback holds one reservation indefinitely and disables
new experimental PiP, without stopping inline decoding/audio.

This is not a complete display-recovery protocol: completion is internal cleanup,
not a typed renderer stock/composed restoration acknowledgement. No composed
sample publisher is connected here; its future submission gate must share the
revocation fence. Existing stock enqueue intentionally continues. Source close
may remove its inline UIView while the old PiP controller is draining; host
ownership proof does not establish AVKit's visual behavior for that situation.

Host tests extract actual patched formalClose/delegate methods, use the real
lease and broker, and fake AVKit. They cover bounded second-reservation refusal,
late start, wrong controller, no false ack, genuine stop before/after close,
never-started and untracked start. Gate0/gate1 complete controller syntax and
arm64 object compile use the prior captured configured flags. No actual AVKit
or device behavior, latency, output restoration or error-free detach is claimed.
