import { afterEach, expect, it, vi } from 'vitest';

import { removeListeners, startEvents } from '../demo/app/notti-events';
import type { DeliveredNotificationPayload } from '../src/native/types';

const sdk = vi.hoisted(() => ({
  addEventListener:
    vi.fn<
      (event: string, listener: (p: DeliveredNotificationPayload) => void) => { remove(): void }
    >(),
  getInitialNotificationClick: vi.fn<() => Promise<DeliveredNotificationPayload | null>>(),
  InAppMessages: { addClickListener: () => ({ remove() {} }) },
}));
vi.mock('nativescript-notti', () => ({ Notti: sdk }));

afterEach(() => {
  removeListeners();
  vi.restoreAllMocks();
});

it('handles both the buffered launch tap and a tap arriving during the initial read', async () => {
  const log = vi.spyOn(console, 'log').mockImplementation(() => {});
  const launch = { title: null, body: null, data: { launch: '1' } };
  const next = { title: null, body: null, data: { live: '2' } };
  let pending: DeliveredNotificationPayload | null = launch;
  let live: ((p: DeliveredNotificationPayload) => void) | undefined;
  sdk.addEventListener.mockImplementation((event, listener) => {
    if (event === 'notificationClicked') live = listener;
    return { remove() {} };
  });
  sdk.getInitialNotificationClick.mockImplementation(async () => {
    const buffered = pending;
    pending = null;
    queueMicrotask(() => {
      if (live) live(next);
      else pending = next;
    });
    return buffered;
  });

  await startEvents();
  expect(pending).toBeNull();
  expect(log).toHaveBeenCalledWith(
    '[notti-demo] notificationClicked { title: null, data keys: [live] }'
  );
  expect(log).toHaveBeenCalledWith(
    '[notti-demo] getInitialNotificationClick -> { title: null, data keys: [launch] }'
  );
});
