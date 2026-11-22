#pragma once
#include <algorithm>
#include <cmath>

struct OrvexLandscapeStatusGeometry {
  double titleX;
  double titleWidth;
  double buttonY;
};

// Center in the drawable, not the asymmetric notch-safe area. Both sides reserve
// the same available radius so long titles never drift or overlap live status.
static inline OrvexLandscapeStatusGeometry OrvexLandscapeStatusLayout(double width,
    double drawableCenter, double leftWidth, double rightWidth)
{
  double radius = std::max(0.0, std::min(drawableCenter - 12 - leftWidth - 12,
      width - 12 - rightWidth - 12 - drawableCenter));
  return {drawableCenter - radius, radius * 2, 36};
}

static inline double OrvexCompactFeedbackWidth(double hostWidth, double leftSafe,
    double rightSafe, double textWidth)
{
  double available = std::max(0.0, hostWidth - 2 * std::max(leftSafe, rightSafe) - 24);
  return std::min(available, std::max(64.0, std::ceil(textWidth) + 32));
}
