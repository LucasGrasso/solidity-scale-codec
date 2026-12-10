// Generates SCALE codecs for runtime types from pinned runtime metadata, the way PAPI
// generates descriptors, but emitting Solidity.
//
//   metadata.scale -> type registry -> IR (Kind) -> Solidity (`X.sol` + `XCodec.sol`)
//
// Layout (fields, variants and their indices, compact, options) comes from the metadata.
// `config.json` only adds what the metadata lacks: names for unnamed fields, Solidity type
// overrides, value constraints and docs.
//
// Usage: node codegen/xcm/generate.ts
import { readFileSync, writeFileSync, mkdirSync } from "fs";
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

// ---------------------------------------------------------------- config

type FieldConfig = {
  name?: string;
  docs?: string;
  solidity?: "address";
  min?: number;
  max?: number;
};
type VariantConfig = { docs?: string; fields?: Record<string, FieldConfig> };
type TypeConfig = {
  name: string;
  dir: string;
  generate?: boolean;
  constructor?: string;
  docs?: string;
  fields?: Record<string, FieldConfig>;
  variants?: Record<string, VariantConfig>;
};
type Config = { metadata: string; types: Record<string, TypeConfig> };

const config: Config = JSON.parse(
  readFileSync(path.join(__dirname, "config.json"), "utf-8"),
);

// ---------------------------------------------------------------- metadata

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

const metadataFile = path.join(__dirname, config.metadata);
const metadata = unifyMetadata(decAnyMetadata(readFileSync(metadataFile)));
const lookup = metadata.lookup as unknown as RawType[];
const typesByPath = new Map<string, RawType>();
for (const t of lookup)
  if (t.path.length) typesByPath.set(t.path.join("::"), t);

// ---------------------------------------------------------------- IR

/** Where a Solidity library comes from, relative to the repository root. */
type Lib = { name: string; file: string };

/** How a field is represented and coded in Solidity. */
type Kind =
  // Fixed-width value coded by one of the `src/Scale` libraries.
  | { tag: "fixed"; sol: string; lib: Lib; size: number }
  // Compact-encoded unsigned integer, narrowed to `sol` on decode.
  | { tag: "compact"; sol: string; bits: number }
  // `Option<T>`: a `hasX` flag plus the value.
  | { tag: "option"; inner: Kind }
  // Another runtime type with its own `X` / `XCodec` pair.
  | { tag: "composite"; type: TypeConfig; typePath: string };

type Field = {
  name: string;
  docs: string;
  kind: Kind;
  min?: number;
  max?: number;
};
type Variant = { name: string; index: number; docs: string; fields: Field[] };

type Model =
  | {
      tag: "struct";
      path: string;
      cfg: TypeConfig;
      docs: string;
      fields: Field[];
    }
  | {
      tag: "enum";
      path: string;
      cfg: TypeConfig;
      docs: string;
      variants: Variant[];
    };

const lib = (name: string, file: string): Lib => ({ name, file });
const LIBS = {
  Compact: lib("Compact", "src/Scale/Compact/Compact.sol"),
  Bool: lib("Bool", "src/Scale/Bool/Bool.sol"),
  Address: lib("Address", "src/Scale/Address/Address.sol"),
  UnsignedUtils: lib("UnsignedUtils", "src/Utils/UnsignedUtils.sol"),
  BytesUtils: lib("BytesUtils", "src/Utils/BytesUtils.sol"),
};
const BYTES_N = [2, 4, 8, 16, 32];

const camel = (s: string) =>
  s.replace(/_([a-z0-9])/g, (_, c) => c.toUpperCase());
const lowerFirst = (s: string) => s[0].toLowerCase() + s.slice(1);
const upperFirst = (s: string) => s[0].toUpperCase() + s.slice(1);
const docsOf = (lines: string[] | undefined) => (lines ?? []).join(" ").trim();

