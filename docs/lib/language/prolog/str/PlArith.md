# structure PlArith

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Languages &rsaquo; [Structures](../structures.md) &rsaquo; **PlArith**

|  |  |
| --- | --- |
| Signature | [`PL_ARITH`](../sig/PL_ARITH.md) |
| Status | required |
| Members | 16 |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_arith.sml](../../../../../lib/language/prolog/runtime/pl_arith.sml) |

## Synopsis

```sml
structure PlArith : PL_ARITH
```

ISO/IEC 13211-1 Clause 9, TC2, and opt-in rational arithmetic evaluator
(pl\_arith\_sig.sml).

## Members

What each means is on [`PL_ARITH`](../sig/PL_ARITH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`arith_val`](../sig/PL_ARITH.md#type-arith_val) | `AInt` &#124; `AFloat` &#124; `ARat` |
| type | [`config`](../sig/PL_ARITH.md#type-config) | `{preferRationals : bool, rationals : bool}` |
| exception | [`IsoError`](../sig/PL_ARITH.md#exn-isoerror) | `of PlTerm.term` |
| val | [`compare`](../sig/PL_ARITH.md#val-compare) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * config * PlTerm.term * PlTerm.term -> order` |
| val | [`compareVals`](../sig/PL_ARITH.md#val-comparevals) | `arith_val * arith_val -> order` |
| val | [`eq`](../sig/PL_ARITH.md#val-eq) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * config * PlTerm.term * PlTerm.term -> bool` |
| val | [`eval`](../sig/PL_ARITH.md#val-eval) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * config * PlTerm.term -> arith_val` |
| val | [`evalToTerm`](../sig/PL_ARITH.md#val-evaltoterm) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * config * PlTerm.term -> PlTerm.term` |
| val | [`ge`](../sig/PL_ARITH.md#val-ge) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * config * PlTerm.term * PlTerm.term -> bool` |
| val | [`gt`](../sig/PL_ARITH.md#val-gt) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * config * PlTerm.term * PlTerm.term -> bool` |
| val | [`le`](../sig/PL_ARITH.md#val-le) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * config * PlTerm.term * PlTerm.term -> bool` |
| val | [`lt`](../sig/PL_ARITH.md#val-lt) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * config * PlTerm.term * PlTerm.term -> bool` |
| val | [`neq`](../sig/PL_ARITH.md#val-neq) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * config * PlTerm.term * PlTerm.term -> bool` |
| val | [`rationalConfig`](../sig/PL_ARITH.md#val-rationalconfig) | `config` |
| val | [`strictIsoConfig`](../sig/PL_ARITH.md#val-strictisoconfig) | `config` |
| val | [`toTerm`](../sig/PL_ARITH.md#val-toterm) | `arith_val -> PlTerm.term` |

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_arith.sml; do not edit.</sub>
