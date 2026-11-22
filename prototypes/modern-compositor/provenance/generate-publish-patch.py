#!/usr/bin/env python3
"""Layer renderer/publisher/mailbox retention on exact 0008 + 0021 sources."""
from difflib import unified_diff
from pathlib import Path
import hashlib,json,sys

repo=Path(sys.argv[1])
prior=repo/'build/ass-live-selected-lease'
renderer=repo/'build/composed-publisher'
dest=Path(__file__).resolve().parent
before,after={},{}
def load(n,path):
    before[n]=(path/n).read_text()
    return before[n]
def edit(s,old,new):
    assert s.count(old)==1, old
    return s.replace(old,new)

n='src/misc/subpicture.h'
s=load(n,prior)
s=edit(s,'struct orvex_ass_owner orvex_AssRenderedOwner(const vlc_render_subpicture *);','''struct orvex_ass_owner orvex_AssRenderedOwner(const vlc_render_subpicture *);
struct orvex_ass_lease *orvex_AssProofHold(const vlc_render_subpicture *, struct orvex_ass_owner);
bool orvex_AssProofMatches(const struct orvex_ass_lease *, struct orvex_ass_owner);''')
after[n]=s
n='src/misc/subpicture.c'
s=load(n,prior)
s=edit(s,'\n#endif\n\nvlc_render_subpicture *vlc_render_subpicture_New', '''
struct orvex_ass_lease *orvex_AssProofHold(const vlc_render_subpicture *render,
                                         struct orvex_ass_owner expected)
{
    const struct orvex_ass_owner actual = orvex_AssRenderedOwner(render);
    if (!actual.decoder || actual.decoder != expected.decoder ||
        actual.applied_epoch != expected.applied_epoch)
        return NULL;
    struct orvex_ass_lease *lease = ((const struct orvex_rendered_spu *)render)->lease;
    vlc_atomic_rc_inc(&lease->rc);
    return lease;
}

bool orvex_AssProofMatches(const struct orvex_ass_lease *lease, struct orvex_ass_owner expected)
{
    return orvex_AssLeaseMatches(lease, expected);
}
#endif

vlc_render_subpicture *vlc_render_subpicture_New''')
after[n]=s
p='prototypes/modern-compositor/'
n=p+'owned-publication/OrvexOwnedComposition.h'
s=load(n,repo)
s=edit(s,'@property(nonatomic,readonly,strong) NSUUID *epochID;\n@end','''@property(nonatomic,readonly,strong) NSUUID *epochID;
#if ORVEX_LIVE_ASS_PUBLICATION
// Controlled wrapper: only checks retained atomic core proof, no callbacks.
@property(nonatomic,readonly,copy) BOOL (^liveAssProof)(void);
#endif
@end''')
s=edit(s,' renderer:(id)renderer layer:(id)layer controller:(id)controller;\n// Main-only host claim',''' renderer:(id)renderer layer:(id)layer controller:(id)controller
#if ORVEX_LIVE_ASS_PUBLICATION
 liveAssProof:(BOOL (^)(void))proof
#endif
 ;
// Main-only host claim''')
after[n]=s
n=p+'owned-publication/OrvexOwnedComposition.mm'
s=load(n,repo)
s=s.replace(' epoch:(OrvexOwnedCompositionEpoch *)epoch',''' epoch:(OrvexOwnedCompositionEpoch *)epoch
#if ORVEX_LIVE_ASS_PUBLICATION
 liveAssProof:(BOOL (^)(void))proof
#endif
''')
s=edit(s,'  _generation=epoch.generation;_epochID=epoch.epochID;}','''  _generation=epoch.generation;_epochID=epoch.epochID;
#if ORVEX_LIVE_ASS_PUBLICATION
  _liveAssProof=[proof copy];
#endif
 }
''')
s=edit(s,' renderer:(id)renderer layer:(id)layer controller:(id)controller {\n @synchronized(self) {',''' renderer:(id)renderer layer:(id)layer controller:(id)controller
#if ORVEX_LIVE_ASS_PUBLICATION
 liveAssProof:(BOOL (^)(void))proof
#endif
 {
 @synchronized(self) {''')
s=edit(s,'  if(valid&&_hasPTS)','''#if ORVEX_LIVE_ASS_PUBLICATION
  valid=valid&&has&&count&&proof&&proof();
#endif
  if(valid&&_hasPTS)''')
s=edit(s,'epoch:self];','''epoch:self
#if ORVEX_LIVE_ASS_PUBLICATION
      liveAssProof:proof
#endif
  ];''')
after[n]=s
n=p+'publisher/OrvexComposedPublisher.h'
s=load(n,repo)
s=edit(s,'regionCount:(NSUInteger)count;','''regionCount:(NSUInteger)count
#if ORVEX_LIVE_ASS_PUBLICATION
 liveAssProof:(BOOL (^)(void))proof
#endif
 ;''')
after[n]=s
n=p+'publisher/OrvexComposedPublisher.mm'
s=load(n,repo)
s=edit(s,'regionCount:(NSUInteger)count {','''regionCount:(NSUInteger)count
#if ORVEX_LIVE_ASS_PUBLICATION
 liveAssProof:(BOOL (^)(void))proof
#endif
 {''')
s=edit(s,' controller:binding.controller];\n if(!accepted)', ''' controller:binding.controller
#if ORVEX_LIVE_ASS_PUBLICATION
  liveAssProof:proof
#endif
 ];
 if(!accepted)''')
s=edit(s,' @synchronized(self){\n  // Commit linearizes here.', ''' BOOL proofRejected=NO;
 @synchronized(self){
  // Commit linearizes here.''')
