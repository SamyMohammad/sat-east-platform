// Brevo transactional email client. The API key is an Edge Function secret; it and the email
// bodies are never logged or put into an error message.

export type BrevoConfig = {
  apiKey: string;
  senderEmail: string;
  senderName?: string;
  /** Injectable for tests. */
  fetch?: typeof fetch;
};

export type OutgoingEmail = { to: string[]; subject: string; text: string; html: string };

export const BREVO_URL = 'https://api.brevo.com/v3/smtp/email';

export async function sendEmail(config: BrevoConfig, email: OutgoingEmail): Promise<void> {
  const doFetch = config.fetch ?? fetch;
  const res = await doFetch(BREVO_URL, {
    method: 'POST',
    headers: { 'api-key': config.apiKey, 'content-type': 'application/json', accept: 'application/json' },
    body: JSON.stringify({
      sender: { name: config.senderName ?? 'A∫E', email: config.senderEmail },
      to: email.to.map((address) => ({ email: address })),
      subject: email.subject,
      htmlContent: email.html,
      textContent: email.text,
    }),
    signal: AbortSignal.timeout(8000),
  });
  await res.body?.cancel();
  if (!res.ok) throw new Error(`Brevo send failed: ${res.status}`);
}
