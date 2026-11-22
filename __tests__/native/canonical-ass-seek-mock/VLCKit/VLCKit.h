#import <Foundation/Foundation.h>
@interface VLCTime : NSObject
@property(nonatomic,strong) NSNumber *value;
+ (instancetype)timeWithNumber:(NSNumber *)n;
@end
@interface VLCMedia : NSObject
@property(nonatomic,strong) VLCTime *length;
@end
@interface VLCMediaPlayer : NSObject
@property(nonatomic,strong) VLCMedia *media;
@property(nonatomic,strong) VLCTime *time;
@property(nonatomic) BOOL seekable;
@property(nonatomic,getter=isPlaying) BOOL playing;
@property(nonatomic,strong) id answer;
@property(nonatomic,copy) dispatch_block_t during;
@property(nonatomic) NSUInteger calls;
@property(nonatomic) int64_t last;
- (BOOL)isSeekable;
- (id)orvexPendingTrackedSeekToMilliseconds:(int64_t)target expectedMedia:(VLCMedia *)media;
@end
@protocol VLCDrawable <NSObject>
@end
@protocol VLCPictureInPictureMediaControlling <NSObject>
- (void)play;
- (void)pause;
- (void)seekBy:(int64_t)offset completion:(dispatch_block_t)completion;
- (int64_t)mediaLength;
- (int64_t)mediaTime;
- (BOOL)isMediaSeekable;
- (BOOL)isMediaPlaying;
@end
@protocol VLCPictureInPictureWindowControlling <NSObject>
@end
@protocol VLCPictureInPictureDrawable <NSObject>
- (id<VLCPictureInPictureMediaControlling>)mediaController;
- (void (^)(id<VLCPictureInPictureWindowControlling>))pictureInPictureReady;
@end
