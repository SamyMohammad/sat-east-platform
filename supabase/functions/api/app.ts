// `api` Edge Function (docs/16 §8): one Hono router for the routes in docs/07 §1.2.
// Business rules stay in Postgres; routes add only what needs a secret or a third party
// (here: App Check). Built from supabase/templates/edge-function.ts.
import { type Context, Hono } from 'npm:hono@4.13.13';
import { cors } from 'npm:hono@4.13.13/cors';
import { type AppCheckConfig, appCheckGate } from '../_shared/app_check.ts';
import { rewriteMediaPlaylist } from './video/playlist.ts';
import type { VideoStorage } from './video/r2.ts';
import { signToken, verifyToken } from './video/token.ts';
import { type BrevoConfig, sendEmail } from './notify/brevo.ts';
import { buildEmail, type PaymentEvent } from './notify/templates.ts';
import { parseOutbox, type PosthogConfig, sendBatch } from './analytics/posthog.ts';

// Mirror of docs/07 §9 — keep in sync.
const ERROR_CODES = [
  'not_authenticated', 'forbidden', 'invalid_input', 'not_enrolled', 'access_expired',
  'topic_locked', 'attempt_closed', 'deadline_passed', 'device_limit', 'device_revoked',
  'homework_needed', 'cooldown_active', 'pool_exhausted', 'rate_limited', 'payment_invalid', 'internal', 'video_needed',
  'playback_superseded',
] as const;
type ErrorCode = (typeof ERROR_CODES)[number];

function isErrorCode(value: string): value is ErrorCode {
  return (ERROR_CODES as readonly string[]).includes(value);
}

function fail(c: Context, code: ErrorCode, message: string) {
  const status = code === 'not_authenticated' ? 401
    : code === 'forbidden' ? 403
    : code === 'internal' ? 500
    : code === 'playback_superseded' ? 409
    : 400;
  return c.json({ error: { code, message } }, status);
}

/** The verified caller and a way to call an RPC as them (auth.uid() + RLS apply). */
export type Caller = {
  userId: string | undefined;
  rpc: (fn: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string; code?: string } | null }>;
};

export type Deps = {
  /** null → not signed in. */
  authenticate: (req: Request) => Promise<Caller | null>;
  appCheck: AppCheckConfig;
  reportError: (error: unknown, context: { route: string; userId?: string; code?: string }) => Promise<void>;
  log?: (line: string) => void;
  videoAllowedOrigins?: string[];
  /** Cheap DB reachability check for GET /health. Missing -> reported unhealthy. */
  ping?: () => Promise<boolean>;
  /** Epoch milliseconds; injectable for tests. */
  now?: () => number;
  /** Brevo settings; undefined when the secrets are missing (emails degrade, payments go on). */
  notify?: BrevoConfig;
  /** service_role RPC (no user): get_payment_email_facts and release_payment_email only. */
  adminRpc?: Caller['rpc'];
  /**
   * PAY-02 proof purge (pg_cron -> POST /cron/purge-proofs): removes objects from the proof bucket
   * with the service role. Undefined when the service key is missing: the route then refuses.
   */
  proofPurge?: { remove: (names: string[]) => Promise<void> };
  /**
   * NFR-18 analytics (pg_cron -> POST /cron/analytics): sends the outbox to PostHog. Undefined when
   * the POSTHOG_* secrets are missing: rows wait in the outbox until analytics_keep_days drops them.
   */
  analytics?: PosthogConfig;
  /** EdgeRuntime.waitUntil: send after responding (docs/16 §8). Absent -> the route awaits the send. */
  waitUntil?: (task: Promise<unknown>) => void;
  /** Undefined when video secrets are unavailable; other routes remain usable. */
  video?: {
    secret: string;
    supabaseUrl: string;
    storage: VideoStorage;
    /**
     * SEC-11 service-role check: is this session the user's current stream for the asset? Throws on
     * a database error; the routes then fail closed.
     */
    streamCurrent: (userId: string, assetId: string, sessionId: string) => Promise<boolean>;
    serviceKey: (assetId: string) => Promise<{ key: Uint8Array<ArrayBuffer>; prefix: string } | null>;
    now: () => number;
  };
};

