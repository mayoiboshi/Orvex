import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import {Text} from 'react-native';

import {
  getDanmakuState,
  resetMemoryDanmakuFallbackForTests,
  updateDanmakuPreferences,
} from './danmakuBridge';
import {DanmakuSettingsModal} from './DanmakuSettingsModal';

function collectText(tree: TestRenderer.ReactTestRenderer): string {
  return tree.root
    .findAllByType(Text)
    .map(node =>
      Array.isArray(node.props.children)
        ? node.props.children.join('')
        : String(node.props.children ?? ''),
    )
    .join('\n');
}

describe('DanmakuSettingsModal', () => {
  beforeEach(() => {
    resetMemoryDanmakuFallbackForTests();
  });

  it('loads state, validates & adds block rules, tests connection, and saves settings', async () => {
    await updateDanmakuPreferences({
      appId: 'app_1',
      appSecret: 'sec_1',
      blockRules: ['旧屏蔽词'],
    });
    const onClose = jest.fn();
    let tree!: TestRenderer.ReactTestRenderer;
    try {
      await act(async () => {
        tree = TestRenderer.create(
          <DanmakuSettingsModal
            visible
            dark
            foreground="#F3F5FA"
            secondary="#9AA4B8"
            accent="#6E9BFF"
            onClose={onClose}
          />,
        );
        await new Promise<void>(resolve => setImmediate(resolve));
      });

      expect(collectText(tree)).toContain('旧屏蔽词');

      act(() => {
        tree.root.findByProps({accessibilityLabel: '新增弹幕屏蔽词'}).props.onChangeText('re:[invalid(');
      });
      act(() => {
        tree.root.findByProps({accessibilityLabel: '添加屏蔽词'}).props.onPress();
      });
      expect(collectText(tree)).toContain('正则表达式语法无效');

      act(() => {
        tree.root.findByProps({accessibilityLabel: '新增弹幕屏蔽词'}).props.onChangeText('新屏蔽词');
      });
      act(() => {
        tree.root.findByProps({accessibilityLabel: '添加屏蔽词'}).props.onPress();
      });
      expect(collectText(tree)).toContain('新屏蔽词');

      await act(async () => {
        await tree.root.findByProps({accessibilityLabel: '测试弹幕源连接'}).props.onPress();
        await new Promise<void>(resolve => setImmediate(resolve));
      });
      expect(collectText(tree)).toContain('参数格式校验通过');
      const btsSwitch = tree.root.findByProps({accessibilityLabel: '底部弹幕转滚动'});
      expect(btsSwitch.props.value).toBe(true);
      act(() => {
        btsSwitch.props.onValueChange(false);
      });
      await act(async () => {
        await tree.root.findByProps({accessibilityLabel: '保存弹幕设置'}).props.onPress();
        await new Promise<void>(resolve => setImmediate(resolve));
      });
      expect(onClose).toHaveBeenCalledTimes(1);
      const saved = await getDanmakuState();
      expect(saved.blockRules).toEqual(['旧屏蔽词', '新屏蔽词']);
      expect(saved.bottomToScroll).toBe(false);
    } finally {
      if (tree) act(() => tree.unmount());
    }
  });
});
