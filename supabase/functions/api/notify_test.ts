// deno test -A supabase/functions/api/
import { assert, assertEquals, assertStringIncludes } from 'jsr:@std/assert@1.0.19';
import { type Caller, createApp } from './app.ts';
import { BREVO_URL, sendEmail } from './notify/brevo.ts';
import { buildEmail, type EmailFacts } from './notify/templates.ts';

type RpcResult = Awaited<ReturnType<Caller['rpc']>>;

const ORDER = '00000000-0000-4000-8000-0000000000a1';
const facts: EmailFacts = {
  studentName: 'Sara <b>Ali</b>', courseTitle: 'SAT "Math"', amountMinor: 150050, currency: 'EGP',
  method: 'instapay', rejectReason: 'Blurry <script>x</script>\nproof', decidedAt: '2026-12-15T10:00:00Z',
};
const claim = (over: Record<string, unknown> = {}): RpcResult => ({
  data: { send: true, to: ['t@example.test'], student_name: 'Sara', course_title: 'SAT Math', amount_minor: 100000,
    currency: 'EGP', method: 'wallet', reject_reason: null, decided_at: null, ...over }, error: null,
});

function setup(o: { signedIn?: boolean; claim?: RpcResult; notify?: boolean; brevoStatus?: number; waitUntil?: boolean } = {}) {
  const calls: { fn: string; args: Record<string, unknown> }[] = [];
  const reported: string[] = [];
  const fetched: { url: string; init: RequestInit }[] = [];
  const pending: Promise<unknown>[] = [];
  const app = createApp({
    appCheck: { projectNumber: undefined, mode: 'monitor' },
    reportError: (e, ctx) => {
      reported.push(`${ctx.route}:${(e as Error).message}`);
      return Promise.resolve();
    },
    notify: o.notify === false ? undefined : {
      apiKey: 'secret-key', senderEmail: 'noreply@example.test',
      fetch: ((url: string, init: RequestInit) => {
        fetched.push({ url, init });
        return Promise.resolve(new Response('{}', { status: o.brevoStatus ?? 201 }));
      }) as unknown as typeof fetch,
    },
    waitUntil: o.waitUntil ? (t) => void pending.push(t) : undefined,
    authenticate: () =>
      Promise.resolve(o.signedIn === false ? null : {
        userId: 'user-1',
        rpc: (fn, args) => {
          calls.push({ fn, args });
          return Promise.resolve(fn === 'claim_payment_email' ? (o.claim ?? claim()) : { data: null, error: null });
        },
      }),
  });
  const post = (body: unknown) =>
    app.request('http://local/api/notify-payment', {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
    });
  return { post, calls, reported, fetched, pending };
}

Deno.test('PAY-12 templates: values are escaped and event copy differs', () => {
  const requested = buildEmail('requested', facts);
  assertEquals(requested.subject, 'New payment request: SAT "Math"');
  assertStringIncludes(requested.html, 'Sara &lt;b&gt;Ali&lt;/b&gt;');
  assertStringIncludes(requested.html, '&quot;Math&quot;');
  assert(!requested.html.includes('<b>'));
  assertStringIncludes(requested.text, 'Amount: 1500.50 EGP');
  assertStringIncludes(requested.text, 'Method: InstaPay');

  const approved = buildEmail('approved', facts);
  assertStringIncludes(approved.text, 'Receipt: 1500.50 EGP via InstaPay');
  assertStringIncludes(approved.text, 'Approved on: 2026-12-15');

  const rejected = buildEmail('rejected', facts);
  assertStringIncludes(rejected.html, 'Reason: Blurry &lt;script&gt;x&lt;/script&gt; proof');
  assert(!rejected.html.includes('<script>'));
  assertStringIncludes(rejected.html, 'dir="ltr"');
});

Deno.test('PAY-12 templates: a blank reason and name use fallbacks; subject has no line breaks', () => {
  const e = buildEmail('rejected', { ...facts, studentName: null, rejectReason: null, courseTitle: 'A\nB' });
  assertStringIncludes(e.text, 'Reason: No reason was given.');
  assertEquals(e.subject, 'Payment not approved: A B');
});

