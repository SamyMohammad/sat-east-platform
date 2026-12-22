import { createAdminClient, createContextClient, verifyAuth } from 'npm:@supabase/server@1.9.1/core';
import { appCheckConfigFromEnv } from '../_shared/app_check.ts';
import { captureError, initSentry } from '../_shared/sentry.ts';
import { createApp, type Deps } from './app.ts';
import { createObjectReader } from './storage.ts';

initSentry('notes');

/**
 * Ceiling for one object read, just above the bucket's own cap (settings.notes_max_mb, 20 MB,
 * enforced by Storage on upload). The worker has 256 MB and stamping a 20 MB file peaks near
 * 145 MB, so a larger read could not be stamped anyway. If notes_max_mb is raised, raise this too.
 */
const MAX_OBJECT_BYTES = 24 * 1024 * 1024;
const SIGNED_URL_TTL_S = 60;

// Service-role Storage read. Missing key -> every read fails closed (internal), nothing is sent.
function readObjectFromEnv(): Deps['readObject'] {
  const url = Deno.env.get('SUPABASE_URL')?.trim();
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')?.trim();
  if (!url || !key) return () => Promise.reject(new Error('Storage is unavailable.'));
  const admin = createAdminClient({ env: { url, secretKeys: { default: key } } });
  return createObjectReader({
    maxBytes: MAX_OBJECT_BYTES,
    async signedUrl(path) {
      const { data, error } = await admin.storage.from('notes').createSignedUrl(path, SIGNED_URL_TTL_S);
      if (error) {
        const e = error as { status?: number; statusCode?: string | number; message?: string };
        if (e.status === 404 || String(e.statusCode) === '404' || /not.?found/i.test(e.message ?? '')) return null;
        // Fixed text: Storage's own message is not forwarded.
        throw new Error('Storage signing failed.');
      }
      return data.signedUrl;
    },
  });
}

const app = createApp({
  appCheck: appCheckConfigFromEnv(),
  reportError: captureError,
  readObject: readObjectFromEnv(),
  // Production fails closed; only injected test deps default to wildcard CORS. Same origins as `api`.
  allowedOrigins: (Deno.env.get('VIDEO_ALLOWED_ORIGINS') ?? '').split(',').map((origin) => origin.trim()).filter(Boolean),
  async authenticate(req) {
    const { data: auth, error } = await verifyAuth(req, { auth: 'user' });
    if (error) return null;
    // Forwarded as sent, like `api`: the RPC's device check (private.device_allowed) reads it.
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
