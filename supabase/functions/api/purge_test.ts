// deno test -A supabase/functions/api/
import { assertEquals } from 'jsr:@std/assert@1.0.19';
import { type Caller, createApp } from './app.ts';

type RpcResult = Awaited<ReturnType<Caller['rpc']>>;

const NAME = '00000000-0000-4000-8000-0000000000a1/00000000-0000-4000-8000-0000000000b1/proof.png';

function setup(o: {
  configured?: boolean; due?: RpcResult; mark?: RpcResult; removeFails?: boolean;
} = {}) {
  const adminCalls: string[] = [];
  const removed: string[][] = [];
  const reported: string[] = [];
  const app = createApp({
    appCheck: { projectNumber: undefined, mode: 'monitor' },
    reportError: (e, ctx) => {
      reported.push(`${ctx.route}:${(e as Error).message}`);
      return Promise.resolve();
    },
    authenticate: () => Promise.resolve(null),
    adminRpc: (fn) => {
      adminCalls.push(fn);
      if (fn === 'service_due_payment_proofs') return Promise.resolve(o.due ?? { data: [NAME], error: null });
      return Promise.resolve(o.mark ?? { data: { ok: true, marked: 1 }, error: null });
    },
    proofPurge: o.configured === false ? undefined : {
      secret: 'cron-secret',
      remove: (names) => {
        removed.push(names);
        return o.removeFails ? Promise.reject(new Error(`boom ${names[0]}`)) : Promise.resolve();
      },
    },
  });
  const post = (secret?: string) =>
    app.request('http://local/api/cron/purge-proofs', {
      method: 'POST',
      headers: { 'content-type': 'application/json', ...(secret === undefined ? {} : { 'x-cron-secret': secret }) },
      body: '{}',
    });
  return { post, adminCalls, removed, reported };
}

Deno.test('PAY-02: purge deletes the due screenshots, then marks the proof rows', async () => {
  const t = setup();
  const res = await t.post('cron-secret');
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { ok: true, deleted: 1, marked: 1 });
  assertEquals(t.removed, [[NAME]]);
  assertEquals(t.adminCalls, ['service_due_payment_proofs', 'service_mark_purged_proofs']);
});

Deno.test('PAY-02: purge without the cron secret is forbidden and deletes nothing', async () => {
  for (const secret of [undefined, '', 'wrong']) {
    const t = setup();
    const res = await t.post(secret);
    assertEquals(res.status, 403);
    assertEquals((await res.json()).error.code, 'forbidden');
    assertEquals(t.adminCalls, []);
    assertEquals(t.removed, []);
  }
});

Deno.test('PAY-02: purge refuses when it is not configured', async () => {
  const t = setup({ configured: false });
  const res = await t.post('cron-secret');
  assertEquals(res.status, 500);
  assertEquals(t.reported, ['cron/purge-proofs:Proof purge is not configured.']);
  assertEquals(t.adminCalls, []);
});

Deno.test('PAY-02: purge with nothing due skips Storage and still marks', async () => {
  const t = setup({ due: { data: [], error: null }, mark: { data: { ok: true, marked: 0 }, error: null } });
  const res = await t.post('cron-secret');
  assertEquals(await res.json(), { ok: true, deleted: 0, marked: 0 });
  assertEquals(t.removed, []);
});

Deno.test('PAY-02: purge never deletes a name that is not a proof object', async () => {
  for (const bad of ['../notes/x.pdf', `${NAME}/extra`, 42]) {
    const t = setup({ due: { data: [NAME, bad], error: null } });
    const res = await t.post('cron-secret');
    assertEquals(res.status, 500);
    assertEquals(t.removed, []);
    assertEquals(t.reported, ['cron/purge-proofs:Proof purge failed.']);
  }
});

Deno.test('PAY-02: a Storage failure is reported with fixed text and nothing is marked', async () => {
  const t = setup({ removeFails: true });
  const res = await t.post('cron-secret');
  assertEquals(res.status, 500);
  assertEquals((await res.json()).error.code, 'internal');
  assertEquals(t.reported, ['cron/purge-proofs:Proof purge failed.']);
  assertEquals(t.adminCalls, ['service_due_payment_proofs']);
});

Deno.test('PAY-02: a failed due lookup deletes nothing', async () => {
  const t = setup({ due: { data: null, error: { message: 'boom' } } });
  const res = await t.post('cron-secret');
  assertEquals(res.status, 500);
  assertEquals(t.removed, []);
});
