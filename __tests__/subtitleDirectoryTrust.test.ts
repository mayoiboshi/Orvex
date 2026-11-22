import AsyncStorage from '@react-native-async-storage/async-storage';
import {createSubtitleDirectoryTrustScope, subtitleTrustKey, validSubtitleTrustScope, type SubtitleDirectoryTrustScope} from '../src/subtitles/subtitleDirectoryTrust';
import {confirmSubtitleDirectoryTrust, isSubtitleDirectoryTrusted, revokeSubtitleDirectoryTrust, revokeSubtitleDirectoryRootTrust, clearSubtitleDirectoryTrust} from '../src/subtitles/subtitleDirectoryTrustStore';
import type {ImportedMedia} from '../src/media/libraryState';
import type {AnimeMetadataRecord, AnimeSubject} from '../src/metadata/animeModels';
import {ANIME_MATCHER_VERSION, animeMediaFingerprint} from '../src/metadata/metadataMatcher';

const rootId = '00000000-0000-4000-8000-000000000001';
const media: ImportedMedia = {id: '00000000-0000-4000-8000-000000000002', name: 'Detective Conan 0615.mkv', relativePath: 'unused', importedAtMs: 0,
  folderRootId: rootId, folderGrant: 'private-bookmark', folderPath: 'Conan/Detective Conan 0615.mkv'};
const root = {id: rootId, name: 'Library', grant: media.folderGrant!, identity: '00000000-0000-4000-8000-000000000099:12345'};
const subject: AnimeSubject = {id: 899, type: 2, name: 'Detective Conan', nameCn: '名侦探柯南', summary: '', date: '', platform: '', totalEpisodes: null, score: null, rank: null, aliases: [], posterUrl: null};
const record: AnimeMetadataRecord = {mediaId: media.id, query: 'Detective Conan', status: 'matched', updatedAtMs: 0, matcherVersion: ANIME_MATCHER_VERSION,
  mediaFingerprint: animeMediaFingerprint(media), subject, candidates: [], manual: true};
const input = {media, root, acquiredRootIdentity: root.identity, records: {[media.id]: record}};
const scope: SubtitleDirectoryTrustScope = {rootId, rootIdentity: root.identity, parent: 'Conan', workId: 'bangumi:899'};
const key = '@orvex/subtitle-directory-trust/v1';
const storageSet = jest.mocked(AsyncStorage.setItem).getMockImplementation()!;
beforeEach(async () => {jest.restoreAllMocks(); jest.mocked(AsyncStorage.setItem).mockImplementation(storageSet); await AsyncStorage.clear(); await clearSubtitleDirectoryTrust();});

test('scope requires saved reliable work, matching existing grant and acquired stable root identity', () => {
  expect(createSubtitleDirectoryTrustScope(input)).toEqual(scope);
  for (const changed of [
    {...input, records: {}}, {...input, root: undefined}, {...input, acquiredRootIdentity: undefined},
    {...input, acquiredRootIdentity: 'other-root'}, {...input, root: {...root, identity: undefined}},
    {...input, media: {...media, folderRootId: 'other'}}, {...input, media: {...media, folderGrant: 'other-bookmark'}},
    {...input, media: {...media, folderPath: 'Conan/../Other/video.mkv'}},
    {...input, records: {[media.id]: {...record, status: 'needsReview' as const}}},
    {...input, records: {[media.id]: {...record, subject: {...subject, id: 0}}}},
    {...input, records: {[media.id]: {...record, subject: {...subject, type: 1}}}},
    {...input, records: {[media.id]: {...record, manual: false, matcherVersion: -1}}},
    {...input, records: {[media.id]: {...record, manual: false, mediaFingerprint: 'stale'}}},
  ]) expect(createSubtitleDirectoryTrustScope(changed)).toBeUndefined();
  expect(createSubtitleDirectoryTrustScope({...input, records: {[media.id]: {...record, manual: false}}})).toEqual(scope);
});

