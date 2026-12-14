import path from "path";
import type { EmitEnvironment } from "./environment.ts";

/** The configured constants (`config.json` "constants"), with values from `limits.json`, by file. */
export class ConstantsEmitter {
  private readonly env: EmitEnvironment;

  constructor(env: EmitEnvironment) {
    this.env = env;
  }

  emit(): Map<string, string> {
    const { project } = this.env;
    const files = new Map<string, string[]>();
    for (const [key, c] of Object.entries(project.config.constants)) {
      const value = project.limits.values[key];
      if (value === undefined)
        throw new Error(`constant ${key} is not in limits.json`);
      const lines = files.get(c.file) ?? [];
      lines.push(
        `/// @dev ${c.docs} \`${key}\` in ${project.config.limitsSource}.`,
        `${c.type} constant ${c.name} = ${value};`,
      );
      files.set(c.file, lines);
    }
    const source = path.relative(
      project.root,
      path.join(project.dir, "limits.json"),
    );
    const out = new Map<string, string>();
    for (const [file, lines] of files)
      out.set(file, `${this.env.header(source)}\n${lines.join("\n")}\n`);
    return out;
  }
}
