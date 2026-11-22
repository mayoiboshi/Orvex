// Opaque committed-view marker. Never put media names, paths or session IDs in nativeID.
let nextProjectionInstance = 0;
export function createProjectionRevision() {
  const instance = ++nextProjectionInstance;
  let previous: string | undefined;
  let revision = 0;
  return (signature: string) => {
    if (signature !== previous) { previous = signature; revision += 1; }
    return `orvex-player-projection-model:${instance}:${revision}`;
  };
}
