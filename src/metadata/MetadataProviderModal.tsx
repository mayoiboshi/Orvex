import React, {useEffect, useRef, useState} from 'react';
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

import {getOrvexTheme, orvexRadius, orvexType} from '../ui/designTokens';
import {
  DEFAULT_TMDB_API_BASE_URL,
  DEFAULT_TMDB_IMAGE_BASE_URL,
  defaultMetadataProviderSettings,
  loadMetadataProviderSettings,
  saveMetadataProviderSettings,
  validateHttpsBaseUrl,
} from './metadataProviderStore';
import {clearWorkEnrichmentCache} from './tmdbCacheStore';
import {TmdbClient} from './tmdbClient';

type Props = {
  visible: boolean;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onClose: () => void;
};

export function MetadataProviderModal({
  visible,
  dark,
  foreground,
  secondary,
  accent,
  onClose,
}: Props) {
  const [tmdbApiKey, setTmdbApiKey] = useState('');
  const [tmdbApiBaseUrl, setTmdbApiBaseUrl] = useState(DEFAULT_TMDB_API_BASE_URL);
  const [tmdbImageBaseUrl, setTmdbImageBaseUrl] = useState(DEFAULT_TMDB_IMAGE_BASE_URL);
  const [mdblistApiKey, setMdblistApiKey] = useState('');
  const [omdbApiKey, setOmdbApiKey] = useState('');
  const [testing, setTesting] = useState(false);
  const [saving, setSaving] = useState(false);
  const [statusMessage, setStatusMessage] = useState('');
  const [statusKind, setStatusKind] = useState<'neutral' | 'ok' | 'error'>('neutral');
  const testRequestRef = useRef<AbortController | null>(null);

  useEffect(() => {
    if (!visible) return;
    let active = true;
    setStatusMessage('');
    setStatusKind('neutral');
    loadMetadataProviderSettings()
      .then(loaded => {
        if (!active) return;
        setTmdbApiKey(loaded.tmdbApiKey);
        setTmdbApiBaseUrl(loaded.tmdbApiBaseUrl);
        setTmdbImageBaseUrl(loaded.tmdbImageBaseUrl);
        setMdblistApiKey(loaded.mdblistApiKey);
        setOmdbApiKey(loaded.omdbApiKey);
      })
      .catch(() => undefined);
    return () => {
      active = false;
      testRequestRef.current?.abort();
      testRequestRef.current = null;
    };
  }, [visible]);

  const theme = getOrvexTheme(dark);
  const canvasBg = theme.canvas;
  const cardBg = theme.surface;
  const inputBg = theme.surfaceSecondary;
  const borderColor = theme.separator;
  const statusColor =
    statusKind === 'error'
      ? theme.danger
      : statusKind === 'ok'
        ? theme.success
        : secondary;

  async function handleTestTmdb() {
    if (!tmdbApiKey.trim()) {
      setStatusKind('error');
      setStatusMessage('请先填写 TMDB API Key 或 Read Access Token。');
      return;
    }
    testRequestRef.current?.abort();
    const controller = new AbortController();
    testRequestRef.current = controller;
    setTesting(true);
    setStatusKind('neutral');
    setStatusMessage('');
    try {
      const client = new TmdbClient({
        apiKey: tmdbApiKey,
        baseUrl: validateHttpsBaseUrl(tmdbApiBaseUrl, DEFAULT_TMDB_API_BASE_URL),
        imageBaseUrl: validateHttpsBaseUrl(tmdbImageBaseUrl, DEFAULT_TMDB_IMAGE_BASE_URL),
      });
      await client.verifyCredentials({signal: controller.signal});
      if (testRequestRef.current === controller) {
        setStatusKind('ok');
        setStatusMessage('TMDB 连接验证成功。');
      }
    } catch (err) {
      if (testRequestRef.current === controller && !controller.signal.aborted) {
        setStatusKind('error');
        setStatusMessage(err instanceof Error ? err.message : 'TMDB 连接测试失败。');
      }
    } finally {
      if (testRequestRef.current === controller) {
        testRequestRef.current = null;
        setTesting(false);
      }
    }
  }

  async function handleSave() {
    setSaving(true);
    setStatusMessage('');
    try {
      await saveMetadataProviderSettings({
        tmdbApiKey,
        tmdbApiBaseUrl,
        tmdbImageBaseUrl,
        mdblistApiKey,
        omdbApiKey,
      });
      onClose();
    } catch (err) {
      setStatusKind('error');
      setStatusMessage(err instanceof Error ? err.message : '保存配置失败。');
    } finally {
      setSaving(false);
    }
  }

  async function handleClearCache() {
    await clearWorkEnrichmentCache();
    setStatusKind('ok');
    setStatusMessage('已清除本地 TMDB 与多平台评分缓存。');
  }

  function handleResetUrls() {
    const defaults = defaultMetadataProviderSettings();
    setTmdbApiBaseUrl(defaults.tmdbApiBaseUrl);
    setTmdbImageBaseUrl(defaults.tmdbImageBaseUrl);
  }

  return (
    <Modal
      animationType="slide"
      presentationStyle="pageSheet"
      visible={visible}
      onRequestClose={onClose}
    >
      <View style={[styles.container, {backgroundColor: canvasBg}]}>
        <View style={[styles.header, {borderBottomColor: borderColor}]}>
          <Pressable accessibilityRole="button" accessibilityLabel="取消" onPress={onClose} style={styles.headerBtn}>
            <Text style={[styles.headerActionText, {color: accent}]}>取消</Text>
          </Pressable>
          <Text style={[styles.headerTitle, {color: foreground}]}>TMDB 与评分数据源</Text>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="保存数据源配置"
            disabled={saving}
            onPress={() => handleSave().catch(() => undefined)}
            style={styles.headerBtn}
          >
            <Text style={[styles.headerActionText, styles.saveText, {color: accent}]}>
              {saving ? '保存中…' : '保存'}
            </Text>
          </Pressable>
        </View>

        <ScrollView contentContainerStyle={styles.scrollContent} keyboardShouldPersistTaps="handled">
          <View style={styles.section}>
            <Text style={[styles.sectionTitle, {color: secondary}]}>
              TMDB v3（海报 / Clearlogo / 中文分集 / 剧照 / 演职员）
            </Text>
            <View style={[styles.card, {backgroundColor: cardBg, borderColor}]}>
              <Text style={[styles.fieldLabel, {color: foreground}]}>TMDB API Key 或 Read Access Token</Text>
              <TextInput
                accessibilityLabel="TMDB API Key"
                value={tmdbApiKey}
                onChangeText={setTmdbApiKey}
                placeholder="支持 v3 API Key 或 v4 Bearer Token"
                placeholderTextColor={secondary}
                autoCapitalize="none"
                autoCorrect={false}
                secureTextEntry
                style={[styles.input, {color: foreground, backgroundColor: inputBg, borderColor}]}
              />

              <Text style={[styles.fieldLabel, {color: foreground}]}>TMDB API 地址（可选 HTTPS 反代）</Text>
              <TextInput
                accessibilityLabel="TMDB API 地址"
                value={tmdbApiBaseUrl}
                onChangeText={setTmdbApiBaseUrl}
                placeholder={DEFAULT_TMDB_API_BASE_URL}
                placeholderTextColor={secondary}
                autoCapitalize="none"
                autoCorrect={false}
                keyboardType="url"
                style={[styles.input, {color: foreground, backgroundColor: inputBg, borderColor}]}
              />

              <Text style={[styles.fieldLabel, {color: foreground}]}>TMDB 图片地址（可选 HTTPS 反代）</Text>
              <TextInput
                accessibilityLabel="TMDB 图片地址"
                value={tmdbImageBaseUrl}
                onChangeText={setTmdbImageBaseUrl}
                placeholder={DEFAULT_TMDB_IMAGE_BASE_URL}
                placeholderTextColor={secondary}
                autoCapitalize="none"
                autoCorrect={false}
                keyboardType="url"
                style={[styles.input, {color: foreground, backgroundColor: inputBg, borderColor}]}
              />

              <View style={styles.inlineActions}>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="测试 TMDB 连接"
                  disabled={testing}
                  onPress={() => handleTestTmdb().catch(() => undefined)}
                  style={[styles.actionBtn, {backgroundColor: accent}]}
                >
                  {testing ? (
                    <ActivityIndicator size="small" color="#FFFFFF" />
                  ) : (
                    <Text style={styles.actionBtnText}>测试 TMDB 连接</Text>
                  )}
                </Pressable>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="恢复默认 TMDB 地址"
                  onPress={handleResetUrls}
                  style={[styles.secondaryBtn, {backgroundColor: inputBg, borderColor}]}
                >
                  <Text style={[styles.secondaryBtnText, {color: foreground}]}>恢复默认地址</Text>
                </Pressable>
              </View>
            </View>
          </View>

          <View style={styles.section}>
            <Text style={[styles.sectionTitle, {color: secondary}]}>
              多平台评分聚合（IMDb / Trakt / 烂番茄 / Metacritic）
            </Text>
            <View style={[styles.card, {backgroundColor: cardBg, borderColor}]}>
              <Text style={[styles.fieldLabel, {color: foreground}]}>MDBList API Key（推荐，一次拉取全平台）</Text>
              <TextInput
                accessibilityLabel="MDBList API Key"
                value={mdblistApiKey}
                onChangeText={setMdblistApiKey}
                placeholder="可选：留空则不查询 MDBList"
                placeholderTextColor={secondary}
                autoCapitalize="none"
                autoCorrect={false}
                secureTextEntry
                style={[styles.input, {color: foreground, backgroundColor: inputBg, borderColor}]}
              />

              <Text style={[styles.fieldLabel, {color: foreground}]}>OMDb API Key（可选备用）</Text>
              <TextInput
                accessibilityLabel="OMDb API Key"
                value={omdbApiKey}
                onChangeText={setOmdbApiKey}
                placeholder="可选：补全 IMDb / 烂番茄影评 / Metacritic"
                placeholderTextColor={secondary}
                autoCapitalize="none"
                autoCorrect={false}
                secureTextEntry
                style={[styles.input, {color: foreground, backgroundColor: inputBg, borderColor}]}
              />
            </View>
          </View>

          {statusMessage ? (
            <Text
              accessibilityRole="alert"
              style={[styles.statusText, {color: statusColor}]}
            >
              {statusMessage}
            </Text>
          ) : null}

          <Pressable
            accessibilityRole="button"
            accessibilityLabel="清除本地 TMDB 与评分缓存"
            onPress={() => handleClearCache().catch(() => undefined)}
            style={[styles.clearCacheBtn, {backgroundColor: cardBg, borderColor}]}
          >
            <Text style={[styles.clearCacheText, {color: theme.danger}]}>
              清除本地 TMDB 与评分缓存
            </Text>
          </Pressable>

          <Text style={[styles.footnote, {color: secondary}]}>
            所有 API Key 仅保存在本机 AsyncStorage 中，仅用于直接请求所配置的 HTTPS 数据源；未配置时详情页仍会使用 Bangumi 与本地缩略图正常展示。
          </Text>
        </ScrollView>
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  container: {flex: 1},
  header: {
    height: 56,
    paddingHorizontal: 16,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    borderBottomWidth: StyleSheet.hairlineWidth,
  },
  headerBtn: {minWidth: 56},
  headerTitle: {...orvexType.headline},
  headerActionText: {...orvexType.callout},
  saveText: {fontWeight: '600', textAlign: 'right'},
  scrollContent: {padding: 16, gap: 20, paddingBottom: 40},
  section: {gap: 8},
  sectionTitle: {...orvexType.footnote, fontWeight: '600', paddingHorizontal: 4},
  card: {
    borderRadius: orvexRadius.m,
    borderWidth: StyleSheet.hairlineWidth,
    padding: 14,
    gap: 8,
  },
  fieldLabel: {...orvexType.subhead, fontWeight: '600', marginTop: 2},
  input: {
    height: 44,
    borderWidth: StyleSheet.hairlineWidth,
    borderRadius: orvexRadius.s,
    paddingHorizontal: 12,
    ...orvexType.subhead,
  },
  inlineActions: {flexDirection: 'row', gap: 10, marginTop: 6},
  actionBtn: {
    flex: 1,
    height: 42,
    borderRadius: orvexRadius.s,
    alignItems: 'center',
    justifyContent: 'center',
  },
  actionBtnText: {color: '#FFFFFF', ...orvexType.subhead, fontWeight: '600'},
  secondaryBtn: {
    height: 42,
    paddingHorizontal: 14,
    borderRadius: orvexRadius.s,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
  },
  secondaryBtnText: {...orvexType.subhead},
  statusText: {...orvexType.footnote, fontWeight: '600', paddingHorizontal: 4},
  clearCacheBtn: {
    height: 46,
    borderRadius: orvexRadius.m,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
  },
  clearCacheText: {...orvexType.subhead, fontWeight: '600'},
  footnote: {...orvexType.caption, lineHeight: 18, paddingHorizontal: 4},
});
