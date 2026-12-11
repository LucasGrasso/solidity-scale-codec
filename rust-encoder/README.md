# SCALE Encoding Test Oracle

This directory contains the Rust encoder that generates all test data for the Solidity SCALE codec tests.

## Overview

The Rust encoder is the **source of truth** for all XCM v5 encodings. It uses the Polkadot SDK reference implementation to ensure test data is 100% correct.

## Building

```bash
cd rust-encoder
cargo build --release
```

## Generating Test Data

```bash
cd rust-encoder
cargo run --release > output.txt
```

This generates variants for each subtype of Xcm (v5).

## Printing XCM Limits

```bash
cd rust-encoder
cargo run --release --locked -- limits > ../codegen/xcm/limits.json
```

This prints the bounds and decoding limits of `staging-xcm` (`MAX_XCM_DECODE_DEPTH`, `MaxPalletNameLen`, …) that the XCM codec generator uses. CI checks that the committed file matches.

## Output Format

Example:

```
instruction_withdraw_asset 0000
instruction_transact 06000150281c00071054657374
instruction_expect_origin 1e010000
```

## Using Generated Data in Tests

All test data in `test/Xcm/v5/*.t.sol` matches the output of this encoder. The expected hex values in test assertions come directly from running:

```bash
cargo run --release > output.txt
```

If XCM encoding changes, regenerate this file and update corresponding test files. CI then checks the tests against it:

```bash
node rust-encoder/check-vectors.ts
```

Every hex literal in `test/Xcm` and `test/Xcm/v5` must be a vector of `output.txt`, or part of one, except in tests about rejected input, and every vector must appear whole in some test.

## Differential Tests

The differential tests read random XCM values from `test/fixtures/xcm_random.json`, all generated and checked by the reference implementation:

| Test                                      | Sections                                                                                                                                              | What it checks                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| ----------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `test/Xcm/Differential.t.sol`             | `instructions`, `junctions`, `networkIds`, `responses`, `programs`, `assetLists`                                                                      | Solidity re-encodes the reference bytes exactly, and the `as*` helpers return each field's reference value. Two-element asset lists are accepted or rejected as the reference does.                                                                                                                                                                                                                                                                   |
| `test/Xcm/DifferentialEnums.t.sol`        | `xcmErrors`, `assetInstances`, `fungibilities`, `wildAssets`, `assetFilters`, `assetTransferFilters`, `bodyIds`, `bodyParts`, `hints`, `weightLimits` | The same, for the enums nested in instructions, whose payloads are opaque elsewhere. Also rebuilds each value with its constructor.                                                                                                                                                                                                                                                                                                                   |
| `test/Xcm/DifferentialConstructors.t.sol` | `instructions`, `junctions`, `networkIds`, `responses`                                                                                                | `constructor(asVariant(decode(bytes)))` encodes back to the reference bytes, for every variant.                                                                                                                                                                                                                                                                                                                                                       |
| `test/Xcm/DifferentialLimits.t.sol`       | `limits`, `depth`, `generalKeys`                                                                                                                      | Programs below, at and above `MAX_ITEMS_IN_ASSETS`, `MaxAssetTransferFilters` and `HintNumVariants`, and 28 instruction shapes nested up to one level past the depth limit. Sizing and decoding agree with the reference verdict and reject with the limit's error. The encoders accept the value at each list limit and reject one more item. `GeneralKey` lengths outside 1 to 32, which the reference accepts and this library rejects on purpose. |

Each case of `limits` and `depth` carries a program and `[accepted, label]`; each case of `generalKeys` a program and `[accepted, length]`, where `accepted` is the reference verdict with the on-chain depth limit. Each case of the other sections carries the wire encoding and each named field in a fixed form: its standalone SCALE encoding, wrapped as `Vec<u8>`. The `limits`, `depth` and `generalKeys` cases do not depend on the seed.

Regenerate the committed fixtures with the fixed default seed:

```bash
cargo run --release --locked -- random > ../test/fixtures/xcm_random.json
```

To try other values, or to reproduce a CI failure, pass the seed shown in the failure message:

```bash
cargo run --release --locked -- random 12345 > ../test/fixtures/xcm_random.json
```

Don't commit fixtures generated with another seed: CI expects the default one.

When adding a variant, update `src/random.rs` and the field readers in the differential tests.

## Verification

To verify a specific type encoding:

1. Run the encoder: `cargo run --release > output.txt`
2. Find the line in `output.txt` for your type
3. Use that hex value in the Solidity test

Example:

```solidity
function testTransact() public view {
    _assertRoundTrip(
        transact(TransactParams({...})),
        hex"06000150281c00071054657374"  // From output.txt
    );
}
```
