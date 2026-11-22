import React, {useState} from 'react';
import {AppRegistry, View, Text, Pressable} from 'react-native';
import Player from '../../specs/OrvexVLCPlayerNativeComponent';
function App(){
 const [session]=useState(()=>`ass-proof-${Date.now()}-${Math.random()}`);
 const [event,setEvent]=useState({generation:'0'}),[command,setCommand]=useState('');
 let tracks={};try{tracks=JSON.parse(event.tracksJson||'{}')}catch{}
 const send=type=>setCommand(JSON.stringify({sessionId:session,generation:Number(event.generation||0),type,requestId:String(Date.now())}));
 const button=(label,type)=><Pressable onPress={()=>send(type)} style={{padding:14,margin:8,backgroundColor:'#24405a',borderRadius:8}}><Text style={{color:'white'}}>{label}</Text></Pressable>;
 const pip=tracks.pictureInPicture||{};
 const observed=tracks.assObservation||{};
 const stage=tracks.assWitnessStage||0;
 const failure=tracks.assFirstFailure;
 const traceTrack=tracks.assTraceTrack, traceEngine=tracks.assTraceEngine;
 const traceWindow=(label,w)=>w?`${label} 包 ${w.packet}/${w.parsed} · 交付 ${w.queue}/失败 ${w.allocFail}
 图 ${w.assEmpty}/${w.assNonempty}(峰 ${w.assImageMax})@ ${w.firstAssTick} · 入画 ${w.prepareNull}/${w.prepareEmpty}/${w.prepareNonempty}@ ${w.firstPrepareTick}`:'';
 const hex=n=>(Number(n)>>>0).toString(16);
 const result=observed.available?'系统小窗入口曾就绪':
  stage>0?'已提交字幕帧，未观察到系统小窗入口就绪':
  observed.trackRevoked?'字幕轨验证未通过或已撤销':
  observed.witnessRevoked?'字幕帧验证已撤销，未开启小窗':
  observed.trackACK?(observed.renderer?'已验证字幕轨，未提交合格字幕帧':'已验证字幕轨，未建立字幕渲染'):
  observed.renderer?'已建立字幕渲染，未收到字幕轨确认':'尚未观察到字幕轨确认或字幕渲染';
 return <View style={{flex:1,paddingTop:60,backgroundColor:'#10151b'}}>
  <Text style={{color:'white',padding:12}}>Orvex ASS Dev{tracks.assBuild? ` · Build ${tracks.assBuild}`: ''} · 固定单轨开发验证</Text>
  <Player style={{width:320,height:180,alignSelf:'center'}} sessionId={session} controlCommand={command} onPlaybackEvent={e=>setEvent(e.nativeEvent)}/>
  <Text style={{color:'white',padding:12}}>{event.type||'等待'} · {Math.round((event.positionMs||0)/1000)}秒 · 阶段 {stage} {event.error||''}</Text>
  {tracks.assFixtureProof&&<Text style={{color:'white',paddingHorizontal:12}}>{result}</Text>}
  {failure&&<Text selectable style={{color:'white',paddingHorizontal:12}}>诊断 ASS-{failure.reason}/{failure.status}{failure.tick!==undefined ? ` · 帧 ${failure.tick} · ${failure.w}×${failure.h}/${failure.pw}×${failure.ph} · ${hex(failure.format)}:${hex(failure.pic)}:${hex(failure.src)}:${hex(failure.out)} · 区域 ${failure.regions}/${failure.forced} · 附件 ${hex(failure.att)}/${hex(failure.desc)} · OS ${failure.os}` : ''}</Text>}
  {traceTrack&&<Text selectable style={{color:'#e2edff',paddingHorizontal:12,paddingVertical:4,fontSize:12}}>
   {`轨道 总数 ${traceTrack.listed} · 匹配 ${traceTrack.matching} · 选中 ${traceTrack.selected} · 确认 ${+traceTrack.ack}/${+traceTrack.verifiedACK}`}
   {'\n'}{traceEngine?`ASS 启动 ${traceEngine.attempt}/成功 ${traceEngine.opened}/失败 ${traceEngine.openFailures}`:'ASS 路径诊断未连接'}
   {traceEngine&&`\n${traceWindow('A',traceEngine.a)}\n${traceWindow('B',traceEngine.b)}`}
  </Text>}
  {button('播放内置 ASS 样本','assFixture')}
  {(pip.available||['starting','active','stopping'].includes(pip.phase))&&button(pip.phase==='idle'?'进入系统 PiP':`PiP ${pip.phase} · 请求退出`,'pip')}
  <Text style={{color:'white',padding:12}}>仅固定样本，无文件选择、换轨或跳转。A 1–4秒，空档 4–7秒，B 7–11秒。阶段仅表示已提交的样本，不代表小窗已开启。播放结束后保留本次结果。</Text>
 </View>;
}
AppRegistry.registerComponent('OrvexModernDev',()=>App);
