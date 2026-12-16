// PostHog batch capture (NFR-18). The project token is an Edge Function secret; it and the event
// properties are never logged or put into an error message.

export type PosthogConfig = {
  /** Project token (POSTHOG_KEY). */
  apiKey: string;
  /** Ingestion host, e.g. https://eu.i.posthog.com (POSTHOG_HOST). */
  host: string;
  /** Injectable for tests. */
  fetch?: typeof fetch;
};

/** One outbox row, as public.service_due_analytics_events returns it. */
export type OutboxEvent = {
  id: number;
  uuid: string;
  event: string;
  distinct_id: string;
  properties: Record<string, unknown>;
  timestamp: string;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const EVENTS = new Set(['signup', 'purchase', 'step_complete', 'quiz_pass', 'quiz_fail', 'mock_complete']);

/** Rejects anything that is not an outbox row, so a malformed batch is never sent. */
export function parseOutbox(data: unknown): OutboxEvent[] {
  if (!Array.isArray(data)) throw new Error('Invalid analytics batch.');
  return data.map((row) => {
    const r = row as Record<string, unknown> | null;
    if (
      !r || typeof r.id !== 'number' || !Number.isSafeInteger(r.id)
      || typeof r.uuid !== 'string' || !UUID.test(r.uuid)
      || typeof r.event !== 'string' || !EVENTS.has(r.event)
      || typeof r.distinct_id !== 'string' || !UUID.test(r.distinct_id)
      || typeof r.timestamp !== 'string' || Number.isNaN(Date.parse(r.timestamp))
      || typeof r.properties !== 'object' || r.properties === null || Array.isArray(r.properties)
    ) throw new Error('Invalid analytics event.');
    return r as unknown as OutboxEvent;
  });
}

export async function sendBatch(config: PosthogConfig, events: OutboxEvent[]): Promise<void> {
  const doFetch = config.fetch ?? fetch;
  const res = await doFetch(`${config.host.replace(/\/+$/, '')}/batch/`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({
      api_key: config.apiKey,
      batch: events.map((e) => ({
        event: e.event,
        distinct_id: e.distinct_id,
        uuid: e.uuid,
        timestamp: e.timestamp,
        // The server's IP says nothing about the student, so no GeoIP lookup.
        properties: { ...e.properties, $lib: 'sat-api', $geoip_disable: true },
      })),
    }),
    signal: AbortSignal.timeout(10000),
  });
  await res.body?.cancel();
  if (!res.ok) throw new Error(`PostHog batch failed: ${res.status}`);
}
