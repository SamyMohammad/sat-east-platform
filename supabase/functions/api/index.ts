import { createAdminClient, createContextClient, verifyAuth } from 'npm:@supabase/server@1.9.1/core';
import { appCheckConfigFromEnv } from '../_shared/app_check.ts';
import { captureError, initSentry } from '../_shared/sentry.ts';
import { createApp, type Deps } from './app.ts';
import { R2Storage } from './video/r2.ts';
import type { BrevoConfig } from './notify/brevo.ts';
import type { PosthogConfig } from './analytics/posthog.ts';

initSentry('api');

function videoFromEnv(): Deps['video'] {
  // Dashboard pastes can carry a trailing newline/space; R2 then rejects the key length.
  const env = (name: string) => Deno.env.get(name)?.trim();
  const secret = env('VIDEO_TOKEN_SECRET');
  const supabaseUrl = env('SUPABASE_URL');
  const serviceRoleKey = env('SUPABASE_SERVICE_ROLE_KEY');
  const accountId = env('R2_ACCOUNT_ID');
  const accessKeyId = env('R2_ACCESS_KEY_ID');
  const secretAccessKey = env('R2_SECRET_ACCESS_KEY');
  const bucket = env('R2_BUCKET');
  if (!secret || !supabaseUrl || !serviceRoleKey || !accountId || !accessKeyId || !secretAccessKey || !bucket) return undefined;
  return {
    secret, supabaseUrl,
    storage: new R2Storage({ accountId, accessKeyId, secretAccessKey, bucket }),
    now: () => Math.floor(Date.now() / 1000),
    async streamCurrent(userId, assetId, sessionId) {
      const admin = createAdminClient({ env: { url: supabaseUrl, secretKeys: { default: serviceRoleKey } } });
      const { data, error } = await admin.rpc('service_video_stream_current', {
        p_user_id: userId, p_asset_id: assetId, p_session_id: sessionId,
      });
      // Fail closed: an error or anything but a real boolean is never "current".
      if (error || typeof data !== 'boolean') throw new Error('Video stream check failed.');
      return data;
    },
    async serviceKey(assetId) {
      const admin = createAdminClient({ env: { url: supabaseUrl, secretKeys: { default: serviceRoleKey } } });
      const { data, error } = await admin.rpc('service_video_key', { p_asset_id: assetId });
      if (error) throw new Error('Video key lookup failed.');
      if (data === null) return null;
      if (typeof data?.key_hex !== 'string' || !/^[a-fA-F0-9]{32}$/.test(data.key_hex)
        || data.r2_prefix !== `videos/${assetId}`) throw new Error('Invalid video key.');
      return {
        key: Uint8Array.from(data.key_hex.match(/../g)!, (hex: string) => parseInt(hex, 16)),
        prefix: data.r2_prefix,
      };
    },
  };
}

// Brevo secrets (PAY-12). Missing -> undefined: the notify route degrades, payments are unaffected.
function notifyFromEnv(): BrevoConfig | undefined {
  const apiKey = Deno.env.get('BREVO_API_KEY')?.trim();
  const senderEmail = Deno.env.get('BREVO_SENDER_EMAIL')?.trim();
  return apiKey && senderEmail ? { apiKey, senderEmail } : undefined;
}

// PostHog secrets (NFR-18). Missing -> undefined: the analytics route sends nothing.
function analyticsFromEnv(): PosthogConfig | undefined {
  const apiKey = Deno.env.get('POSTHOG_KEY')?.trim();
  const host = Deno.env.get('POSTHOG_HOST')?.trim();
  return apiKey && host?.startsWith('https://') ? { apiKey, host } : undefined;
}

// service_role RPC for the payment email facts/release (never exposed to users). Undefined when
// the Supabase URL or service key is unavailable: the notify route then degrades.
function adminRpcFromEnv(): Deps['adminRpc'] {
  const url = Deno.env.get('SUPABASE_URL')?.trim();
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')?.trim();
  if (!url || !key) return undefined;
  const admin = createAdminClient({ env: { url, secretKeys: { default: key } } });
  return async (fn, args) => {
    const { data, error } = await admin.rpc(fn, args);
    return { data, error: error ? { message: error.message, code: error.code } : null };
  };
}

// PAY-02 proof purge: a service-role Storage client. Missing key -> undefined: the route refuses
// and nothing is deleted. The cron secret is checked in the database (Vault), not here.
function proofPurgeFromEnv(): Deps['proofPurge'] {
  const url = Deno.env.get('SUPABASE_URL')?.trim();
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')?.trim();
  if (!url || !key) return undefined;
  const admin = createAdminClient({ env: { url, secretKeys: { default: key } } });
  return {
    async remove(names) {
      const { error } = await admin.storage.from('payment-proofs').remove(names);
      if (error) throw new Error('Proof removal failed.');
    },
  };
}

// Anon read of one published course row through PostgREST: proves API + DB are up, needs no
// migration, and returns no data to the caller.
async function pingDb(): Promise<boolean> {
  const url = Deno.env.get('SUPABASE_URL')?.trim();
  const key = Deno.env.get('SUPABASE_ANON_KEY')?.trim();
  if (!url || !key) return false;
  const res = await fetch(`${url}/rest/v1/courses?select=id&limit=1`, {
    headers: { apikey: key, authorization: `Bearer ${key}` },
    signal: AbortSignal.timeout(3000),
  });
  await res.body?.cancel();
  return res.ok;
}

const app = createApp({
  ping: pingDb,
  appCheck: appCheckConfigFromEnv(),
  reportError: captureError,
  video: videoFromEnv(),
  notify: notifyFromEnv(),
  adminRpc: adminRpcFromEnv(),
  proofPurge: proofPurgeFromEnv(),
  analytics: analyticsFromEnv(),
  // deno-lint-ignore no-explicit-any
  waitUntil: (task) => (globalThis as any).EdgeRuntime?.waitUntil(task),
  // Production fails closed; only injected test deps default to wildcard CORS.
  videoAllowedOrigins: (Deno.env.get('VIDEO_ALLOWED_ORIGINS') ?? '').split(',').map((origin) => origin.trim()).filter(Boolean),
  async authenticate(req) {
    const { data: auth, error } = await verifyAuth(req, { auth: 'user' });
    if (error) return null;
    const deviceId = req.headers.get('x-device-id');
    const supabase = createContextClient({
      auth: { token: auth.token, keyName: auth.keyName },
      supabaseOptions: { global: { headers: deviceId === null ? {} : { 'x-device-id': deviceId } } },
    });
    return {
      userId: auth.jwtClaims?.sub,
      rpc: async (fn, args) => {
        const { data, error } = await supabase.rpc(fn, args);
        return { data, error: error ? { message: error.message, code: error.code } : null };
      },
    };
  },
});

export default { fetch: app.fetch };