s=edit(s,'  _committing=YES;\n }\n @try {','''#if ORVEX_LIVE_ASS_PUBLICATION
  BOOL (^proof)(void)=tuple.liveAssProof;
  proofRejected=!proof||!proof();
#endif
  if(!proofRejected)_committing=YES;
 }
 if(proofRejected){
  [mailbox completeTuple:tuple epochID:mailbox.epochID];
  [self revoke];
  return;
 }
 @try {''')
s=edit(s,'  [layer enqueueSampleBuffer:tuple.sample];','''#if ORVEX_LIVE_ASS_PUBLICATION
  // Also recheck immediately before the externally visible enqueue.
  if(self.revoked || binding.controller.contentSource.sampleBufferDisplayLayer!=layer ||
     !tuple.liveAssProof()){[self revoke];return;}
#endif
  [layer enqueueSampleBuffer:tuple.sample];''')
after[n]=s
n='modules/video_output/apple/VLCSampleBufferDisplay.m'
s=load(n,renderer)
anchor='#import "OrvexComposedPublisher.h"'
s=edit(s,anchor,anchor+'''
#if ORVEX_LIVE_ASS_PUBLICATION
#if !ORVEX_ASS_SPU_PROVENANCE
#error Live ASS publication requires the matching gated core
#endif
#include "misc/subpicture.h"
@interface OrvexAssProofBox : NSObject {
@public
    struct orvex_ass_lease *lease;
    struct orvex_ass_owner expected;
}
@end
@implementation OrvexAssProofBox
- (void)dealloc { orvex_AssLeaseRelease(lease); }
@end
static BOOL (^OrvexCaptureLiveAssProof(const vlc_render_subpicture *render,
                                     struct orvex_ass_owner expected))(void) {
    OrvexAssProofBox *box=[OrvexAssProofBox new];
    if (!box) return nil;
    box->expected=expected;
    box->lease=orvex_AssProofHold(render, expected);
    if (!box->lease) return nil;
    return ^BOOL { return orvex_AssProofMatches(box->lease, box->expected); };
}
#endif''')
s=edit(s,'    NSDictionary *_orvexCompositionContext;', '''    NSDictionary *_orvexCompositionContext;
#if ORVEX_LIVE_ASS_PUBLICATION
    struct orvex_ass_owner _orvexExpectedAss;
#endif''')
s=edit(s,'''            _orvexCompositionContext=@{@"session":[context[@"session"] copy],@"generation":@([context[@"generation"] unsignedIntegerValue])};''','''        {
#if ORVEX_LIVE_ASS_PUBLICATION
            NSNumber *decoder=[context[@"expectedAssDecoder"] isKindOfClass:NSNumber.class] ? context[@"expectedAssDecoder"] : nil;
            NSNumber *epoch=[context[@"expectedAssEpoch"] isKindOfClass:NSNumber.class] ? context[@"expectedAssEpoch"] : nil;
            if(decoder && epoch && [decoder compare:@0]==NSOrderedDescending && [epoch compare:@0]==NSOrderedDescending){
                _orvexExpectedAss=(struct orvex_ass_owner){decoder.unsignedLongLongValue,epoch.unsignedLongLongValue};
                _orvexCompositionContext=@{@"session":[context[@"session"] copy],@"generation":@([context[@"generation"] unsignedIntegerValue])};
            }
#else
            _orvexCompositionContext=@{@"session":[context[@"session"] copy],@"generation":@([context[@"generation"] unsignedIntegerValue])};
#endif
        }''')
s=edit(s,'''                renderer:sys layer:sys.displayLayer controller:sys.formalController];''','''                renderer:sys layer:sys.displayLayer controller:sys.formalController
#if ORVEX_LIVE_ASS_PUBLICATION
                liveAssProof:nil /* non-publishing shadow is not evidence */
#endif
            ];''')
s=edit(s,'''                CMSampleTimingInfo composedTiming={};
                if(candidate''','''                CMSampleTimingInfo composedTiming={};
#if ORVEX_LIVE_ASS_PUBLICATION
                BOOL (^liveProof)(void)=OrvexCaptureLiveAssProof(fixtureSpu,sys->_orvexExpectedAss);
                if(!liveProof) [framePublisher revoke];
                else
#endif
                if(candidate''')
s=edit(s,'''                    composedSubmitted=[framePublisher submitSample:candidate originalTiming:composedTiming
                        pictureTick:pic->date hasSubpicture:fixtureSpu!=NULL
                        spuOrder:fixtureSpu?fixtureSpu->i_order:0 regionCount:fixtureSpu?fixtureSpu->regions.size:0];''','''                    composedSubmitted=[framePublisher submitSample:candidate originalTiming:composedTiming
                        pictureTick:pic->date hasSubpicture:fixtureSpu!=NULL
                        spuOrder:fixtureSpu?fixtureSpu->i_order:0 regionCount:fixtureSpu?fixtureSpu->regions.size:0
#if ORVEX_LIVE_ASS_PUBLICATION
                        liveAssProof:liveProof
#endif
                    ];''')
after[n]=s
def sha(s):return hashlib.sha256(s.encode()).hexdigest()
patch=''.join(''.join(unified_diff(before[n].splitlines(True),s.splitlines(True),'a/'+n,'b/'+n,n=0)) for n,s in after.items())
(dest/'0022-retained-ass-publication.patch').write_text(patch)
(dest/'publication-manifest.json').write_text(json.dumps(dict(baseSHA256={n:sha(s) for n,s in before.items()},
    patchedSHA256={n:sha(s) for n,s in after.items()},patchSHA256=sha(patch)),indent=2)+'\n')