Deno.test('PAY-12 brevo: request shape carries the key header and recipients', async () => {
  const fetched: { url: string; init: RequestInit }[] = [];
  await sendEmail({
    apiKey: 'k1', senderEmail: 's@example.test',
    fetch: ((url: string, init: RequestInit) => {
      fetched.push({ url, init });
      return Promise.resolve(new Response('{}', { status: 201 }));
    }) as unknown as typeof fetch,
  }, { to: ['a@example.test'], subject: 'S', text: 'T', html: '<p>T</p>' });
  assertEquals(fetched[0].url, BREVO_URL);
  assertEquals((fetched[0].init.headers as Record<string, string>)['api-key'], 'k1');
  const body = JSON.parse(fetched[0].init.body as string);
  assertEquals(body.to, [{ email: 'a@example.test' }]);
  assertEquals(body.sender.email, 's@example.test');
  assertEquals(body.subject, 'S');
});

Deno.test('PAY-12 brevo: a failure throws without the key or body', async () => {
  let message = '';
  try {
    await sendEmail({
      apiKey: 'k-secret', senderEmail: 's@example.test',
      fetch: (() => Promise.resolve(new Response('bad k-secret', { status: 401 }))) as unknown as typeof fetch,
    }, { to: ['a@example.test'], subject: 'S', text: 'T', html: 'H' });
  } catch (e) {
    message = (e as Error).message;
  }
  assertEquals(message, 'Brevo send failed: 401');
});

Deno.test('PAY-12 notify-payment: not signed in -> 401, no RPC', async () => {
  const s = setup({ signedIn: false });
  assertEquals((await s.post({ order_id: ORDER, event: 'requested' })).status, 401);
  assertEquals(s.calls.length, 0);
});

Deno.test('PAY-12 notify-payment: bad body -> 400', async () => {
  const s = setup();
  for (const body of [{}, { order_id: 'x', event: 'requested' }, { order_id: ORDER, event: 'refunded' }]) {
    const res = await s.post(body);
    assertEquals(res.status, 400);
    assertEquals((await res.json()).error.code, 'invalid_input');
  }
  assertEquals(s.calls.length, 0);
});

Deno.test('PAY-12 notify-payment: claim then send one email to the claimed recipients', async () => {
  const s = setup();
  const res = await s.post({ order_id: ORDER, event: 'requested' });
  assertEquals(await res.json(), { ok: true, sent: true });
  assertEquals(s.calls, [{ fn: 'claim_payment_email', args: { p_order_id: ORDER, p_event: 'requested' } }]);
  assertEquals(s.fetched.length, 1);
  assertEquals(JSON.parse(s.fetched[0].init.body as string).to, [{ email: 't@example.test' }]);
});

Deno.test('PAY-12 notify-payment: send:false skips Brevo', async () => {
  const s = setup({ claim: { data: { send: false }, error: null } });
  assertEquals(await (await s.post({ order_id: ORDER, event: 'approved' })).json(), { ok: true, sent: false });
  assertEquals(s.fetched.length, 0);
});

Deno.test('PAY-12 notify-payment: forbidden from the claim is passed through', async () => {
  const s = setup({ claim: { data: null, error: { message: 'forbidden' } } });
  const res = await s.post({ order_id: ORDER, event: 'approved' });
  assertEquals(res.status, 403);
  assertEquals(s.fetched.length, 0);
});

Deno.test('PAY-12 notify-payment: a Brevo failure releases the claim and reports a fixed message', async () => {
  const s = setup({ brevoStatus: 500 });
  const res = await s.post({ order_id: ORDER, event: 'requested' });
  assertEquals(await res.json(), { ok: true, sent: false });
  assertEquals(s.calls.map((c) => c.fn), ['claim_payment_email', 'release_payment_email']);
  assertEquals(s.reported, ['notify-payment:Payment email failed.']);
});

Deno.test('PAY-12 notify-payment: no recipients releases the claim', async () => {
  const s = setup({ claim: claim({ to: [] }) });
  assertEquals(await (await s.post({ order_id: ORDER, event: 'requested' })).json(), { ok: true, sent: false });
  assertEquals(s.calls.map((c) => c.fn), ['claim_payment_email', 'release_payment_email']);
  assertEquals(s.fetched.length, 0);
});

Deno.test('PAY-12 notify-payment: missing secrets degrade without claiming', async () => {
  const s = setup({ notify: false });
  assertEquals(await (await s.post({ order_id: ORDER, event: 'requested' })).json(), { ok: true, sent: false });
  assertEquals(s.calls.length, 0);
  assertEquals(s.reported, ['notify-payment:Brevo is not configured.']);
});

Deno.test('PAY-12 notify-payment: with waitUntil the response returns before the send finishes', async () => {
  const s = setup({ waitUntil: true });
  const res = await s.post({ order_id: ORDER, event: 'approved' });
  assertEquals(await res.json(), { ok: true, sent: true });
  await Promise.all(s.pending);
  assertEquals(s.fetched.length, 1);
});
