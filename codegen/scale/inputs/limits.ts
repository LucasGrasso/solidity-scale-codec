import type { Limit } from "../model/types.ts";
import type { ConstantConfig } from "./config.ts";
import type { RuleBook } from "./rules.ts";

/**
 * The values of bounds and decoding limits (`limits.json`, printed from the Rust crate), each tied
 * to its Solidity constant and to the error raised when it is exceeded.
 */
export class LimitTable {
  readonly values: Record<string, number>;
  private readonly constants: Record<string, ConstantConfig>;
  private readonly rules: RuleBook;

  constructor(
    values: Record<string, number>,
    constants: Record<string, ConstantConfig>,
    rules: RuleBook,
  ) {
    this.values = values;
    this.constants = constants;
    this.rules = rules;
  }

  get(name: string): Limit {
    const value = this.values[name];
    const constant = this.constants[name];
    if (value === undefined)
      throw new Error(`limit ${name} is not in limits.json`);
    if (!constant)
      throw new Error(`limit ${name} has no entry in config.json "constants"`);
    return { constant, value, error: this.rules.limitError(name) };
  }
}
