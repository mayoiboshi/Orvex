import {playbackHistoryCaption} from './playbackDisplay';
const row = {mediaId: 'a', updatedAtMs: 1, positionMs: 10, durationMs: 100};
test('playlist captions derive only known history without modifying it', () => {
  expect(playbackHistoryCaption('a', [])).toBe('未播放');
  expect(playbackHistoryCaption('a', [row])).toBe('观看中');
  expect(playbackHistoryCaption('a', [{...row, positionMs: 100}])).toBe('已观看');
  expect(playbackHistoryCaption('a', [{...row, positionMs: 0, completed: true}])).toBe('已观看');
  expect(playbackHistoryCaption('a', [{...row, positionMs: 0}])).toBe('未播放');
  expect(playbackHistoryCaption('a', [{...row, durationMs: NaN}])).toBe('');
  expect(playbackHistoryCaption('a', [{...row, updatedAtMs: NaN}])).toBe('');
  const history = [row, {...row, positionMs: 100, updatedAtMs: 2}];
  const before = JSON.stringify(history);
  expect(playbackHistoryCaption('a', history)).toBe('已观看');
  expect(JSON.stringify(history)).toBe(before);
});
