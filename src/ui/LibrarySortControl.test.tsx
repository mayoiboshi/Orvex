import React from 'react';
import Renderer, {act} from 'react-test-renderer';
import {Host, Menu, Picker, Text} from '@expo/ui/swift-ui';
import {LibrarySortControl} from './LibrarySortControl.ios';
import {LibrarySortControl as Fallback} from './LibrarySortControlFallback';
import {OrvexGlassSurfaceProvider} from '../native/OrvexGlassSurface';

const base = () => ({sortField:'added' as const, sortDescending:true, onSortFieldChange:jest.fn(), onSortDirectionChange:jest.fn(), dark:true, foreground:'#EEE',secondary:'#AAA',accent:'#99F'});
test('single-tap native Menu owns two checked Picker groups, theme and active summary', async () => {
  const p=base();let r!:Renderer.ReactTestRenderer;
  await act(()=>{r=Renderer.create(<LibrarySortControl {...p}/>);});
  try {
    expect(r.root.findByType(Host).props.colorScheme).toBe('dark');
    const menu=r.root.findByType(Menu);
    expect(menu.props.onPrimaryAction).toBeUndefined();
    expect(menu.props.label).toBe('最近添加 · 降序');
    expect(menu.props.modifiers).toContainEqual({name:'accessibilityLabel',value:'排序：最近添加 · 降序'});
    const [field,direction]=r.root.findAllByType(Picker);
    expect(field.props.selection).toBe('added');expect(direction.props.selection).toBe('desc');
    expect(field.props.modifiers).toContainEqual({name:'pickerStyle',value:'inline'});
    expect(field.findAllByType(Text).map(t=>t.props.modifiers[0].value)).toEqual(['added','name']);
    await act(()=>{field.props.onSelectionChange('added');direction.props.onSelectionChange('desc');direction.props.onSelectionChange('bad');});
    expect(p.onSortFieldChange).not.toHaveBeenCalled();expect(p.onSortDirectionChange).not.toHaveBeenCalled();
    await act(()=>{field.props.onSelectionChange('name');direction.props.onSelectionChange('asc');});
    expect(p.onSortFieldChange).toHaveBeenCalledWith('name');expect(p.onSortDirectionChange).toHaveBeenCalledTimes(1);
    await act(()=>r.update(<LibrarySortControl {...p} sortField="name" sortDescending={false} dark={false}/>));
    expect(r.root.findByType(Menu).props.label).toBe('名称 · 升序');
    expect(r.root.findByType(Host).props.colorScheme).toBe('light');
  } finally {await act(()=>r.unmount());}
});
test('app reduced transparency uses opaque native trigger style', async () => {
  let r!:Renderer.ReactTestRenderer;await act(()=>{r=Renderer.create(<OrvexGlassSurfaceProvider dark reduceTransparency><LibrarySortControl {...base()}/></OrvexGlassSurfaceProvider>);});
  try {expect(r.root.findByType(Menu).props.modifiers).toContainEqual({name:'buttonStyle',value:'borderedProminent'});}
  finally {await act(()=>r.unmount());}
});
test('non-iOS retains the exact three original controls and callbacks without SwiftUI', async () => {
  const p=base();let r!:Renderer.ReactTestRenderer;await act(()=>{r=Renderer.create(<Fallback {...p}/>);});
  try {
    expect(r.root.findAllByType(Menu)).toHaveLength(0);
    const press=(label:string)=>r.root.findAllByProps({accessibilityLabel:label}).find(n=>typeof n.props.onPress==='function')!;
    expect(press('按最近添加排序').props.accessibilityState.selected).toBe(true);
    await act(()=>press('按名称排序').props.onPress());
    await act(()=>press('当前降序，切换为升序').props.onPress());
    expect(p.onSortFieldChange).toHaveBeenCalledWith('name');expect(p.onSortDirectionChange).toHaveBeenCalledTimes(1);
  } finally {await act(()=>r.unmount());}
});
