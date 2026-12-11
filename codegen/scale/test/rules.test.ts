// How each kind of rule in `rules.json` turns into Solidity. Each test generates the XCM project with
// one rule changed and checks what changes in the output, so that a rule that stops being applied in
// one of its places (sizing, decoding, encoding, the `as*` helpers or the constructors) fails here.
// Run with: node --test codegen/scale/test
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { Generator, Project } from "../index.ts";
import type { Rule, RulesFile } from "../inputs/rules.ts";

const root = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  "../../..",
);
const xcmDir = path.join(root, "codegen/xcm");
const read = (file: string) =>
  JSON.parse(readFileSync(path.join(xcmDir, file), "utf-8"));

type Inputs = {
  config: { metadata: string; [key: string]: unknown };
  rules: RulesFile;
  limits: Record<string, number>;
};

/** Generates the XCM project after `edit` changes its inputs, in a throwaway directory. */
function generate(edit: (inputs: Inputs) => void = () => {}) {
  const inputs: Inputs = {
    config: read("config.json"),
    rules: read("rules.json"),
    limits: read("limits.json"),
  };
  inputs.config.metadata = path.resolve(xcmDir, inputs.config.metadata);
  edit(inputs);
  const dir = mkdtempSync(path.join(tmpdir(), "scale-rules-"));
  symlinkSync(path.join(xcmDir, "extras"), path.join(dir, "extras"));
  const json = (file: string, value: unknown) =>
    writeFileSync(path.join(dir, file), JSON.stringify(value));
  json("config.json", inputs.config);
  json("rules.json", inputs.rules);
  json("limits.json", inputs.limits);
  const files = new Generator(
    Project.load(path.join(dir, "generate.ts"), root),
  ).generate();
  return (file: string) => {
    const source = files.get(file);
    assert.ok(source !== undefined, `${file} was not generated`);
    return source;
  };
}

const count = (source: string, pattern: RegExp) =>
  [...source.matchAll(new RegExp(pattern, "g"))].length;

/** The body of the function `name` in `source`, up to the next function. */
function fn(source: string, name: string): string {
  const start = source.indexOf(`function ${name}(`);
  assert.ok(start >= 0, `no function ${name}`);
  const next = source.indexOf("\n    function ", start + 1);
  return source.slice(start, next < 0 ? undefined : next);
}

const isRule = (type: string, rule: string) => (r: Rule) =>
  r.type === type && r.rule === rule;
const ASSETS = "staging_xcm::v5::asset::Assets";
const JUNCTION = "staging_xcm::v5::junction::Junction";
const FUNGIBILITY = "staging_xcm::v5::asset::Fungibility";

const baseline = generate();

test("ordered: checked when sizing, decoding and encoding", () => {
  const codec = baseline("src/Xcm/v5/Assets/AssetsCodec.sol");
  for (const f of ["encode", "encodedSizeAt", "decodeAt"])
    assert.match(
      fn(codec, f),
      /AssetOrdering\.canFollow\([^;]*\)\)?\s*revert AssetsNotSortedAndDeduplicated\(i\)/,
      f,
    );
  assert.match(codec, /error AssetsNotSortedAndDeduplicated\(uint256 index\);/);
  assert.match(
    codec,
    /import \{AssetOrdering\} from "\.\/AssetOrdering\.sol";/,
  );

  const without = generate(({ rules }) => {
    rules.rules = rules.rules.filter((r) => !isRule(ASSETS, "ordered")(r));
  })("src/Xcm/v5/Assets/AssetsCodec.sol");
  assert.doesNotMatch(without, /AssetOrdering|AssetsNotSortedAndDeduplicated/);
  // Without an order to check, sizing skips the items instead of decoding them.
  assert.doesNotMatch(fn(without, "encodedSizeAt"), /AssetCodec\.decodeAt/);
});

test("maxLength: the limit's constant, in every direction", () => {
  const generated = generate(({ rules }) => {
    rules.rules.find(isRule(ASSETS, "maxLength"))!.limit =
      "MaxAssetTransferFilters";
  });
  const codec = generated("src/Xcm/v5/Assets/AssetsCodec.sol");
  for (const f of ["encode", "encodedSizeAt", "decodeAt"]) {
    assert.match(fn(codec, f), /> MAX_ASSET_TRANSFER_FILTERS\)/, f);
    assert.doesNotMatch(fn(codec, f), /MAX_ITEMS_IN_ASSETS/, f);
  }
  assert.match(
    codec,
    /import \{MAX_ASSET_TRANSFER_FILTERS\} from "\.\.\/Constants\.sol";/,
  );
  // A limit without an entry in `limitErrors` raises the payload error.
  assert.match(fn(codec, "decodeAt"), /revert InvalidAssetsPayload\(\);/);
});

test("maxLength: a limit's own error, with the length", () => {
  const codec = generate(({ rules }) => {
    rules.limitErrors.MAX_ITEMS_IN_ASSETS = "TooManyAssets(uint256 count)";
  })("src/Xcm/v5/Assets/AssetsCodec.sol");
  assert.match(codec, /error TooManyAssets\(uint256 count\);/);
  assert.match(fn(codec, "decodeAt"), /revert TooManyAssets\(length\);/);
  assert.match(
    fn(codec, "encode"),
    /revert TooManyAssets\(assets\.items\.length\);/,
  );
});

/** A range rule on the length of a `GeneralKey`, which has none in the XCM project. */
const keyRange = (min?: number, max?: number): Rule => ({
  type: JUNCTION,
  variant: "GeneralKey",
  field: "length",
  rule: "range",
  min,
  max,
  source: "test",
});

