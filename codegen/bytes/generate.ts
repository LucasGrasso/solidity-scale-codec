import { readFileSync } from "fs";
import path, { dirname } from "path";
import { fileURLToPath } from "url";
import { SolidityWriter } from "../scale/output/writer.ts";

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);
// Formats each file with prettier, so the output needs no further formatting.
const writer = new SolidityWriter(path.resolve(__dirname, "../.."));

const template = readFileSync(
  path.join(__dirname, "Bytes.sol.template"),
  "utf-8",
);

const output_dir = "src/Scale/Bytes/";

const sizes = [2, 4, 8, 16, 32];

console.log(`Generating Bytes...`);
for (const size of sizes) {
  const output = template.replaceAll("{{n}}", size.toString());

  const filename = `Bytes${size}.sol`;
  await writer.write(path.join(output_dir, filename), output);
}

const barrel_output_dir = "src/Scale/";
let output = `// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

import { Bytes } from "./Bytes/Bytes.sol";
`;
for (const size of sizes) {
  output += `import { Bytes${size} } from "./Bytes/Bytes${size}.sol";\n`;
}

const filename = `Bytes.sol`;
await writer.write(path.join(barrel_output_dir, filename), output);
