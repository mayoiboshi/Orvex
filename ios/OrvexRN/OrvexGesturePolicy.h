#pragma once
#include <algorithm>
#include <cmath>
// Shared production policy, exercised by a host-only test (no UIKit/device).
inline bool OrvexVolumeHUDAllowed(bool visible, bool playing, bool foreground, bool attached, bool session) {
  return visible && playing && foreground && attached && session;
}
inline bool OrvexVolumeCallbackCurrent(bool observing, unsigned long epoch, unsigned long capturedEpoch,
    unsigned long generation, unsigned long capturedGeneration, bool sameSession, bool allowed) {
  return observing && epoch == capturedEpoch && generation == capturedGeneration && sameSession && allowed;
}
inline bool OrvexHUDDuplicate(bool hidden, bool timerActive, bool sameText) {
  return !hidden && timerActive && sameText;
}
inline bool OrvexGestureBlocked(bool locked, bool menu, bool portraitSettings, bool seeking, bool navigation) {
  return locked || menu || portraitSettings || seeking || navigation;
}

// Quarter boundaries use the entire drawable surface, never the safe-area width.
// Only the physical navigation/cutout gutters are excluded. Overlay controls
// own their real UIKit hit areas; their x column is not a dead strip.
inline int OrvexReachableDoubleTap(double x, double width, double safeLeft, double safeRight, bool phone) {
  (void)phone; // Both iPhone and iPad support edge double-tap seek (±10s) and center play/pause.
  if (!std::isfinite(x) || !std::isfinite(width) || width <= 0 || x < 0 || x > width) return 2;
  const double left = std::max(24.0, std::isfinite(safeLeft) ? safeLeft : 0.0);
  const double right = std::max(0.0, std::isfinite(safeRight) ? safeRight : 0.0);
  if (width <= left + right || x < left || x > width - right) return 2;
  return x < width * .25 ? -1 : x >= width * .75 ? 1 : 0;
}
struct OrvexTransportFeedbackPolicy {
  unsigned long sequence = 0;
  bool preserveControls = false;
  unsigned long begin() { preserveControls = true; return ++sequence; }
  void reset() { preserveControls = false; ++sequence; }
  bool acceptsTimer(unsigned long captured) const { return captured == sequence; }
  // HUD expiry never ends the control-visibility intent: VLC callbacks can be late.
  bool stateCallbackMayRevealControls() const { return !preserveControls; }
};
