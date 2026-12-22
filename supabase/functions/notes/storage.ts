// Size-bounded read of one notes object through a short-lived signed URL.
// Failures carry fixed messages: the path, the signed URL and Storage's own error text never
// appear in an error, a log line or a report.

/** The object is larger than the cap. */
export class ObjectTooLargeError extends Error {
  constructor() {
    super('Notes object is too large.');
    this.name = 'ObjectTooLargeError';
  }
}

/** Any other read failure (network, status, timeout). */
export class ObjectReadError extends Error {
  constructor() {
    super('Notes object could not be read.');
    this.name = 'ObjectReadError';
  }
}

/**
 * Reads a response body, stopping as soon as it passes `maxBytes` (a declared Content-Length over
 * the cap is refused before any byte is read).
 */
export async function readBounded(res: Response, maxBytes: number): Promise<Uint8Array> {
  const declared = Number(res.headers.get('content-length'));
  const known = res.headers.has('content-length') && Number.isSafeInteger(declared) && declared >= 0;
  if (known && declared > maxBytes) {
    await res.body?.cancel();
    throw new ObjectTooLargeError();
  }
  if (!res.body) throw new ObjectReadError();
  const reader = res.body.getReader();
  // A declared length (within the cap) gets one buffer, so the bytes are never held twice; the
  // running count below stays the guard if the body turns out longer than declared.
  let buffer = new Uint8Array(known ? declared : Math.min(maxBytes, 1 << 20));
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (total + value.byteLength > maxBytes) {
        await reader.cancel();
        throw new ObjectTooLargeError();
      }
      if (total + value.byteLength > buffer.byteLength) {
        const grown = new Uint8Array(Math.min(maxBytes, Math.max(buffer.byteLength * 2, total + value.byteLength)));
        grown.set(buffer.subarray(0, total));
        buffer = grown;
      }
      buffer.set(value, total);
      total += value.byteLength;
    }
  } catch (error) {
    if (error instanceof ObjectTooLargeError) throw error;
    throw new ObjectReadError();
  }
  return total === buffer.byteLength ? buffer : buffer.slice(0, total);
}

export type ObjectReaderOptions = {
  /** A signed URL for the object, or null when the object does not exist. Throws on other errors. */
  signedUrl: (path: string) => Promise<string | null>;
  maxBytes: number;
  timeoutMs?: number;
  fetch?: typeof fetch;
};

/** Returns the object's bytes, null when it does not exist; throws ObjectTooLarge/ObjectReadError. */
export function createObjectReader(o: ObjectReaderOptions): (path: string) => Promise<Uint8Array | null> {
  const doFetch = o.fetch ?? fetch;
  return async (path) => {
    const url = await o.signedUrl(path);
    if (url === null) return null;
    let res: Response;
    try {
      res = await doFetch(url, { signal: AbortSignal.timeout(o.timeoutMs ?? 20_000) });
    } catch {
      throw new ObjectReadError();
    }
    if (res.status === 404) {
      await res.body?.cancel();
      return null;
    }
    if (res.status === 400) {
      // Storage answers a missing object with 400 and a body carrying statusCode "404".
      const body = await res.json().catch(() => null);
      if (body?.statusCode === '404' || body?.statusCode === 404) return null;
      throw new ObjectReadError();
    }
    if (!res.ok) {
      await res.body?.cancel();
      throw new ObjectReadError();
    }
    return await readBounded(res, o.maxBytes);
  };
}
