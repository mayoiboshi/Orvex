// 播放器（保留现有 OrvexRN 布局，不做版式重排）
// - iPhone 竖屏：黑安全区 + 贴边 16:9 舞台；常驻左上返回，右上「更多(⋯)」，底部单排紧凑控条（播停/时间/进度/全屏）；
//   隐藏态保留左上返回 + 底部 2pt 细进度线；画面下紧跟当前文件信息 + 同目录/剧集搜索筛选列表（跟随系统浅深色）。
// - iPhone 横屏全屏：保留 player-reference-v2 顶部轻标题与边缘按钮、底部宽时间轴与集中传输控件、底部横向缩略图选集栏。
// - iPad 宽屏：左视频舞台 + 右侧独立滚动播放列表。

function videoFrame(S, w) {
  const line = SUB_LINES[Math.floor(S.pos / 7) % SUB_LINES.length];
  return `<div class="frame" style="background:
      radial-gradient(60% 80% at 30% 40%, hsl(${w.h} 70% 45% / .9), transparent 70%),
      radial-gradient(50% 70% at 80% 70%, hsl(${w.h2} 70% 40% / .8), transparent 70%),
      linear-gradient(120deg, hsl(${w.h} 50% 14%), hsl(${w.h2} 50% 8%))"></div>
    ${S.sub !== 'off' ? `<div class="sub-line">${line}</div>` : ''}`;
}
function scrubber(S, w) {
  const p = Math.min(100, S.pos / w.dur * 100);
  return `<span class="time">${fmt(S.pos)}</span>
    <div class="scrub" data-act="seek"><div class="tr"><i style="width:${p}%"></i><b style="left:${p}%"></b></div></div>
    <span class="time" style="text-align:right">${fmt(w.dur)}</span>`;
}
function subLabel(S) { return S.sub === 'off' ? '关闭' : SUBS.find(s => s.id === S.sub).label; }

function playerBrowserList(S, w) {
  const eps = Array.from({ length: Math.min(w.eps, 10) }, (_, i) => i + 1)
    .filter(n => !S.unwatched || n >= S.playing.ep);
  return `
    <div style="margin-bottom:14px">
      <div class="t-headline" style="line-height:22px">${w.title} · 第 ${S.playing.ep} 集</div>
      <div class="t-foot c2" style="margin-top:4px">${S.isPlaying ? '正在播放' : '已暂停'} · ${fmt(w.dur)} · 1.2 GB</div>
    </div>
    <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;margin-bottom:10px">
      <div class="t-foot c2 ellipsis">${w.folder}</div>
      <button class="chip ${S.unwatched ? 'on' : ''}" data-act="unwatched" style="height:30px;padding:0 12px;font-size:12.5px">仅未播放</button>
    </div>
    <div class="group">
      ${eps.map(n => {
        const cur = n === S.playing.ep, done = n < S.playing.ep;
        return `<button class="row" data-act="play:${w.id}:${n}" style="padding:10px 12px;${cur ? 'background:var(--accent-soft)' : ''}">
          <span style="width:92px;flex-shrink:0">${art({ ...w, h: w.h + n * 9, h2: w.h2 - n * 7 }, 'thumb', cur ? `<div class="now">${I(S.isPlaying ? 'wave' : 'pause', 's')}</div>` : '')}</span>
          <span class="rm">
            <div class="t-foot" style="font-weight:600;line-height:18px;${cur ? 'color:var(--accent)' : ''}">Stellar.Echo.S01E${String(n).padStart(2, '0')}.1080p.mkv</div>
            <div class="t-cap c2" style="margin-top:3px">${cur ? (S.isPlaying ? '正在播放' : '当前暂停') : done ? '已看完' : '未播放'} · 23:40 · 1.2 GB</div>
          </span>
        </button>`;
      }).join('')}
    </div>`;
}

