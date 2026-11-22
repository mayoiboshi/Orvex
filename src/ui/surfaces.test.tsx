import React from 'react';
import {Text} from 'react-native';
import ReactTestRenderer, {act} from 'react-test-renderer';
import {OrvexGlassSurfaceProvider} from '../native/OrvexGlassSurface';
import {getOrvexTheme} from './designTokens';
import {GlassActionCapsule, PageHeader, SurfaceCard} from './surfaces';

describe('surfaces primitives', () => {
  test('SurfaceCard renders a solid surface without native glass', async () => {
    let renderer!: ReactTestRenderer.ReactTestRenderer;
    await act(() => {
      renderer = ReactTestRenderer.create(
        <SurfaceCard dark testID="solid-card">
          <Text>Content</Text>
        </SurfaceCard>,
      );
    });
    try {
      const tree = renderer.toJSON() as ReactTestRenderer.ReactTestRendererJSON;
      expect(tree.props.testID).toBe('solid-card');
      expect(tree.props.style).toEqual(
        expect.arrayContaining([
          expect.objectContaining({
            backgroundColor: getOrvexTheme(true).surface,
            borderColor: getOrvexTheme(true).separator,
          }),
        ]),
      );
      expect(renderer.root.findAllByType('OrvexGlassSurface' as never)).toHaveLength(0);
    } finally {
      await act(() => renderer.unmount());
    }
  });

  test('PageHeader renders title, subtitle, and trailing GlassActionCapsule', async () => {
    let renderer!: ReactTestRenderer.ReactTestRenderer;
    await act(() => {
      renderer = ReactTestRenderer.create(
        <OrvexGlassSurfaceProvider dark={false} reduceTransparency={false}>
          <PageHeader
            dark={false}
            title="媒体库"
            subtitle="8 部作品"
            trailing={
              <GlassActionCapsule testID="header-capsule">
                <Text>+</Text>
              </GlassActionCapsule>
            }
          />
        </OrvexGlassSurfaceProvider>,
      );
    });
    try {
      expect(renderer.root.findByProps({accessibilityRole: 'header'}).props.children).toBe('媒体库');
      expect(renderer.root.findByProps({testID: 'header-capsule'})).toBeTruthy();
    } finally {
      await act(() => renderer.unmount());
    }
  });
});
