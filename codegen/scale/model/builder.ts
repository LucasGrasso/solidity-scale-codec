import type { FieldConfig } from "../inputs/config.ts";
import {
  RuntimeMetadata,
  type RawField,
  type RawVariant,
} from "../inputs/metadata.ts";
import type { Project } from "../inputs/project.ts";
import { parseError } from "../solidity/errors.ts";
import { LIBS, bytesNLib, integerLib } from "../solidity/libs.ts";
import { camel, docsOf, upperFirst } from "../solidity/names.ts";
import {
  walkKind,
  allFields,
  type Field,
  type Kind,
  type Model,
  type Nesting,
} from "./types.ts";

/** The limit named in a field's Rust type, e.g. `MaxPalletNameLen` in `BoundedVec<u8, MaxPalletNameLen>`. */
const boundOf = (typeName: string | undefined) =>
  /BoundedVec<.*,\s*(\w+)>$/.exec(typeName ?? "")?.[1];

type KindContext = {
  /** The field's Rust type name, e.g. `BoundedVec<u8, MaxPalletNameLen>` or `QueryId`. */
  typeName?: string;
  /** The nesting item being built (`Instruction`), whose fields of the container are back edges. */
  nestingItem?: Model;
};

/**
 * Builds the models of runtime types from the metadata, applying the project's config and rules.
 * Each type is built once; types reached from a built one are built on the way.
 */
export class ModelBuilder {
  private readonly project: Project;
  private readonly metadata: RuntimeMetadata;
  private readonly built = new Map<string, Model>();
  /** Nesting info for item types, set by their container before they are built. */
  private readonly pendingNesting = new Map<string, Nesting>();

  constructor(project: Project) {
    this.project = project;
    this.metadata = project.metadata;
  }

  /** Builds every type marked `generate` in config, and what they refer to. */
  buildConfigured(): Model[] {
    for (const [p, c] of Object.entries(this.project.config.types))
      if (c.generate) this.model(p);
    return [...this.built.values()];
  }

  /**
   * The models of types used as list items, whose codecs need `encodeArray`, each with the most items
   * that a list of it can hold: the largest limit among its lists, or `Infinity` if one has none.
   */
  listItems(): Map<Model, number> {
    const items = new Map<Model, number>();
    for (const m of this.built.values())
      for (const f of allFields(m))
        walkKind(f.kind, (k) => {
          if (k.tag !== "list") return;
          const max = k.max?.value ?? Infinity;
          items.set(k.item, Math.max(items.get(k.item) ?? 0, max));
        });
    return items;
  }

  /** The model of the type at `typePath`, building it if needed. */
  model(typePath: string): Model {
    const existing = this.built.get(typePath);
    if (existing) return existing;
    const t = this.metadata.typeAt(typePath);
    if (!t)
      throw new Error(`${typePath} is not in ${this.project.config.metadata}`);
    const cfg = this.project.typeConfig(typePath);
    if (!cfg)
      throw new Error(`unmapped type ${typePath}. Add it to config.json.`);
    const model: Model = {
      path: typePath,
      cfg,
      docs: cfg.docs ?? docsOf(t.docs),
      repr: "struct",
      fields: [],
      variants: [],
      nesting: this.pendingNesting.get(typePath),
    };
    this.built.set(typePath, model);
    this.project.markTypeUsed(typePath);
    if (t.def.tag === "variant") {
      const variantNames = (t.def.value as RawVariant[]).map((v) => v.name);
      for (const key of Object.keys(cfg.variants ?? {}))
        if (!variantNames.includes(key))
          throw new Error(`config.json: ${cfg.name} has no variant "${key}"`);
    } else if (cfg.variants)
      throw new Error(`config.json: ${cfg.name} is not an enum`);

    if (t.def.tag === "composite") this.buildStruct(model, t.def.value);
    else if (t.def.tag === "variant")
      this.buildEnum(model, t.def.value as RawVariant[]);
    else throw new Error(`${typePath}: unsupported definition ${t.def.tag}`);
    return model;
  }

  private buildStruct(model: Model, raw: RawField[]) {
    const nesting = this.project.rules.forType(model.path, "nesting");
    if (nesting) {
      // Mark the item type before building it, so that its fields of this type become back edges.
      const seq = this.metadata.type(raw[0].type);
      const itemPath = RuntimeMetadata.pathOf(
        this.metadata.type(seq.def.value),
      );
      const info = { container: model, rule: nesting };
      this.pendingNesting.set(itemPath, info);
      const built = this.built.get(itemPath);
      if (built) built.nesting = info;
    }
    model.fields = this.fields(
      model.path,
      undefined,
      raw,
      model.cfg.fields,
      model.cfg.name,
    );
  }

