// The tests that the generator emits for every codec (`emitters/tests.ts`): that they cover every
// generated type, follow its variants, and use the configured fixtures.
// Run with: node --test codegen/scale/test
import assert from "node:assert/strict";
import { test } from "node:test";
import { generate, type Inputs } from "./xcm-project.ts";

const VARIANTS = "test/Xcm/VariantRejection.t.sol";
const PROPERTIES = "test/Xcm/Properties.t.sol";
const NETWORK_ID = "staging_xcm::v5::junction::NetworkId";
const HINT = "staging_xcm::v5::Hint";

type Types = Record<string, { name: string; testSeeds?: string[] }>;
const types = (inputs: Inputs) => inputs.config.types as Types;

const all = (source: string, pattern: RegExp) =>
  [...source.matchAll(new RegExp(pattern, "g"))].map((m) => m[1]);

const baseline = generate();

test("every generated codec gets the properties; every enum, the variant rejection", () => {
  const codecs = [...baseline.files.keys()]
    .filter((f) => f.endsWith("Codec.sol"))
    .map((f) => f.slice(f.lastIndexOf("/") + 1, -"Codec.sol".length))
    .sort();
  assert.equal(codecs.length, 26);
  const properties = baseline(PROPERTIES);
  assert.deepEqual(
    all(properties, /function testFuzz_(\w+)_AnyBytes/).sort(),
    codecs,
  );
  assert.match(
    properties,
    new RegExp(`\\[${codecs.length}\\] memory sizes`),
    "the empty-input test covers every codec",
  );
  // Structs have no variant byte; the others (enums and `Junctions`) do.
  const structs = ["Asset", "AssetId", "Assets", "Location", "PalletInfo"]
    .concat(["QueryResponseInfo", "Weight", "Xcm"])
    .sort();
  assert.deepEqual(
    all(baseline(VARIANTS), /function test(\w+)RejectsEveryOther/).sort(),
    codecs.filter((c) => !structs.includes(c)),
  );
});

test("variant rejection follows the indices: reserved ones and counts are rejected", () => {
  const source = baseline(VARIANTS);
  assert.match(
    source,
    /b <= 3 \|\| \(b >= 7 && b <= 10\),\s*NetworkIdCodec\.InvalidNetworkIdVariant\.selector/,
  );
  assert.match(
    source,
    /b <= 8,\s*JunctionsCodec\.InvalidJunctionsCount\.selector/,
  );
  assert.match(
    source,
    /b <= 51,\s*InstructionCodec\.InvalidInstructionVariant\.selector/,
  );
});

test("mutated-reference tests exist exactly for the types with seeds", () => {
  const properties = baseline(PROPERTIES);
  const seeded = Object.values(types(baseline.inputs))
    .filter((t) => t.testSeeds?.length)
    .map((t) => t.name)
    .sort();
  assert.ok(seeded.includes("Xcm") && seeded.includes("Instruction"));
  assert.deepEqual(
    all(properties, /function testFuzz_(\w+)_MutatedReference/).sort(),
    seeded,
  );
  // A type with several seed lists gets all of them.
  assert.match(
    properties,
    /xcmSeeds = vm\.parseJsonBytesArray\(json, "\.programs\.encoded"\)/,
  );
  assert.match(
    properties,
    /_append\(\s*xcmSeeds,\s*vm\.parseJsonBytesArray\(json, "\.depth\.encoded"\)/,
  );

  const without = generate((inputs) => {
    delete types(inputs)[HINT].testSeeds;
  })(PROPERTIES);
  assert.doesNotMatch(without, /testFuzz_Hint_MutatedReference|hintSeeds/);
  assert.match(without, /testFuzz_Hint_AnyBytes/);
});

test("a seed path that is not a list in the fixtures is an error", () => {
  assert.throws(
    () =>
      generate((inputs) => {
        types(inputs)[NETWORK_ID].testSeeds = [".noSuchList.encoded"];
      }),
    /NetworkId: testSeeds path \.noSuchList\.encoded is not a non-empty list/,
  );
  assert.throws(
    () =>
      generate((inputs) => {
        delete (inputs.config.tests as { fixtures?: string }).fixtures;
      }),
    /have testSeeds, but tests\.fixtures is not set/,
  );
});

test("no tests section, no tests", () => {
  const files = generate((inputs) => {
    delete inputs.config.tests;
  }).files;
  assert.ok(![...files.keys()].some((f) => f.startsWith("test/")));
});
