import type { Field, Kind, ListKind } from "../model/types.ts";
import { parseError, revert } from "../solidity/errors.ts";
import { LIBS } from "../solidity/libs.ts";
import { lowerFirst, names } from "../solidity/names.ts";
import { rangeCheck } from "./checks.ts";
import type { CodecContext } from "./context.ts";
import type { Accessor } from "./encoder.ts";

const advance = (n: number) => (n === 1 ? `++cursor;` : `cursor += ${n};`);

/**
 * Generates the reading side of fields: statements that move `cursor` past an encoded field,
 * validating it (`skip`), or that decode it into a target (`decode`).
 */
export class FieldReader {
  private readonly ctx: CodecContext;

  constructor(ctx: CodecContext) {
    this.ctx = ctx;
  }

  /** Statements that move `cursor` past one encoded field in `data`, validating it. */
  skip(f: Field): string[] {
    const { imp } = this.ctx;
    const payloadErr = this.ctx.payloadError;
    const one = (k: Kind, field: Field): string[] => {
      switch (k.tag) {
        case "fixed": {
          const checks = rangeCheck(field, "v", payloadErr);
          if (field.nonZero)
            checks.push(`if (v == 0) ${revert(field.nonZero, payloadErr, "")}`);
          if (checks.length) {
            imp.lib(k.lib);
            return [
              `{`,
              `${k.sol} v = ${k.lib.name}.decodeAt(data, cursor);`,
              ...checks,
              `}`,
              advance(k.size),
            ];
          }
          if (k.sol === "bool") {
            // Reads the value so that bytes other than 0x00 and 0x01 are rejected.
            imp.lib(k.lib);
            return [`Bool.decodeAt(data, cursor);`, `++cursor;`];
          }
          return [advance(k.size)];
        }
        case "compact":
          return this.skipCompact(k, field);
        case "bytes": {
          imp.lib(LIBS.Bytes);
          if (!k.max) return [`cursor += Bytes.encodedSizeAt(data, cursor);`];
          imp.lib(LIBS.Compact);
          imp.constant(k.max);
          // Decodes the length once; the bounds check is the one `Bytes.encodedSizeAt` makes.
          return [
            `{`,
            `(uint256 length, uint256 n) = Compact.decodeAt(data, cursor);`,
            `if (length > ${k.max.constant.name}) ${revert(k.max.error, payloadErr, "length")}`,
            `cursor += n + length;`,
            `}`,
            `if (cursor > data.length) revert Bytes.InvalidBytesLength();`,
          ];
        }
        case "list":
          return this.list(k, "data", undefined);
        case "ref":
          imp.codec(k.model);
          return [
            `cursor += ${names.codec(k.model)}.encodedSizeAt(data, cursor);`,
          ];
        case "recursive":
          return this.skipRecursive(k.model.cfg.name);
        case "option": {
          imp.lib(LIBS.Bool);
          return [
            `if (Bool.decodeAt(data, cursor)) {`,
            `++cursor;`,
            ...one(k.inner, field),
            `} else {`,
            `++cursor;`,
            `}`,
          ];
        }
        case "tuple":
          return k.items.flatMap((i) => one(i.kind, i));
      }
    };
    return one(f.kind, f);
  }

  private skipCompact(k: Extract<Kind, { tag: "compact" }>, field: Field) {
    const { imp } = this.ctx;
    const payloadErr = this.ctx.payloadError;
    imp.lib(LIBS.Compact);
    const checks = field.nonZero
      ? [`if (v == 0) ${revert(field.nonZero, payloadErr, "")}`]
      : [];
    const ranged = field.min !== undefined || field.max !== undefined;
    if (k.bits === 256 && !checks.length && !ranged)
      return [`cursor += Compact.encodedSizeAt(data, cursor);`];
    // Sizes without decoding: canonical form and range are checked on the bytes. Zero has one canonical
    // encoding, the byte 0x00.
    if (k.bits >= 32 && k.bits < 256 && !ranged) {
      if (!checks.length)
        return [
          `cursor += Compact.encodedSizeAtBounded(data, cursor, ${k.bits / 8});`,
        ];
      return [
        `{`,
        `uint256 n = Compact.encodedSizeAtBounded(data, cursor, ${k.bits / 8});`,
        `if (n == 1 && data[cursor] == 0) ${revert(field.nonZero!, payloadErr, "")}`,
        `cursor += n;`,
        `}`,
      ];
    }
    // Decodes so that values outside the field's range are rejected, as the reference decoder does.
    if (k.bits !== 256) imp.lib(LIBS.UnsignedUtils);
    return [
      `{`,
      `(uint256 v, uint256 n) = Compact.decodeAt(data, cursor);`,
      ...(k.bits === 256 ? [] : [`UnsignedUtils.toU${k.bits}(v);`]),
      ...rangeCheck(field, "v", payloadErr),
      ...checks,
      `cursor += n;`,
      `}`,
    ];
  }

  /** A nested container (`Xcm` in `Instruction`): sized one level deeper, adding to the count. */
  private skipRecursive(containerName: string): string[] {
    const { ctx } = this;
    if (!ctx.counting)
      throw new Error("recursive field outside a nesting item");
    const fn = `_${lowerFirst(containerName)}SizeAndCountAt`;
    const total = ctx.limits.get(ctx.model.nesting!.rule.maxTotal!);
    ctx.imp.constant(total);
    return [
      `{`,
      `(uint256 nestedSize, uint256 nestedCount) = ${fn}(data, cursor, depth + 1);`,
      `cursor += nestedSize;`,
      `count += nestedCount;`,
      // The nested program is within the limit, but with this instruction the total may not be.
      `if (count > ${total.constant.name}) ${revert(total.error, ctx.payloadError, "count")}`,
      `}`,
    ];
  }

