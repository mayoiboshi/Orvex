# Typed renderer drain seam (default off)

0009 applies to the exact 0007 controller pinned by typed-drain-manifest.json.
The separately owned 0008 sample publisher patch is independent, not incorporated
here. ORVEX_FORMAL_PIP_TYPED_DRAIN defaults to 0 and requires true drain gate 1.
No RN caller opts in, no package/device validation has occurred.

The caller registers immutable session, generation, renderer epoch, expected
layer and a weak sink on main. Controller identity is not invented: after actual
AVKit construction, drain reservation and broker gate installation, it forms an
immutable binding from the actual controller and source layer. Native delegate
and observation are prepared before the synchronous willBind callback. That
callback may only validate/bind; publication must be deferred until prepare
returns. NO declines without a detach ACK. Reentrant close after YES drains the
already prepared controller. A thrown accepting callback also closes through the
same drain; it never manufactures DidStop. Pre-bind exceptions have no published
binding and fail closed; they need not prove successful cleanup/recovery.

Completion checks the exact binding object and registered tuple, actual nil
source/delegate and removed observation. State is cleared before notifying the
weak sink, on main and outside owner locks. DidStop and never-started remain
separate outcomes. The original single reservation remains held through the
callback, so reentrant reserve cannot create another binding before cleanup
returns. A lost sink or callback cannot authorize recovery. User callbacks must
not throw; exceptional callback failure is fail-closed, not a successful drain.

This proves source detachment only, not inline display restoration, flushed
pixels, or compositor epoch recovery. Missing AVKit callbacks may retain one
binding plus reachable objects indefinitely, denying subsequent PiP. There is
no timeout, polling, forced detach, decoder pause/stop or inferred success.

Validation: check-typed-pip-drain.py replays the pinned patch and uses inherited
real iPhone arm64 flags for both gate syntax checks and the enabled object.
test-typed-pip-drain.py compiles actual prepare, close, typed-completion and AVKit
delegate method bodies with actual drain lease/broker and fake AVKit. It covers
accept/decline, synchronous close and exception at binding, dead weak sink,
wrong identity, attached rejection, duplicate/late completion, genuine DidStop,
never-started, reservation denial during callback and lock-free callbacks.
Host behavior is not real AVKit callback/lifecycle evidence.
