import { mkdirSync, writeFileSync } from "fs";
import path from "path";
import * as prettier from "prettier";
// @ts-expect-error -- the plugin ships no type declarations.
import solidityPlugin from "prettier-plugin-solidity";

/** Formats generated Solidity with prettier and writes it under the repository root. */
export class SolidityWriter {
  private readonly root: string;

  constructor(root: string) {
    this.root = root;
  }

  async write(file: string, source: string) {
    mkdirSync(path.join(this.root, path.dirname(file)), { recursive: true });
    writeFileSync(path.join(this.root, file), await this.format(file, source));
    console.log(`• Generated ${file}`);
  }

  /** Formats `source`; if it does not parse, dumps it to the temp directory for inspection. */
  private async format(file: string, source: string): Promise<string> {
    try {
      return await prettier.format(source, {
        filepath: "x.sol",
        plugins: [solidityPlugin],
      });
    } catch (e) {
      const dump = path.join(process.env.TMPDIR ?? "/tmp", path.basename(file));
      writeFileSync(dump, source);
      throw new Error(
        `${file} does not parse; the unformatted source is in ${dump}`,
        { cause: e },
      );
    }
  }
}
