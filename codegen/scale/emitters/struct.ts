import { endsBare, startsBare } from "../codegen/checks.ts";
import { addFieldErrors } from "../codegen/encoder.ts";
import { ErrorSet } from "../solidity/errors.ts";
import { declare, structDecl } from "../solidity/declarations.ts";
import { TypeEmitter, type TypeOutput } from "./base.ts";
import { NestingCodegen } from "./nesting.ts";

/** A composite type, as a Solidity struct. */
export class StructEmitter extends TypeEmitter {
  emit(): TypeOutput {
    const { m, name } = this;
    const body = [structDecl(name, m.docs, m.fields, this.typeImports)];
    if (m.cfg.structConstructor) body.push(this.constructorFn());

    const ci = this.codecImports;
    ci.model(m);
    const errors = new ErrorSet();
    errors.add(undefined, this.errors.length);
    for (const f of m.fields) addFieldErrors(f, errors, this.errors.payload);
    const get = (n: string) => `${this.param}.${n}`;
    const encoder = this.encoder(ci);
    const checks = m.fields.flatMap((f) => encoder.checks(f, get));
    const fns: string[] = [];
    fns.push(`/// @notice Encodes a \`${name}\` into SCALE format.
    /// @param ${this.param} The \`${name}\` to encode.
    /// @return SCALE-encoded byte sequence.
    function encode(${name} memory ${this.param}) internal pure returns (bytes memory) {
        ${checks.join("\n")}
        return ${encoder.fields(m.fields, get)};
    }`);
    if (this.env.project.rules.forType(m.path, "nesting")) {
      fns.push(...new NestingCodegen(this.env, m, ci, errors).containerFns());
    } else {
      fns.push(...this.sizeAndDecodeFns());
    }
    fns.push(...this.trailingFns());
    return this.finish(body, this.library(errors.render(), fns));
  }

  /** A free function that builds the struct from positional arguments. */
  private constructorFn(): string {
    const { m, name } = this;
    const params = m.fields.flatMap((f) =>
      declare(f, " memory", this.typeImports),
    );
    const args = params.map((p) => p.split(" ").at(-1)!);
    return `/// @notice Constructs a \`${name}\` from its fields.
${args.map((a) => `/// @param ${a} The \`${a}\` field.`).join("\n")}
/// @return A \`${name}\` with the given fields.
function ${m.cfg.structConstructor}(${params.join(", ")}) pure returns (${name} memory) {
    return ${name}({${args.map((a) => `${a}: ${a}`).join(", ")}});
}`;
  }

  private sizeAndDecodeFns(): string[] {
    const { m } = this;
    const reader = this.reader();
    const get = (n: string) => `${this.param}.${n}`;
    const skip = m.fields.flatMap((f) => reader.skip(f));
    const decode = m.fields.flatMap((f) => reader.decode(f, "data", get));
    return [
      `${this.sizeFnDocs()}
    function encodedSizeAt(bytes memory data, uint256 offset) internal pure returns (uint256) {
        ${startsBare(m.fields) ? this.bytesCheck() : ""}
        uint256 cursor = offset;
        ${skip.join("\n")}
        ${endsBare(m.fields) ? `if (cursor > data.length) revert ${this.errors.length}();` : ""}
        return cursor - offset;
    }`,
      this.decodeFns(
        `${m.fields.length ? this.bytesCheck() : ""}
        uint256 cursor = offset;
        ${decode.join("\n")}
        bytesRead = cursor - offset;`,
      ),
    ];
  }
}
