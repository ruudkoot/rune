# structure PlSupport

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Languages &rsaquo; [Structures](../structures.md) &rsaquo; **PlSupport**

|  |  |
| --- | --- |
| Signature | [`PL_SUPPORT`](../sig/PL_SUPPORT.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_support.sml](../../../../../lib/language/prolog/runtime/pl_support.sml) |

## Synopsis

```sml
structure PlSupport : PL_SUPPORT
```

Flat global-state runtime support ABI for compiled Prolog bytecode units
(pl\_support\_sig.sml).

## Members

What each means is on [`PL_SUPPORT`](../sig/PL_SUPPORT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`rt_atom_name`](../sig/PL_SUPPORT.md#val-rt_atom_name) | `int -> string` |
| val | [`rt_builtin`](../sig/PL_SUPPORT.md#val-rt_builtin) | `PlTerm.term -> int` |
| val | [`rt_builtin_vec`](../sig/PL_SUPPORT.md#val-rt_builtin_vec) | `PlTerm.term vector -> int` |
| val | [`rt_bump_cp_gen`](../sig/PL_SUPPORT.md#val-rt_bump_cp_gen) | `unit -> int` |
| val | [`rt_catch_pop`](../sig/PL_SUPPORT.md#val-rt_catch_pop) | `unit -> unit` |
| val | [`rt_catch_push`](../sig/PL_SUPPORT.md#val-rt_catch_push) | `PlTerm.term -> int` |
| val | [`rt_catch_throw`](../sig/PL_SUPPORT.md#val-rt_catch_throw) | `PlTerm.term -> PlTerm.term` |
| val | [`rt_clear_wakeups`](../sig/PL_SUPPORT.md#val-rt_clear_wakeups) | `unit -> unit` |
| val | [`rt_copy_term`](../sig/PL_SUPPORT.md#val-rt_copy_term) | `PlTerm.term -> PlTerm.term` |
| val | [`rt_cp_gen`](../sig/PL_SUPPORT.md#val-rt_cp_gen) | `unit -> int` |
| val | [`rt_deref`](../sig/PL_SUPPORT.md#val-rt_deref) | `PlTerm.term -> PlTerm.term` |
| val | [`rt_env`](../sig/PL_SUPPORT.md#val-rt_env) | `unit -> {backQuotes : PlLexer.back_quotes ref, charConv : PlLexer.char_conv ref, charConversion : bool ref, characterEscapes : bool ref, db : {dbGen : int ref, nextClauseId : int ref, onMutation : ({arity : int, module : string, name : string} -> unit) option ref, preds : {active : bool ref, clauses : {body : PlTerm.term, born : int, dead : int option ref, firstArgKey : PlDb.first_arg_key, head : PlTerm.term, id : int} list ref, pi : {arity : int, module : string, name : string}, props : PlDb.pred_prop list ref} list ref}, debug : bool ref, dictTrail : ((int * PlTerm.term) vector ref * (int * PlTerm.term) vector) list ref, doubleQuotes : PlLexer.double_quotes ref, extensions : string list ref, extraFlags : (string * PlTerm.term) list ref, haltHook : (int -> unit) option ref, io : {aliases : (string * int) list ref, curIn : int ref, curOut : int ref, nextId : int ref, streams : {backend : backend, byteOffset : int ref, charCount : int ref, closed : bool ref, eofAction : PlIo.eof_action, eofState : PlIo.eof_state ref, fileName : string option, id : int, isStandard : bool, lineCount : int ref, linePos : int ref, mode : PlIo.io_mode, peekBuf : int list ref, reposition : bool, streamType : PlIo.stream_type} option array ref}, lastCpuMs : IntInf.int ref, lastWallMs : IntInf.int ref, ops : PlOp.table ref, portrayCallback : (PlTerm.term -> string option) option ref, preferRationals : bool ref, protocolOut : TextIO.outstream option ref, protocolWriter : (string -> unit) option ref, replCallback : (string * PlTerm.term list -> WamInterp.builtin_result) option ref, solvers : {active : bool ref, bddMgr : Bdd.manager, chrEntries : {alive : bool ref, args : PlTerm.term vector, functorId : int, id : int} option array ref, chrHistory : string list array, chrNextId : int ref, chrTrail : chr_undo list ref, chrTrailLen : int ref, clpbBddToTerm : PlTerm.term option array ref, clpbNextVar : int ref, clpbStore : Bdd.node ref, clpbTrail : Bdd.node list ref, clpbTrailLen : int ref, clpbVidToBdd : (int * int) list ref, clpfd : FdSolver.store, clpq : RationalSimplex.state, clpr : FloatSimplex.state, markCount : int ref, marks : {chr : int, clpb : int, clpfd : int, clpq : int, clpr : int} option array ref}, startCpu : Timer.cpu_timer, startReal : Timer.real_timer, statsProvider : (unit -> {inferences : int}) option ref, strictIso : bool ref, tabling : {buckets : (string * int) list array ref, entries : {answers : {delayLists : PlTabling.delay_lit list list ref, idx : int, key : string, skel : PlTerm.term vector} list ref, callKey : string, callSkel : PlTerm.term vector, consumers : {contBlob : PlTerm.term, delayCtx : PlTabling.delay_lit list, nextAnsIdx : int ref, ownerMeta : PlTerm.term, targetVars : PlTerm.term vector} list ref, deleted : bool ref, depEntries : int list ref, depPis : {arity : int, module : string, name : string} list ref, dependents : int list ref, directlyInvalid : bool ref, id : int, incremental : bool, invalid : bool ref, negWaiters : (int * int) list ref, nextAnsIdx : int ref, notifiedFailed : bool ref, notifiedTrue : bool ref, pi : {arity : int, module : string, name : string}, posWaiters : (int * int * int) list ref, prevAnswerKeys : string list ref, scc : {dfn : int ref, inStack : bool ref, leader : int ref, lowlink : int ref}, status : PlTabling.status ref, subsumption : PlTabling.subsumption} option array ref, nextId : int ref}, term : {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref}, unknown : string ref}` |
| val | [`rt_fresh_var`](../sig/PL_SUPPORT.md#val-rt_fresh_var) | `unit -> PlTerm.term` |
| val | [`rt_halt`](../sig/PL_SUPPORT.md#val-rt_halt) | `int -> unit` |
| val | [`rt_has_wakeups`](../sig/PL_SUPPORT.md#val-rt_has_wakeups) | `unit -> bool` |
| val | [`rt_init`](../sig/PL_SUPPORT.md#val-rt_init) | `unit -> unit` |
| val | [`rt_init_swi`](../sig/PL_SUPPORT.md#val-rt_init_swi) | `unit -> unit` |
| val | [`rt_intern_atom`](../sig/PL_SUPPORT.md#val-rt_intern_atom) | `string -> int` |
| val | [`rt_intern_functor`](../sig/PL_SUPPORT.md#val-rt_intern_functor) | `PlTerm.term -> int` |
| val | [`rt_last_result`](../sig/PL_SUPPORT.md#val-rt_last_result) | `unit -> PlTerm.term` |
| val | [`rt_print_binding`](../sig/PL_SUPPORT.md#val-rt_print_binding) | `PlTerm.term -> unit` |
| val | [`rt_prompt_depth`](../sig/PL_SUPPORT.md#val-rt_prompt_depth) | `unit -> int` |
| val | [`rt_prompt_pop`](../sig/PL_SUPPORT.md#val-rt_prompt_pop) | `unit -> PlTerm.term` |
| val | [`rt_prompt_push`](../sig/PL_SUPPORT.md#val-rt_prompt_push) | `PlTerm.term -> int` |
| val | [`rt_set_atoms`](../sig/PL_SUPPORT.md#val-rt_set_atoms) | `string vector -> unit` |
| val | [`rt_set_cp_gen`](../sig/PL_SUPPORT.md#val-rt_set_cp_gen) | `int -> unit` |
| val | [`rt_set_functors`](../sig/PL_SUPPORT.md#val-rt_set_functors) | `(int * int) vector -> unit` |
| val | [`rt_solver_mark`](../sig/PL_SUPPORT.md#val-rt_solver_mark) | `unit -> int` |
| val | [`rt_solver_restore`](../sig/PL_SUPPORT.md#val-rt_solver_restore) | `int -> unit` |
| val | [`rt_take_wakeups`](../sig/PL_SUPPORT.md#val-rt_take_wakeups) | `unit -> PlTerm.term` |
| val | [`rt_term_compare`](../sig/PL_SUPPORT.md#val-rt_term_compare) | `PlTerm.term -> int` |
| val | [`rt_term_eq`](../sig/PL_SUPPORT.md#val-rt_term_eq) | `PlTerm.term -> bool` |
| val | [`rt_tidy_trail`](../sig/PL_SUPPORT.md#val-rt_tidy_trail) | `PlTerm.term -> unit` |
| val | [`rt_trail_mark`](../sig/PL_SUPPORT.md#val-rt_trail_mark) | `unit -> int` |
| val | [`rt_trail_replay`](../sig/PL_SUPPORT.md#val-rt_trail_replay) | `int -> unit` |
| val | [`rt_trail_slice`](../sig/PL_SUPPORT.md#val-rt_trail_slice) | `int -> int` |
| val | [`rt_trail_undo`](../sig/PL_SUPPORT.md#val-rt_trail_undo) | `int -> unit` |
| val | [`rt_unify`](../sig/PL_SUPPORT.md#val-rt_unify) | `PlTerm.term -> int` |
| val | [`rt_unify_oc`](../sig/PL_SUPPORT.md#val-rt_unify_oc) | `PlTerm.term -> int` |
| val | [`rt_write_string`](../sig/PL_SUPPORT.md#val-rt_write_string) | `string -> unit` |

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_support.sml; do not edit.</sub>
