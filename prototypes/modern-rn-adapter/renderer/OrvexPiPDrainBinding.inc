@implementation OrvexPiPDrainBinding
- (instancetype)initWithSession:(NSString *)session generation:(NSUInteger)generation rendererEpoch:(NSUUID *)epoch controller:(AVPictureInPictureController *)controller layer:(AVSampleBufferDisplayLayer *)layer {
 if(!session.length || !epoch || !controller || !layer || controller.contentSource.sampleBufferDisplayLayer!=layer)return nil;
 if((self=[super init])){_session=[session copy];_generation=generation;_rendererEpoch=[epoch copy];_controller=controller;_layer=layer;}return self;
}
@end
