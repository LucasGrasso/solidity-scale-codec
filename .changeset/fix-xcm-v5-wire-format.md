---
"solidity-scale-codec": patch
---

Fix two XCM v5 encodings that did not match `polkadot-sdk`:

- `InitiateTransfer`: `remoteXcm` is now written as is. Previously a byte-length prefix was added before the already encoded `Xcm`, and the decoder read the instruction count as a byte length. `remoteXcm` must be a SCALE-encoded `Xcm`; use `hex"00"` for an empty one. Empty bytes now revert with `InvalidInstruction`.
- `ExpectError`: the instruction index is now a fixed-width little-endian `u32` instead of a compact integer.