  private buildEnum(model: Model, variants: RawVariant[]) {
    const { cfg } = model;
    const raw = variants.slice().sort((a, b) => a.index - b.index);
    const counted = this.countedItem(raw);
    if (counted) {
      model.repr = "counted";
      const item = this.kind(counted.item, {}, cfg.name, {});
      if (item.tag !== "ref")
        throw new Error(`${model.path}: counted items must be types`);
      model.counted = {
        item: item.model,
        max: counted.max,
        boxed: !!this.project.rules.forType(model.path, "boxed"),
      };
      return;
    }
    model.repr = raw.every((v) => v.fields.length === 0) ? "plain" : "payload";
    const byIndex = new Map(raw.map((v) => [v.index, v]));
    const last = raw.at(-1)!.index;
    for (let i = 0; i <= last; i++) {
      const v = byIndex.get(i);
      if (!v) {
        // Solidity enum members are numbered from 0 without gaps: fill unused indices.
        model.variants.push({
          name: `_Reserved${i}`,
          index: i,
          docs: "Reserved. Do not use.",
          fields: [],
          params: "",
          helper: "",
          reserved: true,
        });
        continue;
      }
      const vc = cfg.variants?.[v.name] ?? {};
      model.variants.push({
        name: v.name,
        index: i,
        docs: vc.docs ?? docsOf(v.docs),
        params: vc.params ?? `${v.name}Params`,
        helper: vc.helper ?? `as${v.name}`,
        fields: [],
      });
    }
    // Fields last: they may refer back to this type through a recursion.
    for (const variant of model.variants) {
      const v = byIndex.get(variant.index);
      if (!v) continue;
      variant.fields = this.fields(
        model.path,
        v.name,
        v.fields,
        cfg.variants?.[v.name]?.fields,
        `${cfg.name}::${v.name}`,
        model,
      );
    }
  }

  /** Whether variant `k` of an enum holds `[T; k]`: `Junctions` is `Here | X1([Junction; 1]) | …`. */
  private countedItem(
    variants: RawVariant[],
  ): { item: number; max: number } | undefined {
    let item: number | undefined;
    if (variants.some((v, i) => v.index !== i)) return undefined;
    for (const v of variants) {
      if (v.index === 0) {
        if (v.fields.length) return undefined;
        continue;
      }
      const def =
        v.fields.length === 1
          ? this.metadata.type(v.fields[0].type).def
          : undefined;
      if (def?.tag !== "array" || def.value.len !== v.index) return undefined;
      if (item !== undefined && item !== def.value.type) return undefined;
      item = def.value.type;
    }
    return item === undefined ? undefined : { item, max: variants.length - 1 };
  }

  /** The fields of a struct or variant, with their config and rules applied. */
  private fields(
    typePath: string,
    variant: string | undefined,
    raw: RawField[],
    cfgs: Record<string, FieldConfig> | undefined,
    where: string,
    nestingItem?: Model,
  ): Field[] {
    const keys = raw.map((f, i) => f.name ?? String(i));
    for (const key of Object.keys(cfgs ?? {}))
      if (!keys.includes(key))
        throw new Error(
          `config.json: ${where} has no field "${key}" (fields: ${keys.join(", ")})`,
        );
    return raw.map((f, i) => {
      const key = f.name ?? String(i);
      const fc = cfgs?.[key] ?? {};
      const name =
        fc.name ??
        (f.name ? camel(f.name) : raw.length === 1 ? "value" : `field${i}`);
      const kind = this.kind(f.type, fc, `${where}.${key}`, {
        typeName: f.typeName,
        nestingItem,
      });
      const field: Field = { name, docs: fc.docs ?? docsOf(f.docs), kind };
      if (kind.tag === "option")
        field.hasName = fc.hasName ?? `has${upperFirst(name)}`;
      this.applyRules(field, typePath, variant, key, `${where}.${key}`);
      return field;
    });
  }

  /** Applies the rules on a field (and, for tuples, on its items: `"<field>.<index>"`). */
  private applyRules(
    field: Field,
    typePath: string,
    variant: string | undefined,
    key: string,
    where: string,
  ) {
    const rules = this.project.rules;
    const kind = field.kind;
    const tuple =
      kind.tag === "tuple"
        ? kind
        : kind.tag === "option" && kind.inner.tag === "tuple"
          ? kind.inner
          : undefined;
    tuple?.items.forEach((item, j) => {
      for (const r of rules.forField(typePath, variant, `${key}.${j}`)) {
        if (r.rule === "range") Object.assign(item, { min: r.min, max: r.max });
        else if (r.rule === "nonZero") item.nonZero = parseError(r.error!);
        else
          throw new Error(
            `${where}.${j}: ${r.rule} is not supported on tuple items`,
          );
      }
    });
    for (const r of rules.forField(typePath, variant, key)) {
      const k = field.kind;
      if (tuple && (r.rule === "range" || r.rule === "nonZero"))
        throw new Error(
          `${where}: put the ${r.rule} rule on a tuple item, e.g. "${key}.0"`,
        );
      if (r.rule === "range") Object.assign(field, { min: r.min, max: r.max });
      else if (r.rule === "nonZero") field.nonZero = parseError(r.error!);
      else if (r.rule === "maxLength") {
        if (k.tag !== "list" && k.tag !== "bytes")
          throw new Error(`${where}: maxLength needs a list`);
        field.kind = { ...k, max: this.project.limits.get(r.limit!) };
      } else if (r.rule === "ordered") {
        if (k.tag !== "list") throw new Error(`${where}: ordered needs a list`);
        field.kind = { ...k, ordered: r };
      } else if (r.rule !== "nesting")
        throw new Error(`unknown rule ${r.rule}`);
    }
  }

