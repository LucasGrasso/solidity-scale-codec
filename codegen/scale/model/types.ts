// The intermediate representation: what each runtime type looks like in Solidity, independent of
// how it is printed. Built by `ModelBuilder`, read by the emitters.
import type { ConstantConfig, TypeConfig } from "../inputs/config.ts";
import type { Rule } from "../inputs/rules.ts";

/** A library in `src/` that codes a value, e.g. `U32` in `src/Scale/Unsigned/U32.sol`. */
export type Lib = { name: string; file: string };
/** A Solidity error: `name(param)`, where `param` is e.g. `uint256 length` or absent. */
export type ErrorSpec = { name: string; param?: string };
/** A bound with its value, its Solidity constant and the error raised when it is exceeded. */
export type Limit = {
  constant: ConstantConfig;
  value: number;
  error?: ErrorSpec;
};
/** A Solidity user-defined value type, e.g. `QueryId`. */
export type UserType = { name: string; file: string };

/** How a value is represented and coded in Solidity. */
export type Kind =
  // Fixed-width value coded by one of the `src/Scale` libraries.
  | { tag: "fixed"; sol: string; lib: Lib; size: number }
  // Compact-encoded unsigned integer, narrowed to `sol` (or wrapped in `user`) on decode.
  | { tag: "compact"; sol: string; bits: number; user?: UserType }
  // `Vec<u8>`: `bytes` with a compact length prefix.
  | { tag: "bytes"; max?: Limit }
  // `Vec<T>`: `T[]` with a compact length prefix.
  | { tag: "list"; item: Model; max?: Limit; ordered?: Rule }
  // `Option<T>`: a presence flag plus the value.
  | { tag: "option"; inner: Kind }
  // A tuple, flattened into the enclosing struct. Only appears inside an `Option`.
  | { tag: "tuple"; items: Field[] }
  // Another runtime type with its own `X` / `XCodec` pair.
  | { tag: "ref"; model: Model }
  // A type that contains the enclosing one (`Xcm` inside `Instruction`), held as its encoding.
  | { tag: "recursive"; model: Model };

export type ListKind = Extract<Kind, { tag: "list" }>;

export type Field = {
  name: string;
  docs: string;
  kind: Kind;
  hasName?: string;
  min?: number;
  max?: number;
  nonZero?: ErrorSpec;
};

export type Variant = {
  name: string;
  index: number;
  docs: string;
  fields: Field[];
  params: string;
  helper: string;
  /** Placeholder for an index the runtime does not use. */
  reserved?: boolean;
};

/**
 * How a type is laid out in Solidity:
 * - `struct`: a composite, as a struct.
 * - `plain`: an enum without data, as a Solidity enum.
 * - `payload`: an enum with data, as `{variant, bytes payload}` with a params struct per variant.
 * - `counted`: an enum whose variant `k` holds `[T; k]` (`Junctions`), as `{count, T[] items}`.
 */
export type Repr = "struct" | "payload" | "plain" | "counted";

export type Nesting = { container: Model; rule: Rule };

export type Model = {
  path: string;
  cfg: TypeConfig;
  docs: string;
  repr: Repr;
  fields: Field[]; // struct
  variants: Variant[]; // payload, plain
  /** `boxed`: each `X<k>` holds its items behind an `Arc`, which adds a decoding level. */
  counted?: { item: Model; max: number; boxed: boolean }; // counted
  /** For the item type of a nesting list (`Instruction`): the container and its rule. */
  nesting?: Nesting;
};

/** Calls `visit` on a kind and on every kind inside it (option contents, tuple items). */
export function walkKind(k: Kind, visit: (k: Kind) => void) {
  visit(k);
  if (k.tag === "option") walkKind(k.inner, visit);
  if (k.tag === "tuple") k.items.forEach((i) => walkKind(i.kind, visit));
}

/** Every field of a model: its own, or those of all its variants. */
export const allFields = (m: Model): Field[] => [
  ...m.fields,
  ...m.variants.flatMap((v) => v.fields),
];
