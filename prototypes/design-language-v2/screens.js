// 根页面：首页 / 媒体库 / 播放记录 / 设置 / 作品详情
// 统一骨架：大标题页头 + 右上玻璃操作胶囊 + 实色内容层 + 浮动玻璃标签栏

function topActions(items) {
  // items: [[icon, act, label]]
  if (items.length === 1) {
    const [ic, act, label] = items[0];
    return `<div class="top-actions"><button class="glass btn-circle" data-act="${act}" aria-label="${label}">${I(ic)}</button></div>`;
  }
  return `<div class="top-actions"><div class="glass capsule">${items.map(([ic, act, label], i) =>
    `${i ? '<span class="div"></span>' : ''}<button data-act="${act}" aria-label="${label}">${I(ic)}</button>`).join('')}</div></div>`;
}
function pageHead(title, sub) {
  return `<header class="page-head"><div><div class="t-large">${title}</div>${sub ? `<div class="t-sub c2 sub">${sub}</div>` : ''}</div></header>`;
}
function sectionHead(title, action, act) {
  return `<div class="section-head"><div class="t-title3">${title}</div>${action ? `<button data-act="${act}">${action}${I('chevR', 's')}</button>` : ''}</div>`;
}

/* ---------------- 首页 ---------------- */
function HomeScreen(S) {
  const w = byId('w1');
  const cont = ['w8', 'w5', 'w3', 'w4'].map(byId);
  const recent = ['w8', 'w1', 'w5', 'w2', 'w3', 'w6'].map(byId);
  const ipad = S.device === 'ipad';
  const heroH = ipad ? 340 : 300;
  return `
  ${topActions([['search', 'tab:search', '搜索'], ['plus', 'menu:import', '添加']])}
  <div class="page">
    ${pageHead('Orvex', '周日 · 11 月 22 日')}
    <section class="section" style="margin-top:12px">
      <button class="card on-art press" data-act="play:w1" style="display:block;width:100%;text-align:left;position:relative;overflow:hidden;border-radius:var(--r-xl);height:${heroH}px;color:#fff">
        ${art(w, 'fill')}
        <div style="position:absolute;inset:0;background:linear-gradient(transparent 35%,rgba(0,0,0,.72))"></div>
        <span class="badge" style="top:16px;left:16px">继续观看</span>
        <div style="position:absolute;left:20px;right:20px;bottom:20px">
          <div class="t-cap" style="opacity:.8;letter-spacing:1.5px;font-weight:600">${w.en}</div>
          <div class="t-title1" style="margin:2px 0 4px">${w.title}</div>
          <div class="t-foot" style="opacity:.85">第 ${w.cur} 集 · 剩余 ${remain(w)} 分钟</div>
          <div style="display:flex;align-items:center;gap:12px;margin-top:14px">
            <span class="glass tint btn-pill" style="pointer-events:none">${I('play', 's')}继续播放</span>
            <div class="progress" style="flex:1"><i style="width:${w.pos / w.dur * 100}%"></i></div>
          </div>
        </div>
      </button>
      <div class="rail" style="margin-top:14px">
        ${cont.map(c => `
          <button class="press" data-act="play:${c.id}" style="width:${ipad ? 240 : 168}px;text-align:left">
            ${art(c, 'thumb on-art', `<div style="position:absolute;left:8px;right:8px;bottom:8px" class="progress"><i style="width:${c.pos / c.dur * 100}%"></i></div>`)}
            <div class="t-foot ellipsis" style="font-weight:600;margin-top:6px">${c.title}</div>
            <div class="t-cap c2">第 ${c.cur} 集 · 剩 ${remain(c)} 分钟</div>
          </button>`).join('')}
      </div>
    </section>

    <section class="section">
      ${sectionHead('最近添加', '全部', 'tab:library')}
      <div class="rail">
        ${recent.map(r => `
          <button class="press" data-act="work:${r.id}" style="width:${ipad ? 150 : 116}px;text-align:left">
            ${art(r, 'poster', r.match === '未匹配' ? '' : `<span class="badge">${r.tag}</span>`)}
            <div class="t-foot ellipsis" style="font-weight:600;margin-top:6px">${r.title}</div>
            <div class="t-cap c2">${r.eps} 集</div>
          </button>`).join('')}
      </div>
    </section>

    <section class="section">
      ${sectionHead('媒体来源', '管理', 'tab:library')}
      <div class="group">
        ${FOLDERS.map(f => `
          <button class="row" data-act="tab:library">
            <span class="ri" style="${f.ok ? '' : 'background:color-mix(in srgb,var(--danger) 14%,transparent);color:var(--danger)'}">${I('folder', 's')}</span>
            <span class="rm"><div class="t-callout" style="font-weight:600">${f.name}</div><div class="t-foot c2">${f.path}</div></span>
            <span class="rv t-sub" style="${f.ok ? '' : 'color:var(--danger)'}">${f.ok ? f.count + ' 个' : '重新授权'}${I('chevR', 's')}</span>
          </button>`).join('')}
      </div>
    </section>
  </div>`;
}

