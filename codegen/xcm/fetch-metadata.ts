// Downloads a chain's runtime metadata and pins it in `codegen/xcm/metadata/`.
// Usage: node codegen/xcm/fetch-metadata.ts [wsUrl] [name]
import { writeFileSync } from "fs";
import path, { dirname } from "path";
import { fileURLToPath } from "url";

const __dirname = dirname(fileURLToPath(import.meta.url));
const url = process.argv[2] ?? "wss://polkadot-asset-hub-rpc.polkadot.io";
const name = process.argv[3] ?? "asset-hub-polkadot";

const ws = new WebSocket(url);
ws.onopen = () =>
  ws.send(
    JSON.stringify({
      id: 1,
      jsonrpc: "2.0",
      method: "state_getMetadata",
      params: [],
    }),
  );
ws.onmessage = (event) => {
  const msg = JSON.parse(String(event.data));
  if (msg.error) throw new Error(JSON.stringify(msg.error));
  const bytes = Buffer.from(String(msg.result).slice(2), "hex");
  const out = path.join(__dirname, "metadata", `${name}.scale`);
  writeFileSync(out, bytes);
  console.log(
    `• Saved ${bytes.length} bytes of metadata from ${url} to ${out}`,
  );
  ws.close();
};
ws.onerror = (e) => {
  console.error(e);
  process.exit(1);
};
