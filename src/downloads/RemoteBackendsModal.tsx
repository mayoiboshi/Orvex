import React, {useState} from 'react';
import {
  ActivityIndicator,
  Alert,
  Modal,
  Pressable,
  ScrollView,
  StyleSheet,
  Switch,
  Text,
  TextInput,
  View,
} from 'react-native';

import type {OpenListEntry, RemoteBackendConfig, RemoteBackendKind} from './downloadTypes';
import {formatByteSize} from './formatters';
import {isValidBackendBaseUrl} from './remoteBackendStore';
import {
  listOpenListDirectory,
  listOpenListOfflineTools,
  testRemoteBackendConnection,
} from './remoteRpcClient';
import {getOrvexTheme, orvexRadius, orvexSpace, orvexType} from '../ui/designTokens';
import {SheetButtonV2, SheetHeaderV2} from '../ui/V2Chrome';

type Props = {
  visible: boolean;
  dark: boolean;
  backends: RemoteBackendConfig[];
  dispatchTarget: string;
  onSelectDispatchTarget: (target: string) => void;
  onSaveBackends: (next: RemoteBackendConfig[]) => Promise<RemoteBackendConfig[]>;
  onPullOpenListFile: (backend: RemoteBackendConfig, entry: OpenListEntry) => Promise<void>;
  onClose: () => void;
};

const KIND_OPTIONS: Array<{kind: RemoteBackendKind; label: string}> = [
  {kind: 'openlist', label: 'OpenList 网盘'},
  {kind: 'aria2', label: 'aria2 RPC'},
  {kind: 'qbittorrent', label: 'qBittorrent'},
];

