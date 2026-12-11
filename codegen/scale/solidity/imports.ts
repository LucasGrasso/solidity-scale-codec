import path from "path";
import type { Lib, Limit, Model } from "../model/types.ts";
import { names } from "./names.ts";

/** Collects the imports of one generated file and renders them relative to it. */
export class Imports {
  private readonly entries = new Map<string, Set<string>>();
  private readonly fromDir: string;
  private readonly self: string;

  /** @param self The file being generated, which never imports itself. */
  constructor(fromDir: string, self: string) {
    this.fromDir = fromDir;
    this.self = self;
  }

  add(file: string, ...symbols: string[]) {
    if (file === this.self) return;
    const set = this.entries.get(file) ?? new Set<string>();
    symbols.forEach((n) => set.add(n));
    this.entries.set(file, set);
  }

  lib(l: Lib) {
    this.add(l.file, l.name);
  }

  model(m: Model) {
    this.add(names.typeFile(m), m.cfg.name);
  }

  codec(m: Model) {
    this.add(names.codecFile(m), names.codec(m));
  }

  constant(l: Limit) {
    this.add(l.constant.file, l.constant.name);
  }

  render(): string {
    return [...this.entries]
      .map(([file, symbols]) => {
        let rel = path.relative(this.fromDir, file);
        if (!rel.startsWith(".")) rel = `./${rel}`;
        return `import {${[...symbols].join(", ")}} from "${rel}";`;
      })
      .join("\n");
  }
}
