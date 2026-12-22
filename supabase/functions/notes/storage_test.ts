// deno test -A supabase/functions/notes/
import { assertEquals, assertRejects } from 'jsr:@std/assert@1.0.19';
import { createObjectReader, ObjectReadError, ObjectTooLargeError, readBounded } from './storage.ts';

const bytes = (n: number) => new Uint8Array(n).fill(7);

function reader(res: () => Response | Promise<Response>, o: { url?: string | null; max?: number } = {}) {
  const fetched: string[] = [];
  const read = createObjectReader({
    maxBytes: o.max ?? 100,
    signedUrl: () => Promise.resolve(o.url === undefined ? 'https://storage.local/signed?token=secret-token' : o.url),
    fetch: ((url: string) => {
      fetched.push(url);
      return Promise.resolve(res());
    }) as unknown as typeof fetch,
  });
  return { read, fetched };
}

Deno.test('SEC-12 storage: reads an object within the cap', async () => {
  const { read, fetched } = reader(() => new Response(bytes(100)));
  assertEquals((await read('a/b.pdf'))?.length, 100);
  assertEquals(fetched, ['https://storage.local/signed?token=secret-token']);
});

Deno.test('SEC-12 storage: a missing object (no URL, 404, or 400 with statusCode 404) is null', async () => {
  assertEquals(await reader(() => new Response(null), { url: null }).read('a/b.pdf'), null);
  assertEquals(await reader(() => new Response('x', { status: 404 })).read('a/b.pdf'), null);
  assertEquals(
    await reader(() => new Response(JSON.stringify({ statusCode: '404', error: 'not_found' }), { status: 400 })).read('a/b.pdf'),
    null,
  );
});

Deno.test('SEC-12 storage: other failures throw a fixed error that does not quote the URL', async () => {
  for (const status of [400, 403, 500]) {
    const { read } = reader(() => new Response('{"message":"secret-token boom"}', { status }));
    const err = await assertRejects(() => read('a/b.pdf'), ObjectReadError);
    assertEquals(err.message, 'Notes object could not be read.');
  }
  const failing = createObjectReader({
    maxBytes: 100,
    signedUrl: () => Promise.resolve('https://storage.local/signed?token=secret-token'),
    fetch: (() => Promise.reject(new Error('connect failed https://storage.local/signed?token=secret-token'))) as unknown as typeof fetch,
  });
  const err = await assertRejects(() => failing('a/b.pdf'), ObjectReadError);
  assertEquals(err.message.includes('secret-token'), false);
});

Deno.test('SEC-12 storage: an object over the cap is refused, by header and by stream', async () => {
  await assertRejects(
    () => reader(() => new Response(bytes(101), { headers: { 'content-length': '101' } })).read('a/b.pdf'),
    ObjectTooLargeError,
  );
  // No Content-Length (chunked): the count of bytes read decides, and reading stops early.
  let pulled = 0;
  const stream = new ReadableStream<Uint8Array>({
    pull(controller) {
      pulled += 50;
      controller.enqueue(bytes(50));
      if (pulled >= 10_000) controller.close();
    },
  });
  await assertRejects(() => readBounded(new Response(stream), 100), ObjectTooLargeError);
  assertEquals(pulled < 10_000, true, 'the read must stop once the cap is passed');
});

Deno.test('SEC-12 storage: a declared length gets exact bytes; a body longer than declared is still capped', async () => {
  const body = new Uint8Array(100).map((_, i) => i);
  const out = await readBounded(new Response(body, { headers: { 'content-length': '100' } }), 100);
  assertEquals(out, body);
  // Declared 10, delivers 150: the stream guard catches it.
  const lying = new Response(bytes(150), { headers: { 'content-length': '10' } });
  await assertRejects(() => readBounded(lying, 100), ObjectTooLargeError);
  // Declared less than delivered but within the cap: the buffer grows, no bytes lost.
  const grown = await readBounded(new Response(body, { headers: { 'content-length': '10' } }), 100);
  assertEquals(grown, body);
  // No Content-Length: chunks are collected in order.
  const chunked = new ReadableStream<Uint8Array>({
    start(c) { c.enqueue(body.slice(0, 40)); c.enqueue(body.slice(40)); c.close(); },
  });
  assertEquals(await readBounded(new Response(chunked), 100), body);
});