  /** How the metadata type `typeId` is represented in Solidity. */
  private kind(
    typeId: number,
    fc: FieldConfig,
    where: string,
    ctx: KindContext,
  ): Kind {
    const t = this.metadata.type(typeId);
    const def = t.def;
    const p = RuntimeMetadata.pathOf(t);
    if (fc.solidity === "address") {
      if (def.tag !== "array" || def.value.len !== 20)
        throw new Error(`${where}: "address" needs a [u8; 20] field`);
      return { tag: "fixed", sol: "address", lib: LIBS.Address, size: 20 };
    }
    if (p === "Option") {
      const inner = this.kind(t.params[0].type!, fc, where, {
        nestingItem: ctx.nestingItem,
      });
      if (inner.tag === "tuple" && !fc.tuple)
        throw new Error(`${where}: name the tuple's items with "tuple"`);
      return { tag: "option", inner };
    }
    if (p === "bounded_collections::bounded_vec::BoundedVec") {
      const bound = boundOf(ctx.typeName);
      const inner = this.kind(def.value[0].type, fc, where, {});
      if (!bound)
        throw new Error(`${where}: no bound in type name ${ctx.typeName}`);
      if (inner.tag !== "bytes" && inner.tag !== "list")
        throw new Error(`${where}: unexpected BoundedVec contents`);
      return { ...inner, max: this.project.limits.get(bound) };
    }
    if (t.path.length) return this.namedKind(p, def, where, ctx);
    switch (def.tag) {
      case "primitive": {
        const prim: string = def.value.tag;
        if (prim === "bool")
          return { tag: "fixed", sol: "bool", lib: LIBS.Bool, size: 1 };
        const int = integerLib(prim);
        if (int) return { tag: "fixed", ...int };
        break;
      }
      case "compact": {
        const inner = this.metadata.type(def.value).def;
        const m =
          inner.tag === "primitive" ? /^u(\d+)$/.exec(inner.value.tag) : null;
        if (m) {
          const user = this.project.userType(ctx.typeName);
          if (user && user.underlying !== `uint${m[1]}`)
            throw new Error(`${where}: ${ctx.typeName} is not a uint${m[1]}`);
          return {
            tag: "compact",
            sol: user ? ctx.typeName! : `uint${m[1]}`,
            bits: Number(m[1]),
            user: user ? { name: ctx.typeName!, file: user.file } : undefined,
          };
        }
        break;
      }
      case "array": {
        const elem = this.metadata.type(def.value.type).def;
        const bytesN =
          elem.tag === "primitive" && elem.value.tag === "u8"
            ? bytesNLib(def.value.len)
            : undefined;
        if (bytesN) return { tag: "fixed", ...bytesN };
        break;
      }
      case "sequence": {
        const elem = this.metadata.type(def.value);
        if (elem.def.tag === "primitive" && elem.def.value.tag === "u8")
          return { tag: "bytes" };
        const item = this.kind(def.value, {}, where, {});
        if (item.tag !== "ref")
          throw new Error(`${where}: lists of ${item.tag} are not supported`);
        return { tag: "list", item: item.model };
      }
      case "tuple": {
        const itemNames = fc.tuple ?? [];
        const items = (def.value as number[]).map((id, i) => ({
          name: itemNames[i] ?? `item${i}`,
          docs: "",
          kind: this.kind(id, {}, `${where}.${i}`, {
            nestingItem: ctx.nestingItem,
          }),
        }));
        return { tag: "tuple", items };
      }
    }
    throw new Error(`${where}: unsupported type ${JSON.stringify(def)}`);
  }

  /** A type with a Rust path: inlined, a reference to its own model, or a recursion's back edge. */
  private namedKind(
    p: string,
    def: { tag: string; value: any },
    where: string,
    ctx: KindContext,
  ): Kind {
    const cfg = this.project.typeConfig(p);
    if (!cfg)
      throw new Error(`${where}: unmapped type ${p}. Add it to config.json.`);
    if (cfg.inline) {
      this.project.markTypeUsed(p);
      if (def.tag !== "composite" || def.value.length !== 1)
        throw new Error(`${p}: only single-field structs can be inlined`);
      return this.kind(def.value[0].type, {}, where, {
        typeName: def.value[0].typeName,
      });
    }
    const model = this.model(p);
    // A field holding the container of a nesting list is the recursion's back edge.
    if (ctx.nestingItem?.nesting?.container === model)
      return { tag: "recursive", model };
    return { tag: "ref", model };
  }
}
