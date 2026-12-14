# SCALE codec generator

Generates Solidity SCALE codecs for runtime types from runtime metadata, the way PAPI generates descriptors. It knows nothing about XCM: a **project** directory supplies the inputs, and `codegen/xcm` is the first project.

```bash
npm run codegen-xcm     # runs codegen/xcm/generate.ts
npm run test:codegen    # unit tests of this generator
```

## Pipeline

```
Project ──> ModelBuilder ──> Model (IR) ──> TypeEmitter per type ──> SolidityWriter
(inputs/)   (model/)                         (emitters/, codegen/)    (output/)
```

`Generator` (`generator.ts`) runs these steps in order:

1. Load the project.
2. Build the models.
3. Check that generated names do not collide.
4. Emit every file in memory.
5. Fail on any rule or config entry that applied to nothing.
6. Format and write.

Nothing is written until every check has passed.

## Layout

| Directory   | Class or module       | Responsibility                                                                                                               |
| ----------- | --------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `inputs/`   | `Project`             | One project directory: loads `config.json`, `rules.json`, `limits.json`, the metadata and `extras/`. Reports unused entries. |
|             | `RuntimeMetadata`     | The metadata's type registry: lookup by id and by Rust path.                                                                 |
|             | `RuleBook`            | The rules: validates them on load, looks them up by type or field, and records which were applied.                           |
|             | `LimitTable`          | Limit values, each tied to its Solidity constant and its error.                                                              |
|             | `UsageTracker`        | Records which entries were used, for the unused-entry check.                                                                 |
|             | `config.ts`           | The types of `config.json`.                                                                                                  |
| `model/`    | `types.ts`            | The IR: `Model`, `Field`, `Variant`, and `Kind`, which says how each value is represented.                                   |
|             | `ModelBuilder`        | Turns metadata types into models. It applies config (names, docs) and rules (bounds, ranges, ordering, nesting).             |
|             | `DepthAnalysis`       | How many decoding levels a value can add, as parity-scale-codec counts them.                                                 |
| `solidity/` | `Imports`, `ErrorSet` | The imports and error declarations of a generated file.                                                                      |
|             | `names.ts`, `libs.ts` | Naming conventions, and the `src/Scale` libraries that generated code calls.                                                 |
|             | `declarations.ts`     | Struct and field declarations.                                                                                               |
| `codegen/`  | `FieldEncoder`        | Code for one field on the encoding side: checks and the encoding expression.                                                 |
|             | `FieldReader`         | Code for one field on the decoding side: skip it (size and validate) or decode it.                                           |
|             | `DepthCodegen`        | `depthAt` functions, and the depth guard in a nesting item.                                                                  |
|             | `CodecContext`        | Everything field code needs to know about the codec it is written into.                                                      |
| `emitters/` | `TypeEmitter`         | Abstract base: the type and codec files for one model. One subclass per representation, chosen in `emitters/index.ts`.       |
|             | `StructEmitter`       | Composites, as Solidity structs.                                                                                             |
|             | `PlainEnumEmitter`    | Enums without data, as Solidity enums.                                                                                       |
|             | `PayloadEnumEmitter`  | Enums with data, as `{variant, bytes payload}`: a constructor and an `as<Variant>` helper per variant.                       |
|             | `CountedEmitter`      | Enums whose variant `k` holds `[T; k]`, as `{count, items}`.                                                                 |
|             | `NestingCodegen`      | Functions for a `nesting` rule: a container (`Xcm`) holding items (`Instruction`) that can hold the container again.         |
|             | `ConstantsEmitter`    | The constants files.                                                                                                         |
|             | `TestsEmitter`        | The tests every codec must pass, for the project's `tests` section: see [Generated tests](#generated-tests).                 |
| `output/`   | `SolidityWriter`      | Formats the output with prettier and writes it.                                                                              |

## Adding a project

Create a directory with `generate.ts`, `config.json`, `rules.json`, `limits.json` and the metadata. `generate.ts` is three lines, as in `codegen/xcm/generate.ts`:

```ts
const entry = fileURLToPath(import.meta.url);
const root = path.resolve(path.dirname(entry), "../..");
await new Generator(Project.load(entry, root)).run();
```

Every type the generated types reach must be mapped in `config.json`. Mark the roots with `"generate": true`.

## Generated tests

With a `tests` section in `config.json`, the generator also writes two Solidity test files into `tests.dir`. Both follow from the models, so a new type, variant or version is covered as soon as it is generated:

- `VariantRejection.t.sol` tries all 256 first bytes of every enum, and every count of a counted type. Sizing and decoding must reject each byte that is not a variant (past the last one, or reserved) with the type's variant error and that byte.
- `Properties.t.sol` fuzzes every codec on any bytes. Sizing and decoding must accept the same inputs and fail with the same custom error, never a panic. Sizing must return the length that decoding reads, and what decoding accepts must re-encode to the same bytes.

```json
"tests": { "dir": "test/Xcm", "prefix": "Xcm", "fixtures": "test/fixtures/xcm_random.json" }
```

Random bytes rarely get past the first field. A type's `testSeeds` lists JSON paths in `fixtures` to arrays of encoded reference values (`[".programs.encoded", ".depth.encoded"]`); its property test then also fuzzes those values, each changed in one place. The generator fails if a path is not a non-empty list. `prefix` goes before the contract names, so that two projects' tests do not clash.

These tests check the codecs against themselves. Whether they agree with Rust is for differential tests against a reference encoder, as `test/Xcm/Differential*.t.sol` do for XCM.

## Extending to other types (e.g. `Call`)

`RuntimeCall` is an enum of pallets, each holding an enum of calls. The payload representation already fits that shape. What the reachable types need and the generator does not have yet:

- **More `Kind`s in `ModelBuilder.kind`:**
  - lists of non-types (e.g. `BTreeMap`, which is a list of tuples);
  - byte arrays of other lengths (`[u8; 64]` signatures);
  - `Compact<T>` of a wrapper type (`Compact<Perbill>`);
  - `str`.
- **Each new `Kind`** needs a case in `FieldEncoder`, `FieldReader`, `declare` and `DepthAnalysis.ofKind`. TypeScript's exhaustive `switch` points to each place.
- **Recursion through lists** (`utility.batch(Vec<RuntimeCall>)`). Today a recursive field must be a container with a `nesting` rule, as `Xcm` is. A `RuntimeCall` needs its own representation of a back edge, or a nesting rule naming `MAX_EXTRINSIC_DEPTH`.
- **Size:** hundreds of call types. Generating only the pallets you need (roots with `generate`) keeps the output small.

A new representation is a new `Repr` value, a `TypeEmitter` subclass, and an entry in `emitters/index.ts`.

## Runtime

Node runs the TypeScript directly in strip-only mode, so the code avoids TypeScript-only syntax: no enums, namespaces or constructor parameter properties. Imports name `.ts` files, and `tsconfig.json` sets `rewriteRelativeImportExtensions` to allow this.
