---
"solidity-scale-codec": major
---

Generate the XCM v5 codecs from runtime metadata (`npm run codegen-xcm`).

Breaking changes:

- Errors renamed for consistency: `InvalidOriginKind` → `InvalidOriginKindVariant`, `InvalidWildFungibility` → `InvalidWildFungibilityVariant`, and `Instruction`'s `InvalidInstruction` → `InvalidInstructionPayload`.
- `globalConsensus()` with no arguments is removed: it built an invalid `Junction`.
- `XcmError` gains the variants that polkadot-sdk defines after `TooManyAssets`: `UnhandledXcmVersion`, `WeightLimitReached(Weight)`, `Barrier`, `WeightNotComputable` and `ExceedsStackLimit`.

Fixes:

- Decoding rejects a parachain ID above `u32::MAX` in `Junction`, and a `Weight` component above `u64::MAX`, as polkadot-sdk does.
- Sizing and decoding a `Fungibility` reject an amount above `u128::MAX`. Before, only `asFungible` did, so an `Xcm` holding such an amount decoded.

Every codec now has `as<Variant>` helpers for each variant, and list encoding is cheaper: decoding an `Xcm` uses about 60% less gas.
