import React, {useEffect, useState} from 'react';
import {
  ActivityIndicator,
  Modal,
  Pressable,
  ScrollView,
  StyleSheet,
  Switch,
  Text,
  TextInput,
  View,
} from 'react-native';

import {formatStorageBytes} from '../subtitles/aiSubtitles';
import {getOrvexTheme, orvexRadius, orvexType} from '../ui/designTokens';
import {
  clearDanmakuCache,
  DEFAULT_DANMAKU_API_BASE_URL,
  getDanmakuState,
  testDanmakuConnection,
  updateDanmakuPreferences,
  validateDanmakuApiBaseUrl,
  validateDanmakuBlockRule,
  type DanmakuChConvertMode,
} from './danmakuBridge';

type Props = {
  visible: boolean;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onClose: () => void;
};

const CH_CONVERT_OPTIONS: Array<{value: DanmakuChConvertMode; label: string}> = [
  {value: 1, label: '转简体'},
  {value: 2, label: '转繁体'},
  {value: 0, label: '不转换'},
];

const AREA_OPTIONS: Array<{value: number; label: string}> = [
  {value: 0.25, label: '1/4 屏'},
  {value: 0.5, label: '半屏'},
  {value: 0.75, label: '3/4 屏'},
  {value: 1.0, label: '全屏'},
];

