// Solidity declarations of fields and structs.
import type { Field, Kind } from "../model/types.ts";
import type { Imports } from "./imports.ts";

/** Solidity declarations of a field: options add a presence flag, tuples flatten. */
export function declare(
  f: Field,
  location: "" | " memory",
  imp: Imports,
): string[] {
  const one = (k: Kind, name: string): string[] => {
    switch (k.tag) {
      case "fixed":
        return [`${k.sol} ${name}`];
      case "compact":
        if (k.user) imp.add(k.user.file, k.user.name);
        return [`${k.sol} ${name}`];
      case "bytes":
      case "recursive":
        return [`bytes${location} ${name}`];
      case "list":
        imp.model(k.item);
        return [`${k.item.cfg.name}[]${location} ${name}`];
      case "ref":
        imp.model(k.model);
        return [
          `${k.model.cfg.name}${k.model.repr === "plain" ? "" : location} ${name}`,
        ];
      case "option":
        return [`bool ${f.hasName}`, ...one(k.inner, name)];
      case "tuple":
        return k.items.flatMap((i) => one(i.kind, i.name));
    }
  };
  return one(f.kind, f.name);
}

/** One natspec line per declaration that `declare` returns. */
export function fieldDocs(f: Field): string[] {
  const docs = f.docs || `The \`${f.name}\` field.`;
  const lines: string[] = [];
  const one = (k: Kind, name: string, d: string) => {
    if (k.tag === "option") {
      lines.push(
        `Whether \`${name}\` is present. If false, the value is ignored.`,
      );
      one(k.inner, name, `${d} Only meaningful if \`${f.hasName}\` is true.`);
    } else if (k.tag === "tuple") {
      k.items.forEach((i) => one(i.kind, i.name, `${d} (\`${i.name}\`)`));
    } else if (k.tag === "recursive") {
      lines.push(`${d} Held as its SCALE encoding.`);
    } else lines.push(d);
  };
  one(f.kind, f.name, docs);
  return lines;
}

export function structDecl(
  name: string,
  docs: string,
  fields: Field[],
  imp: Imports,
): string {
  const lines = docs ? [`/// @notice ${docs}`] : [];
  lines.push(`struct ${name} {`);
  for (const f of fields) {
    const decls = declare(f, "", imp);
    const docLines = fieldDocs(f);
    decls.forEach((d, i) =>
      lines.push(`/// @custom:property ${docLines[i]}`, `${d};`),
    );
  }
  lines.push(`}`);
  return lines.join("\n");
}
