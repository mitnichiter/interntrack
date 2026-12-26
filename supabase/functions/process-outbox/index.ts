// Processes pending email notifications from public.outbox_events.
// Call on a schedule (Supabase Cron / external scheduler) with
// Authorization: Bearer <SUPABASE_SERVICE_ROLE_KEY>.
// Secrets: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, RESEND_API_KEY, EMAIL_FROM.

const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const RESEND_API_KEY = Deno.env.get('RESEND_API_KEY') ?? '';
const EMAIL_FROM = Deno.env.get('EMAIL_FROM') ?? 'InternTrack <notifications@example.com>';

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

type OutboxEvent = {
  id: number;
  event_type: string;
  payload: { to?: string; subject?: string; body?: string };
  attempts: number;
};

async function restFetch(path: string, init: RequestInit = {}): Promise<Response> {
  return fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    ...init,
    headers: {
      apikey: SERVICE_KEY,
      Authorization: `Bearer ${SERVICE_KEY}`,
      'Content-Type': 'application/json',
      ...(init.headers ?? {}),
    },
  });
}

Deno.serve(async (req) => {
  if (!SUPABASE_URL || !SERVICE_KEY) return json(500, { error: 'server_not_configured' });
  const auth = req.headers.get('Authorization') ?? '';
  if (auth !== `Bearer ${SERVICE_KEY}`) return json(401, { error: 'unauthorized' });

  const listRes = await restFetch(
    'outbox_events?status=eq.pending&event_type=eq.email&order=created_at.asc&limit=20&select=id,event_type,payload,attempts',
  );
  if (!listRes.ok) return json(500, { error: 'outbox_read_failed', detail: await listRes.text() });
  const events = (await listRes.json()) as OutboxEvent[];

  let sent = 0;
  let failed = 0;

  for (const event of events) {
    const to = event.payload?.to;
    const subject = event.payload?.subject ?? 'InternTrack update';
    const text = event.payload?.body ?? '';
    if (!to) {
      await restFetch(`outbox_events?id=eq.${event.id}`, {
        method: 'PATCH',
        body: JSON.stringify({ status: 'failed', last_error: 'missing recipient', attempts: event.attempts + 1 }),
      });
      failed += 1;
      continue;
    }

    if (!RESEND_API_KEY) {
      // Email is not configured; leave the event pending for a later run.
      continue;
    }

    try {
      const res = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${RESEND_API_KEY}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          from: EMAIL_FROM,
          to: [to],
          subject,
          text,
          html: `<p>${escapeHtml(text).replace(/\n/g, '<br>')}</p>`,
        }),
      });
      if (!res.ok) throw new Error(`${res.status} ${await res.text()}`);
      await restFetch(`outbox_events?id=eq.${event.id}`, {
        method: 'PATCH',
        body: JSON.stringify({ status: 'sent', attempts: event.attempts + 1, processed_at: new Date().toISOString() }),
      });
      sent += 1;
    } catch (error) {
      failed += 1;
      await restFetch(`outbox_events?id=eq.${event.id}`, {
        method: 'PATCH',
        body: JSON.stringify({
          status: event.attempts + 1 >= 5 ? 'failed' : 'pending',
          attempts: event.attempts + 1,
          last_error: String(error).slice(0, 500),
        }),
      });
    }
  }

  return json(200, { processed: events.length, sent, failed, email_configured: Boolean(RESEND_API_KEY) });
});
