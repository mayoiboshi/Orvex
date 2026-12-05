import {HomeGlassButton} from '../ui/HomeGlassButton';
import {getOrvexTheme, orvexRadius, orvexType} from '../ui/designTokens';
import {SheetHeaderV2} from '../ui/V2Chrome';
import React, {useMemo, useRef, useState} from 'react';
import {Modal, Pressable, ScrollView, StyleSheet, Switch, Text, TextInput, View} from 'react-native';
import {useSafeAreaInsets} from 'react-native-safe-area-context';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {projectHomeModules, type HomeFilters, type HomeModule} from '../homepage/homeModules';
import type {ImportedMedia, PlaybackRecord} from '../media/libraryState';
import type {AnimeMetadataRecord} from '../metadata/animeModels';

type Props = {
  visible: boolean; onClose: () => void; modules: HomeModule[]; loaded: boolean; error: string | null;
  onSave: (modules: HomeModule[]) => Promise<boolean>; onRetry: () => void;
  media: ImportedMedia[]; history: PlaybackRecord[]; metadataRecords: Record<string, AnimeMetadataRecord>;
  dark: boolean; foreground: string; secondary: string; accent: string;
};
const initialFilters: HomeFilters = {source: 'all', type: 'all', watched: 'all'};

/** RN page-sheet with the app's native glass surface; not a custom native settings controller. */
export function HomeCustomizationSheet(props: Props) {
  if (!props.visible) return null;
  return <Editor key={props.loaded ? 'ready' : 'loading'} {...props} />;
}
function Editor({onClose, modules, loaded, error, onSave, onRetry, media, history, metadataRecords, dark, foreground, secondary, accent}: Props) {
  const insets = useSafeAreaInsets();
  const [draft, setDraft] = useState<HomeModule[]>(() => modules.map(item => ({...item, filters: item.filters ? {...item.filters} : undefined})));
  const [name, setName] = useState('');
  const [filters, setFilters] = useState<HomeFilters>(initialFilters);
  const [editing, setEditing] = useState<string | null>(null);
  const [formError, setFormError] = useState('');
  const [saving, setSaving] = useState(false);
  const savingRef = useRef(false);
  const idSequence = useRef(0);
  const count = useMemo(() => projectHomeModules(media, history, metadataRecords, [{id: 'preview', kind: 'smart', name: '预览', visible: true, filters}], 0)[0]?.total ?? 0, [media, history, metadataRecords, filters]);
  const close = () => {if (!savingRef.current) onClose();};
  const save = async () => {
    if (savingRef.current || !loaded) return;
    if (name.trim() || editing) {setFormError('请先添加或保存分类，或取消分类编辑，再保存首页。'); return;}
    savingRef.current = true; setSaving(true);
    try {if (await onSave(draft)) onClose();}
    catch {setFormError('保存失败，改动仍在此处，请重试。');}
    finally {savingRef.current = false; setSaving(false);}
  };
  const resetForm = () => {setName(''); setFilters(initialFilters); setEditing(null); setFormError('');};
  const add = () => {
    const title = name.trim();
    if (!title) {setFormError('请输入分类名称'); return;}
    if (!editing && draft.filter(item => item.kind === 'smart').length >= 12) {setFormError('最多添加 12 个智能分类'); return;}
    const id = editing ?? `custom-${Date.now()}-${++idSequence.current}`;
    const existing = draft.find(item => item.id === id);
    const item: HomeModule = {id, kind: 'smart', name: title, visible: existing?.visible ?? true, filters: {...filters}};
    setDraft(current => editing ? current.map(row => row.id === id ? item : row) : [...current, item]); resetForm();
  };
  const move = (index: number, direction: number) => setDraft(current => {
    const next = [...current]; const target = index + direction;
    if (target < 0 || target >= next.length) return current;
    [next[index], next[target]] = [next[target], next[index]]; return next;
  });
  const theme = getOrvexTheme(dark);
  const rootBackground = theme.canvas;
  const rowBackground = theme.surface;
  const unselectedBackground = 'transparent';
  const selectedBackground = theme.accentSoft;
  const dangerColor = theme.danger;
  const colors = {color: foreground};
  const muted = {color: secondary};
  const button = (label: string, onPress: () => void, disabled = false, danger = false) => <Pressable accessibilityRole="button" accessibilityLabel={label} accessibilityState={{disabled: disabled || saving}} disabled={disabled || saving} onPress={onPress} style={[s.button, (disabled || saving) && s.disabled]}><Text style={[s.buttonText, {color: danger ? dangerColor : accent}]}>{label.startsWith('上移') ? '↑' : label.startsWith('下移') ? '↓' : label.startsWith('编辑') ? '编辑' : label.startsWith('删除') ? '删除' : label}</Text></Pressable>;
  const choices = <K extends keyof HomeFilters>(key: K, title: string, values: [HomeFilters[K], string][]) => <View style={s.filter}><Text style={[s.label, colors]}>{title}</Text><View style={s.choices}>{values.map(([value, label]) => <Pressable key={value} accessibilityRole="radio" accessibilityLabel={`${title}：${label}`} accessibilityState={{selected: filters[key] === value, disabled: saving}} disabled={saving} onPress={() => setFilters(current => ({...current, [key]: value}))} style={[s.choice, {borderColor: filters[key] === value ? accent : secondary, backgroundColor: filters[key] === value ? selectedBackground : unselectedBackground}]}><Text style={[s.copy, colors]}>{label}</Text></Pressable>)}</View></View>;
  return <Modal visible animationType="slide" presentationStyle="pageSheet" allowSwipeDismissal={false} onRequestClose={close}>
    <View accessibilityViewIsModal style={[s.root, {backgroundColor: rootBackground, paddingTop: Math.max(insets.top, 12), paddingBottom: Math.max(insets.bottom, 12)}]}>
      <OrvexGlassSurface style={StyleSheet.absoluteFill} />
      <View style={{paddingTop: Math.max(insets.top, 12)}}>
        <SheetHeaderV2
          title="自定义首页"
          dark={dark}
          leftSlot={<HomeGlassButton label="取消" onPress={close} disabled={saving} dark={dark} tintColor={foreground} />}
          rightSlot={<HomeGlassButton label={saving ? '保存中…' : '保存首页'} onPress={save} disabled={!loaded || saving} dark={dark} tintColor={foreground} />}
        />
      </View>
      <ScrollView keyboardShouldPersistTaps="handled" keyboardDismissMode="interactive" automaticallyAdjustKeyboardInsets contentContainerStyle={s.content}>
        <Text style={[s.copy, muted]}>调整模块后保存首页。继续观看沿用设置中的开关；分类仅筛选内容，不移动或删除媒体。</Text>
        {error ? <View accessibilityRole="alert"><Text style={[s.copy, colors]}>{error}</Text>{!loaded ? button('重试读取首页设置', onRetry) : <Text style={[s.copy, muted]}>改动仍在此处，可再次点击保存首页。</Text>}</View> : null}
        {!loaded ? <Text style={[s.copy, muted]}>正在读取首页设置…</Text> : draft.map((module, index) => <View key={module.id} testID={`home-module-setting-${module.id}`} style={[s.row, {backgroundColor: rowBackground}]}>
          <View style={s.rowTitle}><Text style={[s.label, colors]}>{module.name}</Text><Text style={[s.hint, muted]}>{module.kind === 'smart' ? '智能分类' : module.kind === 'unwatched' ? '已添加但未开始' : '内置模块'}</Text></View>
          <Switch accessibilityLabel={`显示${module.name}`} value={module.visible} disabled={saving} onValueChange={visible => setDraft(current => current.map(item => item.id === module.id ? {...item, visible} : item))} />
          <View style={s.rowActions}>{button(`上移${module.name}`, () => move(index, -1), index === 0)}{button(`下移${module.name}`, () => move(index, 1), index === draft.length - 1)}{module.kind === 'smart' ? <>{button(`编辑${module.name}`, () => {setEditing(module.id); setName(module.name); setFilters(module.filters ?? initialFilters); setFormError('');})}{button(`删除${module.name}`, () => {setDraft(current => current.filter(item => item.id !== module.id)); if (editing === module.id) resetForm();}, false, true)}</> : null}</View>
        </View>)}
        {loaded ? <View style={s.form}>
          <Text accessibilityRole="header" style={[s.section, colors]}>{editing ? '编辑智能分类' : '添加智能分类'}</Text>
          <TextInput accessibilityLabel="分类名称" placeholder="例如：还没看的电影" placeholderTextColor={secondary} value={name} onChangeText={setName} maxLength={24} editable={!saving} style={[s.input, colors, {borderColor: secondary}]} />
          {choices('source', '来源', [['all', '全部来源'], ['file', '单文件导入'], ['folder', '文件夹来源']])}
          {choices('type', '类型', [['all', '全部类型'], ['movie', '电影'], ['series', '剧集'], ['unknown', '未知类型']])}
          {choices('watched', '观看状态', [['all', '全部状态'], ['unwatched', '未开始'], ['watching', '观看中'], ['completed', '已看完']])}
          <Text accessibilityLiveRegion="polite" testID="home-category-preview" style={[s.copy, colors]}>包含符合条件的视频：{count} 部作品</Text>
          <Text style={[s.hint, muted]}>多项条件同时满足。类型来自有效的 Bangumi 资料，未知内容不会按文件名猜测。</Text>
          {formError ? <Text accessibilityRole="alert" style={[s.copy, {color: dangerColor}]}>{formError}</Text> : null}
          <View style={s.rowActions}>{button(editing ? '保存分类修改' : '添加分类', add)}{button('取消分类编辑', resetForm)}</View>
        </View> : null}
      </ScrollView>
    </View>
  </Modal>;
}
const s = StyleSheet.create({root: {flex: 1}, content: {padding: 20, gap: 14, width: '100%', maxWidth: 760, alignSelf: 'center'}, copy: {...orvexType.footnote, lineHeight: 22}, hint: {...orvexType.caption, lineHeight: 18}, label: {...orvexType.callout, fontWeight: '600'}, row: {padding: 14, borderRadius: orvexRadius.m, flexDirection: 'row', alignItems: 'center', flexWrap: 'wrap', gap: 12}, rowTitle: {flex: 1, minWidth: 140}, rowActions: {width: '100%', flexDirection: 'row', flexWrap: 'wrap', gap: 4}, button: {minHeight: 44, paddingHorizontal: 12, paddingVertical: 12, justifyContent: 'center'}, buttonText: {...orvexType.footnote, fontWeight: '600'}, disabled: {opacity: 0.4}, form: {gap: 14, paddingTop: 16}, section: {...orvexType.title3, fontWeight: '700'}, input: {...orvexType.callout, borderWidth: StyleSheet.hairlineWidth, borderRadius: orvexRadius.s, padding: 14, minHeight: 48}, filter: {gap: 8}, choices: {flexDirection: 'row', flexWrap: 'wrap', gap: 8}, choice: {minHeight: 44, justifyContent: 'center', paddingHorizontal: 12, paddingVertical: 10, borderWidth: 1, borderRadius: orvexRadius.s}});
