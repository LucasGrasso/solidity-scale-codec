import { existsSync, mkdirSync, readFileSync, writeFileSync } from "fs";
import path, { dirname } from "path";
import { fileURLToPath } from "url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const config = JSON.parse(
  readFileSync(path.join(__dirname, "config.json"), "utf-8"),
);
const template = readFileSync(
  path.join(__dirname, "Array.sol.template"),
  "utf-8",
);

const output_dir = "src/Scale/Array/";
if (!existsSync(output_dir)) {
  mkdirSync(output_dir);
}

console.log(`Generating Arrays...`);
for (const { metaType, type, Type, size } of config.arrays) {
  // The element's SCALE encoding, left-aligned in a word and padded with zeros.
  const element =
    metaType === "Bool"
      ? "bytes32(arr[i] ? bytes1(0x01) : bytes1(0x00))"
      : `bytes32(${Type}.toLittleEndian(arr[i]))`;

  let output = template
    .replaceAll("{{element}}", element)
    .replaceAll("{{metaType}}", metaType)
    .replaceAll("{{type}}", type)
    .replaceAll("{{Type}}", Type)
    .replaceAll("{{size}}", size.toString());

  if (size === 1) {
    output = output.replaceAll("pos += 1;", "++pos;");
  }

  const filename = `${Type}Arr.sol`;
  writeFileSync(path.join(output_dir, filename), output);
  console.log(`• Successfully Generated ${filename}`);
}

const barrel_output_dir = "src/Scale/";
let output = `
// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28; \n
`;
for (const { Type } of config.arrays) {
  output += `import { ${Type}Arr } from "./Array/${Type}Arr.sol"; \n`;
}

const filename = `Array.sol`;
writeFileSync(path.join(barrel_output_dir, filename), output);
console.log(`• Successfully Generated ${filename}`);
