import React, {useState} from 'react';
import {AppRegistry, View, Text, Pressable, ScrollView} from 'react-native';
import Player from '../../specs/OrvexVLCPlayerNativeComponent';
function App(){
 const [session]=useState(()=>`modern-${Date.now()}-${Math.random()}`);
 const [event,setEvent]=useState({generation:'0',name:'未选择文件'}),[command,setCommand]=useState('');
 let tracks={audio:[],subtitles:[]};try{tracks=JSON.parse(event.tracksJson||'{}')}catch{}
 const send=(type,value)=>setCommand(JSON.stringify({sessionId:session,generation:Number(event.generation||0),type,value,requestId:String(Date.now())}));
 const button=(label,type,value)=><Pressable key={`${type}:${value}:${label}`} onPress={()=>send(type,value)} style={{padding:12,backgroundColor:'#24405a',margin:4,borderRadius:8}}><Text style={{color:'white'}}>{label}</Text></Pressable>;
 return <View style={{flex:1,paddingTop:60,backgroundColor:'#10151b'}}>
 <Text style={{color:'white',padding:12}}>现代 RN 开发验证 · PiP 实验：合成样本 / 显式本地无字幕验证</Text>
 <Player style={{height:260}} sessionId={session} controlCommand={command} onPlaybackEvent={e=>setEvent(e.nativeEvent)}/>
 <Text style={{color:'white',padding:12}}>{event.name} · {event.type} · {Math.round((event.positionMs||0)/1000)}秒 {event.error||''}</Text>
 <View style={{flexDirection:'row',flexWrap:'wrap'}}>{button('合成样本','sample')}{button('内嵌 ASS 固定样本（开发）','assFixture')}{button('选择视频（仅内联）','pickSource')}{button('本地无字幕 PiP 验证','pickSourceNoSubs')}{button('播放','play')}{button('暂停','pause')}{!tracks.stockNoSubtitleValidation && !tracks.assFixtureProof && button('外挂字幕','pickSubtitle')}</View>
 {(tracks.pictureInPicture?.available || ['starting','active','stopping'].includes(tracks.pictureInPicture?.phase)) ? button(tracks.pictureInPicture?.phase==='idle'?(tracks.assFixtureProof?'系统PiP（ASS固定样本）':tracks.stockNoSubtitleValidation?'系统PiP（仅视频实验）':'系统PiP（样本）'):`PiP ${tracks.pictureInPicture?.phase} · 退出`,'pip') : null}
 {tracks.stockNoSubtitleValidation && <Text style={{color:'white',padding:12}}>仅验证视频，字幕操作已禁用。格式不支持或资格撤销时仅请求退出 PiP，内联播放继续；不代表字幕验证通过。</Text>}
 {tracks.assFixtureProof && <Text style={{color:'white',padding:12}}>固定 ASS 单轨：阶段 {tracks.assWitnessStage||0}。轨道/外挂/跳转禁用；阶段仅为已提交像素证据，仍需目测系统 PiP 字幕。</Text>}
 <ScrollView>{(tracks.audio||[]).map(t=>button(`${t.selected?'✓ ':''}音轨 ${t.name||t.id}`,'audio',t.id))}{!tracks.stockNoSubtitleValidation && !tracks.assFixtureProof && button('关闭字幕','subtitle',-1)}{(!tracks.stockNoSubtitleValidation && !tracks.assFixtureProof ? (tracks.subtitles||[]) : []).map(t=>button(`${t.selected?'✓ ':''}字幕 ${t.name||t.id}`,'subtitle',t.id))}</ScrollView>
 </View>;
}
AppRegistry.registerComponent('OrvexModernDev',()=>App);
