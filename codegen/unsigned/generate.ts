import { readFileSync } from "fs";
import path, { dirname } from "path";
import { fileURLToPath } from "url";
import { SolidityWriter } from "../scale/output/writer.ts";

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);
// Formats each file with prettier, so the output needs no further formatting.
const writer = new SolidityWriter(path.resolve(__dirname, "../.."));

const config = JSON.parse(
  readFileSync(path.join(__dirname, "config.json"), "utf-8"),
);
const template = readFileSync(
  path.join(__dirname, "Unsigned.sol.template"),
  "utf-8",
);

const output_dir = "src/Scale/Unsigned/";

console.log(`Generating Unsigned...`);
for (const { type, Type, size, asmDecodeAt, LE } of config.unsigned) {
  const output = template
    .replaceAll("{{type}}", type)
    .replaceAll("{{Type}}", Type)
    .replaceAll("{{size}}", size.toString())
    .replaceAll("{{bitsize}}", (size * 8).toString())
    .replaceAll("{{asmDecodeAt}}", asmDecodeAt)
    .replaceAll("{{LE}}", LE);

  const filename = `${Type}.sol`;
  await writer.write(path.join(output_dir, filename), output);
}

const barrel_output_dir = "src/Scale/";
let output = `// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

`;
for (const { Type } of config.unsigned) {
  output += `import { ${Type} } from "./Unsigned/${Type}.sol";\n`;
}

const filename = `Unsigned.sol`;
await writer.write(path.join(barrel_output_dir, filename), output);
