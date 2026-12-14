// The shape of a project's `config.json`: naming, docs and file placement. Layout never goes here;
// it comes from the metadata.

export type FieldConfig = {
  /** Solidity name, when it differs from the camel-cased metadata name. */
  name?: string;
  /** For an `Option`: the name of its presence flag. Defaults to `has<Name>`. */
  hasName?: string;
  /** For an `Option` of a tuple: the names of the tuple's items. */
  tuple?: string[];
  /** Represent a `[u8; 20]` as an `address`. */
  solidity?: "address";
  docs?: string;
};

export type VariantConfig = {
  docs?: string;
  /** Name of the params struct, when `<Variant>Params` would clash with another type's. */
  params?: string;
  /** Name of the codec's decoding helper, when not `as<Variant>`. */
  helper?: string;
  fields?: Record<string, FieldConfig>;
};

export type TypeConfig = {
  name: string;
  dir: string;
  generate?: boolean;
  /** Represent the type by its only field (e.g. `DoubleEncoded` as `bytes`). */
  inline?: boolean;
  /** For a struct: name of a positional constructor function. */
  structConstructor?: string;
  /** For an enum with data: build fieldless variants with `unit(UnitParams)` instead of one function each. */
  unitConstructor?: boolean;
  docs?: string;
  fields?: Record<string, FieldConfig>;
  variants?: Record<string, VariantConfig>;
  /** JSON paths in `tests.fixtures` of lists of encoded values, which the property tests mutate. */
  testSeeds?: string[];
};

/** A Solidity constant whose value comes from `limits.json`. */
export type ConstantConfig = {
  name: string;
  type: string;
  file: string;
  docs: string;
};

/** A Rust type alias with a Solidity user-defined value type, e.g. `QueryId` for `u64`. */
export type UserTypeConfig = { file: string; underlying: string };

export type ProjectConfig = {
  /** The metadata file, relative to the project directory. */
  metadata: string;
  /** Where the values in `limits.json` come from, cited in the generated constants (e.g. `staging-xcm`). */
  limitsSource: string;
  constants: Record<string, ConstantConfig>;
  userTypes: Record<string, UserTypeConfig>;
  types: Record<string, TypeConfig>;
  /** Where to emit the generated tests. Without it, no tests are emitted. */
  tests?: TestsConfig;
};

/** The generated tests (`VariantRejection.t.sol`, `Properties.t.sol`): see `emitters/tests.ts`. */
export type TestsConfig = {
  /** The directory of the test files, relative to the root. */
  dir: string;
  /** Prefix of the test contract names, so that they do not clash with another project's. */
  prefix?: string;
  /** A JSON file of reference values, relative to the root, read by the tests at run time. */
  fixtures?: string;
};
