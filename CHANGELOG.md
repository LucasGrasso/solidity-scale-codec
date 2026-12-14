# Changelog

## 6.0.0

### Major Changes

- 81a3674: Generate the XCM v5 codecs from runtime metadata (`npm run codegen-xcm`).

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

## 5.0.0

### Major Changes

- b0f7716: Three more decoding rules now match `polkadot-sdk`, so input that was previously accepted can revert:
  - `Assets` lists must be sorted and deduplicated, by the same rule as `Assets::from_sorted_and_deduplicated` (`AssetsNotSortedAndDeduplicated`). `AssetsCodec.encode` still writes lists in the order given.
  - `MaybeErrorCode` error data is limited to `MAX_DISPATCH_ERROR_LEN` (128) bytes when decoding, as it already was when building (`MaybeErrorCodeTooLong`).
  - A fungible amount of zero is rejected when decoding, including by `FungibilityCodec.asFungible` (`ZeroFungibleAmount`). The `fungible` builder does not check the amount.

- 9c38fe5: Decoders now reject input that was previously accepted or silently altered:
  - Booleans and `Option` flags must be `0x00` or `0x01` (`Bool.InvalidBoolValue`), including `InitiateTransfer.preserveOrigin`, `ExchangeAsset.maximal` and `SetFeesMode.jitWithdraw`.
  - Integers that don't fit in `PalletInfo` fields or in a `QueryResponseInfo` query ID revert (`NumberTooLarge`) instead of being truncated.
  - The `fromLittleEndian` functions and the `asTrap`, `asFork`, `asVersion` and `asExecutionResult` helpers revert on short input instead of reading past it.
  - `PalletsInfo` is limited to `MAX_PALLETS_INFO` (64) entries, and over-long pallet names are rejected when sizing as well as decoding.
  - Decoding XCM is limited to `MAX_XCM_DECODE_DEPTH` (8) nested levels and `MAX_INSTRUCTIONS_TO_DECODE` (100) instructions in total.

### Patch Changes

- a72197c: Reduce gas use without changing any encoding or the decoding rules:
  - Byte copies in `Bytes`, `BytesUtils.copy`, `Address` and `VersionedXcmCodec` work a word at a time.
  - Array encoders allocate their result once instead of once per element.
  - `XcmBuilder` no longer allocates placeholder instructions on every append.
  - `XcmCodec.encode` writes programs of 32 or more instructions into a single buffer.
  - `Compact` big-integer encoding no longer loops over each byte.
  - Adds `BytesUtils.write`.
  - Integers are read with a single memory load instead of one per byte, and integer array decoders no longer check bounds twice per element.

- 60a26fb: Fix two XCM v5 encodings that did not match `polkadot-sdk`:
  - `InitiateTransfer`: `remoteXcm` is now written as is. Previously a byte-length prefix was added before the already encoded `Xcm`, and the decoder read the instruction count as a byte length. `remoteXcm` must be a SCALE-encoded `Xcm`; use `hex"00"` for an empty one. Empty bytes now revert with `InvalidInstruction`.
  - `ExpectError`: the instruction index is now a fixed-width little-endian `u32` instead of a compact integer.

## 4.0.0

### Major Changes

- ef94482: Add barrel exports for v3 and v5, and rename conflicting structs. `TrapParams` in `XcmError` renamed to `TrapErrorParams` and `IndexParams` in `BodyId` renamed to `BodyIndexParams`

  **Why**

  For allowing barrel exports for easier imports.

  **How you should update your code**
  Rename the affected structs accordingly

### Patch Changes

- 4f65bbc: Changes Imports to import from definition, not from barrel
- ac0dd5a: Run format
- 3145716: Run format

## 3.0.4

### Patch Changes

- a913f16: Better Pack structs and convert non-strict inequalities to strict ones.
- 680b51d: Add missing natspec
- e57fa49: Improve gas usage in `U8Arr` and `BoolArr`
- cbfb25c: Start using changeset, create and include `CONTRIBUTING.md` in README.md. Also remove unused dependencies on solidity files.
- 4358615: Remove index.html from strings

## Version 3.0.3

