import {analyzeLocalSubtitles, safeSubtitleParent} from '../src/subtitles/localSubtitleMatcher';
const analyze = (videoName: string, names: string[], work = false) => analyzeLocalSubtitles({
  videoName, videoPath: `series/${videoName}`, authorizedRootId: 'root',
  ...(work ? {confirmedWorkId: 'conan'} : {}),
  candidates: names.map((name, i) => ({id: String(i), name, relativePath: `series/${name}`, rootId: 'root',
    ...(work ? {confirmedWorkId: 'conan'} : {})})),
});
test('ranking is display only; multiple same-episode candidates never auto select', () => {
  expect(analyze('Show - 01.mkv', ['Show E01.ass','Show - 01.zh-Hans.srt','Show - 01.ass']).autoCandidateId).toBeUndefined();
  expect(analyze('Show - 01.mkv', ['Show - 01.chs.en.SRT']).autoCandidateId).toBe('0');
  expect(analyze('Show - 01.mkv', ['Show - 01.srt','Show - 01.ass']).autoCandidateId).toBeUndefined();
  expect(analyze('Show - 01.mkv', ['Show - 01.en.srt','Show - 01.chs.ass']).autoCandidateId).toBeUndefined();
});
test('safe episode matching supports zero padding and unknown work without confirmation', () => {
  expect(analyze('Show - 0614.mkv', ['Show E614.ass']).autoCandidateId).toBe('0');
  const conan = analyze('[Fabre-RAW] Detective Conan 0614 [1080p].mkv', ['614集 日志奏出的秘密.ass']);
  expect(conan.candidates[0]).toMatchObject({rank: 1, autoEligible: true});
  expect(conan.autoCandidateId).toBe('0');
  expect(analyze('[Fabre-RAW] Detective Conan 0614 [1080p].mkv', ['614集 日志奏出的秘密.ass'], true).autoCandidateId).toBe('0');
  expect(analyze('0608.mkv', ['608 中文标题.ass']).autoCandidateId).toBe('0');
});
test('rejects season/episode/title conflicts and numeric false positives', () => {
  for (const [video, subtitle] of [
    ['Show S02E01.mkv','Show S01E01.ass'], ['Show S02 - 01.mkv','Show S01 - 01.ass'], ['Show - 0614.mkv','615集 标题.ass'],
    ['Show - 0614.mkv','1614集 标题.ass'], ['Show - 0614.mkv','Other - 614.ass'],
    ['Show - 0614.mkv','614 标题 EP615.ass'], ['Show 1080p.mkv','Other 1080p.ass'],
    ['Show 2024.mkv','2024 新年.ass'], ['Show - 2024.mkv','2024 新年.ass'],
  ]) expect(analyze(video, [subtitle]).candidates[0].rank).toBe(0);
  expect(analyze('Show - 01.mkv', ['Show - 01.txt']).candidates).toEqual([]);
  expect(analyze('Film.mkv', ['Film.srt']).autoCandidateId).toBe('0');
});
test('strict scope rejects other roots, siblings, subdirs, traversal, duplicate ids, aliases', () => {
  for (const path of ['/a.srt','../a.srt','s/../a.srt','s//a.srt','s\\a.srt','s/%2e%2e/a.srt','file:a.srt','s/\u0000a.srt']) expect(safeSubtitleParent(path)).toBeUndefined();
  expect(safeSubtitleParent('Show.srt')).toBe('');
  expect(safeSubtitleParent('a/b/Show.srt')).toBe('a/b');
  const result = analyzeLocalSubtitles({videoName:'Show.mkv', videoPath:'a/Show.mkv', authorizedRootId:'r', candidates:[
    {id:'1', name:'Show.srt', relativePath:'b/Show.srt', rootId:'r'},
    {id:'2', name:'Show.srt', relativePath:'a/sub/Show.srt', rootId:'r'},
    {id:'3', name:'Show.srt', relativePath:'a/Show.srt', rootId:'other'},
    {id:'4', name:'Show.srt', relativePath:'a/Other.srt', rootId:'r'},
    {id:'5', name:'Show.srt', relativePath:'a/Show.srt', rootId:'r'},
    {id:'5', name:'Show.ass', relativePath:'a/Show.ass', rootId:'r'},
  ]});
  expect(result).toEqual({candidates:[]});
});
test('known work conflict blocks even exact; manual higher rank cannot auto fallback', () => {
  const result = analyzeLocalSubtitles({videoName:'Show - 01.mkv',videoPath:'Show - 01.mkv',authorizedRootId:'r',confirmedWorkId:'a', candidates:[
    {id:'x',name:'Show - 01.ass',relativePath:'Show - 01.ass',rootId:'r',confirmedWorkId:'b'},
  ]});
  expect(result.candidates[0]).toMatchObject({rank:0,autoEligible:false});
  expect(result.autoCandidateId).toBeUndefined();
  expect(analyze('Show - 01.mkv', ['1 中文标题.ass','Show E01.ass']).autoCandidateId).toBeUndefined();
});


