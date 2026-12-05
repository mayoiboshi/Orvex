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
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {orvexDarkPalette, orvexLightPalette, orvexRadius, orvexType} from '../ui/designTokens';
import type {MediaServerKind} from './mediaServerTypes';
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
  const [authMode, setAuthMode] = useState<'password' | 'apiKey'>('password');
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [apiKey, setApiKey] = useState('');
  const [busy, setBusy] = useState(false);
  const [statusMessage, setStatusMessage] = useState('');
  const [errorMessage, setErrorMessage] = useState('');

  useEffect(() => {
    if (!visible) return;
    setErrorMessage('');
    setStatusMessage('');
  }, [visible]);

  async function handleTest() {
    setBusy(true);
    setErrorMessage('');
    setStatusMessage('');
    try {
      const info = await controller.testConnection(baseUrl);
      if (info.detectedKind) setKind(info.detectedKind);
      if (!name.trim() && info.serverName) setName(info.serverName);
      setStatusMessage(
        `连接成功：${info.serverName}${info.version ? ` (${info.version})` : ''}`,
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
      });
      setStatusMessage(`已添加「${saved.name}」（访问令牌已安全写入系统 Keychain）`);
      setName('');
      setBaseUrl('');
      setUsername('');
      setPassword('');
      setApiKey('');
    } catch (error) {
      setErrorMessage(error instanceof Error ? error.message : '保存服务器失败。');
    } finally {
      setBusy(false);
    }
  }

  function statusLabel(serverId: string, enabled: boolean): string {
    if (!enabled) return '已停用';
    const state = controller.runtimeById[serverId];
    if (!state || state.status === 'idle') return '已保存';
    if (state.status === 'syncing') return '正在同步…';
    if (state.status === 'online') {
      return `在线${state.serverVersion ? ` · ${state.serverVersion}` : ''}`;
    }
    if (state.status === 'unauthorized') return '认证已失效，请重新登录';
    return state.error ? `离线 · ${state.error}` : '连接异常';
  }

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
            媒体服务器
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
            支持 Emby 与 Jellyfin 原画直链播放及进度双向同步。访问令牌单独存于 iOS Keychain，清空本地媒体记录不会影响服务器配置。
          </Text>

          {controller.storageWarning ? (
            <Text accessibilityRole="alert" style={[styles.error, dark ? styles.errorDark : styles.errorLight]}>
              {controller.storageWarning.message}
            </Text>
          ) : null}

          {controller.servers.length > 0 ? (
            <View style={styles.sectionBlock}>
              <Text style={[styles.sectionTitle, {color: foreground}]}>已添加服务器</Text>
              {controller.servers.map(server => (
                <View
                  key={server.id}
                  style={[styles.serverCard, dark ? styles.cardDark : styles.cardLight]}
                >
                  <View style={styles.serverInfo}>
                    <Text style={[styles.serverName, {color: foreground}]}>
                      [{server.kind === 'emby' ? 'Emby' : 'Jellyfin'}] {server.name}
                    </Text>
                    <Text numberOfLines={1} style={[styles.caption, {color: secondary}]}>
                      {server.baseUrl}
                    </Text>
                    <Text style={[styles.caption, {color: secondary}]}>
                      {statusLabel(server.id, server.enabled)}
                    </Text>
                  </View>
                  <View style={styles.serverActions}>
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
                尚未添加任何 Emby 或 Jellyfin 服务器，在下方填写地址与凭据即可接入。
              </Text>
            </View>
          )}

          <View style={styles.sectionBlock}>
            <Text style={[styles.sectionTitle, {color: foreground}]}>添加服务器</Text>

            <View style={styles.segmentRow}>
              {(['emby', 'jellyfin'] as const).map(option => {
                const selected = kind === option;
                return (
                  <Pressable
                    key={option}
                    accessibilityRole="button"
                    accessibilityLabel={`选择服务器类型 ${option === 'emby' ? 'Emby' : 'Jellyfin'}`}
                    accessibilityState={{selected}}
                    onPress={() => setKind(option)}
                    style={[
                      styles.segmentBtn,
                      dark ? styles.inputDark : styles.inputLight,
                      selected ? {backgroundColor: accent, borderColor: accent} : null,
                    ]}
                  >
                    <Text style={[styles.segmentText, selected ? styles.segmentTextSelected : {color: foreground}]}>
                      {option === 'emby' ? 'Emby' : 'Jellyfin'}
                    </Text>
                  </Pressable>
                );
              })}
            </View>

            <TextInput
              accessibilityLabel="服务器名称"
              value={name}
              onChangeText={setName}
              placeholder="显示名称（留空自动读取服务器名）"
              placeholderTextColor={secondary}
              style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
            />
            <TextInput
              accessibilityLabel="服务器地址"
              value={baseUrl}
              onChangeText={setBaseUrl}
              autoCapitalize="none"
              autoCorrect={false}
              keyboardType="url"
              placeholder="例如 http://192.168.1.20:8096 或 https://emby.example.com"
              placeholderTextColor={secondary}
              style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
            />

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
                accessibilityLabel="认证方式 API Key"
                accessibilityState={{selected: authMode === 'apiKey'}}
                onPress={() => setAuthMode('apiKey')}
                style={[
                  styles.segmentBtn,
                  dark ? styles.inputDark : styles.inputLight,
                  authMode === 'apiKey' ? {backgroundColor: accent, borderColor: accent} : null,
                ]}
              >
                <Text
                  style={[
                    styles.segmentText,
                    authMode === 'apiKey' ? styles.segmentTextSelected : {color: foreground},
                  ]}
                >
                  API Key
                </Text>
              </Pressable>
            </View>

            {authMode === 'password' ? (
              <>
                <TextInput
                  accessibilityLabel="媒体服务器用户名"
                  value={username}
                  onChangeText={setUsername}
                  autoCapitalize="none"
                  autoCorrect={false}
                  placeholder="用户名"
                  placeholderTextColor={secondary}
                  style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
                />
                <TextInput
                  accessibilityLabel="媒体服务器密码"
                  value={password}
                  onChangeText={setPassword}
                  secureTextEntry
                  placeholder="密码（仅用于换取访问令牌，不落盘）"
                  placeholderTextColor={secondary}
                  style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
                />
              </>
            ) : (
              <TextInput
                accessibilityLabel="媒体服务器 API Key"
                value={apiKey}
                onChangeText={setApiKey}
                autoCapitalize="none"
                autoCorrect={false}
                placeholder="输入服务器 API Key / AccessToken"
                placeholderTextColor={secondary}
                style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
              />
            )}

            {busy ? <ActivityIndicator accessibilityLabel="正在连接媒体服务器" color={accent} /> : null}
            {statusMessage ? <Text style={[styles.caption, {color: accent}]}>{statusMessage}</Text> : null}
            {errorMessage ? (
              <Text accessibilityRole="alert" style={[styles.error, dark ? styles.errorDark : styles.errorLight]}>
                {errorMessage}
              </Text>
            ) : null}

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
  serverActions: {flexDirection: 'row', gap: 6},
  smallBtn: {
    minHeight: 34,
    paddingHorizontal: 10,
    borderRadius: orvexRadius.s,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
  },
  smallBtnText: {...orvexType.footnote, fontWeight: '600'},
  segmentRow: {flexDirection: 'row', gap: 8},
  segmentBtn: {
    flex: 1,
    minHeight: 38,
    borderRadius: orvexRadius.s,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
  },
  segmentText: {...orvexType.subhead, fontWeight: '600'},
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
  primaryBtnText: {color: orvexDarkPalette.onMedia, ...orvexType.subhead, fontWeight: '700'},
});
