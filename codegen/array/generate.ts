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
  path.join(__dirname, "Array.sol.template"),
  "utf-8",
);

const output_dir = "src/Scale/Array/";

console.log(`Generating Arrays...`);
for (const { metaType, type, Type, size } of config.arrays) {
  // The element's SCALE encoding, left-aligned in a word and padded with zeros.
  const element =
    metaType === "Bool"
      ? "bytes32(arr[i] ? bytes1(0x01) : bytes1(0x00))"
      : `bytes32(${Type}.toLittleEndian(arr[i]))`;

  // Integers are read straight from the little-endian library, skipping the second bounds check in
  // the element's codec. Booleans go through `Bool`, which rejects bytes other than 0 and 1.
  const unsigned = Type.replace(/^I/, "U");
  const read = `LittleEndian${unsigned}.fromLittleEndian(data, pos)`;
  const decode =
    metaType === "Bool"
      ? "Bool.decodeAt(data, pos)"
      : metaType === "Signed"
        ? `${type}(${read})`
        : read;
  const extraImport =
    metaType === "Bool"
      ? ""
      : `import { LittleEndian${unsigned} } from "../../LittleEndian/LittleEndian${unsigned}.sol";\n`;

  let output = template
    .replaceAll("{{element}}", element)
    .replaceAll("{{decode}}", decode)
    .replaceAll("{{extraImport}}", extraImport)
    .replaceAll("{{metaType}}", metaType)
    .replaceAll("{{type}}", type)
    .replaceAll("{{Type}}", Type)
    .replaceAll("{{size}}", size.toString());

  if (size === 1) {
    output = output.replaceAll("pos += 1;", "++pos;");
  }

  const filename = `${Type}Arr.sol`;
  await writer.write(path.join(output_dir, filename), output);
}

const barrel_output_dir = "src/Scale/";
let output = `// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.28;

`;
for (const { Type } of config.arrays) {
  output += `import { ${Type}Arr } from "./Array/${Type}Arr.sol";\n`;
}

const filename = `Array.sol`;
await writer.write(path.join(barrel_output_dir, filename), output);
