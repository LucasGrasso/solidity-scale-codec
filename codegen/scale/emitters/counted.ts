import { DepthCodegen } from "../codegen/depth.ts";
import { names } from "../solidity/names.ts";
import { TypeEmitter, type TypeOutput } from "./base.ts";

/** An enum whose variant `k` holds `[T; k]` (`Junctions`), as `{uint8 count; T[] items}`. */
export class CountedEmitter extends TypeEmitter {
  emit(): TypeOutput {
    const { m, name, param: v, errors } = this;
    const { item, max } = m.counted!;
    const itemName = item.cfg.name;
    const itemCodec = names.codec(item);
    this.typeImports.model(item);
    const body = [
      `/// @notice ${m.docs || name}
struct ${name} {
    /// @custom:property The number of items, from 0 to ${max}. It is the SCALE variant index.
    uint8 count;
    /// @custom:property The items. Its length must equal \`count\`.
    ${itemName}[] items;
}`,
    ];
    const ci = this.codecImports;
    ci.model(m);
    ci.model(item);
    ci.codec(item);
    const countCheck = `if (count > ${max}) revert ${errors.count}(count);`;
    const codec = `${this.codecDocs()}
library ${this.codecName} {
    error ${errors.length}();
    error ${errors.count}(uint8 count);

    /// @notice Encodes a \`${name}\` into SCALE format: the count as the variant index, then each item.
    /// @param ${v} The \`${name}\` to encode.
    /// @return result SCALE-encoded byte sequence.
    function encode(${name} memory ${v}) internal pure returns (bytes memory result) {
        uint8 count = ${v}.count;
        ${countCheck}
        if (${v}.items.length != count) revert ${errors.length}();
        result = abi.encodePacked(count);
        for (uint256 i = 0; i < count; ++i) {
            result = bytes.concat(result, ${itemCodec}.encode(${v}.items[i]));
        }
    }

    ${this.sizeFnDocs()}
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        ${this.bytesCheck()}
        uint8 count = uint8(data[offset]);
        ${countCheck}
        uint256 cursor = offset + 1;
        for (uint256 i = 0; i < count; ++i) {
            cursor += ${itemCodec}.encodedSizeAt(data, cursor);
        }
        return cursor - offset;
    }

    ${this.decodeFns(
      `${this.bytesCheck()}
        uint8 count = uint8(data[offset]);
        ${countCheck}
        uint256 cursor = offset + 1;
        ${itemName}[] memory items = new ${itemName}[](count);
        for (uint256 i = 0; i < count; ++i) {
            uint256 n;
            (items[i], n) = ${itemCodec}.decodeAt(data, cursor);
            cursor += n;
        }
        ${v} = ${name}({count: count, items: items});
        bytesRead = cursor - offset;`,
    )}

    ${new DepthCodegen(this.codecContext()).depthAtFn()}
}`;
    return this.finish(body, codec);
  }
}