/** Manage remote aria2/qBittorrent/OpenList backends, dispatch target, and OpenList high-speed pull. */
export function RemoteBackendsModal({
  visible,
  dark,
  backends,
  dispatchTarget,
  onSelectDispatchTarget,
  onSaveBackends,
  onPullOpenListFile,
  onClose,
}: Props) {
  const theme = getOrvexTheme(dark);
  const [name, setName] = useState('');
  const [kind, setKind] = useState<RemoteBackendKind>('openlist');
  const [baseUrl, setBaseUrl] = useState('');
  const [username, setUsername] = useState('');
  const [secret, setSecret] = useState('');
  const [downloadDir, setDownloadDir] = useState('');
  const [offlineTool, setOfflineTool] = useState('');
  const [transportMode, setTransportMode] = useState<'proxy' | 'direct'>('proxy');
  const [probedTools, setProbedTools] = useState<string[]>([]);
  const [testingId, setTestingId] = useState<string | null>(null);

  const [browsingBackend, setBrowsingBackend] = useState<RemoteBackendConfig | null>(null);
  const [browsePath, setBrowsePath] = useState('/');
  const [browseEntries, setBrowseEntries] = useState<OpenListEntry[]>([]);
  const [browseLoading, setBrowseLoading] = useState(false);

  const openOpenListBrowser = async (backend: RemoteBackendConfig, path: string) => {
    setBrowsingBackend(backend);
    setBrowsePath(path);
    setBrowseLoading(true);
    try {
      const items = await listOpenListDirectory(backend, path);
      setBrowseEntries(items);
    } catch (err) {
      Alert.alert('读取网盘目录失败', err instanceof Error ? err.message : '请检查 OpenList 地址和凭据');
    } finally {
      setBrowseLoading(false);
    }
  };

  const addBackend = async () => {
    const cleanName = name.trim();
    const cleanUrl = baseUrl.trim().replace(/\/+$/, '');
    if (!cleanName || !isValidBackendBaseUrl(cleanUrl)) {
      Alert.alert('配置无效', '请填写名称与有效的 http:// 或 https:// 地址');
      return;
    }
    const created: RemoteBackendConfig = {
      id: `backend-${Date.now()}`,
      name: cleanName,
      kind,
      baseUrl: cleanUrl,
      enabled: true,
      ...(username.trim() ? {username: username.trim()} : {}),
      ...(secret.trim() ? {secret: secret.trim()} : {}),
      ...(downloadDir.trim() ? {downloadDir: downloadDir.trim()} : {}),
      ...(kind === 'openlist' && offlineTool.trim() ? {offlineTool: offlineTool.trim()} : {}),
      ...(kind === 'openlist' ? {transportMode} : {}),
    };
    await onSaveBackends([...backends, created]);
    setName('');
    setBaseUrl('');
    setUsername('');
    setSecret('');
    setDownloadDir('');
    setOfflineTool('');
    setProbedTools([]);
  };

  const testBackend = async (backend: RemoteBackendConfig) => {
    setTestingId(backend.id);
    try {
      const msg = await testRemoteBackendConnection(backend);
      if (backend.kind === 'openlist') {
        const tools = await listOpenListOfflineTools(backend, backend.downloadDir || '/').catch(() => []);
        if (tools.length > 0) {
          setProbedTools(tools);
          Alert.alert('连接成功', `${backend.name}: ${msg}\n可用离线工具：${tools.join('、')}`);
          return;
        }
      }
      Alert.alert('连接成功', `${backend.name}: ${msg}`);
    } catch (err) {
      Alert.alert('连接失败', err instanceof Error ? err.message : '无法连通远端服务');
    } finally {
      setTestingId(prev => (prev === backend.id ? null : prev));
    }
  };

  const toggleEnabled = (id: string, enabled: boolean) => {
    onSaveBackends(backends.map(b => (b.id === id ? {...b, enabled} : b))).catch(() => undefined);
  };

  const removeBackend = (id: string) => {
    onSaveBackends(backends.filter(b => b.id !== id)).catch(() => undefined);
  };

  const navigateUp = () => {
    if (!browsingBackend || browsePath === '/') return;
    const parts = browsePath.split('/').filter(Boolean);
    parts.pop();
    const nextPath = parts.length === 0 ? '/' : `/${parts.join('/')}`;
    openOpenListBrowser(browsingBackend, nextPath).catch(() => undefined);
  };

  return (
    <Modal visible={visible} animationType="slide" presentationStyle="pageSheet" onRequestClose={onClose}>
      <View style={[localStyles.container, {backgroundColor: theme.canvas}]}>
        <SheetHeaderV2
          title="远端后端与 OpenList 网盘"
          dark={dark}
          leftAction={{label: '完成', accessibilityLabel: '关闭后端与网盘面板', tone: 'accent', onPress: onClose}}
        />

        <ScrollView contentContainerStyle={localStyles.content} keyboardShouldPersistTaps="handled" keyboardDismissMode="interactive" automaticallyAdjustKeyboardInsets>
          <Text style={[localStyles.sectionTitle, {color: theme.labelSecondary}]}>当前新建任务发送目标</Text>
          <View style={[localStyles.card, {backgroundColor: theme.surface}]}>
            <View style={localStyles.targetRow}>
              <Pressable
                testID="dispatch-target-local"
                accessibilityRole="button"
                onPress={() => onSelectDispatchTarget('local')}
                style={[localStyles.targetPill, {backgroundColor: dispatchTarget === 'local' ? theme.accentSoft : theme.fill}]}
              >
                <Text style={[localStyles.targetText, {color: dispatchTarget === 'local' ? theme.accent : theme.label}]}>
                  本机多引擎（BT / 多线程 HTTP / HLS）
                </Text>
              </Pressable>
              {backends.filter(b => b.enabled).map(b => (
                <Pressable
                  key={b.id}
                  testID={`dispatch-target-${b.id}`}
                  accessibilityRole="button"
                  onPress={() => onSelectDispatchTarget(b.id)}
                  style={[localStyles.targetPill, {backgroundColor: dispatchTarget === b.id ? theme.accentSoft : theme.fill}]}
                >
                  <Text style={[localStyles.targetText, {color: dispatchTarget === b.id ? theme.accent : theme.label}]}>
                    {b.kind === 'openlist' || b.kind === 'thunder' ? `云离线 · ${b.name}` : `远端 · ${b.name}`}
                  </Text>
                </Pressable>
              ))}
            </View>
          </View>

          {browsingBackend ? (
            <View style={[localStyles.card, {backgroundColor: theme.surface}]}>
              <View style={localStyles.browserHeader}>
                <Text numberOfLines={1} style={[localStyles.rowTitle, {color: theme.label}]}>
                  {browsingBackend.name} · {browsePath}
                </Text>
                <View style={localStyles.browserBtns}>
                  {browsePath !== '/' ? (
                    <Pressable accessibilityRole="button" onPress={navigateUp} style={[localStyles.smallBtn, {backgroundColor: theme.fill}]}>
                      <Text style={[localStyles.smallBtnText, {color: theme.label}]}>上一级</Text>
                    </Pressable>
                  ) : null}
                  <Pressable accessibilityRole="button" onPress={() => setBrowsingBackend(null)} style={[localStyles.smallBtn, {backgroundColor: theme.fill}]}>
                    <Text style={[localStyles.smallBtnText, {color: theme.labelSecondary}]}>收起</Text>
                  </Pressable>
                </View>
              </View>
              {browseLoading ? (
                <ActivityIndicator color={theme.accent} />
              ) : browseEntries.length === 0 ? (
                <Text style={[localStyles.rowSub, {color: theme.labelSecondary}]}>此目录下暂无文件</Text>
              ) : (
                browseEntries.map(entry => (
                  <View key={entry.path} style={[localStyles.entryRow, {borderTopColor: theme.separator}]}>
                    <View style={localStyles.rowInfo}>
                      <Text numberOfLines={1} style={[localStyles.entryName, {color: theme.label}]}>
                        {entry.isDir ? `📁 ${entry.name}` : entry.name}
                      </Text>
                      {!entry.isDir ? (
                        <Text style={[localStyles.rowSub, {color: theme.labelSecondary}]}>{formatByteSize(entry.size)}</Text>
                      ) : null}
                    </View>
                    {entry.isDir ? (
                      <Pressable
                        accessibilityRole="button"
                        onPress={() => {
                          openOpenListBrowser(browsingBackend, entry.path).catch(() => undefined);
                        }}
                        style={[localStyles.smallBtn, {backgroundColor: theme.fill}]}
                      >
                        <Text style={[localStyles.smallBtnText, {color: theme.label}]}>打开</Text>
                      </Pressable>
                    ) : (
                      <Pressable
                        accessibilityRole="button"
                        accessibilityLabel={`高速下载 ${entry.name}`}
                        onPress={() => {
                          onPullOpenListFile(browsingBackend, entry).catch(() => undefined);
                        }}
                        style={[localStyles.smallBtn, {backgroundColor: theme.accent}]}
                      >
                        <Text style={[localStyles.smallBtnText, {color: theme.onAccent}]}>高速下载</Text>
                      </Pressable>
                    )}
                  </View>
                ))
              )}
            </View>
          ) : null}

          <Text style={[localStyles.sectionTitle, {color: theme.labelSecondary}]}>已配置的后端列表</Text>
          {backends.length === 0 ? (
            <View style={[localStyles.card, {backgroundColor: theme.surface}]}>
              <Text style={[localStyles.rowSub, {color: theme.labelSecondary}]}>
                尚未配置远端服务；可添加家里的 NAS（aria2 / qBittorrent）推送离线下载，或挂载 OpenList 网盘用本机多线程 HTTP 全速拉取。
              </Text>
            </View>
          ) : (
            backends.map(b => (
              <View key={b.id} style={[localStyles.card, {backgroundColor: theme.surface}]}>
                <View style={localStyles.backendTop}>
                  <View style={localStyles.rowInfo}>
                    <Text style={[localStyles.rowTitle, {color: theme.label}]}>
                      {b.name} · {b.kind === 'thunder' ? '迅雷云盘（已同步）' : b.kind.toUpperCase()}
                      {b.kind === 'openlist' && b.offlineTool ? ` (${b.offlineTool})` : ''}
                    </Text>
                    <Text numberOfLines={1} style={[localStyles.rowSub, {color: theme.labelSecondary}]}>
                      {b.kind === 'thunder' ? '同步自「媒体库 → 远程媒体与网盘」（支持直投云离线）' : b.baseUrl}
                    </Text>
                  </View>
                  {b.kind !== 'thunder' ? (
                    <Switch value={b.enabled} onValueChange={v => toggleEnabled(b.id, v)} />
                  ) : null}
                </View>
                <View style={localStyles.backendActions}>
                  <Pressable
                    accessibilityRole="button"
                    onPress={() => {
                      testBackend(b).catch(() => undefined);
                    }}
                    style={[localStyles.smallBtn, {backgroundColor: theme.fill}]}
                  >
                    <Text style={[localStyles.smallBtnText, {color: theme.label}]}>
                      {testingId === b.id ? '测试中…' : '测速连通'}
                    </Text>
                  </Pressable>
                  {b.kind === 'openlist' ? (
                    <Pressable
                      accessibilityRole="button"
                      onPress={() => {
                        openOpenListBrowser(b, '/').catch(() => undefined);
                      }}
                      style={[localStyles.smallBtn, {backgroundColor: theme.accentSoft}]}
                    >
                      <Text style={[localStyles.smallBtnText, {color: theme.accent}]}>浏览网盘并拉取</Text>
                    </Pressable>
                  ) : null}
                  {b.kind !== 'thunder' ? (
                    <Pressable
                      accessibilityRole="button"
                      onPress={() => removeBackend(b.id)}
                      style={[localStyles.smallBtn, {backgroundColor: theme.dangerSoft}]}
                    >
                      <Text style={[localStyles.smallBtnText, {color: theme.danger}]}>删除</Text>
                    </Pressable>
                  ) : null}
                </View>
              </View>
            ))
          )}

          <Text style={[localStyles.sectionTitle, {color: theme.labelSecondary}]}>添加新后端（OpenList / aria2 / qBittorrent）</Text>
          <View style={[localStyles.card, {backgroundColor: theme.surface}]}>
            <View style={localStyles.targetRow}>
              {KIND_OPTIONS.map(opt => (
                <Pressable
                  key={opt.kind}
                  accessibilityRole="button"
                  onPress={() => setKind(opt.kind)}
                  style={[localStyles.targetPill, {backgroundColor: kind === opt.kind ? theme.accentSoft : theme.fill}]}
                >
                  <Text style={[localStyles.targetText, {color: kind === opt.kind ? theme.accent : theme.label}]}>
                    {opt.label}
                  </Text>
                </Pressable>
              ))}
            </View>
            <TextInput
              value={name}
              onChangeText={setName}
              placeholder="名称（例如 家里 NAS / OpenList）"
              placeholderTextColor={theme.labelTertiary}
              style={[localStyles.input, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
            />
            <TextInput
              value={baseUrl}
              onChangeText={setBaseUrl}
              placeholder={
                kind === 'aria2'
                  ? 'http://192.168.1.10:6800/jsonrpc'
                  : kind === 'qbittorrent'
                    ? 'http://192.168.1.10:8080'
                    : 'https://pan.example.com'
              }
              placeholderTextColor={theme.labelTertiary}
              autoCapitalize="none"
              autoCorrect={false}
              style={[localStyles.input, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
            />
            {kind !== 'aria2' ? (
              <TextInput
                value={username}
                onChangeText={setUsername}
                placeholder={kind === 'openlist' ? '用户名（如填写下方永久 Token 可留空）' : 'WebUI 用户名'}
                placeholderTextColor={theme.labelTertiary}
                autoCapitalize="none"
                style={[localStyles.input, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
              />
            ) : null}
            <TextInput
              value={secret}
              onChangeText={setSecret}
              placeholder={
                kind === 'aria2'
                  ? 'RPC Secret 密钥（可选）'
                  : kind === 'openlist'
                    ? 'OpenList API Token 或登录密码'
                    : 'WebUI 密码'
              }
              placeholderTextColor={theme.labelTertiary}
              autoCapitalize="none"
              secureTextEntry
              style={[localStyles.input, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
            />
            <TextInput
              value={downloadDir}
              onChangeText={setDownloadDir}
              placeholder={kind === 'openlist' ? '离线默认保存目录（如 /迅雷云盘）' : '远端保存路径（可选）'}
              placeholderTextColor={theme.labelTertiary}
              autoCapitalize="none"
              style={[localStyles.input, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
            />
            {kind === 'openlist' ? (
              <>
                <View style={localStyles.targetRow}>
                  {([
                    {value: 'proxy', label: '优先 /p 代理拉取（迅雷推荐）'},
                    {value: 'direct', label: '直链 raw_url'},
                  ] as const).map(opt => (
                    <Pressable
                      key={opt.value}
                      accessibilityRole="button"
                      onPress={() => setTransportMode(opt.value)}
                      style={[
                        localStyles.targetPill,
                        {backgroundColor: transportMode === opt.value ? theme.accentSoft : theme.fill},
                      ]}
                    >
                      <Text
                        style={[
                          localStyles.targetText,
                          {color: transportMode === opt.value ? theme.accent : theme.label},
                        ]}
                      >
                        {opt.label}
                      </Text>
                    </Pressable>
                  ))}
                </View>
                <TextInput
                  value={offlineTool}
                  onChangeText={setOfflineTool}
                  placeholder="离线工具（留空自动探测，如 Thunder / ThunderBrowser / aria2）"
                  placeholderTextColor={theme.labelTertiary}
                  autoCapitalize="none"
                  style={[localStyles.input, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
                />
                <View style={localStyles.targetRow}>
                  {(probedTools.length > 0 ? probedTools : ['Thunder', 'ThunderBrowser', 'ThunderX', 'aria2']).map(t => (
                    <Pressable
                      key={t}
                      accessibilityRole="button"
                      onPress={() => setOfflineTool(t)}
                      style={[
                        localStyles.targetPill,
                        {backgroundColor: offlineTool === t ? theme.accentSoft : theme.fill},
                      ]}
                    >
                      <Text style={[localStyles.targetText, {color: offlineTool === t ? theme.accent : theme.label}]}>
                        {t}
                      </Text>
                    </Pressable>
                  ))}
                </View>
              </>
            ) : null}
            <SheetButtonV2
              label="添加并启用"
              accessibilityLabel="保存远端后端"
              dark={dark}
              onPress={() => {
                addBackend().catch(() => undefined);
              }}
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
  sectionTitle: {...orvexType.caption, fontWeight: '600', marginTop: orvexSpace[1]},
  card: {padding: orvexSpace[3], borderRadius: orvexRadius.m, gap: orvexSpace[2]},
  targetRow: {flexDirection: 'row', flexWrap: 'wrap', gap: 8},
  targetPill: {borderRadius: orvexRadius.capsule, paddingHorizontal: 12, paddingVertical: 7},
  targetText: {...orvexType.caption, fontWeight: '600'},
  browserHeader: {flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 8},
  browserBtns: {flexDirection: 'row', gap: 6},
  entryRow: {flexDirection: 'row', alignItems: 'center', gap: 10, borderTopWidth: 1, paddingTop: 8},
  entryName: {...orvexType.footnote, fontWeight: '500'},
  backendTop: {flexDirection: 'row', alignItems: 'center', gap: 10},
  backendActions: {flexDirection: 'row', flexWrap: 'wrap', gap: 8},
  rowInfo: {flex: 1, gap: 2},
  rowTitle: {...orvexType.footnote, fontWeight: '600'},
  rowSub: {...orvexType.caption, lineHeight: 17},
  smallBtn: {borderRadius: orvexRadius.capsule, paddingHorizontal: 11, paddingVertical: 6},
  smallBtnText: {...orvexType.caption, fontWeight: '600'},
  input: {
    ...orvexType.footnote,
    height: 40,
    borderRadius: orvexRadius.s,
    borderWidth: 1,
    paddingHorizontal: orvexSpace[3],
  },
});
