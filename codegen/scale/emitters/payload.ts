import { endsBare } from "../codegen/checks.ts";
import { DepthCodegen } from "../codegen/depth.ts";
import { addFieldErrors } from "../codegen/encoder.ts";
import type { Variant } from "../model/types.ts";
import { ErrorSet } from "../solidity/errors.ts";
import { structDecl } from "../solidity/declarations.ts";
import { LIBS } from "../solidity/libs.ts";
import { lowerFirst, names, safeName } from "../solidity/names.ts";
import { TypeEmitter, type TypeOutput } from "./base.ts";
import { NestingCodegen } from "./nesting.ts";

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

/**
 * An enum with data, as `{variant, bytes payload}`: the payload holds the variant's encoded fields,
 * built by one constructor per variant and read back by one `as<Variant>` helper per variant.
 */
export class PayloadEnumEmitter extends TypeEmitter {
  private get variantEnum() {
    return names.variantEnum(this.m);
  }
  /** Variants the runtime uses. */
  private get real() {
    return this.m.variants.filter((v) => !v.reserved);
  }
  private get withFields() {
    return this.real.filter((v) => v.fields.length);
  }

  emit(): TypeOutput {
    const body = this.typeFile();
    return this.finish(body, this.codecFile());
  }

  // ---- X.sol: the variant enum, params structs, the type, and constructors

  private typeFile(): string[] {
    const { m, name, variantEnum } = this;
    const body: string[] = [];
    body.push(
      [
        `/// @dev Discriminant for the variants of \`${name}\`. Each variant determines how \`payload\` is laid out.`,
        `enum ${variantEnum} {`,
        m.variants
          .map((v) => `/// @custom:variant ${v.docs || v.name}\n${v.name}`)
          .join(",\n"),
        `}`,
      ].join("\n"),
    );
    for (const v of this.withFields)
      body.push(
        structDecl(
          v.params,
          `Parameters for a \`${v.name}\` ${lowerFirst(name)}.`,
          v.fields,
          this.typeImports,
        ),
      );
    body.push(`/// @notice ${m.docs || name}
struct ${name} {
    /// @custom:property The variant of the ${lowerFirst(name)}, which determines how to interpret \`payload\`. See \`${variantEnum}\`.
    ${variantEnum} variant;
    /// @custom:property The SCALE-encoded fields of the variant.
    bytes payload;
}`);
    const freeErrors = new ErrorSet();
    const constructors: string[] = [];
    if (m.cfg.unitConstructor) {
      body.push(`/// @notice Parameters for a fieldless \`${name}\`.
struct UnitParams {
    /// @custom:property The variant. It must have no fields.
    ${variantEnum} variant;
}`);
      freeErrors.add(undefined, this.errors.payload);
      constructors.push(this.unitConstructor());
    }
    for (const v of this.real) {
      if (!v.fields.length && m.cfg.unitConstructor) continue;
      constructors.push(this.constructorFn(v, freeErrors));
    }
    const fe = freeErrors.render();
    if (fe) body.push(fe);
    body.push(...constructors);
    return body;
  }

  private unitConstructor(): string {
    const { m, name, variantEnum } = this;
    const notUnit = m.variants.filter((v) => v.reserved || v.fields.length);
    return `/// @notice Creates a fieldless \`${name}\`.
/// @param params The variant, which must have no fields.
/// @return A \`${name}\` with an empty payload.
function unit(UnitParams memory params) pure returns (${name} memory) {
    ${notUnit.map((v) => `if (params.variant == ${variantEnum}.${v.name}) revert ${this.errors.payload}();`).join("\n")}
    return ${name}({variant: params.variant, payload: ""});
}`;
  }

  /** The free function that builds variant `v`, declaring the errors its checks raise in `freeErrors`. */
  private constructorFn(v: Variant, freeErrors: ErrorSet): string {
    const { name, variantEnum } = this;
    const fn = safeName(lowerFirst(v.name));
    if (!v.fields.length)
      return `/// @notice Creates a \`${v.name}\` ${lowerFirst(name)}.
/// @return A \`${name}\` with an empty payload.
function ${fn}() pure returns (${name} memory) {
    return ${name}({variant: ${variantEnum}.${v.name}, payload: ""});
}`;
    const get = (x: string) => `params.${x}`;
    const encoder = this.encoder(this.typeImports);
    const checks = v.fields.flatMap((f) => encoder.checks(f, get));
    this.declareRaised(checks, freeErrors);
    return `/// @notice Creates a \`${v.name}\` ${lowerFirst(name)}.
/// @param params Parameters for the variant.
/// @return A \`${name}\` holding the encoded parameters.
function ${fn}(${v.params} memory params) pure returns (${name} memory) {
    ${checks.join("\n")}
    return ${name}({variant: ${variantEnum}.${v.name}, payload: ${encoder.fields(v.fields, get)}});
}`;
  }

