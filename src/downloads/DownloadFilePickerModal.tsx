import React, {useEffect, useMemo, useState} from 'react';
import {Modal, Pressable, ScrollView, StyleSheet, Switch, Text, View} from 'react-native';

import type {DownloadFileItem, DownloadTaskSnapshot, TorrentParseResult} from './downloadTypes';
import {formatByteSize} from './formatters';
import {getOrvexTheme, orvexRadius, orvexSpace} from '../ui/designTokens';
import {styles} from '../ui/styles';

type Props = {
  visible: boolean;
  dark: boolean;
  task: DownloadTaskSnapshot | null;
  torrentDraft: {path: string; parsed: TorrentParseResult} | null;
  onConfirmTaskFiles: (taskId: string, priorities: number[]) => void;
  onConfirmTorrentDraft: (priorities: number[], sequential: boolean) => void;
  onClose: () => void;
};

export function DownloadFilePickerModal({
  visible,
  dark,
  task,
  torrentDraft,
  onConfirmTaskFiles,
  onConfirmTorrentDraft,
  onClose,
}: Props) {
  const theme = getOrvexTheme(dark);
  const files: DownloadFileItem[] = useMemo(() => {
    if (task) return task.files;
    if (torrentDraft) return torrentDraft.parsed.files;
    return [];
  }, [task, torrentDraft]);

  const title = task?.title ?? torrentDraft?.parsed.name ?? '选择下载文件';
  const [selectedSet, setSelectedSet] = useState<Set<number>>(new Set());
  const [sequential, setSequential] = useState(false);

  useEffect(() => {
    if (!visible) return;
    if (task) {
      setSequential(task.sequential);
      const next = new Set<number>();
      for (const f of task.files) {
        if (f.priority > 0 || f.progress >= 1 || (!task.hasMetadata && (f.isVideo || f.isSideFile))) {
          next.add(f.index);
        }
      }
      if (next.size === 0) {
        for (const f of task.files) {
          if (f.isVideo || f.isSideFile) next.add(f.index);
        }
      }
      setSelectedSet(next);
    } else if (torrentDraft) {
      setSequential(true);
      const next = new Set<number>();
      for (const f of torrentDraft.parsed.files) {
        if (f.isVideo || f.isSideFile || f.priority > 0) next.add(f.index);
      }
      if (next.size === 0 && torrentDraft.parsed.files.length > 0) {
        next.add(torrentDraft.parsed.files[0].index);
      }
      setSelectedSet(next);
    }
  }, [visible, task, torrentDraft]);

  const selectedBytes = useMemo(() => {
    let total = 0;
    for (const f of files) {
      if (selectedSet.has(f.index)) total += f.size;
    }
    return total;
  }, [files, selectedSet]);

  const toggleIndex = (idx: number) => {
    setSelectedSet(prev => {
      const next = new Set(prev);
      if (next.has(idx)) next.delete(idx);
      else next.add(idx);
      return next;
    });
  };

  const selectMediaOnly = () => {
    const next = new Set<number>();
    for (const f of files) {
      if (f.isVideo || f.isSideFile) next.add(f.index);
    }
    setSelectedSet(next);
  };

  const selectAll = () => {
    setSelectedSet(new Set(files.map(f => f.index)));
  };

  const handleConfirm = () => {
    if (files.length === 0) return;
    const sorted = [...files].sort((a, b) => a.index - b.index);
    const priorities = sorted.map(f => (selectedSet.has(f.index) ? 4 : 0));
    if (task) {
      onConfirmTaskFiles(task.taskId, priorities);
    } else if (torrentDraft) {
      onConfirmTorrentDraft(priorities, sequential);
    }
  };

  return (
    <Modal visible={visible} animationType="slide" presentationStyle="pageSheet" onRequestClose={onClose}>
      <View style={[localStyles.container, {backgroundColor: theme.canvas}]}>
        <View style={[styles.licenseHeader, {borderBottomColor: theme.separator}]}>
          <Pressable accessibilityRole="button" accessibilityLabel="取消选文件" onPress={onClose} style={styles.licenseHeaderAction}>
            <Text style={[styles.licenseHeaderActionText, {color: theme.labelSecondary}]}>关闭</Text>
          </Pressable>
          <Text numberOfLines={1} style={[styles.licenseHeaderTitle, {color: theme.label}]}>{title}</Text>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="确认下载所选文件"
            disabled={files.length === 0 || selectedSet.size === 0}
            onPress={handleConfirm}
            style={styles.licenseHeaderAction}
          >
            <Text style={[styles.licenseHeaderActionText, {color: files.length > 0 && selectedSet.size > 0 ? theme.accent : theme.labelTertiary}]}>
              开始下载
            </Text>
          </Pressable>
        </View>

        <View style={localStyles.toolbar}>
          <Pressable accessibilityRole="button" accessibilityLabel="仅选视频与字幕" onPress={selectMediaOnly} style={[localStyles.pill, {backgroundColor: theme.fill}]}>
            <Text style={[localStyles.pillText, {color: theme.label}]}>视频与字幕</Text>
          </Pressable>
          <Pressable accessibilityRole="button" accessibilityLabel="全选文件" onPress={selectAll} style={[localStyles.pill, {backgroundColor: theme.fill}]}>
            <Text style={[localStyles.pillText, {color: theme.label}]}>全选 ({files.length})</Text>
          </Pressable>
          <Text style={[localStyles.summaryText, {color: theme.labelSecondary}]}>
            已选 {selectedSet.size} 项 · {formatByteSize(selectedBytes)}
          </Text>
        </View>

        {torrentDraft ? (
          <View style={[localStyles.seqRow, {backgroundColor: theme.surface}]}>
            <Text style={[localStyles.seqLabel, {color: theme.label}]}>顺序下载分片（利于从头预览）</Text>
            <Switch value={sequential} onValueChange={setSequential} />
          </View>
        ) : null}

        <ScrollView contentContainerStyle={localStyles.list}>
          {files.length === 0 ? (
            <View style={[localStyles.emptyBox, {backgroundColor: theme.surface}]}>
              <Text style={[localStyles.emptyTitle, {color: theme.label}]}>正在向节点探测种子元数据…</Text>
              <Text style={[localStyles.emptySub, {color: theme.labelSecondary}]}>
                磁力元数据拉取通常需要 5–30 秒；出现文件列表后可在此精确勾选剧集和字幕文件。
              </Text>
            </View>
          ) : (
            files.map(file => {
              const checked = selectedSet.has(file.index);
              const badge = file.isVideo ? '视频' : file.isSideFile ? '字幕/弹幕' : '其他';
              return (
                <Pressable
                  key={file.index}
                  accessibilityRole="button"
                  accessibilityLabel={`选择文件 ${file.path}`}
                  onPress={() => toggleIndex(file.index)}
                  style={[
                    localStyles.fileRow,
                    {
                      backgroundColor: theme.surface,
                      borderColor: checked ? theme.accent : theme.separator,
                    },
                  ]}
                >
                  <View
                    style={[
                      localStyles.checkbox,
                      checked
                        ? {borderColor: theme.accent, backgroundColor: theme.accent}
                        : [localStyles.checkboxUnselected, {borderColor: theme.labelTertiary}],
                    ]}
                  >
                    {checked ? <Text style={[localStyles.checkmark, {color: theme.onAccent}]}>✓</Text> : null}
                  </View>
                  <View style={localStyles.fileInfo}>
                    <Text numberOfLines={2} style={[localStyles.fileName, {color: theme.label}]}>{file.path}</Text>
                    <Text style={[localStyles.fileMeta, {color: theme.labelSecondary}]}>
                      {badge} · {formatByteSize(file.size)}{file.progress > 0 ? ` · ${(file.progress * 100).toFixed(0)}%` : ''}
                    </Text>
                  </View>
                </Pressable>
              );
            })
          )}
        </ScrollView>
      </View>
    </Modal>
  );
}