// {user_id}/{order_id}/{file}, as private.proof_upload_allowed accepts it.
const PROOF_OBJECT = /^[0-9a-f-]{36}\/[0-9a-f-]{36}\/[A-Za-z0-9._-]{1,100}$/;

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const HLS = { 'content-type': 'application/vnd.apple.mpegurl', 'cache-control': 'no-store' };

async function assetId(c: Context): Promise<string | null> {
  const body = await c.req.json().catch(() => null);
  return typeof body?.asset_id === 'string' && UUID.test(body.asset_id) ? body.asset_id.toLowerCase() : null;
}

/** Staff tokens carry no session and skip the check; students must hold the current stream. */
async function streamHeld(video: NonNullable<Deps['video']>, p: { u: string; a: string; s: string | null }) {
  return p.s === null || await video.streamCurrent(p.u, p.a, p.s);
}

function rpcFailure(c: Context, error: { message: string }) {
  return isErrorCode(error.message) ? fail(c, error.message, error.message)
    : fail(c, 'internal', 'Something went wrong.');
}

let notifyUnconfiguredReported = false;
let analyticsUnconfiguredReported = false;
/** Test hook: lets the once-per-isolate "not configured" reports fire again. */
export function resetNotifyReportFlag() {
  notifyUnconfiguredReported = false;
  analyticsUnconfiguredReported = false;
}

/** Batches one cron call sends at most; the next run (10 min) takes the rest. */
const ANALYTICS_MAX_BATCHES = 5;