function PlayerPortrait(S, w) {
  const vh = Math.round(393 * 9 / 16);
  const p = Math.min(100, S.pos / w.dur * 100);
  return `
  <div class="video ${S.ctl ? '' : 'hide-ctl'}" style="position:absolute;top:0;left:0;right:0;height:${54 + vh}px" data-act="tap-video">
    <div style="position:absolute;top:54px;left:0;right:0;bottom:0">
      ${videoFrame(S, w)}
      <!-- 常驻左上返回（不随自动隐藏消失） -->
      <button class="glass clear btn-circle" data-act="close-player" aria-label="返回" style="position:absolute;top:10px;left:12px;width:38px;height:38px;z-index:5">${I('chevL', 's')}</button>
      <!-- 展开态右上更多（打开收起/字幕/音轨/倍速/画面适配） -->
      <button class="ctl glass clear btn-circle" data-act="sheet:player-more" aria-label="更多" style="position:absolute;top:10px;right:12px;width:38px;height:38px">${I('more', 's')}</button>
      <!-- 展开态底部单排紧凑控条 -->
      <div class="ctl vbar" style="left:8px;right:8px;bottom:6px;gap:6px">
        <button class="btn-circle" data-act="toggle-play" aria-label="播放/暂停" style="width:36px;height:36px;color:#fff">${I(S.isPlaying ? 'pause' : 'play', 's')}</button>
        ${scrubber(S, w)}
        <button class="btn-circle" data-act="landscape" aria-label="全屏" style="width:36px;height:36px;color:#fff">${I('expand', 's')}</button>
      </div>
      <!-- 隐藏态底部 2pt 细进度线 -->
      ${!S.ctl ? `<div style="position:absolute;left:0;right:0;bottom:0;height:2px;background:rgba(255,255,255,.22)"><i style="display:block;height:100%;width:${p}%;background:var(--accent)"></i></div>` : ''}
    </div>
  </div>
  <div class="scroll" style="top:${54 + vh}px"><div style="padding:16px var(--page) 60px">${playerBrowserList(S, w)}</div></div>`;
}

function PlayerLandscape(S, w) {
  return `
  <div class="video ${S.ctl ? '' : 'hide-ctl'}" style="position:absolute;inset:0" data-act="tap-video">
    ${videoFrame(S, w)}
    <div class="ctl vbar" style="top:18px;left:48px;right:48px">
      <button class="glass clear btn-circle" data-act="portrait" aria-label="退出全屏">${I('chevL')}</button>
      <div style="flex:1;min-width:0;margin-left:4px"><div class="t-headline ellipsis">${w.title} · 第 ${S.playing.ep} 集</div></div>
      <div class="glass clear capsule">
        <button data-act="menu:subs" aria-label="字幕">${I('captions')}</button>
        <button data-act="menu:audio" aria-label="音轨">${I('audio')}</button>
        <button data-act="menu:speed" aria-label="倍速" style="font-weight:700;font-size:14px">${S.rate}×</button>
        <span class="div" style="background:rgba(255,255,255,.25)"></span>
        <button data-act="episodes" aria-label="选集">${I('list')}</button>
      </div>
    </div>
    <button class="ctl glass clear btn-circle" aria-label="锁定" style="position:absolute;left:48px;top:50%;transform:translateY(-50%)">${I('lock')}</button>
    <!-- 底部宽时间轴 + 集中传输控件 -->
    <div class="ctl" style="position:absolute;left:48px;right:48px;bottom:${S.side ? 132 : 18}px;transition:bottom .3s">
      <div style="display:flex;align-items:center;gap:10px;margin-bottom:8px">${scrubber(S, w)}</div>
      <div style="display:flex;align-items:center;justify-content:center;gap:22px">
        <button class="btn-circle" data-act="prev" aria-label="上一集" style="color:#fff">${I('prev')}</button>
        <button class="glass clear btn-circle" data-act="seek-10" aria-label="后退 10 秒">${I('back10')}</button>
        <button class="glass clear btn-circle m" data-act="toggle-play" aria-label="播放/暂停">${I(S.isPlaying ? 'pause' : 'play', 'l')}</button>
        <button class="glass clear btn-circle" data-act="seek+10" aria-label="前进 10 秒">${I('fwd10')}</button>
        <button class="btn-circle" data-act="next" aria-label="下一集" style="color:#fff">${I('next')}</button>
      </div>
    </div>
    <!-- 现有底部横向缩略图选集栏 -->
    ${S.side ? `<div class="glass clear" data-stop style="position:absolute;left:48px;right:48px;bottom:14px;border-radius:var(--r-l);padding:10px 14px">
      <div class="rail" style="margin:0;padding:0;gap:10px">
        ${Array.from({ length: Math.min(w.eps, 10) }, (_, i) => {
          const n = i + 1, on = n === S.playing.ep;
          return `<button class="ep press ${on ? 'on' : ''}" data-act="play:${w.id}:${n}" style="width:120px;color:#fff">
            ${art({ ...w, h: w.h + n * 9, h2: w.h2 - n * 7 }, 'thumb', on ? `<div class="now">${I('wave', 's')}</div>` : '')}
            <div class="t-cap" style="font-weight:600">第 ${n} 集</div></button>`;
        }).join('')}
      </div></div>` : ''}
  </div>`;
}

