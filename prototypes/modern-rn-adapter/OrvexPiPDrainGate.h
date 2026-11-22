#import <Foundation/Foundation.h>
#ifndef ORVEX_PIP_HOST_TEST
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>
#endif
// Used only by an opt-in controller lease. No renderer completion is inferred
// from this interface. Main-thread start registration precedes AVKit calls.
@protocol OrvexPiPDrainGate <NSObject>
- (BOOL)matchesController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer;
- (BOOL)registerStartForController:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer;
- (void)revoke;
@end
@protocol OrvexPiPDrainBindable <NSObject>
- (BOOL)installDrainGate:(id<OrvexPiPDrainGate>)gate;
@end
