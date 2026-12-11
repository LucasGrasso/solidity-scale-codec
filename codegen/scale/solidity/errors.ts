import type { ErrorSpec } from "../model/types.ts";

/** Parses `Name()` or `Name(uint256 length)`. */
export function parseError(spec: string): ErrorSpec {
  const m = /^(\w+)\(((?:\w+ \w+)?)\)$/.exec(spec);
  if (!m) throw new Error(`bad error spec: ${spec}`);
  return { name: m[1], param: m[2] || undefined };
}

/** `revert E(arg);` for a configured error, or `revert Fallback();` when there is none. */
export const revert = (
  e: ErrorSpec | undefined,
  fallback: string,
  arg: string,
) => (e ? `revert ${e.name}(${e.param ? arg : ""});` : `revert ${fallback}();`);

/** Error declarations of one file or library, deduplicated by name, in insertion order. */
export class ErrorSet {
  private readonly decls = new Map<string, string>();

  /** Declares `e`, or the parameterless `fallback` when `e` is undefined. */
  add(e: ErrorSpec | undefined, fallback?: string) {
    if (e) this.decls.set(e.name, `error ${e.name}(${e.param ?? ""});`);
    else if (fallback) this.decls.set(fallback, `error ${fallback}();`);
  }

  addRaw(name: string, decl: string) {
    this.decls.set(name, decl);
  }

  render() {
    return [...this.decls.values()].join("\n");
  }
}
