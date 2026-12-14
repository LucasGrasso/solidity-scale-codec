import { LIBS } from "../solidity/libs.ts";
import { revert, parseError, type ErrorSet } from "../solidity/errors.ts";
import type { Imports } from "../solidity/imports.ts";
import { errorNames, lowerFirst, names } from "../solidity/names.ts";
import type { Model } from "../model/types.ts";
import { decodeFns, sizeFnDocs } from "./docs.ts";
import type { EmitEnvironment } from "./environment.ts";

/**
 * Functions for a `nesting` rule: a container (`Xcm`) holding a list of items (`Instruction`) that
 * can hold containers again. Decoding counts items across all levels (`maxTotal`) and limits how
 * deep containers nest (`maxDepth`).
 */
export class NestingCodegen {
  private readonly env: EmitEnvironment;
  private readonly m: Model;
  private readonly imp: Imports;
  private readonly errors: ErrorSet;

  constructor(env: EmitEnvironment, m: Model, imp: Imports, errors: ErrorSet) {
    this.env = env;
    this.m = m;
    this.imp = imp;
    this.errors = errors;
  }

  private limit(name: string) {
    return this.env.project.limits.get(name);
  }

  /** For the container (`Xcm`): sizing and decoding that count items and enforce the total. */
  containerFns(): string[] {
    const { m, imp, errors } = this;
    const rule = this.env.project.rules.forType(m.path, "nesting")!;
    const field = m.fields[0];
    if (m.fields.length !== 1 || field.kind.tag !== "list")
      throw new Error(`${m.path}: a nesting rule needs a single list field`);
    const item = field.kind.item;
    const itemCodec = names.codec(item);
    const total = this.limit(rule.maxTotal!);
    const lengthErr = errorNames.length(m);
    const payloadErr = errorNames.payload(m);
    imp.constant(total);
    imp.codec(item);
    imp.model(item);
    imp.lib(LIBS.Compact);
    errors.add(total.error, payloadErr);
    const name = m.cfg.name;
    const v = lowerFirst(name);
    const check = (x: string) =>
      `if (${x} > ${total.constant.name}) ${revert(total.error, payloadErr, x)}`;
    return [
      `${sizeFnDocs(m)}
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        if (!(offset < data.length)) revert ${lengthErr}();
        (uint256 length, uint256 n) = Compact.decodeAt(data, offset);
        // The count comes before the items, as in decoding and in the reference.
        ${check("length")}
        uint256 cursor = offset + n;
        uint256 total;
        for (uint256 i = 0; i < length; ++i) {
            (uint256 size, uint256 count) = ${itemCodec}.sizeAndCountAt(data, cursor);
            // Neither can overflow: sizing keeps \`cursor\` within \`data\`, and \`total\` is checked below.
            // Checked additions here stop the optimizer from inlining the calls in this loop.
            unchecked {
                cursor += size;
                total += count;
            }
            ${check("total")}
        }
        return cursor - offset;
    }`,
      decodeFns(
        m,
        `if (!(offset < data.length)) revert ${lengthErr}();
        (uint256 length, uint256 n) = Compact.decodeAt(data, offset);
        ${check("length")}
        uint256 cursor = offset + n;
        uint256 total;
        ${v}.${field.name} = new ${item.cfg.name}[](length);
        for (uint256 i = 0; i < length; ++i) {
            uint256 read;
            uint256 count;
            (${v}.${field.name}[i], read, count) = ${itemCodec}.decodeAndCountAt(data, cursor);
            cursor += read;
            total += count;
            ${check("total")}
        }
        bytesRead = cursor - offset;`,
      ),
    ];
  }

