#!/usr/bin/env python3
"""Local authored fixture only. Never imports media or modifies an app package."""
import hashlib,json,pathlib,subprocess,sys
if len(sys.argv)!=2: raise SystemExit('Usage: generate-local.py NEW_OUTPUT_DIRECTORY (local-only, never an app bundle)')
out=pathlib.Path(sys.argv[1]).resolve()
if out.exists(): raise SystemExit('Output already exists; refusing to overwrite frozen fixture')
out.mkdir()
def run(args):
 p=subprocess.run(args,cwd=out,stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True)
 return p.stdout
ass='''[Script Info]
Title: ORVEX LOCAL QA SINGLE ASS 01
ScriptType: v4.00+
PlayResX: 512
PlayResY: 288
ScaledBorderAndShadow: yes
WrapStyle: 2
[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,Helvetica,22,&H00FFFFFF,&H000000FF,&H00000000,&H80000000,0,0,0,0,100,100,0,0,1,1,0,7,0,0,0,1
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:01.00,0:00:04.00,Default,,0,0,0,,{\\an7\\pos(28,196)}ORVEX ASS A 01
Dialogue: 1,0:00:01.00,0:00:04.00,Default,,0,0,0,,{\\an7\\pos(32,232)\\bord0\\shad0\\c&H00FFFF&\\p1}m 0 0 l 84 0 84 12 20 12 20 36 0 36
Dialogue: 0,0:00:07.00,0:00:11.00,Default,,0,0,0,,{\\an7\\pos(264,32)}ORVEX ASS B 02
Dialogue: 1,0:00:07.00,0:00:11.00,Default,,0,0,0,,{\\an7\\pos(392,76)\\bord0\\shad0\\c&HFF00FF&\\p1}m 0 0 l 52 0 52 40 36 40 36 14 0 14
'''
(out/'single.ass').write_text(ass)
base=['ffmpeg','-hide_banner','-nostdin','-v','error','-y']
run(base+['-f','lavfi','-i','color=c=0x183044:s=512x288:r=20:d=12','-f','lavfi','-i','sine=frequency=440:sample_rate=48000:duration=12','-vf','drawbox=x=16:y=16:w=112:h=32:color=0x204860:t=fill,setsar=1','-af','volume=0.02','-map','0:v:0','-map','1:a:0','-c:v','libx264','-threads','1','-preset','medium','-crf','18','-pix_fmt','yuv420p','-color_range','tv','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-x264-params','keyint=20:min-keyint=20:scenecut=0:bframes=0:colorprim=bt709:transfer=bt709:colormatrix=bt709:range=tv','-c:a','aac','-b:a','64k','-ac','1','-map_metadata','-1','-fflags','+bitexact','-flags:v','+bitexact','-flags:a','+bitexact','video-audio.mp4'])
run(base+['-i','video-audio.mp4','-i','single.ass','-map','0:v:0','-map','0:a:0','-map','1:0','-c','copy','-metadata:s:s:0','title=ORVEX AUTHORED ASS ONLY','-metadata:s:s:0','language=eng','-disposition:s:0','0','-map_metadata','-1','-fflags','+bitexact','single-ass-qa.mkv'])
probe=json.loads(run(['ffprobe','-v','error','-show_streams','-show_format','-of','json','single-ass-qa.mkv']))
s=probe['streams'];assert len(s)==3
v=next(x for x in s if x['codec_type']=='video');a=next(x for x in s if x['codec_type']=='audio');sub=next(x for x in s if x['codec_type']=='subtitle')
assert v['codec_name']=='h264' and (v['width'],v['height'])==(512,288) and v['pix_fmt']=='yuv420p'
assert v['sample_aspect_ratio']=='1:1' and v['r_frame_rate']=='20/1' and v['color_range']=='tv'
assert all(v[k]=='bt709' for k in ['color_space','color_transfer','color_primaries'])
assert sub['codec_name']=='ass' and a['sample_rate']=='48000' and a['channels']==1
raw=run(base+['-i','single-ass-qa.mkv','-map','0:v:0','-an','-sn','-pix_fmt','nv12','-f','rawvideo','-'])
assert len(raw)==240*512*288*3//2
(out/'ffprobe.json').write_text(json.dumps(probe,indent=2)+'\n')
packets=json.loads(run(['ffprobe','-v','error','-select_streams','s:0','-show_packets','-show_data','-of','json','single-ass-qa.mkv']))['packets']
assert len(packets)==4
# Prove exact actual muxed subtitle times; do not infer from authored text.
expected=[(1.0,3),(1.0,3),(7.0,4),(7.0,4)]
for p,(start,dur) in zip(packets,expected):
 assert abs(float(p['pts_time'])-start)<0.0001 and abs(float(p['duration_time'])-dur)<0.0001
(out/'subtitle-packets.json').write_text(json.dumps(packets,indent=2)+'\n')
# No libass burn-in: the encoded base frame must be constant through both cues.
frame=512*288*3//2
assert raw[:frame]==raw[40*frame:41*frame]==raw[160*frame:161*frame]
manifest={'authored':True,'localOnly':True,'frames':240,'encodedPixelFormat':'8-bit yuv420p limited BT709','decodedFFmpegPixelFormat':'NV12 (not a VLC/AVKit CVPixelBuffer claim)','subtitleStreamIndex':sub['index'],'subtitlePackets':4,'actualCueWindowsSeconds':[[1.0,4.0],[7.0,11.0]],'gapSeconds':[4.0,7.0],'tone':'440Hz, sine source amplitude 1/8 times 0.02, mono AAC','files':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in out.iterdir() if p.is_file()},'tools':{x:run([x,'-version']).decode().splitlines()[0] for x in ['ffmpeg','ffprobe']},'notProven':['actual VLC track ID','Apple CVPixelBuffer 420v','ASS render and PiP witness','device behavior']}
(out/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print(json.dumps(manifest,indent=2))
