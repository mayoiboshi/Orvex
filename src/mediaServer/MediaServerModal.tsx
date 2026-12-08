import React, {useEffect, useState} from 'react';
import {
  ActivityIndicator,
  Modal,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
} from 'react-native';
import {useSafeAreaInsets} from 'react-native-safe-area-context';
import type {RemoteBackendConfig} from '../downloads/downloadTypes';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {orvexDarkPalette, orvexLightPalette, orvexRadius, orvexType} from '../ui/designTokens';
import type {MediaServerKind, OpenListTransportMode} from './mediaServerTypes';
import {
  authorizeThunder,
  clearThunderSession,
  isThunderAuthSupported,
} from './thunderAuthBridge';
import {serializeThunderCredentials, THUNDER_API_BASE} from './thunderClient';
import type {MediaServersController} from './useMediaServers';

type Props = {
  visible: boolean;
  controller: MediaServersController;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onClose: () => void;
};

const KIND_LABELS: Record<MediaServerKind, string> = {
  emby: 'Emby',
  jellyfin: 'Jellyfin',
  openlist: 'OpenList',
  webdav: 'WebDAV',
  thunder: '迅雷云盘',
};

export function MediaServerModal({
  visible,
  controller,
  dark,
  foreground,
  secondary,
  accent,
  onClose,
}: Props) {
  const insets = useSafeAreaInsets();
  const [kind, setKind] = useState<MediaServerKind>('emby');
  const [name, setName] = useState('');
  const [baseUrl, setBaseUrl] = useState('');
  const [authMode, setAuthMode] = useState<'password' | 'apiKey' | 'token'>('password');
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [apiKey, setApiKey] = useState('');
  const [rootPath, setRootPath] = useState('/');
  const [transportMode, setTransportMode] = useState<OpenListTransportMode>('proxy');
  const [offlineTool, setOfflineTool] = useState('');
  const [detectedOfflineTools, setDetectedOfflineTools] = useState<string[]>([]);
  const [exploreOpenListBackends, setExploreOpenListBackends] = useState<RemoteBackendConfig[]>([]);
  const [busy, setBusy] = useState(false);
  const [statusMessage, setStatusMessage] = useState('');
  const [errorMessage, setErrorMessage] = useState('');

  useEffect(() => {
    if (!visible) return;
    setErrorMessage('');
    setStatusMessage('');
    if (typeof controller.listExploreOpenListBackends === 'function') {
      controller
        .listExploreOpenListBackends()
        .then(list => setExploreOpenListBackends(list))
        .catch(() => setExploreOpenListBackends([]));
    }
  }, [controller, visible]);

  function handleSelectKind(nextKind: MediaServerKind) {
    setKind(nextKind);
    setErrorMessage('');
    setStatusMessage('');
    setDetectedOfflineTools([]);
    if (nextKind === 'openlist') {
      setAuthMode(prev => (prev === 'apiKey' ? 'token' : prev));
      setTransportMode('proxy');
    } else if (nextKind === 'webdav') {
      setAuthMode('password');
    } else if (nextKind === 'thunder') {
      setAuthMode('token');
    } else {
      setAuthMode(prev => (prev === 'token' ? 'apiKey' : prev));
    }
  }

  function handleImportFromExplore(backend: RemoteBackendConfig) {
    setKind('openlist');
    setName(backend.name);
    setBaseUrl(backend.baseUrl);
    setUsername(backend.username ?? '');
    if (backend.username) {
      setAuthMode('password');
      setPassword(backend.secret ?? '');
      setApiKey('');
    } else {
      setAuthMode('token');
      setApiKey(backend.secret ?? '');
      setPassword('');
    }
    setRootPath(backend.downloadDir || '/');
    setTransportMode(backend.transportMode ?? 'proxy');
    setOfflineTool(backend.offlineTool ?? '');
    setStatusMessage(`已从探索页导入「${backend.name}」（保存后凭据写入系统 Keychain）`);
    setErrorMessage('');
  }

  async function handleTest() {
    setBusy(true);
    setErrorMessage('');
    setStatusMessage('');
    try {
      const info =
        kind === 'openlist' || kind === 'webdav'
          ? await controller.testConnection({
              kind,
              baseUrl,
              username,
              password,
              apiKey,
              authMode,
              rootPath,
            })
          : await controller.testConnection(baseUrl);
      if (info.detectedKind) setKind(info.detectedKind);
      if (!name.trim() && info.serverName) setName(info.serverName);
      if (info.offlineTools && info.offlineTools.length > 0) {
        setDetectedOfflineTools(info.offlineTools);
        if (!offlineTool) setOfflineTool(info.offlineTools[0]);
      }
      const toolNote =
        info.offlineTools && info.offlineTools.length > 0
          ? ` · 离线工具: ${info.offlineTools.join(', ')}`
          : '';
      setStatusMessage(
        `连接成功：${info.serverName}${info.version ? ` (${info.version})` : ''}${toolNote}`,
      );
    } catch (error) {
      setErrorMessage(error instanceof Error ? error.message : '连接测试失败。');
    } finally {
      setBusy(false);
    }
  }

  async function handleSave() {
    setBusy(true);
    setErrorMessage('');
    setStatusMessage('');
    try {
      const saved = await controller.addOrUpdateServer({
        kind,
        name,
        baseUrl,
        authMode,
        username,
        password,
        apiKey,
        rootPath,
        transportMode,
        offlineTool,
      });
      setStatusMessage(`已添加「${saved.name}」（凭据已安全写入系统 Keychain）`);
      setName('');
      setBaseUrl('');
      setUsername('');
      setPassword('');
      setApiKey('');
      setRootPath('/');
      setOfflineTool('');
      setDetectedOfflineTools([]);
    } catch (error) {
      setErrorMessage(error instanceof Error ? error.message : '保存服务器失败。');
    } finally {
      setBusy(false);
    }
  }

  async function handleThunderLoginAndSave() {
    setBusy(true);
    setErrorMessage('');
    setStatusMessage('');
    try {
      const session = await authorizeThunder();
      const serialized = serializeThunderCredentials(session);
      const saved = await controller.addOrUpdateServer({
        kind: 'thunder',
        name: name.trim() || '迅雷云盘',
        baseUrl: THUNDER_API_BASE,
        authMode: 'token',
        apiKey: serialized,
        rootPath: '/',
      });
      setStatusMessage(`已登录并添加「${saved.name}」（授权凭据已安全写入系统 Keychain）`);
      setName('');
    } catch (error) {
      setErrorMessage(error instanceof Error ? error.message : '迅雷授权登录失败。');
    } finally {
      setBusy(false);
    }
  }

  async function handleReauthorizeThunder(serverId: string) {
    if (typeof controller.reauthorizeThunderServer !== 'function') return;
    setBusy(true);
    setErrorMessage('');
    setStatusMessage('');
    try {
      await controller.reauthorizeThunderServer(serverId);
      setStatusMessage('已刷新迅雷云盘授权凭据。');
    } catch (error) {
      setErrorMessage(error instanceof Error ? error.message : '刷新迅雷授权失败。');
    } finally {
      setBusy(false);
    }
  }

  function statusLabel(serverId: string, enabled: boolean, serverKind: MediaServerKind, mode?: OpenListTransportMode): string {
    if (!enabled) return '已停用';
    const state = controller.runtimeById[serverId];
    if (!state || state.status === 'idle') return '已保存';
    if (state.status === 'syncing') return '正在连接…';
    if (state.status === 'online') {
      if (serverKind === 'openlist') {
        return `在线 · ${mode === 'direct' ? 'raw_url 直链' : '/p 代理流'}`;
      }
      if (serverKind === 'webdav') return '在线 · WebDAV';
      if (serverKind === 'thunder') return '在线 · 迅雷直连';
      return `在线${state.serverVersion ? ` · ${state.serverVersion}` : ''}`;
    }
    if (state.status === 'unauthorized') return '认证已失效，请重新登录';
    return state.error ? `离线 · ${state.error}` : '连接异常';
  }

  const isOpenList = kind === 'openlist';
  const isWebdav = kind === 'webdav';
  const isThunder = kind === 'thunder';
  const isEmbyOrJf = kind === 'emby' || kind === 'jellyfin';

  return (
    <Modal
      animationType="slide"
      presentationStyle="pageSheet"
      visible={visible}
      onRequestClose={onClose}
    >
      <View
        style={[
          styles.root,
          dark ? styles.rootDark : styles.rootLight,
          {paddingBottom: Math.max(insets.bottom, 12)},
        ]}
      >
        <OrvexGlassSurface style={StyleSheet.absoluteFill} />
        <View style={[styles.header, {paddingTop: Math.max(insets.top, 12)}]}>
          <Text accessibilityRole="header" style={[styles.title, {color: foreground}]}>
            远程媒体与网盘
          </Text>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="关闭媒体服务器管理"
            onPress={onClose}
            style={styles.done}
          >
            <Text style={[styles.doneText, {color: accent}]}>完成</Text>
          </Pressable>
        </View>

        <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled" keyboardDismissMode="interactive" automaticallyAdjustKeyboardInsets>
          <Text style={[styles.caption, {color: secondary}]}>
            支持 Emby / Jellyfin、迅雷云盘直连、OpenList 与 WebDAV 原画流播。凭据统一存于 iOS Keychain，清空本地记录不会影响远端配置。
          </Text>

          {controller.storageWarning ? (
            <Text accessibilityRole="alert" style={[styles.error, dark ? styles.errorDark : styles.errorLight]}>
              {controller.storageWarning.message}
            </Text>
          ) : null}

          {controller.servers.length > 0 ? (
            <View style={styles.sectionBlock}>
              <Text style={[styles.sectionTitle, {color: foreground}]}>已添加来源</Text>
              {controller.servers.map(server => (
                <View
                  key={server.id}
                  style={[styles.serverCard, dark ? styles.cardDark : styles.cardLight]}
                >
                  <View style={styles.serverInfo}>
                    <Text style={[styles.serverName, {color: foreground}]}>
                      [{KIND_LABELS[server.kind]}] {server.name}
                    </Text>
                    <Text numberOfLines={1} style={[styles.caption, {color: secondary}]}>
                      {server.baseUrl}
                    </Text>
                    <Text style={[styles.caption, {color: secondary}]}>
                      {statusLabel(server.id, server.enabled, server.kind, server.transportMode)}
                    </Text>
                  </View>
                  <View style={styles.serverActions}>
                    {server.kind === 'thunder' ? (
                      <Pressable
                        accessibilityRole="button"
                        accessibilityLabel={`刷新授权 ${server.name}`}
                        disabled={busy}
                        onPress={() => { handleReauthorizeThunder(server.id).catch(() => undefined); }}
                        style={[styles.smallBtn, dark ? styles.inputDark : styles.inputLight]}
                      >
                        <Text style={[styles.smallBtnText, {color: accent}]}>刷新授权</Text>
                      </Pressable>
                    ) : null}
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={`${server.enabled ? '停用' : '启用'} ${server.name}`}
                      onPress={() => { controller.toggleServerEnabled(server.id).catch(() => undefined); }}
                      style={[styles.smallBtn, dark ? styles.inputDark : styles.inputLight]}
                    >
                      <Text style={[styles.smallBtnText, {color: accent}]}>
                        {server.enabled ? '停用' : '启用'}
                      </Text>
                    </Pressable>
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={`移除 ${server.name}`}
                      onPress={() => { controller.removeServer(server.id).catch(() => undefined); }}
                      style={[styles.smallBtn, dark ? styles.inputDark : styles.inputLight]}
                    >
                      <Text style={[styles.smallBtnText, dark ? styles.errorDark : styles.errorLight]}>
                        移除
                      </Text>
                    </Pressable>
                  </View>
                </View>
              ))}
            </View>
          ) : (
            <View style={[styles.emptyCard, dark ? styles.cardDark : styles.cardLight]}>
              <Text style={[styles.caption, {color: secondary}]}>
                尚未添加远程来源，可在下方接入迅雷云盘、Emby / Jellyfin / OpenList / WebDAV。
              </Text>
            </View>
          )}

          <View style={styles.sectionBlock}>
            <View style={styles.sectionHeaderRow}>
              <Text style={[styles.sectionTitle, {color: foreground}]}>添加来源</Text>
              {exploreOpenListBackends.length > 0 ? (
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="从探索页 OpenList 导入"
                  onPress={() => handleImportFromExplore(exploreOpenListBackends[0])}
                  style={[styles.smallBtn, dark ? styles.inputDark : styles.inputLight]}
                >
                  <Text style={[styles.smallBtnText, {color: accent}]}>从探索页 OpenList 导入</Text>
                </Pressable>
              ) : null}
            </View>

            <View style={styles.segmentRow}>
              {(['emby', 'jellyfin', 'thunder', 'openlist', 'webdav'] as const).map(option => {
                const selected = kind === option;
                return (
                  <Pressable
                    key={option}
                    accessibilityRole="button"
                    accessibilityLabel={`选择服务器类型 ${KIND_LABELS[option]}`}
                    accessibilityState={{selected}}
                    onPress={() => handleSelectKind(option)}
                    style={[
                      styles.segmentBtn,
                      dark ? styles.inputDark : styles.inputLight,
                      selected ? {backgroundColor: accent, borderColor: accent} : null,
                    ]}
                  >
                    <Text style={[styles.segmentText, selected ? styles.segmentTextSelected : {color: foreground}]}>
                      {KIND_LABELS[option]}
                    </Text>
                  </Pressable>
                );
              })}
            </View>

            <TextInput
              accessibilityLabel="服务器名称"
              value={name}
              onChangeText={setName}
              placeholder={
                isThunder
                  ? '显示名称（例如 我的迅雷云盘）'
                  : isOpenList
                    ? '显示名称（例如 家庭 OpenList）'
                    : isWebdav
                      ? '显示名称（例如 客厅 WebDAV）'
                      : '显示名称（留空自动读取服务器名）'
              }
              placeholderTextColor={secondary}
              style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
            />
            {isThunder ? (
              <View style={[styles.emptyCard, dark ? styles.cardDark : styles.cardLight]}>
                <Text style={[styles.caption, {color: secondary}]}>
                  无需自建 OpenList 服务：通过内嵌桌面版迅雷网页官方登录（支持扫码/短信），直接浏览云盘目录、原画起播、缓存本地及在探索页投递云离线任务。
                </Text>
              </View>
            ) : (
              <>
                <TextInput
                  accessibilityLabel="服务器地址"
                  value={baseUrl}
                  onChangeText={setBaseUrl}
                  autoCapitalize="none"
                  autoCorrect={false}
                  keyboardType="url"
                  placeholder={
                    isOpenList
                      ? '例如 http://192.168.1.30:5244 或 https://alist.example.com'
                      : isWebdav
                        ? '例如 https://nas.example.com:5006/dav'
                        : '例如 http://192.168.1.20:8096 或 https://emby.example.com'
                  }
                  placeholderTextColor={secondary}
                  style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
                />

                {!isWebdav ? (
                  <View style={styles.segmentRow}>
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel="认证方式 账号密码"
                      accessibilityState={{selected: authMode === 'password'}}
                      onPress={() => setAuthMode('password')}
                      style={[
                        styles.segmentBtn,
                        dark ? styles.inputDark : styles.inputLight,
                        authMode === 'password' ? {backgroundColor: accent, borderColor: accent} : null,
                      ]}
                    >
                      <Text
                        style={[
                          styles.segmentText,
                          authMode === 'password' ? styles.segmentTextSelected : {color: foreground},
                        ]}
                      >
                        账号密码登录
                      </Text>
                    </Pressable>
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={isOpenList ? '认证方式 永久 Token' : '认证方式 API Key'}
                      accessibilityState={{selected: authMode === 'apiKey' || authMode === 'token'}}
                      onPress={() => setAuthMode(isOpenList ? 'token' : 'apiKey')}
                      style={[
                        styles.segmentBtn,
                        dark ? styles.inputDark : styles.inputLight,
                        authMode === 'apiKey' || authMode === 'token'
                          ? {backgroundColor: accent, borderColor: accent}
                          : null,
                      ]}
                    >
                      <Text
                        style={[
                          styles.segmentText,
                          authMode === 'apiKey' || authMode === 'token'
                            ? styles.segmentTextSelected
                            : {color: foreground},
                        ]}
                      >
                        {isOpenList ? '永久 Token' : 'API Key'}
                      </Text>
                    </Pressable>
                  </View>
                ) : null}

                {authMode === 'password' || isWebdav ? (
                  <>
                    <TextInput
                      accessibilityLabel="媒体服务器用户名"
                      value={username}
                      onChangeText={setUsername}
                      autoCapitalize="none"
                      autoCorrect={false}
                      placeholder={isWebdav ? '用户名（可选）' : '用户名'}
                      placeholderTextColor={secondary}
                      style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
                    />
                    <TextInput
                      accessibilityLabel="媒体服务器密码"
                      value={password}
                      onChangeText={setPassword}
                      secureTextEntry
                      placeholder={isEmbyOrJf ? '密码（仅用于换取访问令牌，不落盘）' : '密码（安全写入 iOS Keychain）'}
                      placeholderTextColor={secondary}
                      style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
                    />
                  </>
                ) : (
                  <TextInput
                    accessibilityLabel={isOpenList ? 'OpenList 永久 Token' : '媒体服务器 API Key'}
                    value={apiKey}
                    onChangeText={setApiKey}
                    autoCapitalize="none"
                    autoCorrect={false}
                    placeholder={isOpenList ? '输入 OpenList Token（无密码时可留空匿名）' : '输入服务器 API Key / AccessToken'}
                    placeholderTextColor={secondary}
                    style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
                  />
                )}

                {isOpenList || isWebdav ? (
                  <TextInput
                    accessibilityLabel="默认根路径"
                    value={rootPath}
                    onChangeText={setRootPath}
                    autoCapitalize="none"
                    autoCorrect={false}
                    placeholder={isOpenList ? '默认根路径（如 /迅雷云盘 或 /）' : '默认子路径（如 /Anime 或 /）'}
                    placeholderTextColor={secondary}
                    style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
                  />
                ) : null}

                {isOpenList ? (
                  <>
                    <View style={styles.segmentRow}>
                      {([
                        {value: 'proxy', label: '优先代理 /p（迅雷推荐）'},
                        {value: 'direct', label: '直链 raw_url'},
                      ] as const).map(opt => {
                        const selected = transportMode === opt.value;
                        return (
                          <Pressable
                            key={opt.value}
                            accessibilityRole="button"
                            accessibilityLabel={`OpenList 传输模式 ${opt.label}`}
                            accessibilityState={{selected}}
                            onPress={() => setTransportMode(opt.value)}
                            style={[
                              styles.segmentBtn,
                              dark ? styles.inputDark : styles.inputLight,
                              selected ? {backgroundColor: accent, borderColor: accent} : null,
                            ]}
                          >
                            <Text
                              style={[
                                styles.segmentText,
                                selected ? styles.segmentTextSelected : {color: foreground},
                              ]}
                            >
                              {opt.label}
                            </Text>
                          </Pressable>
                        );
                      })}
                    </View>
                    {detectedOfflineTools.length > 0 ? (
                      <View style={styles.segmentRow}>
                        {detectedOfflineTools.map(tool => {
                          const selected = offlineTool === tool;
                          return (
                            <Pressable
                              key={tool}
                              accessibilityRole="button"
                              onPress={() => setOfflineTool(tool)}
                              style={[
                                styles.segmentBtn,
                                dark ? styles.inputDark : styles.inputLight,
                                selected ? {backgroundColor: accent, borderColor: accent} : null,
                              ]}
                            >
                              <Text
                                style={[
                                  styles.segmentText,
                                  selected ? styles.segmentTextSelected : {color: foreground},
                                ]}
                              >
                                {tool}
                              </Text>
                            </Pressable>
                          );
                        })}
                      </View>
                    ) : null}
                  </>
                ) : null}
              </>
            )}

            {busy ? <ActivityIndicator accessibilityLabel="正在连接媒体服务器" color={accent} /> : null}
            {statusMessage ? <Text style={[styles.caption, {color: accent}]}>{statusMessage}</Text> : null}
            {errorMessage ? (
              <Text accessibilityRole="alert" style={[styles.error, dark ? styles.errorDark : styles.errorLight]}>
                {errorMessage}
              </Text>
            ) : null}

            {isThunder ? (
              <View style={styles.actionRow}>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="清除迅雷网页登录缓存"
                  disabled={busy}
                  onPress={() => {
                    clearThunderSession()
                      .then(() => setStatusMessage('已清除本地迅雷网页登录缓存，可扫码登录其他账号。'))
                      .catch(() => undefined);
                  }}
                  style={[styles.actionBtn, dark ? styles.inputDark : styles.inputLight]}
                >
                  <Text style={[styles.actionText, {color: secondary}]}>切换账号</Text>
                </Pressable>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="扫码或网页登录迅雷云盘"
                  disabled={busy || !isThunderAuthSupported()}
                  onPress={() => { handleThunderLoginAndSave().catch(() => undefined); }}
                  style={[
                    styles.actionBtn,
                    styles.primaryBtn,
                    styles.thunderPrimaryBtn,
                    {backgroundColor: accent},
                  ]}
                >
                  <Text style={styles.primaryBtnText}>
                    {isThunderAuthSupported() ? '扫码 / 网页登录迅雷云盘' : '仅支持 iOS 真机/模拟器'}
                  </Text>
                </Pressable>
              </View>
            ) : (
              <View style={styles.actionRow}>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="测试服务器连接"
                  disabled={busy}
                  onPress={() => { handleTest().catch(() => undefined); }}
                  style={[styles.actionBtn, dark ? styles.inputDark : styles.inputLight]}
                >
                  <Text style={[styles.actionText, {color: accent}]}>测试连接</Text>
                </Pressable>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="保存并接入服务器"
                  disabled={busy}
                  onPress={() => { handleSave().catch(() => undefined); }}
                  style={[styles.actionBtn, styles.primaryBtn, {backgroundColor: accent}]}
                >
                  <Text style={styles.primaryBtnText}>保存并接入</Text>
                </Pressable>
              </View>
            )}
          </View>
        </ScrollView>
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  root: {flex: 1},
  rootDark: {backgroundColor: orvexDarkPalette.canvas},
  rootLight: {backgroundColor: orvexLightPalette.canvas},
  header: {
    minHeight: 54,
    paddingHorizontal: 20,
    paddingBottom: 10,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
  },
  title: {...orvexType.title3, fontWeight: '700'},
  done: {minWidth: 56, minHeight: 40, alignItems: 'flex-end', justifyContent: 'center'},
  doneText: {...orvexType.callout, fontWeight: '600'},
  content: {paddingHorizontal: 20, paddingBottom: 28, gap: 14},
  caption: {...orvexType.footnote},
  sectionBlock: {gap: 10},
  sectionHeaderRow: {flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 8},
  sectionTitle: {...orvexType.callout, fontWeight: '700'},
  serverCard: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 10,
    padding: 12,
    borderRadius: orvexRadius.m,
    borderWidth: StyleSheet.hairlineWidth,
  },
  emptyCard: {
    padding: 14,
    borderRadius: orvexRadius.m,
    borderWidth: StyleSheet.hairlineWidth,
  },
  cardDark: {
    borderColor: orvexDarkPalette.separator,
    backgroundColor: orvexDarkPalette.surface,
  },
  cardLight: {
    borderColor: orvexLightPalette.separator,
    backgroundColor: orvexLightPalette.surface,
  },
  serverInfo: {flex: 1, gap: 3},
  serverName: {...orvexType.subhead, fontWeight: '600'},
  serverActions: {flexDirection: 'row', flexWrap: 'wrap', gap: 6, justifyContent: 'flex-end'},
  smallBtn: {
    minHeight: 34,
    paddingHorizontal: 10,
    borderRadius: orvexRadius.s,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
  },
  smallBtnText: {...orvexType.footnote, fontWeight: '600'},
  segmentRow: {flexDirection: 'row', flexWrap: 'wrap', gap: 8},
  segmentBtn: {
    flex: 1,
    minWidth: 74,
    minHeight: 38,
    paddingHorizontal: 8,
    borderRadius: orvexRadius.s,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
  },
  segmentText: {...orvexType.footnote, fontWeight: '600'},
  segmentTextSelected: {color: orvexDarkPalette.onMedia},
  input: {
    minHeight: 44,
    borderWidth: StyleSheet.hairlineWidth,
    borderRadius: orvexRadius.s,
    paddingHorizontal: 12,
    ...orvexType.subhead,
  },
  inputDark: {borderColor: orvexDarkPalette.separator},
  inputLight: {borderColor: orvexLightPalette.separator},
  error: {...orvexType.footnote},
  errorDark: {color: orvexDarkPalette.danger},
  errorLight: {color: orvexLightPalette.danger},
  actionRow: {flexDirection: 'row', gap: 10, marginTop: 4},
  actionBtn: {
    flex: 1,
    minHeight: 44,
    borderRadius: orvexRadius.s,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
  },
  actionText: {...orvexType.subhead, fontWeight: '600'},
  primaryBtn: {borderWidth: 0},
  thunderPrimaryBtn: {flex: 2},
  primaryBtnText: {color: orvexDarkPalette.onMedia, ...orvexType.subhead, fontWeight: '700'},
});
