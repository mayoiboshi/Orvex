import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import {Image, StyleSheet} from 'react-native';
import {LibraryWorkArtwork, workArtworkPalettes, workArtworkSlot} from '../src/ui/LibraryWorkArtwork';
import {MediaCover} from '../src/ui/mediaComponents';
import {OrvexThumbnail} from '../src/native/OrvexThumbnail';

const media = {id: 'video-1', name: 'Show E01.mkv', relativePath: 'Imports/video-1/Show.mkv', importedAtMs: 1};
test('work artwork has several stable palettes independent of ordering', () => {
  const keys = Array.from({length: 16}, (_, i) => `local-episodes:Show${i}`);
  expect(new Set(keys.map(workArtworkSlot)).size).toBe(4);
  const slots = new Map(keys.map(key => [key, workArtworkSlot(key)]));
  for (const key of [...keys].reverse()) expect(workArtworkSlot(key)).toBe(slots.get(key));
  expect(workArtworkPalettes).toHaveLength(4);
});
test('Library Works fallback uses same work key for grid/list and never requests thumbnails or poster', async () => {
  let tree!: TestRenderer.ReactTestRenderer;
  await act(async () => {tree = TestRenderer.create(<MediaCover media={media} dark compact={false} poster defaultWorkCover workCoverKey="local-episodes:Show" thumbnailVisible posterUri="https://lain.bgm.tv/pic/cover.jpg" />);});
  const background = () => StyleSheet.flatten(tree.root.findAllByProps({testID: 'library-default-work-cover'}).find(node => typeof node.type === 'string')!.props.style).backgroundImage;
  const grid = background();
  expect(grid).toContain('linear-gradient(135deg');
  expect(tree.root.findAllByType(OrvexThumbnail)).toHaveLength(0);
  expect(tree.root.findAllByType(Image)).toHaveLength(0);
  await act(async () => {tree.update(<MediaCover media={{...media, id: 'different-representative'}} dark={false} compact rowPoster defaultWorkCover workCoverKey="local-episodes:Show" thumbnailVisible />);});
  expect(background()).toBe(grid);
  expect(tree.root.findByType(LibraryWorkArtwork).props.compact).toBe(true);
  await act(async () => {tree.update(<MediaCover media={media} dark compact={false} thumbnailVisible />);});
  expect(tree.root.findAllByType(LibraryWorkArtwork)).toHaveLength(0);
  expect(tree.root.findAllByType(OrvexThumbnail)).toHaveLength(1);
  await act(async () => {tree.update(<MediaCover media={media} dark compact={false} poster thumbnailVisible posterUri="https://lain.bgm.tv/pic/cover.jpg" />);});
  expect(tree.root.findAllByType(LibraryWorkArtwork)).toHaveLength(0);
  expect(tree.root.findByType(Image).props.source).toEqual({uri: 'https://lain.bgm.tv/pic/cover.jpg'});
  await act(async () => {tree.unmount();});
});
