(* Flat global-state runtime support ABI for compiled Prolog bytecode units
   (`bin/rprolog.support.layer`; docs/plans/language/prolog.md, D6 and M8).

   Every exported function in this ABI takes a single non-tuple monomorphic
   argument and returns a single non-tuple monomorphic result so Rune's
   `Workers` pass never splits cross-unit call signatures across `-O0`, `-O1`,
   and `-O2`. Multi-argument helpers pack operands into a `PlTerm.List (a, b)`
   pair or a `PlTerm.term vector`.

   Area: Compiler and languages *)
signature PL_SUPPORT =
sig
  (* ---- ABI conventions ----

     - Status codes returned by `rt_unify` / `rt_unify_oc`:
       `0` = failure, `1` = success, `2` = ISO occurs-check representation error.
     - Status codes returned by `rt_builtin` / `rt_builtin_vec`:
       `0` = failure, `1` = success (optional result via `rt_last_result`),
       `2` = ISO throw (exception ball via `rt_last_result`).
     - Multi-argument calls pack pairs as `PlTerm.List (a, b)` and vectors as
       `PlTerm.term vector` with element `0` holding the builtin name
       (`PlTerm.String` or `PlTerm.Atom`). *)

  (* ---- Lifecycle and symbol tables ---- *)

  (* `rt_init ()` resets the global runtime environment to strict ISO defaults. *)
  val rt_init : unit -> unit

  (* `rt_init_swi ()` resets the global runtime environment with SWI extensions enabled. *)
  val rt_init_swi : unit -> unit

  (* `rt_set_atoms names` initializes the global atom table from `names` in id order. *)
  val rt_set_atoms : string vector -> unit

  (* `rt_set_functors specs` initializes the global functor table from `(atomId, arity)` specs. *)
  val rt_set_functors : (int * int) vector -> unit

  (* `rt_intern_atom name` interns `name` in the global atom table and returns its id. *)
  val rt_intern_atom : string -> int

  (* `rt_atom_name id` returns the string spelling of global atom `id`. *)
  val rt_atom_name : int -> string

  (* `rt_intern_functor pair` interns `(atomId, arity)` passed as `PlTerm.List (Int atomId, Int arity)`. *)
  val rt_intern_functor : PlTerm.term -> int

  (* ---- Logic variables, dereferencing, and unification ---- *)

  (* `rt_fresh_var ()` allocates a fresh unbound logic variable in the global state. *)
  val rt_fresh_var : unit -> PlTerm.term

  (* `rt_deref term` follows bound variable chains to the representative term. *)
  val rt_deref : PlTerm.term -> PlTerm.term

  (* `rt_unify pair` unifies `a` and `b` passed as `PlTerm.List (a, b)`, returning `0`, `1`, or `2`. *)
  val rt_unify : PlTerm.term -> int

  (* `rt_unify_oc pair` unifies `a` and `b` passed as `PlTerm.List (a, b)` with strict occurs check. *)
  val rt_unify_oc : PlTerm.term -> int

  (* `rt_copy_term term` returns a fresh variable-renamed copy of `term` preserving cycles. *)
  val rt_copy_term : PlTerm.term -> PlTerm.term

  (* `rt_term_eq pair` tests cycle-safe structural identity `a == b` for `PlTerm.List (a, b)`. *)
  val rt_term_eq : PlTerm.term -> bool

  (* `rt_term_compare pair` compares `PlTerm.List (a, b)` in ISO standard order (`~1`, `0`, or `1`). *)
  val rt_term_compare : PlTerm.term -> int

  (* ---- Trail, choice-point generations, and solver checkpoints ---- *)

  (* `rt_trail_mark ()` returns the current global Prolog trail watermark. *)
  val rt_trail_mark : unit -> int

  (* `rt_trail_undo mark` unwinds global Prolog variable bindings back to `mark`. *)
  val rt_trail_undo : int -> unit

  (* `rt_cp_gen ()` returns the current choice-point generation counter. *)
  val rt_cp_gen : unit -> int

  (* `rt_bump_cp_gen ()` increments the choice-point generation counter and returns the new value. *)
  val rt_bump_cp_gen : unit -> int

  (* `rt_set_cp_gen gen` adjusts choice-point tracking after a cut or failure. *)
  val rt_set_cp_gen : int -> unit

  (* `rt_tidy_trail pair` compacts obsolete trail entries for `PlTerm.List (Int mark, Int cutGen)`. *)
  val rt_tidy_trail : PlTerm.term -> unit

  (* `rt_solver_mark ()` captures a synchronized checkpoint across all CLP solvers, CHR, and dict trail. *)
  val rt_solver_mark : unit -> int

  (* `rt_solver_restore mark` restores all CLP solvers, CHR, and dict trail to checkpoint `mark`. *)
  val rt_solver_restore : int -> unit

  (* ---- Delimited control (`reset/3` and `shift/1`) ---- *)

  (* `rt_prompt_push payload` pushes a delimited prompt frame and increments prompt depth. *)
  val rt_prompt_push : PlTerm.term -> int

  (* `rt_prompt_pop ()` pops the innermost prompt frame and returns its payload or `Atom 0`. *)
  val rt_prompt_pop : unit -> PlTerm.term

  (* `rt_prompt_depth ()` returns the current nesting depth of active `reset` prompts. *)
  val rt_prompt_depth : unit -> int

  (* `rt_trail_slice mark` captures a forward trail slice from `mark` and returns its handle id. *)
  val rt_trail_slice : int -> int

  (* `rt_trail_replay h` replays the forward trail slice stored under handle `h`. *)
  val rt_trail_replay : int -> unit

  (* ---- Exception catcher stack (`catch/3` and `throw/1`) ---- *)

  (* `rt_catch_push payload` pushes an exception catcher capturing current trail and solver marks. *)
  val rt_catch_push : PlTerm.term -> int

  (* `rt_catch_pop ()` discards the innermost active exception catcher. *)
  val rt_catch_pop : unit -> unit

  (* `rt_catch_throw ball` unwinds to the innermost catcher and returns `PlTerm.List (payload, ballCopy)`.

     Returns `PlTerm.Atom 0` if no catcher is active. *)
  val rt_catch_throw : PlTerm.term -> PlTerm.term

  (* ---- Attributed variable wakeups ---- *)

  (* `rt_has_wakeups ()` is `true` when at least one attributed-variable wakeup is pending. *)
  val rt_has_wakeups : unit -> bool

  (* `rt_take_wakeups ()` drains pending wakeups as a Prolog list of `'$wakeup'(Var, Mod, Attr, Val)`. *)
  val rt_take_wakeups : unit -> PlTerm.term

  (* `rt_clear_wakeups ()` discards all pending attributed-variable wakeups. *)
  val rt_clear_wakeups : unit -> unit

  (* ---- Built-in dispatch, output, and process termination ---- *)

  (* `rt_builtin req` invokes a built-in from `PlTerm.List (nameTerm, argsList)`, returning `0`, `1`, or `2`. *)
  val rt_builtin : PlTerm.term -> int

  (* `rt_builtin_vec args` invokes a built-in where element `0` is the name and `1..n` are arguments. *)
  val rt_builtin_vec : PlTerm.term vector -> int

  (* `rt_last_result ()` returns the result term or exception ball from the last built-in call. *)
  val rt_last_result : unit -> PlTerm.term

  (* `rt_print_binding pair` writes `VarName = <formatted term>` for `PlTerm.List (String name, term)`. *)
  val rt_print_binding : PlTerm.term -> unit

  (* `rt_write_string s` writes raw UTF-8 text `s` to the current output stream. *)
  val rt_write_string : string -> unit

  (* `rt_halt code` flushes streams and terminates execution with exit status `code`. *)
  val rt_halt : int -> unit

  (* `rt_env ()` returns the active global `PlBuiltins.runtime_env` for SML host code and tests. *)
  val rt_env : unit -> PlBuiltins.runtime_env

  (* ---- Non-destructive runtime configuration and functor lookup ---- *)

  (* `rt_configure spec` applies runtime mode flags and extensions without resetting tables. *)
  val rt_configure : PlTerm.term -> unit

  (* `rt_mode_flags ()` returns bitmask `1=swi`, `2=quintus`, `4=unknown_fail`, `8=delimited`. *)
  val rt_mode_flags : unit -> int

  (* `rt_entry_module ()` returns the configured default entry module name. *)
  val rt_entry_module : unit -> string

  (* `rt_unknown_is_fail ()` is `true` when unknown-predicate flag is `fail` or `warning`. *)
  val rt_unknown_is_fail : unit -> bool

  (* `rt_functor_atom fid` returns the atom id of global functor `fid`. *)
  val rt_functor_atom : int -> int

  (* `rt_functor_arity fid` returns the arity of global functor `fid`. *)
  val rt_functor_arity : int -> int

  (* ---- Shared cross-unit runtime exceptions ---- *)

  (* `rt_raise_uncaught ball` raises the shared uncaught Prolog exception with `ball`. *)
  val rt_raise_uncaught : PlTerm.term -> unit

  (* `rt_raise_direct_fail ()` raises the shared direct-call failure escape exception. *)
  val rt_raise_direct_fail : unit -> unit

  (* `rt_raise_direct_succeeded ()` raises the shared direct-call early-success exception. *)
  val rt_raise_direct_succeeded : unit -> unit

  (* `rt_exn_kind ex` classifies `ex`: `1=uncaught`, `2=fail`, `3=succeeded`, `4=escape`, `0=other`. *)
  val rt_exn_kind : exn -> int

  (* `rt_uncaught_ball ex` extracts the Prolog ball term from an uncaught exception. *)
  val rt_uncaught_ball : exn -> PlTerm.term

  (* `rt_escape_cdd ex` returns the catcher direct-call depth recorded in escape `ex`. *)
  val rt_escape_cdd : exn -> int

  (* `rt_escape_invoke ex` returns the handler continuation saved inside escape `ex`. *)
  val rt_escape_invoke : exn -> (PlTerm.term -> unit)

  (* `rt_escape_ball ex` extracts the copied Prolog exception ball from escape `ex`. *)
  val rt_escape_ball : exn -> PlTerm.term

  (* ---- Shared cross-unit CPS control state ---- *)

  (* `rt_save_ctrl ()` snapshots active prompt, delim, and catcher stacks as a restore closure. *)
  val rt_save_ctrl : unit -> (unit -> unit)

  (* `rt_direct_depth ()` returns the active nesting depth of direct-style calls. *)
  val rt_direct_depth : unit -> int

  (* `rt_set_direct_depth d` sets the active direct-call nesting depth to `d`. *)
  val rt_set_direct_depth : int -> unit

  (* `rt_alloc_cut fk` allocates a cut barrier id storing failure continuation `fk`. *)
  val rt_alloc_cut : (unit -> unit) -> int

  (* `rt_set_cut_meta spec` sets `trailMark` and `cpGen` for `List (cid, List (mark, gen))`. *)
  val rt_set_cut_meta : PlTerm.term -> unit

  (* `rt_cut_count ()` returns the number of allocated cut barrier ids. *)
  val rt_cut_count : unit -> int

  (* `rt_cut_fk cid` returns the saved failure continuation for cut id `cid`. *)
  val rt_cut_fk : int -> (unit -> unit)

  (* `rt_cut_mark cid` returns the saved trail mark for cut id `cid`. *)
  val rt_cut_mark : int -> int

  (* `rt_cut_gen cid` returns the saved choicepoint generation for cut id `cid`. *)
  val rt_cut_gen : int -> int

  (* `rt_catch_cps_push fk` pushes a CPS catcher with failure continuation `fk`, returning its id. *)
  val rt_catch_cps_push : (unit -> unit) -> int

  (* `rt_catch_set_invoke handler` binds the ball handler function on the active CPS catcher. *)
  val rt_catch_set_invoke : (PlTerm.term -> unit) -> unit

  (* `rt_catch_remove cid` removes CPS catcher `cid` from the active catcher stack. *)
  val rt_catch_remove : int -> unit

  (* `rt_catch_save_and_remove cid` removes catcher `cid` and returns a restore closure. *)
  val rt_catch_save_and_remove : int -> (unit -> unit)

  (* `rt_catch_hfk ()` returns the failure continuation for the currently invoked catcher. *)
  val rt_catch_hfk : unit -> (unit -> unit)

  (* `rt_catch_reanc ()` reports whether the currently invoked catcher was reanchored by `shift`. *)
  val rt_catch_reanc : unit -> bool

  (* `rt_throw ball` unwinds state to the innermost catcher or raises a shared uncaught error. *)
  val rt_throw : PlTerm.term -> unit

  (* `rt_reset_begin onNormal` pushes a delimited prompt and returns its prompt id. *)
  val rt_reset_begin : ((unit -> unit) -> unit) -> int

  (* `rt_reset_set_shift onShift` binds the shift handler function on the active prompt. *)
  val rt_reset_set_shift : (PlTerm.term -> unit) -> unit

  (* `rt_reset_end pid` pops prompt `pid` normally and returns its outer continuation. *)
  val rt_reset_end : int -> ((unit -> unit) -> unit)

  (* `rt_reset_restore_fn ()` returns the stack-restore closure captured by `rt_reset_end`. *)
  val rt_reset_restore_fn : unit -> (unit -> unit)

  (* `rt_reset_fail pid` drops prompt `pid` and its delim marker upon failure. *)
  val rt_reset_fail : int -> unit

  (* `rt_shift_begin ()` captures the active prompt up to `shift`, returning `false` if none. *)
  val rt_shift_begin : unit -> bool

  (* `rt_shift_commit runCont` stores continuation `runCont` and returns its blob id. *)
  val rt_shift_commit : ((unit -> unit) -> unit) -> int

  (* `rt_shift_finish fk` unwinds stacks past the prompt and returns its `onShift` handler. *)
  val rt_shift_finish : (unit -> unit) -> (PlTerm.term -> unit)

  (* `rt_shift_cont ()` returns the continuation blob allocated by `rt_shift_commit`. *)
  val rt_shift_cont : unit -> PlTerm.term

  (* `rt_shift_fk ()` returns the backtracking failure continuation saved at `shift`. *)
  val rt_shift_fk : unit -> (unit -> unit)

  (* `rt_cont_valid cid` is `true` if `cid` names a valid captured delimited continuation. *)
  val rt_cont_valid : int -> bool

  (* `rt_cont_slice cid` returns the trail slice handle id stored in continuation `cid`. *)
  val rt_cont_slice : int -> int

  (* `rt_cont_begin spec` saves current stacks and unwind hook for `List (cid, List (mark, smark))`. *)
  val rt_cont_begin : PlTerm.term -> unit

  (* `rt_cont_restore_fn ()` returns the unwind closure prepared by `rt_cont_begin`. *)
  val rt_cont_restore_fn : unit -> (unit -> unit)

  (* `rt_cont_set_sk sk` stages the outer resumption continuation before `rt_cont_commit`. *)
  val rt_cont_set_sk : ((unit -> unit) -> unit) -> unit

  (* `rt_cont_commit resumeFk` installs saved delims/reanchored catchers and returns `runCont`. *)
  val rt_cont_commit : (unit -> unit) -> ((unit -> unit) -> unit)

  (* ---- Cross-unit meta-call predicate registry, built-ins, and wakeup hooks ---- *)

  (* `rt_register_pred_meta spec` prepares registration for `List (mod, List (name, List (arity, flags)))`. *)
  val rt_register_pred_meta : PlTerm.term -> unit

  (* `rt_register_pred_fn f` registers CPS wrapper `f` for the predicate named by `rt_register_pred_meta`. *)
  val rt_register_pred_fn : (PlTerm.term -> unit) -> unit

  (* `rt_register_alias spec` registers an imported alias `List (aMod, aName, arity, tMod, tName, exp)`. *)
  val rt_register_alias : PlTerm.term -> unit

  (* `rt_find_pred req` resolves `List (modAtom, List (goal, expOnly))`: `0=none`, `1=ok`, `2=private`. *)
  val rt_find_pred : PlTerm.term -> int

  (* `rt_found_pred ()` returns the CPS wrapper closure resolved by `rt_find_pred`. *)
  val rt_found_pred : unit -> (PlTerm.term -> unit)

  (* `rt_meta_set_sk sk` stages success continuation `sk` for the resolved meta-call wrapper. *)
  val rt_meta_set_sk : ((unit -> unit) -> unit) -> unit

  (* `rt_meta_get_sk ()` retrieves the staged success continuation inside a meta-call wrapper. *)
  val rt_meta_get_sk : unit -> ((unit -> unit) -> unit)

  (* `rt_meta_set_fk fk` stages failure continuation `fk` for the resolved meta-call wrapper. *)
  val rt_meta_set_fk : (unit -> unit) -> unit

  (* `rt_meta_get_fk ()` retrieves the staged failure continuation inside a meta-call wrapper. *)
  val rt_meta_get_fk : unit -> (unit -> unit)

  (* `rt_builtin_meta goal` dispatches a meta-called built-in: `0=none`, `1=ok`, `2=throw`, `3=fail`. *)
  val rt_builtin_meta : PlTerm.term -> int

  (* `rt_is_dynamic_pred req` is `true` if `List (modAtom, goal)` names a dynamic predicate. *)
  val rt_is_dynamic_pred : PlTerm.term -> bool

  (* `rt_find_call_dynamic ()` stages `user:'$call_dynamic'/2` if registered and returns `true`. *)
  val rt_find_call_dynamic : unit -> bool

  (* `rt_set_wakeup_hook f` installs the cross-unit attributed-variable wakeup hook wrapper `f`. *)
  val rt_set_wakeup_hook : (PlTerm.term -> unit) -> unit

  (* `rt_has_wakeup_hook ()` is `true` when an attributed-variable wakeup hook is registered. *)
  val rt_has_wakeup_hook : unit -> bool

  (* `rt_wakeup_set_sk sk` stages success continuation `sk` for `rt_wakeup_call`. *)
  val rt_wakeup_set_sk : ((unit -> unit) -> unit) -> unit

  (* `rt_wakeup_get_sk ()` retrieves the staged success continuation inside a wakeup hook. *)
  val rt_wakeup_get_sk : unit -> ((unit -> unit) -> unit)

  (* `rt_wakeup_set_fk fk` stages failure continuation `fk` for `rt_wakeup_call`. *)
  val rt_wakeup_set_fk : (unit -> unit) -> unit

  (* `rt_wakeup_get_fk ()` retrieves the staged failure continuation inside a wakeup hook. *)
  val rt_wakeup_get_fk : unit -> (unit -> unit)

  (* `rt_wakeup_call item` invokes the registered wakeup hook on `$wakeup(V, Mod, Attr, Val)`. *)
  val rt_wakeup_call : PlTerm.term -> unit
end
