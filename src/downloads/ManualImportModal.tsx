import React, {useState} from 'react';
import {Modal, Pressable, ScrollView, StyleSheet, Text, TextInput, View} from 'react-native';

import {getOrvexTheme, orvexRadius, orvexSpace} from '../ui/designTokens';
import {styles} from '../ui/styles';

type Props = {
  visible: boolean;
  dark: boolean;
  onSubmitLink: (url: string, title?: string) => Promise<boolean>;
  onPickLocalTorrent: () => void;
  onClose: () => void;
};

export function ManualImportModal({visible, dark, onSubmitLink, onPickLocalTorrent, onClose}: Props) {
  const theme = getOrvexTheme(dark);
  const [urlInput, setUrlInput] = useState('');
  const [titleInput, setTitleInput] = useState('');
  const [submitting, setSubmitting] = useState(false);

  const handleConfirm = async () => {
    if (submitting) return;
    setSubmitting(true);
    try {
      const ok = await onSubmitLink(urlInput, titleInput);
      if (ok) {
        setUrlInput('');
        setTitleInput('');
      }
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <Modal visible={visible} animationType="slide" presentationStyle="pageSheet" onRequestClose={onClose}>
      <View style={[localStyles.container, {backgroundColor: theme.canvas}]}>
        <View style={[styles.licenseHeader, {borderBottomColor: theme.separator}]}>
          <Pressable accessibilityRole="button" accessibilityLabel="取消导入链接" onPress={onClose} style={styles.licenseHeaderAction}>
            <Text style={[styles.licenseHeaderActionText, {color: theme.labelSecondary}]}>取消</Text>
          </Pressable>
          <Text style={[styles.licenseHeaderTitle, {color: theme.label}]}>添加链接或种子</Text>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="提交导入链接"
            disabled={submitting || !urlInput.trim()}
            onPress={handleConfirm}
            style={styles.licenseHeaderAction}
          >
            <Text style={[styles.licenseHeaderActionText, {color: urlInput.trim() ? theme.accent : theme.labelTertiary}]}>
              导入
            </Text>
          </Pressable>
        </View>

        <ScrollView contentContainerStyle={localStyles.content} keyboardShouldPersistTaps="handled">
          <View style={[localStyles.card, {backgroundColor: theme.surface}]}>
            <Text style={[localStyles.label, {color: theme.label}]}>磁力 / 种子 / HTTP(S) 视频直链</Text>
            <TextInput
              value={urlInput}
              onChangeText={setUrlInput}
              placeholder="粘贴 magnet:?xt=urn:btih:... 或 https://..."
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
  label: {fontSize: 13.5, fontWeight: '600'},
  textArea: {
    minHeight: 100,
    borderRadius: orvexRadius.s,
    borderWidth: 1,
    padding: orvexSpace[3],
    fontSize: 13.5,
    textAlignVertical: 'top',
  },
  input: {
    height: 42,
    borderRadius: orvexRadius.s,
    borderWidth: 1,
    paddingHorizontal: orvexSpace[3],
    fontSize: 14,
  },
  torrentBtn: {
    padding: orvexSpace[4],
    borderRadius: orvexRadius.m,
    borderWidth: 1,
    gap: 6,
  },
  torrentBtnText: {fontSize: 15, fontWeight: '600'},
  hintText: {fontSize: 12.5},
});
