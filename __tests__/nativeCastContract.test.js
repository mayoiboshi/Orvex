const fs = require('fs');
const path = require('path');

const repoRoot = path.resolve(__dirname, '..');

function readRepoFile(relativePath) {
  return fs.readFileSync(path.join(repoRoot, relativePath), 'utf8');
}

describe('Native DLNA casting architecture & protocol contract', () => {
  it('declares NSLocalNetworkUsageDescription in Info.plist without requiring multicast entitlement', () => {
    const plist = readRepoFile('ios/OrvexRN/Info.plist');
    expect(plist).toContain('<key>NSLocalNetworkUsageDescription</key>');
    expect(plist).not.toContain('com.apple.developer.networking.multicast');
  });

  it('keeps zero @implementation blocks inside Cast headers and registers all .mm files in Xcode project', () => {
    const castDir = path.join(repoRoot, 'ios/OrvexRN/Cast');
    const headers = fs.readdirSync(castDir).filter(file => file.endsWith('.h'));
    expect(headers.length).toBeGreaterThanOrEqual(5);
    for (const h of headers) {
      const content = fs.readFileSync(path.join(castDir, h), 'utf8');
      expect(content).not.toContain('@implementation');
    }

    const pbxproj = readRepoFile('ios/OrvexRN.xcodeproj/project.pbxproj');
    for (const src of [
      'OrvexCastTypes.mm',
      'OrvexLocalMediaServer.mm',
      'OrvexDLNAClient.mm',
      'OrvexDLNADiscovery.mm',
      'OrvexDLNACastManager.mm',
      'OrvexDLNACastBridge.mm',
      'RCTOrvexVLCPlayer+Cast.mm',
    ]) {
      expect(pbxproj).toContain(`${src} in Sources`);
    }
  });

  it('enforces HTTP 206 Partial Content, 416 handling, token isolation, and traversal protection in OrvexLocalMediaServer', () => {
    const server = readRepoFile('ios/OrvexRN/Cast/OrvexLocalMediaServer.mm');
    expect(server).toContain('HTTP/1.1 206 Partial Content');
    expect(server).toContain('Range Not Satisfiable');
    expect(server).toContain('containsString:@".."');
    expect(server).toContain('generateRandomHexToken');
    expect(server).toContain('SecRandomCopyBytes');
    expect(server).toContain('subtitle.srt');
    expect(server).toContain('CaptionInfo.sec:');
    expect(server).toContain('OrvexConvertSubtitleTextToSRT');
  });

  it('uses unicast discovery without sending to SSDP multicast 239.255.255.250 by default and reserves multicast hook', () => {
    const discovery = readRepoFile('ios/OrvexRN/Cast/OrvexDLNADiscovery.mm');
    expect(discovery).toContain('OrvexDLNAUnicastDiscovery');
    expect(discovery).toContain('OrvexDLNAMulticastDiscovery');
    expect(discovery).toContain('probeManualHost:');
    expect(discovery).not.toContain('239.255.255.250');
  });

  it('implements XML-escaped DIDL-Lite, subtitle extension headers, SOAP actions, and REL_TIME in OrvexDLNAClient', () => {
    const client = readRepoFile('ios/OrvexRN/Cast/OrvexDLNAClient.mm');
    const types = readRepoFile('ios/OrvexRN/Cast/OrvexCastTypes.mm');
    expect(types).toContain('DIDL-Lite');
    expect(types).toContain('sec:CaptionInfo');
    expect(types).toContain('sec:CaptionInfoEx');
    expect(types).toContain('pv:subtitleFileUri');
    expect(types).toContain('OrvexConvertSubtitleTextToSRT');
    expect(types).toContain('OrvexEscapeXML');
    expect(client).toContain('SetAVTransportURI');
    expect(client).toContain('GetPositionInfo');
    expect(client).toContain('GetTransportInfo');
    expect(client).toContain('<Unit>REL_TIME</Unit>');
    expect(client).toContain('RenderingControl:1');
    expect(client).toContain('dispatch_get_main_queue()');
  });

  it('retains and releases independent security-scoped leases in OrvexDLNACastManager and coordinates with Danmaku and PiP', () => {
    const manager = readRepoFile('ios/OrvexRN/Cast/OrvexDLNACastManager.mm');
    const danmakuPlayer = readRepoFile('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Danmaku.mm');
    const controls = readRepoFile('ios/OrvexRN/Player/RCTOrvexVLCPlayer+ControlsAndPresentation.mm');
    const castPlayer = readRepoFile('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Cast.mm');
    const subtitlesPlayer = readRepoFile('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Subtitles.mm');
    expect(manager).toContain('cleanupActiveMediaSessionResources');
    expect(manager).toContain('_mediaScope = nil');
    expect(manager).toContain('onRemoteNaturalEnd');
    expect(danmakuPlayer).toContain('!_castActive');
    expect(controls).toContain('!_castActive');
    expect(castPlayer).toContain('refreshActiveCastSubtitleIfNeeded');
    expect(castPlayer).toContain('_subtitleTrackFiles');
    expect(subtitlesPlayer).toContain('initForOpeningContentTypes:contentTypes asCopy:YES');
    expect(subtitlesPlayer).toContain('presentationControllerDidDismiss:');
  });

  it('prevents dealloc resurrection, enforces connection/timeout bounds, validates controlURL host, and guards cast completion session', () => {
    const server = readRepoFile('ios/OrvexRN/Cast/OrvexLocalMediaServer.mm');
    const discovery = readRepoFile('ios/OrvexRN/Cast/OrvexDLNADiscovery.mm');
    const client = readRepoFile('ios/OrvexRN/Cast/OrvexDLNAClient.mm');
    const castPlayer = readRepoFile('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Cast.mm');
    const serverDealloc = server.slice(server.indexOf('- (void)dealloc'), server.indexOf('+ (nullable NSString *)activeLANIPv4Address'));
    expect(serverDealloc).not.toContain('[self stop]');
    expect(server).toContain('kOrvexMaxLocalMediaConnections');
    expect(server).toContain('kOrvexHeaderReadTimeoutSec');
    const discoveryDealloc = discovery.slice(discovery.indexOf('- (void)dealloc'), discovery.indexOf('+ (nullable NSString *)extractLocationHeaderFromSSDPResponse:'));
    expect(discoveryDealloc).not.toContain('[self stopDiscovery]');
    expect(client).toContain('[resolvedHost isEqualToString:baseHost]');
    const startCastingSlice = castPlayer.slice(castPlayer.indexOf('expectedGeneration = _viewGeneration'), castPlayer.indexOf('pushResolvedEpisodeWhileCastingWithURL:'));
    expect(startCastingSlice).toContain('owner->_viewGeneration != expectedGeneration');
    expect(startCastingSlice).toContain('[expectedSession isEqualToString:owner->_sessionId]');
  });

  it('preserves remote cast progress on device switch/exit, restores seekable/unseekable local position, and detects TV timeout & zeroed EOF', () => {
    const manager = readRepoFile('ios/OrvexRN/Cast/OrvexDLNACastManager.mm');
    const castPlayer = readRepoFile('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Cast.mm');
    const player = readRepoFile('ios/OrvexRN/Player/RCTOrvexVLCPlayer.mm');
    const enhancements = readRepoFile('ios/OrvexRN/Player/RCTOrvexVLCPlayer+Enhancements.mm');
    const pip = readRepoFile('ios/OrvexRN/OrvexNativePiPDrawable.mm');

    expect(castPlayer).toContain('if (_castActive) {\n    NSInteger remoteMs =');
    expect(player).toContain('if (_castActive) {\n    position = MAX(0, _castLastRemotePositionMs);');
    expect(castPlayer).toContain('_startPositionMs = (int)resumeMs;\n      _startPositionApplied = NO;');
    expect(manager).toContain('_consecutivePollFailures >= 4');
    expect(manager).toContain('isZeroEOFDrop');
    expect(manager).toContain('effectivePos >= trOwner->_durationSec - 15.0');
    expect(castPlayer).toContain('pipDrawable.castActive = YES;');
    expect(pip).toContain('if (_castActive) return;');
    expect(enhancements).toContain('[owner skipBy:(NSInteger)seconds * 1000]');
    expect(player).toContain('_preservingSleepTimerForOpen = YES;');
    expect(enhancements).toContain('tickSleepTimerCountdown');
  });
});
