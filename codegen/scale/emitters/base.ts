import { readFileSync } from "fs";
import { CodecContext } from "../codegen/context.ts";
import { DepthCodegen } from "../codegen/depth.ts";
import { FieldEncoder } from "../codegen/encoder.ts";
import { FieldReader } from "../codegen/reader.ts";
import type { Model } from "../model/types.ts";
import { Imports } from "../solidity/imports.ts";
import { LIBS } from "../solidity/libs.ts";
import { errorNames, lowerFirst, names } from "../solidity/names.ts";
import { decodeFns, sizeFnDocs } from "./docs.ts";
import type { EmitEnvironment } from "./environment.ts";

/** The two files generated for a type: `X.sol` (the type and constructors) and `XCodec.sol`. */
export type TypeOutput = { type: string; codec: string };

/**
 * `encodeArray` for item types of lists. Appending copies the result so far for each item, but
 * the compiler's copy is cheap, so it wins for short lists. For enums with data, long lists are
 * sized first and written once (see `test/benchmarks/Gas.t.sol`).
 */
const SINGLE_BUFFER_THRESHOLD = 32;

/**
 * Generates the Solidity for one type. Each representation (`Repr`) has a subclass; this class
 * holds what they share: imports, the field code generators, docs, and assembling the files.
 */
export abstract class TypeEmitter {
  protected readonly m: Model;
  protected readonly env: EmitEnvironment;
  /** Imports of `X.sol`. */
  protected readonly typeImports: Imports;
  /** Imports of `XCodec.sol`. */
  protected readonly codecImports: Imports;

  constructor(m: Model, env: EmitEnvironment) {
    this.m = m;
    this.env = env;
    this.typeImports = new Imports(m.cfg.dir, names.typeFile(m));
    this.codecImports = new Imports(m.cfg.dir, names.codecFile(m));
  }

  abstract emit(): TypeOutput;

  // ---- naming

  protected get name() {
    return this.m.cfg.name;
  }
  /** The parameter name for a value of this type, e.g. `junction`. */
  protected get param() {
    return lowerFirst(this.m.cfg.name);
  }
  protected get codecName() {
    return names.codec(this.m);
  }
  protected get errors() {
    return {
      length: errorNames.length(this.m),
      variant: errorNames.variant(this.m),
      payload: errorNames.payload(this.m),
      count: errorNames.count(this.m),
    };
  }

  // ---- field code generators

  protected codecContext(counting = false): CodecContext {
    const { project, depth } = this.env;
    return new CodecContext(
      this.m,
      this.codecImports,
      project.limits,
      depth,
      counting,
    );
  }
  protected reader(counting = false) {
    return new FieldReader(this.codecContext(counting));
  }
  protected encoder(imp: Imports) {
    return new FieldEncoder(imp, this.errors.payload);
  }

  // ---- shared functions

  protected bytesCheck() {
    return `if (!(offset < data.length)) revert ${this.errors.length}();`;
  }

  protected codecDocs() {
    return `/// @title SCALE Codec for \`${this.name}\`
/// @notice SCALE-compliant encoder/decoder for the \`${this.name}\` type (\`${this.m.path}\`).
/// @dev SCALE reference: https://docs.polkadot.com/polkadot-protocol/basics/data-encoding`;
  }

  protected sizeFnDocs() {
    return sizeFnDocs(this.m);
  }

  /** `decode` and `decodeAt`, with `body` as the body of `decodeAt`. */
  protected decodeFns(body: string): string {
    return decodeFns(this.m, body);
  }

  /** The functions every codec may end with: `encodeArray` for list items, `depthAt` for deep types. */
  protected trailingFns(): string[] {
    const fns: string[] = [];
    if (this.env.listItems.has(this.m)) fns.push(this.encodeArrayFn());
    const depthFn = new DepthCodegen(this.codecContext()).depthAtFn();
    if (depthFn) fns.push(depthFn);
    return fns;
  }

  private encodeArrayFn(): string {
    const name = this.name;
    const imp = this.codecImports;
    imp.lib(LIBS.Compact);
    const docs = `/// @notice Encodes a list of \`${name}\`: a compact length followed by each item.
    /// @param items The items to encode.
    /// @return result SCALE-encoded byte sequence.`;
    const payload = this.m.repr === "payload";
    // The single-buffer path only pays off for long lists; skip it when no list can be that long.
    const long = this.env.listItems.get(this.m)! >= SINGLE_BUFFER_THRESHOLD;
    const item = payload
      ? "uint8(items[i].variant), items[i].payload"
      : "encode(items[i])";
    const append = `result = Compact.encode(length);
        for (uint256 i = 0; i < length; ++i) {
            result = abi.encodePacked(result, ${item});
        }`;
    if (!payload || !long) {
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

  // ---- assembling the files

  protected library(errors: string, fns: string[]): string {
    return `${this.codecDocs()}
library ${this.codecName} {
    ${errors}

    ${fns.join("\n\n")}
}`;
  }

  /** Assembles both files; the type file gets the handwritten `extras/<Type>.sol` appended. */
  protected finish(typeBody: string[], codec: string): TypeOutput {
    const ex = this.extras();
    if (ex.body) typeBody.push(ex.body);
    const header = this.env.header(this.m.path);
    return {
      type: `${header}\n${this.typeImports.render()}\n${ex.imports.join("\n")}\n\n${typeBody.join("\n\n")}\n`,
      codec: `${header}\n${this.codecImports.render()}\n\n${codec}\n`,
    };
  }

  /** Handwritten functions appended to a generated `X.sol`, with their imports (relative to the type's directory). */
  private extras(): { imports: string[]; body: string } {
    const file = this.env.project.extrasFile(this.name);
    if (!file) return { imports: [], body: "" };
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
}