test("range: checked when sizing, in the as* helper and in the constructor", () => {
  const generated = generate(({ rules }) => {
    rules.rules.push(keyRange(3, 17));
  });
  const codec = generated("src/Xcm/v5/Junction/JunctionCodec.sol");
  const type = generated("src/Xcm/v5/Junction/Junction.sol");
  const check =
    /< 3 \|\| \w+(\.length)? > 17\) revert InvalidJunctionPayload\(\);/;
  assert.match(fn(codec, "encodedSizeAt"), check);
  assert.match(fn(codec, "asGeneralKey"), check);
  assert.match(fn(type, "generalKey"), check);

  // Without the rule, any length goes through.
  const codecBase = baseline("src/Xcm/v5/Junction/JunctionCodec.sol");
  const typeBase = baseline("src/Xcm/v5/Junction/Junction.sol");
  assert.doesNotMatch(fn(codecBase, "asGeneralKey"), /params\.length [<>]/);
  assert.doesNotMatch(fn(typeBase, "generalKey"), /revert/);
});

test("nonZero: its error, when sizing, in the as* helper and in the constructor", () => {
  const codec = baseline("src/Xcm/v5/Fungibility/FungibilityCodec.sol");
  const type = baseline("src/Xcm/v5/Fungibility/Fungibility.sol");
  assert.match(codec, /error ZeroFungibleAmount\(\);/);
  assert.match(fn(codec, "encodedSizeAt"), /revert ZeroFungibleAmount\(\);/);
  assert.match(fn(codec, "asFungible"), /revert ZeroFungibleAmount\(\);/);
  assert.match(fn(type, "fungible"), /revert ZeroFungibleAmount\(\);/);

  const without = generate(({ rules }) => {
    rules.rules = rules.rules.filter((r) => !isRule(FUNGIBILITY, "nonZero")(r));
  });
  assert.doesNotMatch(
    without("src/Xcm/v5/Fungibility/FungibilityCodec.sol") +
      without("src/Xcm/v5/Fungibility/Fungibility.sol"),
    /ZeroFungibleAmount/,
  );
});

test("nesting: the depth and count limits come from the rule", () => {
  const codec = baseline("src/Xcm/v5/Instruction/InstructionCodec.sol");
  assert.match(codec, /MAX_XCM_DECODE_DEPTH/);
  assert.match(codec, /revert XcmNestingTooDeep\(\);/);
  assert.match(codec, /MAX_INSTRUCTIONS_TO_DECODE/);

  const generated = generate(({ rules }) => {
    const r = rules.rules.find((r) => r.rule === "nesting")!;
    r.depthError = "TooDeep()";
  });
  const changed = generated("src/Xcm/v5/Instruction/InstructionCodec.sol");
  assert.match(changed, /error TooDeep\(\);/);
  assert.match(changed, /revert TooDeep\(\);/);
  assert.doesNotMatch(changed, /XcmNestingTooDeep/);
});

test("boxed: adds a decoding level to every value that holds the type", () => {
  const location = "src/Xcm/v5/Location/LocationCodec.sol";
  const assets = "src/Xcm/v5/Assets/AssetsCodec.sol";
  // The bound in the docs of `depthAt`, which come right before it.
  const atMost = (source: string) =>
    Number(
      /At most (\d+)\.(?:(?!function )[\s\S])*function depthAt\(/.exec(
        source,
      )?.[1],
    );
  assert.equal(atMost(baseline(location)), 1);
  assert.equal(atMost(baseline(assets)), 2);
  const unboxed = generate(({ rules }) => {
    rules.rules = rules.rules.filter((r) => r.rule !== "boxed");
  });
  // `Junctions` was the only level of a `Location`: without it there is nothing to count.
  assert.doesNotMatch(unboxed(location), /function depthAt/);
  assert.equal(atMost(unboxed(assets)), 1);
});

test("encodeArray writes long lists once only if a list can be long", () => {
  const hint = "src/Xcm/v5/Hint/HintCodec.sol";
  const singleBuffer = /Sizes the result first/;
  // `HintNumVariants` is 1: the single-buffer path could never run.
  assert.doesNotMatch(fn(baseline(hint), "encodeArray"), singleBuffer);
  const long = generate(({ limits }) => {
    limits.HintNumVariants = 32;
  });
  assert.match(fn(long(hint), "encodeArray"), singleBuffer);
  // Instructions are in unbounded lists.
  assert.match(
    fn(baseline("src/Xcm/v5/Instruction/InstructionCodec.sol"), "encodeArray"),
    singleBuffer,
  );
});

test("rejects a rule of an unknown kind, or without its keys", () => {
  assert.throws(
    () =>
      generate(({ rules }) => {
        rules.rules.push({ type: ASSETS, rule: "nope", source: "t" } as never);
      }),
    /unknown rule "nope"/,
  );
  assert.throws(
    () =>
      generate(({ rules }) => {
        delete rules.rules.find(isRule(ASSETS, "ordered"))!.hook;
      }),
    /the ordered rule on staging_xcm::v5::asset::Assets needs "hook"/,
  );
  assert.throws(
    () =>
      generate(({ rules }) => {
        rules.rules.push(keyRange());
      }),
    /needs "min" or "max"/,
  );
});

test("rejects a rule or limit error that applies to nothing", () => {
  assert.throws(
    () =>
      generate(({ rules }) => {
        rules.rules.push({
          type: ASSETS,
          field: "0",
          variant: "Nope",
          rule: "nonZero",
          error: "Zero()",
          source: "t",
        });
      }),
    /apply to nothing/,
  );
  assert.throws(
    () =>
      generate(({ rules }) => {
        rules.limitErrors.NoSuchLimit = "Nope()";
      }),
    /limitErrors\.NoSuchLimit/,
  );
});
