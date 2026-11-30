# Solidity Scale Codec

<a href="https://www.npmjs.com/package/solidity-scale-codec" target="_blank"><img alt="NPM Version" src="https://img.shields.io/npm/v/solidity-scale-codec">
</a>
<a href="https://github.com/LucasGrasso/solidity-scale-codec/blob/main/LICENSE" target="_blank"><img alt="GitHub License" src="https://img.shields.io/github/license/LucasGrasso/solidity-scale-codec"></a>

📖 **[View Documentation](https://lucasgrasso.github.io/solidity-scale-codec/)** — Documentation site with API reference

## Description

[Substrate](https://github.com/paritytech/substrate) uses a lightweight and efficient [encoding and decoding program](https://docs.polkadot.com/polkadot-protocol/parachain-basics/data-encoding/#data-encoding) to optimize how data is sent and received over the network. The program used to serialize and deserialize data is called the SCALE codec, with SCALE being an acronym for **S**imple **C**oncatenated **A**ggregate **L**ittle-**E**ndian.

This library provides a Highly-Modular implementation of SCALE in solidity.

## Installation

```bash
# Install with npm
npm install solidity-scale-codec
# Or with yarn
yarn add solidity-scale-codec
# Or with pnpm
pnpm add solidity-scale-codec
```

## Examples of different types

| Type      | Description                                                                                                                                                                                                                                                                                                                | Example              | Encoding   |
| --------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------- | ---------- |
| `bool`    | Boolean values are encoded as a single byte, `0x00` or `0x01`. Decoding rejects any other byte.                                                                                                                                                                                                                            | `true`               | `0x01`     |
| `uintN`   | Unsigned integers are encoded using a fixed-width little-endian (LE) format.                                                                                                                                                                                                                                               | `42` as `uint16`     | `0x2a00`   |
| `intN`    | Signed integers are encoded using a fixed-width twos-complement little-endian (LE) format.                                                                                                                                                                                                                                 | `-1` as `int8`       | `0xff`     |
| `Compact` | A "compact" or general integer encoding is sufficient for encoding large integers (up to 2\*\*536 - 1 in the SCALE format; this library supports the `uint256` range) and is more efficient at encoding most values than the fixed-width version. (Though for single-byte values, the fixed-width integer is never worse.) | `0`                  | `0x00`     |
| `Arrays`  | A collection of same-typed values is encoded, prefixed with a compact encoding of the number of items, followed by each item's encoding concatenated in turn. Currently `[uintN]`,`[intN]`, `[bool]` are supported.                                                                                                        | `[1,0]` as `uint8[]` | `0x080100` |

See the [Definitions](https://lucasgrasso.github.io/solidity-scale-codec/guides/Definitions.html) for more details on the encoding of different types.

## Usage

Check out the examples section of the documentation for how to use the library to encode and decode different types, and how to build XCM messages in Solidity.

### Encode Structs

See this [example](https://lucasgrasso.github.io/solidity-scale-codec/guides/examples/Structs.html).

### Encode XCM messages

Check out the [Xcm Builder](https://lucasgrasso.github.io/solidity-scale-codec/Xcm/v5/Xcm/xcmbuilder.html) for an ergonomic API to build XCM messages in Solidity, and how you can use it in this [example](https://lucasgrasso.github.io/solidity-scale-codec/guides/examples/XcmCaller.html)

## About the libraries

### src/LittleEndian

The `LittleEndian` library provides functions to encode and decode unsigned integers in little-endian format.

All libraries here provide the following functions:

```solidity
function toLittleEndian(uintN value) internal pure returns (bytesM) {}
function fromLittleEndian(
  bytes memory data,
  uint256 offset
) internal pure returns (uintN value) {}
```

### src/Scale

The `Scale` library provides functions to encode and decode various types in the SCALE format, including booleans, unsigned integers, signed integers, compact integers, and arrays of these types.

- All Codec libraries provide the following encoding functions:

  ```solidity
  function encode(T value) internal pure returns (bytes memory) {}
  function encodedSizeAt(
    bytes memory data,
    uint256 offset
  ) internal pure returns (uint256 size) {}
  ```

- Libraries for fixed length types provide the following functions for encoding:

  ```solidity
  function decode(bytes memory data) internal pure returns (T value) {}
  function decodeAt(
    bytes memory data,
    uint256 offset
  ) internal pure returns (T value) {}
  ```

  > Note: `decode(data)` = `decodeAt(data, 0)`

  Integer libraries also provide Little-Endian encoding functions, using the `LittleEndian` library:

  ```solidity
  function toLittleEndian(T value) internal pure returns (bytesM) {}
  ```

- Variable length types libraries provide the same encoding functions, but the decoding functions also return the number of bytes read from the input data. This is useful for decoding from a larger byte array where the encoded value is not at the beginning.

  ```solidity
  function decode(
    bytes memory data
  ) internal pure returns (T value, uint256 bytesRead) {}
  function decodeAt(
    bytes memory data,
    uint256 offset
  ) internal pure returns (T value, uint256 bytesRead) {}
  ```

  > Note: `decode(data)` = `decodeAt(data, 0)`

### src/Xcm

The `Xcm` library contains SCALE-compatible Solidity representations and codecs for XCM types.

Current support includes:

- XCM v5 domain types in `src/Xcm/v5/*` (instructions, locations, assets, responses, errors, weights, and related codecs).
- A versioned wrapper in `src/Xcm/VersionedXcm/*`.

Implementation notes:

- Enum-like XCM types are represented as structs with a type discriminator plus `bytes payload`.
- Each type has a codec library with `encode`, `encodedSizeAt`, `decode`, and `decodeAt`, as well as helper functions to decode specific variants of the type. For example, `InstructionCodec` has helper functions like `asTransact`, `asWithdrawAsset`, etc. that attempt to decode the instruction as a specific variant and revert if the type discriminator does not match.
- `VersionedXcm` currently supports v5 payloads.
- The `XcmBuilder` library provides an ergonomic API to build XCM messages in Solidity, with functions for building various XCM instructions.

## Running Tests

To run all the tests in the project, execute the following command:

```shell
npx hardhat test
```

You can also selectively run the Solidity or `node:test` tests:

```shell
npx hardhat test solidity
npx hardhat test nodejs
```

## Formal Verification

The project includes formal verification tests using [Halmos](https://github.com/a16z/halmos), which symbolically checks codec properties over every input in each proof's scope, not just random samples. CI runs them on every pull request.

### What is covered

| Scope                                                                   | Properties                                                                                                                                                                                                                                                                                             |
| ----------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `bool`, fixed-width integers, little-endian conversion, `bytes`, arrays | Encoding properties such as round-trips and sizes. Inputs of variable length are bounded: see each file in `test/formal/` for the shapes checked.                                                                                                                                                      |
| `Compact`                                                               | Round-trips, mode selection and sizes for every `uint256`.                                                                                                                                                                                                                                             |
| Rejection                                                               | `bool` decoding accepts only `0x00` and `0x01`. Whatever `Compact` decoding accepts re-encodes to the same bytes, for inputs of up to 4 bytes in the single, two and four-byte modes, and for big-integer payloads of 4, 5, 8, 16, 31 and 32 bytes. Headers declaring more than 32 bytes are rejected. |

**Not covered:** the XCM types and codecs have no proofs. They rely on unit tests.

### Prerequisites

- [Foundry](https://getfoundry.sh/) (forge ≥ 1.7)
- Halmos: `pip install halmos` or `uv pip install halmos`

### Running all FV tests

```shell
halmos --root . --loop 32
```

Run a specific module:

```shell
halmos --root . --contract LittleEndianFvTest
halmos --root . --contract CompactFvTest --loop 32
```

> Note: `--loop 32` is sufficient for Compact big-int mode for `uint256` (payload ≤ 32 bytes). Other tests work without it.

## Contributing

Contributions are welcome! Please see the [CONTRIBUTING.md](CONTRIBUTING.md) file for guidelines on how to contribute to this project, including how to write changesets for versioning and changelog management.

## License

Copyright 2025 Lucas Grasso

This project is licensed under the [Apache License, Version 2.0](LICENSE).
