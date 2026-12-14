---
"solidity-scale-codec": major
---

Generate the XCM v5 codecs from runtime metadata (`npm run codegen-xcm`).

Breaking changes:

- Errors renamed for consistency: `InvalidOriginKind` → `InvalidOriginKindVariant`, `InvalidWildFungibility` → `InvalidWildFungibilityVariant`, and `Instruction`'s `InvalidInstruction` → `InvalidInstructionPayload`.
- `globalConsensus()` with no arguments is removed: it built an invalid `Junction`.
- `XcmError` gains the variants that polkadot-sdk defines after `TooManyAssets`: `UnhandledXcmVersion`, `WeightLimitReached(Weight)`, `Barrier`, `WeightNotComputable` and `ExceedsStackLimit`.

Fixes:

- `MAX_XCM_DECODE_DEPTH` is counted as polkadot-sdk counts it: each `Xcm`, each list of types (even empty) and each `Junctions` other than `Here` adds a level. Before, only nested programs counted, so deeply nested messages that polkadot-sdk rejects decoded. Each type that can add levels has a new `depthAt` function.

- A `GeneralKey` junction of any `length` decodes, and `generalKey` builds one, as in polkadot-sdk. Before, lengths of 0 and above 32 were rejected, so messages that polkadot-sdk accepts failed to decode. polkadot-sdk reads at most 32 bytes of `key`: code that uses `length` should treat a larger value as 32.
- Decoding rejects a parachain ID above `u32::MAX` in `Junction`, and a `Weight` component above `u64::MAX`, as polkadot-sdk does.
- `AssetsCodec.encode`, and every encoder that holds an `Assets`, reverts with `AssetsNotSortedAndDeduplicated` on a list that decoding would reject. Before, it encoded lists that neither this library nor the reference decodes.
- The `encodedSizeAt` of every generated struct codec reverts with its `Invalid<Type>Length` error on an offset at or past the end of the data, as its `decodeAt` does. Before, some reverted with the error of their first field.
- Sizing and decoding reject every input with the same error. Decoding a bounded byte string (`PalletInfo` names, `MaybeErrorCode`) checks its length against the limit before reading it, and sizing an `Xcm` checks its instruction count before sizing the instructions, as decoding and the reference do.
- `Compact.encodedSizeAt` rejects what `Compact.decodeAt` rejects, with the same errors. Before, it returned a size for non-canonical encodings and for headers claiming more than 32 bytes.
- Sizing and decoding a `Fungibility` reject an amount above `u128::MAX`. Before, only `asFungible` did, so an `Xcm` holding such an amount decoded.

Every codec now has `as<Variant>` helpers for each variant, and list encoding is cheaper: decoding an `Xcm` uses about 60% less gas.
