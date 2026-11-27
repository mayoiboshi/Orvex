#pragma once
#import <UIKit/UIKit.h>
#import "OrvexLandscapeStatusPolicy.h"

// A passive, unboxed status row. All values come from public device APIs; the
// network glyph indicates interface type only, never invented signal strength.
@interface OrvexLandscapeStatus : UIView
@property(nonatomic, copy) NSString *displayTitle;
@property(nonatomic) CGFloat drawableCenter;
@property(nonatomic, getter=isEnabled) BOOL enabled;
- (void)refresh;
@end
