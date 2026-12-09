# structure WamInterp

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Languages &rsaquo; [Structures](../structures.md) &rsaquo; **WamInterp**

|  |  |
| --- | --- |
| Signature | [`WAM_INTERP`](../sig/WAM_INTERP.md) |
| Status | required |
| Members | 45 |
| Tests | not listed |
| Source | [lib/language/prolog/wam/wam\_interp.sml](../../../../../lib/language/prolog/wam/wam_interp.sml) |

## Synopsis

```sml
structure WamInterp : WAM_INTERP
```

Reference CPS/backtracking interpreter for WAM-lite programs
(wam\_interp\_sig.sml).

## Members

What each means is on [`WAM_INTERP`](../sig/WAM_INTERP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`all_outcome`](../sig/WAM_INTERP.md#type-all_outcome) | `Solutions` &#124; `AllUncaught` &#124; `AllStepLimit` |
| type | [`builtin_fn`](../sig/WAM_INTERP.md#type-builtin_fn) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term list -> builtin_result` |
| datatype | [`builtin_result`](../sig/WAM_INTERP.md#type-builtin_result) | `BuiltinOk` &#124; `BuiltinFail` &#124; `BuiltinThrow` |
| type | [`config`](../sig/WAM_INTERP.md#type-config) | `{builtins : (string * builtin_fn) list, dynamic : dynamic_hook option, occurs_check : PlTerm.occurs_check, steps : int option, wakeup : wakeup_hook option}` |
| datatype | [`debug_cmd`](../sig/WAM_INTERP.md#type-debug_cmd) | `DbgCreep` &#124; `DbgSkip` &#124; `DbgLeap` &#124; `DbgUp` &#124; `DbgFail` &#124; `DbgRetry` &#124; `DbgAbort` &#124; `DbgNodebug` &#124; `DbgExit` |
| type | [`debug_frame`](../sig/WAM_INTERP.md#type-debug_frame) | `{clauseIdx : int option, depth : int, goal : PlTerm.term, hasAlt : bool, inv : int, pi : {arity : int, module : string, name : string}, solverMark : int, trailMark : int}` |
| datatype | [`debug_port`](../sig/WAM_INTERP.md#type-debug_port) | `PortCall` &#124; `PortExit` &#124; `PortRedo` &#124; `PortFail` &#124; `PortUnify` &#124; `PortException` |
| type | [`dynamic_hook`](../sig/WAM_INTERP.md#type-dynamic_hook) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * {arity : int, module : string, name : string} * PlTerm.term list * ((unit -> unit) -> unit) * (unit -> unit) -> unit` |
| datatype | [`interactive_outcome`](../sig/WAM_INTERP.md#type-interactive_outcome) | `InterDone` &#124; `InterFailure` &#124; `InterUncaught` &#124; `InterStepLimit` &#124; `InterAborted` &#124; `InterExit` |
| datatype | [`interrupt_action`](../sig/WAM_INTERP.md#type-interrupt_action) | `IntContinue` &#124; `IntAbort` &#124; `IntTrace` &#124; `IntDebug` &#124; `IntBreak` &#124; `IntExit` |
| datatype | [`outcome`](../sig/WAM_INTERP.md#type-outcome) | `Success` &#124; `Failure` &#124; `Uncaught` &#124; `StepLimit` |
| datatype | [`sol_action`](../sig/WAM_INTERP.md#type-sol_action) | `SolStop` &#124; `SolRedo` &#124; `SolTraceRedo` |
| type | [`solver_trail`](../sig/WAM_INTERP.md#type-solver_trail) | `{mark : unit -> int, restore : int -> unit}` |
| type | [`vm`](../sig/WAM_INTERP.md#type-vm) | `{catcher_stack : catcher_entry list ref, config : config, cont_count : int ref, conts : {forward_trail : (PlTerm.binding ref * PlTerm.binding) vector, pid : int, run : {cp_id : int, cp_stack : (int * {arity : int, module : string, name : string}) list, cut_gen : int, fk : unit -> unit, mark : int} -> unit, saved_catchers : catcher_entry list, saved_delims : (int * ({cp_id : int, cp_stack : (int * {arity : int, module : string, name : string}) list, cut_gen : int, fk : unit -> unit, mark : int} -> unit)) list} option array ref, cp_stack : (int * {arity : int, module : string, name : string}) list ref, cut_count : int ref, cuts : {cp_id : int, cp_stack : (int * {arity : int, module : string, name : string}) list, cut_gen : int, fk : unit -> unit, mark : int} option array ref, debug_active : bool ref, debug_hook : (debug_port * debug_frame * debug_frame list -> debug_cmd) option ref, debug_inv : int ref, debug_skip_inv : int option ref, debug_stack : debug_frame list ref, debug_unify : {clause : int ref, emit : int option -> bool, fired : bool ref, inv : int} option ref, delim_stack : (int * ({cp_id : int, cp_stack : (int * {arity : int, module : string, name : string}) list, cut_gen : int, fk : unit -> unit, mark : int} -> unit)) list ref, direct_depth : int ref, fid_error2 : int, fid_eval1 : int, fid_exist2 : int, fid_rep1 : int, fid_type2 : int, has_attr_wakeup : bool ref, id_cons : int, id_error : int, id_eval_error : int, id_exist_error : int, id_fail : int, id_false : int, id_rep_error : int, id_reset : int, id_shift : int, id_term : int, id_true : int, id_type_error : int, id_zero_div : int, inferences : int ref, interrupt_hook : (unit -> interrupt_action) option ref, interrupt_pending : bool ref, last_exception : PlTerm.term option ref, next_id : int ref, procs : {buckets : (string * {blocks : block_map, proc : {arity : int, blocks : {instrs : Wam.instr list, label : int} list, det : Wam.det, dynamic : bool, entry : int, nregs : int, pi : {arity : int, module : string, name : string}, shift_free : bool}}) list array ref, count : int ref}, program : {atoms : string vector, functors : (int * int) vector, init : {arity : int, module : string, name : string} list, procs : {arity : int, blocks : {instrs : Wam.instr list, label : int} list, det : Wam.det, dynamic : bool, entry : int, nregs : int, pi : {arity : int, module : string, name : string}, shift_free : bool} list}, prompt_stack : prompt_entry list ref, solver_trail : solver_trail option ref, state : {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref}, steps : int ref}` |
| type | [`wakeup_hook`](../sig/WAM_INTERP.md#type-wakeup_hook) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list * ((unit -> unit) -> unit) * (unit -> unit) -> unit` |
| exception | [`Stuck`](../sig/WAM_INTERP.md#exn-stuck) | `of string` |
| val | [`abolishProcedure`](../sig/WAM_INTERP.md#val-abolishprocedure) | `vm * {arity : int, module : string, name : string} -> unit` |
| val | [`activeChoicepoints`](../sig/WAM_INTERP.md#val-activechoicepoints) | `vm -> (int * {arity : int, module : string, name : string}) list` |
| val | [`allProcedures`](../sig/WAM_INTERP.md#val-allprocedures) | `vm -> {arity : int, module : string, name : string} list` |
| val | [`clearInterrupt`](../sig/WAM_INTERP.md#val-clearinterrupt) | `vm -> unit` |
| val | [`create`](../sig/WAM_INTERP.md#val-create) | `{atoms : string vector, functors : (int * int) vector, init : {arity : int, module : string, name : string} list, procs : {arity : int, blocks : {instrs : Wam.instr list, label : int} list, det : Wam.det, dynamic : bool, entry : int, nregs : int, pi : {arity : int, module : string, name : string}, shift_free : bool} list} * config -> vm` |
| val | [`createWithSolverTrail`](../sig/WAM_INTERP.md#val-createwithsolvertrail) | `{atoms : string vector, functors : (int * int) vector, init : {arity : int, module : string, name : string} list, procs : {arity : int, blocks : {instrs : Wam.instr list, label : int} list, det : Wam.det, dynamic : bool, entry : int, nregs : int, pi : {arity : int, module : string, name : string}, shift_free : bool} list} * config * solver_trail -> vm` |
| val | [`debugStack`](../sig/WAM_INTERP.md#val-debugstack) | `vm -> debug_frame list` |
| val | [`defaultConfig`](../sig/WAM_INTERP.md#val-defaultconfig) | `config` |
| val | [`hasProcedure`](../sig/WAM_INTERP.md#val-hasprocedure) | `vm * {arity : int, module : string, name : string} -> bool` |
| val | [`inferences`](../sig/WAM_INTERP.md#val-inferences) | `vm -> int` |
| val | [`isDebugActive`](../sig/WAM_INTERP.md#val-isdebugactive) | `vm -> bool` |
| val | [`lastException`](../sig/WAM_INTERP.md#val-lastexception) | `vm -> PlTerm.term option` |
| val | [`loadProcedures`](../sig/WAM_INTERP.md#val-loadprocedures) | `vm * {atoms : string vector, functors : (int * int) vector, init : {arity : int, module : string, name : string} list, procs : {arity : int, blocks : {instrs : Wam.instr list, label : int} list, det : Wam.det, dynamic : bool, entry : int, nregs : int, pi : {arity : int, module : string, name : string}, shift_free : bool} list} -> unit` |
| val | [`lookupProcedure`](../sig/WAM_INTERP.md#val-lookupprocedure) | `vm * {arity : int, module : string, name : string} -> {arity : int, blocks : {instrs : Wam.instr list, label : int} list, det : Wam.det, dynamic : bool, entry : int, nregs : int, pi : {arity : int, module : string, name : string}, shift_free : bool} option` |
| val | [`requestAbort`](../sig/WAM_INTERP.md#val-requestabort) | `vm -> 'a` |
| val | [`requestExit`](../sig/WAM_INTERP.md#val-requestexit) | `vm * int -> 'a` |
| val | [`requestInterrupt`](../sig/WAM_INTERP.md#val-requestinterrupt) | `vm -> unit` |
| val | [`resetInferences`](../sig/WAM_INTERP.md#val-resetinferences) | `vm -> unit` |
| val | [`runAll`](../sig/WAM_INTERP.md#val-runall) | `vm * {arity : int, module : string, name : string} * PlTerm.term list * int option -> all_outcome` |
| val | [`runFirst`](../sig/WAM_INTERP.md#val-runfirst) | `vm * {arity : int, module : string, name : string} * PlTerm.term list -> outcome` |
| val | [`runInit`](../sig/WAM_INTERP.md#val-runinit) | `vm -> outcome` |
| val | [`runInteractive`](../sig/WAM_INTERP.md#val-runinteractive) | `vm * {arity : int, module : string, name : string} * PlTerm.term list * ({args : PlTerm.term list, choiceDepth : int, hasMore : bool} -> sol_action) -> interactive_outcome` |
| val | [`runProgram`](../sig/WAM_INTERP.md#val-runprogram) | `{atoms : string vector, functors : (int * int) vector, init : {arity : int, module : string, name : string} list, procs : {arity : int, blocks : {instrs : Wam.instr list, label : int} list, det : Wam.det, dynamic : bool, entry : int, nregs : int, pi : {arity : int, module : string, name : string}, shift_free : bool} list} * config -> outcome` |
| val | [`setDebugActive`](../sig/WAM_INTERP.md#val-setdebugactive) | `vm * bool -> unit` |
| val | [`setDebugHook`](../sig/WAM_INTERP.md#val-setdebughook) | `vm * (debug_port * debug_frame * debug_frame list -> debug_cmd) option -> unit` |
| val | [`setInterruptHook`](../sig/WAM_INTERP.md#val-setinterrupthook) | `vm * (unit -> interrupt_action) option -> unit` |
| val | [`setSolverTrail`](../sig/WAM_INTERP.md#val-setsolvertrail) | `vm * solver_trail option -> unit` |
| val | [`state`](../sig/WAM_INTERP.md#val-state) | `vm -> {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref}` |
| val | [`stepsUsed`](../sig/WAM_INTERP.md#val-stepsused) | `vm -> int` |

---

<sub>Generated by runedoc from lib/language/prolog/wam/wam\_interp.sml; do not edit.</sub>
