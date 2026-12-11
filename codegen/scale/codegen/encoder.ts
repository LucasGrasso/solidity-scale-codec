import type { Field, Kind } from "../model/types.ts";
import { parseError, revert, type ErrorSet } from "../solidity/errors.ts";
import type { Imports } from "../solidity/imports.ts";
import { LIBS } from "../solidity/libs.ts";
import { names } from "../solidity/names.ts";
import { packsAsScale, rangeCheck } from "./checks.ts";

/** Reads a field or flag by name, e.g. `n => \`params.${n}\``. */
export type Accessor = (name: string) => string;

/** Generates the encoding side of fields: checks before encoding, and the encoding expression. */
export class FieldEncoder {
  private readonly imp: Imports;
  private readonly payloadError: string;

  constructor(imp: Imports, payloadError: string) {
    this.imp = imp;
    this.payloadError = payloadError;
  }

  /** Statements that check a field before encoding it. */
  checks(f: Field, v: Accessor): string[] {
    const one = (k: Kind, name: string, field: Field): string[] => {
      const value = v(name);
      const out: string[] = [];
      out.push(...rangeCheck(field, value, this.payloadError));
      if (field.nonZero && (k.tag === "fixed" || k.tag === "compact"))
        out.push(
          `if (${value} == 0) ${revert(field.nonZero, this.payloadError, "")}`,
        );
      if ((k.tag === "list" || k.tag === "bytes") && k.max) {
        this.imp.constant(k.max);
        out.push(
          `if (${value}.length > ${k.max.constant.name}) ${revert(k.max.error, this.payloadError, `${value}.length`)}`,
        );
      }
      // Encode only what decoding accepts: an ordered list must already be in order.
      if (k.tag === "list" && k.ordered) {
        const hook = k.ordered.hook!;
        this.imp.add(k.ordered.hookFile!, hook.split(".")[0]);
        const e = parseError(k.ordered.error!);
        out.push(
          `for (uint256 i = 1; i < ${value}.length; ++i) {`,
          `if (!${hook}(${value}[i - 1], ${value}[i])) ${revert(e, this.payloadError, "i")}`,
          `}`,
        );
      }
      // Even an empty program encodes to one byte.
      if (k.tag === "recursive")
        out.push(`if (${value}.length == 0) revert ${this.payloadError}();`);
      if (k.tag === "option") {
        const inner = one(k.inner, name, field);
        if (inner.length)
          out.push(`if (${v(field.hasName!)}) {`, ...inner, `}`);
      }
      if (k.tag === "tuple")
        out.push(...k.items.flatMap((i) => one(i.kind, i.name, i)));
      return out;
    };
    return one(f.kind, f.name, f);
  }

  /** An expression for the SCALE encoding of a field. */
  expr(f: Field, v: Accessor): string {
    const imp = this.imp;
    const one = (k: Kind, name: string): string => {
      const value = v(name);
      switch (k.tag) {
        case "fixed":
          if (packsAsScale(k)) return value;
          imp.lib(k.lib);
          return `${k.lib.name}.encode(${value})`;
        case "compact":
          imp.lib(LIBS.Compact);
          return `Compact.encode(${k.user ? `${k.user.name}.unwrap(${value})` : value})`;
        case "bytes":
          imp.lib(LIBS.Bytes);
          return `Bytes.encode(${value})`;
        case "recursive":
          return value;
        case "list":
          imp.codec(k.item);
          return `${names.codec(k.item)}.encodeArray(${value})`;
        case "ref":
          imp.codec(k.model);
          return `${names.codec(k.model)}.encode(${value})`;
        case "option":
          return `(${v(f.hasName!)} ? abi.encodePacked(hex"01", ${one(k.inner, name)}) : bytes(hex"00"))`;
        case "tuple":
          return `abi.encodePacked(${k.items.map((i) => one(i.kind, i.name)).join(", ")})`;
      }
    };
    return one(f.kind, f.name);
  }

  /** An expression for the concatenated encodings of `fields`. */
  fields(fields: Field[], v: Accessor): string {
    const parts = fields.map((f) => this.expr(f, v));
    if (parts.length === 0) return `""`;
    if (parts.length === 1 && !packsAsScale(fields[0].kind)) return parts[0];
    return `abi.encodePacked(${parts.join(", ")})`;
  }
}

/** Declares the errors that a field's rules raise when sizing or decoding it. */
export function addFieldErrors(
  f: Field,
  errors: ErrorSet,
  payloadError: string,
) {
  const one = (k: Kind, field: Field) => {
    if (field.min !== undefined || field.max !== undefined)
      errors.add(undefined, payloadError);
    if (field.nonZero) errors.add(field.nonZero);
    if ((k.tag === "list" || k.tag === "bytes") && k.max)
      errors.add(k.max.error, payloadError);
    if (k.tag === "list" && k.ordered) errors.add(parseError(k.ordered.error!));
    if (k.tag === "recursive") errors.add(undefined, payloadError);
    if (k.tag === "option") one(k.inner, field);
    if (k.tag === "tuple") k.items.forEach((i) => one(i.kind, i));
  };
  one(f.kind, f);
}
