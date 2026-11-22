#include "../ios/OrvexRN/OrvexMountedGlassPolicy.h"
#include <cassert>
#include <iostream>

int main() {
  using P = OrvexMountedGlassPolicy;
  P glass;
  assert(glass.update(true, false, false) == P::None); // props before window
  assert(glass.update(true, false, true) == P::None); // window but zero geometry
  assert(glass.update(true, true, false) == P::ApplyRegular);
  for (int i = 0; i < 100; ++i) assert(glass.update(true, true, false) == P::None);
  assert(glass.update(true, false, false) == P::Clear); // zero bounds
  assert(glass.update(true, false, false) == P::None);
  assert(glass.update(true, true, false) == P::ApplyRegular);
  assert(glass.update(true, true, true) == P::ApplyRegular); // another window
  assert(glass.update(true, true, false) == P::None);
  assert(glass.update(true, false, true) == P::Clear); // detach
  assert(glass.update(true, true, true) == P::ApplyRegular); // reattach
  assert(glass.update(false, true, false) == P::Clear); // opaque props
  assert(glass.update(false, true, false) == P::None);
  assert(glass.update(false, false, true) == P::None);
  assert(glass.update(false, true, true) == P::None); // no stale opaque material
  assert(glass.update(true, true, false) == P::ApplyRegular);
  glass.externalEffectAssigned(); // existing flat utility nil assignment
  assert(!glass.enabled);
  assert(glass.update(glass.enabled, false, true) == P::None);
  assert(glass.update(glass.enabled, true, true) == P::None);
  assert(glass.update(true, true, false) == P::ApplyRegular); // portrait restoration
  P detachedOpaque;
  assert(detachedOpaque.update(true, false, false) == P::None);
  assert(detachedOpaque.update(false, false, false) == P::None);
  assert(detachedOpaque.update(false, true, true) == P::None);
  // Retained same-window player: all three reopenings require a fresh apply,
  // but repeated progress/prop updates in each presentation stay no-ops.
  P retained;
  OrvexGlassVisibilityPolicy host;
  for (int cycle = 0; cycle < 3; ++cycle) {
    assert(host.setVisible(true));
    retained.invalidatePresentation();
    assert(host.schedule());
    auto ticket = host.generation;
    assert(!host.schedule()); // coalesced for this generation
    assert(!host.consume(ticket, true)); // same-turn layout cannot cross barrier
    assert(!host.barrierCrossed);
    assert(host.crossBarrier(ticket));
    assert(!host.consume(ticket, false)); // hidden/zero/actively fading ancestor
    assert(host.dirty);
    assert(retained.update(true, false, false) == P::None);
    assert(host.consume(ticket, true));
    assert(retained.update(true, true, false) == P::ApplyRegular);
    for (int i = 0; i < 100; ++i) {
      assert(!host.setVisible(true));
      assert(!host.schedule());
      assert(!host.consume(ticket, true));
      assert(retained.update(true, true, false) == P::None);
    }
    assert(host.setVisible(false));
    assert(retained.invalidatePresentation());
    assert(!host.consume(ticket, true)); // stale queued visible completion
    assert(!host.dirty);
  }
  assert(host.setVisible(true));
  assert(host.schedule());
  auto oldVisible = host.generation;
  assert(host.setVisible(false));
  assert(host.setVisible(true));
  assert(host.schedule());
  auto newVisible = host.generation;
  assert(!host.crossBarrier(oldVisible)); // stale callback cannot open newer gate
  assert(!host.barrierCrossed);
  assert(!host.consume(oldVisible, true)); // old callback cannot consume newer dirty
  assert(host.dirty);
  assert(!host.consume(newVisible, true));
  assert(host.crossBarrier(newVisible));
  assert(host.consume(newVisible, true));
  host.invalidate(); // detach/reparent
  assert(host.schedule());
  auto oldWindow = host.generation;
  host.invalidate(); // new attachment
  assert(!host.crossBarrier(oldWindow));
  assert(!host.consume(oldWindow, true));
  assert(host.dirty);
  host.reset(); // recycle owner identity
  assert(!host.consume(host.generation, true));
  for (bool opaque : {false, true}) {
    P nilMode;
    if (!opaque) { nilMode.update(true, true, false); nilMode.externalEffectAssigned(); }
    nilMode.invalidatePresentation();
    assert(nilMode.update(nilMode.enabled, true, false) == P::None);
    assert(!nilMode.enabled);
  }
  assert(OrvexGlassOpacityReady(false, .45, .45, false, 0, false)); // disabled generic row
  assert(!OrvexGlassOpacityReady(false, .45, .45, false, 1, true)); // scoped owner still fading
  assert(!OrvexGlassOpacityReady(false, 1, 1, true, .45, true));
  assert(OrvexGlassOpacityReady(false, 1, 1, false, 0, true)); // static old presentation ignored
  assert(!OrvexGlassOpacityReady(true, 1, 1, false, 1, false));
  assert(!OrvexGlassOpacityReady(false, 0, 0, false, 1, false));
  std::cout << "mounted glass bounded lifecycle host tests passed\n";
}
