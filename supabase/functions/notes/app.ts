// `notes` Edge Function (SEC-12, docs/07 §1.2): hands a student the notes PDF with their name and
// short id stamped into every page. Separate from `api` so a memory spike here cannot take down
// video or payments. Business rules stay in Postgres (notes_file_grant); this adds only what needs
// the service role and a PDF library. Built from supabase/templates/edge-function.ts.
//
// The error helpers below are a small local copy of api/app.ts: importing them from there would
// pull the whole `api` app (video, payments, analytics) into this function's bundle.
import { type Context, Hono } from 'npm:hono@4.13.13';
import { cors } from 'npm:hono@4.13.13/cors';
import { type AppCheckConfig, appCheckGate } from '../_shared/app_check.ts';
import { createQueue, QueueFullError } from './queue.ts';
import { ObjectTooLargeError } from './storage.ts';
import { stampPdf, StampError } from './stamp.ts';

// Mirror of docs/07 §9 (the codes this function can return) — keep in sync.
const ERROR_CODES = [
  'not_authenticated', 'forbidden', 'invalid_input', 'device_revoked', 'rate_limited', 'internal',
  'notes_invalid_pdf',
] as const;
type ErrorCode = (typeof ERROR_CODES)[number];

function isErrorCode(value: string): value is ErrorCode {
  return (ERROR_CODES as readonly string[]).includes(value);
}

function fail(c: Context, code: ErrorCode, message: string) {
  const status = code === 'not_authenticated' ? 401
    : code === 'forbidden' ? 403
    : code === 'internal' ? 500
    : 400;
  return c.json({ error: { code, message } }, status);
}

/** The verified caller and a way to call an RPC as them (auth.uid() + RLS + x-device-id apply). */
export type Caller = {
  userId: string | undefined;
  rpc: (fn: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string; code?: string } | null }>;
};