export function DanmakuSettingsModal({
  visible,
  dark,
  foreground,
  secondary,
  accent,
  onClose,
}: Props) {
  const [enabled, setEnabled] = useState(true);
  const [autoLoad, setAutoLoad] = useState(true);
  const [bottomToScroll, setBottomToScroll] = useState(true);
  const [appId, setAppId] = useState('');
  const [appSecret, setAppSecret] = useState('');
  const [apiBaseUrl, setApiBaseUrl] = useState(DEFAULT_DANMAKU_API_BASE_URL);
  const [areaRatio, setAreaRatio] = useState(0.5);
  const [chConvert, setChConvert] = useState<DanmakuChConvertMode>(1);
  const [blockRules, setBlockRules] = useState<string[]>([]);
  const [ruleDraft, setRuleDraft] = useState('');
  const [cachedCount, setCachedCount] = useState(0);
  const [cachedBytes, setCachedBytes] = useState(0);
  const [testing, setTesting] = useState(false);
  const [saving, setSaving] = useState(false);
  const [statusMessage, setStatusMessage] = useState('');
  const [statusKind, setStatusKind] = useState<'neutral' | 'ok' | 'error'>('neutral');

  useEffect(() => {
    if (!visible) return;
    let active = true;
    setStatusMessage('');
    setStatusKind('neutral');
    getDanmakuState()
      .then(loaded => {
        if (!active) return;
        setEnabled(loaded.enabled);
        setAutoLoad(loaded.autoLoad);
        setBottomToScroll(loaded.bottomToScroll);
        setAppId(loaded.appId);
        setAppSecret(loaded.appSecret);
        setApiBaseUrl(loaded.apiBaseUrl);
        setAreaRatio(loaded.areaRatio);
        setChConvert(loaded.chConvert);
        setBlockRules(loaded.blockRules);
        setCachedCount(loaded.cachedCount);
        setCachedBytes(loaded.cachedBytes);
      })
      .catch(() => undefined);
    return () => {
      active = false;
    };
  }, [visible]);

  const theme = getOrvexTheme(dark);
  const canvasBg = theme.canvas;
  const cardBg = theme.surface;
  const inputBg = theme.surfaceSecondary;
  const borderColor = theme.separator;
  const statusColor =
    statusKind === 'error' ? theme.danger : statusKind === 'ok' ? theme.success : secondary;

  async function handleTestConnection() {
    setTesting(true);
    setStatusMessage('');
    setStatusKind('neutral');
    try {
      const res = await testDanmakuConnection({
        appId,
        appSecret,
        apiBaseUrl: validateDanmakuApiBaseUrl(apiBaseUrl),
      });
      setStatusKind(res.ok ? 'ok' : 'error');
      setStatusMessage(res.message);
    } catch (err) {
      setStatusKind('error');
      setStatusMessage(err instanceof Error ? err.message : '弹幕源连接测试失败');
    } finally {
      setTesting(false);
    }
  }

  function handleAddRule() {
    const check = validateDanmakuBlockRule(ruleDraft);
    if (!check.ok) {
      setStatusKind('error');
      setStatusMessage(check.error);
      return;
    }
    if (blockRules.includes(check.rule)) {
      setRuleDraft('');
      return;
    }
    setBlockRules(current => [...current, check.rule]);
    setRuleDraft('');
    setStatusMessage('');
  }

  function handleRemoveRule(rule: string) {
    setBlockRules(current => current.filter(item => item !== rule));
  }

  async function handleClearCache() {
    const next = await clearDanmakuCache();
    setCachedCount(next.cachedCount);
    setCachedBytes(next.cachedBytes);
    setStatusKind('ok');
    setStatusMessage('已清除本地弹幕缓存。');
  }

  async function handleSave() {
    setSaving(true);
    setStatusMessage('');
    try {
      await updateDanmakuPreferences({
        enabled,
        autoLoad,
        bottomToScroll,
        appId: appId.trim(),
        appSecret: appSecret.trim(),
        apiBaseUrl: validateDanmakuApiBaseUrl(apiBaseUrl),
        areaRatio,
        chConvert,
        blockRules,
      });
      onClose();
    } catch (err) {
      setStatusKind('error');
      setStatusMessage(err instanceof Error ? err.message : '保存弹幕设置失败。');
    } finally {
      setSaving(false);
    }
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
          <Text style={[styles.headerTitle, {color: foreground}]}>弹幕与屏蔽词设置</Text>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="保存弹幕设置"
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
            <Text style={[styles.sectionTitle, {color: secondary}]}>默认显示偏好</Text>
            <View style={[styles.card, {backgroundColor: cardBg, borderColor}]}>
              <View style={styles.switchRow}>
                <View style={styles.switchCopy}>
                  <Text style={[styles.fieldLabel, {color: foreground}]}>播放时显示弹幕</Text>
                  <Text style={[styles.caption, {color: secondary}]}>长按播放器弹幕按钮也可随时开关</Text>
                </View>
                <Switch
                  accessibilityLabel="播放时显示弹幕"
                  value={enabled}
                  onValueChange={setEnabled}
                  trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}}
                />
              </View>
              <View style={[styles.divider, {backgroundColor: borderColor}]} />
              <View style={styles.switchRow}>
                <View style={styles.switchCopy}>
                  <Text style={[styles.fieldLabel, {color: foreground}]}>开播自动匹配弹幕</Text>
                  <Text style={[styles.caption, {color: secondary}]}>优先识别同目录 XML，其次前 16MB MD5 自动匹配</Text>
                </View>
                <Switch
                  accessibilityLabel="开播自动匹配弹幕"
                  value={autoLoad}
                  onValueChange={setAutoLoad}
                  trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}}
                />
              </View>
              <View style={[styles.divider, {backgroundColor: borderColor}]} />
              <View style={styles.switchRow}>
                <View style={styles.switchCopy}>
                  <Text style={[styles.fieldLabel, {color: foreground}]}>底部弹幕转滚动</Text>
                  <Text style={[styles.caption, {color: secondary}]}>
                    将底部固定弹幕转为滚动轨道，避免遮挡双语或外挂字幕
                  </Text>
                </View>
                <Switch
                  accessibilityLabel="底部弹幕转滚动"
                  value={bottomToScroll}
                  onValueChange={setBottomToScroll}
                  trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}}
                />
              </View>

              <Text style={[styles.fieldLabel, {color: foreground}]}>默认显示区域</Text>
              <View style={styles.pillRow}>
                {AREA_OPTIONS.map(opt => {
                  const selected = Math.abs(areaRatio - opt.value) < 0.05;
                  return (
                    <Pressable
                      key={opt.label}
                      accessibilityRole="button"
                      accessibilityState={{selected}}
                      onPress={() => setAreaRatio(opt.value)}
                      style={[
                        styles.pill,
                        {
                          backgroundColor: selected ? accent : inputBg,
                          borderColor: selected ? accent : borderColor,
                        },
                      ]}
                    >
                      <Text style={[styles.pillText, {color: selected ? theme.onAccent : foreground}]}>
                        {opt.label}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>

              <Text style={[styles.fieldLabel, {color: foreground}]}>弹幕繁简转换</Text>
              <View style={styles.pillRow}>
                {CH_CONVERT_OPTIONS.map(opt => {
                  const selected = chConvert === opt.value;
                  return (
                    <Pressable
                      key={opt.value}
                      accessibilityRole="button"
                      accessibilityState={{selected}}
                      onPress={() => setChConvert(opt.value)}
                      style={[
                        styles.pill,
                        {
                          backgroundColor: selected ? accent : inputBg,
                          borderColor: selected ? accent : borderColor,
                        },
                      ]}
                    >
                      <Text style={[styles.pillText, {color: selected ? theme.onAccent : foreground}]}>
                        {opt.label}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>
            </View>
          </View>

          <View style={styles.section}>
            <Text style={[styles.sectionTitle, {color: secondary}]}>
              弹弹play API v2（支持官方签名鉴权与自定义 HTTPS 反代）
            </Text>
            <View style={[styles.card, {backgroundColor: cardBg, borderColor}]}>
              <Text style={[styles.fieldLabel, {color: foreground}]}>AppId</Text>
              <TextInput
                accessibilityLabel="弹弹play AppId"
                value={appId}
                onChangeText={setAppId}
                placeholder="官方源需填写开放平台 AppId"
                placeholderTextColor={secondary}
                autoCapitalize="none"
                autoCorrect={false}
                style={[styles.input, {color: foreground, backgroundColor: inputBg, borderColor}]}
              />

              <Text style={[styles.fieldLabel, {color: foreground}]}>AppSecret</Text>
              <TextInput
                accessibilityLabel="弹弹play AppSecret"
                value={appSecret}
                onChangeText={setAppSecret}
                placeholder="仅保存在本机并用于计算 SHA256 签名"
                placeholderTextColor={secondary}
                autoCapitalize="none"
                autoCorrect={false}
                secureTextEntry
                style={[styles.input, {color: foreground, backgroundColor: inputBg, borderColor}]}
              />

              <Text style={[styles.fieldLabel, {color: foreground}]}>弹幕 API 地址（可选 HTTPS 反代）</Text>
              <TextInput
                accessibilityLabel="弹幕 API 地址"
                value={apiBaseUrl}
                onChangeText={setApiBaseUrl}
                placeholder={DEFAULT_DANMAKU_API_BASE_URL}
                placeholderTextColor={secondary}
                autoCapitalize="none"
                autoCorrect={false}
                keyboardType="url"
                style={[styles.input, {color: foreground, backgroundColor: inputBg, borderColor}]}
              />

              <View style={styles.inlineActions}>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="测试弹幕源连接"
                  disabled={testing}
                  onPress={() => handleTestConnection().catch(() => undefined)}
                  style={[styles.actionBtn, {backgroundColor: accent}]}
                >
                  {testing ? (
                    <ActivityIndicator size="small" color="#FFFFFF" />
                  ) : (
                    <Text style={styles.actionBtnText}>测试弹幕源连接</Text>
                  )}
                </Pressable>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="恢复默认弹幕地址"
                  onPress={() => setApiBaseUrl(DEFAULT_DANMAKU_API_BASE_URL)}
                  style={[styles.secondaryBtn, {backgroundColor: inputBg, borderColor}]}
                >
                  <Text style={[styles.secondaryBtnText, {color: foreground}]}>恢复默认</Text>
                </Pressable>
              </View>
            </View>
          </View>

          <View style={styles.section}>
            <Text style={[styles.sectionTitle, {color: secondary}]}>
              关键词与正则屏蔽词库（re: 开头表示正则）
            </Text>
            <View style={[styles.card, {backgroundColor: cardBg, borderColor}]}>
              <View style={styles.ruleInputRow}>
                <TextInput
                  accessibilityLabel="新增弹幕屏蔽词"
                  value={ruleDraft}
                  onChangeText={setRuleDraft}
                  onSubmitEditing={handleAddRule}
                  placeholder="例如：剧透 或 re:^前方"
                  placeholderTextColor={secondary}
                  autoCapitalize="none"
                  autoCorrect={false}
                  style={[styles.ruleInput, {color: foreground, backgroundColor: inputBg, borderColor}]}
                />
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="添加屏蔽词"
                  onPress={handleAddRule}
                  style={[styles.addRuleBtn, {backgroundColor: accent}]}
                >
                  <Text style={styles.actionBtnText}>添加</Text>
                </Pressable>
              </View>
              {blockRules.length === 0 ? (
                <Text style={[styles.caption, {color: secondary}]}>当前暂无屏蔽词条。</Text>
              ) : (
                <View style={styles.rulesWrap}>
                  {blockRules.map(rule => (
                    <Pressable
                      key={rule}
                      accessibilityRole="button"
                      accessibilityLabel={`删除屏蔽词 ${rule}`}
                      onPress={() => handleRemoveRule(rule)}
                      style={[styles.ruleChip, {backgroundColor: inputBg, borderColor}]}
                    >
                      <Text style={[styles.ruleChipText, {color: foreground}]}>{rule}</Text>
                      <Text style={[styles.ruleChipRemove, {color: theme.danger}]}>×</Text>
                    </Pressable>
                  ))}
                </View>
              )}
            </View>
          </View>

          {statusMessage ? (
            <Text accessibilityRole="alert" style={[styles.statusText, {color: statusColor}]}>
              {statusMessage}
            </Text>
          ) : null}

          <Pressable
            accessibilityRole="button"
            accessibilityLabel="清除本地弹幕缓存"
            onPress={() => handleClearCache().catch(() => undefined)}
            style={[styles.clearCacheBtn, {backgroundColor: cardBg, borderColor}]}
          >
            <Text style={[styles.clearCacheText, {color: theme.danger}]}>
              清除本地弹幕缓存（{cachedCount} 集 · {formatStorageBytes(cachedBytes)}）
            </Text>
          </Pressable>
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
    gap: 10,
  },
  switchRow: {flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 12},
  switchCopy: {flex: 1, gap: 2},
  divider: {height: StyleSheet.hairlineWidth},
  fieldLabel: {...orvexType.subhead, fontWeight: '600'},
  caption: {...orvexType.caption},
  pillRow: {flexDirection: 'row', flexWrap: 'wrap', gap: 8},
  pill: {
    paddingHorizontal: 12,
    paddingVertical: 7,
    borderRadius: orvexRadius.capsule,
    borderWidth: StyleSheet.hairlineWidth,
  },
  pillText: {...orvexType.footnote, fontWeight: '600'},
  input: {
    height: 44,
    borderWidth: StyleSheet.hairlineWidth,
    borderRadius: orvexRadius.s,
    paddingHorizontal: 12,
    ...orvexType.subhead,
  },
  inlineActions: {flexDirection: 'row', gap: 10, marginTop: 4},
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
  ruleInputRow: {flexDirection: 'row', gap: 8},
  ruleInput: {
    flex: 1,
    height: 42,
    borderWidth: StyleSheet.hairlineWidth,
    borderRadius: orvexRadius.s,
    paddingHorizontal: 12,
    ...orvexType.subhead,
  },
  addRuleBtn: {
    height: 42,
    paddingHorizontal: 16,
    borderRadius: orvexRadius.s,
    alignItems: 'center',
    justifyContent: 'center',
  },
  rulesWrap: {flexDirection: 'row', flexWrap: 'wrap', gap: 8},
  ruleChip: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
    paddingHorizontal: 10,
    paddingVertical: 6,
    borderRadius: orvexRadius.capsule,
    borderWidth: StyleSheet.hairlineWidth,
  },
  ruleChipText: {...orvexType.footnote},
  ruleChipRemove: {fontSize: 15, fontWeight: '700'},
  statusText: {...orvexType.footnote, fontWeight: '600', paddingHorizontal: 4},
  clearCacheBtn: {
    height: 46,
    borderRadius: orvexRadius.m,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
  },
  clearCacheText: {...orvexType.subhead, fontWeight: '600'},
});
