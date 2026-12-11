// Generates the XCM project with edited inputs, in a throwaway directory: shared by the tests.
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { Generator, Project } from "../index.ts";
import type { RulesFile } from "../inputs/rules.ts";

const root = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  "../../..",
);
const xcmDir = path.join(root, "codegen/xcm");
const read = (file: string) =>
  JSON.parse(readFileSync(path.join(xcmDir, file), "utf-8"));

export type Inputs = {
  config: { metadata: string; [key: string]: unknown };
  rules: RulesFile;
  limits: Record<string, number>;
};

/** Generates the XCM project after `edit` changes its inputs, in a throwaway directory. */
export function generate(edit: (inputs: Inputs) => void = () => {}) {
  const inputs: Inputs = {
    config: read("config.json"),
    rules: read("rules.json"),
    limits: read("limits.json"),
  };
  inputs.config.metadata = path.resolve(xcmDir, inputs.config.metadata);
  edit(inputs);
  const dir = mkdtempSync(path.join(tmpdir(), "scale-rules-"));
  symlinkSync(path.join(xcmDir, "extras"), path.join(dir, "extras"));
  const json = (file: string, value: unknown) =>
    writeFileSync(path.join(dir, file), JSON.stringify(value));
  json("config.json", inputs.config);
  json("rules.json", inputs.rules);
  json("limits.json", inputs.limits);
  const files = new Generator(
    Project.load(path.join(dir, "generate.ts"), root),
  ).generate();
  const get = (file: string) => {
    const source = files.get(file);
    assert.ok(source !== undefined, `${file} was not generated`);
    return source;
  };
  /** Call it with a path for that file's source; `files` has them all, `inputs` what generated them. */
  return Object.assign(get, { files, inputs });
}
