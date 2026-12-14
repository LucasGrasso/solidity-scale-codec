import type { Project } from "./inputs/project.ts";
import { ModelBuilder } from "./model/builder.ts";
import type { Model } from "./model/types.ts";
import { ConstantsEmitter } from "./emitters/constants.ts";
import { EmitEnvironment } from "./emitters/environment.ts";
import { emitterFor } from "./emitters/index.ts";
import { TestsEmitter } from "./emitters/tests.ts";
import { SolidityWriter } from "./output/writer.ts";
import { names } from "./solidity/names.ts";

/**
 * Runs a project end to end:
 *
 *   1. build the models of the configured types from the metadata (`ModelBuilder`);
 *   2. check that the generated names do not collide;
 *   3. emit every file in memory (`TypeEmitter` subclasses, `ConstantsEmitter`, and the tests that
 *      every codec must pass, `TestsEmitter`);
 *   4. check that every rule and config entry applied to something;
 *   5. format and write the files.
 *
 * Everything is emitted before anything is written, so that a failed check leaves `src` untouched.
 */
export class Generator {
  private readonly project: Project;

  constructor(project: Project) {
    this.project = project;
  }

  async run() {
    const outputs = this.generate();
    const writer = new SolidityWriter(this.project.root);
    for (const [file, source] of outputs) await writer.write(file, source);
  }

  /** Every generated file, by path relative to the root, unformatted. */
  generate(): Map<string, string> {
    const builder = new ModelBuilder(this.project);
    const models = builder.buildConfigured();
    Generator.checkNames(models);
    const env = new EmitEnvironment(this.project, builder.listItems());
    const outputs = new Map<string, string>(new ConstantsEmitter(env).emit());
    for (const m of models) {
      if (!m.cfg.generate) continue;
      const out = emitterFor(m, env).emit();
      outputs.set(names.typeFile(m), out.type);
      outputs.set(names.codecFile(m), out.codec);
    }
    if (this.project.config.tests)
      for (const [file, source] of new TestsEmitter(
        this.project,
        models,
      ).emit())
        outputs.set(file, source);
    const unused = this.project.unused();
    if (unused.length)
      throw new Error(
        `These entries apply to nothing. Fix or remove them:\n  ${unused.join("\n  ")}`,
      );
    return outputs;
  }

  /** Generated files are imported into one namespace (e.g. `v5.sol`), so declared names must be unique. */
  private static checkNames(models: Model[]) {
    const owners = new Map<string, string>();
    for (const m of models)
      for (const nm of names.declared(m)) {
        const prev = owners.get(nm);
        if (prev && prev !== m.path)
          throw new Error(
            `${nm} is declared by both ${prev} and ${m.path}. Rename one in config.json.`,
          );
        owners.set(nm, m.path);
      }
  }
}
