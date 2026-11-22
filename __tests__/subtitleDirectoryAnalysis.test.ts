import {analyzeSubtitleDirectory} from '../src/subtitles/subtitleDirectoryAnalysis';
const input = (names = ['615集 日记奏出的秘密.ass']) => ({
  videoName: 'Detective Conan 0615.mkv', videoPath: 'Conan/Detective Conan 0615.mkv', authorizedRootId: 'root',
  candidates: names.map(name => ({id: name, name, relativePath: `Conan/${name}`, rootId: 'root'})),
  smartEnabled: true, scanComplete: true, explicitIntent: 'none' as const,
});
test('episode-only match does not require work metadata or saved directory trust', () => {
  const base = input(); expect(analyzeSubtitleDirectory(base).autoCandidateId).toBe(base.candidates[0].id);
});
test('smart off, incomplete scan, manual and explicit off preserve recommendation but never auto', () => {
  for (const change of [{smartEnabled: false}, {scanComplete: false}, {explicitIntent: 'manual' as const}, {explicitIntent: 'off' as const}]) {
    const result = analyzeSubtitleDirectory({...input(), ...change});
    expect(result.autoCandidateId).toBeUndefined(); expect(result.candidates[0].recommended).toBe(true);
  }
});
test('same-episode exact plus weaker match still ambiguous; no lower-rank auto fallback', () => {
  expect(analyzeSubtitleDirectory(input(['Detective Conan 0615.ass', '615集 标题.srt'])).autoCandidateId).toBeUndefined();
});
test('known conflicting work remains veto only, never fabricated onto candidates', () => {
  const base = input();
  expect(analyzeSubtitleDirectory({...base, confirmedWorkId: 'bangumi:899', candidates: base.candidates.map(row => ({...row, confirmedWorkId: 'bangumi:900'}))}).autoCandidateId).toBeUndefined();
  expect(analyzeSubtitleDirectory({...base, confirmedWorkId: 'bangumi:899'}).autoCandidateId).toBe(base.candidates[0].id);
});
test('scope, season, and episode conflicts stay ineligible', () => {
  const base = input();
  for (const change of [{rootId: 'other'}, {relativePath: 'Elsewhere/615.ass'}]) {
    expect(analyzeSubtitleDirectory({...base, candidates: base.candidates.map(row => ({...row, ...change}))}).autoCandidateId).toBeUndefined();
  }
  expect(analyzeSubtitleDirectory(input(['616集 标题.ass'])).autoCandidateId).toBeUndefined();
  expect(analyzeSubtitleDirectory({...input(['Conan S01E615.ass']), videoName: 'Conan S02E615.mkv'}).autoCandidateId).toBeUndefined();
});
