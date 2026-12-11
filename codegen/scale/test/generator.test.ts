// Unit tests of the generator, independent of the XCM project's rules.
// Run with: node --test codegen/scale/test
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { Generator, Project } from "../index.ts";
import { SolidityWriter } from "../output/writer.ts";

const root = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  "../../..",
);
const metadata = path.join(
  root,
  "codegen/xcm/metadata/asset-hub-polkadot.scale",
);

/** A throwaway project directory with the given config and rules, on the XCM metadata. */
function project(
  types: Record<string, unknown>,
  rules: unknown[] = [],
): Project {
  const dir = mkdtempSync(path.join(tmpdir(), "scale-codegen-"));
  const json = (file: string, value: unknown) =>
    writeFileSync(path.join(dir, file), JSON.stringify(value));
  json("config.json", {
    metadata,
    limitsSource: "test",
    constants: {},
    userTypes: {},
    types,
  });
  json("rules.json", { limitErrors: {}, rules });
  json("limits.json", {});
  return Project.load(path.join(dir, "generate.ts"), root);
}

const weight = {
  "sp_weights::weight_v2::Weight": {
    name: "Weight",
    dir: "out",
    generate: true,
  },
};

test("generates a struct from metadata alone", () => {
  const files = new Generator(project(weight)).generate();
  assert.deepEqual(
    [...files.keys()],
    ["out/Weight.sol", "out/WeightCodec.sol"],
  );
  const codec = files.get("out/WeightCodec.sol")!;
  assert.match(codec, /library WeightCodec/);
  assert.match(codec, /Compact\.encodedSizeAtBounded\(data, cursor, 8\)/);
  // No nesting rule: no depth limit, so no `depthAt`.
  assert.doesNotMatch(codec, /depthAt/);
});

test("fails on a config entry that applies to nothing", () => {
  const p = project({
    ...weight,
    "no::such::Type": { name: "Nope", dir: "out" },
  });
  assert.throws(
    () => new Generator(p).generate(),
    /config\.json: types\.no::such::Type/,
  );
});

test("fails on a rule for a field that does not exist", () => {
  const p = project(weight, [
    {
      type: "sp_weights::weight_v2::Weight",
      field: "nope",
      rule: "range",
      max: 1,
      source: "test",
    },
  ]);
  assert.throws(
    () => new Generator(p).generate(),
    /rules\.json: the range rule/,
  );
});

test("fails on a referenced type that is not mapped", () => {
  const p = project({
    "staging_xcm::v5::junction::Junction": {
      name: "Junction",
      dir: "out",
      generate: true,
    },
  });
  assert.throws(() => new Generator(p).generate(), /unmapped type/);
});

test("reproduces the committed XCM codecs", async () => {
  const xcm = Project.load(path.join(root, "codegen/xcm/generate.ts"), root);
  const files = new Generator(xcm).generate();
  assert.ok(files.size > 40, `only ${files.size} files`);
  const writer = new SolidityWriter(root);
  for (const [file, source] of files) {
    const committed = readFileSync(path.join(root, file), "utf-8");
    assert.equal(await writer.format(file, source), committed, file);
  }
});
