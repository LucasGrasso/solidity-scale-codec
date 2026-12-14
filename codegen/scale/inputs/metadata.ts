import { readFileSync } from "fs";
import {
  decAnyMetadata,
  unifyMetadata,
} from "@polkadot-api/substrate-bindings";

export type RawField = {
  name?: string;
  type: number;
  typeName?: string;
  docs: string[];
};

export type RawVariant = {
  name: string;
  fields: RawField[];
  index: number;
  docs: string[];
};

/** A type of the metadata's type registry (`scale-info`). */
export type RawType = {
  id: number;
  path: string[];
  params: { name: string; type?: number }[];
  def: { tag: string; value: any };
  docs: string[];
};

/** The type registry of a runtime's metadata (v14 or later). */
export class RuntimeMetadata {
  private readonly lookup: RawType[];
  private readonly byPath = new Map<string, RawType>();

  constructor(lookup: RawType[]) {
    this.lookup = lookup;
    for (const t of lookup)
      if (t.path.length) this.byPath.set(RuntimeMetadata.pathOf(t), t);
  }

  static load(file: string): RuntimeMetadata {
    const metadata = unifyMetadata(decAnyMetadata(readFileSync(file)));
    return new RuntimeMetadata(metadata.lookup as unknown as RawType[]);
  }

  /** The Rust path of a type, e.g. `staging_xcm::v5::Instruction`. */
  static pathOf(t: RawType): string {
    return t.path.join("::");
  }

  type(id: number): RawType {
    return this.lookup[id];
  }

  /** The type at a Rust path. If several types share it, the last one. */
  typeAt(path: string): RawType | undefined {
    return this.byPath.get(path);
  }
}
