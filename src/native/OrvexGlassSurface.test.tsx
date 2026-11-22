import React from 'react';
import ReactTestRenderer, {act} from 'react-test-renderer';
import {OrvexGlassSurface, OrvexGlassSurfaceProvider} from './OrvexGlassSurface';

test.each([true, false])('decorative native glass never intercepts touch or accessibility, reduced=%s', async reduced => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await act(() => {renderer = ReactTestRenderer.create(<OrvexGlassSurfaceProvider dark reduceTransparency={reduced}><OrvexGlassSurface /></OrvexGlassSurfaceProvider>);});
  try {
    const tree = renderer.toJSON() as ReactTestRenderer.ReactTestRendererJSON;
    expect(tree.props).toMatchObject({reduceTransparency: reduced, opaqueColor: '#151C28', pointerEvents: 'none', accessible: false, accessibilityElementsHidden: true});
  } finally {await act(() => renderer.unmount());}
});
