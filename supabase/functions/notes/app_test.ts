// deno test -A supabase/functions/notes/
import { assert, assertEquals, assertNotEquals } from 'jsr:@std/assert@1.0.19';
import { PDFDocument } from 'npm:@cantoo/pdf-lib@2.11.1';
import { type Caller, createApp, type Deps, MAX_WAITING_REQUESTS } from './app.ts';
import { ObjectTooLargeError } from './storage.ts';

type RpcResult = Awaited<ReturnType<Caller['rpc']>>;

const ASSET = '82000000-0000-0000-0000-000000000041';
const PATH = '82000000-0000-0000-0000-000000000011/82000000-0000-0000-0000-000000000041.pdf';
const NAME = 'Omar Hassan';
const ID = 'A1B2C3';
const TOKEN = 'bearer-token-should-never-leak';

const studentGrant = { ok: true, path: PATH, stamp: true, name: NAME, short_id: ID };
const teacherGrant = { ok: true, path: PATH, stamp: false, name: 'Tess Teacher', short_id: 'FFEE00' };

async function pdf(pages = 2): Promise<Uint8Array> {
  const doc = await PDFDocument.create();
  for (let i = 0; i < pages; i++) doc.addPage([612, 792]);
  return await doc.save();
}

async function encryptedPdf(): Promise<Uint8Array> {
  const doc = await PDFDocument.create();
  doc.addPage([300, 300]);
  doc.encrypt({ userPassword: 'u-secret', ownerPassword: 'o-secret', permissions: {} });
  return await doc.save();
}

