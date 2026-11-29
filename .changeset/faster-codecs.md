---
"solidity-scale-codec": patch
---

Reduce gas use without changing any encoding or the decoding rules:

- Byte copies in `Bytes`, `BytesUtils.copy`, `Address` and `VersionedXcmCodec` work a word at a time.
- Array encoders allocate their result once instead of once per element.
- `XcmBuilder` no longer allocates placeholder instructions on every append.
- `XcmCodec.encode` writes programs of 32 or more instructions into a single buffer.
- `Compact` big-integer encoding no longer loops over each byte.
- Adds `BytesUtils.write`.
- Integers are read with a single memory load instead of one per byte, and integer array decoders no longer check bounds twice per element.
