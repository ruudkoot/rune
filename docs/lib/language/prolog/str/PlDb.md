# structure PlDb

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Languages &rsaquo; [Structures](../structures.md) &rsaquo; **PlDb**

|  |  |
| --- | --- |
| Signature | [`PL_DB`](../sig/PL_DB.md) |
| Status | required |
| Members | 25 |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_db.sml](../../../../../lib/language/prolog/runtime/pl_db.sml) |

## Synopsis

```sml
structure PlDb : PL_DB
```

ISO/IEC 13211-1 Clause 7.5.4 Logical Update View dynamic database
(pl\_db\_sig.sml).

## Members

What each means is on [`PL_DB`](../sig/PL_DB.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`clause_rec`](../sig/PL_DB.md#type-clause_rec) | `{body : PlTerm.term, born : int, dead : int option ref, firstArgKey : first_arg_key, head : PlTerm.term, id : int}` |
| datatype | [`first_arg_key`](../sig/PL_DB.md#type-first_arg_key) | `KeyVar` &#124; `KeyAtom` &#124; `KeyInt` &#124; `KeyList` &#124; `KeyStr` &#124; `KeyString` &#124; `KeyOther` |
| datatype | [`pred_prop`](../sig/PL_DB.md#type-pred_prop) | `PropDynamic` &#124; `PropStatic` &#124; `PropMultifile` &#124; `PropDiscontiguous` &#124; `PropBuiltIn` &#124; `PropIncremental` &#124; `PropTabled` &#124; `PropExported` &#124; `PropImportedFrom` &#124; `PropMetaPredicate` |
| type | [`snapshot`](../sig/PL_DB.md#type-snapshot) | `{clauses : clause_rec list, gen : int}` |
| type | [`state`](../sig/PL_DB.md#type-state) | `{dbGen : int ref, nextClauseId : int ref, onMutation : ({arity : int, module : string, name : string} -> unit) option ref, preds : {active : bool ref, clauses : clause_rec list ref, pi : {arity : int, module : string, name : string}, props : pred_prop list ref} list ref}` |
| exception | [`DbError`](../sig/PL_DB.md#exn-dberror) | `of PlTerm.term` |
| val | [`abolish`](../sig/PL_DB.md#val-abolish) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * {arity : int, module : string, name : string} -> unit` |
| val | [`asserta`](../sig/PL_DB.md#val-asserta) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * {arity : int, module : string, name : string} * PlTerm.term * PlTerm.term -> int` |
| val | [`assertz`](../sig/PL_DB.md#val-assertz) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * {arity : int, module : string, name : string} * PlTerm.term * PlTerm.term -> int` |
| val | [`copyClause`](../sig/PL_DB.md#val-copyclause) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * clause_rec -> PlTerm.term * PlTerm.term` |
| val | [`create`](../sig/PL_DB.md#val-create) | `unit -> state` |
| val | [`currentGen`](../sig/PL_DB.md#val-currentgen) | `state -> int` |
| val | [`currentPredicates`](../sig/PL_DB.md#val-currentpredicates) | `state -> {arity : int, module : string, name : string} list` |
| val | [`declareProp`](../sig/PL_DB.md#val-declareprop) | `state * {arity : int, module : string, name : string} * pred_prop -> unit` |
| val | [`firstArgKeyOfHead`](../sig/PL_DB.md#val-firstargkeyofhead) | `PlTerm.term -> first_arg_key` |
| val | [`hasProp`](../sig/PL_DB.md#val-hasprop) | `state * {arity : int, module : string, name : string} * pred_prop -> bool` |
| val | [`isDynamic`](../sig/PL_DB.md#val-isdynamic) | `state * {arity : int, module : string, name : string} -> bool` |
| val | [`isStatic`](../sig/PL_DB.md#val-isstatic) | `state * {arity : int, module : string, name : string} -> bool` |
| val | [`keyOfTerm`](../sig/PL_DB.md#val-keyofterm) | `PlTerm.term -> first_arg_key` |
| val | [`predProps`](../sig/PL_DB.md#val-predprops) | `state * {arity : int, module : string, name : string} -> pred_prop list` |
| val | [`retractAll`](../sig/PL_DB.md#val-retractall) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * {arity : int, module : string, name : string} * PlTerm.term -> int` |
| val | [`retractById`](../sig/PL_DB.md#val-retractbyid) | `state * {arity : int, module : string, name : string} * int -> bool` |
| val | [`retractFirst`](../sig/PL_DB.md#val-retractfirst) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * {arity : int, module : string, name : string} * PlTerm.term * PlTerm.term -> bool` |
| val | [`setOnMutation`](../sig/PL_DB.md#val-setonmutation) | `state * ({arity : int, module : string, name : string} -> unit) option -> unit` |
| val | [`snapshot`](../sig/PL_DB.md#val-snapshot) | `state * {arity : int, module : string, name : string} * PlTerm.term option -> snapshot` |

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_db.sml; do not edit.</sub>
