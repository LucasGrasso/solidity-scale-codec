import type { Field, Kind, Variant } from "../model/types.ts";
import { parseError, revert } from "../solidity/errors.ts";
import { LIBS } from "../solidity/libs.ts";
import { names } from "../solidity/names.ts";
import type { CodecContext } from "./context.ts";
import { FieldReader } from "./reader.ts";

/**
 * Generates the code that measures decoding depth (see `model/depth.ts`): the `depthAt` function of
 * a codec, and the guard in a nesting item that enforces the limit.
 */
export class DepthCodegen {
  private readonly ctx: CodecContext;
  /** Walks without the nesting checks: those already ran when the fields were sized. */
  private readonly walk: CodecContext;
  private readonly reader: FieldReader;

  constructor(ctx: CodecContext) {
    this.ctx = ctx;
    this.walk = ctx.plain();
    this.reader = new FieldReader(this.walk);
  }

  private depthOf(k: Kind) {
    return this.ctx.depth.ofKind(k);
  }

  /**
   * Statements that raise `target` to the levels that the value at `at` adds. The value must have
   * been validated already, so these only walk it.
   */
  private kindStmts(k: Kind, at: string, target: string, level = 0): string[] {
    if (this.depthOf(k) === 0) return [];
    const { imp } = this.walk;
    const x = `d${level}`;
    switch (k.tag) {
      case "ref":
        imp.codec(k.model);
        return [
          `{`,
          `uint256 ${x} = ${names.codec(k.model)}.depthAt(data, ${at});`,
          `if (${x} > ${target}) ${target} = ${x};`,
          `}`,
        ];
      case "list": {
        // A list adds one level even when it is empty.
        if (this.ctx.depth.ofModel(k.item) === 0)
          return [`if (${target} < 1) ${target} = 1;`];
        const ic = names.codec(k.item);
        imp.codec(k.item);
        imp.lib(LIBS.Compact);
        return [
          `{`,
          `(uint256 length${level}, uint256 p${level}) = Compact.decodeAt(data, ${at});`,
          `p${level} += ${at};`,
          `uint256 ${x} = 1;`,
          `for (uint256 i${level} = 0; i${level} < length${level}; ++i${level}) {`,
          `uint256 e${level} = 1 + ${ic}.depthAt(data, p${level});`,
          `if (e${level} > ${x}) ${x} = e${level};`,
          `p${level} += ${ic}.encodedSizeAt(data, p${level});`,
          `}`,
          `if (${x} > ${target}) ${target} = ${x};`,
          `}`,
        ];
      }
      case "option":
        return [
          `if (data[${at}] != 0x00) {`,
          ...this.kindStmts(k.inner, `${at} + 1`, target, level + 1),
          `}`,
        ];
      default:
        throw new Error(
          `${this.ctx.model.path}: decoding depth of a ${k.tag} is not supported`,
        );
    }
  }

  /** Walks `fields` from `cursor`, raising `target`; stops after the last field that can add levels. */
  fields(fields: Field[], target = "depth"): string[] {
    const last = fields.findLastIndex((f) => this.depthOf(f.kind) > 0);
    const out: string[] = [];
    fields.slice(0, last + 1).forEach((f, i) => {
      out.push(...this.kindStmts(f.kind, "cursor", target));
      if (i < last) out.push(...this.reader.skip(f));
    });
    return out;
  }

  /** `depthAt` for a type whose values can add decoding levels; empty otherwise. */
  depthAtFn(): string {
    const m = this.ctx.model;
    const most = this.ctx.depth.ofModel(m);
    if (most === 0) return "";
    let body: string;
    if (m.repr === "struct") {
      body = `uint256 cursor = offset;\n${this.fields(m.fields).join("\n")}`;
    } else if (m.repr === "counted") {
      if (this.ctx.depth.ofModel(m.counted!.item) > 0)
        throw new Error(
          `${m.path}: decoding depth of counted items is not supported`,
        );
      // `Here` holds nothing; `X1` to `X8` hold their items behind an `Arc`.
      body = `if (data[offset] != 0x00) depth = 1;`;
    } else {
      const branches = m.variants
        .filter(
          (v) => !v.reserved && v.fields.some((f) => this.depthOf(f.kind) > 0),
        )
        .map(
          (v) =>
            `if (variant == ${v.index}) {\n${this.fields(v.fields).join("\n")}\n}`,
        );
      body = `uint8 variant = uint8(data[offset]);\nuint256 cursor = offset + 1;\n${branches.join(" else ")}`;
    }
    return `/// @notice Returns the decoding levels that the \`${m.cfg.name}\` at \`offset\` adds, as parity-scale-codec counts them
    ///         for \`${this.ctx.depth.limitName()}\`: one for each list and each boxed value on the deepest path. At most ${most}.
    /// @dev The value must already be validated, e.g. by \`encodedSizeAt\`.
    /// @param data The byte sequence containing the encoded \`${m.cfg.name}\`.
    /// @param offset The starting index in \`data\`.
    /// @return depth The number of levels.
    function depthAt(bytes memory data, uint256 offset) internal pure returns (uint256 depth) {
        ${body}
    }`;
  }

  /**
   * In a nesting item (`Instruction`), after a variant's fields are sized: checks that they do not go
   * past the depth limit. The exact walk only runs when the variant's deepest possible value could,
   * so shallow programs pay one comparison per instruction.
   */
  variantGuard(v: Variant): string[] {
    const most = Math.max(0, ...v.fields.map((f) => this.depthOf(f.kind)));
    if (most === 0) return [];
    const rule = this.ctx.model.nesting!.rule;
    const max = this.ctx.limits.get(rule.maxDepth!).constant.name;
    return [
      `if (depth + ${most} > ${max}) {`,
      `uint256 end = cursor;`,
      `uint256 fieldDepth;`,
      `cursor = offset + 1;`,
      ...this.fields(v.fields, "fieldDepth"),
      `if (depth + fieldDepth > ${max}) ${revert(parseError(rule.depthError!), "", "")}`,
      `cursor = end;`,
      `}`,
    ];
  }
}