export type Deps = {
  /** null -> not signed in. */
  authenticate: (req: Request) => Promise<Caller | null>;
  appCheck: AppCheckConfig;
  reportError: (error: unknown, context: { route: string; userId?: string; code?: string }) => Promise<void>;
  log?: (line: string) => void;
  /** Allowed browser origins. Undefined -> any origin (tests only); production passes a list. */
  allowedOrigins?: string[];
  /**
   * Reads a notes object with the service role: its bytes, null when it does not exist. Throws
   * ObjectTooLargeError when it passes the size cap and any other error on failure.
   */
  readObject: (path: string) => Promise<Uint8Array | null>;
  /** Injectable for tests; defaults to the real stamper. */
  stamp?: typeof stampPdf;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// {topic_id}/{asset_id}.pdf, the only shape notes_file_grant returns.
const NOTES_PATH = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.pdf$/i;
const SHORT_ID = /^[0-9A-Fa-f]{6}$/;
/** The identity a trial stamp uses on /check. */
const TRIAL = { name: 'Check Student', shortId: '000000' };

/**
 * Requests allowed to wait for the heavy section (read + stamp) behind the one running. Beyond
 * this the answer is rate_limited at once: a worker holds one PDF at a time, so a long line would
 * only time out the callers at the back. 8 covers a class opening notes together; the client's
 * retry button handles the rest.
 */
export const MAX_WAITING_REQUESTS = 8;

type Grant = { path: string; stamp: boolean; name: string | null; shortId: string };

export function createApp(deps: Deps) {
  const app = new Hono().basePath('/notes');
  const stamp = deps.stamp ?? stampPdf;
  // App-scoped: one per worker. Auth and the grant stay outside it.
  const heavy = createQueue(MAX_WAITING_REQUESTS);

  // CORS on every response, errors included (the middleware sets headers before the handler runs).
  app.use('*', cors({
    origin: deps.allowedOrigins ?? '*',
    allowMethods: ['POST', 'OPTIONS'],
    allowHeaders: ['authorization', 'content-type', 'x-client-info', 'apikey', 'x-firebase-appcheck', 'x-device-id'],
  }));

  /**
   * Shared front half of both routes: sign-in, App Check, asset id, grant as the caller. Returns a
   * Response to send, or the validated grant. Never reads the object.
   */
  async function authorise(c: Context, route: string): Promise<Response | { caller: Caller; grant: Grant }> {
    const caller = await deps.authenticate(c.req.raw);
    if (!caller) return fail(c, 'not_authenticated', 'Sign in required.');
    const gate = await appCheckGate(c.req.raw, route, deps.appCheck, deps.log);
    if (!gate.allow) return fail(c, 'forbidden', 'App verification failed.');
    const body = await c.req.json().catch(() => null);
    const assetId = typeof body?.asset_id === 'string' && UUID.test(body.asset_id) ? body.asset_id.toLowerCase() : null;
    if (!assetId) return fail(c, 'invalid_input', 'asset_id is required.');

    const { data, error } = await caller.rpc('notes_file_grant', { p_asset_id: assetId });
    if (error) {
      if (isErrorCode(error.message)) return fail(c, error.message, error.message);
      // The Postgres code only: the message can quote data.
      await deps.reportError(new Error('Notes grant failed.'), { route, userId: caller.userId, code: error.code });
      return fail(c, 'internal', 'Something went wrong.');
    }
    if (!data || typeof data !== 'object') throw new Error('Invalid grant.');
    const raw = data as Record<string, unknown>;
    if (raw.ok === false) {
      // Returned, not raised, so the rate-limit counter write is kept.
      return typeof raw.error === 'string' && isErrorCode(raw.error)
        ? fail(c, raw.error, raw.error)
        : fail(c, 'internal', 'Something went wrong.');
    }
    if (raw.ok !== true || typeof raw.path !== 'string' || !NOTES_PATH.test(raw.path) || typeof raw.stamp !== 'boolean'
      || (raw.name !== null && typeof raw.name !== 'string') || typeof raw.short_id !== 'string' || !SHORT_ID.test(raw.short_id)) {
      throw new Error('Invalid grant.');
    }
    return { caller, grant: { path: raw.path, stamp: raw.stamp, name: raw.name as string | null, shortId: raw.short_id } };
  }

  // Never forward raw dependency errors: they may contain signed URLs, paths or file content.
  const guarded = (route: string, handler: (c: Context) => Promise<Response>) => async (c: Context) => {
    try {
      return await handler(c);
    } catch (error) {
      if (error instanceof QueueFullError) return fail(c, 'rate_limited', 'rate_limited');
      await deps.reportError(new Error('Notes request failed.'), { route });
      return fail(c, 'internal', 'Something went wrong.');
    }
  };

  // POST /notes/file {asset_id} -> the PDF bytes: stamped for a student, the original for a teacher.
  app.post('/file', guarded('notes-file', async (c) => {
    const auth = await authorise(c, 'notes-file');
    if (auth instanceof Response) return auth;
    const { caller, grant } = auth;
    // Read and stamp one request at a time; the original is dropped as soon as stamping ends.
    const out = await heavy.run(async (): Promise<{ bytes: Uint8Array } | 'missing' | 'stamp_failed'> => {
      let original = await deps.readObject(grant.path);
      if (original === null) return 'missing';
      if (!grant.stamp) return { bytes: original };
      try {
        return { bytes: await stamp(original, { name: grant.name, shortId: grant.shortId }) };
      } catch (error) {
        // No bytes at all: the clean file is never sent instead.
        await deps.reportError(new Error('Notes stamping failed.'), {
          route: 'notes-file',
          userId: caller.userId,
          code: error instanceof StampError ? `stamp_${error.reason}` : 'stamp_unexpected',
        });
        return 'stamp_failed';
      } finally {
        original = null;
      }
    });
    if (out === 'missing') return fail(c, 'invalid_input', 'Notes file not found.');
    if (out === 'stamp_failed') return fail(c, 'internal', 'Something went wrong.');
    const bytes = out.bytes;
    // application/octet-stream: the Dart functions_client decodes any other binary type as text.
    return c.body(bytes as Uint8Array<ArrayBuffer>, 200, {
      'content-type': 'application/octet-stream',
      'cache-control': 'no-store',
      'x-content-type-options': 'nosniff',
    });
  }));

  // POST /notes/check {asset_id} -> {ok:true} when the file can be stamped. Teachers only: it is
  // the upload check, run before the note is confirmed.
  app.post('/check', guarded('notes-check', async (c) => {
    const auth = await authorise(c, 'notes-check');
    if (auth instanceof Response) return auth;
    const { caller, grant } = auth;
    // stamp === false is how the grant marks a teacher.
    if (grant.stamp) return fail(c, 'forbidden', 'Teachers only.');
    const out = await heavy.run(async (): Promise<'ok' | 'missing' | 'invalid'> => {
      let original: Uint8Array | null;
      try {
        original = await deps.readObject(grant.path);
      } catch (error) {
        if (error instanceof ObjectTooLargeError) return 'invalid';
        throw error;
      }
      if (original === null) return 'missing';
      try {
        await stamp(original, TRIAL);
      } catch (error) {
        // A file the stamper refuses is the teacher's to fix, not an incident; anything else is one.
        if (!(error instanceof StampError)) {
          await deps.reportError(new Error('Notes trial stamp failed.'), { route: 'notes-check', userId: caller.userId, code: 'stamp_unexpected' });
        }
        return 'invalid';
      } finally {
        original = null;
      }
      return 'ok';
    });
    if (out === 'missing') return fail(c, 'invalid_input', 'Notes file not found.');
    if (out === 'invalid') return fail(c, 'notes_invalid_pdf', 'This PDF cannot be protected.');
    return c.json({ ok: true });
  }));

  return app;
}