/* ---------------- 媒体库 ---------------- */
function LibraryScreen(S) {
  const q = S.query.trim();
  const list = WORKS.filter(w => !q || w.title.includes(q) || w.en.toLowerCase().includes(q.toLowerCase()));
  const ipad = S.device === 'ipad';
  const cols = ipad ? 6 : 3;
  const body = S.libMode === 'works' ? `
    <div style="display:grid;grid-template-columns:repeat(${cols},1fr);gap:${ipad ? 20 : 12}px 12px">
      ${list.map(w => `
        <button class="press" data-act="work:${w.id}" style="text-align:left;min-width:0">
          ${art(w, 'poster', `${w.watched && w.watched < w.eps ? `<div style="position:absolute;left:8px;right:8px;bottom:8px" class="progress on-art"><i style="width:${w.watched / w.eps * 100}%"></i></div>` : ''}${w.match === '已确认' ? '' : `<span class="badge">${w.match}</span>`}`)}
          <div class="t-foot ellipsis" style="font-weight:600;margin-top:6px">${w.title}</div>
          <div class="t-cap c2">${w.watched >= w.eps ? '已看完' : w.watched ? `看到第 ${w.cur} 集` : `${w.eps} 集`}</div>
        </button>`).join('')}
    </div>
    ${list.length ? '' : `<div style="text-align:center;padding:60px 0" class="c2">${I('search', 'xl')}<div class="t-headline" style="margin-top:10px;color:var(--label)">没有找到“${q}”</div><div class="t-foot">试试作品名或英文名</div></div>`}` : `
    <div class="t-foot c2" style="margin-bottom:10px">动画 › 2025 秋</div>
    <div class="group">
      ${['星海回响', '深海图书馆'].map((n, i) => `
        <button class="row"><span class="ri">${I('folder', 's')}</span><span class="rm"><div class="t-callout" style="font-weight:600">${n}</div><div class="t-foot c2">${i ? 10 : 12} 个视频</div></span><span class="rv">${I('chevR', 's')}</span></button>`).join('')}
      ${[7, 8, 9].map(e => `
        <button class="row" data-act="play:w1"><span style="width:72px">${art(byId('w1'), 'thumb')}</span><span class="rm"><div class="t-sub ellipsis" style="font-weight:600">Stellar.Echo.S01E0${e}.1080p.mkv</div><div class="t-cap c2">23:40 · 1.2 GB</div></span></button>`).join('')}
    </div>`;
  return `
  ${topActions([['sort', 'menu:sort', '排序'], ['plus', 'menu:import', '添加']])}
  <div class="page">
    ${pageHead('媒体库', `${WORKS.length} 部作品 · 219 个视频`)}
    <div style="display:flex;gap:10px;align-items:center;margin:4px 0 18px">
      <label class="glass search" style="flex:1">${I('search', 's')}<input id="q" placeholder="搜索作品" value="${S.query}"></label>
    </div>
    <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:16px">
      <div class="segmented">
        <button class="${S.libMode === 'works' ? 'on' : ''}" data-act="lib:works">作品</button>
        <button class="${S.libMode === 'folders' ? 'on' : ''}" data-act="lib:folders">文件夹</button>
      </div>
      <div style="display:flex;gap:8px"><span class="chip ${S.unwatched ? 'on' : ''}" data-act="unwatched">仅未看完</span></div>
    </div>
    ${body}
  </div>`;
}

