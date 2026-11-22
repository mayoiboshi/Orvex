import {analyzeLocalSubtitles, type LocalSubtitleCandidate} from './localSubtitleMatcher';

/** Known metadata can veto a conflict, never grant permission or require confirmation. */
export function analyzeSubtitleDirectory(input: {
  videoName: string;
  videoPath: string;
  authorizedRootId: string;
  candidates: LocalSubtitleCandidate[];
  confirmedWorkId?: string;
  smartEnabled: boolean;
  scanComplete: boolean;
  explicitIntent: 'none' | 'manual' | 'off';
}) {
  const analysis = analyzeLocalSubtitles({videoName: input.videoName, videoPath: input.videoPath,
    authorizedRootId: input.authorizedRootId, confirmedWorkId: input.confirmedWorkId, candidates: input.candidates});
  const highestRank = analysis.candidates[0]?.rank ?? 0;
  return {
    candidates: analysis.candidates.map(item => ({...item, recommended: item.rank > 0 && item.rank === highestRank})),
    ...(input.smartEnabled && input.scanComplete && input.explicitIntent === 'none' && analysis.autoCandidateId
      ? {autoCandidateId: analysis.autoCandidateId} : {}),
  };
}
