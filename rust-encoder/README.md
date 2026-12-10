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

If XCM encoding changes, regenerate this file and update corresponding test files.

## Differential Tests

`test/Xcm/Differential.t.sol` reads random XCM values from `test/fixtures/xcm_random.json`. For each one it checks that Solidity re-encodes the reference bytes exactly, and that the `as*` helpers return each field's reference value. It covers every `Instruction`, `Junction`, `NetworkId` and `Response` variant, plus whole programs. It also checks that two-element asset lists are accepted or rejected as the reference implementation does: a fixed table that isolates each compared field, plus random near-identical pairs. The `as*` helpers of other types are not checked this way.

Regenerate the committed fixtures with the fixed default seed:

```bash
cargo run --release --locked -- random > ../test/fixtures/xcm_random.json
```

To try other values, or to reproduce a CI failure, pass the seed shown in the failure message:

```bash
cargo run --release --locked -- random 12345 > ../test/fixtures/xcm_random.json
```

Don't commit fixtures generated with another seed: CI expects the default one.

When adding a variant, update `src/random.rs` and the field readers in `Differential.t.sol`.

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
