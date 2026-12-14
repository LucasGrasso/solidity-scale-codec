// Checks the hand-copied reference vectors in the XCM tests against `output.txt`, which CI regenerates
// from the Rust reference:
//   - each hex literal in a test that is not about rejecting input must be a vector of `output.txt`,
//     or a part of one (tests often build a vector from its fields);
//   - each vector of `output.txt` must appear whole in some test.
// Run from the repository root: `node rust-encoder/check-vectors.ts`.

import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";

const root = path.resolve(import.meta.dirname, "..");
const testDirs = ["test/Xcm", "test/Xcm/v5"];
// Tests about input that must be rejected hold hand-made bytes that the reference never produces.
const rejecting = /Revert|Malformed|Reject|Invalid|Above|Truncated|Empty/i;

const vectors = new Map<string, string>();
for (const line of readFileSync(
  path.join(root, "rust-encoder/output.txt"),
  "utf-8",
).split("\n")) {
  const [name, hex] = line.trim().split(/\s+/);
  if (name && hex) vectors.set(hex.toLowerCase(), name);
}
const all = [...vectors.keys()].join("\n");

const used = new Set<string>();
const errors: string[] = [];
for (const dir of testDirs) {
  for (const file of readdirSync(path.join(root, dir))) {
    if (!file.endsWith(".t.sol")) continue;
    const source = readFileSync(path.join(root, dir, file), "utf-8");
    for (const m of source.matchAll(/hex"([0-9a-fA-F]*)"/g)) {
      const hex = m[1].toLowerCase();
      if (vectors.has(hex)) used.add(hex);
      const fn = /function (\w+)/.exec(
        source.slice(source.lastIndexOf("function ", m.index)),
      )?.[1];
      if (!hex || !fn || rejecting.test(fn)) continue;
      if (!all.includes(hex))
        errors.push(`${dir}/${file} ${fn}: hex"${hex}" is not in output.txt`);
    }
  }
}
for (const [hex, name] of vectors)
  if (!used.has(hex)) errors.push(`output.txt ${name} is not used by any test`);

if (errors.length) {
  console.error(errors.join("\n"));
  process.exit(1);
}
console.log(
  `${used.size} of ${vectors.size} reference vectors used; all literals match.`,
);