  /**
   * Statements for a list at `cursor` in `src`. With `target`, decodes the items into it;
   * otherwise only moves `cursor` past the list, validating it.
   */
  private list(k: ListKind, src: string, target: string | undefined): string[] {
    const { imp } = this.ctx;
    const item = k.item;
    const itemType = item.cfg.name;
    const itemCodec = names.codec(item);
    imp.lib(LIBS.Compact);
    imp.codec(item);
    const payloadErr = this.ctx.payloadError;
    const out = [
      `{`,
      `(uint256 length, uint256 n) = Compact.decodeAt(${src}, cursor);`,
    ];
    if (k.max) {
      imp.constant(k.max);
      out.push(
        `if (length > ${k.max.constant.name}) ${revert(k.max.error, payloadErr, "length")}`,
      );
    }
    out.push(`cursor += n;`);
    let orderCheck: (prev: string, next: string) => string[] = () => [];
    if (k.ordered) {
      const hook = k.ordered.hook!;
      imp.add(k.ordered.hookFile!, hook.split(".")[0]);
      const e = parseError(k.ordered.error!);
      orderCheck = (prev, next) => [
        `if (i != 0 && !${hook}(${prev}, ${next})) ${revert(e, "", "i")}`,
      ];
    }
    if (target) {
      imp.model(item);
      out.push(
        `${target} = new ${itemType}[](length);`,
        `for (uint256 i = 0; i < length; ++i) {`,
        `uint256 m;`,
        `(${target}[i], m) = ${itemCodec}.decodeAt(${src}, cursor);`,
        ...(k.ordered ? orderCheck(`${target}[i - 1]`, `${target}[i]`) : []),
        `cursor += m;`,
        `}`,
      );
    } else if (k.ordered) {
      imp.model(item);
      // Ordering needs the decoded items. A single item is always in order.
      out.push(
        `if (length == 1) {`,
        `cursor += ${itemCodec}.encodedSizeAt(${src}, cursor);`,
        `} else {`,
        `${itemType} memory previous;`,
        `for (uint256 i = 0; i < length; ++i) {`,
        `(${itemType} memory next, uint256 m) = ${itemCodec}.decodeAt(${src}, cursor);`,
        ...orderCheck("previous", "next"),
        `previous = next;`,
        `cursor += m;`,
        `}`,
        `}`,
      );
    } else {
      out.push(
        `for (uint256 i = 0; i < length; ++i) {`,
        `cursor += ${itemCodec}.encodedSizeAt(${src}, cursor);`,
        `}`,
      );
    }
    out.push(`}`);
    return out;
  }

  /** Statements that decode one field from `src` at `cursor` into `t(name)`, moving `cursor` past it. */
  decode(f: Field, src: string, t: Accessor): string[] {
    const { imp } = this.ctx;
    const payloadErr = this.ctx.payloadError;
    const one = (k: Kind, name: string, field: Field): string[] => {
      const target = t(name);
      switch (k.tag) {
        case "fixed": {
          imp.lib(k.lib);
          const checks = rangeCheck(field, target, payloadErr);
          if (field.nonZero)
            checks.push(
              `if (${target} == 0) ${revert(field.nonZero, payloadErr, "")}`,
            );
          return [
            `${target} = ${k.lib.name}.decodeAt(${src}, cursor);`,
            ...checks,
            advance(k.size),
          ];
        }
        case "compact": {
          imp.lib(LIBS.Compact);
          let value = "v";
          if (k.bits !== 256) {
            imp.lib(LIBS.UnsignedUtils);
            value = `UnsignedUtils.toU${k.bits}(v)`;
          }
          if (k.user) {
            imp.add(k.user.file, k.user.name);
            value = `${k.user.name}.wrap(${value})`;
          }
          const checks = field.nonZero
            ? [`if (v == 0) ${revert(field.nonZero, payloadErr, "")}`]
            : [];
          return [
            `{`,
            `(uint256 v, uint256 n) = Compact.decodeAt(${src}, cursor);`,
            ...rangeCheck(field, "v", payloadErr),
            ...checks,
            `${target} = ${value};`,
            `cursor += n;`,
            `}`,
          ];
        }
        case "bytes": {
          imp.lib(LIBS.Bytes);
          const out = [`{`];
          if (k.max) {
            // The limit comes before the bytes, as in `BoundedVec` and in sizing.
            imp.lib(LIBS.Compact);
            imp.constant(k.max);
            out.push(
              `(uint256 length, ) = Compact.decodeAt(${src}, cursor);`,
              `if (length > ${k.max.constant.name}) ${revert(k.max.error, payloadErr, "length")}`,
            );
          }
          out.push(
            `uint256 n;`,
            `(${target}, n) = Bytes.decodeAt(${src}, cursor);`,
            `cursor += n;`,
            `}`,
          );
          return out;
        }
        case "list":
          return this.list(k, src, target);
        case "ref":
          imp.codec(k.model);
          return [
            `{`,
            `uint256 n;`,
            `(${target}, n) = ${names.codec(k.model)}.decodeAt(${src}, cursor);`,
            `cursor += n;`,
            `}`,
          ];
        case "recursive":
          return [
            `(${target}, cursor) = _decode${k.model.cfg.name}At(${src}, cursor);`,
          ];
        case "option":
          imp.lib(LIBS.Bool);
          return [
            `${t(field.hasName!)} = Bool.decodeAt(${src}, cursor);`,
            `++cursor;`,
            `if (${t(field.hasName!)}) {`,
            ...one(k.inner, name, field),
            `}`,
          ];
        case "tuple":
          return k.items.flatMap((i) => one(i.kind, i.name, i));
      }
    };
    return one(f.kind, f.name, f);
  }
}
