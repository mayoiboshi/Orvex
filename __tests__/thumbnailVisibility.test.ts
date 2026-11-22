import React from 'react';
import ReactTestRenderer from 'react-test-renderer';
import {ScrollView, View} from 'react-native';
import {
  createThumbnailVisibilityScheduler,
  isThumbnailVisible,
  ThumbnailVisibilityViewport,
} from '../src/native/thumbnailVisibility';

test('uses nested item coordinates, root scroll viewport, and horizontal offset', () => {
  const rootViewport = {x: 0, y: 100, width: 400, height: 600};
  const longListViewport = {x: 12, y: 110, width: 376, height: 8_000};
  const nestedItemMeasuredInViewport = {
    x: 16,
    y: 740,
    width: 150,
    height: 225,
  };
  const screen = {x: 0, y: 0, width: 400, height: 900};

  expect(
    isThumbnailVisible(
      nestedItemMeasuredInViewport,
      longListViewport,
      rootViewport,
      screen,
    ),
  ).toBe(false);

  const horizontallyScrolledRail = {x: 20, y: 240, width: 320, height: 100};
  const itemInScrollContent = {x: 390, y: 0, width: 100, height: 100};
  expect(
    isThumbnailVisible(
      itemInScrollContent,
      horizontallyScrolledRail,
      rootViewport,
      screen,
      {x: 180, y: 0},
    ),
  ).toBe(true);
});

test('merges repeated scroll events and removes unmounted viewport listeners', () => {
  jest.useFakeTimers();
  const scheduler = createThumbnailVisibilityScheduler();
  const refresh = jest.fn();
  const unsubscribe = scheduler.subscribe(refresh);

  scheduler.notifyScroll();
  scheduler.notifyScroll();
  scheduler.notifyScroll();
  jest.runOnlyPendingTimers();
  expect(refresh).toHaveBeenCalledTimes(1);

  unsubscribe();
  scheduler.notifyScroll();
  jest.runOnlyPendingTimers();
  expect(refresh).toHaveBeenCalledTimes(1);
  scheduler.dispose();
  jest.useRealTimers();
});

// Portrait playback overlays the tab page: its viewport must not inherit the
// source page's tab-bar exclusion, including the initial, unscrolled layout.
test('player bottom partial row intersects its own full viewport, not the source tab inset', () => {
  const screen = {x: 0, y: 0, width: 430, height: 932};
  const player = {...screen};
  const source = {...screen, height: 840};
  const partialRow = {x: 16, y: 850, width: 398, height: 100};
  expect(isThumbnailVisible(partialRow, player, source, screen)).toBe(false);
  expect(isThumbnailVisible(partialRow, player, player, screen)).toBe(true);
  // A one-pixel intersection is eligible; touching without overlap is not.
  expect(isThumbnailVisible({...partialRow, y: 931}, player, player, screen)).toBe(true);
  expect(isThumbnailVisible({...partialRow, y: 932}, player, player, screen)).toBe(false);
  expect(isThumbnailVisible({...partialRow, y: 960}, player, player, screen)).toBe(false);
  expect(isThumbnailVisible({...partialRow, y: 960}, player, player, screen, {x: 0, y: 40})).toBe(true);
});

test('ThumbnailVisibilityViewport chains caller onLayout and onScroll props', () => {
  const onLayout = jest.fn();
  const onScroll = jest.fn();
  let scrollTree!: ReactTestRenderer.ReactTestRenderer;
  ReactTestRenderer.act(() => {
    scrollTree = ReactTestRenderer.create(
      React.createElement(
        ThumbnailVisibilityViewport,
        {scrollable: true, onLayout, onScroll, children: React.createElement(View, null)},
      ),
    );
  });
  const scrollView = scrollTree.root.findByType(ScrollView);
  const layoutEvent = {nativeEvent: {layout: {x: 0, y: 0, width: 300, height: 600}}};
  const scrollEvent = {nativeEvent: {contentOffset: {x: 10, y: 40}}};
  ReactTestRenderer.act(() => {
    scrollView.props.onLayout(layoutEvent);
    scrollView.props.onScroll(scrollEvent);
  });
  expect(onLayout).toHaveBeenCalledWith(layoutEvent);
  expect(onScroll).toHaveBeenCalledWith(scrollEvent);
  ReactTestRenderer.act(() => {
    scrollTree.unmount();
  });

  const viewOnLayout = jest.fn();
  let viewTree!: ReactTestRenderer.ReactTestRenderer;
  ReactTestRenderer.act(() => {
    viewTree = ReactTestRenderer.create(
      React.createElement(
        ThumbnailVisibilityViewport,
        {onLayout: viewOnLayout, children: React.createElement(View, null)},
      ),
    );
  });
  ReactTestRenderer.act(() => {
    viewTree.root.findByType(View).props.onLayout(layoutEvent);
  });
  expect(viewOnLayout).toHaveBeenCalledWith(layoutEvent);
  ReactTestRenderer.act(() => {
    viewTree.unmount();
  });
});
