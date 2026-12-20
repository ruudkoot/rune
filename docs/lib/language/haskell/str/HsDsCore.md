# structure HsDsCore

[Haskell front end](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **HsDsCore**

|  |  |
| --- | --- |
| Signature | [`HS_DS_CORE`](../sig/HS_DS_CORE.md) |
| Status | required |
| Members | 53 |
| Tests | not listed |
| Source | [lib/language/haskell/desugar\_core.sml](../../../../../lib/language/haskell/desugar_core.sml) |

## Synopsis

```sml
structure HsDsCore :> HS_DS_CORE
```

## Members

What each means is on [`HS_DS_CORE`](../sig/HS_DS_CORE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`saved`](../sig/HS_DS_CORE.md#type-saved) | *a type of its own* |
| datatype | [`shape`](../sig/HS_DS_CORE.md#type-shape) | `DataS` &#124; `NewS` &#124; `PrimS` |
| type | [`texp`](../sig/HS_DS_CORE.md#type-texp) | `Core.exp * Core.ty` |
| val | [`app`](../sig/HS_DS_CORE.md#val-app) | `texp * Core.arg list -> texp` |
| val | [`appAtoms`](../sig/HS_DS_CORE.md#val-appatoms) | `texp * texp list -> texp` |
| val | [`applyType`](../sig/HS_DS_CORE.md#val-applytype) | `Core.ty * Core.arg list -> Core.ty` |
| val | [`atom`](../sig/HS_DS_CORE.md#val-atom) | `texp * (Core.atom * Core.ty -> texp) -> texp` |
| val | [`atoms`](../sig/HS_DS_CORE.md#val-atoms) | `texp list * ((Core.atom * Core.ty) list -> texp) -> texp` |
| val | [`canonical`](../sig/HS_DS_CORE.md#val-canonical) | `Core.exp -> Core.exp` |
| val | [`canonicalDecl`](../sig/HS_DS_CORE.md#val-canonicaldecl) | `Core.decl -> Core.decl` |
| val | [`canonicalTy`](../sig/HS_DS_CORE.md#val-canonicalty) | `Core.ty -> Core.ty` |
| val | [`caseCon`](../sig/HS_DS_CORE.md#val-casecon) | `Core.atom * Core.ty * (string * ((string * Core.ty) list -> texp)) list * texp option -> texp` |
| val | [`caseConEx`](../sig/HS_DS_CORE.md#val-caseconex) | `Core.atom * Core.ty * (string * string list * ((string * Core.ty) list -> texp)) list * texp option -> texp` |
| val | [`cast`](../sig/HS_DS_CORE.md#val-cast) | `texp * Core.ty -> texp` |
| val | [`con`](../sig/HS_DS_CORE.md#val-con) | `string * Core.ty list * texp list -> texp` |
| val | [`conInfo`](../sig/HS_DS_CORE.md#val-coninfo) | `string -> {fields : Core.ty list, params : (string * Core.kind) list, tycon : string} option` |
| val | [`dataArgs`](../sig/HS_DS_CORE.md#val-dataargs) | `Core.ty -> (string * Core.ty list) option` |
| val | [`declare`](../sig/HS_DS_CORE.md#val-declare) | `Core.decl -> unit` |
| val | [`existentialsOf`](../sig/HS_DS_CORE.md#val-existentialsof) | `string -> (string * Core.kind) list` |
| val | [`fail`](../sig/HS_DS_CORE.md#val-fail) | `string * string * Core.ty -> texp` |
| val | [`fieldsAt`](../sig/HS_DS_CORE.md#val-fieldsat) | `string * Core.ty list -> Core.ty list` |
| val | [`force`](../sig/HS_DS_CORE.md#val-force) | `texp * (string * Core.ty -> texp) -> texp` |
| val | [`forceRep`](../sig/HS_DS_CORE.md#val-forcerep) | `texp * (unit -> texp) -> texp` |
| val | [`forced`](../sig/HS_DS_CORE.md#val-forced) | `string -> bool list` |
| val | [`forcedOverrides`](../sig/HS_DS_CORE.md#val-forcedoverrides) | `unit -> (string * bool list) list` |
| val | [`forcedSince`](../sig/HS_DS_CORE.md#val-forcedsince) | `saved -> (string * bool list) list` |
| val | [`fresh`](../sig/HS_DS_CORE.md#val-fresh) | `string -> string` |
| val | [`ifBool`](../sig/HS_DS_CORE.md#val-ifbool) | `texp * texp * texp -> texp` |
| val | [`inferKinds`](../sig/HS_DS_CORE.md#val-inferkinds) | `string list * (string -> Core.kind option) * Core.ty list -> (string * Core.kind) list` |
| val | [`inferKindsOf`](../sig/HS_DS_CORE.md#val-inferkindsof) | `(string * Core.kind option) list * (string -> Core.kind option) * Core.ty list -> (string * Core.kind) list` |
| val | [`instantiate`](../sig/HS_DS_CORE.md#val-instantiate) | `Core.ty * Core.ty list -> Core.ty` |
| val | [`kindOf`](../sig/HS_DS_CORE.md#val-kindof) | `(string * Core.kind) list * Core.ty -> Core.kind` |
| val | [`lam`](../sig/HS_DS_CORE.md#val-lam) | `Core.binder list * texp -> texp` |
| val | [`lazyTy`](../sig/HS_DS_CORE.md#val-lazyty) | `Core.ty -> Core.ty` |
| val | [`let_`](../sig/HS_DS_CORE.md#val-let_) | `string * Core.ty * texp * texp -> texp` |
| val | [`letrec`](../sig/HS_DS_CORE.md#val-letrec) | `(string * Core.ty * texp) list * texp -> texp` |
| val | [`markForced`](../sig/HS_DS_CORE.md#val-markforced) | `unit -> unit` |
| val | [`mentions`](../sig/HS_DS_CORE.md#val-mentions) | `string * Core.exp -> bool` |
| val | [`names`](../sig/HS_DS_CORE.md#val-names) | `Core.exp -> string list` |
| val | [`params`](../sig/HS_DS_CORE.md#val-params) | `Core.ty * int -> Core.ty list * Core.ty` |
| val | [`raisers`](../sig/HS_DS_CORE.md#val-raisers) | `Core.decl list` |
| val | [`reset`](../sig/HS_DS_CORE.md#val-reset) | `unit -> unit` |
| val | [`restore`](../sig/HS_DS_CORE.md#val-restore) | `saved -> unit` |
| val | [`save`](../sig/HS_DS_CORE.md#val-save) | `unit -> saved` |
| val | [`setForced`](../sig/HS_DS_CORE.md#val-setforced) | `string * bool list -> unit` |
| val | [`tupleArity`](../sig/HS_DS_CORE.md#val-tuplearity) | `string -> int option` |
| val | [`tupleData`](../sig/HS_DS_CORE.md#val-tupledata) | `int -> Core.decl` |
| val | [`tycon`](../sig/HS_DS_CORE.md#val-tycon) | `string -> ((string * Core.kind) list * shape) option` |
| val | [`unfold`](../sig/HS_DS_CORE.md#val-unfold) | `Core.ty -> Core.ty option` |
| val | [`unitTy`](../sig/HS_DS_CORE.md#val-unitty) | `Core.ty` |
| val | [`unitVal`](../sig/HS_DS_CORE.md#val-unitval) | `unit -> texp` |
| val | [`valueType`](../sig/HS_DS_CORE.md#val-valuetype) | `string -> Core.ty option` |
| val | [`var`](../sig/HS_DS_CORE.md#val-var) | `string * Core.ty -> texp` |

---

<sub>Generated by runedoc from lib/language/haskell/desugar\_core.sml; do not edit.</sub>
