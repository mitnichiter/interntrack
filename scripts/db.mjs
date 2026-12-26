#!/usr/bin/env node
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { sql } from './lib/supabase.mjs';

const MIGRATIONS_DIR = 'supabase/migrations';
const TESTS_DIR = 'supabase/tests';

function quote(value) {
  return `'${String(value).replaceAll("'", "''")}'`;
}

async function ensureMigrationTable() {
  await sql(`
    create schema if not exists private;
    create table if not exists private.applied_migrations (
      version text primary key,
      name text not null,
      applied_at timestamptz not null default now()
    );
  `);
}

async function applyMigrations() {
  await ensureMigrationTable();
  const appliedRows = await sql('select version from private.applied_migrations order by version');
  const applied = new Set(appliedRows.map((row) => row.version));
  const files = readdirSync(MIGRATIONS_DIR).filter((file) => file.endsWith('.sql')).sort();

  let count = 0;
  for (const file of files) {
    const version = file.replace(/\.sql$/, '');
    if (applied.has(version)) {
      console.log(`skip    ${file}`);
      continue;
    }
    const content = readFileSync(join(MIGRATIONS_DIR, file), 'utf8');
    const versionLiteral = quote(version);
    const nameLiteral = quote(file);
    await sql(`
begin;
${content}
;
insert into private.applied_migrations (version, name) values (${versionLiteral}, ${nameLiteral});
commit;
`);
    console.log(`applied ${file}`);
    count += 1;
  }
  console.log(`migrations applied: ${count}`);
}

async function runSqlFile(file) {
  const content = readFileSync(file, 'utf8');
  const rows = await sql(content);
  if (Array.isArray(rows) && rows.length > 0) {
    for (const row of rows) {
      console.log(JSON.stringify(row));
    }
  }
  return rows;
}

async function runTests() {
  const files = readdirSync(TESTS_DIR).filter((file) => file.endsWith('.sql')).sort();
  if (files.length === 0) {
    throw new Error('No SQL tests found in supabase/tests.');
  }
  let failed = 0;
  for (const file of files) {
    const path = join(TESTS_DIR, file);
    try {
      const rows = await runSqlFile(path);
      const last = Array.isArray(rows) && rows.length > 0 ? rows[rows.length - 1] : null;
      if (last && typeof last === 'object' && last.suite) {
        console.log(`PASS ${file} (${last.passed} assertions)`);
      } else {
        console.log(`PASS ${file}`);
      }
    } catch (error) {
      failed += 1;
      console.error(`FAIL ${file}: ${error.message}`);
    }
  }
  console.log(`SQL test files: ${files.length - failed} passed, ${failed} failed`);
  if (failed > 0) process.exitCode = 1;
}

const [command, argument] = process.argv.slice(2);
try {
  if (command === 'apply') {
    await applyMigrations();
  } else if (command === 'sql' && argument) {
    await runSqlFile(argument);
  } else if (command === 'test') {
    await runTests();
  } else {
    console.error('Usage: node scripts/db.mjs apply | test | sql <file>');
    process.exitCode = 2;
  }
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
