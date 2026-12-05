import React, {useState} from 'react';
import {Modal, Pressable, ScrollView, StyleSheet, Switch, Text, TextInput, View} from 'react-native';

import {getOrvexTheme, orvexRadius, orvexSpace, orvexType} from '../ui/designTokens';
import {SheetHeaderV2} from '../ui/V2Chrome';

type Props = {
  visible: boolean;
  dark: boolean;
  onSubmitLink: (url: string, title?: string, options?: {referer?: string; extractPage?: boolean}) => Promise<boolean>;
  onPickLocalTorrent: () => void;
  onClose: () => void;
};

export function ManualImportModal({visible, dark, onSubmitLink, onPickLocalTorrent, onClose}: Props) {
  const theme = getOrvexTheme(dark);
  const [urlInput, setUrlInput] = useState('');
  const [titleInput, setTitleInput] = useState('');
  const [refererInput, setRefererInput] = useState('');
  const [extractPage, setExtractPage] = useState(false);
  const [submitting, setSubmitting] = useState(false);

  const handleConfirm = async () => {
    if (submitting) return;
    setSubmitting(true);
    try {
      const ok = await onSubmitLink(urlInput, titleInput, {
        referer: refererInput,
        extractPage,
      });
      if (ok) {
        setUrlInput('');
        setTitleInput('');
        setRefererInput('');
        setExtractPage(false);
      }
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <Modal visible={visible} animationType="slide" presentationStyle="pageSheet" onRequestClose={onClose}>
      <View style={[localStyles.container, {backgroundColor: theme.canvas}]}>
        <SheetHeaderV2
          title="添加链接或种子"
          dark={dark}
          leftAction={{label: '取消', accessibilityLabel: '取消导入链接', onPress: onClose}}
          rightAction={{
            label: '导入',
            accessibilityLabel: '提交导入链接',
            disabled: submitting || !urlInput.trim(),
            onPress: handleConfirm,
          }}
        />

        <ScrollView contentContainerStyle={localStyles.content} keyboardShouldPersistTaps="handled" keyboardDismissMode="interactive" automaticallyAdjustKeyboardInsets>
          <View style={[localStyles.card, {backgroundColor: theme.surface}]}>
            <Text style={[localStyles.label, {color: theme.label}]}>磁力 / .m3u8 / 种子 / 视频直链或播放页</Text>
            <TextInput
              value={urlInput}
              onChangeText={setUrlInput}
              placeholder="粘贴 magnet:? / https://...(.m3u8 / .mp4 / 播放页)"
              placeholderTextColor={theme.labelTertiary}
              autoCapitalize="none"
              autoCorrect={false}
              multiline
              style={[localStyles.textArea, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
            />
            <Text style={[localStyles.label, {color: theme.label}]}>自定义名称（可选）</Text>
            <TextInput
              value={titleInput}
              onChangeText={setTitleInput}
              placeholder="留空则自动识别"
              placeholderTextColor={theme.labelTertiary}
              autoCapitalize="none"
              style={[localStyles.input, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
            />
            <Text style={[localStyles.label, {color: theme.label}]}>Referer 请求头（可选，防盗链直链/HLS 适用）</Text>
            <TextInput
              value={refererInput}
              onChangeText={setRefererInput}
              placeholder="https://..."
              placeholderTextColor={theme.labelTertiary}
              autoCapitalize="none"
              autoCorrect={false}
              style={[localStyles.input, {color: theme.label, backgroundColor: theme.surfaceSecondary, borderColor: theme.separator}]}
            />
            <View style={localStyles.switchRow}>
              <Text style={[localStyles.hintText, {color: theme.labelSecondary}]}>优先从网页中嗅探 .m3u8 / MP4 直链（支持过期自动刷新）</Text>
              <Switch value={extractPage} onValueChange={setExtractPage} />
            </View>
          </View>

          <Pressable
            accessibilityRole="button"
            accessibilityLabel="从系统文件导入本地种子"
            onPress={onPickLocalTorrent}
            style={[localStyles.torrentBtn, {backgroundColor: theme.surface, borderColor: theme.separator}]}
          >
            <Text style={[localStyles.torrentBtnText, {color: theme.accent}]}>从“文件”导入 .torrent 本地种子…</Text>
            <Text style={[localStyles.hintText, {color: theme.labelSecondary}]}>
              将自动解析种子文件列表并供勾选剧集及外挂字幕
            </Text>
          </Pressable>
        </ScrollView>
      </View>
    </Modal>
  );
}

const localStyles = StyleSheet.create({
  container: {flex: 1},
  content: {padding: orvexSpace[4], gap: orvexSpace[4]},
  card: {padding: orvexSpace[4], borderRadius: orvexRadius.m, gap: orvexSpace[3]},
  label: {...orvexType.footnote, fontWeight: '600'},
  textArea: {
    ...orvexType.footnote,
    minHeight: 100,
    borderRadius: orvexRadius.s,
    borderWidth: 1,
    padding: orvexSpace[3],
    textAlignVertical: 'top',
  },
  input: {
    ...orvexType.footnote,
    height: 42,
    borderRadius: orvexRadius.s,
    borderWidth: 1,
    paddingHorizontal: orvexSpace[3],
  },
  torrentBtn: {
    padding: orvexSpace[4],
    borderRadius: orvexRadius.m,
    borderWidth: 1,
    gap: 6,
  },
  torrentBtnText: {...orvexType.subhead, fontWeight: '600'},
  hintText: {...orvexType.caption, flex: 1},
  switchRow: {flexDirection: 'row', alignItems: 'center', gap: 10},
});