test('scope canonical form never merges siblings, paths, work, grants, case or Unicode aliases', () => {
  for (const parent of ['../Conan','Conan/../Else','Conan//Season','/Conan','Conan\\Season','Conan/%2e%2e','Conan/\u0000','Conan/']) {
    expect(validSubtitleTrustScope({...scope, parent})).toBe(false);
  }
  expect(validSubtitleTrustScope({...scope, parent: ''})).toBe(true);
  expect(validSubtitleTrustScope({...scope, rootIdentity: 'location:' + 'a'.repeat(64)})).toBe(false);
  expect(createSubtitleDirectoryTrustScope({...input, root: {...root, identity: 'location:abc'}, acquiredRootIdentity: 'location:abc'})).toBeUndefined();
  expect(validSubtitleTrustScope({...scope, workId: 'local-episodes:conan'})).toBe(false);
  for (const change of [{parent: 'conan'}, {parent: 'Conan/S01'}, {parent: 'Other'}, {workId: 'bangumi:900'}, {rootIdentity: root.identity.replace(/5$/, '6')}, {rootId: rootId.replace(/1$/, '3')}]) {
    expect(subtitleTrustKey({...scope, ...change})).not.toBe(subtitleTrustKey(scope));
  }
  expect(subtitleTrustKey({...scope, parent: 'e\u0301'})).not.toBe(subtitleTrustKey({...scope, parent: 'é'}));
});

test('persistent confirmations are exact, explicitly revoked and contain no bookmark', async () => {
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
  const withExtraPrivateData = {...scope, grant: 'private-bookmark'};
  await confirmSubtitleDirectoryTrust(withExtraPrivateData);
  await confirmSubtitleDirectoryTrust(scope);
  expect(await isSubtitleDirectoryTrusted({...scope})).toBe(true);
  for (const change of [{parent: ''},{parent: 'Conan/S01'},{parent: 'Other'},{workId: 'bangumi:900'},{rootIdentity: root.identity.replace(/5$/, '6')}]) {
    expect(await isSubtitleDirectoryTrusted({...scope, ...change})).toBe(false);
  }
  const saved = await AsyncStorage.getItem(key);
  expect(saved).not.toContain('private-bookmark');
  expect(JSON.parse(saved!).scopes).toHaveLength(1);
  await revokeSubtitleDirectoryTrust(scope);
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
  expect(await AsyncStorage.getAllKeys()).toEqual([key]);
});

test('serialized mutations do not lose other confirmations or resurrect revoked ones', async () => {
  const other = {...scope, parent: 'Other'};
  await Promise.all([confirmSubtitleDirectoryTrust(scope), confirmSubtitleDirectoryTrust(other), revokeSubtitleDirectoryTrust(scope)]);
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
  expect(await isSubtitleDirectoryTrusted(other)).toBe(true);
  await revokeSubtitleDirectoryRootTrust(rootId);
  expect(await isSubtitleDirectoryTrusted(other)).toBe(false);
  await confirmSubtitleDirectoryTrust(scope);
  await clearSubtitleDirectoryTrust();
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
});

test('confirmation captures caller input before asynchronous storage work', async () => {
  const mutable = {...scope};
  const saving = confirmSubtitleDirectoryTrust(mutable);
  mutable.parent = 'Other';
  await saving;
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(true);
  expect(await isSubtitleDirectoryTrusted(mutable)).toBe(false);
});

test('unsupported/corrupt storage fails closed without migrating existing production schema', async () => {
  await AsyncStorage.setItem('@orvex/folders/v1', 'untouched-folders');
  await AsyncStorage.setItem('@orvex/library/v1', 'untouched-library');
  for (const raw of ['{', JSON.stringify({schemaVersion: 2, scopes: [scope]}), JSON.stringify({schemaVersion: 1, scopes: [{...scope, parent: '../escape'}]})]) {
    await AsyncStorage.setItem(key, raw);
    expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
    await expect(confirmSubtitleDirectoryTrust(scope)).rejects.toThrow();
    expect(await AsyncStorage.getItem(key)).toBe(raw);
  }
  await clearSubtitleDirectoryTrust();
  await confirmSubtitleDirectoryTrust(scope);
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(true);
  expect(await AsyncStorage.getItem('@orvex/folders/v1')).toBe('untouched-folders');
  expect(await AsyncStorage.getItem('@orvex/library/v1')).toBe('untouched-library');
});

test('failed persistence does not report confirmation success; queue can recover', async () => {
  jest.spyOn(AsyncStorage, 'setItem').mockRejectedValueOnce(new Error('disk full'));
  await expect(confirmSubtitleDirectoryTrust(scope)).rejects.toThrow('disk full');
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
  await confirmSubtitleDirectoryTrust(scope);
  jest.spyOn(AsyncStorage, 'getItem').mockRejectedValueOnce(new Error('unavailable'));
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(true);
});

