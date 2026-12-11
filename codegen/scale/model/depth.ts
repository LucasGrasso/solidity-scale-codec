// Decoding depth, as parity-scale-codec counts it.
//
// polkadot-sdk decodes XCM with a depth limit (`decode_all_with_depth_limit(MAX_XCM_DECODE_DEPTH)`).
// parity-scale-codec 3.7 adds a level for each `Vec` of non-primitive items (`decode_vec_from_items`)
// and each `Box`/`Rc`/`Arc` (`decode_wrapped`); byte vectors, arrays, options and enums add none.
// So every `Xcm`, every list here (their items are types), and every boxed value (`boxed` in
// rules.json) adds one. A list adds its level even when empty.
//
// Depth only matters when a type has a `nesting` rule, which names the limit. Without one, every
// depth is 0 and no `depthAt` functions are generated.
import type { RuleBook } from "../inputs/rules.ts";
import { allFields, type Kind, type Model } from "./types.ts";

export class DepthAnalysis {
  private readonly rules: RuleBook;
  private readonly enabled: boolean;
  private readonly memo = new Map<Model, number>();

  constructor(rules: RuleBook) {
    this.rules = rules;
    this.enabled = rules.hasNesting();
  }

  /** The name of the depth limit, from the nesting rule. */
  limitName(): string {
    return this.rules.rules.find((r) => r.rule === "nesting")?.maxDepth ?? "";
  }

  /** The most levels a value of `m` can add. Programs (`Xcm`, `Instruction`) are checked by the nesting functions. */
  ofModel(m: Model): number {
    if (!this.enabled || m.nesting || this.rules.isNestingContainer(m.path))
      return 0;
    const memo = this.memo.get(m);
    if (memo !== undefined) return memo;
    let d = 0;
    if (m.repr === "counted") {
      d = (m.counted!.boxed ? 1 : 0) + this.ofModel(m.counted!.item);
    } else {
      for (const f of allFields(m)) d = Math.max(d, this.ofKind(f.kind));
    }
    this.memo.set(m, d);
    return d;
  }

  /** The most levels a value of kind `k` can add. */
  ofKind(k: Kind): number {
    if (!this.enabled) return 0;
    switch (k.tag) {
      case "list":
        return 1 + this.ofModel(k.item);
      case "ref":
        return this.ofModel(k.model);
      case "option":
        return this.ofKind(k.inner);
      case "tuple":
        return Math.max(0, ...k.items.map((i) => this.ofKind(i.kind)));
      default:
        return 0;
    }
  }
}