function PlayerIPad(S, w) {
  return `
  <div style="position:absolute;inset:0;display:grid;grid-template-columns:1fr 380px">
    <div style="display:flex;flex-direction:column;background:var(--bg)">
      <div class="video ${S.ctl ? '' : 'hide-ctl'}" data-act="tap-video" style="flex:1;position:relative">
        ${videoFrame(S, w)}
        <div class="ctl vbar" style="top:24px;left:24px;right:24px">
          <button class="glass clear btn-circle" data-act="minimize" aria-label="收起">${I('chevD')}</button>
          <div style="flex:1"></div>
          <div class="glass clear capsule"><button data-act="menu:subs">${I('captions')}</button><button data-act="menu:audio">${I('audio')}</button>
            <button data-act="menu:speed" style="font-weight:700;font-size:14px">${S.rate}×</button><button data-act="sheet:player-more">${I('more')}</button></div>
        </div>
        <div class="ctl" style="position:absolute;left:24px;right:24px;bottom:20px">
          <div style="display:flex;align-items:center;gap:10px;margin-bottom:8px">${scrubber(S, w)}</div>
          <div style="display:flex;align-items:center;justify-content:center;gap:20px">
            <button class="glass clear btn-circle" data-act="seek-10">${I('back10')}</button>
            <button class="glass clear btn-circle m" data-act="toggle-play">${I(S.isPlaying ? 'pause' : 'play', 'l')}</button>
            <button class="glass clear btn-circle" data-act="seek+10">${I('fwd10')}</button>
          </div>
        </div>
      </div>
    </div>
    <div class="scroll" style="position:relative;border-left:1px solid var(--separator)"><div style="padding:36px 20px 60px">${playerBrowserList(S, w)}</div></div>
  </div>`;
}

function Player(S) {
  const w = byId(S.playing.workId);
  const fullDark = S.device === 'iphone' && S.landscape;
  const body = S.device === 'ipad' ? PlayerIPad(S, w) : S.landscape ? PlayerLandscape(S, w) : PlayerPortrait(S, w);
  return `<div class="player ${fullDark ? 'theme-dark' : ''}">${body}${Overlay(S, true)}</div>`;
}

