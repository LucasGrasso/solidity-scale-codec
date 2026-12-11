import { TypeEmitter, type TypeOutput } from "./base.ts";

/** An enum without data, as a Solidity enum coded as its index byte. */
export class PlainEnumEmitter extends TypeEmitter {
  emit(): TypeOutput {
    const { m, name, param: v, errors } = this;
    const members = m.variants
      .map((x) => `/// @custom:variant ${x.docs || x.name}\n${x.name}`)
      .join(",\n");
    const body = [
      `/// @notice ${m.docs || name}\nenum ${name} {\n${members}\n}`,
    ];
    this.codecImports.model(m);
    const validity = [
      `if (raw > uint8(type(${name}).max)) revert ${errors.variant}(raw);`,
      ...m.variants
        .filter((x) => x.reserved)
        .map((x) => `if (raw == ${x.index}) revert ${errors.variant}(raw);`),
    ].join("\n");
    const codec = `${this.codecDocs()}
library ${this.codecName} {
    error ${errors.length}();
    error ${errors.variant}(uint8 variant);

    /// @notice Encodes a \`${name}\` into SCALE format: its index as one byte.
    /// @param ${v} The \`${name}\` to encode.
    /// @return SCALE-encoded byte sequence.
    function encode(${name} ${v}) internal pure returns (bytes memory) {
        return abi.encodePacked(uint8(${v}));
    }

    ${this.sizeFnDocs()}
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        ${this.bytesCheck()}
        uint8 raw = uint8(data[offset]);
        ${validity}
        return 1;
    }

    ${this.decodeFns(
      `${this.bytesCheck()}
        uint8 raw = uint8(data[offset]);
        ${validity}
        ${v} = ${name}(raw);
        bytesRead = 1;`,
    )}
}`;
    return this.finish(body, codec);
  }
}
