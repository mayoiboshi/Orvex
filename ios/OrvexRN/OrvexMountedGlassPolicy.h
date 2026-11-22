#pragma once

// A bounded material application policy, independent of UIKit rendering.
struct OrvexMountedGlassPolicy {
  enum Action { None, Clear, ApplyRegular };
  bool enabled = false;
  bool applied = false;

  Action update(bool requested, bool ready, bool attachmentChanged) {
    enabled = requested;
    if (!enabled || !ready) {
      bool wasApplied = applied;
      applied = false;
      return wasApplied ? Clear : None;
    }
    if (!applied || attachmentChanged) {
      applied = true; // Commit before UIKit can cause another layout callback.
      return ApplyRegular;
    }
    return None;
  }

  bool invalidatePresentation() { bool wasApplied = applied; applied = false; return wasApplied; }

  void externalEffectAssigned() { enabled = false; applied = false; }
};

// One refresh per explicit presentation generation; stale queued work is inert.
struct OrvexGlassVisibilityPolicy {
  unsigned long long generation = 0;
  unsigned long long scheduledGeneration = 0;
  bool visible = false;
  bool dirty = false;
  bool barrierCrossed = false;

  bool setVisible(bool next) {
    if (visible == next) return false;
    visible = next;
    invalidate();
    return true;
  }
  void invalidate() { ++generation; dirty = visible; barrierCrossed = false; }
  bool schedule() {
    if (!visible || !dirty || scheduledGeneration == generation) return false;
    scheduledGeneration = generation;
    return true;
  }
  bool crossBarrier(unsigned long long expected) {
    if (expected != generation || !visible) return false;
    barrierCrossed = true;
    return true;
  }
  bool consume(unsigned long long expected, bool ready) {
    if (expected != generation || !visible || !dirty || !barrierCrossed || !ready) return false;
    dirty = false;
    return true;
  }
  void reset() { visible = false; invalidate(); }
};

// Generic dimmed surfaces retain material; only explicit presentation owners
// require fully settled opacity (route transitions and player controls fades).
static inline bool OrvexGlassOpacityReady(bool hidden, double alpha, double opacity,
    bool animating, double presentationOpacity, bool presentationOwner)
{
  if (hidden) return false;
  if (presentationOwner) return alpha >= 0.999 && opacity >= 0.999 && (!animating || presentationOpacity >= 0.999);
  return alpha > 0 && opacity > 0 && (!animating || presentationOpacity > 0);
}
