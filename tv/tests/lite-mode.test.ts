import { afterEach, expect, test, vi } from 'vitest';
import { settings } from '../src/core/settings';

const w = globalThis as unknown as { window?: { Capacitor?: unknown } };
afterEach(() => { delete w.window; vi.unstubAllGlobals(); });

test('auto lite mode is on in the native TV app and off on a capable browser', async () => {
  // display.ts creates an Audio element at import; Node has none.
  (globalThis as unknown as { Audio: unknown }).Audio = class {};
  w.window = {};
  const { isLite } = await import('../src/ui/display');
  const s = structuredClone(settings.get());
  s.display.lite = 'auto';
  vi.stubGlobal('navigator', { hardwareConcurrency: 8 });
  w.window = {};
  expect(isLite(s)).toBe(false);
  w.window = { Capacitor: { isNativePlatform: () => true } };
  expect(isLite(s)).toBe(true);
  s.display.lite = 'off';
  expect(isLite(s)).toBe(false);
});
