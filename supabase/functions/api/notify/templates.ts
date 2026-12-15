// Payment email copy (spec D7). Pure functions: English, LTR, every interpolated value escaped.
// Only name, course, amount, method and the reviewer's reason appear (no tokens, no proof data).

export type PaymentEvent = 'requested' | 'approved' | 'rejected';

export type EmailFacts = {
  studentName: string | null;
  courseTitle: string;
  amountMinor: number;
  currency: string;
  method: string | null;
  rejectReason: string | null;
  decidedAt: string | null;
};

export type EmailContent = { subject: string; text: string; html: string };

export function escapeHtml(value: string): string {
  return value.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}

export function formatAmount(amountMinor: number, currency: string): string {
  return `${(amountMinor / 100).toFixed(2)} ${currency}`;
}

const METHODS: Record<string, string> = { instapay: 'InstaPay', wallet: 'Mobile wallet' };

// Strip line breaks so a value can never inject extra header-like lines into a subject.
const oneLine = (value: string) => value.replace(/[\r\n]+/g, ' ').trim();
const MAX_NAME = 80;
// Names and titles are user-controlled text: strip, then cap the length with an ellipsis.
export function cap(value: string): string {
  const text = oneLine(value);
  return text.length > MAX_NAME ? `${text.slice(0, MAX_NAME - 1)}…` : text;
}

export function buildEmail(event: PaymentEvent, facts: EmailFacts): EmailContent {
  const name = cap(facts.studentName ?? '') || 'A student';
  const course = cap(facts.courseTitle);
  const amount = formatAmount(facts.amountMinor, oneLine(facts.currency));
  const method = facts.method ? (METHODS[facts.method] ?? oneLine(facts.method)) : null;

  let subject: string;
  let lines: string[];
  if (event === 'requested') {
    subject = `New payment request: ${course}`;
    lines = [
      `${name} submitted a payment proof for "${course}".`,
      `Amount: ${amount}`,
      ...(method ? [`Method: ${method}`] : []),
      'Open the Sales area in the dashboard to review the request.',
    ];
  } else if (event === 'approved') {
    subject = `Payment received: ${course}`;
    lines = [
      `Hi ${name}, your payment was approved and your access to "${course}" is active.`,
      `Receipt: ${amount}${method ? ` via ${method}` : ''}`,
      ...(facts.decidedAt ? [`Approved on: ${facts.decidedAt.slice(0, 10)}`] : []),
      'Thank you, and good luck with your preparation.',
    ];
  } else {
    subject = `Payment not approved: ${course}`;
    lines = [
      `Hi ${name}, we could not approve your payment for "${course}".`,
      `Reason: ${oneLine(facts.rejectReason ?? '') || 'No reason was given.'}`,
      'You can submit a new payment proof from the course page.',
    ];
  }
  const text = lines.join('\n');
  const html = `<div dir="ltr" style="font-family:Arial,sans-serif;line-height:1.5">${
    lines.map((line) => `<p>${escapeHtml(line)}</p>`).join('')
  }</div>`;
  return { subject, text, html };
}