  /** Declares only the errors that `checks` raise; ordering is not checked when encoding. */
  private declareRaised(checks: string[], errors: ErrorSet) {
    const payloadErr = this.errors.payload;
    const raised = checks
      .map((c) => /revert (\w+)\(/.exec(c)?.[1])
      .filter((e): e is string => !!e);
    if (raised.includes(payloadErr)) errors.add(undefined, payloadErr);
    const specs = this.env.project.rules.errorSpecs();
    for (const used of raised)
      if (used !== payloadErr) errors.add(specs.find((e) => e.name === used));
  }

  // ---- XCodec.sol

  private codecFile(): string {
    const { m, name, param: n, variantEnum, errors: errs } = this;
    const ci = this.codecImports;
    ci.add(
      names.typeFile(m),
      name,
      variantEnum,
      ...this.withFields.map((v) => v.params),
    );
    ci.lib(LIBS.BytesUtils);
    const errors = new ErrorSet();
    errors.add(undefined, errs.length);
    errors.addRaw(errs.variant, `error ${errs.variant}(uint8 variant);`);
    errors.add(undefined, errs.payload);
    for (const v of this.real)
      for (const f of v.fields) addFieldErrors(f, errors, errs.payload);

    const fns: string[] = [];
    fns.push(`/// @notice Encodes a \`${name}\` into SCALE format: the variant index followed by its payload.
    /// @param ${n} The \`${name}\` to encode.
    /// @return SCALE-encoded byte sequence.
    function encode(${name} memory ${n}) internal pure returns (bytes memory) {
        return abi.encodePacked(uint8(${n}.variant), ${n}.payload);
    }`);
    if (m.nesting) {
      fns.push(
        ...new NestingCodegen(this.env, m, ci, errors).itemFns(
          this.sizeBody(true),
        ),
      );
    } else {
      fns.push(`${this.sizeFnDocs()}
    // solhint-disable-next-line function-max-lines
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        ${this.sizeBody(false)}
    }`);
      fns.push(
        this.decodeFns(
          `bytesRead = encodedSizeAt(data, offset);
        ${n} = ${name}({
            variant: ${variantEnum}(uint8(data[offset])),
            payload: BytesUtils.copy(data, offset + 1, bytesRead - 1)
        });`,
        ),
      );
    }
    fns.push(...this.helperFns());
    fns.push(...this.trailingFns());
    fns.push(`function _assertVariant(${name} memory ${n}, ${variantEnum} expected) private pure {
        if (${n}.variant != expected) revert ${errs.variant}(uint8(${n}.variant));
    }`);
    return this.library(errors.render(), fns);
  }

  /**
   * The body of the sizing function: a branch tree over the variants. With `counting` (a nesting
   * item), it also counts instructions and checks the depth limit.
   */
  private sizeBody(counting: boolean): string {
    const { m, variantEnum, errors: errs } = this;
    const ctx = this.codecContext(counting);
    const reader = this.reader(counting);
    const depth = new DepthCodegen(ctx);
    const leaves: Leaf[] = [];
    for (const v of m.variants) {
      const stmts = v.reserved
        ? [`revert ${errs.variant}(variant);`]
        : [
            ...v.fields.flatMap((f) => reader.skip(f)),
            ...(counting ? depth.variantGuard(v) : []),
          ];
      // Groups contiguous variants that are sized by the same statements.
      const key = stmts.join("\n");
      const last = leaves.at(-1);
      if (last && last.key === key) last.to = v.index;
      else leaves.push({ from: v.index, to: v.index, stmts, key });
    }
    const tree = branchTree(leaves, "variant");
    return `${this.bytesCheck()}
        uint8 variant = uint8(data[offset]);
        if (variant > uint8(type(${variantEnum}).max)) revert ${errs.variant}(variant);
        uint256 cursor = offset + 1;
        ${counting ? "count = 1;" : ""}
        ${tree.join("\n")}
        ${this.real.some((v) => endsBare(v.fields)) ? `if (cursor > data.length) revert ${errs.length}();` : ""}
        ${counting ? "size = cursor - offset;" : "return cursor - offset;"}`;
  }

  /** `as<Variant>` helpers: decode the payload, and check that nothing is left over. */
  private helperFns(): string[] {
    const { name, param: n, variantEnum } = this;
    const payloadErr = this.errors.payload;
    const reader = this.reader(!!this.m.nesting);
    return this.real.map((v) => {
      if (!v.fields.length)
        return `/// @notice Checks that a \`${name}\` is a \`${v.name}\`, which has no fields. Reverts otherwise.
    /// @param ${n} The \`${name}\` to check.
    function ${v.helper}(${name} memory ${n}) internal pure {
        _assertVariant(${n}, ${variantEnum}.${v.name});
        if (${n}.payload.length != 0) revert ${payloadErr}();
    }`;
      const stmts = v.fields.flatMap((f) =>
        reader.decode(f, `${n}.payload`, (x) => `params.${x}`),
      );
      return `/// @notice Decodes the parameters of a \`${v.name}\` ${lowerFirst(name)}. Reverts if it is another variant.
    /// @param ${n} The \`${name}\` to decode.
    /// @return params The decoded parameters.
    function ${v.helper}(${name} memory ${n}) internal pure returns (${v.params} memory params) {
        _assertVariant(${n}, ${variantEnum}.${v.name});
        uint256 cursor = 0;
        ${stmts.join("\n")}
        if (cursor != ${n}.payload.length) revert ${payloadErr}();
    }`;
    });
  }
}
