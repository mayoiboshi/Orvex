const fs = require('fs');
const path = require('path');
const source = fs.readFileSync(path.join(__dirname, '../ios/OrvexRN/NativeComponents.mm'), 'utf8');
const between = (start, end) => source.slice(source.indexOf(start), source.indexOf(end, source.indexOf(start)));

describe('native file reference source contracts (not device I/O proof)', () => {
  test('video request delegates to canonical registry and removes legacy video copy path', () => {
    const pick = between('- (void)pickVideo\n', '- (void)pickExternalSubtitleForRequestId:');
    expect(pick).toContain('fileReferenceRequested');
    expect(pick).not.toContain('UIDocumentPicker');
    expect(source).not.toContain('Atomic same-volume directory move publishes only a complete import');
    expect(source).not.toContain('[self emitEvent:@"imported"');
    expect(source).toContain('RCT_EXPORT_METHOD(pickFileReference:');
    expect(source).toContain('initForOpeningContentTypes:OrvexVideoPickerTypes() asCopy:NO');
  });
  test('file identities are versioned typed keys shared by fresh scans, never path fallback', () => {
    const identity = between('static NSString *OrvexCanonicalFileIdentity', 'static NSError *OrvexFileReferenceError');
    expect(identity).toContain('NSURLDocumentIdentifierKey');
    expect(identity).toContain('NSURLVolumeUUIDStringKey');
    expect(identity).toContain('NSNumber.class');
    expect(identity).toContain('v1:document:');
    expect(identity).not.toContain('locationIdentity');
    expect(source).toContain('entry[@"canonicalIdentity"]=canonicalIdentity');
  });
  test('resolution is fail-closed on stale consumer grants, missing scope, remap and known identity change', () => {
    const resolve = between('static NSURL *OrvexURLForFileGrant', 'static NSURL *OrvexURLForFolderPath');
    expect(resolve).toContain('stale && !allowRefresh');
    expect(resolve).toContain('if(!scope.accessing)');
    expect(resolve).toContain('OrvexInspectFileURL(url,expectedIdentity,stale,error)');
    const inspect = between('static NSDictionary *OrvexInspectFileURL', 'static NSURL *OrvexURLForFileGrant');
    expect(inspect).toContain('NSURLIsSymbolicLinkKey');
    expect(inspect).toContain('expectedIdentity.length > 0 && ![identity isEqualToString:expectedIdentity]');
    expect(inspect).toContain('if(coordinationError) result=nil');
    expect(inspect).toContain('readURL.URLByStandardizingPath isEqual:url.URLByStandardizingPath');
    expect(inspect).not.toContain('copyItem');
  });
  test('authorized folder alternative requires known identity after file grant failure', () => {
    const resolve = between('static NSURL *OrvexURLForAuthorizedReference', '@interface OrvexFolderAccessModule');
    expect(resolve).toContain('if(!identity.length || !folderGrant.length || !folderPath.length) return nil');
    expect(resolve).toContain('OrvexInspectFileURL(folderFile,identity,NO,error)');
    expect(resolve).not.toContain('copyItem');
  });
  test('new reference resolution is asynchronous with lifecycle invalidation', () => {
    const open = between('- (void)openRelativePath:', '- (void)openResolvedURL:');
    expect(open).toContain('dispatch_get_global_queue');
    expect(open).toContain('owner->_sourceOpenRequest!=request');
    expect(open).toContain('owner->_viewGeneration!=generation');
    expect(open).not.toContain('[self releaseCurrentMedia]');
    expect(source).toContain('if(sourceChanged) _sourceOpenRequest += 1');
    const hide = between('  if (wasPlayerVisible && !_playerVisible) {', '  } else if (!wasPlayerVisible');
    expect(hide).not.toContain('_sourceOpenRequest'); // Minimize is not close/recycle.
    expect(open).not.toContain('owner->_playerVisible');
  });
  test('playback and thumbnails resolve independent scopes and keep legacy source branches', () => {
    expect(source).toContain('OrvexURLForAuthorizedReference(fileGrant,fileIdentity,folderGrant,folderPath,&folderScope,nil)');
    expect(source).toContain('OrvexURLForAuthorizedReference(fileGrant,fileIdentity,folderGrant,folderPath,&scope,&error)');
    expect(source).toContain('_folderPlaybackScope = nextFolderScope');
    const release = between('- (void)releaseCurrentMedia\n', '- (void)prepareForRecycle\n');
    // Find implementation explicitly because earlier classes also recycle.
    expect(source.indexOf('_folderPlaybackScope = nil;', source.indexOf('- (void)releaseCurrentMedia\n')))
      .toBeGreaterThan(source.indexOf('[_player stop];', source.indexOf('- (void)releaseCurrentMedia\n')));
    expect(release).toContain('_player = nil');
    expect(source).toContain('folderScope:folderScope');
  });
});
