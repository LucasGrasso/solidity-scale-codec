// Generates SCALE codecs for runtime types from pinned runtime metadata, the way PAPI
// generates descriptors, but emitting Solidity.
//
//   metadata.scale ─┐
//   limits.json ────┼─> type models (IR) ─> Solidity: `X.sol` + `XCodec.sol` per type, `Constants.sol`
//   rules.json ─────┤
//   config.json ────┘
//
// - The metadata gives the layout: fields, variants and their indices, compact, options, lists,
//   and the name of the limit of each bounded field (`BoundedVec<u8, MaxPalletNameLen>`).
// - `limits.json` gives the values of those limits. `rust-encoder` prints it from `staging-xcm`.
// - `rules.json` holds the decoding rules that metadata cannot express, each citing its source.
// - `config.json` only holds naming and docs: names for unnamed fields, Solidity types, docs.
// - `extras/<Type>.sol` holds handwritten convenience functions, appended to the generated `<Type>.sol`.
//
// Usage: node codegen/xcm/generate.ts
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "fs";
import path, { dirname } from "path";
import { fileURLToPath } from "url";
import {
  decAnyMetadata,
  unifyMetadata,
} from "@polkadot-api/substrate-bindings";
import * as prettier from "prettier";
// @ts-expect-error -- the plugin ships no type declarations.
import solidityPlugin from "prettier-plugin-solidity";

const __dirname = dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "../..");
const readJson = (file: string) =>
  JSON.parse(readFileSync(path.join(__dirname, file), "utf-8"));

// ================================================================ inputs

type FieldConfig = {
  /** Solidity name, when it differs from the camel-cased metadata name. */
  name?: string;
  /** For an `Option`: the name of its presence flag. Defaults to `has<Name>`. */
  hasName?: string;
  /** For an `Option` of a tuple: the names of the tuple's items. */
  tuple?: string[];
  /** Represent a `[u8; 20]` as an `address`. */
  solidity?: "address";
  docs?: string;
};
type VariantConfig = {
  docs?: string;
  /** Name of the params struct, when `<Variant>Params` would clash with another type's. */
  params?: string;
  /** Name of the codec's decoding helper, when not `as<Variant>`. */
  helper?: string;
  fields?: Record<string, FieldConfig>;
};
type TypeConfig = {
  name: string;
  dir: string;
  generate?: boolean;
  /** Represent the type by its only field (e.g. `DoubleEncoded` as `bytes`). */
  inline?: boolean;
  /** For a struct: name of a positional constructor function. */
  structConstructor?: string;
  /** For an enum with data: build fieldless variants with `unit(UnitParams)` instead of one function each. */
  unitConstructor?: boolean;
  docs?: string;
  fields?: Record<string, FieldConfig>;
  variants?: Record<string, VariantConfig>;
};
type ConstantConfig = {
  name: string;
  type: string;
  file: string;
  docs: string;
};
type UserTypeConfig = { file: string; underlying: string };
type Config = {
  metadata: string;
  constants: Record<string, ConstantConfig>;
  userTypes: Record<string, UserTypeConfig>;
  types: Record<string, TypeConfig>;
};
type Rule = {
  type: string;
  variant?: string;
  field?: string;
  rule: "nonZero" | "maxLength" | "ordered" | "nesting" | "range" | "boxed";
  limit?: string;
  min?: number;
  max?: number;
  hook?: string;
  hookFile?: string;
  error?: string;
  maxDepth?: string;
  depthError?: string;
  maxTotal?: string;
  source: string;
};
type Rules = { limitErrors: Record<string, string>; rules: Rule[] };

const config: Config = readJson("config.json");
const rules: Rules = readJson("rules.json");

// Required keys of each rule, checked on load so that a missing key fails here and not in the output.
const RULE_KEYS: Record<Rule["rule"], (keyof Rule)[]> = {
  nonZero: ["field", "error"],
  maxLength: ["field", "limit"],
  ordered: ["field", "hook", "hookFile", "error"],
  nesting: ["field", "maxDepth", "depthError", "maxTotal"],
  range: ["field"],
  boxed: [],
};
for (const r of rules.rules) {
  const required = RULE_KEYS[r.rule];
  if (!required)
    throw new Error(`rules.json: unknown rule "${r.rule}" on ${r.type}`);
  for (const key of ["type", "source", ...required] as (keyof Rule)[])
    if (r[key] === undefined)
      throw new Error(
        `rules.json: the ${r.rule} rule on ${r.type} needs "${key}"`,
      );
  if (r.rule === "range" && r.min === undefined && r.max === undefined)
    throw new Error(
      `rules.json: the range rule on ${r.type} needs "min" or "max"`,
    );
}

/**
 * Every rule, limit error and config entry must apply to something: a typo, or a field renamed in
 * newer metadata, would otherwise drop a check without any error. Checked after the models are built.
 */
const used = new Set<unknown>();
const use = <T>(x: T): T => {
  used.add(x);
  return x;
};
const limits: Record<string, number> = readJson("limits.json");

type RawField = {
  name?: string;
  type: number;
  typeName?: string;
  docs: string[];
};
type RawVariant = {
  name: string;
  fields: RawField[];
  index: number;
  docs: string[];
};
type RawType = {
  id: number;
  path: string[];
  params: { name: string; type?: number }[];
  def: { tag: string; value: any };
  docs: string[];
};

const metadata = unifyMetadata(
  decAnyMetadata(readFileSync(path.join(__dirname, config.metadata))),
);
const lookup = metadata.lookup as unknown as RawType[];
const pathOf = (t: RawType) => t.path.join("::");
const typesByPath = new Map<string, RawType>();
for (const t of lookup) if (t.path.length) typesByPath.set(pathOf(t), t);

// ================================================================ IR

type Lib = { name: string; file: string };
type ErrorSpec = { name: string; param?: string };
type Limit = { constant: ConstantConfig; value: number; error?: ErrorSpec };
type UserType = { name: string; file: string };

/** How a value is represented and coded in Solidity. */
type Kind =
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

type Field = {
  name: string;
  docs: string;
  kind: Kind;
  hasName?: string;
  min?: number;
  max?: number;
  nonZero?: ErrorSpec;
};
type Variant = {
  name: string;
  index: number;
  docs: string;
  fields: Field[];
  params: string;
  helper: string;
  /** Placeholder for an index the runtime does not use. */
  reserved?: boolean;
};

type Model = {
  path: string;
  cfg: TypeConfig;
  docs: string;
  repr: "struct" | "payload" | "plain" | "counted";
  fields: Field[]; // struct
  variants: Variant[]; // payload, plain
  /** `boxed`: each `X<k>` holds its items behind an `Arc`, which adds a decoding level. */
  counted?: { item: Model; max: number; boxed: boolean }; // counted
  /** For the item type of a nesting list (`Instruction`): the container and its rule. */
  nesting?: { container: Model; rule: Rule };
};

const models = new Map<string, Model>();
const pendingNesting = new Map<string, NonNullable<Model["nesting"]>>();

const camel = (s: string) =>
  s.replace(/_([a-z0-9])/g, (_, c) => c.toUpperCase());
const lowerFirst = (s: string) => s[0].toLowerCase() + s.slice(1);
const upperFirst = (s: string) => s[0].toUpperCase() + s.slice(1);
const docsOf = (lines: string[] | undefined) => (lines ?? []).join(" ").trim();
/** Function names that are Solidity keywords get a trailing underscore (`null_`). */
const safeName = (s: string) => (s === "null" ? `${s}_` : s);

function parseError(spec: string): ErrorSpec {
  const m = /^(\w+)\(((?:\w+ \w+)?)\)$/.exec(spec);
  if (!m) throw new Error(`bad error spec: ${spec}`);
  return { name: m[1], param: m[2] || undefined };
}

function limit(name: string): Limit {
  const value = limits[name];
  const constant = config.constants[name];
  if (value === undefined)
    throw new Error(`limit ${name} is not in limits.json`);
  if (!constant)
    throw new Error(`limit ${name} has no entry in config.json "constants"`);
  const error = rules.limitErrors[name];
  if (error) use(`limitErrors.${name}`);
  return { constant, value, error: error ? parseError(error) : undefined };
}

function rulesFor(
  typePath: string,
  variant: string | undefined,
  field: string,
) {
  return rules.rules
    .filter(
      (r) => r.type === typePath && r.variant === variant && r.field === field,
    )
    .map(use);
}

