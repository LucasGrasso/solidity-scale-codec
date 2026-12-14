import { existsSync, readFileSync } from "fs";
import path from "path";
import type { TypeConfig, ProjectConfig, UserTypeConfig } from "./config.ts";
import { LimitTable } from "./limits.ts";
import { RuntimeMetadata } from "./metadata.ts";
import { RuleBook } from "./rules.ts";
import { UsageTracker } from "./usage.ts";

/**
 * One code generation project, e.g. `codegen/xcm`: a directory with `config.json`, `rules.json`,
 * `limits.json`, the metadata and `extras/`. Loads and validates them, and records which entries
 * were used so that `unused()` can report the rest.
 */
export class Project {
  /** The project directory. */
  readonly dir: string;
  /** The repository root; output paths in config are relative to it. */
  readonly root: string;
  /** The generator's entry file, relative to the root, cited in generated headers. */
  readonly entry: string;
  readonly config: ProjectConfig;
  readonly rules: RuleBook;
  readonly limits: LimitTable;
  readonly metadata: RuntimeMetadata;
  private readonly usage: UsageTracker;

  private constructor(entryFile: string, root: string) {
    this.dir = path.dirname(entryFile);
    this.root = root;
    this.entry = path.relative(root, entryFile);
    this.usage = new UsageTracker();
    this.config = this.readJson("config.json");
    this.rules = new RuleBook(this.readJson("rules.json"), this.usage);
    this.limits = new LimitTable(
      this.readJson("limits.json"),
      this.config.constants,
      this.rules,
    );
    this.metadata = RuntimeMetadata.load(
      path.resolve(this.dir, this.config.metadata),
    );
  }

  /** Loads the project whose entry file is `entryFile` (the generator script in the project directory). */
  static load(entryFile: string, root: string): Project {
    return new Project(entryFile, root);
  }

  private readJson<T>(file: string): T {
    return JSON.parse(readFileSync(path.join(this.dir, file), "utf-8"));
  }

  /** The config of a type by Rust path. Does not mark it as used: `markTypeUsed` does. */
  typeConfig(typePath: string): TypeConfig | undefined {
    return this.config.types[typePath];
  }

  markTypeUsed(typePath: string) {
    this.usage.use(`types.${typePath}`);
  }

  /** The user-defined value type for a Rust type name, e.g. `QueryId`, marked as used. */
  userType(typeName: string | undefined): UserTypeConfig | undefined {
    const user = this.config.userTypes[typeName ?? ""];
    if (user) this.usage.use(`userTypes.${typeName}`);
    return user;
  }

  /** The handwritten `extras/<name>.sol` file, if there is one. */
  extrasFile(name: string): string | undefined {
    const file = path.join(this.dir, "extras", `${name}.sol`);
    return existsSync(file) ? file : undefined;
  }

  /** Descriptions of the rules and config entries that applied to nothing. */
  unused(): string[] {
    return [
      ...this.rules.unused(),
      ...Object.keys(this.config.types)
        .filter((k) => !this.usage.has(`types.${k}`))
        .map((k) => `config.json: types.${k}`),
      ...Object.keys(this.config.userTypes)
        .filter((k) => !this.usage.has(`userTypes.${k}`))
        .map((k) => `config.json: userTypes.${k}`),
    ];
  }
}
