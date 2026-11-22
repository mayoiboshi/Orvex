import {homeRecentGridLayout} from './homeRecentGrid';

describe('HOME-V1.1 poster grid', () => {
  it.each([360, 393, 430])('uses three columns on %i point phones', width => {
    expect(homeRecentGridLayout(width, 1).columns).toBe(3);
  });
  it.each([834, 1024, 1366])('uses six columns on %i point iPads', width => {
    expect(homeRecentGridLayout(width, 1).columns).toBe(6);
  });
  it('reduces columns for accessibility text and narrow split view', () => {
    expect(homeRecentGridLayout(393, 1.6).columns).toBe(2);
    expect(homeRecentGridLayout(834, 1.6).columns).toBe(4);
    expect(homeRecentGridLayout(320, 1.6).columns).toBe(2);
    expect(homeRecentGridLayout(200, 2).columns).toBe(1);
  });
  it.each([200, 320, 360, 393, 430, 600, 760, 834, 1024, 1366])('fits columns inside %i point viewport', width => {
    for (const scale of [1, 1.6, 2]) {
      const layout = homeRecentGridLayout(width, scale);
      expect(layout.cardWidth).toBeGreaterThanOrEqual(0);
      expect(layout.cardWidth * layout.columns + layout.gap * (layout.columns - 1)).toBeCloseTo(layout.availableWidth);
    }
  });
});
