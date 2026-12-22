# structure PlSupport

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **PlSupport**

|  |  |
| --- | --- |
| Signature | [`PL_SUPPORT`](../sig/PL_SUPPORT.md) |
| Status | required |
| Members | 105 |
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
| val | [`rt_alloc_cut`](../sig/PL_SUPPORT.md#val-rt_alloc_cut) | `(unit -> unit) -> int` |
| val | [`rt_atom_name`](../sig/PL_SUPPORT.md#val-rt_atom_name) | `int -> string` |
| val | [`rt_builtin`](../sig/PL_SUPPORT.md#val-rt_builtin) | `PlTerm.term -> int` |
| val | [`rt_builtin_meta`](../sig/PL_SUPPORT.md#val-rt_builtin_meta) | `PlTerm.term -> int` |
| val | [`rt_builtin_vec`](../sig/PL_SUPPORT.md#val-rt_builtin_vec) | `PlTerm.term vector -> int` |
| val | [`rt_bump_cp_gen`](../sig/PL_SUPPORT.md#val-rt_bump_cp_gen) | `unit -> int` |
| val | [`rt_catch_cps_push`](../sig/PL_SUPPORT.md#val-rt_catch_cps_push) | `(unit -> unit) -> int` |
| val | [`rt_catch_hfk`](../sig/PL_SUPPORT.md#val-rt_catch_hfk) | `unit -> unit -> unit` |
| val | [`rt_catch_pop`](../sig/PL_SUPPORT.md#val-rt_catch_pop) | `unit -> unit` |
| val | [`rt_catch_push`](../sig/PL_SUPPORT.md#val-rt_catch_push) | `PlTerm.term -> int` |
| val | [`rt_catch_reanc`](../sig/PL_SUPPORT.md#val-rt_catch_reanc) | `unit -> bool` |
| val | [`rt_catch_remove`](../sig/PL_SUPPORT.md#val-rt_catch_remove) | `int -> unit` |
| val | [`rt_catch_save_and_remove`](../sig/PL_SUPPORT.md#val-rt_catch_save_and_remove) | `int -> unit -> unit` |
| val | [`rt_catch_set_invoke`](../sig/PL_SUPPORT.md#val-rt_catch_set_invoke) | `(PlTerm.term -> unit) -> unit` |
| val | [`rt_catch_throw`](../sig/PL_SUPPORT.md#val-rt_catch_throw) | `PlTerm.term -> PlTerm.term` |
| val | [`rt_clear_wakeups`](../sig/PL_SUPPORT.md#val-rt_clear_wakeups) | `unit -> unit` |
| val | [`rt_configure`](../sig/PL_SUPPORT.md#val-rt_configure) | `PlTerm.term -> unit` |
| val | [`rt_cont_begin`](../sig/PL_SUPPORT.md#val-rt_cont_begin) | `PlTerm.term -> unit` |
| val | [`rt_cont_commit`](../sig/PL_SUPPORT.md#val-rt_cont_commit) | `(unit -> unit) -> (unit -> unit) -> unit` |
| val | [`rt_cont_restore_fn`](../sig/PL_SUPPORT.md#val-rt_cont_restore_fn) | `unit -> unit -> unit` |
| val | [`rt_cont_set_sk`](../sig/PL_SUPPORT.md#val-rt_cont_set_sk) | `((unit -> unit) -> unit) -> unit` |
| val | [`rt_cont_slice`](../sig/PL_SUPPORT.md#val-rt_cont_slice) | `int -> int` |
| val | [`rt_cont_valid`](../sig/PL_SUPPORT.md#val-rt_cont_valid) | `int -> bool` |
| val | [`rt_copy_term`](../sig/PL_SUPPORT.md#val-rt_copy_term) | `PlTerm.term -> PlTerm.term` |
| val | [`rt_cp_gen`](../sig/PL_SUPPORT.md#val-rt_cp_gen) | `unit -> int` |
| val | [`rt_cut_count`](../sig/PL_SUPPORT.md#val-rt_cut_count) | `unit -> int` |
| val | [`rt_cut_fk`](../sig/PL_SUPPORT.md#val-rt_cut_fk) | `int -> unit -> unit` |
| val | [`rt_cut_gen`](../sig/PL_SUPPORT.md#val-rt_cut_gen) | `int -> int` |
| val | [`rt_cut_mark`](../sig/PL_SUPPORT.md#val-rt_cut_mark) | `int -> int` |
| val | [`rt_deref`](../sig/PL_SUPPORT.md#val-rt_deref) | `PlTerm.term -> PlTerm.term` |
| val | [`rt_direct_depth`](../sig/PL_SUPPORT.md#val-rt_direct_depth) | `unit -> int` |
| val | [`rt_entry_module`](../sig/PL_SUPPORT.md#val-rt_entry_module) | `unit -> string` |
| val | [`rt_env`](../sig/PL_SUPPORT.md#val-rt_env) | `unit -> {backQuotes : PlLexer.back_quotes ref, charConv : PlLexer.char_conv ref, charConversion : bool ref, characterEscapes : bool ref, db : {dbGen : int ref, nextClauseId : int ref, onMutation : ({arity : int, module : string, name : string} -> unit) option ref, preds : {active : bool ref, clausesBackRev : {body : PlTerm.term, born : int, dead : int option ref, firstArgKey : PlDb.first_arg_key, head : PlTerm.term, id : int} list ref, clausesFront : {body : PlTerm.term, born : int, dead : int option ref, firstArgKey : PlDb.first_arg_key, head : PlTerm.term, id : int} list ref, pi : {arity : int, module : string, name : string}, props : PlDb.pred_prop list ref} list ref}, debug : bool ref, dictTrail : ((int * PlTerm.term) vector ref * (int * PlTerm.term) vector) list ref, doubleQuotes : PlLexer.double_quotes ref, extensions : string list ref, extraFlags : (string * PlTerm.term) list ref, haltHook : (int -> unit) option ref, io : {aliases : (string * int) list ref, curIn : int ref, curOut : int ref, streams : {backend : backend, byteOffset : int ref, charCount : int ref, closed : bool ref, eofAction : PlIo.eof_action, eofState : PlIo.eof_state ref, fileName : string option, id : int, isStandard : bool, lineCount : int ref, linePos : int ref, mode : PlIo.io_mode, peekBuf : int list ref, reposition : bool, streamType : PlIo.stream_type} option DynArray.t}, lastCpuMs : IntInf.int ref, lastWallMs : IntInf.int ref, ops : PlOp.table ref, portrayCallback : (PlTerm.term -> string option) option ref, preferRationals : bool ref, protocolOut : TextIO.outstream option ref, protocolWriter : (string -> unit) option ref, replCallback : (string * PlTerm.term list -> WamInterp.builtin_result) option ref, solvers : {active : bool ref, bddMgr : Bdd.manager, chrEntries : {alive : bool ref, args : PlTerm.term vector, functorId : int, id : int} option DynArray.t, chrHistory : unit StringTable.table, chrTrail : chr_undo list ref, chrTrailLen : int ref, clpbBddToTerm : PlTerm.term option DynArray.t, clpbStore : Bdd.node ref, clpbTrail : Bdd.node list ref, clpbTrailLen : int ref, clpbVidToBdd : int IntTable.table, clpfd : FdSolver.store, clpq : RationalSimplex.state, clpr : FloatSimplex.state, marks : {chr : int, clpb : int, clpfd : int, clpq : int, clpr : int} option DynArray.t}, startCpu : Timer.cpu_timer, startReal : Timer.real_timer, statsProvider : (unit -> {inferences : int}) option ref, strictIso : bool ref, tabling : {entries : {answerKeys : int list StringTable.table ref, answers : {delayLists : PlTabling.delay_lit list list ref, idx : int, key : string, skel : PlTerm.term vector} DynArray.t, callKey : string, callSkel : PlTerm.term vector, consumersRev : {contBlob : PlTerm.term, delayCtx : PlTabling.delay_lit list, nextAnsIdx : int ref, ownerMeta : PlTerm.term, targetVars : PlTerm.term vector} list ref, deleted : bool ref, depEntries : int list ref, depPis : {arity : int, module : string, name : string} list ref, dependents : int list ref, directlyInvalid : bool ref, id : int, incremental : bool, invalid : bool ref, negWaiters : (int * int) list ref, nextAnsIdx : int ref, notifiedFailed : bool ref, notifiedTrue : bool ref, pi : {arity : int, module : string, name : string}, posWaiters : (int * int * int) list ref, prevAnswerKeys : string list ref, scc : {dfn : int ref, inStack : bool ref, leader : int ref, lowlink : int ref}, status : PlTabling.status ref, subsumption : PlTabling.subsumption} option DynArray.t, index : int StringTable.table}, term : {atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref}, unknown : string ref}` |
| val | [`rt_escape_ball`](../sig/PL_SUPPORT.md#val-rt_escape_ball) | `exn -> PlTerm.term` |
| val | [`rt_escape_cdd`](../sig/PL_SUPPORT.md#val-rt_escape_cdd) | `exn -> int` |
| val | [`rt_escape_invoke`](../sig/PL_SUPPORT.md#val-rt_escape_invoke) | `exn -> PlTerm.term -> unit` |
| val | [`rt_exn_kind`](../sig/PL_SUPPORT.md#val-rt_exn_kind) | `exn -> int` |
| val | [`rt_find_call_dynamic`](../sig/PL_SUPPORT.md#val-rt_find_call_dynamic) | `unit -> bool` |
| val | [`rt_find_pred`](../sig/PL_SUPPORT.md#val-rt_find_pred) | `PlTerm.term -> int` |
| val | [`rt_found_pred`](../sig/PL_SUPPORT.md#val-rt_found_pred) | `unit -> PlTerm.term -> unit` |
| val | [`rt_fresh_var`](../sig/PL_SUPPORT.md#val-rt_fresh_var) | `unit -> PlTerm.term` |
| val | [`rt_functor_arity`](../sig/PL_SUPPORT.md#val-rt_functor_arity) | `int -> int` |
| val | [`rt_functor_atom`](../sig/PL_SUPPORT.md#val-rt_functor_atom) | `int -> int` |
| val | [`rt_halt`](../sig/PL_SUPPORT.md#val-rt_halt) | `int -> unit` |
| val | [`rt_has_wakeup_hook`](../sig/PL_SUPPORT.md#val-rt_has_wakeup_hook) | `unit -> bool` |
| val | [`rt_has_wakeups`](../sig/PL_SUPPORT.md#val-rt_has_wakeups) | `unit -> bool` |
| val | [`rt_init`](../sig/PL_SUPPORT.md#val-rt_init) | `unit -> unit` |
| val | [`rt_init_swi`](../sig/PL_SUPPORT.md#val-rt_init_swi) | `unit -> unit` |
| val | [`rt_intern_atom`](../sig/PL_SUPPORT.md#val-rt_intern_atom) | `string -> int` |
| val | [`rt_intern_functor`](../sig/PL_SUPPORT.md#val-rt_intern_functor) | `PlTerm.term -> int` |
| val | [`rt_is_dynamic_pred`](../sig/PL_SUPPORT.md#val-rt_is_dynamic_pred) | `PlTerm.term -> bool` |
| val | [`rt_last_result`](../sig/PL_SUPPORT.md#val-rt_last_result) | `unit -> PlTerm.term` |
| val | [`rt_meta_get_fk`](../sig/PL_SUPPORT.md#val-rt_meta_get_fk) | `unit -> unit -> unit` |
| val | [`rt_meta_get_sk`](../sig/PL_SUPPORT.md#val-rt_meta_get_sk) | `unit -> (unit -> unit) -> unit` |
| val | [`rt_meta_set_fk`](../sig/PL_SUPPORT.md#val-rt_meta_set_fk) | `(unit -> unit) -> unit` |
| val | [`rt_meta_set_sk`](../sig/PL_SUPPORT.md#val-rt_meta_set_sk) | `((unit -> unit) -> unit) -> unit` |
| val | [`rt_mode_flags`](../sig/PL_SUPPORT.md#val-rt_mode_flags) | `unit -> int` |
| val | [`rt_print_binding`](../sig/PL_SUPPORT.md#val-rt_print_binding) | `PlTerm.term -> unit` |
| val | [`rt_prompt_depth`](../sig/PL_SUPPORT.md#val-rt_prompt_depth) | `unit -> int` |
| val | [`rt_prompt_pop`](../sig/PL_SUPPORT.md#val-rt_prompt_pop) | `unit -> PlTerm.term` |
| val | [`rt_prompt_push`](../sig/PL_SUPPORT.md#val-rt_prompt_push) | `PlTerm.term -> int` |
| val | [`rt_raise_direct_fail`](../sig/PL_SUPPORT.md#val-rt_raise_direct_fail) | `unit -> unit` |
| val | [`rt_raise_direct_succeeded`](../sig/PL_SUPPORT.md#val-rt_raise_direct_succeeded) | `unit -> unit` |
| val | [`rt_raise_uncaught`](../sig/PL_SUPPORT.md#val-rt_raise_uncaught) | `PlTerm.term -> unit` |
| val | [`rt_register_alias`](../sig/PL_SUPPORT.md#val-rt_register_alias) | `PlTerm.term -> unit` |
| val | [`rt_register_pred_fn`](../sig/PL_SUPPORT.md#val-rt_register_pred_fn) | `(PlTerm.term -> unit) -> unit` |
| val | [`rt_register_pred_meta`](../sig/PL_SUPPORT.md#val-rt_register_pred_meta) | `PlTerm.term -> unit` |
| val | [`rt_reset_begin`](../sig/PL_SUPPORT.md#val-rt_reset_begin) | `((unit -> unit) -> unit) -> int` |
| val | [`rt_reset_end`](../sig/PL_SUPPORT.md#val-rt_reset_end) | `int -> (unit -> unit) -> unit` |
| val | [`rt_reset_fail`](../sig/PL_SUPPORT.md#val-rt_reset_fail) | `int -> unit` |
| val | [`rt_reset_restore_fn`](../sig/PL_SUPPORT.md#val-rt_reset_restore_fn) | `unit -> unit -> unit` |
| val | [`rt_reset_set_shift`](../sig/PL_SUPPORT.md#val-rt_reset_set_shift) | `(PlTerm.term -> unit) -> unit` |
| val | [`rt_save_ctrl`](../sig/PL_SUPPORT.md#val-rt_save_ctrl) | `unit -> unit -> unit` |
| val | [`rt_set_atoms`](../sig/PL_SUPPORT.md#val-rt_set_atoms) | `string vector -> unit` |
| val | [`rt_set_cp_gen`](../sig/PL_SUPPORT.md#val-rt_set_cp_gen) | `int -> unit` |
| val | [`rt_set_cut_meta`](../sig/PL_SUPPORT.md#val-rt_set_cut_meta) | `PlTerm.term -> unit` |
| val | [`rt_set_direct_depth`](../sig/PL_SUPPORT.md#val-rt_set_direct_depth) | `int -> unit` |
| val | [`rt_set_functors`](../sig/PL_SUPPORT.md#val-rt_set_functors) | `(int * int) vector -> unit` |
| val | [`rt_set_wakeup_hook`](../sig/PL_SUPPORT.md#val-rt_set_wakeup_hook) | `(PlTerm.term -> unit) -> unit` |
| val | [`rt_shift_begin`](../sig/PL_SUPPORT.md#val-rt_shift_begin) | `unit -> bool` |
| val | [`rt_shift_commit`](../sig/PL_SUPPORT.md#val-rt_shift_commit) | `((unit -> unit) -> unit) -> int` |
| val | [`rt_shift_cont`](../sig/PL_SUPPORT.md#val-rt_shift_cont) | `unit -> PlTerm.term` |
| val | [`rt_shift_finish`](../sig/PL_SUPPORT.md#val-rt_shift_finish) | `(unit -> unit) -> PlTerm.term -> unit` |
| val | [`rt_shift_fk`](../sig/PL_SUPPORT.md#val-rt_shift_fk) | `unit -> unit -> unit` |
| val | [`rt_solver_mark`](../sig/PL_SUPPORT.md#val-rt_solver_mark) | `unit -> int` |
| val | [`rt_solver_restore`](../sig/PL_SUPPORT.md#val-rt_solver_restore) | `int -> unit` |
| val | [`rt_take_wakeups`](../sig/PL_SUPPORT.md#val-rt_take_wakeups) | `unit -> PlTerm.term` |
| val | [`rt_term_compare`](../sig/PL_SUPPORT.md#val-rt_term_compare) | `PlTerm.term -> int` |
| val | [`rt_term_eq`](../sig/PL_SUPPORT.md#val-rt_term_eq) | `PlTerm.term -> bool` |
| val | [`rt_throw`](../sig/PL_SUPPORT.md#val-rt_throw) | `PlTerm.term -> unit` |
| val | [`rt_tidy_trail`](../sig/PL_SUPPORT.md#val-rt_tidy_trail) | `PlTerm.term -> unit` |
| val | [`rt_trail_mark`](../sig/PL_SUPPORT.md#val-rt_trail_mark) | `unit -> int` |
| val | [`rt_trail_replay`](../sig/PL_SUPPORT.md#val-rt_trail_replay) | `int -> unit` |
| val | [`rt_trail_slice`](../sig/PL_SUPPORT.md#val-rt_trail_slice) | `int -> int` |
| val | [`rt_trail_undo`](../sig/PL_SUPPORT.md#val-rt_trail_undo) | `int -> unit` |
| val | [`rt_uncaught_ball`](../sig/PL_SUPPORT.md#val-rt_uncaught_ball) | `exn -> PlTerm.term` |
| val | [`rt_unify`](../sig/PL_SUPPORT.md#val-rt_unify) | `PlTerm.term -> int` |
| val | [`rt_unify_oc`](../sig/PL_SUPPORT.md#val-rt_unify_oc) | `PlTerm.term -> int` |
| val | [`rt_unknown_is_fail`](../sig/PL_SUPPORT.md#val-rt_unknown_is_fail) | `unit -> bool` |
| val | [`rt_wakeup_call`](../sig/PL_SUPPORT.md#val-rt_wakeup_call) | `PlTerm.term -> unit` |
| val | [`rt_wakeup_get_fk`](../sig/PL_SUPPORT.md#val-rt_wakeup_get_fk) | `unit -> unit -> unit` |
| val | [`rt_wakeup_get_sk`](../sig/PL_SUPPORT.md#val-rt_wakeup_get_sk) | `unit -> (unit -> unit) -> unit` |
| val | [`rt_wakeup_set_fk`](../sig/PL_SUPPORT.md#val-rt_wakeup_set_fk) | `(unit -> unit) -> unit` |
| val | [`rt_wakeup_set_sk`](../sig/PL_SUPPORT.md#val-rt_wakeup_set_sk) | `((unit -> unit) -> unit) -> unit` |
| val | [`rt_write_string`](../sig/PL_SUPPORT.md#val-rt_write_string) | `string -> unit` |

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_support.sml; do not edit.</sub>