test('owner Conan 0615 vs 615 route needs neither title nor work metadata', () => {
  for (const video of ['0615.mkv', '[Fabre-RAW] Detective Conan 0615 [1080p].mkv']) {
    const result = analyze(video, ['615集 日志奏出的秘密.ass']);
    expect(result.autoCandidateId).toBe('0');
    expect(result.candidates[0]).toMatchObject({rank: 1, reason: '同目录集数匹配'});
  }
  expect(analyze('615集 日志奏出的秘密.mkv', ['0615.ass']).autoCandidateId).toBe('0');
  expect(analyze('Conan 0615.mkv', ['615集 标题.ass', 'Conan 0615.chs.srt']).autoCandidateId).toBeUndefined();
  expect(analyze('Conan 0615.mkv', ['614集 标题.ass', '615集 标题.ass', '616集 标题.ass']).autoCandidateId).toBe('1');
});

test.each([
  ['Show E01-02.mkv', 'Show E01.ass'],
  ['Show E01.mkv', 'Show E01-02.ass'],
  ['Show E01E02.mkv', 'Show E01E02.ass'],
  ['Show S01E01E02.mkv', 'Show S01E01E02.ass'],
  ['Show E01,E02.mkv', 'Show E01,E02.ass'],
  ['Show E01.mkv', '第1至2集.ass'],
  ['Show E01.mkv', '1集-2集.ass'],
  ['Show E01.mkv', 'Show SP01.ass'],
  ['Show E01.mkv', 'Show OVA01.ass'],
  ['Show E01.mkv', '特别篇01.ass'],
  ['Show E01.mkv', 'Show E01.5.ass'],
  ['Show E15.mkv', '2024-06-15.ass'],
  ['Show E15.mkv', '2024.06.15.ass'],
  ['Show E720.mkv', '[720].ass'],
  ['Show E1080.mkv', '1080.ass'],
  ['Show E01.mkv', 'Show S00E01.ass'],
  ['Show E00.mkv', 'Show E00.ass'],
])('non-ordinary or ambiguous number stays manual: %s / %s', (video, subtitle) => {
  const result = analyze(video, [subtitle]);
  expect(result.autoCandidateId).toBeUndefined();
  expect(result.candidates).toHaveLength(1);
});

test('explicit episode numbers are not confused with resolution; metadata is veto only', () => {
  expect(analyze('Show E720.mkv', ['720集 标题.ass']).autoCandidateId).toBe('0');
  expect(analyze('Show S02E615.mkv', ['615集 标题.ass']).autoCandidateId).toBe('0');
  expect(analyze('Show S02E615.mkv', ['Show S01E615.ass']).autoCandidateId).toBeUndefined();
});


test('duplicate direct paths with different ids cannot fabricate a unique match', () => {
  const name = '0615.ass';
  const result = analyzeLocalSubtitles({videoName:'0615.mkv', videoPath:'s/0615.mkv', authorizedRootId:'r',
    candidates: ['a', 'b'].map(id => ({id, name, relativePath:`s/${name}`, rootId:'r'}))});
  expect(result.autoCandidateId).toBeUndefined();
});


test('standalone season and technical audio tags do not look like ranges or fractional episodes', () => {
  for (const name of ['Show S02 - 615.mkv', 'Show S02E615 [DD5.1].mkv', 'Show S02E615 [DTS-HD 7.1].mkv', 'Show S02E615 [23.976fps].mkv']) {
    expect(analyze(name, ['615集 标题.ass']).autoCandidateId).toBe('0');
  }
});
