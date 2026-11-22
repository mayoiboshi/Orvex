import {createProjectionRevision} from '../src/media/projectionRevision';

test('semantic equality is stable; changes and restoration advance opaque marker', () => {
  const revision = createProjectionRevision();
  const first = revision('private filename');
  expect(revision('private filename')).toBe(first);
  expect(first).toMatch(/^orvex-player-projection-model:\d+:1$/);
  expect(first).not.toContain('filename');
  const changed = revision('different order');
  expect(changed).not.toBe(first);
  expect(revision('private filename')).not.toBe(first);
});
test('a remounted browser cannot reuse an old committed revision identity', () => {
  expect(createProjectionRevision()('same')).not.toBe(createProjectionRevision()('same'));
});