const localStyles = StyleSheet.create({
  container: {flex: 1},
  toolbar: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: orvexSpace[2],
    paddingHorizontal: orvexSpace[4],
    paddingVertical: orvexSpace[3],
  },
  pill: {
    borderRadius: orvexRadius.capsule,
    paddingHorizontal: orvexSpace[3],
    paddingVertical: 6,
  },
  pillText: {fontSize: 13, fontWeight: '600'},
  summaryText: {marginLeft: 'auto', fontSize: 12.5, fontWeight: '500'},
  seqRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    marginHorizontal: orvexSpace[4],
    marginBottom: orvexSpace[3],
    paddingHorizontal: orvexSpace[4],
    paddingVertical: orvexSpace[3],
    borderRadius: orvexRadius.m,
  },
  seqLabel: {fontSize: 14, fontWeight: '500'},
  list: {paddingHorizontal: orvexSpace[4], paddingBottom: orvexSpace[8], gap: orvexSpace[2]},
  emptyBox: {padding: orvexSpace[5], borderRadius: orvexRadius.m, gap: orvexSpace[2]},
  emptyTitle: {fontSize: 15, fontWeight: '600'},
  emptySub: {fontSize: 13, lineHeight: 19},
  fileRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: orvexSpace[3],
    padding: orvexSpace[3],
    borderRadius: orvexRadius.m,
    borderWidth: 1,
  },
  checkbox: {
    width: 22,
    height: 22,
    borderRadius: 6,
    borderWidth: 1.5,
    alignItems: 'center',
    justifyContent: 'center',
  },
  checkboxUnselected: {backgroundColor: 'transparent'},
  checkmark: {fontSize: 13, fontWeight: '700'},
  fileInfo: {flex: 1, gap: 4},
  fileName: {fontSize: 13.5, fontWeight: '500'},
  fileMeta: {fontSize: 12},
});
