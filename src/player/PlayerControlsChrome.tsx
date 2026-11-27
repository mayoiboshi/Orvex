import React from 'react';
import {Modal, Pressable, ScrollView, StyleSheet, Text, View} from 'react-native';
import {useSafeAreaInsets} from 'react-native-safe-area-context';

import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {styles} from '../ui/styles';

export function formatBytes(bytes: number): string {
  if (bytes < 1024) return `${Math.floor(bytes)} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(0)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

export function PlayerAdvancedContainer({
  portrait,
  visible,
  dark,
  foreground,
  accent,
  onClose,
  onDismiss,
  children,
}: {
  portrait: boolean;
  visible: boolean;
  dark: boolean;
  foreground: string;
  accent: string;
  onClose: () => void;
  onDismiss: () => void;
  children: React.ReactNode;
}) {
  const insets = useSafeAreaInsets();
  const controls = (
    <View
      testID="player-advanced-controls"
      style={!visible && styles.playerAdvancedHidden}
      accessibilityElementsHidden={!visible}
      importantForAccessibility={visible ? 'auto' : 'no-hide-descendants'}
    >
      {children}
    </View>
  );
  return (
    <>
      {!portrait ? controls : null}
      <Modal
        testID="portrait-settings-modal"
        visible={portrait && visible}
        animationType="slide"
        presentationStyle="pageSheet"
        onRequestClose={onClose}
        onDismiss={onDismiss}
      >
        <View
          style={[
            styles.portraitSettingsSheet,
            dark ? styles.portraitSheetDark : styles.portraitSheetLight,
            {paddingTop: Math.max(16, insets.top), paddingBottom: Math.max(16, insets.bottom)},
          ]}
        >
          <View style={styles.playerFolderHeader}>
            <Text accessibilityRole="header" style={[styles.cardTitleSmall, {color: foreground}]}>
              播放设置
            </Text>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="关闭播放设置"
              onPress={onClose}
              style={styles.backButton}
            >
              <Text style={{color: accent}}>完成</Text>
            </Pressable>
          </View>
          <ScrollView>{portrait ? controls : null}</ScrollView>
        </View>
      </Modal>
    </>
  );
}

export function QueueStepButton({
  label,
  disabled,
  foreground,
  accent,
  onPress,
}: {
  label: string;
  disabled: boolean;
  foreground: string;
  accent: string;
  onPress: () => void;
}) {
  const queueButtonTextStyle = {color: disabled ? '#7C8795' : accent || foreground};
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={label}
      accessibilityState={{disabled}}
      disabled={disabled}
      onPress={onPress}
      style={[styles.playbackQueueButton, disabled && styles.playerOptionDisabled]}
    >
      <OrvexGlassSurface style={StyleSheet.absoluteFill} />
      <Text style={[styles.playbackQueueButtonText, queueButtonTextStyle]}>{label}</Text>
    </Pressable>
  );
}

export function PlayerOption({
  label,
  selected,
  disabled = false,
  hint,
  foreground,
  accent,
  onPress,
}: {
  label: string;
  selected: boolean;
  disabled?: boolean;
  hint?: string;
  foreground: string;
  accent: string;
  onPress: () => void;
}) {
  return (
    <Pressable
      accessibilityRole="radio"
      accessibilityLabel={label}
      accessibilityHint={hint}
      accessibilityState={{checked: selected}}
      disabled={disabled}
      onPress={onPress}
      style={[
        styles.playerOption,
        disabled && styles.playerOptionDisabled,
        selected && {borderColor: accent, backgroundColor: `${accent}24`},
      ]}
    >
      <Text style={[styles.playerOptionText, {color: selected ? accent : foreground}]}>{label}</Text>
    </Pressable>
  );
}
