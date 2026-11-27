#import <UIKit/UIKit.h>
#import "../OrvexMountedGlassView.h"
#import "../OrvexGlassTrace.h"
#import "../OrvexGesturePolicy.h"
#import "../Native/OrvexNativeCommon.h"

@interface OrvexFullscreenControlsContainer : UIView <OrvexGlassPresentationOwner>
@end

@interface OrvexPortraitReturnProjection : NSObject
@property(nonatomic, strong) UIView *snapshot;
@property(nonatomic, weak) UIView *surface;
@property(nonatomic, weak) UIView *playerHost;
@property(nonatomic, weak) UIScrollView *scroll;
@property(nonatomic, weak) UIWindow *window;
@property(nonatomic, copy) NSString *revision;
@property(nonatomic) CGRect stageRect;
@property(nonatomic) CGRect snapshotRect;
@property(nonatomic) CGRect windowBounds;
@property(nonatomic) CGRect scrollRect;
@property(nonatomic) CGPoint offset;
@property(nonatomic) UIEdgeInsets insets;
@property(nonatomic) UIEdgeInsets adjustedInsets;
@property(nonatomic, strong) NSMapTable<UIImageView *, id> *images;
@property(nonatomic) NSUInteger imageCount;
+ (instancetype)capturePlayer:(UIView *)player;
- (BOOL)contentUnchanged;
- (BOOL)landingMatchesPlayer:(UIView *)player;
@end

NSString *OrvexProjectionNativeID(UIView *view);
NSString *OrvexProjectionRevision(UIView *view);
BOOL OrvexProjectionClose(CGFloat a, CGFloat b);
BOOL OrvexProjectionRectClose(CGRect a, CGRect b);
void OrvexProjectionImages(UIView *view, UIView *exclude, NSMapTable *images);

@interface OrvexFullscreenViewController : UIViewController
@property(nonatomic, copy) dispatch_block_t layoutDidChange;
@property(nonatomic, copy) dispatch_block_t episodePickerEscapeHandler;
@property(nonatomic) UIInterfaceOrientationMask orientationMask;
@property(nonatomic) UIInterfaceOrientation entryOrientation;
@property(nonatomic, copy) dispatch_block_t rotationCompletion;
@property(nonatomic, copy) void (^portraitReturnRotation)(CGSize, id<UIViewControllerTransitionCoordinator>);
@end

@interface OrvexEpisodeBackdrop : UIView
@end

@interface OrvexPlayerScrimView : UIView
- (instancetype)initWithTopAlpha:(CGFloat)topAlpha bottomAlpha:(CGFloat)bottomAlpha;
@end

@interface OrvexEpisodePickerCell : UICollectionViewCell
@property(nonatomic, strong) UIImageView *thumbnailView;
@property(nonatomic, strong) UILabel *titleLabel;
@property(nonatomic, strong) UILabel *currentLabel;
@property(nonatomic, strong) UILabel *episodeLabel;
@property(nonatomic, copy) NSString *representedMediaId;
- (void)configureWithTitle:(NSString *)title
              episodeLabel:(NSString *)episodeLabel
                  selected:(BOOL)selected
                    accent:(UIColor *)accent;
@end

// A dedicated accessibility escape path without changing player or other popovers.
@interface OrvexSubtitlePopoverView : UIView
@property(nonatomic, copy) void (^onEscape)(void);
@end

NSString *OrvexFormatRateValue(float rate);

// Dynamic long-press speed HUD with animated alternating double arrows and lock state.
@interface OrvexSpeedBoostHUD : UIView
- (void)updateSelectedIndex:(NSInteger)index lockArmed:(BOOL)lockArmed;
- (void)stopAnimations;
@end

#if ORVEX_MODERN_PRODUCTION_MEDIA_PARSE
// One relay per exact player. Do not expose the VLC 3 notification-shaped
// state selector to VLC 4, which invokes the same selector with an integer.
@interface OrvexModernProductionTransportRelay : NSObject <VLCMediaPlayerDelegate>
@property(nonatomic, copy) void (^onState)(VLCMediaPlayerState);
@property(nonatomic, copy) void (^onTime)(NSNotification *);
@property(nonatomic, copy) void (^onStopping)(VLCMediaPlayer *, VLCMedia *, VLCMediaPlayerStoppingReason);
@end
#endif