export function createApp(deps: Deps) {
  const app = new Hono().basePath('/api');
  const videoCors = cors({
    origin: deps.videoAllowedOrigins ?? '*',
    allowMethods: ['GET', 'POST', 'OPTIONS'],
    allowHeaders: ['authorization', 'content-type', 'x-client-info', 'apikey', 'x-firebase-appcheck', 'x-device-id'],
  });
  app.use('/video-otp', videoCors);
  app.use('/v/*', videoCors);
  app.use('/teacher/*', videoCors);
  app.use('/notify-payment', videoCors); // web checkout calls it from the browser
  app.use('/register-device', videoCors); // web login calls it from the browser (AUTH-04)
  app.use('/v/*', async (c, next) => {
    c.header('cache-control', 'no-store');
    await next();
  });

  // Never forward raw dependency errors: they may contain signed URLs or key data.
  const videoRoute = (route: string, handler: (c: Context) => Promise<Response>) => async (c: Context) => {
    try {
      return await handler(c);
    } catch {
      await deps.reportError(new Error('Video request failed.'), { route });
      return fail(c, 'internal', 'Something went wrong.');
    }
  };

  // Uptime monitor target (docs/07 §1.2): no auth, no data. One DB ping per 10 s per isolate.
  const HEALTH_TTL_MS = 10_000;
  const now = deps.now ?? Date.now;
  let health: { ok: boolean; at: number } | undefined;
  app.get('/health', async (c) => {
    const t = now();
    if (!health || t - health.at >= HEALTH_TTL_MS || t < health.at) {
      let ok = false;
      try {
        ok = deps.ping ? await deps.ping() : false;
      } catch {
        ok = false;
      }
      health = { ok, at: t };
    }
    c.header('cache-control', 'no-store');
    return c.json({ ok: health.ok }, health.ok ? 200 : 503);
  });

  app.post('/video-otp', videoRoute('video-otp', async (c) => {
    const caller = await deps.authenticate(c.req.raw);
    if (!caller) return fail(c, 'not_authenticated', 'Sign in required.');
    const gate = await appCheckGate(c.req.raw, 'video-otp', deps.appCheck, deps.log);
    if (!gate.allow) return fail(c, 'forbidden', 'App verification failed.');
    const video = deps.video;
    if (!video) return fail(c, 'internal', 'Video is unavailable.');
    const body = await c.req.json().catch(() => null);
    const id = typeof body?.asset_id === 'string' && UUID.test(body.asset_id) ? body.asset_id.toLowerCase() : null;
    if (!id) return fail(c, 'invalid_input', 'asset_id is required.');
    // Absent session_id takes the stream over; a uuid renews it. Anything else is rejected.
    const rawSession: unknown = body.session_id;
    if (rawSession !== undefined && !(typeof rawSession === 'string' && UUID.test(rawSession))) {
      return fail(c, 'invalid_input', 'session_id must be a uuid.');
    }
    const sessionId = typeof rawSession === 'string' ? rawSession.toLowerCase() : null;
    const { data, error } = await caller.rpc('video_playback_grant', { p_asset_id: id, p_session_id: sessionId });
    if (error) return rpcFailure(c, error);
    if (!data || typeof data !== 'object') throw new Error('Invalid grant.');
    const grant = data as Record<string, unknown>;
    if (grant.ok === false) {
      return typeof grant.error === 'string' ? rpcFailure(c, { message: grant.error })
        : fail(c, 'internal', 'Something went wrong.');
    }
    if (grant.ok !== true || !Number.isSafeInteger(grant.resume_s) || (grant.resume_s as number) < 0) throw new Error('Invalid grant.');
    if (grant.provider !== 'r2_hls' || grant.asset_id !== id || typeof grant.user_id !== 'string' || grant.user_id !== caller.userId
      || !Number.isSafeInteger(grant.key_ttl_s) || (grant.key_ttl_s as number) <= 0
      || !Number.isSafeInteger(grant.playlist_ttl_s) || (grant.playlist_ttl_s as number) <= 0) throw new Error('Invalid grant.');
    // Present on every grant: a uuid for students, null for staff (never missing).
    const session = grant.session_id;
    if (!('session_id' in grant) || (session !== null && !(typeof session === 'string' && UUID.test(session)))
      || (sessionId !== null && session !== null && session !== sessionId)) throw new Error('Invalid grant.');
    const watermark = grant.watermark as { name?: unknown; short_id?: unknown } | null;
    if (!watermark || (watermark.name !== null && typeof watermark.name !== 'string') || typeof watermark.short_id !== 'string') throw new Error('Invalid grant.');
    const t = video.now();
    const e = t + (grant.playlist_ttl_s as number);
    const token = await signToken({ k: 'p', a: id, u: grant.user_id, s: session as string | null, t, e,
      key_ttl_s: grant.key_ttl_s as number, playlist_ttl_s: grant.playlist_ttl_s as number }, video.secret);
    return c.json({ provider: 'r2_hls',
      hls_url: `${video.supabaseUrl.replace(/\/$/, '')}/functions/v1/api/v/${token}/master.m3u8`,
      expires_at: e, watermark: { name: watermark.name, short_id: watermark.short_id }, resume_s: grant.resume_s,
      session_id: session });
  }));

  app.get('/v/:token/key', videoRoute('video-key', async (c) => {
    const video = deps.video;
    if (!video) return fail(c, 'internal', 'Video is unavailable.');
    const now = video.now();
    const p = await verifyToken(c.req.param('token') ?? '', video.secret, now);
    if (!p || now - p.t > p.key_ttl_s) return fail(c, 'forbidden', 'Playback expired.');
    if (!await streamHeld(video, p)) return fail(c, 'playback_superseded', 'Playing somewhere else.');
    const result = await video.serviceKey(p.a);
    if (!result) return fail(c, 'forbidden', 'Playback unavailable.');
    if (result.key.length !== 16 || result.prefix !== `videos/${p.a}`) throw new Error('Invalid key data.');
    return c.body(result.key, 200, { 'content-type': 'application/octet-stream', 'cache-control': 'no-store' });
  }));

  app.get('/v/:token/:file', videoRoute('video-playlist', async (c) => {
    const file = c.req.param('file') ?? '';
    if (!/^[A-Za-z0-9_-]+\.m3u8$/.test(file)) return c.notFound();
    const video = deps.video;
    if (!video) return fail(c, 'internal', 'Video is unavailable.');
    const p = await verifyToken(c.req.param('token') ?? '', video.secret, video.now());
    if (!p) return fail(c, 'forbidden', 'Playback expired.');
    if (!await streamHeld(video, p)) return fail(c, 'playback_superseded', 'Playing somewhere else.');
    const prefix = `videos/${p.a}`;
    const text = await video.storage.getText(prefix, file);
    if (text === null) return c.notFound();
    if (file === 'master.m3u8') return c.body(text, 200, HLS);
    return c.body(await rewriteMediaPlaylist(text, (name) => video.storage.segmentUrl(prefix, name, p.playlist_ttl_s)), 200, HLS);
  }));

  app.post('/teacher/video-upload-urls', videoRoute('teacher/video-upload-urls', async (c) => {
    const caller = await deps.authenticate(c.req.raw);
    if (!caller) return fail(c, 'not_authenticated', 'Sign in required.');
    const body = await c.req.json().catch(() => null);
    const files: unknown = body?.files;
    if (typeof body?.asset_id !== 'string' || !UUID.test(body.asset_id)
      || !Array.isArray(files) || files.length < 1 || files.length > 2000
      || files.some((file) => typeof file !== 'string' || !/^[A-Za-z0-9_-]{1,64}\.(m3u8|ts)$/.test(file))
      || new Set(files).size !== files.length || !files.includes('master.m3u8')) {
      return fail(c, 'invalid_input', 'Invalid upload file list.');
    }
    const video = deps.video;
    if (!video) return fail(c, 'internal', 'Video is unavailable.');
    const id = body.asset_id.toLowerCase();
    const { data, error } = await caller.rpc('teacher_video_upload_grant', { p_asset_id: id });
    if (error) return rpcFailure(c, error);
    const grant = data as { r2_prefix?: unknown; ttl_s?: unknown } | null;
    if (grant?.r2_prefix !== `videos/${id}` || !Number.isSafeInteger(grant.ttl_s) || (grant.ttl_s as number) <= 0) {
      throw new Error('Invalid upload grant.');
    }
    const urls: Record<string, string> = {};
    for (const file of files as string[]) urls[file] = await video.storage.presignPut(grant.r2_prefix, file, grant.ttl_s as number);
    c.header('cache-control', 'no-store');
    return c.json({ urls, expires_in: grant.ttl_s });
  }));

  app.post('/teacher/video-delete', videoRoute('teacher/video-delete', async (c) => {
    const caller = await deps.authenticate(c.req.raw);
    if (!caller) return fail(c, 'not_authenticated', 'Sign in required.');
    const video = deps.video;
    if (!video) return fail(c, 'internal', 'Video is unavailable.');
    const id = await assetId(c);
    if (!id) return fail(c, 'invalid_input', 'asset_id is required.');
    const prefixResult = await caller.rpc('teacher_video_prefix', { p_asset_id: id });
    if (prefixResult.error) return rpcFailure(c, prefixResult.error);
    const data = prefixResult.data as { provider?: unknown; r2_prefix?: unknown } | null;
    if (data?.provider === 'r2_hls' && data.r2_prefix === `videos/${id}`) {
      const prefix = `${data.r2_prefix}/`;
      const keys = await video.storage.list(prefix);
      if (keys.some((key) => !key.startsWith(prefix))) throw new Error('Invalid deletion prefix.');
      await video.storage.delete(keys);
    } else {
      throw new Error('Invalid deletion prefix.');
    }
    const { data: result, error } = await caller.rpc('teacher_delete_video', { p_asset_id: id });
    return error ? rpcFailure(c, error) : c.json(result);
  }));

  // PAY-12 (docs/07 §1.2): payment emails. The client only names the order and the event; the
  // claim RPC checks the caller, makes the email once-only and returns recipients and facts.
  const EVENTS = ['requested', 'approved', 'rejected'];
  app.post('/notify-payment', async (c) => {
    const caller = await deps.authenticate(c.req.raw);
    if (!caller) return fail(c, 'not_authenticated', 'Sign in required.');
    const body = await c.req.json().catch(() => null);
    if (typeof body?.order_id !== 'string' || !UUID.test(body.order_id)
      || typeof body.event !== 'string' || !EVENTS.includes(body.event)) {
      return fail(c, 'invalid_input', 'order_id and event are required.');
    }
    const orderId = body.order_id.toLowerCase();
    const event = body.event as PaymentEvent;
    const notify = deps.notify;
    const adminRpc = deps.adminRpc;
    if (!notify || !adminRpc) {
      // Once per isolate, no user id: a missing secret must not flood Sentry on every request.
      if (!notifyUnconfiguredReported) {
        notifyUnconfiguredReported = true;
        await deps.reportError(new Error('Payment email is not configured.'), { route: 'notify-payment' });
      }
      return c.json({ ok: true, sent: false });
    }
    const { data, error } = await caller.rpc('claim_payment_email', { p_order_id: orderId, p_event: event });
    if (error) return rpcFailure(c, error);
    const claimed = data as Record<string, unknown> | null;
    if (!claimed || claimed.send !== true) return c.json({ ok: true, sent: false });

    // Recipients and facts are read with the service role only after the user's claim succeeded.
    const release = () => adminRpc('release_payment_email', { p_order_id: orderId, p_event: event });
    const task = async (): Promise<boolean> => {
      try {
        const facts = await adminRpc('get_payment_email_facts', { p_order_id: orderId, p_event: event });
        if (facts.error) throw new Error('Payment email facts failed.');
        const claim = (facts.data ?? {}) as Record<string, unknown>;
        const to = Array.isArray(claim.to) ? claim.to.filter((a): a is string => typeof a === 'string' && a.includes('@')) : [];
        if (to.length === 0) {
          await release();
          return false;
        }
        const email = buildEmail(event, {
          studentName: typeof claim.student_name === 'string' ? claim.student_name : null,
          courseTitle: typeof claim.course_title === 'string' ? claim.course_title : 'your course',
          amountMinor: typeof claim.amount_minor === 'number' ? claim.amount_minor : 0,
          currency: typeof claim.currency === 'string' ? claim.currency : '',
          method: typeof claim.method === 'string' ? claim.method : null,
          rejectReason: typeof claim.reject_reason === 'string' ? claim.reject_reason : null,
          decidedAt: typeof claim.decided_at === 'string' ? claim.decided_at : null,
        });
        await sendEmail(notify, { to, ...email });
        return true;
      } catch {
        // Fixed text only: the Brevo key and email bodies must never reach logs or Sentry.
        await deps.reportError(new Error('Payment email failed.'), { route: 'notify-payment', userId: caller.userId });
        await release().catch(() => undefined);
        return false;
      }
    };
    if (deps.waitUntil) {
      deps.waitUntil(task());
      return c.json({ ok: true, sent: true });
    }
    return c.json({ ok: true, sent: await task() });
  });

  // pg_cron routes: the secret lives only in Vault; the database compares it
  // (service_cron_secret_ok). Returns the refusal, or null when the caller is the cron job.
  const cronRefused = async (c: Context, adminRpc: Caller['rpc'], route: string) => {
    const secret = c.req.header('x-cron-secret') ?? '';
    if (secret === '' || secret.length > 200) return fail(c, 'forbidden', 'Not allowed.');
    const check = await adminRpc('service_cron_secret_ok', { p_secret: secret }).catch(() => null);
    if (!check || check.error) {
      await deps.reportError(new Error('Cron secret check failed.'), { route });
      return fail(c, 'internal', 'Something went wrong.');
    }
    return check.data === true ? null : fail(c, 'forbidden', 'Not allowed.');
  };

  // PAY-02 (spec D5): pg_cron asks for the proof screenshots past proof_retention_days to be
  // deleted. SQL cannot delete Storage files, so this route removes them through the Storage API
  // with the service role, then marks the proof rows. The caller is the database, not a user.
  app.post('/cron/purge-proofs', async (c) => {
    const purge = deps.proofPurge;
    const adminRpc = deps.adminRpc;
    if (!purge || !adminRpc) {
      await deps.reportError(new Error('Proof purge is not configured.'), { route: 'cron/purge-proofs' });
      return fail(c, 'internal', 'Proof purge is not configured.');
    }
    const refused = await cronRefused(c, adminRpc, 'cron/purge-proofs');
    if (refused) return refused;
    try {
      const due = await adminRpc('service_due_payment_proofs', {});
      if (due.error || !Array.isArray(due.data)) throw new Error('Due proofs lookup failed.');
      const names = due.data as unknown[];
      // Defence in depth: only ever delete names shaped like proof objects.
      if (names.some((name) => typeof name !== 'string' || !PROOF_OBJECT.test(name))) {
        throw new Error('Invalid proof object name.');
      }
      if (names.length > 0) await purge.remove(names as string[]);
      const marked = await adminRpc('service_mark_purged_proofs', {});
      if (marked.error) throw new Error('Marking purged proofs failed.');
      const count = (marked.data as { marked?: unknown } | null)?.marked;
      return c.json({ ok: true, deleted: names.length, marked: typeof count === 'number' ? count : 0 });
    } catch {
      // Fixed text only: object names carry user ids.
      await deps.reportError(new Error('Proof purge failed.'), { route: 'cron/purge-proofs' });
      return fail(c, 'internal', 'Something went wrong.');
    }
  });

  // NFR-18: pg_cron asks for the analytics outbox to be sent to PostHog. Rows are marked sent only
  // after PostHog accepted the batch; a resend after a lost response is deduplicated by uuid.
  app.post('/cron/analytics', async (c) => {
    const posthog = deps.analytics;
    const adminRpc = deps.adminRpc;
    if (!posthog || !adminRpc) {
      // Once per isolate: the cron calls every 10 minutes while rows wait.
      if (!analyticsUnconfiguredReported) {
        analyticsUnconfiguredReported = true;
        await deps.reportError(new Error('Analytics is not configured.'), { route: 'cron/analytics' });
      }
      return c.json({ ok: true, sent: 0 });
    }
    const refused = await cronRefused(c, adminRpc, 'cron/analytics');
    if (refused) return refused;
    let sent = 0;
    try {
      for (let i = 0; i < ANALYTICS_MAX_BATCHES; i++) {
        const due = await adminRpc('service_due_analytics_events', {});
        if (due.error) throw new Error('Analytics lookup failed.');
        const events = parseOutbox(due.data);
        if (events.length === 0) break;
        await sendBatch(posthog, events);
        const marked = await adminRpc('service_mark_analytics_sent', { p_ids: events.map((e) => e.id) });
        if (marked.error) throw new Error('Marking analytics events failed.');
        sent += events.length;
      }
      return c.json({ ok: true, sent });
    } catch (e) {
      // Fixed text only (status code at most): events carry user ids.
      const message = e instanceof Error && /^PostHog batch failed: \d+$/.test(e.message)
        ? e.message : 'Analytics send failed.';
      await deps.reportError(new Error(message), { route: 'cron/analytics' });
      return fail(c, 'internal', 'Something went wrong.');
    }
  });

  // AUTH-04 (docs/07 §8): App Check, then service_register_device with the verified user id.
  // Users cannot call the RPC themselves, so this route (and App Check) cannot be skipped.
  app.post('/register-device', async (c) => {
    const caller = await deps.authenticate(c.req.raw);
    if (!caller?.userId) return fail(c, 'not_authenticated', 'Sign in required.');

    const gate = await appCheckGate(c.req.raw, 'register-device', deps.appCheck, deps.log);
    if (!gate.allow) return fail(c, 'forbidden', 'App verification failed.');

    const body = await c.req.json<{ fingerprint?: unknown; platform?: unknown; label?: unknown }>()
      .catch(() => null);
    if (typeof body?.fingerprint !== 'string') return fail(c, 'invalid_input', 'fingerprint is required.');
    const platform = typeof body.platform === 'string' ? body.platform : null;
    const label = typeof body.label === 'string' ? body.label : null;

    const adminRpc = deps.adminRpc;
    if (!adminRpc) {
      await deps.reportError(new Error('register-device has no service client.'), {
        route: 'register-device', userId: caller.userId,
      });
      return fail(c, 'internal', 'Something went wrong.');
    }
    const { data, error } = await adminRpc('service_register_device', {
      p_user_id: caller.userId, p_fingerprint: body.fingerprint, p_platform: platform, p_label: label,
    });
    if (error) {
      if (isErrorCode(error.message)) return fail(c, error.message, error.message);
      // Postgres error code only — never tokens or PII.
      console.error('api/register-device rpc failed', error.code);
      await deps.reportError(new Error(`rpc failed: ${error.code}`), {
        route: 'register-device', userId: caller.userId, code: error.code,
      });
      return fail(c, 'internal', 'Something went wrong.');
    }
    // { status: 'ok', device_id } or { status: 'limit_reached', devices, changes_left }
    return c.json(data);
  });

  return app;
}
