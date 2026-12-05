import React, {useState} from 'react';
import {Alert, Modal, Pressable, ScrollView, StyleSheet, Switch, Text, TextInput, View} from 'react-native';

import type {SearchProtocol, SearchSourceConfig} from './downloadTypes';
import {
  ensureUniqueSearchSourceIds,
  isValidSourceUrlTemplate,
  parseCustomSourcesJson,
} from './searchSourceStore';
import {getOrvexTheme, orvexRadius, orvexSpace, orvexType} from '../ui/designTokens';
import {SheetButtonV2, SheetHeaderV2} from '../ui/V2Chrome';

type Props = {
  visible: boolean;
  dark: boolean;
  sources: SearchSourceConfig[];
  onSaveSources: (next: SearchSourceConfig[]) => Promise<SearchSourceConfig[]>;
  onResetDefaults: () => Promise<SearchSourceConfig[]>;
  onClose: () => void;
};

export function SearchSourcesModal({visible, dark, sources, onSaveSources, onResetDefaults, onClose}: Props) {
  const theme = getOrvexTheme(dark);
  const [name, setName] = useState('');
  const [protocol, setProtocol] = useState<SearchProtocol>('rss');
  const [urlTemplate, setUrlTemplate] = useState('');
  const [apiKey, setApiKey] = useState('');
  const [jsonImportText, setJsonImportText] = useState('');

  const toggleSource = (id: string, enabled: boolean) => {
    const next = sources.map(s => (s.id === id ? {...s, enabled} : s));
    onSaveSources(next).catch(() => undefined);
  };

  const removeCustomSource = (id: string) => {
    const next = sources.filter(s => s.id !== id);
    onSaveSources(next).catch(() => undefined);
  };

  const addSimpleSource = async () => {
    const cleanName = name.trim();
    const cleanUrl = urlTemplate.trim();
    if (!cleanName || !isValidSourceUrlTemplate(cleanUrl)) {
      Alert.alert('配置无效', '请填写名称与有效的 http(s) 检索模板（支持 {query} 占位符）');
      return;
    }
    const created: SearchSourceConfig = {
      id: `custom-${Date.now()}`,
      name: cleanName,
      protocol: protocol === 'custom-json' ? 'rss' : protocol,
      urlTemplate: cleanUrl,
      enabled: true,
      ...(protocol === 'torznab' && apiKey.trim() ? {apiKey: apiKey.trim()} : {}),
    };
    await onSaveSources([...sources, created]);
    setName('');
    setUrlTemplate('');
    setApiKey('');
  };

  const importJsonSources = async () => {
    const parsed = parseCustomSourcesJson(jsonImportText);
    if (!parsed.ok) {
      Alert.alert('导入失败', parsed.error);
      return;
    }
    const uniqueIncoming = ensureUniqueSearchSourceIds(parsed.sources, sources);
    await onSaveSources([...sources, ...uniqueIncoming]);
    setJsonImportText('');
    Alert.alert('已导入搜索源', `新增 ${uniqueIncoming.length} 条自定义源配置`);
  };

  return (
    <Modal visible={visible} animationType="slide" presentationStyle="pageSheet" onRequestClose={onClose}>
      <View style={[localStyles.container, {backgroundColor: theme.canvas}]}>
        <SheetHeaderV2
          title="搜索源管理"
          dark={dark}
          leftAction={{
            label: '恢复默认',
            accessibilityLabel: '恢复默认预设源',
            tone: 'danger',
            onPress: () => {onResetDefaults().catch(() => undefined);},
          }}
          rightAction={{label: '完成', accessibilityLabel: '完成搜索源设置', onPress: onClose}}
        />

        <ScrollView contentContainerStyle={localStyles.content} keyboardShouldPersistTaps="handled" keyboardDismissMode="interactive" automaticallyAdjustKeyboardInsets>
          <Text style={[localStyles.sectionTitle, {color: theme.labelSecondary}]}>已配置搜索源（可随时开关预设）</Text>
          {sources.map(src => (
            <View key={src.id} style={[localStyles.row, {backgroundColor: theme.surface, borderColor: theme.separator}]}>
              <View style={localStyles.rowInfo}>
                <Text style={[localStyles.rowTitle, {color: theme.label}]}>
                  {src.name} · {src.protocol.toUpperCase()}
                </Text>
                <Text numberOfLines={1} style={[localStyles.rowSub, {color: theme.labelSecondary}]}>{src.urlTemplate}</Text>
              </View>
              {!src.builtin ? (
                <Pressable accessibilityRole="button" accessibilityLabel={`删除源 ${src.name}`} onPress={() => removeCustomSource(src.id)} style={localStyles.delBtn}>
                  <Text style={[localStyles.delBtnText, {color: theme.danger}]}>删除</Text>
                </Pressable>
              ) : null}
              <Switch value={src.enabled} onValueChange={v => toggleSource(src.id, v)} />
            </View>
          ))}

          <Text style={[localStyles.sectionTitle, {color: theme.labelSecondary}]}>新增 RSS / Torznab (Jackett / Prowlarr)</Text>
          <View style={[localStyles.card, {backgroundColor: theme.surface}]}>
            <View style={localStyles.protoRow}>
              {(['rss', 'torznab'] as const).map(p => (
                <Pressable
                  key={p}
                  accessibilityRole="button"
                  onPress={() => setProtocol(p)}
                  style={[localStyles.protoPill, {backgroundColor: protocol === p ? theme.accentSoft : theme.fill}]}
                >
                  <Text style={[localStyles.protoPillText, {color: protocol === p ? theme.accent : theme.label}]}>
                    {p === 'rss' ? 'RSS / Atom' : 'Torznab API'}
                  </Text>
                </Pressable>
              ))}
            </View>
            <TextInput
              value={name}
              onChangeText={setName}
              placeholder="源名称（如 本地 Jackett）"
              placeholderTextColor={theme.labelTertiary}
              style={[localStyles.input, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
            />
            <TextInput
              value={urlTemplate}
              onChangeText={setUrlTemplate}
              placeholder="https://example.com/rss?q={query}"
              placeholderTextColor={theme.labelTertiary}
              autoCapitalize="none"
              autoCorrect={false}
              style={[localStyles.input, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
            />
            {protocol === 'torznab' ? (
              <TextInput
                value={apiKey}
                onChangeText={setApiKey}
                placeholder="Torznab API Key（可选）"
                placeholderTextColor={theme.labelTertiary}
                autoCapitalize="none"
                style={[localStyles.input, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
              />
            ) : null}
            <SheetButtonV2
              label="添加此源"
              accessibilityLabel="添加搜索源"
              dark={dark}
              onPress={() => {addSimpleSource().catch(() => undefined);}}
            />
          </View>

          <Text style={[localStyles.sectionTitle, {color: theme.labelSecondary}]}>导入自定义声明式 JSON 源（安全路径映射）</Text>
          <View style={[localStyles.card, {backgroundColor: theme.surface}]}>
            <TextInput
              value={jsonImportText}
              onChangeText={setJsonImportText}
              placeholder={'{"name":"AnimeAPI","protocol":"custom-json","urlTemplate":"https://...","jsonConfig":{"itemsPath":"items","titlePath":"title","downloadUrlPath":"magnet"}}'}
              placeholderTextColor={theme.labelTertiary}
              autoCapitalize="none"
              autoCorrect={false}
              multiline
              style={[localStyles.jsonArea, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
            />
            <SheetButtonV2
              label="校验并导入 JSON"
              accessibilityLabel="导入 JSON 搜索源"
              variant="secondary"
              dark={dark}
              onPress={() => {importJsonSources().catch(() => undefined);}}
            />
          </View>
        </ScrollView>
      </View>
    </Modal>
  );
}

const localStyles = StyleSheet.create({
  container: {flex: 1},
  content: {padding: orvexSpace[4], gap: orvexSpace[3], paddingBottom: orvexSpace[8]},
  sectionTitle: {...orvexType.caption, fontWeight: '600', marginTop: orvexSpace[2]},
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: orvexSpace[3],
    padding: orvexSpace[3],
    borderRadius: orvexRadius.m,
    borderWidth: 1,
  },
  rowInfo: {flex: 1, gap: 2},
  rowTitle: {...orvexType.footnote, fontWeight: '600'},
  rowSub: {...orvexType.caption},
  delBtn: {paddingHorizontal: 8, paddingVertical: 4},
  delBtnText: {...orvexType.caption, fontWeight: '600'},
  card: {padding: orvexSpace[4], borderRadius: orvexRadius.m, gap: orvexSpace[3]},
  protoRow: {flexDirection: 'row', gap: orvexSpace[2]},
  protoPill: {borderRadius: orvexRadius.capsule, paddingHorizontal: orvexSpace[3], paddingVertical: 6},
  protoPillText: {...orvexType.footnote, fontWeight: '600'},
  input: {
    ...orvexType.footnote,
    height: 40,
    borderRadius: orvexRadius.s,
    borderWidth: 1,
    paddingHorizontal: orvexSpace[3],
  },
  jsonArea: {
    ...orvexType.caption,
    minHeight: 88,
    borderRadius: orvexRadius.s,
    borderWidth: 1,
    padding: orvexSpace[3],
    textAlignVertical: 'top',
  },
});
