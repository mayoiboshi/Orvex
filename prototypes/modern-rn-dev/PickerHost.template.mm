#import <Foundation/Foundation.h>
@interface UIDocumentPickerViewController:NSObject @end
@implementation UIDocumentPickerViewController @end
@interface OrvexModernSession:NSObject
@property int retires;
- (void)retire;
@end
@implementation OrvexModernSession
- (void)retire {self.retires++;}
@end
static const int VLCMediaPlaybackSlaveTypeSubtitle=0;
@interface FakePlayer:NSObject
@property(strong) id media;
@property int adds;
- (int)addPlaybackSlave:(NSURL *)url type:(int)type enforce:(BOOL)enforce;
@end
@implementation FakePlayer
- (int)addPlaybackSlave:(NSURL *)url type:(int)type enforce:(BOOL)enforce {self.adds++;return 0;}
@end
@interface FakeURL:NSObject
@property int starts,stops;
@property BOOL isFileURL;
@property(copy) NSString *pathExtension;
- (BOOL)startAccessingSecurityScopedResource;
- (void)stopAccessingSecurityScopedResource;
@end
@implementation FakeURL
- (BOOL)startAccessingSecurityScopedResource {self.starts++;return YES;}
- (void)stopAccessingSecurityScopedResource {self.stops++;}
@end
@interface Probe:NSObject {
@public
 UIDocumentPickerViewController *_activePicker;
 __weak OrvexModernSession *_pickerOwner;
 OrvexModernSession *_owner;
 FakePlayer *_player;
 BOOL _pickingSubtitle,_closed,_switching,_pendingScope,_sampleEligible,_pendingSample,_pickingNoSubs,_pendingNoSubs,_stockMode;
 id _pip;
 NSURL *_pendingURL;
 NSMutableArray *_subtitleScopes;
 int events,opens;
}
- (void)emit:(NSString *)type error:(NSString *)error;
- (void)openPending;
@end
@implementation Probe
- (void)emit:(NSString *)type error:(NSString *)error {events++;}
- (void)openPending {opens++;}
// PICKER
@end
static int checks;
static void check(BOOL ok){checks++;if(!ok)abort();}
int main(){@autoreleasepool{
 Probe *p=[Probe new];UIDocumentPickerViewController *picker=[UIDocumentPickerViewController new];
 FakeURL *u=[FakeURL new];u.isFileURL=YES;u.pathExtension=@"ass";NSArray *urls=@[(NSURL *)u];
 OrvexModernSession *owner=[OrvexModernSession new];p->_owner=owner;p->_pickerOwner=owner;p->_activePicker=picker;p->_pickingSubtitle=YES;
 p->_player=[FakePlayer new];p->_player.media=[NSObject new];p->_subtitleScopes=[NSMutableArray new];
 [p documentPicker:[UIDocumentPickerViewController new] didPickDocumentsAtURLs:urls];check(u.starts==0 && p->_activePicker==picker);
 p->_owner=nil;p->_pickerOwner=nil;
 [p documentPicker:picker didPickDocumentsAtURLs:urls];check(u.starts==0 && p->events==0 && p->_activePicker==nil);
 p->_owner=owner;p->_pickerOwner=owner;p->_activePicker=picker;p->_pickingSubtitle=YES;p->_player.media=nil;
 [p documentPicker:picker didPickDocumentsAtURLs:urls];check(u.starts==0 && p->_player.adds==0);
 p->_player.media=[NSObject new];p->_owner=[OrvexModernSession new];p->_pickerOwner=owner;p->_activePicker=picker;p->_pickingSubtitle=YES;
 [p documentPicker:picker didPickDocumentsAtURLs:urls];check(u.starts==0);
 p->_owner=owner;p->_pickerOwner=owner;p->_activePicker=picker;p->_pickingSubtitle=YES;
 [p documentPicker:picker didPickDocumentsAtURLs:urls];check(u.starts==1 && u.stops==0 && p->_player.adds==1 && p->_subtitleScopes.count==1);
 p->_pickerOwner=owner;p->_activePicker=picker;p->_pickingSubtitle=YES;u.pathExtension=@"exe";
 [p documentPicker:picker didPickDocumentsAtURLs:urls];check(u.starts==2 && u.stops==1 && p->_player.adds==1);
 p->_activePicker=picker;p->_closed=YES;
 [p documentPicker:picker didPickDocumentsAtURLs:urls];check(u.starts==2);
 p->_closed=NO;p->_activePicker=picker;p->_pickingSubtitle=NO;u.isFileURL=NO;
 [p documentPicker:picker didPickDocumentsAtURLs:urls];check(u.starts==2);
 u.isFileURL=YES;p->_activePicker=picker;p->_pickingSubtitle=YES;p->_pickerOwner=owner;p->_stockMode=YES;
 [p documentPicker:picker didPickDocumentsAtURLs:urls];check(u.starts==2 && p->_player.adds==1);
 p->_activePicker=picker;p->_pickingSubtitle=NO;p->_pickingNoSubs=YES;
 [p documentPicker:picker didPickDocumentsAtURLs:urls];check(u.starts==3 && p->_pendingNoSubs && !p->_pickingNoSubs && owner.retires==1);
 NSLog(@"PASS %d actual picker callback scope/session/identity host assertions",checks);
}}
