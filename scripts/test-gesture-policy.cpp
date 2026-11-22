#include "../ios/OrvexRN/OrvexGesturePolicy.h"
#include <cassert>
#include <limits>
int main() {
  for (double width : {200., 320., 390., 568., 844., 1024.}) {
    for (double inset : {0., 24., 47., 59.}) {
      const double left = std::max(24., inset);
      // Initial/rotated inline/fullscreen coordinates use the drawable width.
      for (double x : {left, width*.25-.01, width*.25, width*.5, width*.75-.01, width*.75, width-inset}) {
        const int expected = x < left || x > width-inset ? 2 : x < width*.25 ? -1 : x >= width*.75 ? 1 : 0;
        assert(OrvexReachableDoubleTap(x,width,inset,inset,true)==expected);
      }
      assert(OrvexReachableDoubleTap(left-.01,width,inset,inset,true)==2);
      assert(OrvexReachableDoubleTap(width-inset+.01,width,inset,inset,true)==2);
    }
    for (double x : {0., width*.1, width*.5, width*.9, width})
      assert(OrvexReachableDoubleTap(x,width,0,0,false)==0); // iPad unchanged
  }
  assert(OrvexReachableDoubleTap(-1,390,0,0,true)==2);
  assert(OrvexReachableDoubleTap(391,390,0,0,true)==2);
  assert(OrvexReachableDoubleTap(0,0,0,0,true)==2);
  assert(OrvexReachableDoubleTap(std::numeric_limits<double>::quiet_NaN(),390,0,0,true)==2);
  assert(OrvexReachableDoubleTap(40,std::numeric_limits<double>::infinity(),0,0,true)==2);
  assert(OrvexReachableDoubleTap(70,100,123,0,true)==2);
  // Fullscreen lock column is no longer globally excluded: free video above/below
  // its actual overlay hitbox belongs to the left quarter.
  assert(OrvexReachableDoubleTap(100,844,59,0,true)==-1);
  assert(OrvexReachableDoubleTap(200,844,59,0,true)==-1);
  assert(OrvexReachableDoubleTap(211,844,59,0,true)==0);
  assert(OrvexReachableDoubleTap(633,844,59,0,true)==1);
  for(int mask=0;mask<32;++mask) {
    assert(OrvexVolumeHUDAllowed(mask&1,mask&2,mask&4,mask&8,mask&16) == (mask==31));
    assert(OrvexGestureBlocked(mask&1,mask&2,mask&4,mask&8,mask&16) == (mask!=0));
  }
  assert(OrvexVolumeCallbackCurrent(true,2,2,3,3,true,true));
  assert(!OrvexVolumeCallbackCurrent(false,2,2,3,3,true,true));
  assert(!OrvexVolumeCallbackCurrent(true,3,2,3,3,true,true)); // pause/restart same media
  assert(!OrvexVolumeCallbackCurrent(true,2,2,4,3,true,true)); // recycle
  assert(!OrvexVolumeCallbackCurrent(true,2,2,3,3,false,true)); // episode switch
  assert(!OrvexVolumeCallbackCurrent(true,2,2,3,3,true,false)); // background/paused
  for(int mask=0;mask<8;++mask)
    assert(OrvexHUDDuplicate(mask&1,mask&2,mask&4)==(mask==6));

  OrvexTransportFeedbackPolicy feedback;
  assert(feedback.stateCallbackMayRevealControls());
  auto first=feedback.begin();
  assert(!feedback.stateCallbackMayRevealControls()); // command and delayed paused/playing
  assert(feedback.acceptsTimer(first)); // .9s hides badge only, visibility intent persists
  assert(!feedback.stateCallbackMayRevealControls());
  auto second=feedback.begin();
  assert(!feedback.acceptsTimer(first)); // rapid re-toggle cannot be hidden by old timer
  assert(feedback.acceptsTimer(second));
  feedback.reset(); // user single tap/button/new session/rotation
  assert(feedback.stateCallbackMayRevealControls());
  assert(!feedback.acceptsTimer(second));
}
