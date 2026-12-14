import type { Model, Repr } from "../model/types.ts";
import type { TypeEmitter } from "./base.ts";
import { CountedEmitter } from "./counted.ts";
import type { EmitEnvironment } from "./environment.ts";
import { PayloadEnumEmitter } from "./payload.ts";
import { PlainEnumEmitter } from "./plain.ts";
import { StructEmitter } from "./struct.ts";

type EmitterClass = new (m: Model, env: EmitEnvironment) => TypeEmitter;

/** The emitter of each representation. A new representation adds a subclass of `TypeEmitter` here. */
const EMITTERS: Record<Repr, EmitterClass> = {
  struct: StructEmitter,
  plain: PlainEnumEmitter,
  counted: CountedEmitter,
  payload: PayloadEnumEmitter,
};

export function emitterFor(m: Model, env: EmitEnvironment): TypeEmitter {
  return new EMITTERS[m.repr](m, env);
}
