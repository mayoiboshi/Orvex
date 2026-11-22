// 图标（SF Symbols 风格示意；正式实现继续使用 OrvexSymbol / UIImage.systemImageNamed）
const P = {
  house: '<path d="M3.5 11 12 4l8.5 7"/><path d="M5.5 9.5V20h13V9.5"/><path d="M10 20v-5h4v5"/>',
  library: '<rect x="3" y="7" width="18" height="13" rx="3"/><path d="M7 4h10"/><path d="M10.5 11.2v5.6l4.6-2.8z" fill="currentColor" stroke="none"/>',
  clock: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
  gear: '<circle cx="12" cy="12" r="3"/><path d="M12 2.8v2.6M12 18.6v2.6M2.8 12h2.6M18.6 12h2.6M5.5 5.5l1.8 1.8M16.7 16.7l1.8 1.8M5.5 18.5l1.8-1.8M16.7 7.3l1.8-1.8"/><circle cx="12" cy="12" r="6.4"/>',
  search: '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.5 4.5"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  chevL: '<path d="M15 5l-7 7 7 7"/>', chevR: '<path d="M9 5l7 7-7 7"/>', chevD: '<path d="M5 9l7 7 7-7"/>',
  play: '<path d="M7.5 5.2v13.6L19 12z" fill="currentColor" stroke-linejoin="round"/>',
  pause: '<rect x="6.5" y="5" width="4" height="14" rx="1.2" fill="currentColor" stroke="none"/><rect x="13.5" y="5" width="4" height="14" rx="1.2" fill="currentColor" stroke="none"/>',
  back10: '<path d="M4.5 12a7.5 7.5 0 1 0 2.3-5.4"/><path d="M4.5 4v4.5H9"/><text x="12" y="15.2" font-size="7" font-weight="700" text-anchor="middle" fill="currentColor" stroke="none">10</text>',
  fwd10: '<path d="M19.5 12a7.5 7.5 0 1 1-2.3-5.4"/><path d="M19.5 4v4.5H15"/><text x="12" y="15.2" font-size="7" font-weight="700" text-anchor="middle" fill="currentColor" stroke="none">10</text>',
  next: '<path d="M5.5 5.5v13l9.5-6.5z" fill="currentColor"/><path d="M18.5 5.5v13"/>',
  prev: '<path d="M18.5 5.5v13L9 12z" fill="currentColor"/><path d="M5.5 5.5v13"/>',
  x: '<path d="M6.5 6.5l11 11M17.5 6.5l-11 11"/>',
  more: '<circle cx="6" cy="12" r="1.6" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.6" fill="currentColor" stroke="none"/><circle cx="18" cy="12" r="1.6" fill="currentColor" stroke="none"/>',
  captions: '<rect x="3" y="5" width="18" height="14" rx="3.5"/><path d="M10.5 10.3a2.2 2.2 0 1 0 0 3.4M17 10.3a2.2 2.2 0 1 0 0 3.4"/>',
  audio: '<path d="M4 10v4M8 7v10M12 4v16M16 8v8M20 11v2"/>',
  list: '<path d="M9 6h11M9 12h11M9 18h11"/><circle cx="4.5" cy="6" r="1" fill="currentColor"/><circle cx="4.5" cy="12" r="1" fill="currentColor"/><circle cx="4.5" cy="18" r="1" fill="currentColor"/>',
  expand: '<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>',
  shrink: '<path d="M9 4v5H4M15 4v5h5M9 20v-5H4M15 20v-5h5"/>',
  pip: '<rect x="3" y="5" width="18" height="14" rx="3"/><rect x="12" y="11.5" width="6.5" height="5" rx="1.4" fill="currentColor" stroke="none"/>',
  lock: '<rect x="5" y="11" width="14" height="10" rx="2.8"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
  folder: '<path d="M3 7.5A2.5 2.5 0 0 1 5.5 5H10l2 2h6.5A2.5 2.5 0 0 1 21 9.5v8a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17.5z"/>',
  film: '<rect x="4" y="3" width="16" height="18" rx="2.5"/><path d="M8 3v18M16 3v18M4 8h4M4 16h4M16 8h4M16 16h4"/>',
  check: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
  speed: '<path d="M4.5 17a8 8 0 1 1 15 0"/><path d="M12 13.5l4-4.5"/>',
  sort: '<path d="M7 4v16M4 17l3 3 3-3M17 20V4M14 7l3-3 3 3"/>',
  aspect: '<rect x="3" y="6" width="18" height="12" rx="2.5"/><path d="M7 12V9h3M17 12v3h-3"/>',
  sparkle: '<path d="M12 3.5l1.9 5.1 5.1 1.9-5.1 1.9L12 17.5l-1.9-5.1L5 10.5l5.1-1.9z"/>',
  grid: '<rect x="4" y="4" width="7" height="7" rx="2"/><rect x="13" y="4" width="7" height="7" rx="2"/><rect x="4" y="13" width="7" height="7" rx="2"/><rect x="13" y="13" width="7" height="7" rx="2"/>',
  rows: '<rect x="4" y="5" width="16" height="5" rx="2"/><rect x="4" y="14" width="16" height="5" rx="2"/>',
  circleHalf: '<circle cx="12" cy="12" r="8.5"/><path d="M12 3.5v17a8.5 8.5 0 0 0 0-17z" fill="currentColor"/>',
  drop: '<path d="M12 3.5c3.5 4.2 6 7.4 6 10.5a6 6 0 0 1-12 0c0-3.1 2.5-6.3 6-10.5z"/>',
  hand: '<path d="M8 13V6.5a1.5 1.5 0 0 1 3 0V12M11 11V5a1.5 1.5 0 0 1 3 0v6M14 11V6.5a1.5 1.5 0 0 1 3 0V14a6 6 0 0 1-6 6h-.5a5.5 5.5 0 0 1-4.6-2.5L4 14.5a1.5 1.5 0 0 1 2.4-1.8L8 14.5"/>',
  info: '<circle cx="12" cy="12" r="8.5"/><path d="M12 11v5.5M12 7.8v.2"/>',
  trash: '<path d="M4.5 7h15M9.5 7V4.5h5V7M6.5 7l1 13h9l1-13"/>',
  rotate: '<rect x="7" y="3" width="10" height="18" rx="2.5"/><path d="M20.5 9a8 8 0 0 1 0 6M3.5 15a8 8 0 0 1 0-6"/>',
  wave: '<path d="M3 12h2l2-5 3 10 3-14 3 12 2-3h3"/>',
  sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M5.3 18.7l1.4-1.4M17.3 6.7l1.4-1.4"/>',
  speaker: '<path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4z"/><path d="M15.5 9a4 4 0 0 1 0 6M18 6.5a7.5 7.5 0 0 1 0 11"/>',
};
function I(name, cls = '') {
  return `<svg class="icon ${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${P[name] || ''}</svg>`;
}

