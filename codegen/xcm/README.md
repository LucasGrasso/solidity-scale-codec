# XCM codec generator

`generate.ts` writes the XCM v5 codecs in `src/Xcm` from runtime metadata, the way PAPI generates its descriptors. This directory holds only the inputs; the generator itself is in [`codegen/scale`](../scale/README.md).

```bash
npm run codegen-xcm                   # regenerate src/Xcm from the pinned metadata
npm run codegen-xcm:fetch-metadata    # download fresh metadata from a node first
```

## Inputs

| File                                | What it holds                                                                                                                                                                | Where it comes from                                                                                     |
| ----------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `metadata/asset-hub-polkadot.scale` | Layout: fields, variants and their indices, compact, `Option`, `Vec`, and the name of each bound (`BoundedVec<u8, MaxPalletNameLen>`)                                        | `fetch-metadata.ts` (`state_getMetadata`)                                                               |
| `limits.json`                       | Values of the bounds and decoding limits (`MaxPalletNameLen`, `MAX_XCM_DECODE_DEPTH`, …)                                                                                     | Printed by `cargo run -- limits` in `rust-encoder`, from `staging-xcm` itself. CI checks it is current. |
| `rules.json`                        | Decoding rules that metadata cannot express, such as non-zero amounts, ordered assets and nesting limits. Each rule names its source in polkadot-sdk.                        | Written by hand                                                                                         |
| `config.json`                       | Naming only: Solidity names, field names, docs, where files go, and `limitsSource` (cited in the constants). Also where the generated tests go, and which fixtures seed them | Written by hand                                                                                         |
| `extras/<Type>.sol`                 | Convenience functions appended to the generated `<Type>.sol` (`here()`, `parent()`, …)                                                                                       | Written by hand                                                                                         |

Every rule, limit error and config entry must apply to something: the generator fails on one that matches no type, variant or field, so a typo or a field renamed in new metadata cannot silently drop a check. It also checks each rule's required keys on load.

To change generated code, edit one of these files or the generator, never the output. CI runs the generator and fails if `src/Xcm` or the generated tests (`test/Xcm/VariantRejection.t.sol`, `test/Xcm/Properties.t.sol`) change.

## Representation

- A struct becomes a Solidity struct with the same fields. An `Option` adds a `has<Name>` flag, and a tuple inside an `Option` is flattened.
- An enum whose variants have no fields becomes a Solidity `enum`.
- An enum with data becomes `{Variant variant; bytes payload}`, with a constructor per variant and an `as<Variant>` decoder in the codec.
- `Junctions` (`Here | X1([Junction; 1]) | … | X8`) becomes `{uint8 count; Junction[] items}`.
- `Instruction` holds a nested `Xcm` as its encoding, in `bytes`. Decoding enforces `MAX_XCM_DECODE_DEPTH` and `MAX_INSTRUCTIONS_TO_DECODE` across nested programs.
- Decoding enforces `MAX_XCM_DECODE_DEPTH` the way parity-scale-codec counts depth: each `Xcm`, each list of types and each boxed value (the `boxed` rule; `Junctions` holds `Arc`s) adds a level. Each type that can add levels gets a `depthAt` function, which `Instruction` calls only when a field could reach the limit.
- Unused variant indices become `_Reserved<i>` enum members, which decoding rejects.