- Fix Typos in README and more - [#8fbd4d8](https://github.com/LucasGrasso/solidity-scale-codec/commit/8fbd4d8)

## Version 3.0.2

### Fixed

- Typo in `Definitions` documentation - [#0b255f7](https://github.com/LucasGrasso/solidity-scale-codec/commit/0b255f7)

## Version 3.0.1

### Fixed

- Fix links in `README.md` - [#e7fb53f](https://github.com/LucasGrasso/solidity-scale-codec/commit/e7fb53f)

## Version 3.0.0

### Changed

- Make `_assertVariant` functions private since they are only used internally within the codec and not intended for external use. - [#509f6a3](https://github.com/LucasGrasso/solidity-scale-codec/commit/509f6a3)

## Version 2.2.1

### Added

- `fromParts` function in `Weight` struct for easier construction from refTime and proofSize. - [#cc27ee5](https://github.com/LucasGrasso/solidity-scale-codec/commit/cc27ee5)

### Fixed

- `Bool` encoding - [#7cd440a](https://github.com/LucasGrasso/solidity-scale-codec/commit/7cd440a)

## Version 2.1.1

### Added

- Missing `GlobalConsensus` junction variant and related helper function in `Junction.sol` and `JunctionCodec.sol`. - [#5592427](https://github.com/LucasGrasso/solidity-scale-codec/commit/5592427)

### Fixed

- Variant checking in `NetworkId`. - [#7e9309d](https://github.com/LucasGrasso/solidity-scale-codec/commit/7e9309d)
- Decoding of `Index` variant in `BodyId`. - [#75ead59](https://github.com/LucasGrasso/solidity-scale-codec/commit/75ead59)
- Incorrect encoding/decoding of `GeneralKey` junction variant. - [#4e0f795](https://github.com/LucasGrasso/solidity-scale-codec/commit/4e0f795)

## Version 2.0.0

### Added

- Add `Bytes.sol` to barrel import - [#2dbc1ab](https://github.com/LucasGrasso/solidity-scale-codec/commit/2dbc1ab)

### Changed

- Change all `uint8[]` to `bytes` for better ergonomics and consistency with typical byte handling in Solidity. - [#ab6c226](https://github.com/LucasGrasso/solidity-scale-codec/commit/ab6c226)

## Version 1.0.1

### Added

- More docs and examples - [#5006d28](https://github.com/LucasGrasso/solidity-scale-codec/commit/5006d28)

## Version 1.0.0

### Added

- `BytesUtils.sol`, a new utility library for byte manipulation, including functions for copying byte arrays. - [#3](https://github.com/LucasGrasso/solidity-scale-codec/pull/3)
- `UnsignedUtils.sol`, a new utility library for safely converting `uint256` values to smaller unsigned integer types (`uint8`, `uint16`, `uint32`, `uint64`, `uint128`) with overflow checks. - [#3](https://github.com/LucasGrasso/solidity-scale-codec/pull/3)
- `XcmBuilder.sol`, a new utility library for constructing XCM messages in a more ergonomic way, with functions for building various XCM instructions. - [#3](https://github.com/LucasGrasso/solidity-scale-codec/pull/3)
- Added `parent()` helper function in `Location.sol` to create a `Location` struct representing the parent location (one level up in the hierarchy). - [#93618bf](https://github.com/LucasGrasso/solidity-scale-codec/commit/93618bf)
- Added `fromAsset(Asset)` and `fromAssets(Asset[])` helper functions in `Assets.sol` to construct `Assets` values ergonomically from a single asset or an array. - [#dd79e86](https://github.com/LucasGrasso/solidity-scale-codec/commit/dd79e86)

### Changed

- For every enum equivalent, rename `Type` suffix to `Variant` for better clarity and consistency. - [#3](https://github.com/LucasGrasso/solidity-scale-codec/pull/3)
- Type Checking with `UnsignedUtils` in all codecs to ensure safe downcasting of `uint256` to smaller unsigned integer types, preventing potential overflow issues and improving robustness. - [#3](https://github.com/LucasGrasso/solidity-scale-codec/pull/3)
- DRY with `BytesUtils.copy` in all codecs to replace manual byte copying loops, improving code readability, maintainability, and gas efficiency. - [#3](https://github.com/LucasGrasso/solidity-scale-codec/pull/3)
- Removed unnecessary length checks at the beginning of decoding functions since `encodedSizeAt` and `BytesUtils.copy` will handle those checks and revert if data is insufficient, simplifying the code and centralizing error handling. - [#3](https://github.com/LucasGrasso/solidity-scale-codec/pull/3)
- Moved helper `Junction` functions to outside of the codec. - [#b91bdfa](https://github.com/LucasGrasso/solidity-scale-codec/commit/b91bdfa24472fe931ee5dd6625ae2b4796d23248)

### Fixed

- Inconsistencies in Xcm Codec libraries:
  - `decode`, `decodeAt` functions not returning `bytesRead` in some codecs. - [#3](https://github.com/LucasGrasso/solidity-scale-codec/pull/3)
  - Now returning `{Variant}Params` structs in `as{Variant}` decoding functions for consistency and better ergonomics. - [#3](https://github.com/LucasGrasso/solidity-scale-codec/pull/3)
- Inconsistencies in Xcm Instruction factory functions:
  - Some factory functions were taking individual parameters instead of `{Variant}Params` structs, leading to less consistent and ergonomic API. - [#3](https://github.com/LucasGrasso/solidity-scale-codec/pull/3)
- Now checking Variant bounds when calling `decodeAt` at all enum equivalents. - [#3](https://github.com/LucasGrasso/solidity-scale-codec/pull/3)
- Optional encoding in `Junction` factory functions was not correctly implemented, leading to incorrect encoding when `hasNetwork` was false. - [#93618bf](https://github.com/LucasGrasso/solidity-scale-codec/commit/93618bf)

## Version 0.3.4

### Changed

- Move Definitions to website docs - [#f57c914](https://github.com/LucasGrasso/solidity-scale-codec/commit/7e88534930cdb8ac47b5f16a02f2203c588a7e7f)

## Version 0.3.3

### Changed

- Homepage for the docsite - [#fcbac35](https://github.com/LucasGrasso/solidity-scale-codec/commit/757cddcce6d9f7a82f9535471c86f0cffa878956)

## Version 0.3.2

### Changed

- Better Changelog - [#288b3e9](https://github.com/LucasGrasso/solidity-scale-codec/commit/288b3e966ff1d030b7e50dcc40d0610cd30b201c)

## Version 0.3.1

### Fixed

- Fix Doc Site - [#da72e55](https://github.com/LucasGrasso/solidity-scale-codec/commit/dc4c9becb5495187078dee73932a89ffa5c7febf)

## Version 0.3

### Added

- Documentation Site - [#eec06ff](https://github.com/LucasGrasso/solidity-scale-codec/commit/ec06ff0faa1405914893966e91bfe99d1196986)

### Fixed

- Fix docs in Junctions - [#de668af](https://github.com/LucasGrasso/solidity-scale-codec/commit/e7b8edbfd6f965c0120cb2572f24e3c8e81c78fe)

## Version 0.2.0

### Added

- Implemented complete XCM v5 support surface with full Instruction model (all variants with Params and factory functions), Instruction/Xcm/VersionedXcm codecs, XCM helper utilities, VersionedXcm harness and cross-fuzz script scaffolding, plus README XCM usage documentation. - [#2](https://github.com/LucasGrasso/solidity-scale-codec/pull/2)

- Added Codecs for Bytes, Address - [#2](https://github.com/LucasGrasso/solidity-scale-codec/pull/2)

### Changed

- Hardened decoding safety and consistency by fixing Transact call length handling, adding/trimming bounds checks at codec boundaries (Response, XcmError, VersionedXcm, Compact, and generated array codecs), updating array codegen template to preserve those checks, and standardizing docs/comments/style across the XCM v5 folder. - [#2](https://github.com/LucasGrasso/solidity-scale-codec/pull/2)

- Fix typos and add `encodedSizeAt` functions to all codecs for better safety and consistency. - [#2](https://github.com/LucasGrasso/solidity-scale-codec/pull/2)

- General code cleanup and refactoring. - [#2](https://github.com/LucasGrasso/solidity-scale-codec/pull/2)