// 模拟数据：虚构作品，不含真实素材
const WORKS = [
  { id: 'w1', title: '星海回响', en: 'STELLAR ECHO', year: 2025, season: '2025 年 10 月', eps: 12, h: 222, h2: 278, tag: 'TV', match: '已确认', rating: 8.4,
    studio: '晨光动画', folder: 'NAS · 动画 / 2025 秋', watched: 6, cur: 7, pos: 872, dur: 1420,
    summary: '在远离地球的观测站里，少女莉娅收到一段来自 300 年前的信号。为了寻找发送者，她与机械师卡伊踏上了穿越星海的旅程。' },
  { id: 'w2', title: '雾港侦探事务所', en: 'MISTY HARBOR', year: 2025, season: '2025 年 7 月', eps: 13, h: 196, h2: 160, tag: 'TV', match: '已确认', rating: 8.1,
    studio: 'Studio Kite', folder: 'NAS · 动画 / 2025 夏', watched: 13, cur: 13, pos: 1420, dur: 1420, summary: '雾气终年不散的港口城市里，一家只接怪事的侦探事务所。' },
  { id: 'w3', title: '夏日信号', en: 'SUMMER SIGNAL', year: 2024, season: '2024 年 7 月', eps: 12, h: 28, h2: 340, tag: 'TV', match: '待确认', rating: 7.9,
    studio: '白鹭社', folder: 'iCloud Drive · 下载', watched: 3, cur: 4, pos: 300, dur: 1440, summary: '海边小镇，一台旧收音机每晚都会播放明天的天气预报。' },
  { id: 'w4', title: '千年列车', en: 'MILLENNIUM EXPRESS', year: 2023, season: '剧场版', eps: 1, h: 352, h2: 20, tag: '剧场版', match: '已确认', rating: 8.8,
    studio: '晨光动画', folder: 'iCloud Drive · 电影', watched: 0, cur: 1, pos: 3120, dur: 6840, summary: '一辆每千年只停靠一次的列车，载着所有被遗忘的约定。' },
  { id: 'w5', title: '白昼之森', en: 'FOREST OF NOON', year: 2025, season: '2025 年 4 月', eps: 24, h: 142, h2: 90, tag: 'TV', match: '已确认', rating: 8.2,
    studio: 'Ponds', folder: 'NAS · 动画 / 2025 春', watched: 10, cur: 11, pos: 120, dur: 1420, summary: '太阳永不落下的森林里，守林人与迷路的旅人。' },
  { id: 'w6', title: 'Blue Orbit', en: 'BLUE ORBIT', year: 2024, season: '2024 年 10 月', eps: 12, h: 205, h2: 240, tag: 'TV', match: '未匹配', rating: null,
    studio: '—', folder: '本机 · 下载', watched: 0, cur: 1, pos: 0, dur: 1420, summary: '' },
  { id: 'w7', title: '蒸汽与玫瑰', en: 'STEAM & ROSE', year: 2022, season: '2022 年 1 月', eps: 12, h: 8, h2: 40, tag: 'TV', match: '已确认', rating: 7.6,
    studio: 'Studio Kite', folder: 'NAS · 动画 / 旧番', watched: 12, cur: 12, pos: 1420, dur: 1420, summary: '' },
  { id: 'w8', title: '深海图书馆', en: 'ABYSSAL LIBRARY', year: 2025, season: '2025 年 10 月', eps: 10, h: 250, h2: 190, tag: 'TV', match: '已确认', rating: 8.0,
    studio: 'Ponds', folder: 'NAS · 动画 / 2025 秋', watched: 2, cur: 3, pos: 640, dur: 1420, summary: '' },
];
const FOLDERS = [
  { name: '动画', path: 'NAS · /volume1/media', count: 186, sub: '12 个子目录', ok: true },
  { name: '电影', path: 'iCloud Drive', count: 24, sub: '3 个子目录', ok: true },
  { name: '下载', path: '本机 · 文件', count: 9, sub: '需要重新授权', ok: false },
];
const HISTORY = [
  { day: '今天', items: [['w1', 7, 872, '21:40'], ['w8', 3, 640, '20:12']] },
  { day: '昨天', items: [['w5', 11, 120, '23:05'], ['w3', 4, 300, '22:10'], ['w1', 6, 1420, '21:30']] },
  { day: '本周', items: [['w4', 1, 3120, '周三'], ['w2', 13, 1420, '周一']] },
];
const SUBS = [
  { id: 'off', label: '关闭字幕' },
  { id: 'emb-sc', label: '简体中文', meta: '内嵌 · ASS', group: '内嵌' },
  { id: 'emb-tc', label: '繁體中文', meta: '内嵌 · ASS', group: '内嵌' },
  { id: 'emb-ja', label: '日本語', meta: '内嵌 · SRT', group: '内嵌' },
  { id: 'ext', label: 'Stellar.Echo.E07.sc.ass', meta: '同目录推荐', group: '外挂' },
];
const AUDIO = [
  { id: 'a1', label: '日本語', meta: 'FLAC · 2.0' },
  { id: 'a2', label: '评论音轨', meta: 'AAC · 2.0' },
];
const RATES = [0.5, 0.75, 1, 1.25, 1.5, 2];
const SUB_LINES = ['——那段信号，是从三百年前发出来的。', '如果我们一直往前走，会不会追上它？', '卡伊，引擎还能撑多久？', '别担心，星星会告诉我们方向。'];

function byId(id) { return WORKS.find(w => w.id === id); }
function art(w, cls = 'poster', extra = '') {
  const bg = `radial-gradient(120% 80% at 20% 0%, hsl(${w.h} 85% 72% / .9), transparent 55%),` +
    `radial-gradient(90% 70% at 100% 100%, hsl(${w.h2} 80% 55% / .85), transparent 60%),` +
    `linear-gradient(160deg, hsl(${w.h} 55% 42%), hsl(${w.h2} 60% 16%))`;
  return `<div class="art ${cls}" style="background:${bg}">${extra}<div class="art-glyph"></div></div>`;
}
function fmt(s) {
  s = Math.max(0, Math.round(s));
  const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), ss = String(s % 60).padStart(2, '0');
  return h ? `${h}:${String(m).padStart(2, '0')}:${ss}` : `${m}:${ss}`;
}
function remain(w) { return Math.max(1, Math.round((w.dur - w.pos) / 60)); }
