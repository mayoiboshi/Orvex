/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const {playerBrowserMediaTitle} = require('../src/media/playerBrowserFilter');
const {animeDisplayTitle} = require('../src/media/animeFilename');
const media = {id: 'single', name: 'Frieren S01E02.mkv', relativePath: 'single.mkv'};
test('single-media header uses confirmed real subject and parsed episode, without a queue', () => {
  const records = {single: {status: 'matched', manual: true, subject: {type: 2, name: 'Frieren', nameCn: '葬送的芙莉莲'}}};
  expect(playerBrowserMediaTitle(media, records)).toBe('葬送的芙莉莲 · 第 2 集');
  expect(playerBrowserMediaTitle(media, {})).toBe(animeDisplayTitle(media.name));
  expect(playerBrowserMediaTitle(media, {single: {...records.single, status: 'pending'}})).toBe(animeDisplayTitle(media.name));
});
test('metadata title has a dedicated display-only bridge rather than changing the source identity', () => {
  const read = file => fs.readFileSync(path.join(__dirname, '..', file), 'utf8');
  expect(read('src/player/PlayerScreen.tsx')).toContain("displayTitle={displayCurrent ? playerBrowserMediaTitle(displayCurrent, metadataRecords) : ''}");
  for (const file of ['specs/OrvexVLCPlayerNativeComponent.ts', 'src/native/OrvexVLCPlayer.tsx']) {
    expect(read(file)).toContain('displayTitle?: string;');
  }
});
