import {
  defaultDLNACastSnapshot,
  disconnectDLNACast,
  formatDLNATime,
  normalizeDLNACastSnapshot,
  parseDLNATime,
  parseHttpByteRange,
  setMemoryDLNACastFallbackForTests,
  toggleDLNACastPlayPause,
  validateManualDLNAHost,
} from './dlnaCastBridge';

describe('dlnaCastBridge', () => {
  beforeEach(() => {
    setMemoryDLNACastFallbackForTests();
  });

  it('validates manual DLNA host IP, IP:port, .local, and URL inputs', () => {
    expect(validateManualDLNAHost('')).toEqual({
      ok: false,
      error: '请输入电视局域网 IP 或描述 URL',
    });
    expect(validateManualDLNAHost('192.168.1.50')).toEqual({
      ok: true,
      normalized: '192.168.1.50',
    });
    expect(validateManualDLNAHost('192.168.1.50:49152')).toEqual({
      ok: true,
      normalized: '192.168.1.50:49152',
    });
    expect(validateManualDLNAHost('livingroom-tv.local')).toEqual({
      ok: true,
      normalized: 'livingroom-tv.local',
    });
    expect(validateManualDLNAHost('http://192.168.1.50:49152/description.xml')).toEqual({
      ok: true,
      normalized: 'http://192.168.1.50:49152/description.xml',
    });
    expect(validateManualDLNAHost('999.1.1.1').ok).toBe(false);
    expect(validateManualDLNAHost('192.168.1.50:99999').ok).toBe(false);
    expect(validateManualDLNAHost('http://user:pass@192.168.1.50/desc.xml').ok).toBe(false);
  });

  it('formats and parses DLNA REL_TIME strings accurately', () => {
    expect(formatDLNATime(0)).toBe('00:00:00');
    expect(formatDLNATime(3725)).toBe('01:02:05');
    expect(parseDLNATime('01:02:05')).toBe(3725);
    expect(parseDLNATime('12:30')).toBe(750);
    expect(parseDLNATime('NOT_IMPLEMENTED')).toBe(0);
  });

  it('parses HTTP byte ranges including open-ended, suffix, and 416 unsatisfiable', () => {
    expect(parseHttpByteRange(undefined, 1000)).toEqual({ok: false, unsatisfiable: false});
    expect(parseHttpByteRange('bytes=0-499', 1000)).toEqual({ok: true, start: 0, end: 499});
    expect(parseHttpByteRange('bytes=500-', 1000)).toEqual({ok: true, start: 500, end: 999});
    expect(parseHttpByteRange('bytes=-200', 1000)).toEqual({ok: true, start: 800, end: 999});
    expect(parseHttpByteRange('bytes=100-5000', 1000)).toEqual({ok: true, start: 100, end: 999});
    expect(parseHttpByteRange('bytes=1000-', 1000)).toEqual({ok: false, unsatisfiable: true});
    expect(parseHttpByteRange('bytes=400-200', 1000)).toEqual({ok: false, unsatisfiable: true});
  });

  it('normalizes snapshots and handles fallback playback transitions cleanly', async () => {
    const normalized = normalizeDLNACastSnapshot({
      active: true,
      state: 'playing',
      deviceName: 'Xiaomi TV',
      volume: 120,
      devices: [
        {
          udn: 'uuid:1',
          friendlyName: 'Xiaomi TV',
          host: '192.168.1.20',
          port: 49152,
          locationURL: 'http://192.168.1.20:49152/description.xml',
          avTransportControlURL: 'http://192.168.1.20:49152/upnp/control/AVTransport1',
        },
        {friendlyName: 'InvalidMissingControl'},
      ],
    });
    expect(normalized.volume).toBe(100);
    expect(normalized.devices).toHaveLength(1);
    expect(normalized.devices[0].friendlyName).toBe('Xiaomi TV');

    setMemoryDLNACastFallbackForTests({
      ...defaultDLNACastSnapshot(),
      active: true,
      state: 'playing',
      deviceName: 'Sony TV',
    });
    const paused = await toggleDLNACastPlayPause();
    expect(paused.state).toBe('paused');
    const disconnected = await disconnectDLNACast();
    expect(disconnected.active).toBe(false);
    expect(disconnected.state).toBe('idle');
  });
});
