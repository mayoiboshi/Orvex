import React from 'react';
import {Pressable, StyleSheet, Text, View} from 'react-native';
import {getOrvexTheme, orvexRadius, orvexSpace, orvexType} from './designTokens';

type Props = {
  children: React.ReactNode;
  dark?: boolean;
  title?: string;
  actionLabel?: string;
  onError?: () => void;
  onRecover?: () => void;
};

type State = {hasError: boolean};

export class ErrorBoundary extends React.Component<Props, State> {
  state: State = {hasError: false};

  static getDerivedStateFromError(): State {
    return {hasError: true};
  }

  componentDidCatch() {
    this.props.onError?.();
  }

  private handleRecover = () => {
    this.setState({hasError: false});
    this.props.onRecover?.();
  };

  render() {
    if (!this.state.hasError) return this.props.children;
    const theme = getOrvexTheme(Boolean(this.props.dark));
    return (
      <View
        accessibilityRole="alert"
        testID="error-boundary-fallback"
        style={[styles.container, {backgroundColor: theme.canvas}]}
      >
        <View style={[styles.card, {backgroundColor: theme.surface, borderColor: theme.separator}]}>
          <Text style={[orvexType.title3, {color: theme.label}]}>
            {this.props.title ?? '页面遇到意外错误'}
          </Text>
          <Text style={[orvexType.subhead, {color: theme.labelSecondary}]}>
            可尝试重新加载此区域；本地视频和已保存记录不会受到影响。
          </Text>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel={this.props.actionLabel ?? '重试'}
            onPress={this.handleRecover}
            style={[styles.button, {backgroundColor: theme.accent}]}
          >
            <Text style={[orvexType.callout, styles.buttonLabel, {color: theme.onAccent}]}>
              {this.props.actionLabel ?? '重试'}
            </Text>
          </Pressable>
        </View>
      </View>
    );
  }
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    alignItems: 'center',
    justifyContent: 'center',
    padding: orvexSpace[5],
  },
  card: {
    width: '100%',
    maxWidth: 420,
    borderRadius: orvexRadius.l,
    borderWidth: StyleSheet.hairlineWidth,
    padding: orvexSpace[5],
    gap: orvexSpace[3],
  },
  button: {
    minHeight: 44,
    borderRadius: orvexRadius.capsule,
    alignItems: 'center',
    justifyContent: 'center',
    paddingHorizontal: orvexSpace[5],
    alignSelf: 'flex-start',
  },
  buttonLabel: {
    fontWeight: '600',
  },
});