const lib = (name: string, file: string): Lib => ({ name, file });
const LIBS = {
  Compact: lib("Compact", "src/Scale/Compact/Compact.sol"),
  Bool: lib("Bool", "src/Scale/Bool/Bool.sol"),
  Bytes: lib("Bytes", "src/Scale/Bytes/Bytes.sol"),
  Address: lib("Address", "src/Scale/Address/Address.sol"),
  UnsignedUtils: lib("UnsignedUtils", "src/Utils/UnsignedUtils.sol"),
  BytesUtils: lib("BytesUtils", "src/Utils/BytesUtils.sol"),
};
const BYTES_N = [2, 4, 8, 16, 32];

/** The limit named in a field's Rust type, e.g. `MaxPalletNameLen` in `BoundedVec<u8, MaxPalletNameLen>`. */
const boundOf = (typeName: string | undefined) =>
  /BoundedVec<.*,\s*(\w+)>$/.exec(typeName ?? "")?.[1];

function kindOf(
  typeId: number,
  fc: FieldConfig,
  where: string,
  ctx: { typeName?: string; nestingItem?: Model },
): Kind {
  const t = lookup[typeId];
  const def = t.def;
  const p = pathOf(t);
  if (fc.solidity === "address") {
    if (def.tag !== "array" || def.value.len !== 20)
      throw new Error(`${where}: "address" needs a [u8; 20] field`);
    return { tag: "fixed", sol: "address", lib: LIBS.Address, size: 20 };
  }
  if (p === "Option") {
    const inner = kindOf(t.params[0].type!, fc, where, {
      nestingItem: ctx.nestingItem,
    });
    if (inner.tag === "tuple" && !fc.tuple)
      throw new Error(`${where}: name the tuple's items with "tuple"`);
    return { tag: "option", inner };
  }
  if (p === "bounded_collections::bounded_vec::BoundedVec") {
    const bound = boundOf(ctx.typeName);
    const inner = kindOf(def.value[0].type, fc, where, {});
    if (!bound)
      throw new Error(`${where}: no bound in type name ${ctx.typeName}`);
    if (inner.tag !== "bytes" && inner.tag !== "list")
      throw new Error(`${where}: unexpected BoundedVec contents`);
    return { ...inner, max: limit(bound) };
  }
  if (t.path.length) {
    const cfg = config.types[p];
    if (!cfg)
      throw new Error(`${where}: unmapped type ${p}. Add it to config.json.`);
    if (cfg.inline) {
      use(`types.${p}`);
      if (def.tag !== "composite" || def.value.length !== 1)
        throw new Error(`${p}: only single-field structs can be inlined`);
      return kindOf(def.value[0].type, {}, where, {
        typeName: def.value[0].typeName,
      });
    }
    const model = modelOf(p);
    // A field holding the container of a nesting list is the recursion's back edge.
    if (ctx.nestingItem?.nesting?.container === model)
      return { tag: "recursive", model };
    return { tag: "ref", model };
  }
  switch (def.tag) {
    case "primitive": {
      const prim: string = def.value.tag;
      if (prim === "bool")
        return { tag: "fixed", sol: "bool", lib: LIBS.Bool, size: 1 };
      const m = /^([ui])(\d+)$/.exec(prim);
      if (m) {
        const bits = Number(m[2]);
        const name = `${m[1] === "u" ? "U" : "I"}${bits}`;
        const dir = m[1] === "u" ? "Unsigned" : "Signed";
        return {
          tag: "fixed",
          sol: `${m[1] === "u" ? "uint" : "int"}${bits}`,
          lib: lib(name, `src/Scale/${dir}/${name}.sol`),
          size: bits / 8,
        };
      }
      break;
    }
    case "compact": {
      const inner = lookup[def.value].def;
      const m =
        inner.tag === "primitive" ? /^u(\d+)$/.exec(inner.value.tag) : null;
      if (m) {
        const user = config.userTypes[ctx.typeName ?? ""];
        if (user) use(`userTypes.${ctx.typeName}`);
        if (user && user.underlying !== `uint${m[1]}`)
          throw new Error(`${where}: ${ctx.typeName} is not a uint${m[1]}`);
        return {
          tag: "compact",
          sol: user ? ctx.typeName! : `uint${m[1]}`,
          bits: Number(m[1]),
          user: user ? { name: ctx.typeName!, file: user.file } : undefined,
        };
      }
      break;
    }
    case "array": {
      const elem = lookup[def.value.type].def;
      const len: number = def.value.len;
      if (
        elem.tag === "primitive" &&
        elem.value.tag === "u8" &&
        BYTES_N.includes(len)
      ) {
        const name = `Bytes${len}`;
        return {
          tag: "fixed",
          sol: `bytes${len}`,
          lib: lib(name, `src/Scale/Bytes/${name}.sol`),
          size: len,
        };
      }
      break;
    }
    case "sequence": {
      const elem = lookup[def.value];
      if (elem.def.tag === "primitive" && elem.def.value.tag === "u8")
        return { tag: "bytes" };
      const item = kindOf(def.value, {}, where, {});
      if (item.tag !== "ref")
        throw new Error(`${where}: lists of ${item.tag} are not supported`);
      return { tag: "list", item: item.model };
    }
    case "tuple": {
      const names = fc.tuple ?? [];
      const items = (def.value as number[]).map((id, i) => ({
        name: names[i] ?? `item${i}`,
        docs: "",
        kind: kindOf(id, {}, `${where}.${i}`, { nestingItem: ctx.nestingItem }),
      }));
      return { tag: "tuple", items };
    }
  }
  throw new Error(`${where}: unsupported type ${JSON.stringify(def)}`);
}

function fieldsOf(
  typePath: string,
  variant: string | undefined,
  raw: RawField[],
  cfgs: Record<string, FieldConfig> | undefined,
  where: string,
  nestingItem?: Model,
): Field[] {
  const keys = raw.map((f, i) => f.name ?? String(i));
  for (const key of Object.keys(cfgs ?? {}))
    if (!keys.includes(key))
      throw new Error(
        `config.json: ${where} has no field "${key}" (fields: ${keys.join(", ")})`,
      );
  return raw.map((f, i) => {
    const key = f.name ?? String(i);
    const fc = cfgs?.[key] ?? {};
    const name =
      fc.name ??
      (f.name ? camel(f.name) : raw.length === 1 ? "value" : `field${i}`);
    let kind = kindOf(f.type, fc, `${where}.${key}`, {
      typeName: f.typeName,
      nestingItem,
    });
    const field: Field = { name, docs: fc.docs ?? docsOf(f.docs), kind };
    if (kind.tag === "option")
      field.hasName = fc.hasName ?? `has${upperFirst(name)}`;
    // Items of a tuple take their rules from `<field>.<index>`, e.g. "0.1".
    const tuple =
      kind.tag === "tuple"
        ? kind
        : kind.tag === "option" && kind.inner.tag === "tuple"
          ? kind.inner
          : undefined;
    tuple?.items.forEach((item, j) => {
      for (const r of rulesFor(typePath, variant, `${key}.${j}`)) {
        if (r.rule === "range") Object.assign(item, { min: r.min, max: r.max });
        else if (r.rule === "nonZero") item.nonZero = parseError(r.error!);
        else
          throw new Error(
            `${where}.${key}.${j}: ${r.rule} is not supported on tuple items`,
          );
      }
    });
    for (const r of rulesFor(typePath, variant, key)) {
      if (tuple && (r.rule === "range" || r.rule === "nonZero"))
        throw new Error(
          `${where}.${key}: put the ${r.rule} rule on a tuple item, e.g. "${key}.0"`,
        );
      if (r.rule === "range") Object.assign(field, { min: r.min, max: r.max });
      else if (r.rule === "nonZero") field.nonZero = parseError(r.error!);
      else if (r.rule === "maxLength") {
        if (kind.tag !== "list" && kind.tag !== "bytes")
          throw new Error(`${where}.${key}: maxLength needs a list`);
        kind = { ...kind, max: limit(r.limit!) };
      } else if (r.rule === "ordered") {
        if (kind.tag !== "list")
          throw new Error(`${where}.${key}: ordered needs a list`);
        kind = { ...kind, ordered: r };
      } else if (r.rule !== "nesting")
        throw new Error(`unknown rule ${r.rule}`);
      field.kind = kind;
    }
    return field;
  });
}