  /**
   * For the item (`Instruction`): sizing and decoding that track the nesting depth and count nested
   * items. `sizeBody` is the body of `_sizeAndCountAt`, which sizes one item at a given depth.
   */
  itemFns(sizeBody: string): string[] {
    const { m, imp, errors } = this;
    const name = m.cfg.name;
    const n = lowerFirst(name);
    const enumName = names.variantEnum(m);
    const { container, rule } = m.nesting!;
    const cName = container.cfg.name;
    const c = lowerFirst(cName);
    const depth = this.limit(rule.maxDepth!);
    const total = this.limit(rule.maxTotal!);
    const depthError = parseError(rule.depthError!);
    const payloadErr = errorNames.payload(m);
    imp.constant(depth);
    imp.constant(total);
    imp.lib(LIBS.Compact);
    errors.add(depthError);
    errors.add(total.error, payloadErr);
    return [
      `${sizeFnDocs(m)}
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        (uint256 size, ) = sizeAndCountAt(data, offset);
        return size;
    }`,
      `/// @notice Like \`encodedSizeAt\`, but also counts instructions, for enforcing \`${total.constant.name}\`.
    /// @param data The byte sequence containing the encoded \`${name}\`.
    /// @param offset The starting index in \`data\`.
    /// @return size The number of bytes that the \`${name}\` occupies.
    /// @return count This \`${name}\` plus all those nested inside it.
    function sizeAndCountAt(bytes memory data, uint256 offset) internal pure returns (uint256 size, uint256 count) {
        return _sizeAndCountAt(data, offset, 1);
    }`,
      `/// @dev \`depth\` is the nesting level of the \`${cName}\` that holds this \`${name}\`; the outermost is 1.
    // solhint-disable-next-line function-max-lines
    function _sizeAndCountAt(bytes memory data, uint256 offset, uint256 depth) private pure returns (uint256 size, uint256 count) {
        ${sizeBody}
    }`,
      decodeFns(m, `(${n}, bytesRead, ) = decodeAndCountAt(data, offset);`),
      `/// @notice Like \`decodeAt\`, but also counts instructions, for enforcing \`${total.constant.name}\`.
    /// @param data The SCALE-encoded byte sequence.
    /// @param offset The byte offset to start decoding from.
    /// @return ${n} The decoded \`${name}\`.
    /// @return bytesRead The number of bytes read.
    /// @return count This \`${name}\` plus all those nested inside it.
    function decodeAndCountAt(bytes memory data, uint256 offset) internal pure returns (${name} memory ${n}, uint256 bytesRead, uint256 count) {
        (bytesRead, count) = sizeAndCountAt(data, offset);
        ${n} = ${name}({
            variant: ${enumName}(uint8(data[offset])),
            payload: BytesUtils.copy(data, offset + 1, bytesRead - 1)
        });
    }`,
      `/// @dev Size and instruction count of a \`${cName}\` nested at level \`depth\`.
    function _${c}SizeAndCountAt(bytes memory data, uint256 offset, uint256 depth) private pure returns (uint256 size, uint256 count) {
        if (depth > ${depth.constant.name}) ${revert(depthError, "", "")}
        (uint256 length, uint256 n) = Compact.decodeAt(data, offset);
        if (length > ${total.constant.name}) ${revert(total.error, payloadErr, "length")}
        uint256 cursor = offset + n;
        for (uint256 i = 0; i < length; ++i) {
            (uint256 itemSize, uint256 itemCount) = _sizeAndCountAt(data, cursor, depth);
            // Neither can overflow: sizing keeps \`cursor\` within \`data\`, and \`count\` is checked below.
            unchecked {
                cursor += itemSize;
                count += itemCount;
            }
            if (count > ${total.constant.name}) ${revert(total.error, payloadErr, "count")}
        }
        size = cursor - offset;
    }`,
      `/// @dev Copies the \`${cName}\` at \`offset\` of a payload, validating it. It is nested in a \`${name}\`, hence level 2.
    function _decode${cName}At(bytes memory payload, uint256 offset) private pure returns (bytes memory ${c}, uint256 next) {
        (uint256 size, ) = _${c}SizeAndCountAt(payload, offset, 2);
        ${c} = BytesUtils.copy(payload, offset, size);
        next = offset + size;
    }`,
    ];
  }
}
