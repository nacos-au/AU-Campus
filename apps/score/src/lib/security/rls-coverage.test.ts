import { test } from "node:test";
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";

/**
 * Every app talks to Supabase with the public anon key, so a public table
 * without row level security is readable and writable by anyone. Fail the
 * build when any SQL in supabase/ creates a table without enabling RLS.
 */
const SUPABASE_DIR = path.resolve(process.cwd(), "../../supabase");

function sqlFiles(dir: string): string[] {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) return sqlFiles(full);
    return entry.name.endsWith(".sql") ? [full] : [];
  });
}

test("every table created in supabase/ has row level security enabled", () => {
  const created = new Map<string, string>();
  const secured = new Set<string>();

  for (const file of sqlFiles(SUPABASE_DIR)) {
    const sql = readFileSync(file, "utf8");
    for (const m of sql.matchAll(/create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?"?(\w+)"?/gi)) {
      const table = m[1].toLowerCase();
      if (!created.has(table)) created.set(table, path.relative(SUPABASE_DIR, file));
    }
    for (const m of sql.matchAll(
      /alter\s+table\s+(?:if\s+exists\s+)?(?:only\s+)?(?:public\.)?"?(\w+)"?\s+enable\s+row\s+level\s+security/gi
    )) {
      secured.add(m[1].toLowerCase());
    }
  }

  assert.ok(created.size > 0, `no CREATE TABLE statements found under ${SUPABASE_DIR}`);
  const open = [...created.entries()]
    .filter(([table]) => !secured.has(table))
    .map(([table, file]) => `${table} (${file})`);
  assert.deepEqual(open, [], `Tables without RLS — add ENABLE ROW LEVEL SECURITY + policies:\n${open.join("\n")}`);
});
