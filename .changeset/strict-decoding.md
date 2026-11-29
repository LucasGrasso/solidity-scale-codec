---
"solidity-scale-codec": major
---

Decoders now reject input that was previously accepted or silently altered:

- Booleans and `Option` flags must be `0x00` or `0x01` (`Bool.InvalidBoolValue`), including `InitiateTransfer.preserveOrigin`, `ExchangeAsset.maximal` and `SetFeesMode.jitWithdraw`.
- Integers that don't fit in `PalletInfo` fields or in a `QueryResponseInfo` query ID revert (`NumberTooLarge`) instead of being truncated.
- The `fromLittleEndian` functions and the `asTrap`, `asFork`, `asVersion` and `asExecutionResult` helpers revert on short input instead of reading past it.
- `PalletsInfo` is limited to `MAX_PALLETS_INFO` (64) entries, and over-long pallet names are rejected when sizing as well as decoding.
- Decoding XCM is limited to `MAX_XCM_DECODE_DEPTH` (8) nested levels and `MAX_INSTRUCTIONS_TO_DECODE` (100) instructions in total.
