// 状态与交互
const S = {
  device: 'iphone', appearance: 'light', tab: 'home', route: null, workId: null,
  libMode: 'works', query: '', unwatched: false,
  playing: null, isPlaying: false, pos: 0, landscape: false, ctl: true, side: false, minimized: false,
  menu: null, sheet: null, sub: 'emb-sc', audio: 'a1', rate: 1, delay: 0,
  pref: { reduceT: false, mini: true, gestures: true, autoNext: true, cont: true, autoMatch: true },
  toast: '',
};
const $ = (s) => document.querySelector(s);
let scrollMemo = {};

function dark() { return S.appearance === 'dark'; }
function screenKey() { return S.route === 'work' ? 'work:' + S.workId : 'tab:' + S.tab; }

function render() {
  const dev = $('#device');
  const scrollEl = dev.querySelector('.screen > .scroll');
  if (scrollEl) scrollMemo[dev.dataset.key] = scrollEl.scrollTop;

  const landscapeNow = S.route === 'player' && !S.minimized && S.landscape && S.device === 'iphone';
  dev.className = `device ${S.device} ${landscapeNow ? 'landscape' : ''} theme-${dark() ? 'dark' : 'light'} ${S.pref.reduceT ? 'reduce-t' : ''} ${S.route === 'player' && !S.minimized ? 'on-video' : ''}`;
  document.body.classList.toggle('shell-dark', dark());

  const w = S.route === 'work' ? byId(S.workId) : byId('w1');
  const amb = `--amb-a:hsl(${w.h} 85% 60% / ${dark() ? .28 : .22});--amb-b:hsl(${w.h2} 85% 60% / ${dark() ? .18 : .16})`;
  const page = S.route === 'work' ? WorkScreen(S) : { home: HomeScreen, library: LibraryScreen, history: HistoryScreen, settings: SettingsScreen }[S.tab](S);
  const showPlayer = S.route === 'player' && !S.minimized;
  const key = screenKey();
  dev.dataset.key = key;

  dev.innerHTML = `
    <div class="screen" style="${amb}">
      <div class="ambient"></div>
      <div class="scroll">${page}</div>
      <div class="edge-top"></div><div class="edge-bottom"></div>
      ${S.route !== 'work' ? TabBar(S) : ''}
      ${S.playing && S.minimized && S.pref.mini && S.route !== 'work' ? MiniPlayer(S) : ''}
      ${S.route === 'work' && S.playing && S.minimized && S.pref.mini ? MiniPlayer(S).replace('class="glass accessory"', 'class="glass accessory" style="bottom:28px"') : ''}
      ${Overlay({ ...S, route: showPlayer ? 'player' : 'page' }, false)}
      ${showPlayer ? Player({ ...S, route: 'player' }) : ''}
      ${S.toast ? `<div class="glass" style="position:absolute;left:50%;top:${S.device === 'ipad' ? 80 : 64}px;transform:translateX(-50%);z-index:90;padding:10px 18px;border-radius:999px;font-size:14px;font-weight:600;animation:rise .4s var(--spring)">${S.toast}</div>` : ''}
    </div>
    <div class="statusbar"><span>9:41</span><span class="sb-r">${I('wave', 's')}<span class="batt"></span></span></div>
    <div class="island"></div><div class="homebar"></div>`;

  const sc = dev.querySelector('.screen > .scroll');
  if (sc) {
    sc.scrollTop = scrollMemo[key] || 0;
    const edge = dev.querySelector('.edge-top');
    const upd = () => edge.classList.toggle('show', sc.scrollTop > 8);
    upd(); sc.addEventListener('scroll', upd, { passive: true });
  }
  const q = dev.querySelector('#q');
  if (q) q.addEventListener('input', (e) => { S.query = e.target.value; const pos = e.target.selectionStart; render(); const n = $('#q'); n.focus(); n.setSelectionRange(pos, pos); });
  const d = dev.querySelector('#delay');
  if (d) d.addEventListener('input', (e) => { S.delay = +e.target.value; render(); });
  syncPanel();
}

function toast(t) { S.toast = t; render(); clearTimeout(toast.t); toast.t = setTimeout(() => { S.toast = ''; render(); }, 1600); }

function play(workId, ep) {
  const w = byId(workId);
  const sameEp = S.playing && S.playing.workId === workId && S.playing.ep === (ep || S.playing.ep);
  S.playing = { workId, ep: ep || w.cur };
  if (!sameEp) S.pos = ep && ep !== w.cur ? 0 : (w.pos >= w.dur ? 0 : w.pos);
  S.isPlaying = true; S.minimized = false; S.ctl = true; S.side = false; S.menu = null; S.sheet = null;
  if (S.route !== 'work') S.route = 'player'; else S.route = 'player', S.backTo = 'work';
}

