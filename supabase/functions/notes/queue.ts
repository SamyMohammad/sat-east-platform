// A tiny in-worker queue: one task at a time, first come first served. The notes function holds a
// whole PDF (up to 20 MB, about 145 MB while stamping) in memory per request, and a worker has
// 256 MB, so the heavy section must not overlap (SEC-12 staging: three at once peaked at 249.5 MB).

/** Thrown by run() when too many tasks are already waiting. */
export class QueueFullError extends Error {
  constructor() {
    super('Queue is full.');
  }
}

export type Queue = { run<T>(task: () => Promise<T>): Promise<T> };

/**
 * @param maxWaiting tasks allowed to wait behind the running one; a call beyond that rejects with
 *   QueueFullError without running. A task that throws or rejects still hands over to the next.
 */
export function createQueue(maxWaiting: number): Queue {
  let active = false;
  const waiters: (() => void)[] = [];
  return {
    async run<T>(task: () => Promise<T>): Promise<T> {
      if (active) {
        if (waiters.length >= maxWaiting) throw new QueueFullError();
        // The finishing task leaves `active` true and wakes us, so no one can slip in between.
        await new Promise<void>((resolve) => waiters.push(resolve));
      } else {
        active = true;
      }
      try {
        return await task();
      } finally {
        const next = waiters.shift();
        if (next) next();
        else active = false;
      }
    },
  };
}
