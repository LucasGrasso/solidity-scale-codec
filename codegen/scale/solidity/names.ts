// Naming conventions for generated Solidity: files, libraries, enums and errors.
import type { Model } from "../model/types.ts";

export const camel = (s: string) =>
  s.replace(/_([a-z0-9])/g, (_, c) => c.toUpperCase());
export const lowerFirst = (s: string) => s[0].toLowerCase() + s.slice(1);
export const upperFirst = (s: string) => s[0].toUpperCase() + s.slice(1);
export const docsOf = (lines: string[] | undefined) =>
  (lines ?? []).join(" ").trim();
/** Function names that are Solidity keywords get a trailing underscore (`null_`). */
export const safeName = (s: string) => (s === "null" ? `${s}_` : s);

/** Where a model's type and codec live, and what they are called. */
export const names = {
  typeFile: (m: Model) => `${m.cfg.dir}/${m.cfg.name}.sol`,
  codecFile: (m: Model) => `${m.cfg.dir}/${m.cfg.name}Codec.sol`,
  codec: (m: Model) => `${m.cfg.name}Codec`,
  /** The Solidity enum of the variants: the type itself for plain enums. */
  variantEnum: (m: Model) =>
    m.repr === "plain" ? m.cfg.name : `${m.cfg.name}Variant`,
  /** The Solidity names that a model declares, which must be unique across the output. */
  declared: (m: Model) =>
    m.repr === "payload"
      ? [
          m.cfg.name,
          names.variantEnum(m),
          ...m.variants.filter((v) => v.fields.length).map((v) => v.params),
        ]
      : [m.cfg.name],
};

/** The standard errors of a codec. */
export const errorNames = {
  length: (m: Model) => `Invalid${m.cfg.name}Length`,
  variant: (m: Model) => `Invalid${m.cfg.name}Variant`,
  payload: (m: Model) => `Invalid${m.cfg.name}Payload`,
  count: (m: Model) => `Invalid${m.cfg.name}Count`,
};
