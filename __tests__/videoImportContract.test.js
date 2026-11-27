/* eslint-env node, jest */
const fs = require('fs');
const path = require('path');
const {readNativeComponentsSource, readNativeFile} = require('../scripts/readNativeSource');

test('single-file picker fallback extensions match the existing folder scanner', () => {
  const native = readNativeComponentsSource();
  const folder = fs.readFileSync(path.join(__dirname, '../src/media/folderLibrary.ts'), 'utf8');
  const nativeList = native.match(/extensions = \[NSSet setWithArray:@\[([^\]]+)\]\]/)?.[1] ?? '';
  const folderList = folder.match(/const VIDEO_EXTENSIONS = new Set\(\[([^\]]+)\]/)?.[1] ?? '';
  const nativeExtensions = [...nativeList.matchAll(/@"([^" ]+)"/g)].map(match => match[1]);
  const folderExtensions = [...folderList.matchAll(/'([^' ]+)'/g)].map(match => match[1]);
  expect(nativeExtensions.length).toBeGreaterThan(0);
  expect(nativeExtensions.sort()).toEqual(folderExtensions.sort());
});

test('video picker accepts one existing video file; folder import uses its separate picker', () => {
  const native = readNativeComponentsSource();
  const commonMm = readNativeFile('Native/OrvexNativeCommon.mm');
  const videoTypes = commonMm.slice(commonMm.indexOf('NSArray<UTType *> *OrvexVideoPickerTypes('), commonMm.indexOf('BOOL OrvexIsVideoImportCandidate('));
  const videoCandidate = commonMm.slice(commonMm.indexOf('BOOL OrvexIsVideoImportCandidate('), commonMm.indexOf('void *OrvexOutputVolumeObservationContext'));
  const picker = native.slice(native.indexOf('RCT_EXPORT_METHOD(pickFileReference:'), native.indexOf('RCT_EXPORT_METHOD(inspectFileReference:'));
  expect(videoTypes).not.toContain('UTTypeFolder');
  expect(videoCandidate).toContain('NSURLIsRegularFileKey');
  expect(picker).toContain('initForOpeningContentTypes:OrvexVideoPickerTypes() asCopy:NO');
  expect(picker).toContain('allowsMultipleSelection=NO');
  expect(native).toContain('OrvexIsVideoImportCandidate(readURL)');
  expect(native).toContain('initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO');
});
