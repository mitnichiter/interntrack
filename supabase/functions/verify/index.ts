// Public certificate verification page.
// GET /functions/v1/verify?token=<verification_token>
// Uses only the anon key and the get_public_certificate RPC (returns minimal fields).

const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SUPABASE_ANON_KEY = Deno.env.get('SUPABASE_ANON_KEY') ?? '';

// Best-effort per-isolate rate limit (protects the public endpoint from bursts).
const hits = new Map<string, { count: number; resetAt: number }>();
function allow(ip: string): boolean {
  const now = Date.now();
  const entry = hits.get(ip);
  if (!entry || entry.resetAt < now) {
    hits.set(ip, { count: 1, resetAt: now + 60_000 });
    return true;
  }
  entry.count += 1;
  return entry.count <= 60;
}

function esc(value: unknown): string {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function fmtDate(value: unknown): string {
  if (!value) return '—';
  const d = new Date(String(value));
  if (Number.isNaN(d.getTime())) return esc(value);
  return d.toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' });
}

type Cert = {
  found: boolean;
  valid?: boolean;
  revoked?: boolean;
  revocation_reason?: string | null;
  student_name?: string;
  internship_title?: string;
  company_name?: string;
  start_date?: string;
  end_date?: string;
  issued_at?: string;
  valid_until?: string;
  token?: string;
};

function page(title: string, inner: string): Response {
  const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)}</title>
<style>
  :root { color-scheme: light dark; }
  body { font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif; margin: 0; background: #f4f6fb; color: #14203a; }
  @media (prefers-color-scheme: dark) { body { background: #0d1322; color: #e8edf7; } .card { background: #161f33 !important; } }
  main { max-width: 560px; margin: 40px auto; padding: 0 16px; }
  .card { background: #fff; border-radius: 16px; padding: 24px; box-shadow: 0 8px 28px rgba(15, 30, 70, .08); }
  h1 { font-size: 20px; margin: 0 0 4px; }
  .muted { opacity: .7; font-size: 14px; }
  .badge { display: inline-block; padding: 4px 12px; border-radius: 999px; font-weight: 600; font-size: 13px; margin-bottom: 16px; }
  .ok { background: #dcfce7; color: #166534; }
  .bad { background: #fee2e2; color: #991b1b; }
  .warn { background: #fef3c7; color: #92400e; }
  dl { display: grid; grid-template-columns: 150px 1fr; gap: 10px 12px; margin: 16px 0 0; }
  dt { opacity: .65; font-size: 14px; }
  dd { margin: 0; font-weight: 600; word-break: break-word; }
  form { display: flex; gap: 8px; margin-top: 16px; }
  input { flex: 1; padding: 10px 12px; border-radius: 10px; border: 1px solid #c3cbdc; font-size: 15px; background: transparent; color: inherit; }
  button { padding: 10px 16px; border-radius: 10px; border: 0; background: #2563eb; color: #fff; font-weight: 600; font-size: 15px; }
</style>
</head>
<body><main><div class="card">${inner}</div></main></body>
</html>`;
  return new Response(html, {
    status: 200,
    headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' },
  });
}

function tokenForm(): string {
  return `<h1>Verify a certificate</h1>
<p class="muted">Enter the verification code printed on the certificate or its QR link.</p>
<form method="get">
  <input name="token" placeholder="Verification code" autocomplete="off" required>
  <button type="submit">Verify</button>
</form>`;
}

Deno.serve(async (req) => {
  const url = new URL(req.url);
  const ip = req.headers.get('x-forwarded-for')?.split(',')[0]?.trim() ?? 'unknown';
  if (!allow(ip)) return new Response('Too many requests', { status: 429 });

  const token = (url.searchParams.get('token') ?? '').trim();
  if (!token) return page('Verify a certificate', tokenForm());
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY) {
    return page('Verify a certificate', '<h1>Verification unavailable</h1><p class="muted">The verification service is not configured.</p>');
  }

  let cert: Cert | null = null;
  try {
    const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/get_public_certificate`, {
      method: 'POST',
      headers: {
        apikey: SUPABASE_ANON_KEY,
        Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ p_token: token }),
    });
    if (res.ok) cert = (await res.json()) as Cert;
  } catch {
    cert = null;
  }

  if (!cert || !cert.found) {
    return page(
      'Certificate not found',
      `<span class="badge bad">Not found</span>
       <h1>Certificate not found</h1>
       <p class="muted">No certificate matches that code. Check the code and try again.</p>
       <div style="margin-top:16px"><a href="?">Try another code</a></div>`,
    );
  }

  const badge = cert.revoked
    ? '<span class="badge bad">Revoked</span>'
    : cert.valid
    ? '<span class="badge ok">Valid</span>'
    : '<span class="badge warn">Expired</span>';

  const revokedNote = cert.revoked
    ? `<p class="muted">Revoked${cert.revocation_reason ? `: ${esc(cert.revocation_reason)}` : '.'}</p>`
    : '';

  return page(
    'Certificate verification',
    `${badge}
     <h1>${esc(cert.internship_title)}</h1>
     <p class="muted">Certificate of completion issued by ${esc(cert.company_name)}</p>
     ${revokedNote}
     <dl>
       <dt>Student</dt><dd>${esc(cert.student_name)}</dd>
       <dt>Internship</dt><dd>${esc(cert.internship_title)}</dd>
       <dt>Company</dt><dd>${esc(cert.company_name)}</dd>
       <dt>Dates</dt><dd>${fmtDate(cert.start_date)} – ${fmtDate(cert.end_date)}</dd>
       <dt>Issued</dt><dd>${fmtDate(cert.issued_at)}</dd>
       <dt>Valid until</dt><dd>${fmtDate(cert.valid_until)}</dd>
       <dt>Verification code</dt><dd>${esc(cert.token)}</dd>
     </dl>`,
  );
});
