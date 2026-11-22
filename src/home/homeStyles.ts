import {StyleSheet} from 'react-native';
import {orvexRadius, orvexType} from '../ui/designTokens';

/** Orvex Glass V2 content surfaces are solid; native glass remains on action/navigation layers. */
export const homeStyles = StyleSheet.create({
  resumeSection: {gap: 12},
  hero: {minHeight: 285, borderRadius: orvexRadius.xl, overflow: 'hidden', justifyContent: 'flex-end'},
  heroWide: {minHeight: 270},
  heroContent: {padding: 20, gap: 8, marginTop: 48},
  heroGradient: {backgroundImage: 'linear-gradient(180deg, rgba(7,18,29,0.08) 0%, rgba(7,18,29,0.45) 35%, rgba(7,18,29,0.94) 80%, rgba(7,18,29,0.98) 100%)'},
  heroPlayRow: {alignItems: 'flex-start', marginTop: 10},
  heroForeground: {color: '#FFFFFF'},
  heroSecondary: {color: '#E0E8F3'},
  heroTitle: {...orvexType.title1, marginBottom: 2},
  heroProgress: {marginTop: 14},
  emptyContent: {marginTop: 0, paddingVertical: 28},
  resumeCards: {flexDirection: 'row', alignItems: 'flex-start', gap: 12},
  resumeCardSlot: {width: '46%', maxWidth: 210, minWidth: 0},
  resumeCard: {width: '100%', gap: 8},
  resumeArtwork: {width: '100%', aspectRatio: 1.68, borderRadius: orvexRadius.s, overflow: 'hidden'},
  resumeCopy: {minWidth: 0, gap: 4},
  resumeTitle: {...orvexType.footnote, fontWeight: '600'},
  libraryCard: {padding: 16, borderRadius: orvexRadius.l, gap: 12},
});
