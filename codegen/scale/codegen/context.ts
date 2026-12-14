import type { LimitTable } from "../inputs/limits.ts";
import type { DepthAnalysis } from "../model/depth.ts";
import type { Model } from "../model/types.ts";
import type { Imports } from "../solidity/imports.ts";
import { errorNames } from "../solidity/names.ts";

/** What field-level code generation needs to know about the codec it writes into. */
export class CodecContext {
  /** The type whose codec is being generated. */
  readonly model: Model;
  /** The codec file's imports, which generated statements add to. */
  readonly imp: Imports;
  readonly limits: LimitTable;
  readonly depth: DepthAnalysis;
  /**
   * Inside a nesting item's `_sizeAndCountAt`: sizing tracks `depth` and the instruction `count`,
   * and recursive fields are sized by the nesting functions.
   */
  readonly counting: boolean;

  constructor(
    model: Model,
    imp: Imports,
    limits: LimitTable,
    depth: DepthAnalysis,
    counting = false,
  ) {
    this.model = model;
    this.imp = imp;
    this.limits = limits;
    this.depth = depth;
    this.counting = counting;
  }

  /** The same codec, outside the counting functions. */
  plain(): CodecContext {
    return new CodecContext(this.model, this.imp, this.limits, this.depth);
  }

  /** The error raised for a malformed payload or field. */
  get payloadError(): string {
    return errorNames.payload(this.model);
  }
}
