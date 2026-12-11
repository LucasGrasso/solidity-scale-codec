import type { Field, Kind } from "../model/types.ts";

/** `if (value < min || value > max) revert error();` for a field with a range rule. */
export function rangeCheck(f: Field, value: string, error: string): string[] {
  const conds: string[] = [];
  if (f.min !== undefined) conds.push(`${value} < ${f.min}`);
  if (f.max !== undefined) conds.push(`${value} > ${f.max}`);
  return conds.length ? [`if (${conds.join(" || ")}) revert ${error}();`] : [];
}

/** Single bytes, byte arrays and addresses: `abi.encodePacked` gives their SCALE encoding. */
export const packsAsScale = (k: Kind) =>
  k.tag === "fixed" &&
  (["uint8", "bool", "address"].includes(k.sol) || /^bytes\d+$/.test(k.sol));

/**
 * Whether sizing a field moves `cursor` without reading the bytes (`cursor += 4`), so that nothing
 * has checked that they are in `data`. Every other step reverts on its own if `data` is too short.
 */
function bare(
  k: Kind,
  f: Pick<Field, "min" | "max" | "nonZero">,
  at: "first" | "last",
): boolean {
  if (k.tag === "fixed")
    return (
      f.min === undefined &&
      f.max === undefined &&
      !f.nonZero &&
      k.sol !== "bool"
    );
  if (k.tag === "option") return at === "last" && bare(k.inner, f, at);
  if (k.tag === "tuple") {
    const item = at === "first" ? k.items[0] : k.items.at(-1)!;
    return bare(item.kind, item, at);
  }
  return false;
}

/** Whether sizing `fields` starts without reading `data`, so a bounds check must come first. */
export const startsBare = (fields: Field[]) =>
  fields.length > 0 && bare(fields[0].kind, fields[0], "first");
/** Whether sizing `fields` ends without reading `data`, so a bounds check must come last. */
export const endsBare = (fields: Field[]) =>
  fields.length > 0 && bare(fields.at(-1)!.kind, fields.at(-1)!, "last");
