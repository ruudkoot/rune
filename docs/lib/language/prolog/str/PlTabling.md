# structure PlTabling

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Languages &rsaquo; [Structures](../structures.md) &rsaquo; **PlTabling**

|  |  |
| --- | --- |
| Signature | [`PL_TABLING`](../sig/PL_TABLING.md) |
| Status | required |
| Members | 49 |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_tabling.sml](../../../../../lib/language/prolog/runtime/pl_tabling.sml) |

## Synopsis

```sml
structure PlTabling : PL_TABLING
```

SLG tabling runtime engine: variant tabling, answer subsumption, WFS,
and incremental dependency graph maintenance (pl\_tabling\_sig.sml).

## Members

What each means is on [`PL_TABLING`](../sig/PL_TABLING.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`add_answer_result`](../sig/PL_TABLING.md#type-add_answer_result) | `AnswerNew` &#124; `AnswerDup` &#124; `AnswerUpgraded` &#124; `AnswerUpdated` &#124; `AnswerFalsified` &#124; `AnswerNeedsJoin` |
| type | [`answer_rec`](../sig/PL_TABLING.md#type-answer_rec) | `{delayLists : delay_lit list list ref, idx : int, key : string, skel : PlTerm.term vector}` |
| type | [`consumer`](../sig/PL_TABLING.md#type-consumer) | `{contBlob : PlTerm.term, delayCtx : delay_lit list, nextAnsIdx : int ref, ownerMeta : PlTerm.term, targetVars : PlTerm.term vector}` |
| datatype | [`delay_lit`](../sig/PL_TABLING.md#type-delay_lit) | `PosDelay` &#124; `NegDelay` |
| type | [`entry_id`](../sig/PL_TABLING.md#type-entry_id) | `int` |
| type | [`residual_clause`](../sig/PL_TABLING.md#type-residual_clause) | `{ansIdx : int, answerSkel : PlTerm.term vector, callSkel : PlTerm.term vector, delayLists : delay_lit list list, entryId : int, pi : {arity : int, module : string, name : string}}` |
| type | [`scc_meta`](../sig/PL_TABLING.md#type-scc_meta) | `{dfn : int ref, inStack : bool ref, leader : int ref, lowlink : int ref}` |
| type | [`state`](../sig/PL_TABLING.md#type-state) | `{buckets : (string * int) list array ref, entries : {answers : answer_rec list ref, callKey : string, callSkel : PlTerm.term vector, consumers : consumer list ref, deleted : bool ref, depEntries : int list ref, depPis : {arity : int, module : string, name : string} list ref, dependents : int list ref, directlyInvalid : bool ref, id : int, incremental : bool, invalid : bool ref, negWaiters : (int * int) list ref, nextAnsIdx : int ref, notifiedFailed : bool ref, notifiedTrue : bool ref, pi : {arity : int, module : string, name : string}, posWaiters : (int * int * int) list ref, prevAnswerKeys : string list ref, scc : scc_meta, status : status ref, subsumption : subsumption} option array ref, nextId : int ref}` |
| datatype | [`status`](../sig/PL_TABLING.md#type-status) | `Fresh` &#124; `Active` &#124; `Complete` &#124; `Invalid` |
| datatype | [`subsumption`](../sig/PL_TABLING.md#type-subsumption) | `SubVariant` &#124; `SubLattice` &#124; `SubMin` &#124; `SubMax` &#124; `SubSum` &#124; `SubPo` &#124; `SubFirst` &#124; `SubLast` |
| datatype | [`truth_val`](../sig/PL_TABLING.md#type-truth_val) | `TruthTrue` &#124; `TruthFalse` &#124; `TruthUndefined` |
| val | [`abolishAll`](../sig/PL_TABLING.md#val-abolishall) | `state -> unit` |
| val | [`abolishModule`](../sig/PL_TABLING.md#val-abolishmodule) | `state * string -> unit` |
| val | [`abolishSubgoals`](../sig/PL_TABLING.md#val-abolishsubgoals) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * {arity : int, module : string, name : string} * PlTerm.term vector -> int` |
| val | [`addAnswer`](../sig/PL_TABLING.md#val-addanswer) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * int * PlTerm.term vector * delay_lit list -> add_answer_result` |
| val | [`addAnswerWithJoin`](../sig/PL_TABLING.md#val-addanswerwithjoin) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * int * PlTerm.term vector * delay_lit list * (PlTerm.term * PlTerm.term -> PlTerm.term option) -> add_answer_result` |
| val | [`addConsumer`](../sig/PL_TABLING.md#val-addconsumer) | `state * int * consumer -> unit` |
| val | [`allEntries`](../sig/PL_TABLING.md#val-allentries) | `state -> int list` |
| val | [`answerTruth`](../sig/PL_TABLING.md#val-answertruth) | `answer_rec -> truth_val` |
| val | [`answers`](../sig/PL_TABLING.md#val-answers) | `state * int -> answer_rec list` |
| val | [`beginReeval`](../sig/PL_TABLING.md#val-beginreeval) | `state * int -> unit` |
| val | [`callResidualProgram`](../sig/PL_TABLING.md#val-callresidualprogram) | `state * int -> residual_clause list` |
| val | [`canonicalize`](../sig/PL_TABLING.md#val-canonicalize) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term vector -> string * PlTerm.term vector` |
| val | [`clearConsumers`](../sig/PL_TABLING.md#val-clearconsumers) | `state * int -> unit` |
| val | [`completeScc`](../sig/PL_TABLING.md#val-completescc) | `state * int list -> unit` |
| val | [`consumers`](../sig/PL_TABLING.md#val-consumers) | `state * int -> consumer list` |
| val | [`create`](../sig/PL_TABLING.md#val-create) | `unit -> state` |
| val | [`directlyDepends`](../sig/PL_TABLING.md#val-directlydepends) | `state * int -> {entries : int list, pis : {arity : int, module : string, name : string} list}` |
| val | [`entryCallSkel`](../sig/PL_TABLING.md#val-entrycallskel) | `state * int -> PlTerm.term vector` |
| val | [`entryPi`](../sig/PL_TABLING.md#val-entrypi) | `state * int -> {arity : int, module : string, name : string}` |
| val | [`entryScc`](../sig/PL_TABLING.md#val-entryscc) | `state * int -> scc_meta` |
| val | [`finishReeval`](../sig/PL_TABLING.md#val-finishreeval) | `state * int -> bool` |
| val | [`getResidual`](../sig/PL_TABLING.md#val-getresidual) | `state * int -> residual_clause list` |
| val | [`hasUnconditionalAnswer`](../sig/PL_TABLING.md#val-hasunconditionalanswer) | `state * int -> bool` |
| val | [`invalidSubgoals`](../sig/PL_TABLING.md#val-invalidsubgoals) | `state -> int list` |
| val | [`invalidateCall`](../sig/PL_TABLING.md#val-invalidatecall) | `state * int -> int list` |
| val | [`invalidatePi`](../sig/PL_TABLING.md#val-invalidatepi) | `state * {arity : int, module : string, name : string} -> int list` |
| val | [`isCompletelyFailed`](../sig/PL_TABLING.md#val-iscompletelyfailed) | `state * int -> bool` |
| val | [`isInvalid`](../sig/PL_TABLING.md#val-isinvalid) | `state * int -> bool` |
| val | [`isVariant`](../sig/PL_TABLING.md#val-isvariant) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term * PlTerm.term -> bool` |
| val | [`lookup`](../sig/PL_TABLING.md#val-lookup) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * {arity : int, module : string, name : string} * PlTerm.term vector -> int option` |
| val | [`lookupOrCreate`](../sig/PL_TABLING.md#val-lookuporcreate) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * {arity : int, module : string, name : string} * PlTerm.term vector * subsumption * bool -> int * PlTerm.term vector * status` |
| val | [`recordDepEntry`](../sig/PL_TABLING.md#val-recorddepentry) | `state * int * int -> unit` |
| val | [`recordDepPi`](../sig/PL_TABLING.md#val-recorddeppi) | `state * int * {arity : int, module : string, name : string} -> unit` |
| val | [`setStatus`](../sig/PL_TABLING.md#val-setstatus) | `state * int * status -> unit` |
| val | [`status`](../sig/PL_TABLING.md#val-status) | `state * int -> status` |
| val | [`transDepends`](../sig/PL_TABLING.md#val-transdepends) | `state * int -> {entries : int list, pis : {arity : int, module : string, name : string} list}` |
| val | [`unconditionalAnswers`](../sig/PL_TABLING.md#val-unconditionalanswers) | `state * int -> answer_rec list` |
| val | [`updateAnswer`](../sig/PL_TABLING.md#val-updateanswer) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * int * int * PlTerm.term vector * delay_lit list -> add_answer_result` |

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_tabling.sml; do not edit.</sub>