/** Whether variant `k` of an enum holds `[T; k]`: `Junctions` is `Here | X1([Junction; 1]) | …`. */
function countedItem(
  variants: RawVariant[],
): { item: number; max: number } | undefined {
  let item: number | undefined;
  if (variants.some((v, i) => v.index !== i)) return undefined;
  for (const v of variants) {
    if (v.index === 0) {
      if (v.fields.length) return undefined;
      continue;
    }
    const def =
      v.fields.length === 1 ? lookup[v.fields[0].type].def : undefined;
    if (def?.tag !== "array" || def.value.len !== v.index) return undefined;
    if (item !== undefined && item !== def.value.type) return undefined;
    item = def.value.type;
  }
  return item === undefined ? undefined : { item, max: variants.length - 1 };
}

function modelOf(typePath: string): Model {
  const existing = models.get(typePath);
  if (existing) return existing;
  const t = typesByPath.get(typePath);
  if (!t) throw new Error(`${typePath} is not in ${config.metadata}`);
  const cfg = config.types[typePath];
  if (!cfg)
    throw new Error(`unmapped type ${typePath}. Add it to config.json.`);
  const model: Model = {
    path: typePath,
    cfg,
    docs: cfg.docs ?? docsOf(t.docs),
    repr: "struct",
    fields: [],
    variants: [],
    nesting: pendingNesting.get(typePath),
  };
  models.set(typePath, model);
  use(`types.${typePath}`);
  if (t.def.tag === "variant") {
    const names = (t.def.value as RawVariant[]).map((v) => v.name);
    for (const key of Object.keys(cfg.variants ?? {}))
      if (!names.includes(key))
        throw new Error(`config.json: ${cfg.name} has no variant "${key}"`);
  } else if (cfg.variants)
    throw new Error(`config.json: ${cfg.name} is not an enum`);
  const boxed = rules.rules.find(
    (r) => r.type === typePath && r.rule === "boxed",
  );

  if (t.def.tag === "composite") {
    const nesting = rules.rules.find(
      (r) => r.type === typePath && r.rule === "nesting",
    );
    if (nesting) use(nesting);
    if (nesting) {
      // Mark the item type before building it, so that its fields of this type become back edges.
      const seq = lookup[t.def.value[0].type];
      const itemPath = pathOf(lookup[seq.def.value]);
      const info = { container: model, rule: nesting };
      pendingNesting.set(itemPath, info);
      const built = models.get(itemPath);
      if (built) built.nesting = info;
    }
    model.fields = fieldsOf(
      typePath,
      undefined,
      t.def.value,
      cfg.fields,
      cfg.name,
    );
  } else if (t.def.tag === "variant") {
    const raw = (t.def.value as RawVariant[])
      .slice()
      .sort((a, b) => a.index - b.index);
    const counted = countedItem(raw);
    if (counted) {
      model.repr = "counted";
      const item = kindOf(counted.item, {}, cfg.name, {});
      if (item.tag !== "ref")
        throw new Error(`${typePath}: counted items must be types`);
      model.counted = {
        item: item.model,
        max: counted.max,
        boxed: !!(boxed && use(boxed)),
      };
    } else {
      model.repr = raw.every((v) => v.fields.length === 0)
        ? "plain"
        : "payload";
      const byIndex = new Map(raw.map((v) => [v.index, v]));
      const last = raw.at(-1)!.index;
      for (let i = 0; i <= last; i++) {
        const v = byIndex.get(i);
        if (!v) {
          // Solidity enum members are numbered from 0 without gaps: fill unused indices.
          model.variants.push({
            name: `_Reserved${i}`,
            index: i,
            docs: "Reserved. Do not use.",
            fields: [],
            params: "",
            helper: "",
            reserved: true,
          });
          continue;
        }
        const vc = cfg.variants?.[v.name] ?? {};
        model.variants.push({
          name: v.name,
          index: i,
          docs: vc.docs ?? docsOf(v.docs),
          params: vc.params ?? `${v.name}Params`,
          helper: vc.helper ?? `as${v.name}`,
          fields: [],
        });
      }
      // Fields last: they may refer back to this type through a recursion.
      for (const variant of model.variants) {
        const v = byIndex.get(variant.index);
        if (!v) continue;
        const vc = cfg.variants?.[v.name] ?? {};
        variant.fields = fieldsOf(
          typePath,
          v.name,
          v.fields,
          vc.fields,
          `${cfg.name}::${v.name}`,
          model,
        );
      }
    }
  } else {
    throw new Error(`${typePath}: unsupported definition ${t.def.tag}`);
  }
  return model;
}

// ================================================================ Solidity helpers

/** Collects the imports of a generated file. */
class Imports {
  private entries = new Map<string, Set<string>>();
  private fromDir: string;
  private self: string;
  constructor(fromDir: string, self: string) {
    this.fromDir = fromDir;
    this.self = self;
  }
  add(file: string, ...names: string[]) {
    if (file === this.self) return;
    const set = this.entries.get(file) ?? new Set<string>();
    names.forEach((n) => set.add(n));
    this.entries.set(file, set);
  }
  lib(l: Lib) {
    this.add(l.file, l.name);
  }
  model(m: Model) {
    this.add(typeFile(m), m.cfg.name);
  }
  codec(m: Model) {
    this.add(codecFile(m), codecName(m));
  }
  constant(l: Limit) {
    this.add(l.constant.file, l.constant.name);
  }
  render(): string {
    return [...this.entries]
      .map(([file, names]) => {
        let rel = path.relative(this.fromDir, file);
        if (!rel.startsWith(".")) rel = `./${rel}`;
        return `import {${[...names].join(", ")}} from "${rel}";`;
      })
      .join("\n");
  }
}

const typeFile = (m: Model) => `${m.cfg.dir}/${m.cfg.name}.sol`;
const codecFile = (m: Model) => `${m.cfg.dir}/${m.cfg.name}Codec.sol`;
const codecName = (m: Model) => `${m.cfg.name}Codec`;
const variantEnum = (m: Model) =>
  m.repr === "plain" ? m.cfg.name : `${m.cfg.name}Variant`;
const err = {
  length: (m: Model) => `Invalid${m.cfg.name}Length`,
  variant: (m: Model) => `Invalid${m.cfg.name}Variant`,
  payload: (m: Model) => `Invalid${m.cfg.name}Payload`,
  count: (m: Model) => `Invalid${m.cfg.name}Count`,
};
const revert = (e: ErrorSpec | undefined, fallback: string, arg: string) =>
  e ? `revert ${e.name}(${e.param ? arg : ""});` : `revert ${fallback}();`;

/** Error declarations, deduplicated. */
class Errors {
  private set = new Map<string, string>();
  add(e: ErrorSpec | undefined, fallback?: string) {
    if (e) this.set.set(e.name, `error ${e.name}(${e.param ?? ""});`);
    else if (fallback) this.set.set(fallback, `error ${fallback}();`);
  }
  addRaw(name: string, decl: string) {
    this.set.set(name, decl);
  }
  render() {
    return [...this.set.values()].join("\n");
  }
}

/** Solidity declarations of a field: options add a presence flag, tuples flatten. */
function declare(f: Field, location: "" | " memory", imp: Imports): string[] {
  const one = (k: Kind, name: string): string[] => {
    switch (k.tag) {
      case "fixed":
        return [`${k.sol} ${name}`];
      case "compact":
        if (k.user) imp.add(k.user.file, k.user.name);
        return [`${k.sol} ${name}`];
      case "bytes":
      case "recursive":
        return [`bytes${location} ${name}`];
      case "list":
        imp.model(k.item);
        return [`${k.item.cfg.name}[]${location} ${name}`];
      case "ref":
        imp.model(k.model);
        return [
          `${k.model.cfg.name}${k.model.repr === "plain" ? "" : location} ${name}`,
        ];
      case "option":
        return [`bool ${f.hasName}`, ...one(k.inner, name)];
      case "tuple":
        return k.items.flatMap((i) => one(i.kind, i.name));
    }
  };
  return one(f.kind, f.name);
}

function fieldDocs(f: Field): string[] {
  const docs = f.docs || `The \`${f.name}\` field.`;
  const lines: string[] = [];
  const one = (k: Kind, name: string, d: string) => {
    if (k.tag === "option") {
      lines.push(
        `Whether \`${name}\` is present. If false, the value is ignored.`,
      );
      one(k.inner, name, `${d} Only meaningful if \`${f.hasName}\` is true.`);
    } else if (k.tag === "tuple") {
      k.items.forEach((i) => one(i.kind, i.name, `${d} (\`${i.name}\`)`));
    } else if (k.tag === "recursive") {
      lines.push(`${d} Held as its SCALE encoding.`);
    } else lines.push(d);
  };
  one(f.kind, f.name, docs);
  return lines;
}

