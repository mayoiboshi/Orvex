import React from 'react';
import Renderer, {act} from 'react-test-renderer';
import {Modal} from 'react-native';
import {HomeCustomizationSheet} from './HomeCustomizationSheet';
import {defaultHomeModules, type HomeModule} from '../homepage/homeModules';

jest.mock('react-native-safe-area-context', () => ({useSafeAreaInsets: () => ({top: 0, bottom: 34, left: 0, right: 0})}));

const base = () => ({visible: true, onClose: jest.fn(), modules: defaultHomeModules(), loaded: true, error: '', onSave: jest.fn(async (_modules: HomeModule[]) => true), onRetry: jest.fn(), media: [], history: [], metadataRecords: {}, dark: true, foreground: '#FFF', secondary: '#AAA', accent: '#91B5FF'});
const find = (r: Renderer.ReactTestRenderer, label: string, handler = 'onPress') => r.root.findAllByProps({accessibilityLabel: label}).find(node => typeof node.props[handler] === 'function')!;
const press = async (r: Renderer.ReactTestRenderer, label: string) => {await act(async () => {await find(r, label).props.onPress();});};

test('visibility and order remain drafts until save; cancel and system dismissal never write', async () => {
  const props = base(); let r!: Renderer.ReactTestRenderer;
  await act(async () => {r = Renderer.create(<HomeCustomizationSheet {...props} />);});
  try {
    await act(() => find(r, '显示最近添加', 'onValueChange').props.onValueChange(false));
    await press(r, '下移最近添加');
    expect(props.onSave).not.toHaveBeenCalled();
    await press(r, '取消'); expect(props.onClose).toHaveBeenCalledTimes(1);
    await act(() => r.root.findByType(Modal).props.onRequestClose());
    expect(props.onClose).toHaveBeenCalledTimes(2); expect(props.onSave).not.toHaveBeenCalled();
    await press(r, '保存首页');
    const saved = props.onSave.mock.calls[0][0];
    expect(saved[1].kind).toBe('added'); expect(saved[1].visible).toBe(false);
  } finally {await act(() => r.unmount());}
});

test('smart category add/edit/delete are only rule drafts and preview uses real available records', async () => {
  const props = base(); let r!: Renderer.ReactTestRenderer;
  await act(async () => {r = Renderer.create(<HomeCustomizationSheet {...props} />);});
  try {
    await act(() => find(r, '分类名称', 'onChangeText').props.onChangeText('待看电影'));
    await press(r, '来源：单文件导入'); await press(r, '类型：电影'); await press(r, '观看状态：未开始');
    expect(JSON.stringify(r.root.findAllByProps({testID: 'home-category-preview'})[0].props.children)).toContain('0');
    await press(r, '添加分类'); expect(props.onSave).not.toHaveBeenCalled();
    await press(r, '编辑待看电影');
    await act(() => find(r, '分类名称', 'onChangeText').props.onChangeText('新分类名'));
    await press(r, '保存分类修改');
    await press(r, '保存首页');
    expect(props.onSave.mock.calls[0][0]).toEqual(expect.arrayContaining([expect.objectContaining({kind: 'smart', name: '新分类名', filters: {source: 'file', type: 'movie', watched: 'unwatched'}})]));
    await press(r, '删除新分类名'); await press(r, '保存首页');
    expect(props.onSave.mock.calls[1][0]).toHaveLength(4);
  } finally {await act(() => r.unmount());}
});

test('failed save keeps sheet open and same draft can be retried', async () => {
  const props = base(); props.onSave.mockResolvedValueOnce(false);
  let r!: Renderer.ReactTestRenderer;
  await act(async () => {r = Renderer.create(<HomeCustomizationSheet {...props} />);});
  try {
    await act(() => find(r, '显示最近添加', 'onValueChange').props.onValueChange(false));
    await press(r, '保存首页'); expect(props.onClose).not.toHaveBeenCalled();
    await press(r, '保存首页'); expect(props.onClose).toHaveBeenCalledTimes(1);
    expect(props.onSave.mock.calls[0][0]).toEqual(props.onSave.mock.calls[1][0]);
  } finally {await act(() => r.unmount());}
});

test('reopen discards cancelled draft and loading prevents writing default over saved preferences', async () => {
  const props = base(); let r!: Renderer.ReactTestRenderer;
  await act(async () => {r = Renderer.create(<HomeCustomizationSheet {...props} loaded={false} />);});
  try {
    expect(find(r, '保存首页').props.disabled).toBe(true);
    const modules = defaultHomeModules().map(item => ({...item, visible: false}));
    await act(() => r.update(<HomeCustomizationSheet {...props} modules={modules} />));
    expect(find(r, '显示最近添加', 'onValueChange').props.value).toBe(false);
    await act(() => find(r, '显示最近添加', 'onValueChange').props.onValueChange(true));
    await act(() => r.update(<HomeCustomizationSheet {...props} modules={modules} visible={false} />));
    await act(() => r.update(<HomeCustomizationSheet {...props} modules={modules} visible />));
    expect(find(r, '显示最近添加', 'onValueChange').props.value).toBe(false);
    expect(props.onSave).not.toHaveBeenCalled();
  } finally {await act(() => r.unmount());}
});


test('pending save blocks duplicate taps and dismissal; rejected promise permits retry', async () => {
  const props = base(); let resolve!: (value: boolean) => void;
  props.onSave.mockImplementationOnce(() => new Promise<boolean>(done => {resolve = done;}));
  let r!: Renderer.ReactTestRenderer;
  await act(async () => {r = Renderer.create(<HomeCustomizationSheet {...props} />);});
  try {
    const handler = find(r, '保存首页').props.onPress;
    await act(async () => {handler(); handler();});
    expect(props.onSave).toHaveBeenCalledTimes(1);
    await act(() => r.root.findByType(Modal).props.onRequestClose());
    expect(props.onClose).not.toHaveBeenCalled();
    await act(async () => {resolve(false);});
    props.onSave.mockRejectedValueOnce(new Error('storage failed'));
    await press(r, '保存首页');
    expect(props.onClose).not.toHaveBeenCalled();
    expect(JSON.stringify(r.toJSON())).toContain('保存失败，改动仍在此处，请重试。');
    await press(r, '保存首页'); expect(props.onClose).toHaveBeenCalledTimes(1);
  } finally {await act(() => r.unmount());}
});