function kindOf(typeId: number, fieldCfg: FieldConfig, where: string): Kind {
  const t = lookup[typeId];
  const def = t.def;
  if (fieldCfg.solidity === "address") {
    if (def.tag !== "array" || def.value.len !== 20)
      throw new Error(`${where}: "address" needs a [u8; 20] field`);
    return { tag: "fixed", sol: "address", lib: LIBS.Address, size: 20 };
  }
  if (t.path.join("::") === "Option") {
    return { tag: "option", inner: kindOf(t.params[0].type!, fieldCfg, where) };
  }
  if (t.path.length) {
    const typePath = t.path.join("::");
    const type = config.types[typePath];
    if (!type)
      throw new Error(
        `${where}: unmapped type ${typePath}. Add it to config.json.`,
      );
    return { tag: "composite", type, typePath };
  }
  switch (def.tag) {
    case "primitive": {
      const p: string = def.value.tag;
      if (p === "bool")
        return { tag: "fixed", sol: "bool", lib: LIBS.Bool, size: 1 };
      const m = /^([ui])(\d+)$/.exec(p);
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
      if (m) return { tag: "compact", sol: `uint${m[1]}`, bits: Number(m[1]) };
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
  }
  throw new Error(`${where}: unsupported type ${JSON.stringify(def)}`);
}

function fieldsOf(
  raw: RawField[],
  cfgs: Record<string, FieldConfig> | undefined,
  where: string,
): Field[] {
  return raw.map((f, i) => {
    const key = f.name ?? String(i);
    const cfg = cfgs?.[key] ?? {};
    const name =
      cfg.name ??
      (f.name ? camel(f.name) : raw.length === 1 ? "value" : `field${i}`);
    return {
      name,
      docs: cfg.docs ?? docsOf(f.docs) ?? "",
      kind: kindOf(f.type, cfg, `${where}.${key}`),
      min: cfg.min,
      max: cfg.max,
    };
  });
}

function modelOf(typePath: string, cfg: TypeConfig): Model {
  const t = typesByPath.get(typePath);
  if (!t) throw new Error(`${typePath} is not in ${config.metadata}`);
  const docs = cfg.docs ?? docsOf(t.docs);
  if (t.def.tag === "composite") {
    return {
      tag: "struct",
      path: typePath,
      cfg,
      docs,
      fields: fieldsOf(t.def.value, cfg.fields, cfg.name),
    };
  }
  if (t.def.tag === "variant") {
    const variants: Variant[] = (t.def.value as RawVariant[])
      .slice()
      .sort((a, b) => a.index - b.index)
      .map((v, i) => {
        // Solidity enum members are numbered from 0 with no gaps, so the SCALE index
        // has to match the position.
        if (v.index !== i)
          throw new Error(
            `${typePath}::${v.name} has index ${v.index}: non-contiguous indices are not supported yet`,
          );
        const vcfg = cfg.variants?.[v.name] ?? {};
        return {
          name: v.name,
          index: v.index,
          docs: vcfg.docs ?? docsOf(v.docs),
          fields: fieldsOf(v.fields, vcfg.fields, `${cfg.name}::${v.name}`),
        };
      });
    return { tag: "enum", path: typePath, cfg, docs, variants };
  }
  throw new Error(`${typePath}: unsupported definition ${t.def.tag}`);
}

// ---------------------------------------------------------------- Solidity emitters

/** Collects the imports a generated file needs. */
class Imports {
  private entries = new Map<string, Set<string>>();
  private fromDir: string;
  constructor(fromDir: string) {
    this.fromDir = fromDir;
  }
  add(file: string, ...names: string[]) {
    const set = this.entries.get(file) ?? new Set<string>();
    names.forEach((n) => set.add(n));
    this.entries.set(file, set);
  }
  lib(l: Lib) {
    this.add(l.file, l.name);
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

const typeFile = (t: TypeConfig) => `${t.dir}/${t.name}.sol`;
const codecFile = (t: TypeConfig) => `${t.dir}/${t.name}Codec.sol`;
const codecName = (t: TypeConfig) => `${t.name}Codec`;
const hasName = (f: Field) => `has${upperFirst(f.name)}`;

function solType(kind: Kind): string {
  switch (kind.tag) {
    case "fixed":
    case "compact":
      return kind.sol;
    case "composite":
      return kind.type.name;
    case "option":
      return solType(kind.inner);
  }
}

/** Solidity declarations for a field: options become a `hasX` flag plus the value. */
function declare(
  f: Field,
  location: "" | " memory",
  imports: Imports,
): string[] {
  if (f.kind.tag === "composite")
    imports.add(typeFile(f.kind.type), f.kind.type.name);
  if (f.kind.tag === "option" && f.kind.inner.tag === "composite")
    imports.add(typeFile(f.kind.inner.type), f.kind.inner.type.name);
  const memory =
    f.kind.tag === "composite" ||
    (f.kind.tag === "option" && f.kind.inner.tag === "composite");
  const t = `${solType(f.kind)}${memory ? location : ""}`;
  return f.kind.tag === "option"
    ? [`bool ${hasName(f)}`, `${t} ${f.name}`]
    : [`${t} ${f.name}`];
}

/** An expression for the SCALE encoding of `value`. */
function encodeExpr(
  kind: Kind,
  value: string,
  has: string,
  imports: Imports,
): string {
  switch (kind.tag) {
    case "fixed":
      imports.lib(kind.lib);
      return `${kind.lib.name}.encode(${value})`;
    case "compact":
      imports.lib(LIBS.Compact);
      return `${LIBS.Compact.name}.encode(${value})`;
    case "composite":
      imports.add(codecFile(kind.type), codecName(kind.type));
      return `${codecName(kind.type)}.encode(${value})`;
    case "option":
      return `(${has} ? bytes.concat(hex"01", ${encodeExpr(kind.inner, value, "", imports)}) : bytes(hex"00"))`;
  }
}

function encodeFields(
  fields: Field[],
  prefix: string,
  imports: Imports,
): string {
  const parts = fields.map((f) =>
    encodeExpr(f.kind, `${prefix}${f.name}`, `${prefix}${hasName(f)}`, imports),
  );
  if (parts.length === 0) return `""`;
  if (parts.length === 1) return parts[0];
  return `abi.encodePacked(${parts.join(", ")})`;
}

function constraintCheck(f: Field, value: string, error: string): string[] {
  const conds: string[] = [];
  if (f.min !== undefined) conds.push(`${value} < ${f.min}`);
  if (f.max !== undefined) conds.push(`${value} > ${f.max}`);
  return conds.length ? [`if (${conds.join(" || ")}) revert ${error}();`] : [];
}

/** Statements that move `cursor` past one encoded field in `data`, validating it. */
function skipStmts(
  f: Field,
  kind: Kind,
  payloadError: string,
  imports: Imports,
): string[] {
  switch (kind.tag) {
    case "fixed": {
      const checks = constraintCheck(f, "v", payloadError);
      if (checks.length) {
        // Reads the value so that out-of-range values are rejected.
        imports.lib(kind.lib);
        return [
          `{`,
          `${kind.sol} v = ${kind.lib.name}.decodeAt(data, cursor);`,
          ...checks,
          `}`,
          advance(kind.size),
        ];
      }
      if (kind.sol === "bool") {
        // Reads the value so that bytes other than 0x00 and 0x01 are rejected.
        imports.lib(kind.lib);
        return [`${kind.lib.name}.decodeAt(data, cursor);`, `++cursor;`];
      }
      return [advance(kind.size)];
    }
    case "compact": {
      imports.lib(LIBS.Compact);
      if (kind.bits === 256)
        return [`cursor += Compact.encodedSizeAt(data, cursor);`];
      // Decodes so that values outside the field's range are rejected, as the reference decoder does.
      imports.lib(LIBS.UnsignedUtils);
      return [
        `{`,
        `(uint256 v, uint256 n) = Compact.decodeAt(data, cursor);`,
        `UnsignedUtils.toU${kind.bits}(v);`,
        `cursor += n;`,
        `}`,
      ];
    }
    case "composite":
      imports.add(codecFile(kind.type), codecName(kind.type));
      return [`cursor += ${codecName(kind.type)}.encodedSizeAt(data, cursor);`];
    case "option":
      imports.lib(LIBS.Bool);
      return [
        `if (Bool.decodeAt(data, cursor)) {`,
        `++cursor;`,
        ...skipStmts(f, kind.inner, payloadError, imports),
        `} else {`,
        `++cursor;`,
        `}`,
      ];
  }
}

/** Statements that decode one field from `src` at `cursor` into `target`, moving `cursor` past it. */
function decodeStmts(
  kind: Kind,
  src: string,
  target: string,
  has: string,
  imports: Imports,
): string[] {
  switch (kind.tag) {
    case "fixed":
      imports.lib(kind.lib);
      return [
        `${target} = ${kind.lib.name}.decodeAt(${src}, cursor);`,
        advance(kind.size),
      ];
    case "compact": {
      imports.lib(LIBS.Compact);
      const cast = kind.bits === 256 ? "v" : `UnsignedUtils.toU${kind.bits}(v)`;
      if (kind.bits !== 256) imports.lib(LIBS.UnsignedUtils);
      return [
        `{`,
        `(uint256 v, uint256 n) = Compact.decodeAt(${src}, cursor);`,
        `${target} = ${cast};`,
        `cursor += n;`,
        `}`,
      ];
    }
    case "composite":
      imports.add(codecFile(kind.type), codecName(kind.type));
      return [
        `{`,
        `uint256 n;`,
        `(${target}, n) = ${codecName(kind.type)}.decodeAt(${src}, cursor);`,
        `cursor += n;`,
        `}`,
      ];
    case "option":
      imports.lib(LIBS.Bool);
      return [
        `${has} = Bool.decodeAt(${src}, cursor);`,
        `++cursor;`,
        `if (${has}) {`,
        ...decodeStmts(kind.inner, src, target, "", imports),
        `}`,
      ];
  }
}

const advance = (size: number) =>
  size === 1 ? `++cursor;` : `cursor += ${size};`;

const natspecLines = (tag: string, text: string) =>
  text ? [`/// ${tag} ${text}`] : [];

function fieldDocs(f: Field): string[][] {
  const docs = f.docs || `The \`${f.name}\` field.`;
  if (f.kind.tag !== "option") return [[`/// @custom:property ${docs}`]];
  return [
    [
      `/// @custom:property Whether \`${f.name}\` is present. If false, \`${f.name}\` is ignored.`,
    ],
    [
      `/// @custom:property ${docs} Only meaningful if \`${hasName(f)}\` is true.`,
    ],
  ];
}

function structDecl(
  name: string,
  docs: string,
  fields: Field[],
  imports: Imports,
): string {
  const lines = [...natspecLines("@notice", docs), `struct ${name} {`];
  for (const f of fields) {
    const decls = declare(f, "", imports);
    const docLines = fieldDocs(f);
    decls.forEach((d, i) => lines.push(...docLines[i], `${d};`));
  }
  lines.push(`}`);
  return lines.join("\n");
}

const HEADER = (source: string) =>
  `// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

// Generated by codegen/xcm/generate.ts from \`${source}\`. Do not edit by hand.
// Structs keep the field order of the metadata; they live in memory, so packing does not matter.
// solhint-disable gas-struct-packing
`;

const CODEC_DOCS = (name: string, typePath: string) =>
  `/// @title SCALE Codec for \`${name}\`
/// @notice SCALE-compliant encoder/decoder for the \`${name}\` type (\`${typePath}\`).
/// @dev SCALE reference: https://docs.polkadot.com/polkadot-protocol/basics/data-encoding`;

function emitStruct(m: Extract<Model, { tag: "struct" }>): {
  type: string;
  codec: string;
} {
  const name = m.cfg.name;
  const typeImports = new Imports(m.cfg.dir);
  const body: string[] = [structDecl(name, m.docs, m.fields, typeImports)];
  if (m.cfg.constructor) {
    const params = m.fields.flatMap((f) => declare(f, " memory", typeImports));
    const args = m.fields.flatMap((f) =>
      f.kind.tag === "option" ? [hasName(f), f.name] : [f.name],
    );
    body.push(`/// @notice Constructs a \`${name}\` from its fields.
${m.fields.map((f) => `/// @param ${f.name} ${f.docs || f.name}`).join("\n")}
/// @return A \`${name}\` with the given fields.
function ${m.cfg.constructor}(${params.join(", ")}) pure returns (${name} memory) {
    return ${name}({${args.map((a) => `${a}: ${a}`).join(", ")}});
}`);
  }

  const imports = new Imports(m.cfg.dir);
  imports.add(typeFile(m.cfg), name);
  const v = lowerFirst(name);
  const skip = m.fields.flatMap((f) =>
    skipStmts(f, f.kind, `Invalid${name}Payload`, imports),
  );
  const decode = m.fields.flatMap((f) =>
    decodeStmts(
      f.kind,
      "data",
      `${v}.${f.name}`,
      `${v}.${hasName(f)}`,
      imports,
    ),
  );
  const codec = `${CODEC_DOCS(name, m.path)}
library ${codecName(m.cfg)} {
    error Invalid${name}Length();
    error Invalid${name}Payload();

    /// @notice Encodes a \`${name}\` into SCALE format.
    /// @param ${v} The \`${name}\` to encode.
    /// @return SCALE-encoded byte sequence.
    function encode(${name} memory ${v}) internal pure returns (bytes memory) {
        return ${encodeFields(m.fields, `${v}.`, imports)};
    }

    /// @notice Returns the number of bytes that the \`${name}\` at \`offset\` occupies, validating it.
    /// @param data The byte sequence containing the encoded \`${name}\`.
    /// @param offset The starting index in \`data\`.
    /// @return The number of bytes that the \`${name}\` occupies.
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        if (!(offset < data.length)) revert Invalid${name}Length();
        uint256 cursor = offset;
        ${skip.join("\n")}
        if (cursor > data.length) revert Invalid${name}Length();
        return cursor - offset;
    }

    /// @notice Decodes a \`${name}\` from the start of \`data\`.
    /// @param data The SCALE-encoded byte sequence.
    /// @return ${v} The decoded \`${name}\`.
    /// @return bytesRead The number of bytes read.
    function decode(bytes memory data) internal pure returns (${name} memory ${v}, uint256 bytesRead) {
        return decodeAt(data, 0);
    }

    /// @notice Decodes a \`${name}\` at \`offset\`.
    /// @param data The SCALE-encoded byte sequence.
    /// @param offset The byte offset to start decoding from.
    /// @return ${v} The decoded \`${name}\`.
    /// @return bytesRead The number of bytes read.
    function decodeAt(bytes memory data, uint256 offset) internal pure returns (${name} memory ${v}, uint256 bytesRead) {
        if (!(offset < data.length)) revert Invalid${name}Length();
        uint256 cursor = offset;
        ${decode.join("\n")}
        bytesRead = cursor - offset;
    }
}`;
  return {
    type: `${HEADER(m.path)}\n${typeImports.render()}\n\n${body.join("\n\n")}\n`,
    codec: `${HEADER(m.path)}\n${imports.render()}\n\n${codec}\n`,
  };
}

function emitEnum(m: Extract<Model, { tag: "enum" }>): {
  type: string;
  codec: string;
} {
  const name = m.cfg.name;
  const enumName = `${name}Variant`;
  const payloadError = `Invalid${name}Payload`;
  const hasConstraints = m.variants.some((v) =>
    v.fields.some((f) => f.min !== undefined || f.max !== undefined),
  );
  const withFields = m.variants.filter((v) => v.fields.length);

  // ---- X.sol: discriminant, params structs, the type, constructors
  const ti = new Imports(m.cfg.dir);
  const out: string[] = [];
  out.push(
    [
      `/// @dev Discriminant for the variants of \`${name}\`. Each variant determines how \`payload\` is laid out.`,
      `enum ${enumName} {`,
      m.variants
        .map(
          (v) =>
            `${natspecLines("@custom:variant", v.docs || v.name).join("\n")}\n${v.name}`,
        )
        .join(",\n"),
      `}`,
    ].join("\n"),
  );
  for (const v of withFields) {
    out.push(
      structDecl(
        `${v.name}Params`,
        `Parameters for a \`${v.name}\` ${lowerFirst(name)}.`,
        v.fields,
        ti,
      ),
    );
  }
  out.push(`/// @notice ${m.docs || name}
struct ${name} {
    /// @custom:property The variant of the ${lowerFirst(name)}, which determines how to interpret \`payload\`. See \`${enumName}\`.
    ${enumName} variant;
    /// @custom:property The SCALE-encoded fields of the variant.
    bytes payload;
}`);
  if (hasConstraints) out.push(`error ${payloadError}();`);
  for (const v of m.variants) {
    const fn = lowerFirst(v.name);
    if (!v.fields.length) {
      out.push(`/// @notice Creates a \`${v.name}\` ${lowerFirst(name)}.
/// @return A \`${name}\` with an empty payload.
function ${fn}() pure returns (${name} memory) {
    return ${name}({variant: ${enumName}.${v.name}, payload: ""});
}`);
      continue;
    }
    const checks = v.fields.flatMap((f) =>
      constraintCheck(f, `params.${f.name}`, payloadError),
    );
    out.push(`/// @notice Creates a \`${v.name}\` ${lowerFirst(name)}.
/// @param params Parameters for the variant.
/// @return A \`${name}\` holding the encoded parameters.
function ${fn}(${v.name}Params memory params) pure returns (${name} memory) {
    ${checks.join("\n")}
    return ${name}({variant: ${enumName}.${v.name}, payload: ${encodeFields(v.fields, "params.", ti)}});
}`);
  }

  // ---- XCodec.sol
  const ci = new Imports(m.cfg.dir);
  ci.add(
    typeFile(m.cfg),
    name,
    enumName,
    ...withFields.map((v) => `${v.name}Params`),
  );
  ci.lib(LIBS.BytesUtils);
  // Variants without fields need no branch: the range check covers them.
  const sizeBranches = withFields.map((v) => {
    const stmts = v.fields.flatMap((f) =>
      skipStmts(f, f.kind, payloadError, ci),
    );
    return `if (variant == uint8(${enumName}.${v.name})) {\n${stmts.join("\n")}\n}`;
  });
  const helpers = withFields.map((v) => {
    const stmts = v.fields.flatMap((f) =>
      decodeStmts(
        f.kind,
        `${lowerFirst(name)}.payload`,
        `params.${f.name}`,
        `params.${hasName(f)}`,
        ci,
      ),
    );
    return `/// @notice Decodes the parameters of a \`${v.name}\` ${lowerFirst(name)}. Reverts if it is another variant.
    /// @param ${lowerFirst(name)} The \`${name}\` to decode.
    /// @return params The decoded parameters.
    function as${v.name}(${name} memory ${lowerFirst(name)}) internal pure returns (${v.name}Params memory params) {
        _assertVariant(${lowerFirst(name)}, ${enumName}.${v.name});
        uint256 cursor = 0;
        ${stmts.join("\n")}
    }`;
  });
  const n = lowerFirst(name);
  const codec = `${CODEC_DOCS(name, m.path)}
library ${codecName(m.cfg)} {
    error Invalid${name}Length();
    error Invalid${name}Variant(uint8 variant);
    error ${payloadError}();

    /// @notice Encodes a \`${name}\` into SCALE format: the variant index followed by its payload.
    /// @param ${n} The \`${name}\` to encode.
    /// @return SCALE-encoded byte sequence.
    function encode(${name} memory ${n}) internal pure returns (bytes memory) {
        return abi.encodePacked(uint8(${n}.variant), ${n}.payload);
    }

    /// @notice Returns the number of bytes that the \`${name}\` at \`offset\` occupies, validating it.
    /// @param data The byte sequence containing the encoded \`${name}\`.
    /// @param offset The starting index in \`data\`.
    /// @return The number of bytes that the \`${name}\` occupies, including the variant index.
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        if (!(offset < data.length)) revert Invalid${name}Length();
        uint8 variant = uint8(data[offset]);
        if (variant > uint8(type(${enumName}).max)) revert Invalid${name}Variant(variant);
        uint256 cursor = offset + 1;
        ${sizeBranches.join(" else ")}
        if (cursor > data.length) revert Invalid${name}Length();
        return cursor - offset;
    }

    /// @notice Decodes a \`${name}\` from the start of \`data\`.
    /// @param data The SCALE-encoded byte sequence.
    /// @return ${n} The decoded \`${name}\`.
    /// @return bytesRead The number of bytes read.
    function decode(bytes memory data) internal pure returns (${name} memory ${n}, uint256 bytesRead) {
        return decodeAt(data, 0);
    }

    /// @notice Decodes a \`${name}\` at \`offset\`.
    /// @param data The SCALE-encoded byte sequence.
    /// @param offset The byte offset to start decoding from.
    /// @return ${n} The decoded \`${name}\`.
    /// @return bytesRead The number of bytes read.
    function decodeAt(bytes memory data, uint256 offset) internal pure returns (${name} memory ${n}, uint256 bytesRead) {
        bytesRead = encodedSizeAt(data, offset);
        ${n} = ${name}({
            variant: ${enumName}(uint8(data[offset])),
            payload: BytesUtils.copy(data, offset + 1, bytesRead - 1)
        });
    }

    ${helpers.join("\n\n")}

    function _assertVariant(${name} memory ${n}, ${enumName} expected) private pure {
        if (${n}.variant != expected) revert Invalid${name}Variant(uint8(${n}.variant));
    }
}`;
  return {
    type: `${HEADER(m.path)}\n${ti.render()}\n\n${out.join("\n\n")}\n`,
    codec: `${HEADER(m.path)}\n${ci.render()}\n\n${codec}\n`,
  };
}

// ---------------------------------------------------------------- main

async function format(source: string): Promise<string> {
  return prettier.format(source, {
    filepath: "x.sol",
    plugins: [solidityPlugin],
  });
}

for (const [typePath, cfg] of Object.entries(config.types)) {
  if (!cfg.generate) continue;
  const m = modelOf(typePath, cfg);
  const files = m.tag === "struct" ? emitStruct(m) : emitEnum(m);
  mkdirSync(path.join(ROOT, cfg.dir), { recursive: true });
  for (const [file, source] of [
    [typeFile(cfg), files.type],
    [codecFile(cfg), files.codec],
  ]) {
    writeFileSync(path.join(ROOT, file), await format(source));
    console.log(`• Generated ${file}`);
  }
}
