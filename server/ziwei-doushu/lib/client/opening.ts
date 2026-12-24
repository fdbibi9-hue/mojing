/**
 * Shared opening-completion gate.
 *
 * V5Opening marks completion after playing, skipping, or detecting an already-seen
 * opening. Consumers may also provide a timeout so an unexpected rendering failure
 * cannot permanently block update checks.
 */

export type OpeningReason = 'played' | 'skipped' | 'seen' | 'timeout';

type Listener = (reason: OpeningReason) => void;

const EVENT_NAME = 'mojing-opening-done';
const listeners = new Set<Listener>();
let completed = false;
let completedReason: OpeningReason = 'seen';

export function markOpeningDone(reason: OpeningReason): void {
  if (completed) return;
  completed = true;
  completedReason = reason;

  for (const listener of Array.from(listeners)) {
    try { listener(reason); } catch { /* one consumer must not block the others */ }
  }

  if (typeof window !== 'undefined') {
    try {
      window.dispatchEvent(new CustomEvent(EVENT_NAME, { detail: { reason } }));
    } catch { /* older WebViews may not construct CustomEvent */ }
  }
}

/** Return an unsubscribe function. The callback runs at most once. */
export function whenOpeningDone(callback: () => void, timeoutMs = 0): () => void {
  if (completed) {
    void Promise.resolve().then(() => callback());
    return () => undefined;
  }

  let active = true;
  let timer: ReturnType<typeof setTimeout> | undefined;
  const cleanup = () => {
    if (!active) return;
    active = false;
    listeners.delete(listener);
    if (timer !== undefined) clearTimeout(timer);
  };
  const listener: Listener = () => {
    cleanup();
    callback();
  };

  listeners.add(listener);
  if (Number.isFinite(timeoutMs) && timeoutMs > 0) {
    timer = setTimeout(() => markOpeningDone('timeout'), timeoutMs);
  }
  return cleanup;
}
