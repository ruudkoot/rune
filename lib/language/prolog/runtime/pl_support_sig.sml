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
end
