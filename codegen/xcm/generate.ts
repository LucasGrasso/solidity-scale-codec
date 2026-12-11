// Generates the XCM v5 codecs in `src/Xcm/v5` from pinned runtime metadata, the way PAPI generates
// descriptors, but emitting Solidity. The generator itself is in `codegen/scale`; this directory
// only holds the inputs:
//
//   metadata.scale ─┐
//   limits.json ────┼─> type models (IR) ─> Solidity: `X.sol` + `XCodec.sol` per type, `Constants.sol`
//   rules.json ─────┤
//   config.json ────┘
//
// - The metadata gives the layout: fields, variants and their indices, compact, options, lists,
//   and the name of the limit of each bounded field (`BoundedVec<u8, MaxPalletNameLen>`).
// - `limits.json` gives the values of those limits. `rust-encoder` prints it from `staging-xcm`.
// - `rules.json` holds the decoding rules that metadata cannot express, each citing its source.
// - `config.json` only holds naming and docs: names for unnamed fields, Solidity types, docs.
// - `extras/<Type>.sol` holds handwritten convenience functions, appended to the generated `<Type>.sol`.
//
// Usage: node codegen/xcm/generate.ts
import path from "path";
import { fileURLToPath } from "url";
import { Generator, Project } from "../scale/index.ts";

const entry = fileURLToPath(import.meta.url);
const root = path.resolve(path.dirname(entry), "../..");
await new Generator(Project.load(entry, root)).run();