function structDecl(
  name: string,
  docs: string,
  fields: Field[],
  imp: Imports,
): string {
  const lines = docs ? [`/// @notice ${docs}`] : [];
  lines.push(`struct ${name} {`);
  for (const f of fields) {
    const decls = declare(f, "", imp);
    const docLines = fieldDocs(f);
    decls.forEach((d, i) =>
      lines.push(`/// @custom:property ${docLines[i]}`, `${d};`),
    );
  }
  lines.push(`}`);
  return lines.join("\n");
}

// ---------------------------------------------------------------- encoding

function rangeCheck(f: Field, value: string, error: string): string[] {
  const conds: string[] = [];
  if (f.min !== undefined) conds.push(`${value} < ${f.min}`);
  if (f.max !== undefined) conds.push(`${value} > ${f.max}`);
  return conds.length ? [`if (${conds.join(" || ")}) revert ${error}();`] : [];
}

/** Statements that check a field before encoding it. */
function encodeChecks(
  f: Field,
  v: (n: string) => string,
  payloadErr: string,
  imp: Imports,
): string[] {
  const one = (k: Kind, name: string, field: Field): string[] => {
    const value = v(name);
    const out: string[] = [];
    out.push(...rangeCheck(field, value, payloadErr));
    if (field.nonZero && (k.tag === "fixed" || k.tag === "compact"))
      out.push(`if (${value} == 0) ${revert(field.nonZero, payloadErr, "")}`);
    if ((k.tag === "list" || k.tag === "bytes") && k.max) {
      imp.constant(k.max);
      out.push(
        `if (${value}.length > ${k.max.constant.name}) ${revert(k.max.error, payloadErr, `${value}.length`)}`,
      );
    }
    // Even an empty program encodes to one byte.
    if (k.tag === "recursive")
      out.push(`if (${value}.length == 0) revert ${payloadErr}();`);
    if (k.tag === "option") {
      const inner = one(k.inner, name, field);
      if (inner.length) out.push(`if (${v(field.hasName!)}) {`, ...inner, `}`);
    }
    if (k.tag === "tuple")
      out.push(...k.items.flatMap((i) => one(i.kind, i.name, i)));
    return out;
  };
  return one(f.kind, f.name, f);
}

const packsAsScale = (k: Kind) =>
  k.tag === "fixed" &&
  (["uint8", "bool", "address"].includes(k.sol) || /^bytes\d+$/.test(k.sol));

/** An expression for the SCALE encoding of a field. */
function encodeExpr(f: Field, v: (n: string) => string, imp: Imports): string {
  const one = (k: Kind, name: string): string => {
    const value = v(name);
    switch (k.tag) {
      case "fixed":
        // Single bytes, byte arrays and addresses pack to their SCALE encoding.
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
        return `${codecName(k.item)}.encodeArray(${value})`;
      case "ref":
        imp.codec(k.model);
        return `${codecName(k.model)}.encode(${value})`;
      case "option":
        return `(${v(f.hasName!)} ? abi.encodePacked(hex"01", ${one(k.inner, name)}) : bytes(hex"00"))`;
      case "tuple":
        return `abi.encodePacked(${k.items.map((i) => one(i.kind, i.name)).join(", ")})`;
    }
  };
  return one(f.kind, f.name);
}

function encodeFields(
  fields: Field[],
  v: (n: string) => string,
  imp: Imports,
): string {
  const parts = fields.map((f) => encodeExpr(f, v, imp));
  if (parts.length === 0) return `""`;
  if (parts.length === 1 && !packsAsScale(fields[0].kind)) return parts[0];
  return `abi.encodePacked(${parts.join(", ")})`;
}

/** Errors that field rules raise. */
function collectFieldErrors(f: Field, errors: Errors, payloadErr: string) {
  const one = (k: Kind, field: Field) => {
    if (field.min !== undefined || field.max !== undefined)
      errors.add(undefined, payloadErr);
    if (field.nonZero) errors.add(field.nonZero);
    if ((k.tag === "list" || k.tag === "bytes") && k.max)
      errors.add(k.max.error, payloadErr);
    if (k.tag === "list" && k.ordered) errors.add(parseError(k.ordered.error!));
    if (k.tag === "recursive") errors.add(undefined, payloadErr);
    if (k.tag === "option") one(k.inner, field);
    if (k.tag === "tuple") k.items.forEach((i) => one(i.kind, i));
  };
  one(f.kind, f);
}

// ---------------------------------------------------------------- sizing and decoding

type Ctx = {
  model: Model;
  imp: Imports;
  /** Inside a nesting item's `_sizeAndCountAt`: track depth and the instruction count. */
  counting?: boolean;
};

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
const startsBare = (fields: Field[]) =>
  fields.length > 0 && bare(fields[0].kind, fields[0], "first");
const endsBare = (fields: Field[]) =>
  fields.length > 0 && bare(fields.at(-1)!.kind, fields.at(-1)!, "last");

// ---------------------------------------------------------------- decoding depth
//
// polkadot-sdk decodes XCM with a depth limit (`decode_all_with_depth_limit(MAX_XCM_DECODE_DEPTH)`).
// parity-scale-codec 3.7 adds a level for each `Vec` of non-primitive items (`decode_vec_from_items`)
// and each `Box`/`Rc`/`Arc` (`decode_wrapped`); byte vectors, arrays, options and enums add none.
// So every `Xcm`, every list here (their items are types), and every boxed value (`boxed` in
// rules.json) adds one. A list adds its level even when empty.

const isNestingContainer = (m: Model) =>
  rules.rules.some((r) => r.type === m.path && r.rule === "nesting");
const depthMemo = new Map<Model, number>();

/** The most levels a value of `m` can add. Programs (`Xcm`, `Instruction`) are checked by the nesting functions. */
function modelDepth(m: Model): number {
  if (m.nesting || isNestingContainer(m)) return 0;
  const memo = depthMemo.get(m);
  if (memo !== undefined) return memo;
  let d = 0;
  if (m.repr === "counted") {
    d = (m.counted!.boxed ? 1 : 0) + modelDepth(m.counted!.item);
  } else {
    for (const f of [...m.fields, ...m.variants.flatMap((v) => v.fields)])
      d = Math.max(d, kindDepth(f.kind));
  }
  depthMemo.set(m, d);
  return d;
}

function kindDepth(k: Kind): number {
  switch (k.tag) {
    case "list":
      return 1 + modelDepth(k.item);
    case "ref":
      return modelDepth(k.model);
    case "option":
      return kindDepth(k.inner);
    case "tuple":
      return Math.max(0, ...k.items.map((i) => kindDepth(i.kind)));
    default:
      return 0;
  }
}

/**
 * Statements that raise `target` to the levels that the value at `at` adds. The value must have
 * been validated already, so these only walk it.
 */
function depthStmts(
  k: Kind,
  at: string,
  target: string,
  ctx: Ctx,
  level = 0,
): string[] {
  if (kindDepth(k) === 0) return [];
  const x = `d${level}`;
  switch (k.tag) {
    case "ref":
      ctx.imp.codec(k.model);
      return [
        `{`,
        `uint256 ${x} = ${codecName(k.model)}.depthAt(data, ${at});`,
        `if (${x} > ${target}) ${target} = ${x};`,
        `}`,
      ];
    case "list": {
      // A list adds one level even when it is empty.
      if (modelDepth(k.item) === 0)
        return [`if (${target} < 1) ${target} = 1;`];
      const ic = codecName(k.item);
      ctx.imp.codec(k.item);
      ctx.imp.lib(LIBS.Compact);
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
        ...depthStmts(k.inner, `${at} + 1`, target, ctx, level + 1),
        `}`,
      ];
    default:
      throw new Error(
        `${ctx.model.path}: decoding depth of a ${k.tag} is not supported`,
      );
  }
}

/** Walks `fields` from `cursor`, raising `depth`; stops after the last field that can add levels. */
function fieldsDepthStmts(
  fields: Field[],
  ctx: Ctx,
  target = "depth",
): string[] {
  const last = fields.findLastIndex((f) => kindDepth(f.kind) > 0);
  const out: string[] = [];
  // Walks without the nesting checks: those already ran when the fields were sized.
  const walk: Ctx = { model: ctx.model, imp: ctx.imp };
  fields.slice(0, last + 1).forEach((f, i) => {
    out.push(...depthStmts(f.kind, "cursor", target, walk));
    if (i < last) out.push(...skipStmts(f, walk));
  });
  return out;
}

