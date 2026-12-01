const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '..');
const lockPath = path.join(root, 'package-lock.json');
const outputPath = path.join(root, 'src/about/openSourceLicenses.json');
const podsAcknowledgementsPath = path.join(
  root,
  'ios/Pods/Target Support Files/Pods-OrvexRN/Pods-OrvexRN-acknowledgements.markdown',
);

function licenseDeclaration(value) {
  if (typeof value === 'string') return value;
  if (Array.isArray(value)) return JSON.stringify(value);
  if (value && typeof value === 'object') return JSON.stringify(value);
  return null;
}

function packageNameFromLockPath(lockKey) {
  return lockKey.slice('node_modules/'.length);
}

function packageLicenseFiles(packagePath) {
  if (!fs.existsSync(packagePath)) return [];
  const matches = [];
  function visit(directory, relativePath = '') {
    for (const entry of fs.readdirSync(directory, {withFileTypes: true})) {
      const entryPath = path.join(directory, entry.name);
      const relativeEntryPath = path.join(relativePath, entry.name);
      if (entry.isFile() && /^(license|licence|copying|notice|unlicense)(?:[-_.\s]|$)/i.test(entry.name)) {
        matches.push({filename: relativeEntryPath, text: fs.readFileSync(entryPath, 'utf8')});
      } else if (entry.isDirectory() && !['node_modules', '.git', '.cache'].includes(entry.name)) {
        visit(entryPath, relativeEntryPath);
      }
    }
  }
  visit(packagePath);
  return matches.sort((a, b) => a.filename.localeCompare(b.filename));
}

const lock = JSON.parse(fs.readFileSync(lockPath, 'utf8'));
const packages = [];
const seen = new Set();

for (const [lockKey, lockedPackage] of Object.entries(lock.packages ?? {})) {
  if (!lockKey.startsWith('node_modules/') || lockedPackage.dev === true) continue;

  const packagePath = path.join(root, lockKey);
  let installedPackage = {};
  try {
    installedPackage = JSON.parse(fs.readFileSync(path.join(packagePath, 'package.json'), 'utf8'));
  } catch {
    // The lockfile remains the source of truth when package files are unavailable.
  }

  const name = installedPackage.name || lockedPackage.name || packageNameFromLockPath(lockKey);
  const version = installedPackage.version || lockedPackage.version || null;
  const declaration = licenseDeclaration(installedPackage.license ?? lockedPackage.license);
  const dedupeKey = `${name}\0${version ?? ''}`;
  if (seen.has(dedupeKey)) continue;
  seen.add(dedupeKey);

  packages.push({
    name,
    version,
    license: declaration,
    source: 'package-lock.json and installed package license files',
    licenseFiles: packageLicenseFiles(packagePath),
  });
}

packages.sort((a, b) => a.name.localeCompare(b.name) || (a.version ?? '').localeCompare(b.version ?? ''));
let podAcknowledgements = null;
const libTorrentLicensePath = path.join(root, 'local_pods/LibTorrent/LICENSE');
const libTorrentNotice = fs.existsSync(libTorrentLicensePath)
  ? `\n\n---\n\n### LibTorrent XCFramework\n\n${fs.readFileSync(libTorrentLicensePath, 'utf8')}`
  : '';
if (fs.existsSync(podsAcknowledgementsPath)) {
  podAcknowledgements = {
    name: 'iOS CocoaPods acknowledgements',
    source: 'ios/Pods/Target Support Files/Pods-OrvexRN/Pods-OrvexRN-acknowledgements.markdown',
    text: `${fs.readFileSync(podsAcknowledgementsPath, 'utf8')}${libTorrentNotice}`,
  };
}

fs.mkdirSync(path.dirname(outputPath), {recursive: true});
fs.writeFileSync(outputPath, `${JSON.stringify({
  generatedFrom: ['package-lock.json', 'iOS CocoaPods acknowledgements (when present)'],
  packages,
  podAcknowledgements,
}, null, 2)}\n`);
console.log(`Wrote ${packages.length} package notices to ${path.relative(root, outputPath)}${podAcknowledgements ? ' with CocoaPods acknowledgements' : ''}.`);
