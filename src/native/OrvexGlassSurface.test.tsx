import React from 'react';
import ReactTestRenderer, {act} from 'react-test-renderer';
import {OrvexGlassSurface, OrvexGlassSurfaceProvider} from './OrvexGlassSurface';
import {getOrvexTheme} from '../ui/designTokens';

test.each([
  [true, true],
  [true, false],
  [false, true],
  [false, false],
])('decorative native glass forwards dark=%s and never intercepts touch or accessibility, reduced=%s', async (dark, reduced) => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await act(() => {
    renderer = ReactTestRenderer.create(
      <OrvexGlassSurfaceProvider dark={dark} reduceTransparency={reduced}>
        <OrvexGlassSurface />
      </OrvexGlassSurfaceProvider>,
    );
  });
  try {
    const tree = renderer.toJSON() as ReactTestRenderer.ReactTestRendererJSON;
    expect(tree.props).toMatchObject({
      dark,
      reduceTransparency: reduced,
      opaqueColor: getOrvexTheme(dark).surfaceElevated,
      pointerEvents: 'none',
      accessible: false,
      accessibilityElementsHidden: true,
    });
  } finally {
    await act(() => renderer.unmount());
  }
});

test('explicit dark prop overrides context while undefined preserves provider dark value', async () => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await act(() => {
    renderer = ReactTestRenderer.create(
      <>
        <OrvexGlassSurfaceProvider dark={false} reduceTransparency={false}>
          <OrvexGlassSurface dark />
        </OrvexGlassSurfaceProvider>
        <OrvexGlassSurfaceProvider dark reduceTransparency={false}>
          <OrvexGlassSurface dark={undefined} />
        </OrvexGlassSurfaceProvider>
      </>,
    );
  });
  try {
    const [overridden, preserved] = renderer.toJSON() as ReactTestRenderer.ReactTestRendererJSON[];
    expect(overridden.props.dark).toBe(true);
    expect(preserved.props.dark).toBe(true);
  } finally {
    await act(() => renderer.unmount());
  }
});
