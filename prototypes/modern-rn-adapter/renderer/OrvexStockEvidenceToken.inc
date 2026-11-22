// Included by the actual controller object; no raw VLC pointer or frame capture.
@protocol OrvexStockTokenOwner <NSObject>
- (void)deliverStockEvidence:(id<OrvexStockFrameEvidence>)evidence;
@end
@interface OrvexStockEvidenceToken:NSObject<OrvexStockFrameEvidence>
- (instancetype)initWithOwner:(id<OrvexStockTokenOwner>)owner;
- (void)recordEligible:(BOOL)eligible;
@end
@implementation OrvexStockEvidenceToken {
 __weak id<OrvexStockTokenOwner> _owner;
 BOOL _valid,_revoked,_queued;
}
- (instancetype)initWithOwner:(id<OrvexStockTokenOwner>)owner {if((self=[super init]))_owner=owner;return self;}
- (BOOL)isValid {@synchronized(self){return _valid&&!_revoked&&_owner!=nil;}}
- (BOOL)isRevoked {@synchronized(self){return _revoked||_owner==nil;}}
- (void)recordEligible:(BOOL)eligible {
 @synchronized(self){
  if(_revoked)return;
  if(eligible){if(_valid)return;_valid=YES;}
  else{_valid=NO;_revoked=YES;}
  if(_queued)return;_queued=YES;
 }
 dispatch_async(dispatch_get_main_queue(), ^{
  NSAssert(NSThread.isMainThread,@"Stock evidence publisher");
  @synchronized(self){self->_queued=NO;}
  id<OrvexStockTokenOwner> owner=self->_owner;
  [owner deliverStockEvidence:self]; // Consumer reads latest token, not queued BOOL.
 });
}
@end
