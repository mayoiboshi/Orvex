import React, {useRef, useState} from 'react';
import {AppRegistry, Pressable, SafeAreaView, Text, useWindowDimensions, View} from 'react-native';
import Player from '../../specs/OrvexVLCPlayerNativeComponent';

function App() {
  const {width, height} = useWindowDimensions();
  const [session] = useState(() => `local-${Date.now()}-${Math.random()}`);
  const [event, setEvent] = useState({type: 'idle', generation: '0'});
  const [command, setCommand] = useState('');
  const sequence = useRef(0);
  const latest = useRef(0);
  const landscape = width > height;
  // VLC's display placement uses integral physical pixels. An integer 16:9
  // point viewport keeps exact aspect on 1x, 2x and 3x backing scales as well.
  const units = Math.max(1, Math.floor(Math.min(width - 48, (height - 148) * 16 / 9) / 16));
  const stageWidth = units * 16;
  const stageHeight = units * 9;
  const generation = Number(event.generation);
  let tracks = {};
  try { tracks = JSON.parse(event.tracksJson || '{}'); } catch {}
  const signal = tracks?.pictureInPicture;
  const pip = signal?.schemaVersion === 1 && signal.backend === 'modern-vlckit' &&
    signal.subtitleOutput === 'none' && signal.sessionId === session &&
    Number.isSafeInteger(generation) && generation > 0 &&
    signal.generation === generation && event.mediaId === `local-${generation}`
    ? signal : null;
  const pipAction = pip?.phase === 'idle' && pip.available === true ? 'start' :
    pip?.phase === 'active' && pip.confirmedActive === true ? 'stop' : null;
  const cannotReplace = ['starting', 'active', 'stopping'].includes(pip?.phase);
  const sends = (type, value) => setCommand(JSON.stringify({
    sessionId: session, generation, type, value, requestId: String(++sequence.current),
  }));
  const applyEvent = ({nativeEvent: incoming}) => {
    const epoch = Number(incoming.generation);
    if (incoming.sessionId !== session || !Number.isSafeInteger(epoch) || epoch < latest.current) return;
    latest.current = epoch;
    setEvent(incoming);
  };
  const button = (label, action, disabled = false) => (
    <Pressable accessibilityRole="button" disabled={disabled} onPress={action}
      style={{borderRadius: 14, marginLeft: 6, paddingVertical: 8, paddingHorizontal: 12, backgroundColor: disabled ? '#29323a' : '#254c69'}}>
      <Text style={{color: disabled ? '#aeb7bf' : 'white'}}>{label}</Text>
    </Pressable>
  );
  return (
    <SafeAreaView style={{flex: 1, backgroundColor: '#10151b', justifyContent: 'center', alignItems: 'center'}}>
      <View style={{width: stageWidth}}>
        <Text accessibilityRole="header" numberOfLines={1} style={{color: 'white', fontWeight: '600', marginBottom: 6}}>
          {event.name && generation > 0 ? event.name : 'Orvex 本地画中画验证'}
        </Text>
        <View style={{minHeight: 42, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between'}}>
          {button('选本地视频', () => sends('pickSourceNoSubs'), cannotReplace)}
          {/* Second row, right-aligned; never a bottom mini-player control. */}
          {pipAction !== null && button(pipAction === 'start' ? '进入系统画中画' : '退出系统画中画',
            () => sends('pictureInPicture', pipAction))}
          {pip?.phase === 'starting' && <Text accessibilityLiveRegion="polite" style={{color: 'white'}}>正在进入画中画</Text>}
          {pip?.phase === 'stopping' && <Text accessibilityLiveRegion="polite" style={{color: 'white'}}>正在退出画中画</Text>}
        </View>
        <Player style={{width: stageWidth, height: stageHeight, backgroundColor: 'black'}}
          sessionId={session} controlCommand={command} onPlaybackEvent={applyEvent}/>
        <View style={{flexDirection: 'row', alignItems: 'center', marginTop: 4}}>
          {button(event.isPlaying ? '暂停' : '继续播放', () => sends(event.isPlaying ? 'pause' : 'play'),
            !generation || ['ended', 'error', 'stopped'].includes(event.type))}
          <Text style={{color: 'white', marginLeft: 8}}>{Math.round((event.positionMs || 0) / 1000)} 秒</Text>
        </View>
        {!landscape && <Text style={{color: '#b5c2cc', marginTop: 4}}>独立无字幕验证版。有字幕轨或不兼容时仅在页内播放，不提供系统小窗。</Text>}
        {Boolean(event.error) && <Text accessibilityLiveRegion="polite" style={{color: '#ffd0c0'}}>{event.error}</Text>}
      </View>
    </SafeAreaView>
  );
}
AppRegistry.registerComponent('OrvexModernDev', () => App);