function setup(o: {
  signedIn?: boolean;
  rpc?: RpcResult;
  object?: Uint8Array | null | Error;
  appCheck?: Deps['appCheck'];
  allowedOrigins?: string[];
  stamp?: Deps['stamp'];
  readObject?: Deps['readObject'];
} = {}) {
  const rpcCalls: { fn: string; args: Record<string, unknown> }[] = [];
  const reads: string[] = [];
  const reported: { message: string; route: string; code?: string; userId?: string }[] = [];
  const logs: string[] = [];
  const app = createApp({
    appCheck: o.appCheck ?? { projectNumber: undefined, mode: 'monitor' },
    reportError: (e, ctx) => {
      reported.push({ message: String((e as Error).message), ...ctx });
      return Promise.resolve();
    },
    log: (l) => logs.push(l),
    allowedOrigins: o.allowedOrigins,
    stamp: o.stamp,
    authenticate: () =>
      Promise.resolve(o.signedIn === false ? null : {
        userId: 'user-1',
        rpc: (fn, args) => {
          rpcCalls.push({ fn, args });
          return Promise.resolve(o.rpc ?? { data: studentGrant, error: null });
        },
      }),
    readObject: o.readObject ?? ((path) => {
      reads.push(path);
      if (o.object instanceof Error) return Promise.reject(o.object);
      return Promise.resolve(o.object === undefined ? null : o.object);
    }),
  });
  const post = (route: 'file' | 'check', body: unknown, headers: Record<string, string> = {}) =>
    app.request(`http://local/notes/${route}`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${TOKEN}`, ...headers },
      body: JSON.stringify(body),
    });
  return { app, post, rpcCalls, reads, reported, logs };
}

const leaks = (s: { reported: unknown[]; logs: string[] }, extra: string[] = []) =>
  [PATH, NAME, TOKEN, ...extra].filter((needle) => JSON.stringify([s.reported, s.logs]).includes(needle));

Deno.test('SEC-12 /file: a student gets a stamped copy as octet-stream, no-store', async () => {
  const original = await pdf(3);
  const s = setup({ object: original });
  const res = await s.post('file', { asset_id: ASSET.toUpperCase() });
  assertEquals(res.status, 200);
  assertEquals(res.headers.get('content-type'), 'application/octet-stream');
  assertEquals(res.headers.get('cache-control'), 'no-store');
  const out = new Uint8Array(await res.arrayBuffer());
  assertEquals(new TextDecoder().decode(out.slice(0, 5)), '%PDF-');
  assertNotEquals(out.length, original.length);
  assert(!original.every((b, i) => out[i] === b), 'the output must not start with the original');
  assertEquals((await PDFDocument.load(out)).getPageCount(), 3);
  assertEquals(s.rpcCalls, [{ fn: 'notes_file_grant', args: { p_asset_id: ASSET } }]);
  assertEquals(s.reads, [PATH]);
});

Deno.test('SEC-12 /file: a teacher gets the original bytes untouched', async () => {
  const original = await pdf(2);
  const s = setup({ rpc: { data: teacherGrant, error: null }, object: original });
  const res = await s.post('file', { asset_id: ASSET });
  assertEquals(res.status, 200);
  assertEquals(res.headers.get('content-type'), 'application/octet-stream');
  assertEquals(new Uint8Array(await res.arrayBuffer()), original);
});

Deno.test('SEC-12 /file: not signed in -> 401, nothing called', async () => {
  const s = setup({ signedIn: false });
  const res = await s.post('file', { asset_id: ASSET });
  assertEquals([res.status, (await res.json()).error.code], [401, 'not_authenticated']);
  assertEquals([s.rpcCalls.length, s.reads.length], [0, 0]);
});

Deno.test('SEC-12 /file: a bad or missing asset_id -> invalid_input, nothing called', async () => {
  const s = setup({ object: await pdf() });
  for (const body of [{}, { asset_id: 5 }, { asset_id: 'nope' }, { asset_id: `${ASSET}x` }, null]) {
    const res = await s.post('file', body);
    assertEquals([res.status, (await res.json()).error.code], [400, 'invalid_input']);
  }
  assertEquals([s.rpcCalls.length, s.reads.length], [0, 0]);
});

Deno.test('SEC-12 /file: grant errors pass through by code and the object is never read', async () => {
  for (const [message, status] of [['device_revoked', 400], ['forbidden', 403], ['invalid_input', 400], ['not_authenticated', 401]] as const) {
    const s = setup({ rpc: { data: null, error: { message } }, object: await pdf() });
    const res = await s.post('file', { asset_id: ASSET });
    assertEquals([res.status, (await res.json()).error.code], [status, message]);
    assertEquals(s.reads.length, 0);
  }
});

Deno.test('SEC-12 /file: a returned rate_limited maps to rate_limited and nothing is read', async () => {
  const s = setup({ rpc: { data: { ok: false, error: 'rate_limited' }, error: null }, object: await pdf() });
  const res = await s.post('file', { asset_id: ASSET });
  assertEquals([res.status, (await res.json()).error.code], [400, 'rate_limited']);
  assertEquals(s.reads.length, 0);
});

Deno.test('SEC-12 /file: an unexpected grant error -> internal; only the Postgres code is reported', async () => {
  const s = setup({ rpc: { data: null, error: { message: `boom for ${NAME} at ${PATH}`, code: 'XX000' } } });
  const res = await s.post('file', { asset_id: ASSET });
  assertEquals([res.status, (await res.json()).error.code], [500, 'internal']);
  assertEquals(s.reported.map((r) => [r.route, r.code]), [['notes-file', 'XX000']]);
  assertEquals(leaks(s), []);
});

Deno.test('SEC-12 /file: a malformed grant fails closed', async () => {
  for (const data of [null, 'x', { ok: true }, { ...studentGrant, path: '../../etc/passwd' }, { ...studentGrant, stamp: 'yes' },
    { ...studentGrant, short_id: 'ZZZZZZ' }, { ...studentGrant, name: 5 }, { ok: false }]) {
    const s = setup({ rpc: { data, error: null }, object: await pdf() });
    const res = await s.post('file', { asset_id: ASSET });
    assertEquals([res.status, (await res.json()).error.code], [500, 'internal']);
    assertEquals(s.reads.length, 0);
  }
});

Deno.test('SEC-12 /file: a missing object -> invalid_input', async () => {
  const s = setup({ object: null });
  const res = await s.post('file', { asset_id: ASSET });
  assertEquals([res.status, (await res.json()).error.code], [400, 'invalid_input']);
});

Deno.test('SEC-12 /file: a storage failure or oversized object -> internal, no bytes, no path in reports', async () => {
  for (const object of [new Error(`storage said ${PATH} ${TOKEN}`), new ObjectTooLargeError()]) {
    const s = setup({ object });
    const res = await s.post('file', { asset_id: ASSET });
    assertEquals([res.status, (await res.json()).error.code], [500, 'internal']);
    assertEquals(s.reported.length, 1);
    assertEquals(leaks(s), []);
  }
});

Deno.test('SEC-12 /file: a file that cannot be stamped sends an error and no bytes, never the clean file', async () => {
  for (const object of [await encryptedPdf(), new TextEncoder().encode('not a pdf'), new Uint8Array(0)]) {
    const s = setup({ object });
    const res = await s.post('file', { asset_id: ASSET });
    assertEquals(res.status, 500);
    assertEquals(res.headers.get('content-type')?.startsWith('application/json'), true);
    const text = await res.text();
    assertEquals(JSON.parse(text).error.code, 'internal');
    assertEquals(text.includes('%PDF'), false);
    assertEquals(s.reported.length, 1);
    assertEquals(leaks(s), []);
  }
});

Deno.test('SEC-12 /file: a stamper that throws something odd -> internal, nothing leaked', async () => {
  const s = setup({
    object: await pdf(),
    stamp: () => Promise.reject(new Error(`library said ${NAME} ${PATH}`)),
  });
  const res = await s.post('file', { asset_id: ASSET });
  assertEquals([res.status, (await res.json()).error.code], [500, 'internal']);
  assertEquals(s.reported.map((r) => r.code), ['stamp_unexpected']);
  assertEquals(leaks(s), []);
});

Deno.test('SEC-12 /file: App Check enforce without a token -> forbidden, nothing called', async () => {
  const s = setup({ appCheck: { projectNumber: '123', mode: 'enforce' }, object: await pdf() });
  const res = await s.post('file', { asset_id: ASSET });
  assertEquals([res.status, (await res.json()).error.code], [403, 'forbidden']);
  assertEquals([s.rpcCalls.length, s.reads.length], [0, 0]);
  assertEquals(leaks(s), []);
});

Deno.test('SEC-12 CORS: allowed origin on success and on errors; unknown origin and an empty list get none', async () => {
  const origin = 'https://app.example.test';
  const ok = setup({ allowedOrigins: [origin], object: await pdf() });
  assertEquals((await ok.post('file', { asset_id: ASSET }, { origin })).headers.get('access-control-allow-origin'), origin);
  const bad = await ok.post('file', { asset_id: 'x' }, { origin });
  assertEquals([bad.status, bad.headers.get('access-control-allow-origin')], [400, origin]);
  const anon = setup({ allowedOrigins: [origin], signedIn: false });
  const denied = await anon.post('file', { asset_id: ASSET }, { origin });
  assertEquals([denied.status, denied.headers.get('access-control-allow-origin')], [401, origin]);

  assertEquals((await ok.post('file', { asset_id: ASSET }, { origin: 'https://evil.example.test' })).headers.get('access-control-allow-origin'), null);
  const closed = setup({ allowedOrigins: [], object: await pdf() });
  assertEquals((await closed.post('file', { asset_id: ASSET }, { origin })).headers.get('access-control-allow-origin'), null);
});

Deno.test('SEC-12 CORS: the preflight allows the device and App Check headers and never reaches the grant', async () => {
  const origin = 'https://app.example.test';
  const s = setup({ allowedOrigins: [origin] });
  const res = await s.app.request('http://local/notes/file', {
    method: 'OPTIONS',
    headers: { origin, 'access-control-request-method': 'POST', 'access-control-request-headers': 'authorization,x-device-id,x-firebase-appcheck' },
  });
  assertEquals(res.headers.get('access-control-allow-origin'), origin);
  const allowed = res.headers.get('access-control-allow-headers')?.toLowerCase() ?? '';
  for (const h of ['authorization', 'content-type', 'x-client-info', 'apikey', 'x-firebase-appcheck', 'x-device-id']) assert(allowed.includes(h), h);
  assertEquals(s.rpcCalls.length, 0);
});

// /check ---------------------------------------------------------------------------------------

Deno.test('SEC-12 /check: a teacher with a stampable file gets {ok:true}', async () => {
  const s = setup({ rpc: { data: teacherGrant, error: null }, object: await pdf() });
  const res = await s.post('check', { asset_id: ASSET });
  assertEquals([res.status, await res.json()], [200, { ok: true }]);
});

Deno.test('SEC-12 /check: encrypted, damaged and empty files -> notes_invalid_pdf', async () => {
  for (const object of [await encryptedPdf(), new TextEncoder().encode('garbage'), new Uint8Array(0)]) {
    const s = setup({ rpc: { data: teacherGrant, error: null }, object });
    const res = await s.post('check', { asset_id: ASSET });
    assertEquals([res.status, (await res.json()).error.code], [400, 'notes_invalid_pdf']);
    assertEquals(s.reported.length, 0, 'a refused file is expected, not an incident');
  }
});

Deno.test('SEC-12 /check: an oversized object -> notes_invalid_pdf', async () => {
  const s = setup({ rpc: { data: teacherGrant, error: null }, object: new ObjectTooLargeError() });
  const res = await s.post('check', { asset_id: ASSET });
  assertEquals([res.status, (await res.json()).error.code], [400, 'notes_invalid_pdf']);
});

Deno.test('SEC-12 /check: an unexpected stamper failure is still notes_invalid_pdf, and is reported', async () => {
  const s = setup({
    rpc: { data: teacherGrant, error: null },
    object: await pdf(),
    stamp: () => Promise.reject(new Error(`out of memory ${PATH}`)),
  });
  const res = await s.post('check', { asset_id: ASSET });
  assertEquals([res.status, (await res.json()).error.code], [400, 'notes_invalid_pdf']);
  assertEquals(s.reported.map((r) => r.code), ['stamp_unexpected']);
  assertEquals(leaks(s), []);
});

Deno.test('SEC-12 /check: a student is refused before any object is read', async () => {
  const s = setup({ object: await pdf() });
  const res = await s.post('check', { asset_id: ASSET });
  assertEquals([res.status, (await res.json()).error.code], [403, 'forbidden']);
  assertEquals(s.reads.length, 0);
});

Deno.test('SEC-12 /check: a missing object -> invalid_input; a storage failure -> internal', async () => {
  const missing = setup({ rpc: { data: teacherGrant, error: null }, object: null });
  assertEquals((await (await missing.post('check', { asset_id: ASSET })).json()).error.code, 'invalid_input');
  const broken = setup({ rpc: { data: teacherGrant, error: null }, object: new Error(PATH) });
  const res = await broken.post('check', { asset_id: ASSET });
  assertEquals([res.status, (await res.json()).error.code], [500, 'internal']);
  assertEquals(leaks(broken), []);
});

Deno.test('SEC-12 /check: grant errors (device, rate limit, sign-in) pass through', async () => {
  const device = setup({ rpc: { data: null, error: { message: 'device_revoked' } } });
  assertEquals((await (await device.post('check', { asset_id: ASSET })).json()).error.code, 'device_revoked');
  const rate = setup({ rpc: { data: { ok: false, error: 'rate_limited' }, error: null } });
  assertEquals((await (await rate.post('check', { asset_id: ASSET })).json()).error.code, 'rate_limited');
  const anon = setup({ signedIn: false });
  assertEquals((await anon.post('check', { asset_id: ASSET })).status, 401);
});

// Heavy section queue (SEC-12): read + stamp run one request at a time per worker. -----------------
const tick = () => new Promise<void>((resolve) => setTimeout(resolve, 0));
async function until(cond: () => boolean) {
  for (let i = 0; i < 1000 && !cond(); i++) await tick();
  assert(cond(), 'condition never became true');
}
function gate() {
  let open!: () => void;
  const promise = new Promise<void>((resolve) => (open = resolve));
  return { promise, open };
}

/** Records the order of read/stamp calls and the highest number of requests inside the section. */
function probe(overrides: { failRead?: (n: number) => boolean } = {}) {
  const gates: ReturnType<typeof gate>[] = [];
  const events: string[] = [];
  let inside = 0;
  let maxInside = 0;
  let reads = 0;
  const readObject: Deps['readObject'] = async () => {
    const n = reads++;
    inside++;
    maxInside = Math.max(maxInside, inside);
    events.push(`read${n}`);
    const g = gate();
    gates.push(g);
    await g.promise;
    if (overrides.failRead?.(n)) {
      inside--;
      throw new Error('storage down');
    }
    return new Uint8Array([n]);
  };
  const stamp: Deps['stamp'] = (bytes) => {
    events.push(`stamp${bytes[0]}`);
    inside--;
    return Promise.resolve(new Uint8Array([100 + bytes[0]]));
  };
  return { readObject, stamp, gates, events, maxInside: () => maxInside, reads: () => reads };
}

Deno.test('SEC-12 queue: two concurrent students never overlap in read/stamp, answered in order', async () => {
  const p = probe();
  const s = setup({ readObject: p.readObject, stamp: p.stamp });
  const first = s.post('file', { asset_id: ASSET });
  await until(() => p.reads() === 1);
  const second = s.post('file', { asset_id: ASSET });
  await until(() => s.rpcCalls.length === 2);
  for (let i = 0; i < 20; i++) await Promise.resolve();
  assertEquals(p.reads(), 1, 'the second request waits for the first');
  p.gates[0].open();
  assertEquals(new Uint8Array(await (await first).arrayBuffer()), new Uint8Array([100]));
  await until(() => p.reads() === 2);
  p.gates[1].open();
  assertEquals(new Uint8Array(await (await second).arrayBuffer()), new Uint8Array([101]));
  assertEquals(p.events, ['read0', 'stamp0', 'read1', 'stamp1']);
  assertEquals(p.maxInside(), 1);
});

Deno.test('SEC-12 queue: a failing request releases the queue for the next one', async () => {
  const p = probe({ failRead: (n) => n === 0 });
  const s = setup({ readObject: p.readObject, stamp: p.stamp });
  const first = s.post('file', { asset_id: ASSET });
  await until(() => p.reads() === 1);
  const second = s.post('file', { asset_id: ASSET });
  await until(() => s.rpcCalls.length === 2);
  p.gates[0].open();
  const failed = await first;
  assertEquals([failed.status, (await failed.json()).error.code], [500, 'internal']);
  await until(() => p.reads() === 2);
  p.gates[1].open();
  const ok = await second;
  assertEquals(ok.status, 200);
  assertEquals(new Uint8Array(await ok.arrayBuffer()), new Uint8Array([101]));
});

Deno.test('SEC-12 queue: a stamp failure releases the queue too', async () => {
  let calls = 0;
  const s = setup({
    object: await pdf(),
    stamp: () => (calls++ === 0 ? Promise.reject(new Error('boom')) : Promise.resolve(new Uint8Array([7]))),
  });
  assertEquals((await s.post('file', { asset_id: ASSET })).status, 500);
  const res = await s.post('file', { asset_id: ASSET });
  assertEquals([res.status, new Uint8Array(await res.arrayBuffer())], [200, new Uint8Array([7])]);
});

Deno.test('SEC-12 queue: teacher /file and /check share the same queue', async () => {
  const gates: ReturnType<typeof gate>[] = [];
  let inside = 0;
  let maxInside = 0;
  const readObject: Deps['readObject'] = async () => {
    inside++;
    maxInside = Math.max(maxInside, inside);
    const g = gate();
    gates.push(g);
    await g.promise;
    inside--;
    return new Uint8Array([1]);
  };
  const s = setup({ rpc: { data: teacherGrant, error: null }, readObject, stamp: () => Promise.resolve(new Uint8Array([2])) });
  const a = s.post('file', { asset_id: ASSET });
  await until(() => gates.length === 1);
  const b = s.post('check', { asset_id: ASSET });
  await until(() => s.rpcCalls.length === 2);
  for (let i = 0; i < 20; i++) await Promise.resolve();
  assertEquals(gates.length, 1);
  gates[0].open();
  assertEquals((await a).status, 200);
  await until(() => gates.length === 2);
  gates[1].open();
  assertEquals((await b).status, 200);
  assertEquals(maxInside, 1);
});

Deno.test('SEC-12 queue: beyond the waiting limit the answer is rate_limited and nothing is read', async () => {
  const p = probe();
  const s = setup({ readObject: p.readObject, stamp: p.stamp });
  const held = s.post('file', { asset_id: ASSET });
  await until(() => p.reads() === 1);
  const waiting = Array.from({ length: MAX_WAITING_REQUESTS }, () => s.post('file', { asset_id: ASSET }));
  await until(() => s.rpcCalls.length === 1 + MAX_WAITING_REQUESTS);
  for (let i = 0; i < 20; i++) await Promise.resolve();
  const over = await s.post('file', { asset_id: ASSET });
  assertEquals([over.status, (await over.json()).error.code], [400, 'rate_limited']);
  assertEquals(p.reads(), 1);
  assertEquals(s.reported.length, 0);
  // Everything queued is still served, one by one.
  for (let i = 0; i <= MAX_WAITING_REQUESTS; i++) {
    await until(() => p.reads() === i + 1);
    p.gates[i].open();
  }
  for (const res of [await held, ...(await Promise.all(waiting))]) assertEquals(res.status, 200);
  assertEquals(p.maxInside(), 1);
});