/** `depthAt` for a type whose values can add decoding levels; empty otherwise. */
function depthAtFn(m: Model, imp: Imports): string {
  if (modelDepth(m) === 0) return "";
  const ctx: Ctx = { model: m, imp };
  let body: string;
  if (m.repr === "struct") {
    body = `uint256 cursor = offset;\n${fieldsDepthStmts(m.fields, ctx).join("\n")}`;
  } else if (m.repr === "counted") {
    if (modelDepth(m.counted!.item) > 0)
      throw new Error(
        `${m.path}: decoding depth of counted items is not supported`,
      );
    // `Here` holds nothing; `X1` to `X8` hold their items behind an `Arc`.
    body = `if (data[offset] != 0x00) depth = 1;`;
  } else {
    const branches = m.variants
      .filter((v) => !v.reserved && v.fields.some((f) => kindDepth(f.kind) > 0))
      .map(
        (v) =>
          `if (variant == ${v.index}) {\n${fieldsDepthStmts(v.fields, ctx).join("\n")}\n}`,
      );
    body = `uint8 variant = uint8(data[offset]);\nuint256 cursor = offset + 1;\n${branches.join(" else ")}`;
  }
  return `/// @notice Returns the decoding levels that the \`${m.cfg.name}\` at \`offset\` adds, as parity-scale-codec counts them
    ///         for \`MAX_XCM_DECODE_DEPTH\`: one for each list and each boxed value on the deepest path. At most ${modelDepth(m)}.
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
function variantDepthGuard(v: Variant, ctx: Ctx): string[] {
  const most = Math.max(0, ...v.fields.map((f) => kindDepth(f.kind)));
  if (most === 0) return [];
  const rule = ctx.model.nesting!.rule;
  const max = limit(rule.maxDepth!).constant.name;
  return [
    `if (depth + ${most} > ${max}) {`,
    `uint256 end = cursor;`,
    `uint256 fieldDepth;`,
    `cursor = offset + 1;`,
    ...fieldsDepthStmts(v.fields, ctx, "fieldDepth"),
    `if (depth + fieldDepth > ${max}) ${revert(parseError(rule.depthError!), "", "")}`,
    `cursor = end;`,
    `}`,
  ];
}

const advance = (n: number) => (n === 1 ? `++cursor;` : `cursor += ${n};`);

/** Statements that move `cursor` past one encoded field in `data`, validating it. */
function skipStmts(f: Field, ctx: Ctx): string[] {
  const { imp } = ctx;
  const payloadErr = err.payload(ctx.model);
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
      case "compact": {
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
        return listStmts(k, "data", undefined, ctx);
      case "ref":
        imp.codec(k.model);
        return [`cursor += ${codecName(k.model)}.encodedSizeAt(data, cursor);`];
      case "recursive": {
        if (!ctx.counting)
          throw new Error("recursive field outside a nesting item");
        const fn = `_${lowerFirst(k.model.cfg.name)}SizeAndCountAt`;
        const total = limit(ctx.model.nesting!.rule.maxTotal!);
        imp.constant(total);
        return [
          `{`,
          `(uint256 nestedSize, uint256 nestedCount) = ${fn}(data, cursor, depth + 1);`,
          `cursor += nestedSize;`,
          `count += nestedCount;`,
          // The nested program is within the limit, but with this instruction the total may not be.
          `if (count > ${total.constant.name}) ${revert(total.error, payloadErr, "count")}`,
          `}`,
        ];
      }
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

/**
 * Statements for a list at `cursor` in `src`. With `target`, decodes the items into it;
 * otherwise only moves `cursor` past the list, validating it.
 */
function listStmts(
  k: Extract<Kind, { tag: "list" }>,
  src: string,
  target: string | undefined,
  ctx: Ctx,
): string[] {
  const { imp } = ctx;
  const item = k.item;
  const itemType = item.cfg.name;
  const itemCodec = codecName(item);
  imp.lib(LIBS.Compact);
  imp.codec(item);
  const payloadErr = err.payload(ctx.model);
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
      ...(k.ordered
        ? orderCheck(`${target}[i == 0 ? 0 : i - 1]`, `${target}[i]`)
        : []),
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
function decodeStmts(
  f: Field,
  src: string,
  t: (n: string) => string,
  ctx: Ctx,
): string[] {
  const { imp } = ctx;
  const payloadErr = err.payload(ctx.model);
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
        const out = [
          `{`,
          `uint256 n;`,
          `(${target}, n) = Bytes.decodeAt(${src}, cursor);`,
        ];
        if (k.max) {
          imp.constant(k.max);
          out.push(
            `if (${target}.length > ${k.max.constant.name}) ${revert(k.max.error, payloadErr, `${target}.length`)}`,
          );
        }
        out.push(`cursor += n;`, `}`);
        return out;
      }
      case "list":
        return listStmts(k, src, target, ctx);
      case "ref":
        imp.codec(k.model);
        return [
          `{`,
          `uint256 n;`,
          `(${target}, n) = ${codecName(k.model)}.decodeAt(${src}, cursor);`,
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

// ================================================================ emitters

const HEADER = (source: string) => `// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

// Generated by codegen/xcm/generate.ts from \`${source}\`. Do not edit by hand.
// Structs keep the field order of the metadata; they live in memory, so packing does not matter.
// solhint-disable gas-struct-packing
`;

const CODEC_DOCS = (m: Model) => `/// @title SCALE Codec for \`${m.cfg.name}\`
/// @notice SCALE-compliant encoder/decoder for the \`${m.cfg.name}\` type (\`${m.path}\`).
/// @dev SCALE reference: https://docs.polkadot.com/polkadot-protocol/basics/data-encoding`;

/** Handwritten functions appended to a generated `X.sol`, with their imports (relative to the type's directory). */
function extras(m: Model): { imports: string[]; body: string } {
  const file = path.join(__dirname, "extras", `${m.cfg.name}.sol`);
  if (!existsSync(file)) return { imports: [], body: "" };
  const imports: string[] = [];
  const body: string[] = [];
  let inImport = false;
  for (const line of readFileSync(file, "utf-8").split("\n")) {
    if (/^\/\/ SPDX|^pragma /.test(line)) continue;
    if (inImport || line.startsWith("import ")) {
      imports.push(line);
      inImport = !line.trimEnd().endsWith(";");
      continue;
    }
    body.push(line);
  }
  return { imports, body: body.join("\n").trim() };
}

function sizeFnDocs(m: Model) {
  return `/// @notice Returns the number of bytes that the \`${m.cfg.name}\` at \`offset\` occupies, validating it.
    /// @param data The byte sequence containing the encoded \`${m.cfg.name}\`.
    /// @param offset The starting index in \`data\`.
    /// @return The number of bytes that the \`${m.cfg.name}\` occupies.`;
}

function decodeFns(m: Model, body: string): string {
  const name = m.cfg.name;
  const v = lowerFirst(name);
  const t = m.repr === "plain" ? name : `${name} memory`;
  return `/// @notice Decodes a \`${name}\` from the start of \`data\`.
    /// @param data The SCALE-encoded byte sequence.
    /// @return ${v} The decoded \`${name}\`.
    /// @return bytesRead The number of bytes read.
    function decode(bytes memory data) internal pure returns (${t} ${v}, uint256 bytesRead) {
        return decodeAt(data, 0);
    }

    /// @notice Decodes a \`${name}\` at \`offset\`.
    /// @param data The SCALE-encoded byte sequence.
    /// @param offset The byte offset to start decoding from.
    /// @return ${v} The decoded \`${name}\`.
    /// @return bytesRead The number of bytes read.
    function decodeAt(bytes memory data, uint256 offset) internal pure returns (${t} ${v}, uint256 bytesRead) {
        ${body}
    }`;
}

/**
 * `encodeArray` for item types of lists. Appending copies the result so far for each item, but
 * the compiler's copy is cheap, so it wins for short lists. For enums with data, long lists are
 * sized first and written once, as the handwritten `XcmCodec` did (see `test/benchmarks/Gas.t.sol`).
 */
const SINGLE_BUFFER_THRESHOLD = 32;
function encodeArrayFn(m: Model, imp: Imports): string {
  const name = m.cfg.name;
  imp.lib(LIBS.Compact);
  const docs = `/// @notice Encodes a list of \`${name}\`: a compact length followed by each item.
    /// @param items The items to encode.
    /// @return result SCALE-encoded byte sequence.`;
  const item =
    m.repr === "payload"
      ? "uint8(items[i].variant), items[i].payload"
      : "encode(items[i])";
  const append = `result = Compact.encode(length);
        for (uint256 i = 0; i < length; ++i) {
            result = abi.encodePacked(result, ${item});
        }`;
  if (m.repr !== "payload") {
    return `${docs}
    function encodeArray(${name}[] memory items) internal pure returns (bytes memory result) {
        uint256 length = items.length;
        ${append}
    }`;
  }
  imp.lib(LIBS.BytesUtils);
  return `${docs}
    function encodeArray(${name}[] memory items) internal pure returns (bytes memory result) {
        uint256 length = items.length;
        if (length < ${SINGLE_BUFFER_THRESHOLD}) {
            ${append}
            return result;
        }
        // Sizes the result first, so that it is allocated and written only once.
        bytes memory prefix = Compact.encode(length);
        uint256 total = prefix.length + length;
        for (uint256 i = 0; i < length; ++i) {
            total += items[i].payload.length;
        }
        result = new bytes(total);
        uint256 pos = BytesUtils.write(result, 0, prefix);
        for (uint256 i = 0; i < length; ++i) {
            ${name} memory item = items[i];
            result[pos] = bytes1(uint8(item.variant));
            pos = BytesUtils.write(result, pos + 1, item.payload);
        }
    }`;
}

type Output = { type: string; codec: string };

function finish(
  m: Model,
  typeImports: Imports,
  typeBody: string[],
  codecImports: Imports,
  codec: string,
): Output {
  const ex = extras(m);
  if (ex.body) typeBody.push(ex.body);
  return {
    type: `${HEADER(m.path)}\n${typeImports.render()}\n${ex.imports.join("\n")}\n\n${typeBody.join("\n\n")}\n`,
    codec: `${HEADER(m.path)}\n${codecImports.render()}\n\n${codec}\n`,
  };
}

// ---------------------------------------------------------------- structs

function emitStruct(m: Model): Output {
  const name = m.cfg.name;
  const v = lowerFirst(name);
  const ti = new Imports(m.cfg.dir, typeFile(m));
  const body = [structDecl(name, m.docs, m.fields, ti)];
  if (m.cfg.structConstructor) {
    const params = m.fields.flatMap((f) => declare(f, " memory", ti));
    const args = params.map((p) => p.split(" ").at(-1)!);
    body.push(`/// @notice Constructs a \`${name}\` from its fields.
${args.map((a) => `/// @param ${a} The \`${a}\` field.`).join("\n")}
/// @return A \`${name}\` with the given fields.
function ${m.cfg.structConstructor}(${params.join(", ")}) pure returns (${name} memory) {
    return ${name}({${args.map((a) => `${a}: ${a}`).join(", ")}});
}`);
  }

  const ci = new Imports(m.cfg.dir, codecFile(m));
  ci.model(m);
  const errors = new Errors();
  errors.add(undefined, err.length(m));
  for (const f of m.fields) collectFieldErrors(f, errors, err.payload(m));
  const ctx: Ctx = { model: m, imp: ci };
  const get = (n: string) => `${v}.${n}`;
  const checks = m.fields.flatMap((f) =>
    encodeChecks(f, get, err.payload(m), ci),
  );
  const fns: string[] = [];
  fns.push(`/// @notice Encodes a \`${name}\` into SCALE format.
    /// @param ${v} The \`${name}\` to encode.
    /// @return SCALE-encoded byte sequence.
    function encode(${name} memory ${v}) internal pure returns (bytes memory) {
        ${checks.join("\n")}
        return ${encodeFields(m.fields, get, ci)};
    }`);
  const nesting = rules.rules.find(
    (r) => r.type === m.path && r.rule === "nesting",
  );
  if (nesting) {
    fns.push(...nestingContainerFns(m, nesting, ci, errors));
  } else {
    const skip = m.fields.flatMap((f) => skipStmts(f, ctx));
    const decode = m.fields.flatMap((f) => decodeStmts(f, "data", get, ctx));
    fns.push(`${sizeFnDocs(m)}
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        ${startsBare(m.fields) ? `if (!(offset < data.length)) revert ${err.length(m)}();` : ""}
        uint256 cursor = offset;
        ${skip.join("\n")}
        ${endsBare(m.fields) ? `if (cursor > data.length) revert ${err.length(m)}();` : ""}
        return cursor - offset;
    }`);
    fns.push(
      decodeFns(
        m,
        `${m.fields.length ? `if (!(offset < data.length)) revert ${err.length(m)}();` : ""}
        uint256 cursor = offset;
        ${decode.join("\n")}
        bytesRead = cursor - offset;`,
      ),
    );
  }
  if (usedInLists.has(m)) fns.push(encodeArrayFn(m, ci));
  const depthFn = depthAtFn(m, ci);
  if (depthFn) fns.push(depthFn);
  const codec = `${CODEC_DOCS(m)}
library ${codecName(m)} {
    ${errors.render()}

    ${fns.join("\n\n")}
}`;
  return finish(m, ti, body, ci, codec);
}

/** `Xcm`: a list of `Instruction`s whose decoding counts instructions across nested programs. */
function nestingContainerFns(
  m: Model,
  rule: Rule,
  imp: Imports,
  errors: Errors,
): string[] {
  const field = m.fields[0];
  if (m.fields.length !== 1 || field.kind.tag !== "list")
    throw new Error(`${m.path}: a nesting rule needs a single list field`);
  const item = field.kind.item;
  const itemCodec = codecName(item);
  const total = limit(rule.maxTotal!);
  imp.constant(total);
  imp.codec(item);
  imp.model(item);
  imp.lib(LIBS.Compact);
  errors.add(total.error, err.payload(m));
  const name = m.cfg.name;
  const v = lowerFirst(name);
  const check = (x: string) =>
    `if (${x} > ${total.constant.name}) ${revert(total.error, err.payload(m), x)}`;
  return [
    `${sizeFnDocs(m)}
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        if (!(offset < data.length)) revert ${err.length(m)}();
        (uint256 length, uint256 n) = Compact.decodeAt(data, offset);
        uint256 cursor = offset + n;
        uint256 total;
        for (uint256 i = 0; i < length; ++i) {
            (uint256 size, uint256 count) = ${itemCodec}.sizeAndCountAt(data, cursor);
            cursor += size;
            total += count;
            ${check("total")}
        }
        return cursor - offset;
    }`,
    decodeFns(
      m,
      `if (!(offset < data.length)) revert ${err.length(m)}();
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

// ---------------------------------------------------------------- plain enums

function emitPlain(m: Model): Output {
  const name = m.cfg.name;
  const ti = new Imports(m.cfg.dir, typeFile(m));
  const members = m.variants
    .map((v) => `/// @custom:variant ${v.docs || v.name}\n${v.name}`)
    .join(",\n");
  const body = [`/// @notice ${m.docs || name}\nenum ${name} {\n${members}\n}`];
  const ci = new Imports(m.cfg.dir, codecFile(m));
  ci.model(m);
  const v = lowerFirst(name);
  const reserved = m.variants.filter((x) => x.reserved);
  const validity = [
    `if (raw > uint8(type(${name}).max)) revert ${err.variant(m)}(raw);`,
    ...reserved.map(
      (x) => `if (raw == ${x.index}) revert ${err.variant(m)}(raw);`,
    ),
  ].join("\n");
  const codec = `${CODEC_DOCS(m)}
library ${codecName(m)} {
    error ${err.length(m)}();
    error ${err.variant(m)}(uint8 variant);

    /// @notice Encodes a \`${name}\` into SCALE format: its index as one byte.
    /// @param ${v} The \`${name}\` to encode.
    /// @return SCALE-encoded byte sequence.
    function encode(${name} ${v}) internal pure returns (bytes memory) {
        return abi.encodePacked(uint8(${v}));
    }

    ${sizeFnDocs(m)}
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        if (!(offset < data.length)) revert ${err.length(m)}();
        uint8 raw = uint8(data[offset]);
        ${validity}
        return 1;
    }

    ${decodeFns(
      m,
      `if (!(offset < data.length)) revert ${err.length(m)}();
        uint8 raw = uint8(data[offset]);
        ${validity}
        ${v} = ${name}(raw);
        bytesRead = 1;`,
    )}
}`;
  return finish(m, ti, body, ci, codec);
}

// ---------------------------------------------------------------- counted lists (`Junctions`)

function emitCounted(m: Model): Output {
  const name = m.cfg.name;
  const { item, max } = m.counted!;
  const itemName = item.cfg.name;
  const itemCodec = codecName(item);
  const ti = new Imports(m.cfg.dir, typeFile(m));
  ti.model(item);
  const body = [
    `/// @notice ${m.docs || name}
struct ${name} {
    /// @custom:property The number of items, from 0 to ${max}. It is the SCALE variant index.
    uint8 count;
    /// @custom:property The items. Its length must equal \`count\`.
    ${itemName}[] items;
}`,
  ];
  const ci = new Imports(m.cfg.dir, codecFile(m));
  ci.model(m);
  ci.model(item);
  ci.codec(item);
  const v = lowerFirst(name);
  const codec = `${CODEC_DOCS(m)}
library ${codecName(m)} {
    error ${err.length(m)}();
    error ${err.count(m)}(uint8 count);

    /// @notice Encodes a \`${name}\` into SCALE format: the count as the variant index, then each item.
    /// @param ${v} The \`${name}\` to encode.
    /// @return result SCALE-encoded byte sequence.
    function encode(${name} memory ${v}) internal pure returns (bytes memory result) {
        uint8 count = ${v}.count;
        if (count > ${max}) revert ${err.count(m)}(count);
        if (${v}.items.length != count) revert ${err.length(m)}();
        result = abi.encodePacked(count);
        for (uint256 i = 0; i < count; ++i) {
            result = bytes.concat(result, ${itemCodec}.encode(${v}.items[i]));
        }
    }

    ${sizeFnDocs(m)}
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        if (!(offset < data.length)) revert ${err.length(m)}();
        uint8 count = uint8(data[offset]);
        if (count > ${max}) revert ${err.count(m)}(count);
        uint256 cursor = offset + 1;
        for (uint256 i = 0; i < count; ++i) {
            cursor += ${itemCodec}.encodedSizeAt(data, cursor);
        }
        return cursor - offset;
    }

    ${decodeFns(
      m,
      `if (!(offset < data.length)) revert ${err.length(m)}();
        uint8 count = uint8(data[offset]);
        if (count > ${max}) revert ${err.count(m)}(count);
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

    ${depthAtFn(m, ci)}
}`;
  return finish(m, ti, body, ci, codec);
}

// ---------------------------------------------------------------- enums with data

type Leaf = { from: number; to: number; stmts: string[]; key: string };

/** A comparison tree over variant indices, so that finding a branch takes log(n) comparisons. */
function branchTree(leaves: Leaf[], variable: string): string[] {
  if (leaves.length === 0) return [];
  if (leaves.length === 1) return leaves[0].stmts;
  const mid = Math.floor(leaves.length / 2);
  const left = branchTree(leaves.slice(0, mid), variable);
  const right = branchTree(leaves.slice(mid), variable);
  const pivot = leaves[mid].from;
  if (!left.length && !right.length) return [];
  if (!left.length) return [`if (${variable} > ${pivot - 1}) {`, ...right, `}`];
  if (!right.length) return [`if (${variable} < ${pivot}) {`, ...left, `}`];
  return [`if (${variable} < ${pivot}) {`, ...left, `} else {`, ...right, `}`];
}

/** Groups contiguous variants that are sized by the same statements. */
function leavesOf(m: Model, stmtsOf: (v: Variant) => string[]): Leaf[] {
  const leaves: Leaf[] = [];
  for (const v of m.variants) {
    const stmts = v.reserved
      ? [`revert ${err.variant(m)}(variant);`]
      : stmtsOf(v);
    const key = stmts.join("\n");
    const last = leaves.at(-1);
    if (last && last.key === key) last.to = v.index;
    else leaves.push({ from: v.index, to: v.index, stmts, key });
  }
  return leaves;
}

function emitPayload(m: Model): Output {
  const name = m.cfg.name;
  const enumName = variantEnum(m);
  const n = lowerFirst(name);
  const payloadErr = err.payload(m);
  const real = m.variants.filter((v) => !v.reserved);
  const withFields = real.filter((v) => v.fields.length);

  // ---- X.sol
  const ti = new Imports(m.cfg.dir, typeFile(m));
  const body: string[] = [];
  body.push(
    [
      `/// @dev Discriminant for the variants of \`${name}\`. Each variant determines how \`payload\` is laid out.`,
      `enum ${enumName} {`,
      m.variants
        .map((v) => `/// @custom:variant ${v.docs || v.name}\n${v.name}`)
        .join(",\n"),
      `}`,
    ].join("\n"),
  );
  for (const v of withFields)
    body.push(
      structDecl(
        v.params,
        `Parameters for a \`${v.name}\` ${lowerFirst(name)}.`,
        v.fields,
        ti,
      ),
    );
  body.push(`/// @notice ${m.docs || name}
struct ${name} {
    /// @custom:property The variant of the ${lowerFirst(name)}, which determines how to interpret \`payload\`. See \`${enumName}\`.
    ${enumName} variant;
    /// @custom:property The SCALE-encoded fields of the variant.
    bytes payload;
}`);
  const freeErrors = new Errors();
  const constructors: string[] = [];
  if (m.cfg.unitConstructor) {
    body.push(`/// @notice Parameters for a fieldless \`${name}\`.
struct UnitParams {
    /// @custom:property The variant. It must have no fields.
    ${enumName} variant;
}`);
    const notUnit = m.variants.filter((v) => v.reserved || v.fields.length);
    freeErrors.add(undefined, payloadErr);
    constructors.push(`/// @notice Creates a fieldless \`${name}\`.
/// @param params The variant, which must have no fields.
/// @return A \`${name}\` with an empty payload.
function unit(UnitParams memory params) pure returns (${name} memory) {
    ${notUnit.map((v) => `if (params.variant == ${enumName}.${v.name}) revert ${payloadErr}();`).join("\n")}
    return ${name}({variant: params.variant, payload: ""});
}`);
  }
  for (const v of real) {
    const fn = safeName(lowerFirst(v.name));
    if (!v.fields.length) {
      if (m.cfg.unitConstructor) continue;
      constructors.push(`/// @notice Creates a \`${v.name}\` ${lowerFirst(name)}.
/// @return A \`${name}\` with an empty payload.
function ${fn}() pure returns (${name} memory) {
    return ${name}({variant: ${enumName}.${v.name}, payload: ""});
}`);
      continue;
    }
    const get = (x: string) => `params.${x}`;
    const checks = v.fields.flatMap((f) =>
      encodeChecks(f, get, payloadErr, ti),
    );
    // Only the errors that these checks raise. Ordering is not checked when encoding.
    for (const f of v.fields) {
      const errs = new Errors();
      collectFieldErrors(f, errs, payloadErr);
      for (const c of checks) {
        const used = /revert (\w+)\(/.exec(c)?.[1];
        if (used === payloadErr) freeErrors.add(undefined, payloadErr);
      }
    }
    for (const c of checks) {
      const used = /revert (\w+)\(/.exec(c)?.[1];
      if (!used || used === payloadErr) continue;
      const spec = [
        ...Object.entries(rules.limitErrors)
          .filter(([k]) => !k.startsWith("$"))
          .map(([, e]) => e),
        ...rules.rules.map((r) => r.error ?? ""),
      ]
        .filter(Boolean)
        .map(parseError)
        .find((e) => e.name === used);
      freeErrors.add(spec);
    }
    constructors.push(`/// @notice Creates a \`${v.name}\` ${lowerFirst(name)}.
/// @param params Parameters for the variant.
/// @return A \`${name}\` holding the encoded parameters.
function ${fn}(${v.params} memory params) pure returns (${name} memory) {
    ${checks.join("\n")}
    return ${name}({variant: ${enumName}.${v.name}, payload: ${encodeFields(v.fields, get, ti)}});
}`);
  }
  const fe = freeErrors.render();
  if (fe) body.push(fe);
  body.push(...constructors);

  // ---- XCodec.sol
  const ci = new Imports(m.cfg.dir, codecFile(m));
  ci.add(typeFile(m), name, enumName, ...withFields.map((v) => v.params));
  ci.lib(LIBS.BytesUtils);
  const errors = new Errors();
  errors.add(undefined, err.length(m));
  errors.addRaw(err.variant(m), `error ${err.variant(m)}(uint8 variant);`);
  errors.add(undefined, payloadErr);
  for (const v of real)
    for (const f of v.fields) collectFieldErrors(f, errors, payloadErr);
  const ctx: Ctx = { model: m, imp: ci, counting: !!m.nesting };
  const tree = branchTree(
    leavesOf(m, (v) => [
      ...v.fields.flatMap((f) => skipStmts(f, ctx)),
      ...(ctx.counting ? variantDepthGuard(v, ctx) : []),
    ]),
    "variant",
  );

  const fns: string[] = [];
  fns.push(`/// @notice Encodes a \`${name}\` into SCALE format: the variant index followed by its payload.
    /// @param ${n} The \`${name}\` to encode.
    /// @return SCALE-encoded byte sequence.
    function encode(${name} memory ${n}) internal pure returns (bytes memory) {
        return abi.encodePacked(uint8(${n}.variant), ${n}.payload);
    }`);

  const sizeBody = (
    counting: boolean,
  ) => `if (!(offset < data.length)) revert ${err.length(m)}();
        uint8 variant = uint8(data[offset]);
        if (variant > uint8(type(${enumName}).max)) revert ${err.variant(m)}(variant);
        uint256 cursor = offset + 1;
        ${counting ? "count = 1;" : ""}
        ${tree.join("\n")}
        ${real.some((v) => endsBare(v.fields)) ? `if (cursor > data.length) revert ${err.length(m)}();` : ""}
        ${counting ? "size = cursor - offset;" : "return cursor - offset;"}`;

  if (m.nesting) {
    fns.push(...nestingItemFns(m, sizeBody(true), ci, errors));
  } else {
    fns.push(`${sizeFnDocs(m)}
    // solhint-disable-next-line function-max-lines
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        ${sizeBody(false)}
    }`);
    fns.push(
      decodeFns(
        m,
        `bytesRead = encodedSizeAt(data, offset);
        ${n} = ${name}({
            variant: ${enumName}(uint8(data[offset])),
            payload: BytesUtils.copy(data, offset + 1, bytesRead - 1)
        });`,
      ),
    );
  }

  // `as<Variant>` helpers: decode the payload, and check that nothing is left over.
  for (const v of real) {
    if (!v.fields.length) {
      fns.push(`/// @notice Checks that a \`${name}\` is a \`${v.name}\`, which has no fields. Reverts otherwise.
    /// @param ${n} The \`${name}\` to check.
    function ${v.helper}(${name} memory ${n}) internal pure {
        _assertVariant(${n}, ${enumName}.${v.name});
        if (${n}.payload.length != 0) revert ${payloadErr}();
    }`);
      continue;
    }
    const stmts = v.fields.flatMap((f) =>
      decodeStmts(f, `${n}.payload`, (x) => `params.${x}`, ctx),
    );
    fns.push(`/// @notice Decodes the parameters of a \`${v.name}\` ${lowerFirst(name)}. Reverts if it is another variant.
    /// @param ${n} The \`${name}\` to decode.
    /// @return params The decoded parameters.
    function ${v.helper}(${name} memory ${n}) internal pure returns (${v.params} memory params) {
        _assertVariant(${n}, ${enumName}.${v.name});
        uint256 cursor = 0;
        ${stmts.join("\n")}
        if (cursor != ${n}.payload.length) revert ${payloadErr}();
    }`);
  }
  if (usedInLists.has(m)) fns.push(encodeArrayFn(m, ci));
  const depthFn = depthAtFn(m, ci);
  if (depthFn) fns.push(depthFn);
  fns.push(`function _assertVariant(${name} memory ${n}, ${enumName} expected) private pure {
        if (${n}.variant != expected) revert ${err.variant(m)}(uint8(${n}.variant));
    }`);

  const codec = `${CODEC_DOCS(m)}
library ${codecName(m)} {
    ${errors.render()}

    ${fns.join("\n\n")}
}`;
  return finish(m, ti, body, ci, codec);
}

/** `Instruction`: sizing and decoding that track the nesting depth and count nested instructions. */
function nestingItemFns(
  m: Model,
  sizeBody: string,
  imp: Imports,
  errors: Errors,
): string[] {
  const name = m.cfg.name;
  const n = lowerFirst(name);
  const enumName = variantEnum(m);
  const { container, rule } = m.nesting!;
  const cName = container.cfg.name;
  const c = lowerFirst(cName);
  const depth = limit(rule.maxDepth!);
  const total = limit(rule.maxTotal!);
  const depthError = parseError(rule.depthError!);
  imp.constant(depth);
  imp.constant(total);
  imp.lib(LIBS.Compact);
  errors.add(depthError);
  errors.add(total.error, err.payload(m));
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
        uint256 cursor = offset + n;
        for (uint256 i = 0; i < length; ++i) {
            (uint256 itemSize, uint256 itemCount) = _sizeAndCountAt(data, cursor, depth);
            cursor += itemSize;
            count += itemCount;
            if (count > ${total.constant.name}) ${revert(total.error, err.payload(m), "count")}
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

// ---------------------------------------------------------------- constants

function emitConstants(): Map<string, string> {
  const files = new Map<string, string[]>();
  for (const [key, c] of Object.entries(config.constants)) {
    const value = limits[key];
    if (value === undefined)
      throw new Error(`constant ${key} is not in limits.json`);
    const lines = files.get(c.file) ?? [];
    lines.push(
      `/// @dev ${c.docs} \`${key}\` in staging-xcm.`,
      `${c.type} constant ${c.name} = ${value};`,
    );
    files.set(c.file, lines);
  }
  const out = new Map<string, string>();
  for (const [file, lines] of files)
    out.set(
      file,
      `${HEADER("codegen/xcm/limits.json")}\n${lines.join("\n")}\n`,
    );
  return out;
}

// ================================================================ main

// Build every configured type, then find which are used as list items.
for (const [p, c] of Object.entries(config.types)) if (c.generate) modelOf(p);
const usedInLists = new Set<Model>();
for (const m of models.values()) {
  const visit = (k: Kind) => {
    if (k.tag === "list") usedInLists.add(k.item);
    if (k.tag === "option") visit(k.inner);
    if (k.tag === "tuple") k.items.forEach((i) => visit(i.kind));
  };
  m.fields.forEach((f) => visit(f.kind));
  m.variants.forEach((v) => v.fields.forEach((f) => visit(f.kind)));
}

// `v5.sol` imports every file into one namespace, so generated type names must be unique.
const owners = new Map<string, string>();
for (const m of models.values()) {
  const names = [m.cfg.name];
  if (m.repr === "payload")
    names.push(
      variantEnum(m),
      ...m.variants.filter((v) => v.fields.length).map((v) => v.params),
    );
  for (const nm of names) {
    const prev = owners.get(nm);
    if (prev && prev !== m.path)
      throw new Error(
        `${nm} is declared by both ${prev} and ${m.path}. Rename one in config.json.`,
      );
    owners.set(nm, m.path);
  }
}

async function write(file: string, source: string) {
  mkdirSync(path.join(ROOT, path.dirname(file)), { recursive: true });
  let formatted: string;
  try {
    formatted = await prettier.format(source, {
      filepath: "x.sol",
      plugins: [solidityPlugin],
    });
  } catch (e) {
    const dump = path.join(process.env.TMPDIR ?? "/tmp", path.basename(file));
    writeFileSync(dump, source);
    throw new Error(
      `${file} does not parse; the unformatted source is in ${dump}`,
      { cause: e },
    );
  }
  writeFileSync(path.join(ROOT, file), formatted);
  console.log(`• Generated ${file}`);
}

// Emit everything before writing anything, so that a failed check leaves src untouched.
const outputs = new Map<string, string>(emitConstants());
for (const m of models.values()) {
  if (!m.cfg.generate) continue;
  const out =
    m.repr === "struct"
      ? emitStruct(m)
      : m.repr === "plain"
        ? emitPlain(m)
        : m.repr === "counted"
          ? emitCounted(m)
          : emitPayload(m);
  outputs.set(typeFile(m), out.type);
  outputs.set(codecFile(m), out.codec);
}
{
  const unused = [
    ...rules.rules
      .filter((r) => !used.has(r))
      .map(
        (r) =>
          `rules.json: the ${r.rule} rule on ${r.type}${r.variant ? `::${r.variant}` : ""}${r.field ? `.${r.field}` : ""}`,
      ),
    ...Object.keys(rules.limitErrors)
      .filter((k) => !k.startsWith("$") && !used.has(`limitErrors.${k}`))
      .map((k) => `rules.json: limitErrors.${k}`),
    ...Object.keys(config.types)
      .filter((k) => !used.has(`types.${k}`))
      .map((k) => `config.json: types.${k}`),
    ...Object.keys(config.userTypes)
      .filter((k) => !used.has(`userTypes.${k}`))
      .map((k) => `config.json: userTypes.${k}`),
  ];
  if (unused.length)
    throw new Error(
      `These entries apply to nothing. Fix or remove them:\n  ${unused.join("\n  ")}`,
    );
}
for (const [file, source] of outputs) await write(file, source);