function act(a, el, ev) {
  const [k, v, v2] = a.split(':');
  switch (k) {
    case 'tab':
      if (v === 'search') { S.tab = 'library'; S.route = S.playing && !S.minimized ? S.route : null; setTimeout(() => $('#q')?.focus(), 30); }
      else S.tab = v;
      S.route = null; break;
    case 'work': S.route = 'work'; S.workId = v; scrollMemo['work:' + v] = 0; break;
    case 'back': S.route = null; break;
    case 'play': play(v, v2 ? +v2 : 0); break;
    case 'lib': S.libMode = v; break;
    case 'unwatched': S.unwatched = !S.unwatched; break;
    case 'menu': S.menu = v; S.sheet = null; break;
    case 'sheet': S.sheet = v; S.menu = null; if (v === 'match' && S.route !== 'work' && !S.playing) S.workId = 'w1'; break;
    case 'close': S.menu = null; S.sheet = null; break;
    case 'appearance': S.appearance = v; S.menu = null; break;
    case 'rate': S.rate = +v; S.menu = null; break;
    case 'sub': S.sub = v; S.menu = null; break;
    case 'audio': S.audio = v; S.menu = null; break;
    case 'delay': S.delay = v === '0' ? 0 : Math.max(-10, Math.min(10, +(S.delay + +v).toFixed(1))); break;
    case 'pref': S.pref[v] = !S.pref[v]; break;
    case 'toast': S.menu = null; toast(v); return;
    case 'toggle-play': S.isPlaying = !S.isPlaying; break;
    case 'seek-10': S.pos = Math.max(0, S.pos - 10); break;
    case 'seek+10': S.pos = Math.min(byId(S.playing.workId).dur, S.pos + 10); break;
    case 'seek': {
      const r = el.querySelector('.tr').getBoundingClientRect();
      S.pos = Math.round(Math.max(0, Math.min(1, (ev.clientX - r.left) / r.width)) * byId(S.playing.workId).dur); break;
    }
    case 'prev': if (S.playing.ep > 1) play(S.playing.workId, S.playing.ep - 1); break;
    case 'next': if (S.playing.ep < byId(S.playing.workId).eps) play(S.playing.workId, S.playing.ep + 1); break;
    case 'tap-video': S.ctl = !S.ctl; break;
    case 'minimize':
      S.minimized = true; S.landscape = false; S.isPlaying = false; S.sheet = null; S.menu = null;
      S.route = S.backTo === 'work' ? 'work' : null; S.backTo = null;
      if (!S.pref.mini) { S.playing = null; } break;
    case 'expand': S.minimized = false; S.route = 'player'; break;
    case 'close-player':
      S.playing = null; S.minimized = false; S.isPlaying = false; S.landscape = false; S.sheet = null; S.menu = null;
      S.route = S.backTo === 'work' ? 'work' : null; S.backTo = null; break;
    case 'landscape': S.landscape = true; S.ctl = true; break;
    case 'portrait': S.landscape = false; S.side = false; break;
    case 'episodes': S.side = !S.side; break;
    default: return;
  }
  render();
}

document.addEventListener('click', (ev) => {
  const t = ev.target.closest('[data-act]');
  if (!t || !t.closest('#device')) return;
  // 视频区域：点击控件时不触发显隐
  if (t.dataset.act === 'tap-video' && ev.target.closest('button, .scrub, [data-stop]')) return;
  if (t.closest('[data-stop]') && t.dataset.act === 'tap-video') return;
  ev.stopPropagation();
  act(t.dataset.act, t, ev);
});

// 播放计时
setInterval(() => {
  if (!S.playing || !S.isPlaying) return;
  const w = byId(S.playing.workId);
  S.pos = Math.min(w.dur, S.pos + S.rate);
  if (S.menu || S.sheet || document.activeElement?.id === 'q') return;
  render();
}, 1000);

// 左侧控制面板
function syncPanel() {
  document.querySelectorAll('[data-set]').forEach(b => {
    const [k, v] = b.dataset.set.split(':');
    b.classList.toggle('on', String(k === 'reduceT' ? S.pref.reduceT : S[k]) === v);
  });
}
document.querySelectorAll('[data-set]').forEach(b => b.addEventListener('click', () => {
  const [k, v] = b.dataset.set.split(':');
  if (k === 'reduceT') S.pref.reduceT = v === 'true';
  else S[k] = v;
  if (k === 'device' && v === 'ipad') S.landscape = false;
  render();
}));
document.querySelectorAll('[data-jump]').forEach(b => b.addEventListener('click', () => {
  const j = b.dataset.jump;
  S.menu = null; S.sheet = null;
  if (['home', 'library', 'history', 'settings'].includes(j)) { S.route = null; S.tab = j; if (S.playing) S.minimized = true; }
  if (j === 'work') { S.route = 'work'; S.workId = 'w1'; if (S.playing) S.minimized = true; }
  if (j === 'player') { play('w1', 7); S.landscape = false; }
  if (j === 'landscape') { play('w1', 7); S.landscape = true; if (S.device === 'ipad') S.device = 'iphone'; }
  if (j === 'subs') { play('w1', 7); S.isPlaying = false; S.menu = 'subs'; }
  if (j === 'mini') { if (!S.playing) play('w1', 7); S.minimized = true; S.isPlaying = true; S.route = null; S.tab = 'home'; }
  if (j === 'match') { S.route = 'work'; S.workId = 'w3'; S.sheet = 'match'; }
  if (j === 'import') { S.route = null; S.tab = 'library'; S.menu = 'import'; }
  render();
}));

render();