/* ---------------- 作品详情 ---------------- */
function WorkScreen(S) {
  const w = byId(S.workId);
  const ipad = S.device === 'ipad';
  return `
  <button class="glass btn-circle" data-act="back" aria-label="返回" style="position:absolute;top:${ipad ? 26 : 58}px;left:${ipad ? 32 : 16}px;z-index:45">${I('chevL')}</button>
  ${topActions([['sparkle', 'sheet:match', '资料匹配'], ['more', 'menu:work', '更多']])}
  <div class="page">
    <div class="hero" style="height:${ipad ? 380 : 440}px">
      ${art(w, '')}
      <div class="shade"></div>
      <div class="hero-c" style="display:flex;gap:16px;align-items:flex-end">
        ${ipad ? `<div style="width:150px;flex-shrink:0;box-shadow:0 12px 30px rgba(0,0,0,.3);border-radius:var(--r-m)">${art(w, 'poster')}</div>` : ''}
        <div style="flex:1;min-width:0">
          <div class="t-cap c2" style="letter-spacing:1.5px;font-weight:600">${w.en}</div>
          <div class="t-title1">${w.title}</div>
          <div class="t-foot c2" style="margin-top:4px">${w.season} · ${w.eps} 集 · ${w.studio}${w.rating ? ` · ★ ${w.rating}` : ''}</div>
        </div>
      </div>
    </div>
    <div style="display:flex;gap:10px;margin-top:16px">
      <button class="glass tint btn-pill press" data-act="play:${w.id}" style="flex:1;justify-content:center">${I('play', 's')}${w.watched ? `继续第 ${w.cur} 集` : '播放第 1 集'}</button>
      <button class="glass btn-circle press" aria-label="标记">${I('check')}</button>
    </div>
    ${w.summary ? `<p class="t-sub c2" style="margin:16px 0 0;line-height:22px">${w.summary}</p>` : ''}
    <section class="section">
      <div class="section-head"><div class="t-title3">剧集</div><span class="t-foot c2">已看 ${w.watched}/${w.eps}</span></div>
      <div class="ep-grid" style="grid-template-columns:repeat(${ipad ? 4 : 2},1fr)">
        ${Array.from({ length: Math.min(w.eps, 12) }, (_, i) => {
          const n = i + 1, done = n < w.cur, cur = n === w.cur;
          return `<button class="ep press ${cur ? 'on' : ''}" data-act="play:${w.id}:${n}">
            ${art({ ...w, h: w.h + n * 9, h2: w.h2 - n * 7 }, 'thumb on-art', `${done ? '<span class="badge">已看</span>' : ''}${cur ? `<div style="position:absolute;left:8px;right:8px;bottom:8px" class="progress"><i style="width:${w.pos / w.dur * 100}%"></i></div>` : ''}`)}
            <div class="t-foot" style="font-weight:600">第 ${n} 集</div>
            <div class="t-cap c2">${cur ? `剩余 ${remain(w)} 分钟` : '23:40'}</div>
          </button>`;
        }).join('')}
      </div>
    </section>
    <section class="section">
      <div class="group">
        <div class="row"><span class="ri">${I('folder', 's')}</span><span class="rm"><div class="t-callout">来源</div></span><span class="rv t-sub">${w.folder}</span></div>
        <button class="row" data-act="sheet:match"><span class="ri">${I('sparkle', 's')}</span><span class="rm"><div class="t-callout">Bangumi 资料</div></span><span class="rv t-sub">${w.match}${I('chevR', 's')}</span></button>
      </div>
    </section>
  </div>`;
}

/* ---------------- 播放记录 ---------------- */
function HistoryScreen(S) {
  return `
  ${topActions([['trash', 'menu:history', '清除']])}
  <div class="page">
    ${pageHead('播放记录', '最近 7 天 · 7 次观看')}
    ${HISTORY.map(g => `
      <section class="section" style="margin-top:20px">
        <div class="group-title" style="padding-left:4px">${g.day}</div>
        <div class="group">
          ${g.items.map(([id, ep, pos, t]) => {
            const w = byId(id), done = pos >= w.dur;
            return `<button class="row" data-act="play:${id}:${ep}" style="padding:12px 16px">
              <span style="width:${S.device === 'ipad' ? 160 : 112}px;flex-shrink:0">${art(w, 'thumb on-art', `<div style="position:absolute;left:6px;right:6px;bottom:6px" class="progress"><i style="width:${Math.min(1, pos / w.dur) * 100}%"></i></div>`)}</span>
              <span class="rm">
                <div class="t-sub ellipsis" style="font-weight:600">${w.title}</div>
                <div class="t-foot c2">第 ${ep} 集 · ${done ? '已看完' : `看到 ${fmt(pos)}`}</div>
                <div class="t-cap c3" style="margin-top:2px">${t}</div>
              </span>
            </button>`;
          }).join('')}
        </div>
      </section>`).join('')}
  </div>`;
}

