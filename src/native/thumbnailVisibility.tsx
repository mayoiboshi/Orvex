import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import {
  ScrollView,
  View,
  useWindowDimensions,
  type LayoutChangeEvent,
  type ScrollViewProps,
  type ScrollViewInstance,
  type ViewProps,
  type ViewInstance,
} from 'react-native';

export type ThumbnailRect = {x: number; y: number; width: number; height: number};
type Rect = ThumbnailRect;
type VisibilityEntry = {
  rect: Rect;
  setVisible: (visible: boolean) => void;
  visible: boolean;
};
type LocalViewport = {
  register: (key: string, node: ViewInstance, setVisible: (visible: boolean) => void) => void;
  unregister: (key: string) => void;
};
type Scheduler = {
  subscribe: (listener: () => void) => () => void;
  notifyScroll: () => void;
  setRootFrame: (frame: Rect) => void;
  getRootFrame: () => Rect | null;
  dispose: () => void;
};

const SchedulerContext = createContext<Scheduler | null>(null);
const ViewportContext = createContext<LocalViewport | null>(null);

function createScheduler(): Scheduler {
  const listeners = new Set<() => void>();
  let timer: ReturnType<typeof setTimeout> | undefined;
  let lastRunAt = 0;
  let rootFrame: Rect | null = null;
  const flush = () => {
    timer = undefined;
    lastRunAt = Date.now();
    listeners.forEach(listener => listener());
  };
  return {
    subscribe(listener) {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    notifyScroll() {
      if (timer) return;
      const wait = Math.max(0, 120 - (Date.now() - lastRunAt));
      timer = setTimeout(flush, wait);
    },
    setRootFrame(frame) {
      rootFrame = frame;
    },
    getRootFrame() {
      return rootFrame;
    },
    dispose() {
      if (timer) clearTimeout(timer);
      timer = undefined;
      listeners.clear();
    },
  };
}

export const createThumbnailVisibilityScheduler = createScheduler;

export function rectIntersectsViewport(
  rect: Rect,
  viewport: Rect,
): boolean {
  return (
    rect.width > 0 &&
    rect.height > 0 &&
    rect.x < viewport.x + viewport.width &&
    rect.x + rect.width > viewport.x &&
    rect.y < viewport.y + viewport.height &&
    rect.y + rect.height > viewport.y
  );
}

function intersectRects(left: Rect, right: Rect): Rect {
  const x = Math.max(left.x, right.x);
  const y = Math.max(left.y, right.y);
  return {
    x,
    y,
    width: Math.max(0, Math.min(left.x + left.width, right.x + right.width) - x),
    height: Math.max(0, Math.min(left.y + left.height, right.y + right.height) - y),
  };
}

export function isThumbnailVisible(
  itemInViewport: Rect,
  viewportOnScreen: Rect,
  rootOnScreen: Rect,
  screen: Rect,
  contentOffset = {x: 0, y: 0},
): boolean {
  const visibleFrame = intersectRects(intersectRects(viewportOnScreen, rootOnScreen), screen);
  const itemOnScreen = {
    ...itemInViewport,
    x: viewportOnScreen.x + itemInViewport.x - contentOffset.x,
    y: viewportOnScreen.y + itemInViewport.y - contentOffset.y,
  };
  return rectIntersectsViewport(itemOnScreen, visibleFrame);
}

export function ThumbnailVisibilityProvider({
  children,
}: {
  children: React.ReactNode;
}) {
  const scheduler = useMemo(() => createScheduler(), []);
  useEffect(() => () => scheduler.dispose(), [scheduler]);
  return (
    <SchedulerContext.Provider value={scheduler}>
      {children}
    </SchedulerContext.Provider>
  );
}

export function useNotifyThumbnailScroll() {
  const scheduler = useContext(SchedulerContext);
  return scheduler?.notifyScroll ?? (() => undefined);
}

export function ThumbnailVisibilityViewport({
  children,
  horizontal = false,
  scrollable = false,
  root = false,
  rootBottomInset = 0,
  style,
  contentContainerStyle,
  showsHorizontalScrollIndicator,
  showsVerticalScrollIndicator,
  onLayout: externalOnLayout,
  onScroll: externalOnScroll,
  ...viewProps
}: ViewProps & {
  children: React.ReactNode;
  horizontal?: boolean;
  /** A nested vertical scroll viewport that must notify local thumbnail visibility. */
  scrollable?: boolean;
  root?: boolean;
  rootBottomInset?: number;
  contentContainerStyle?: ScrollViewProps['contentContainerStyle'];
  showsHorizontalScrollIndicator?: boolean;
  showsVerticalScrollIndicator?: boolean;
  onScroll?: ScrollViewProps['onScroll'];
}) {
  const scheduler = useContext(SchedulerContext);
  const {width: windowWidth, height: windowHeight} = useWindowDimensions();
  const hostRef = useRef<ViewInstance | ScrollViewInstance | null>(null);
  const frameRef = useRef<Rect>({x: 0, y: 0, width: 0, height: 0});
  const offsetRef = useRef({x: 0, y: 0});
  const entriesRef = useRef(new Map<string, VisibilityEntry>());
  const layoutTimerRef = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);

  const refreshVisibility = useCallback(() => {
    const host = hostRef.current;
    if (!host) return;
    host.measureInWindow((x, y, width, height) => {
      frameRef.current = {x, y, width, height};
      const rootFrame = scheduler?.getRootFrame();
      const visibleFrame = root ? frameRef.current : rootFrame ?? {
        x: 0,
        y: 0,
        width: windowWidth,
        height: windowHeight,
      };
      const viewport = {x, y, width, height};
      const rootBounds = {
        x: Math.max(0, visibleFrame.x),
        y: Math.max(0, visibleFrame.y),
        width: Math.max(0, Math.min(visibleFrame.x + visibleFrame.width, windowWidth) - Math.max(0, visibleFrame.x)),
        height: Math.max(0, Math.min(visibleFrame.y + visibleFrame.height, windowHeight) - Math.max(0, visibleFrame.y)),
      };
      entriesRef.current.forEach(entry => {
        const visible = isThumbnailVisible(
          entry.rect,
          viewport,
          rootBounds,
          {x: 0, y: 0, width: windowWidth, height: windowHeight},
          offsetRef.current,
        );
        if (visible !== entry.visible) {
          entry.visible = visible;
          entry.setVisible(visible);
        }
      });
    });
  }, [root, scheduler, windowHeight, windowWidth]);

  const queueLayoutRefresh = useCallback(() => {
    if (layoutTimerRef.current) return;
    layoutTimerRef.current = setTimeout(() => {
      layoutTimerRef.current = undefined;
      refreshVisibility();
    }, 16);
  }, [refreshVisibility]);

  useEffect(
    () => scheduler?.subscribe(refreshVisibility),
    [refreshVisibility, scheduler],
  );
  useEffect(
    () => () => {
      if (layoutTimerRef.current) clearTimeout(layoutTimerRef.current);
      entriesRef.current.clear();
    },
    [],
  );

  const localViewport = useMemo<LocalViewport>(
    () => ({
      register(key, node, setVisible) {
        const existing = entriesRef.current.get(key);
        entriesRef.current.set(key, {
          rect: existing?.rect ?? {x: 0, y: 0, width: 0, height: 0},
          setVisible,
          visible: existing?.visible ?? false,
        });
        const host = hostRef.current;
        if (!host) return;
        node.measureLayout(
          host,
          (x, y, width, height) => {
            const current = entriesRef.current.get(key);
            if (!current) return;
            current.rect = {x, y, width, height};
            queueLayoutRefresh();
          },
          () => undefined,
        );
      },
      unregister(key) {
        entriesRef.current.delete(key);
      },
    }),
    [queueLayoutRefresh],
  );

  const measureHost = useCallback(() => {
    const host = hostRef.current;
    if (!host) return;
    host.measureInWindow((x, y, width, height) => {
      frameRef.current = {x, y, width, height};
      if (root) {
        scheduler?.setRootFrame({
          x,
          y,
          width,
          height: Math.max(0, height - rootBottomInset),
        });
      }
      refreshVisibility();
      if (root) scheduler?.notifyScroll();
    });
  }, [refreshVisibility, root, rootBottomInset, scheduler]);
  const onHostLayout = useCallback(
    (event: LayoutChangeEvent) => {
      externalOnLayout?.(event);
      measureHost();
    },
    [externalOnLayout, measureHost],
  );
  useEffect(() => {
    if (root) measureHost();
  }, [measureHost, root]);
  const onHorizontalScroll = useCallback(
    (event: Parameters<NonNullable<ScrollViewProps['onScroll']>>[0]) => {
      externalOnScroll?.(event);
      offsetRef.current = {
        x: event.nativeEvent.contentOffset.x,
        y: event.nativeEvent.contentOffset.y,
      };
      scheduler?.notifyScroll();
    },
    [externalOnScroll, scheduler],
  );

  return (
    <ViewportContext.Provider value={localViewport}>
      {horizontal || root || scrollable ? (
        <ScrollView
          {...(viewProps as ScrollViewProps)}
          ref={hostRef as React.RefObject<ScrollViewInstance>}
          horizontal={horizontal}
          onLayout={onHostLayout}
          onScroll={onHorizontalScroll}
          scrollEventThrottle={120}
          showsHorizontalScrollIndicator={showsHorizontalScrollIndicator}
          showsVerticalScrollIndicator={showsVerticalScrollIndicator}
          style={style}
          contentContainerStyle={contentContainerStyle}
        >
          {children}
        </ScrollView>
      ) : (
        <View
          {...viewProps}
          ref={hostRef as React.RefObject<ViewInstance>}
          onLayout={onHostLayout}
          style={style}
        >
          {children}
        </View>
      )}
    </ViewportContext.Provider>
  );
}

export function ThumbnailVisibilityItem({
  itemKey,
  children,
  style,
}: {
  itemKey: string;
  children: (visible: boolean) => React.ReactNode;
  style?: ViewProps['style'];
}) {
  const viewport = useContext(ViewportContext);
  const [visible, setVisible] = useState(false);
  const visibleRef = useRef(false);
  const changeVisibility = useCallback((next: boolean) => {
    if (visibleRef.current === next) return;
    visibleRef.current = next;
    setVisible(next);
  }, []);
  useEffect(() => () => viewport?.unregister(itemKey), [itemKey, viewport]);

  const itemRef = useRef<ViewInstance | null>(null);
  const onLayout = useCallback(
    (_event: LayoutChangeEvent) => {
      const node = itemRef.current;
      if (node) viewport?.register(itemKey, node, changeVisibility);
    },
    [changeVisibility, itemKey, viewport],
  );

  return (
    <View ref={itemRef} onLayout={onLayout} style={style}>
      {children(visible)}
    </View>
  );
}