/* ---------------- 菜单与 Sheet ---------------- */
function menuItems(items) {
  return items.map(it => it === '-' ? '<div class="msep"></div>' : it.h ? `<div class="mh">${it.h}</div>` :
    `<button class="mi" data-act="${it.act || 'close'}" style="${it.danger ? 'color:var(--danger)' : ''}">
      <span class="ck">${it.on ? I('check', 's') : ''}</span>${it.icon ? I(it.icon, 's') : ''}
      <span style="flex:1;min-width:0" class="ellipsis">${it.label}</span>${it.meta ? `<span class="t-cap c3">${it.meta}</span>` : ''}</button>`).join('');
}
function menuContent(S, type) {
  switch (type) {
    case 'import': return [{ icon: 'film', label: '导入视频', act: 'toast:已打开系统文件选择器' }, { icon: 'folder', label: '添加文件夹', act: 'toast:已打开系统文件夹选择器' }];
    case 'sort': return [{ h: '排序方式' }, { label: '最近添加', on: true }, { label: '名称' }, { label: '最近播放' }, '-', { label: '降序', on: true }, { label: '升序' }];
    case 'theme': return ['system', 'light', 'dark'].map(v => ({ label: { system: '跟随系统', light: '浅色', dark: '深色' }[v], on: S.appearance === v, act: 'appearance:' + v }));
    case 'rate': case 'speed': return RATES.map(r => ({ label: r + '×', on: S.rate === r, act: 'rate:' + r }));
    case 'work': return [{ icon: 'check', label: '全部标为已看' }, { icon: 'sparkle', label: '更正资料', act: 'sheet:match' }, '-', { icon: 'trash', label: '从媒体库移除', danger: true }];
    case 'history': return [{ icon: 'trash', label: '清除全部播放记录', danger: true }];
    case 'audio': return [{ h: '音轨' }, ...AUDIO.map(a => ({ label: a.label, meta: a.meta, on: S.audio === a.id, act: 'audio:' + a.id }))];
    case 'fit': return [{ label: '完整显示', on: true }, { label: '填满画面', meta: '可能裁切' }];
    case 'subs': return [
      { label: '关闭字幕', on: S.sub === 'off', act: 'sub:off' }, { h: '内嵌' },
      ...SUBS.filter(s => s.group === '内嵌').map(s => ({ label: s.label, meta: s.meta.split(' · ')[1], on: S.sub === s.id, act: 'sub:' + s.id })),
      { h: '外挂' }, { label: SUBS[4].label, meta: '推荐', on: S.sub === 'ext', act: 'sub:ext' },
      { icon: 'folder', label: '选择外置字幕…', act: 'toast:已打开系统文件选择器' }, '-',
      { icon: 'clock', label: '字幕延迟', meta: `${S.delay > 0 ? '+' : ''}${S.delay.toFixed(1)} 秒`, act: 'sheet:delay' }];
  }
  return [];
}
function Overlay(S, inPlayer) {
  if (!S.menu && !S.sheet) return '';
  const playerMenus = ['subs', 'audio', 'speed', 'fit'];
  if (inPlayer !== (S.route === 'player')) return '';
  let html = `<div class="scrim" data-act="close"></div>`;
  if (S.menu) {
    const portraitPlayer = inPlayer && S.device === 'iphone' && !S.landscape;
    if (portraitPlayer && playerMenus.includes(S.menu)) {
      html += `<div class="glass sheet"><div class="grabber"></div>
        <div class="sheet-head"><div class="t-headline">${{ subs: '字幕', audio: '音轨', speed: '播放速度', fit: '画面适配' }[S.menu]}</div>
        <button class="glass btn-circle" data-act="close" style="width:36px;height:36px">${I('x', 's')}</button></div>
        <div class="menu" style="position:static;animation:none;padding:0;min-width:0;background:none">${menuItems(menuContent(S, S.menu))}</div></div>`;
    } else {
      const top = inPlayer ? (S.device === 'ipad' ? 80 : S.landscape ? 72 : 120) : (S.device === 'ipad' ? 80 : 110);
      const right = inPlayer && S.device === 'ipad' ? 404 : inPlayer && S.landscape ? 48 : 20;
      html += `<div class="glass menu" style="top:${top}px;right:${right}px">${menuItems(menuContent(S, S.menu))}</div>`;
    }
  }
  if (S.sheet === 'player-more') {
    html += `<div class="glass sheet"><div class="grabber"></div>
      <div class="sheet-head"><div class="t-headline">更多播放设置</div>
      <button class="glass btn-circle" data-act="close" style="width:36px;height:36px">${I('x', 's')}</button></div>
      <div class="group" style="background:var(--fill);box-shadow:none">
        <button class="row" data-act="minimize"><span class="ri">${I('chevD', 's')}</span><span class="rm"><div class="t-callout">收起为迷你播放器</div></span></button>
        <button class="row" data-act="menu:subs"><span class="ri">${I('captions', 's')}</span><span class="rm"><div class="t-callout">字幕</div></span><span class="rv t-sub">${subLabel(S)}${I('chevR', 's')}</span></button>
        <button class="row" data-act="menu:audio"><span class="ri">${I('audio', 's')}</span><span class="rm"><div class="t-callout">音轨</div></span><span class="rv t-sub">${AUDIO.find(a => a.id === S.audio).label}${I('chevR', 's')}</span></button>
        <button class="row" data-act="menu:speed"><span class="ri">${I('speed', 's')}</span><span class="rm"><div class="t-callout">播放速度</div></span><span class="rv t-sub">${S.rate}×${I('chevR', 's')}</span></button>
        <button class="row" data-act="menu:fit"><span class="ri">${I('aspect', 's')}</span><span class="rm"><div class="t-callout">画面适配</div></span><span class="rv t-sub">完整显示${I('chevR', 's')}</span></button>
      </div></div>`;
  }
  if (S.sheet === 'match') {
    const w = byId(S.workId || S.playing?.workId || 'w1');
    html += `<div class="glass sheet"><div class="grabber"></div>
      <div class="sheet-head"><div><div class="t-headline">确认 Bangumi 资料</div><div class="t-foot c2">根据文件名“${w.en}”找到 3 个候选</div></div>
      <button class="glass btn-circle" data-act="close" style="width:36px;height:36px">${I('x', 's')}</button></div>
      <div class="group" style="background:var(--fill);box-shadow:none">
        ${[[w.title, w.season + ' · ' + w.eps + ' 集', true], [w.title + ' 第二季', '2026 年 4 月 · 待播', false], [w.title + '：序章', 'OVA · 2 集', false]].map(([t, m, on], i) => `
          <button class="row" data-act="close"><span style="width:44px;flex-shrink:0">${art({ ...w, h: w.h + i * 40 }, 'poster')}</span>
          <span class="rm"><div class="t-sub" style="font-weight:600">${t}</div><div class="t-foot c2">${m}</div></span>${on ? `<span class="chip on">${I('check', 's')}当前</span>` : ''}</button>`).join('')}
      </div>
      <button class="glass tint btn-pill" data-act="close" style="width:100%;justify-content:center;margin-top:16px">确认匹配</button>
      <div class="t-cap c3" style="text-align:center;margin-top:10px">仅上传整理后的片名，不上传文件或路径</div></div>`;
  }
  if (S.sheet === 'delay') {
    html += `<div class="glass sheet"><div class="grabber"></div>
      <div class="sheet-head"><div class="t-headline">字幕延迟</div><button class="glass btn-circle" data-act="close" style="width:36px;height:36px">${I('x', 's')}</button></div>
      <div style="text-align:center" class="t-title1 num">${S.delay > 0 ? '+' : ''}${S.delay.toFixed(1)} 秒</div>
      <input type="range" min="-10" max="10" step="0.1" value="${S.delay}" id="delay" style="width:100%;margin:18px 0;accent-color:var(--accent)">
      <div style="display:flex;gap:8px;justify-content:center">
        <button class="glass btn-pill s" data-act="delay:-0.5">-0.5</button><button class="glass btn-pill s" data-act="delay:0">重置</button><button class="glass btn-pill s" data-act="delay:0.5">+0.5</button></div>
      <div class="t-cap c3" style="text-align:center;margin-top:12px">VLC 回读确认后保存</div></div>`;
  }
  return html;
}