/* ---------------- 设置 ---------------- */
function SettingsScreen(S) {
  const tg = (k) => `<span class="toggle ${S.pref[k] ? 'on' : ''}" data-act="pref:${k}"></span>`;
  const group = (title, rows, foot) => `
    <section class="section" style="margin-top:24px">
      <div class="group-title">${title}</div>
      <div class="group">${rows.join('')}</div>
      ${foot ? `<div class="group-foot">${foot}</div>` : ''}
    </section>`;
  const row = (icon, title, right, act = '', sub = '') => `
    <${act ? `button data-act="${act}"` : 'div'} class="row"><span class="ri">${I(icon, 's')}</span>
    <span class="rm"><div class="t-callout">${title}</div>${sub ? `<div class="t-foot c2">${sub}</div>` : ''}</span>${right}</${act ? 'button' : 'div'}>`;
  const val = (v) => `<span class="rv t-callout">${v}${I('chevR', 's')}</span>`;
  return `
  <div class="page">
    ${pageHead('设置')}
    ${group('外观', [
      row('circleHalf', '主题', val({ system: '跟随系统', light: '浅色', dark: '深色' }[S.appearance]), 'menu:theme'),
      row('drop', '降低透明度', tg('reduceT'), '', '玻璃控件改为不透明背景'),
    ])}
    ${group('播放', [
      row('rows', '迷你播放器', tg('mini'), '', '离开播放页时在标签栏上方继续'),
      row('hand', '手势控制', tg('gestures'), '', '双击暂停 · 横滑定位 · 竖滑亮度与音量'),
      row('next', '自动播放下一集', tg('autoNext')),
      row('speed', '默认播放速度', val(S.rate + '×'), 'menu:rate'),
      row('aspect', '默认画面适配', val('完整显示'), ''),
      row('clock', '重新打开视频', val('继续上次进度'), ''),
    ])}
    ${group('首页', [row('house', '显示继续观看', tg('cont'))], '首页续播设置会在重启后恢复。')}
    ${group('媒体与资料', [
      row('sparkle', '自动匹配番剧', tg('autoMatch'), '', 'Bangumi · 已确认 6 部'),
      `<button class="row"><span class="ri" style="background:color-mix(in srgb,var(--danger) 14%,transparent);color:var(--danger)">${I('trash', 's')}</span><span class="rm"><div class="t-callout" style="color:var(--danger)">清空媒体记录</div><div class="t-foot c2">保留视频文件，仅清空列表与播放历史</div></span></button>`,
    ], '仅查询整理后的片名；不会上传视频、字幕或文件路径。')}
    ${group('关于', [row('info', 'Orvex RN', '<span class="rv t-foot">1.0 · VLC 3.7.5</span>'), row('list', '开源许可', val('42 项'), '')])}
  </div>`;
}

/* ---------------- 标签栏 + 迷你播放器 ---------------- */
const TABS = [['home', '首页', 'house'], ['library', '媒体库', 'library'], ['history', '记录', 'clock'], ['settings', '设置', 'gear']];
function TabBar(S) {
  const i = TABS.findIndex(t => t[0] === S.tab);
  return `<div class="tabbar-wrap">
    <nav class="glass tabbar">
      <span class="lens" style="left:calc(4px + ${i} * (100% - 8px) / 4);width:calc((100% - 8px) / 4)"></span>
      ${TABS.map(([id, label, ic]) => `<button class="tab ${S.tab === id ? 'on' : ''}" data-act="tab:${id}">${I(ic)}<span>${label}</span></button>`).join('')}
    </nav>
    <button class="glass tab-search" data-act="tab:search" aria-label="搜索">${I('search')}</button>
  </div>`;
}
function MiniPlayer(S) {
  const w = byId(S.playing.workId);
  return `<div class="glass accessory" data-act="expand" style="cursor:pointer">
    ${art(w, 'acc-art')}
    <div class="acc-m"><div class="t-foot ellipsis" style="font-weight:600">${w.title}</div><div class="t-cap c2 num">第 ${S.playing.ep} 集 · ${fmt(S.pos)}</div></div>
    <button class="btn-circle" data-act="toggle-play" aria-label="播放/暂停">${I(S.isPlaying ? 'pause' : 'play')}</button>
    <button class="btn-circle" data-act="close-player" aria-label="关闭">${I('x', 's')}</button>
    <div class="acc-p"><i style="width:${S.pos / w.dur * 100}%"></i></div>
  </div>`;
}
