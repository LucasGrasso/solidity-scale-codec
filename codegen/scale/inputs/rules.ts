import type { ErrorSpec } from "../model/types.ts";
import { parseError } from "../solidity/errors.ts";
import type { UsageTracker } from "./usage.ts";

export type RuleKind =
  | "nonZero"
  | "maxLength"
  | "ordered"
  | "nesting"
  | "range"
  | "boxed";

/** A decoding rule that metadata cannot express. See the project's `rules.json`. */
export type Rule = {
  type: string;
  variant?: string;
  field?: string;
  rule: RuleKind;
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

export type RulesFile = { limitErrors: Record<string, string>; rules: Rule[] };

/** Required keys of each rule, checked on load so that a missing key fails here and not in the output. */
const REQUIRED_KEYS: Record<RuleKind, (keyof Rule)[]> = {
  nonZero: ["field", "error"],
  maxLength: ["field", "limit"],
  ordered: ["field", "hook", "hookFile", "error"],
  nesting: ["field", "maxDepth", "depthError", "maxTotal"],
  range: ["field"],
  boxed: [],
};

/** The rules of a project, validated on load, with lookups that record what they apply. */
export class RuleBook {
  readonly rules: Rule[];
  private readonly limitErrors: Record<string, string>;
  private readonly usage: UsageTracker;

  constructor(file: RulesFile, usage: UsageTracker) {
    this.rules = file.rules;
    this.limitErrors = file.limitErrors;
    this.usage = usage;
    for (const r of this.rules) RuleBook.validate(r);
  }

  private static validate(r: Rule) {
    const required = REQUIRED_KEYS[r.rule];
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

  /** The rules on one field (`"0"`, `"name"`, or a tuple item `"0.1"`), marked as used. */
  forField(typePath: string, variant: string | undefined, field: string) {
    return this.rules
      .filter(
        (r) =>
          r.type === typePath && r.variant === variant && r.field === field,
      )
      .map((r) => this.usage.use(r));
  }

  /** The rule of a kind on a type, marked as used. */
  forType(typePath: string, kind: RuleKind): Rule | undefined {
    const rule = this.rules.find((r) => r.type === typePath && r.rule === kind);
    return rule && this.usage.use(rule);
  }

  /** Whether `typePath` holds a nesting list (`Xcm`). Does not mark anything. */
  isNestingContainer(typePath: string): boolean {
    return this.rules.some((r) => r.type === typePath && r.rule === "nesting");
  }

  /** Whether any type has a nesting rule, i.e. decoding has a depth limit. */
  hasNesting(): boolean {
    return this.rules.some((r) => r.rule === "nesting");
  }

  /** The error raised when the limit `name` is exceeded, if one is configured. */
  limitError(name: string): ErrorSpec | undefined {
    const spec = this.limitErrors[name];
    if (!spec) return undefined;
    this.usage.use(`limitErrors.${name}`);
    return parseError(spec);
  }

  /** Every error that a rule or limit can raise, to look one up by name. */
  errorSpecs(): ErrorSpec[] {
    return [
      ...Object.entries(this.limitErrors)
        .filter(([k]) => !k.startsWith("$"))
        .map(([, e]) => e),
      ...this.rules.map((r) => r.error ?? ""),
    ]
      .filter(Boolean)
      .map(parseError);
  }

  /** Descriptions of the rules and limit errors that applied to nothing. */
  unused(): string[] {
    return [
      ...this.rules
        .filter((r) => !this.usage.has(r))
        .map(
          (r) =>
            `rules.json: the ${r.rule} rule on ${r.type}${r.variant ? `::${r.variant}` : ""}${r.field ? `.${r.field}` : ""}`,
        ),
      ...Object.keys(this.limitErrors)
        .filter(
          (k) => !k.startsWith("$") && !this.usage.has(`limitErrors.${k}`),
        )
        .map((k) => `rules.json: limitErrors.${k}`),
    ];
  }
}
