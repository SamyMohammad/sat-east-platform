// deno test -A supabase/functions/api/
import { assertEquals } from 'jsr:@std/assert@1.0.19';
import { type Caller, createApp, resetNotifyReportFlag } from './app.ts';

type RpcResult = Awaited<ReturnType<Caller['rpc']>>;

const ROW = {
  id: 7,
  uuid: '00000000-0000-4000-8000-0000000000e1',
  event: 'quiz_pass',
  distinct_id: '00000000-0000-4000-8000-0000000000a1',
  properties: { topic_id: '00000000-0000-4000-8000-0000000000c1', score_pct: 80 },
  timestamp: '2026-12-16T10:00:00+00:00',
};

function setup(o: {
  configured?: boolean; due?: RpcResult[]; mark?: RpcResult; status?: number; checkFails?: boolean;
} = {}) {
  resetNotifyReportFlag();
  const adminCalls: { fn: string; args: Record<string, unknown> }[] = [];
  const requests: { url: string; body: Record<string, unknown> }[] = [];
  const reported: string[] = [];
  const due = [...(o.due ?? [{ data: [ROW], error: null }, { data: [], error: null }])];
  const app = createApp({
    appCheck: { projectNumber: undefined, mode: 'monitor' },
    reportError: (e, ctx) => {
      reported.push(`${ctx.route}:${(e as Error).message}`);
      return Promise.resolve();
    },
    authenticate: () => Promise.resolve(null),
    adminRpc: (fn, args) => {
      adminCalls.push({ fn, args });
      if (fn === 'service_cron_secret_ok') {
        return Promise.resolve(o.checkFails ? { data: null, error: { message: 'boom' } }
          : { data: args.p_secret === 'cron-secret', error: null });
      }
      if (fn === 'service_due_analytics_events') return Promise.resolve(due.shift() ?? { data: [], error: null });
      return Promise.resolve(o.mark ?? { data: { ok: true, marked: 1 }, error: null });
    },
    analytics: o.configured === false ? undefined : {
      apiKey: 'phc_test',
      host: 'https://eu.i.posthog.com/',
      fetch: (input, init) => {
        requests.push({ url: String(input), body: JSON.parse(String(init?.body)) });
        return Promise.resolve(new Response('{}', { status: o.status ?? 200 }));
      },
    },
  });
  const post = (secret?: string) =>
    app.request('http://local/api/cron/analytics', {
      method: 'POST',
      headers: { 'content-type': 'application/json', ...(secret === undefined ? {} : { 'x-cron-secret': secret }) },
      body: '{}',
    });
  return { post, adminCalls, requests, reported };
}

Deno.test('NFR-18: analytics sends the outbox to the PostHog batch API, then marks the rows sent', async () => {
  const t = setup();
  const res = await t.post('cron-secret');
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { ok: true, sent: 1 });
  assertEquals(t.requests.length, 1);
  assertEquals(t.requests[0].url, 'https://eu.i.posthog.com/batch/');
  assertEquals(t.requests[0].body, {
    api_key: 'phc_test',
    batch: [{
      event: 'quiz_pass', distinct_id: ROW.distinct_id, uuid: ROW.uuid, timestamp: ROW.timestamp,
      properties: { ...ROW.properties, $lib: 'sat-api', $geoip_disable: true },
    }],
  });
  assertEquals(t.adminCalls.map((c) => c.fn), [
    'service_cron_secret_ok', 'service_due_analytics_events', 'service_mark_analytics_sent',
    'service_due_analytics_events',
  ]);
  assertEquals(t.adminCalls[2].args, { p_ids: [7] });
});

Deno.test('NFR-18: analytics stops after five batches per run', async () => {
  const t = setup({ due: Array.from({ length: 8 }, () => ({ data: [ROW], error: null })) });
  const res = await t.post('cron-secret');
  assertEquals(await res.json(), { ok: true, sent: 5 });
  assertEquals(t.requests.length, 5);
});

Deno.test('NFR-18: analytics without the cron secret is forbidden and sends nothing', async () => {
  for (const secret of [undefined, '', 'wrong', 'x'.repeat(201)]) {
    const t = setup();
    const res = await t.post(secret);
    assertEquals(res.status, 403);
    assertEquals(t.requests.length, 0);
  }
});

Deno.test('NFR-18: a failed cron secret check is reported and sends nothing', async () => {
  const t = setup({ checkFails: true });
  const res = await t.post('cron-secret');
  assertEquals(res.status, 500);
  assertEquals(t.requests.length, 0);
  assertEquals(t.reported, ['cron/analytics:Cron secret check failed.']);
});

Deno.test('NFR-18: a PostHog error keeps the rows unsent and reports only the status', async () => {
  const t = setup({ status: 503 });
  const res = await t.post('cron-secret');
  assertEquals(res.status, 500);
  assertEquals(t.adminCalls.some((c) => c.fn === 'service_mark_analytics_sent'), false);
  assertEquals(t.reported, ['cron/analytics:PostHog batch failed: 503']);
});

Deno.test('NFR-18: a malformed outbox row is never sent', async () => {
  const t = setup({ due: [{ data: [{ ...ROW, distinct_id: 'student@example.com' }], error: null }] });
  const res = await t.post('cron-secret');
  assertEquals(res.status, 500);
  assertEquals(t.requests.length, 0);
  assertEquals(t.reported, ['cron/analytics:Analytics send failed.']);
});

Deno.test('NFR-18: without PostHog secrets the route sends nothing and reports once', async () => {
  const t = setup({ configured: false });
  const first = await t.post('cron-secret');
  assertEquals(first.status, 200);
  assertEquals(await first.json(), { ok: true, sent: 0 });
  await t.post('cron-secret');
  assertEquals(t.reported, ['cron/analytics:Analytics is not configured.']);
  assertEquals(t.adminCalls.length, 0);
});