test('failed stale rollback stays fail-closed across persistent recovery, never restores other revoked scopes', async () => {
  const pendingKey = '@orvex/subtitle-directory-trust/pending-v1';
  let current = true;
  const realSet = storageSet;
  let mainWrites = 0;
  jest.spyOn(AsyncStorage, 'setItem').mockImplementation(async (storageKey, value) => {
    if (storageKey === key) {
      mainWrites += 1;
      if (mainWrites > 1) throw new Error('rollback unavailable');
      await realSet(storageKey, value); current = false; return;
    }
    return realSet(storageKey, value);
  });
  await expect(confirmSubtitleDirectoryTrust(scope, () => current)).rejects.toThrow('rollback unavailable');
  expect(await AsyncStorage.getItem(pendingKey)).not.toBeNull();
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
  jest.mocked(AsyncStorage.setItem).mockImplementation(storageSet);
  // Recovery is persisted state only, so it also applies after process restart.
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
  expect(await AsyncStorage.getItem(pendingKey)).toBeNull();
  expect(JSON.parse((await AsyncStorage.getItem(key))!).scopes).toEqual([]);
  await confirmSubtitleDirectoryTrust(scope);
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(true);
});

test('interrupted confirmation marker removes only its scope, malformed marker blocks reads and clear repairs', async () => {
  const pendingKey = '@orvex/subtitle-directory-trust/pending-v1';
  const unrelated = {...scope, parent: 'Other'};
  await confirmSubtitleDirectoryTrust(scope); await confirmSubtitleDirectoryTrust(unrelated);
  await AsyncStorage.setItem(pendingKey, JSON.stringify({schemaVersion: 1, scope}));
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
  expect(await isSubtitleDirectoryTrusted(unrelated)).toBe(true);
  await AsyncStorage.setItem(pendingKey, '{broken');
  expect(await isSubtitleDirectoryTrusted(unrelated)).toBe(false);
  await expect(confirmSubtitleDirectoryTrust(scope)).rejects.toThrow();
  await clearSubtitleDirectoryTrust();
  expect(await AsyncStorage.getItem(pendingKey)).toBeNull();
});


test('failed precise revoke denies the old saved record until explicit new confirmation succeeds', async () => {
  await confirmSubtitleDirectoryTrust(scope);
  jest.spyOn(AsyncStorage, 'setItem').mockRejectedValueOnce(new Error('marker unavailable'));
  await expect(revokeSubtitleDirectoryTrust(scope)).rejects.toThrow('marker unavailable');
  expect(JSON.parse((await AsyncStorage.getItem(key))!).scopes).toHaveLength(1);
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
  await confirmSubtitleDirectoryTrust(scope);
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(true);
});

test('failed root revoke denies only that root until explicitly reconfirmed', async () => {
  const unrelated = {...scope, rootId: rootId.replace(/1$/, '3')};
  await confirmSubtitleDirectoryTrust(scope); await confirmSubtitleDirectoryTrust(unrelated);
  jest.spyOn(AsyncStorage, 'setItem').mockRejectedValueOnce(new Error('marker unavailable'));
  await expect(revokeSubtitleDirectoryRootTrust(rootId)).rejects.toThrow('marker unavailable');
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
  expect(await isSubtitleDirectoryTrusted(unrelated)).toBe(true);
  await confirmSubtitleDirectoryTrust(scope);
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(true);
});

test('older confirmation cannot clear a newer root revoke deny when that revoke cannot persist', async () => {
  const pendingKey = '@orvex/subtitle-directory-trust/pending-v1';
  const remove = jest.mocked(AsyncStorage.removeItem).getMockImplementation()!;
  let reached!: () => void, finish!: () => void;
  const reachedCommit = new Promise<void>(resolve => {reached = resolve;});
  const finishCommit = new Promise<void>(resolve => {finish = resolve;});
  jest.spyOn(AsyncStorage, 'removeItem').mockImplementationOnce(async storageKey => {
    reached(); await finishCommit; return remove(storageKey);
  });
  const confirming = confirmSubtitleDirectoryTrust(scope);
  await reachedCommit;
  const revoking = revokeSubtitleDirectoryRootTrust(rootId);
  jest.spyOn(AsyncStorage, 'setItem').mockImplementationOnce(async (storageKey, value) => {
    if (storageKey === pendingKey) throw new Error('cannot persist later revoke');
    return storageSet(storageKey, value);
  });
  finish(); await confirming;
  await expect(revoking).rejects.toThrow('cannot persist later revoke');
  expect(await isSubtitleDirectoryTrusted(scope)).toBe(false);
});
