import React from 'react';
import ReactTestRenderer, {act} from 'react-test-renderer';
import {MediaCover, PrimaryButton} from './mediaComponents';
import {OrvexThumbnail} from '../native/OrvexThumbnail';

test('PrimaryButton invokes semantic callbacks without forwarding a touch event as media', async () => {
  const onPress = jest.fn();
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await act(() => { renderer = ReactTestRenderer.create(<PrimaryButton label="导入视频" accent="#FFF" onPress={onPress} />); });
  try {
    await act(() => renderer.root.findAllByProps({accessibilityLabel: '导入视频'}).find(node => typeof node.props.onPress === 'function')!.props.onPress({nativeEvent: {pageX: 1, pageY: 1}}));
    expect(onPress).toHaveBeenCalledWith();
  } finally { await act(() => renderer.unmount()); }
});


test('a referenced media cover forwards its authorized sources to the thumbnail implementation', async () => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await act(() => {renderer = ReactTestRenderer.create(<MediaCover media={{
    id:'00000000-0000-4000-8000-000000000001', name:'fixture.mkv',
    relativePath:'References/00000000-0000-4000-8000-000000000001', importedAtMs:1,
    sourceKind:'reference', fileGrant:'fixture-bookmark', fileIdentity:'v1:document:volume:8',
    folderGrant:'fixture-folder-bookmark', folderPath:'fixture.mkv',
  }} dark compact={false} thumbnailVisible />);});
  try {
    expect(renderer.root.findByType(OrvexThumbnail).props).toMatchObject({
      fileGrant:'fixture-bookmark', fileIdentity:'v1:document:volume:8',
      folderGrant:'fixture-folder-bookmark', folderPath:'fixture.mkv', visible:true,
    });
  } finally {await act(() => renderer.unmount());}
});
