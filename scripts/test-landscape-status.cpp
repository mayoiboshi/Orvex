#include "../ios/OrvexRN/OrvexLandscapeStatusPolicy.h"
#include <cassert>
#include <iostream>

int main() {
  // Phone and tablet landscape, asymmetric notch on either side, narrow window.
  for (double width : {240., 550., 690., 932., 1194.}) {
    for (double shift : {-24., 0., 24.}) {
      double center = width / 2 + shift;
      auto layout = OrvexLandscapeStatusLayout(width, center, 60, 122);
      assert(layout.titleWidth >= 0);
      assert(layout.titleX + layout.titleWidth / 2 == center);
      if (layout.titleWidth > 0) {
        assert(layout.titleX >= 12 + 60 + 12);
        assert(layout.titleX + layout.titleWidth <= width - 12 - 122 - 12);
      }
      assert(layout.buttonY >= 24 + 12); // two disjoint rows
      assert(layout.buttonY + 44 <= 100);
    }
  }
  assert(OrvexCompactFeedbackWidth(390, 0, 0, 60) == 92);
  assert(OrvexCompactFeedbackWidth(390, 0, 0, 80) == 112);
  assert(OrvexCompactFeedbackWidth(390, 0, 0, 10) == 64);
  assert(OrvexCompactFeedbackWidth(390, 0, 0, 1000) == 366);
  assert(OrvexCompactFeedbackWidth(844, 47, 0, 1000) == 726);
  assert(OrvexCompactFeedbackWidth(844, 0, 47, 1000) == 726);
  assert(OrvexCompactFeedbackWidth(20, 0, 0, 30) == 0);
  std::cout << "landscape status and compact HUD geometry passed\n";
}
