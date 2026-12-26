import { existsSync } from 'node:fs';

if (existsSync('.env.local')) {
  process.loadEnvFile('.env.local');
}

const MANAGEMENT_BASE = 'https://api.supabase.com/v1';

export function projectRef() {
  const ref = process.env.SUPABASE_PROJECT_REF;
  if (!ref) {
    throw new Error('SUPABASE_PROJECT_REF is not set. Add it to .env.local or the environment.');
  }
  return ref;
}

export function managementToken() {
  const token = process.env.SUPABASE_ACCESS_TOKEN || process.env.SUPABASE_API_KEY;
  if (!token) {
    throw new Error('Set SUPABASE_ACCESS_TOKEN (a Supabase personal access token) to manage this project.');
  }
  return token;
}

export async function management(path, { method = 'GET', body } = {}) {
  const response = await fetch(`${MANAGEMENT_BASE}${path}`, {
    method,
    headers: {
      Authorization: `Bearer ${managementToken()}`,
      'Content-Type': 'application/json',
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  let payload;
  try {
    payload = text ? JSON.parse(text) : null;
  } catch {
    payload = text;
  }
  if (!response.ok) {
    const message = typeof payload === 'object' && payload ? payload.message || JSON.stringify(payload) : String(payload);
    throw new Error(`Supabase Management API ${method} ${path} failed (${response.status}): ${message}`);
  }
  return payload;
}

export async function sql(query) {
  const ref = projectRef();
  return management(`/projects/${ref}/database/query`, { method: 'POST', body: { query } });
}

export async function loadSupabaseEnv() {
  let url = process.env.SUPABASE_URL;
  let anonKey = process.env.SUPABASE_ANON_KEY;
  let serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

  if (!url || !anonKey || !serviceRoleKey) {
    const ref = projectRef();
    const keys = await management(`/projects/${ref}/api-keys?reveal=true`);
    const anon = keys.find((key) => key.name === 'anon' || key.type === 'publishable');
    const service = keys.find((key) => key.name === 'service_role' || key.type === 'secret');
    if (!anon || !service) {
      throw new Error('Could not resolve Supabase API keys from the Management API.');
    }
    url ||= `https://${ref}.supabase.co`;
    anonKey ||= anon.api_key;
    serviceRoleKey ||= service.api_key;
  }

  return { url: url.replace(/\/$/, ''), anonKey, serviceRoleKey };
}
