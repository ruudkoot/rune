# signature PL_SUPPORT

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_SUPPORT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 105 of 105 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_support\_sig.sml](../../../../../lib/language/prolog/runtime/pl_support_sig.sml) |

## Synopsis

```sml
signature PL_SUPPORT
structure PlSupport : PL_SUPPORT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlSupport`](../str/PlSupport.md) | Flat global-state runtime support ABI for compiled Prolog bytecode units (pl\_support\_sig.sml). | [lib/language/prolog/runtime/pl\_support.sml](../../../../../lib/language/prolog/runtime/pl_support.sml) |

Flat global-state runtime support ABI for compiled Prolog bytecode units
(`bin/rprolog.support.layer`; docs/plans/language/prolog.md, D6 and M8).

Every exported function in this ABI takes a single non-tuple monomorphic
argument and returns a single non-tuple monomorphic result so Rune's
`Workers` pass never splits cross-unit call signatures across `-O0`, `-O1`,
and `-O2`. Multi-argument helpers pack operands into a `PlTerm.List (a, b)`
pair or a `PlTerm.term vector`.

## Contents

[ABI conventions ----

\- Status codes returned by \`rt\_unify\` / \`rt\_unify\_oc\`:
  \`0\` = failure, \`1\` = success, \`2\` = ISO occurs-check representation error.
\- Status codes returned by \`rt\_builtin\` / \`rt\_builtin\_vec\`:
  \`0\` = failure, \`1\` = success (optional result via \`rt\_last\_result\`),
  \`2\` = ISO throw (exception ball via \`rt\_last\_result\`).
\- Multi-argument calls pack pairs as \`PlTerm.List (a, b)\` and vectors as
  \`PlTerm.term vector\` with element \`0\` holding the builtin name
  (\`PlTerm.String\` or \`PlTerm.Atom\`).](#abi-conventions-------status-codes-returned-by-rtunify--rtunifyoc--0--failure-1--success-2--iso-occurs-check-representation-error--status-codes-returned-by-rtbuiltin--rtbuiltinvec--0--failure-1--success-optional-result-via-rtlastresult--2--iso-throw-exception-ball-via-rtlastresult--multi-argument-calls-pack-pairs-as-pltermlist-a-b-and-vectors-as--pltermterm-vector-with-element-0-holding-the-builtin-name--pltermstring-or-pltermatom) &middot;
[Lifecycle and symbol tables](#lifecycle-and-symbol-tables) &middot;
[Logic variables, dereferencing, and unification](#logic-variables-dereferencing-and-unification) &middot;
[Trail, choice-point generations, and solver checkpoints](#trail-choice-point-generations-and-solver-checkpoints) &middot;
[Delimited control (\`reset/3\` and \`shift/1\`)](#delimited-control-reset3-and-shift1) &middot;
[Exception catcher stack (\`catch/3\` and \`throw/1\`)](#exception-catcher-stack-catch3-and-throw1) &middot;
[Attributed variable wakeups](#attributed-variable-wakeups) &middot;
[Built-in dispatch, output, and process termination](#built-in-dispatch-output-and-process-termination) &middot;
[Non-destructive runtime configuration and functor lookup](#non-destructive-runtime-configuration-and-functor-lookup) &middot;
[Shared cross-unit runtime exceptions](#shared-cross-unit-runtime-exceptions) &middot;
[Shared cross-unit CPS control state](#shared-cross-unit-cps-control-state) &middot;
[Cross-unit meta-call predicate registry, built-ins, and wakeup hooks](#cross-unit-meta-call-predicate-registry-built-ins-and-wakeup-hooks)

## Interface

<pre>
signature PL_SUPPORT =
sig
  val <a href="#val-rt_init">rt_init</a> : unit -&gt; unit
  val <a href="#val-rt_init_swi">rt_init_swi</a> : unit -&gt; unit
  val <a href="#val-rt_set_atoms">rt_set_atoms</a> : string vector -&gt; unit
  val <a href="#val-rt_set_functors">rt_set_functors</a> : (int * int) vector -&gt; unit
  val <a href="#val-rt_intern_atom">rt_intern_atom</a> : string -&gt; int
  val <a href="#val-rt_atom_name">rt_atom_name</a> : int -&gt; string
  val <a href="#val-rt_intern_functor">rt_intern_functor</a> : PlTerm.term -&gt; int
  val <a href="#val-rt_fresh_var">rt_fresh_var</a> : unit -&gt; PlTerm.term
  val <a href="#val-rt_deref">rt_deref</a> : PlTerm.term -&gt; PlTerm.term
  val <a href="#val-rt_unify">rt_unify</a> : PlTerm.term -&gt; int
  val <a href="#val-rt_unify_oc">rt_unify_oc</a> : PlTerm.term -&gt; int
  val <a href="#val-rt_copy_term">rt_copy_term</a> : PlTerm.term -&gt; PlTerm.term
  val <a href="#val-rt_term_eq">rt_term_eq</a> : PlTerm.term -&gt; bool
  val <a href="#val-rt_term_compare">rt_term_compare</a> : PlTerm.term -&gt; int
  val <a href="#val-rt_trail_mark">rt_trail_mark</a> : unit -&gt; int
  val <a href="#val-rt_trail_undo">rt_trail_undo</a> : int -&gt; unit
  val <a href="#val-rt_cp_gen">rt_cp_gen</a> : unit -&gt; int
  val <a href="#val-rt_bump_cp_gen">rt_bump_cp_gen</a> : unit -&gt; int
  val <a href="#val-rt_set_cp_gen">rt_set_cp_gen</a> : int -&gt; unit
  val <a href="#val-rt_tidy_trail">rt_tidy_trail</a> : PlTerm.term -&gt; unit
  val <a href="#val-rt_solver_mark">rt_solver_mark</a> : unit -&gt; int
  val <a href="#val-rt_solver_restore">rt_solver_restore</a> : int -&gt; unit
  val <a href="#val-rt_prompt_push">rt_prompt_push</a> : PlTerm.term -&gt; int
  val <a href="#val-rt_prompt_pop">rt_prompt_pop</a> : unit -&gt; PlTerm.term
  val <a href="#val-rt_prompt_depth">rt_prompt_depth</a> : unit -&gt; int
  val <a href="#val-rt_trail_slice">rt_trail_slice</a> : int -&gt; int
  val <a href="#val-rt_trail_replay">rt_trail_replay</a> : int -&gt; unit
  val <a href="#val-rt_catch_push">rt_catch_push</a> : PlTerm.term -&gt; int
  val <a href="#val-rt_catch_pop">rt_catch_pop</a> : unit -&gt; unit
  val <a href="#val-rt_catch_throw">rt_catch_throw</a> : PlTerm.term -&gt; PlTerm.term
  val <a href="#val-rt_has_wakeups">rt_has_wakeups</a> : unit -&gt; bool
  val <a href="#val-rt_take_wakeups">rt_take_wakeups</a> : unit -&gt; PlTerm.term
  val <a href="#val-rt_clear_wakeups">rt_clear_wakeups</a> : unit -&gt; unit
  val <a href="#val-rt_builtin">rt_builtin</a> : PlTerm.term -&gt; int
  val <a href="#val-rt_builtin_vec">rt_builtin_vec</a> : PlTerm.term vector -&gt; int
  val <a href="#val-rt_last_result">rt_last_result</a> : unit -&gt; PlTerm.term
  val <a href="#val-rt_print_binding">rt_print_binding</a> : PlTerm.term -&gt; unit
  val <a href="#val-rt_write_string">rt_write_string</a> : string -&gt; unit
  val <a href="#val-rt_halt">rt_halt</a> : int -&gt; unit
  val <a href="#val-rt_env">rt_env</a> : unit -&gt; PlBuiltins.runtime_env
  val <a href="#val-rt_configure">rt_configure</a> : PlTerm.term -&gt; unit
  val <a href="#val-rt_mode_flags">rt_mode_flags</a> : unit -&gt; int
  val <a href="#val-rt_entry_module">rt_entry_module</a> : unit -&gt; string
  val <a href="#val-rt_unknown_is_fail">rt_unknown_is_fail</a> : unit -&gt; bool
  val <a href="#val-rt_functor_atom">rt_functor_atom</a> : int -&gt; int
  val <a href="#val-rt_functor_arity">rt_functor_arity</a> : int -&gt; int
  val <a href="#val-rt_raise_uncaught">rt_raise_uncaught</a> : PlTerm.term -&gt; unit
  val <a href="#val-rt_raise_direct_fail">rt_raise_direct_fail</a> : unit -&gt; unit
  val <a href="#val-rt_raise_direct_succeeded">rt_raise_direct_succeeded</a> : unit -&gt; unit
  val <a href="#val-rt_exn_kind">rt_exn_kind</a> : exn -&gt; int
  val <a href="#val-rt_uncaught_ball">rt_uncaught_ball</a> : exn -&gt; PlTerm.term
  val <a href="#val-rt_escape_cdd">rt_escape_cdd</a> : exn -&gt; int
  val <a href="#val-rt_escape_invoke">rt_escape_invoke</a> : exn -&gt; (PlTerm.term -&gt; unit)
  val <a href="#val-rt_escape_ball">rt_escape_ball</a> : exn -&gt; PlTerm.term
  val <a href="#val-rt_save_ctrl">rt_save_ctrl</a> : unit -&gt; (unit -&gt; unit)
  val <a href="#val-rt_direct_depth">rt_direct_depth</a> : unit -&gt; int
  val <a href="#val-rt_set_direct_depth">rt_set_direct_depth</a> : int -&gt; unit
  val <a href="#val-rt_alloc_cut">rt_alloc_cut</a> : (unit -&gt; unit) -&gt; int
  val <a href="#val-rt_set_cut_meta">rt_set_cut_meta</a> : PlTerm.term -&gt; unit
  val <a href="#val-rt_cut_count">rt_cut_count</a> : unit -&gt; int
  val <a href="#val-rt_cut_fk">rt_cut_fk</a> : int -&gt; (unit -&gt; unit)
  val <a href="#val-rt_cut_mark">rt_cut_mark</a> : int -&gt; int
  val <a href="#val-rt_cut_gen">rt_cut_gen</a> : int -&gt; int
  val <a href="#val-rt_catch_cps_push">rt_catch_cps_push</a> : (unit -&gt; unit) -&gt; int
  val <a href="#val-rt_catch_set_invoke">rt_catch_set_invoke</a> : (PlTerm.term -&gt; unit) -&gt; unit
  val <a href="#val-rt_catch_remove">rt_catch_remove</a> : int -&gt; unit
  val <a href="#val-rt_catch_save_and_remove">rt_catch_save_and_remove</a> : int -&gt; (unit -&gt; unit)
  val <a href="#val-rt_catch_hfk">rt_catch_hfk</a> : unit -&gt; (unit -&gt; unit)
  val <a href="#val-rt_catch_reanc">rt_catch_reanc</a> : unit -&gt; bool
  val <a href="#val-rt_throw">rt_throw</a> : PlTerm.term -&gt; unit
  val <a href="#val-rt_reset_begin">rt_reset_begin</a> : ((unit -&gt; unit) -&gt; unit) -&gt; int
  val <a href="#val-rt_reset_set_shift">rt_reset_set_shift</a> : (PlTerm.term -&gt; unit) -&gt; unit
  val <a href="#val-rt_reset_end">rt_reset_end</a> : int -&gt; ((unit -&gt; unit) -&gt; unit)
  val <a href="#val-rt_reset_restore_fn">rt_reset_restore_fn</a> : unit -&gt; (unit -&gt; unit)
  val <a href="#val-rt_reset_fail">rt_reset_fail</a> : int -&gt; unit
  val <a href="#val-rt_shift_begin">rt_shift_begin</a> : unit -&gt; bool
  val <a href="#val-rt_shift_commit">rt_shift_commit</a> : ((unit -&gt; unit) -&gt; unit) -&gt; int
  val <a href="#val-rt_shift_finish">rt_shift_finish</a> : (unit -&gt; unit) -&gt; (PlTerm.term -&gt; unit)
  val <a href="#val-rt_shift_cont">rt_shift_cont</a> : unit -&gt; PlTerm.term
  val <a href="#val-rt_shift_fk">rt_shift_fk</a> : unit -&gt; (unit -&gt; unit)
  val <a href="#val-rt_cont_valid">rt_cont_valid</a> : int -&gt; bool
  val <a href="#val-rt_cont_slice">rt_cont_slice</a> : int -&gt; int
  val <a href="#val-rt_cont_begin">rt_cont_begin</a> : PlTerm.term -&gt; unit
  val <a href="#val-rt_cont_restore_fn">rt_cont_restore_fn</a> : unit -&gt; (unit -&gt; unit)
  val <a href="#val-rt_cont_set_sk">rt_cont_set_sk</a> : ((unit -&gt; unit) -&gt; unit) -&gt; unit
  val <a href="#val-rt_cont_commit">rt_cont_commit</a> : (unit -&gt; unit) -&gt; ((unit -&gt; unit) -&gt; unit)
  val <a href="#val-rt_register_pred_meta">rt_register_pred_meta</a> : PlTerm.term -&gt; unit
  val <a href="#val-rt_register_pred_fn">rt_register_pred_fn</a> : (PlTerm.term -&gt; unit) -&gt; unit
  val <a href="#val-rt_register_alias">rt_register_alias</a> : PlTerm.term -&gt; unit
  val <a href="#val-rt_find_pred">rt_find_pred</a> : PlTerm.term -&gt; int
  val <a href="#val-rt_found_pred">rt_found_pred</a> : unit -&gt; (PlTerm.term -&gt; unit)
  val <a href="#val-rt_meta_set_sk">rt_meta_set_sk</a> : ((unit -&gt; unit) -&gt; unit) -&gt; unit
  val <a href="#val-rt_meta_get_sk">rt_meta_get_sk</a> : unit -&gt; ((unit -&gt; unit) -&gt; unit)
  val <a href="#val-rt_meta_set_fk">rt_meta_set_fk</a> : (unit -&gt; unit) -&gt; unit
  val <a href="#val-rt_meta_get_fk">rt_meta_get_fk</a> : unit -&gt; (unit -&gt; unit)
  val <a href="#val-rt_builtin_meta">rt_builtin_meta</a> : PlTerm.term -&gt; int
  val <a href="#val-rt_is_dynamic_pred">rt_is_dynamic_pred</a> : PlTerm.term -&gt; bool
  val <a href="#val-rt_find_call_dynamic">rt_find_call_dynamic</a> : unit -&gt; bool
  val <a href="#val-rt_set_wakeup_hook">rt_set_wakeup_hook</a> : (PlTerm.term -&gt; unit) -&gt; unit
  val <a href="#val-rt_has_wakeup_hook">rt_has_wakeup_hook</a> : unit -&gt; bool
  val <a href="#val-rt_wakeup_set_sk">rt_wakeup_set_sk</a> : ((unit -&gt; unit) -&gt; unit) -&gt; unit
  val <a href="#val-rt_wakeup_get_sk">rt_wakeup_get_sk</a> : unit -&gt; ((unit -&gt; unit) -&gt; unit)
  val <a href="#val-rt_wakeup_set_fk">rt_wakeup_set_fk</a> : (unit -&gt; unit) -&gt; unit
  val <a href="#val-rt_wakeup_get_fk">rt_wakeup_get_fk</a> : unit -&gt; (unit -&gt; unit)
  val <a href="#val-rt_wakeup_call">rt_wakeup_call</a> : PlTerm.term -&gt; unit
end
</pre>

## ABI conventions ----

\- Status codes returned by \`rt\_unify\` / \`rt\_unify\_oc\`:
  \`0\` = failure, \`1\` = success, \`2\` = ISO occurs-check representation error.
\- Status codes returned by \`rt\_builtin\` / \`rt\_builtin\_vec\`:
  \`0\` = failure, \`1\` = success (optional result via \`rt\_last\_result\`),
  \`2\` = ISO throw (exception ball via \`rt\_last\_result\`).
\- Multi-argument calls pack pairs as \`PlTerm.List (a, b)\` and vectors as
  \`PlTerm.term vector\` with element \`0\` holding the builtin name
  (\`PlTerm.String\` or \`PlTerm.Atom\`).

## Lifecycle and symbol tables

### <a name="val-rt_init"></a>`rt_init`

```sml
val rt_init : unit -> unit
```

`rt_init ()` resets the global runtime environment to strict ISO defaults.

### <a name="val-rt_init_swi"></a>`rt_init_swi`

```sml
val rt_init_swi : unit -> unit
```

`rt_init_swi ()` resets the global runtime environment with SWI extensions enabled.

### <a name="val-rt_set_atoms"></a>`rt_set_atoms`

```sml
val rt_set_atoms : string vector -> unit
```

`rt_set_atoms names` initializes the global atom table from `names` in id order.

### <a name="val-rt_set_functors"></a>`rt_set_functors`

```sml
val rt_set_functors : (int * int) vector -> unit
```

`rt_set_functors specs` initializes the global functor table from `(atomId, arity)` specs.

### <a name="val-rt_intern_atom"></a>`rt_intern_atom`

```sml
val rt_intern_atom : string -> int
```

`rt_intern_atom name` interns `name` in the global atom table and returns its id.

### <a name="val-rt_atom_name"></a>`rt_atom_name`

```sml
val rt_atom_name : int -> string
```

`rt_atom_name id` returns the string spelling of global atom `id`.

### <a name="val-rt_intern_functor"></a>`rt_intern_functor`

```sml
val rt_intern_functor : PlTerm.term -> int
```

`rt_intern_functor pair` interns `(atomId, arity)` passed as `PlTerm.List (Int atomId, Int arity)`.

## Logic variables, dereferencing, and unification

### <a name="val-rt_fresh_var"></a>`rt_fresh_var`

```sml
val rt_fresh_var : unit -> PlTerm.term
```

`rt_fresh_var ()` allocates a fresh unbound logic variable in the global state.

### <a name="val-rt_deref"></a>`rt_deref`

```sml
val rt_deref : PlTerm.term -> PlTerm.term
```

`rt_deref term` follows bound variable chains to the representative term.

### <a name="val-rt_unify"></a>`rt_unify`

```sml
val rt_unify : PlTerm.term -> int
```

`rt_unify pair` unifies `a` and `b` passed as `PlTerm.List (a, b)`, returning `0`, `1`, or `2`.

### <a name="val-rt_unify_oc"></a>`rt_unify_oc`

```sml
val rt_unify_oc : PlTerm.term -> int
```

`rt_unify_oc pair` unifies `a` and `b` passed as `PlTerm.List (a, b)` with strict occurs check.

### <a name="val-rt_copy_term"></a>`rt_copy_term`

```sml
val rt_copy_term : PlTerm.term -> PlTerm.term
```

`rt_copy_term term` returns a fresh variable-renamed copy of `term` preserving cycles.

### <a name="val-rt_term_eq"></a>`rt_term_eq`

```sml
val rt_term_eq : PlTerm.term -> bool
```

`rt_term_eq pair` tests cycle-safe structural identity `a == b` for `PlTerm.List (a, b)`.

### <a name="val-rt_term_compare"></a>`rt_term_compare`

```sml
val rt_term_compare : PlTerm.term -> int
```

`rt_term_compare pair` compares `PlTerm.List (a, b)` in ISO standard order (`~1`, `0`, or `1`).

## Trail, choice-point generations, and solver checkpoints

### <a name="val-rt_trail_mark"></a>`rt_trail_mark`

```sml
val rt_trail_mark : unit -> int
```

`rt_trail_mark ()` returns the current global Prolog trail watermark.

### <a name="val-rt_trail_undo"></a>`rt_trail_undo`

```sml
val rt_trail_undo : int -> unit
```

`rt_trail_undo mark` unwinds global Prolog variable bindings back to `mark`.

### <a name="val-rt_cp_gen"></a>`rt_cp_gen`

```sml
val rt_cp_gen : unit -> int
```

`rt_cp_gen ()` returns the current choice-point generation counter.

### <a name="val-rt_bump_cp_gen"></a>`rt_bump_cp_gen`

```sml
val rt_bump_cp_gen : unit -> int
```

`rt_bump_cp_gen ()` increments the choice-point generation counter and returns the new value.

### <a name="val-rt_set_cp_gen"></a>`rt_set_cp_gen`

```sml
val rt_set_cp_gen : int -> unit
```

`rt_set_cp_gen gen` adjusts choice-point tracking after a cut or failure.

### <a name="val-rt_tidy_trail"></a>`rt_tidy_trail`

```sml
val rt_tidy_trail : PlTerm.term -> unit
```

`rt_tidy_trail pair` compacts obsolete trail entries for `PlTerm.List (Int mark, Int cutGen)`.

### <a name="val-rt_solver_mark"></a>`rt_solver_mark`

```sml
val rt_solver_mark : unit -> int
```

`rt_solver_mark ()` captures a synchronized checkpoint across all CLP solvers, CHR, and dict trail.

### <a name="val-rt_solver_restore"></a>`rt_solver_restore`

```sml
val rt_solver_restore : int -> unit
```

`rt_solver_restore mark` restores all CLP solvers, CHR, and dict trail to checkpoint `mark`.

## Delimited control (\`reset/3\` and \`shift/1\`)

### <a name="val-rt_prompt_push"></a>`rt_prompt_push`

```sml
val rt_prompt_push : PlTerm.term -> int
```

`rt_prompt_push payload` pushes a delimited prompt frame and increments prompt depth.

### <a name="val-rt_prompt_pop"></a>`rt_prompt_pop`

```sml
val rt_prompt_pop : unit -> PlTerm.term
```

`rt_prompt_pop ()` pops the innermost prompt frame and returns its payload or `Atom 0`.

### <a name="val-rt_prompt_depth"></a>`rt_prompt_depth`

```sml
val rt_prompt_depth : unit -> int
```

`rt_prompt_depth ()` returns the current nesting depth of active `reset` prompts.

### <a name="val-rt_trail_slice"></a>`rt_trail_slice`

```sml
val rt_trail_slice : int -> int
```

`rt_trail_slice mark` captures a forward trail slice from `mark` and returns its handle id.

### <a name="val-rt_trail_replay"></a>`rt_trail_replay`

```sml
val rt_trail_replay : int -> unit
```

`rt_trail_replay h` replays the forward trail slice stored under handle `h`.

## Exception catcher stack (\`catch/3\` and \`throw/1\`)

### <a name="val-rt_catch_push"></a>`rt_catch_push`

```sml
val rt_catch_push : PlTerm.term -> int
```

`rt_catch_push payload` pushes an exception catcher capturing current trail and solver marks.

### <a name="val-rt_catch_pop"></a>`rt_catch_pop`

```sml
val rt_catch_pop : unit -> unit
```

`rt_catch_pop ()` discards the innermost active exception catcher.

### <a name="val-rt_catch_throw"></a>`rt_catch_throw`

```sml
val rt_catch_throw : PlTerm.term -> PlTerm.term
```

`rt_catch_throw ball` unwinds to the innermost catcher and returns `PlTerm.List (payload, ballCopy)`.

Returns `PlTerm.Atom 0` if no catcher is active.

## Attributed variable wakeups

### <a name="val-rt_has_wakeups"></a>`rt_has_wakeups`

```sml
val rt_has_wakeups : unit -> bool
```

`rt_has_wakeups ()` is `true` when at least one attributed-variable wakeup is pending.

### <a name="val-rt_take_wakeups"></a>`rt_take_wakeups`

```sml
val rt_take_wakeups : unit -> PlTerm.term
```

`rt_take_wakeups ()` drains pending wakeups as a Prolog list of `'$wakeup'(Var, Mod, Attr, Val)`.

### <a name="val-rt_clear_wakeups"></a>`rt_clear_wakeups`

```sml
val rt_clear_wakeups : unit -> unit
```

`rt_clear_wakeups ()` discards all pending attributed-variable wakeups.

## Built-in dispatch, output, and process termination

### <a name="val-rt_builtin"></a>`rt_builtin`

```sml
val rt_builtin : PlTerm.term -> int
```

`rt_builtin req` invokes a built-in from `PlTerm.List (nameTerm, argsList)`, returning `0`, `1`, or `2`.

### <a name="val-rt_builtin_vec"></a>`rt_builtin_vec`

```sml
val rt_builtin_vec : PlTerm.term vector -> int
```

`rt_builtin_vec args` invokes a built-in where element `0` is the name and `1..n` are arguments.

### <a name="val-rt_last_result"></a>`rt_last_result`

```sml
val rt_last_result : unit -> PlTerm.term
```

`rt_last_result ()` returns the result term or exception ball from the last built-in call.

### <a name="val-rt_print_binding"></a>`rt_print_binding`

```sml
val rt_print_binding : PlTerm.term -> unit
```

`rt_print_binding pair` writes `VarName = <formatted term>` for `PlTerm.List (String name, term)`.

### <a name="val-rt_write_string"></a>`rt_write_string`

```sml
val rt_write_string : string -> unit
```

`rt_write_string s` writes raw UTF-8 text `s` to the current output stream.

### <a name="val-rt_halt"></a>`rt_halt`

```sml
val rt_halt : int -> unit
```

`rt_halt code` flushes streams and terminates execution with exit status `code`.

### <a name="val-rt_env"></a>`rt_env`

```sml
val rt_env : unit -> PlBuiltins.runtime_env
```

`rt_env ()` returns the active global [`PlBuiltins.runtime_env`](../sig/PL_BUILTINS.md#type-runtime_env) for SML host code and tests.

## Non-destructive runtime configuration and functor lookup

### <a name="val-rt_configure"></a>`rt_configure`

```sml
val rt_configure : PlTerm.term -> unit
```

`rt_configure spec` applies runtime mode flags and extensions without resetting tables.

### <a name="val-rt_mode_flags"></a>`rt_mode_flags`

```sml
val rt_mode_flags : unit -> int
```

`rt_mode_flags ()` returns bitmask `1=swi`, `2=quintus`, `4=unknown_fail`, `8=delimited`.

### <a name="val-rt_entry_module"></a>`rt_entry_module`

```sml
val rt_entry_module : unit -> string
```

`rt_entry_module ()` returns the configured default entry module name.

### <a name="val-rt_unknown_is_fail"></a>`rt_unknown_is_fail`

```sml
val rt_unknown_is_fail : unit -> bool
```

`rt_unknown_is_fail ()` is `true` when unknown-predicate flag is `fail` or `warning`.

### <a name="val-rt_functor_atom"></a>`rt_functor_atom`

```sml
val rt_functor_atom : int -> int
```

`rt_functor_atom fid` returns the atom id of global functor `fid`.

### <a name="val-rt_functor_arity"></a>`rt_functor_arity`

```sml
val rt_functor_arity : int -> int
```

`rt_functor_arity fid` returns the arity of global functor `fid`.

## Shared cross-unit runtime exceptions

### <a name="val-rt_raise_uncaught"></a>`rt_raise_uncaught`

```sml
val rt_raise_uncaught : PlTerm.term -> unit
```

`rt_raise_uncaught ball` raises the shared uncaught Prolog exception with `ball`.

### <a name="val-rt_raise_direct_fail"></a>`rt_raise_direct_fail`

```sml
val rt_raise_direct_fail : unit -> unit
```

`rt_raise_direct_fail ()` raises the shared direct-call failure escape exception.

### <a name="val-rt_raise_direct_succeeded"></a>`rt_raise_direct_succeeded`

```sml
val rt_raise_direct_succeeded : unit -> unit
```

`rt_raise_direct_succeeded ()` raises the shared direct-call early-success exception.

### <a name="val-rt_exn_kind"></a>`rt_exn_kind`

```sml
val rt_exn_kind : exn -> int
```

`rt_exn_kind ex` classifies `ex`: `1=uncaught`, `2=fail`, `3=succeeded`, `4=escape`, `0=other`.

### <a name="val-rt_uncaught_ball"></a>`rt_uncaught_ball`

```sml
val rt_uncaught_ball : exn -> PlTerm.term
```

`rt_uncaught_ball ex` extracts the Prolog ball term from an uncaught exception.

### <a name="val-rt_escape_cdd"></a>`rt_escape_cdd`

```sml
val rt_escape_cdd : exn -> int
```

`rt_escape_cdd ex` returns the catcher direct-call depth recorded in escape `ex`.

### <a name="val-rt_escape_invoke"></a>`rt_escape_invoke`

```sml
val rt_escape_invoke : exn -> (PlTerm.term -> unit)
```

`rt_escape_invoke ex` returns the handler continuation saved inside escape `ex`.

### <a name="val-rt_escape_ball"></a>`rt_escape_ball`

```sml
val rt_escape_ball : exn -> PlTerm.term
```

`rt_escape_ball ex` extracts the copied Prolog exception ball from escape `ex`.

## Shared cross-unit CPS control state

### <a name="val-rt_save_ctrl"></a>`rt_save_ctrl`

```sml
val rt_save_ctrl : unit -> (unit -> unit)
```

`rt_save_ctrl ()` snapshots active prompt, delim, and catcher stacks as a restore closure.

### <a name="val-rt_direct_depth"></a>`rt_direct_depth`

```sml
val rt_direct_depth : unit -> int
```

`rt_direct_depth ()` returns the active nesting depth of direct-style calls.

### <a name="val-rt_set_direct_depth"></a>`rt_set_direct_depth`

```sml
val rt_set_direct_depth : int -> unit
```

`rt_set_direct_depth d` sets the active direct-call nesting depth to `d`.

### <a name="val-rt_alloc_cut"></a>`rt_alloc_cut`

```sml
val rt_alloc_cut : (unit -> unit) -> int
```

`rt_alloc_cut fk` allocates a cut barrier id storing failure continuation `fk`.

### <a name="val-rt_set_cut_meta"></a>`rt_set_cut_meta`

```sml
val rt_set_cut_meta : PlTerm.term -> unit
```

`rt_set_cut_meta spec` sets `trailMark` and `cpGen` for `List (cid, List (mark, gen))`.

### <a name="val-rt_cut_count"></a>`rt_cut_count`

```sml
val rt_cut_count : unit -> int
```

`rt_cut_count ()` returns the number of allocated cut barrier ids.

### <a name="val-rt_cut_fk"></a>`rt_cut_fk`

```sml
val rt_cut_fk : int -> (unit -> unit)
```

`rt_cut_fk cid` returns the saved failure continuation for cut id `cid`.

### <a name="val-rt_cut_mark"></a>`rt_cut_mark`

```sml
val rt_cut_mark : int -> int
```

`rt_cut_mark cid` returns the saved trail mark for cut id `cid`.

### <a name="val-rt_cut_gen"></a>`rt_cut_gen`

```sml
val rt_cut_gen : int -> int
```

`rt_cut_gen cid` returns the saved choicepoint generation for cut id `cid`.

### <a name="val-rt_catch_cps_push"></a>`rt_catch_cps_push`

```sml
val rt_catch_cps_push : (unit -> unit) -> int
```

`rt_catch_cps_push fk` pushes a CPS catcher with failure continuation `fk`, returning its id.

### <a name="val-rt_catch_set_invoke"></a>`rt_catch_set_invoke`

```sml
val rt_catch_set_invoke : (PlTerm.term -> unit) -> unit
```

`rt_catch_set_invoke handler` binds the ball handler function on the active CPS catcher.

### <a name="val-rt_catch_remove"></a>`rt_catch_remove`

```sml
val rt_catch_remove : int -> unit
```

`rt_catch_remove cid` removes CPS catcher `cid` from the active catcher stack.

### <a name="val-rt_catch_save_and_remove"></a>`rt_catch_save_and_remove`

```sml
val rt_catch_save_and_remove : int -> (unit -> unit)
```

`rt_catch_save_and_remove cid` removes catcher `cid` and returns a restore closure.

### <a name="val-rt_catch_hfk"></a>`rt_catch_hfk`

```sml
val rt_catch_hfk : unit -> (unit -> unit)
```

`rt_catch_hfk ()` returns the failure continuation for the currently invoked catcher.

### <a name="val-rt_catch_reanc"></a>`rt_catch_reanc`

```sml
val rt_catch_reanc : unit -> bool
```

`rt_catch_reanc ()` reports whether the currently invoked catcher was reanchored by `shift`.

### <a name="val-rt_throw"></a>`rt_throw`

```sml
val rt_throw : PlTerm.term -> unit
```

`rt_throw ball` unwinds state to the innermost catcher or raises a shared uncaught error.

### <a name="val-rt_reset_begin"></a>`rt_reset_begin`

```sml
val rt_reset_begin : ((unit -> unit) -> unit) -> int
```

`rt_reset_begin onNormal` pushes a delimited prompt and returns its prompt id.

### <a name="val-rt_reset_set_shift"></a>`rt_reset_set_shift`

```sml
val rt_reset_set_shift : (PlTerm.term -> unit) -> unit
```

`rt_reset_set_shift onShift` binds the shift handler function on the active prompt.

### <a name="val-rt_reset_end"></a>`rt_reset_end`

```sml
val rt_reset_end : int -> ((unit -> unit) -> unit)
```

`rt_reset_end pid` pops prompt `pid` normally and returns its outer continuation.

### <a name="val-rt_reset_restore_fn"></a>`rt_reset_restore_fn`

```sml
val rt_reset_restore_fn : unit -> (unit -> unit)
```

`rt_reset_restore_fn ()` returns the stack-restore closure captured by [`rt_reset_end`](#val-rt_reset_end).

### <a name="val-rt_reset_fail"></a>`rt_reset_fail`

```sml
val rt_reset_fail : int -> unit
```

`rt_reset_fail pid` drops prompt `pid` and its delim marker upon failure.

### <a name="val-rt_shift_begin"></a>`rt_shift_begin`

```sml
val rt_shift_begin : unit -> bool
```

`rt_shift_begin ()` captures the active prompt up to `shift`, returning `false` if none.

### <a name="val-rt_shift_commit"></a>`rt_shift_commit`

```sml
val rt_shift_commit : ((unit -> unit) -> unit) -> int
```

`rt_shift_commit runCont` stores continuation `runCont` and returns its blob id.

### <a name="val-rt_shift_finish"></a>`rt_shift_finish`

```sml
val rt_shift_finish : (unit -> unit) -> (PlTerm.term -> unit)
```

`rt_shift_finish fk` unwinds stacks past the prompt and returns its `onShift` handler.

### <a name="val-rt_shift_cont"></a>`rt_shift_cont`

```sml
val rt_shift_cont : unit -> PlTerm.term
```

`rt_shift_cont ()` returns the continuation blob allocated by [`rt_shift_commit`](#val-rt_shift_commit).

### <a name="val-rt_shift_fk"></a>`rt_shift_fk`

```sml
val rt_shift_fk : unit -> (unit -> unit)
```

`rt_shift_fk ()` returns the backtracking failure continuation saved at `shift`.

### <a name="val-rt_cont_valid"></a>`rt_cont_valid`

```sml
val rt_cont_valid : int -> bool
```

`rt_cont_valid cid` is `true` if `cid` names a valid captured delimited continuation.

### <a name="val-rt_cont_slice"></a>`rt_cont_slice`

```sml
val rt_cont_slice : int -> int
```

`rt_cont_slice cid` returns the trail slice handle id stored in continuation `cid`.

### <a name="val-rt_cont_begin"></a>`rt_cont_begin`

```sml
val rt_cont_begin : PlTerm.term -> unit
```

`rt_cont_begin spec` saves current stacks and unwind hook for `List (cid, List (mark, smark))`.

### <a name="val-rt_cont_restore_fn"></a>`rt_cont_restore_fn`

```sml
val rt_cont_restore_fn : unit -> (unit -> unit)
```

`rt_cont_restore_fn ()` returns the unwind closure prepared by [`rt_cont_begin`](#val-rt_cont_begin).

### <a name="val-rt_cont_set_sk"></a>`rt_cont_set_sk`

```sml
val rt_cont_set_sk : ((unit -> unit) -> unit) -> unit
```

`rt_cont_set_sk sk` stages the outer resumption continuation before [`rt_cont_commit`](#val-rt_cont_commit).

### <a name="val-rt_cont_commit"></a>`rt_cont_commit`

```sml
val rt_cont_commit : (unit -> unit) -> ((unit -> unit) -> unit)
```

`rt_cont_commit resumeFk` installs saved delims/reanchored catchers and returns `runCont`.

## Cross-unit meta-call predicate registry, built-ins, and wakeup hooks

### <a name="val-rt_register_pred_meta"></a>`rt_register_pred_meta`

```sml
val rt_register_pred_meta : PlTerm.term -> unit
```

`rt_register_pred_meta spec` prepares registration for `List (mod, List (name, List (arity, flags)))`.

### <a name="val-rt_register_pred_fn"></a>`rt_register_pred_fn`

```sml
val rt_register_pred_fn : (PlTerm.term -> unit) -> unit
```

`rt_register_pred_fn f` registers CPS wrapper `f` for the predicate named by [`rt_register_pred_meta`](#val-rt_register_pred_meta).

### <a name="val-rt_register_alias"></a>`rt_register_alias`

```sml
val rt_register_alias : PlTerm.term -> unit
```

`rt_register_alias spec` registers an imported alias `List (aMod, aName, arity, tMod, tName, exp)`.

### <a name="val-rt_find_pred"></a>`rt_find_pred`

```sml
val rt_find_pred : PlTerm.term -> int
```

`rt_find_pred req` resolves `List (modAtom, List (goal, expOnly))`: `0=none`, `1=ok`, `2=private`.

### <a name="val-rt_found_pred"></a>`rt_found_pred`

```sml
val rt_found_pred : unit -> (PlTerm.term -> unit)
```

`rt_found_pred ()` returns the CPS wrapper closure resolved by [`rt_find_pred`](#val-rt_find_pred).

### <a name="val-rt_meta_set_sk"></a>`rt_meta_set_sk`

```sml
val rt_meta_set_sk : ((unit -> unit) -> unit) -> unit
```

`rt_meta_set_sk sk` stages success continuation `sk` for the resolved meta-call wrapper.

### <a name="val-rt_meta_get_sk"></a>`rt_meta_get_sk`

```sml
val rt_meta_get_sk : unit -> ((unit -> unit) -> unit)
```

`rt_meta_get_sk ()` retrieves the staged success continuation inside a meta-call wrapper.

### <a name="val-rt_meta_set_fk"></a>`rt_meta_set_fk`

```sml
val rt_meta_set_fk : (unit -> unit) -> unit
```

`rt_meta_set_fk fk` stages failure continuation `fk` for the resolved meta-call wrapper.

### <a name="val-rt_meta_get_fk"></a>`rt_meta_get_fk`

```sml
val rt_meta_get_fk : unit -> (unit -> unit)
```

`rt_meta_get_fk ()` retrieves the staged failure continuation inside a meta-call wrapper.

### <a name="val-rt_builtin_meta"></a>`rt_builtin_meta`

```sml
val rt_builtin_meta : PlTerm.term -> int
```

`rt_builtin_meta goal` dispatches a meta-called built-in: `0=none`, `1=ok`, `2=throw`, `3=fail`.

### <a name="val-rt_is_dynamic_pred"></a>`rt_is_dynamic_pred`

```sml
val rt_is_dynamic_pred : PlTerm.term -> bool
```

`rt_is_dynamic_pred req` is `true` if `List (modAtom, goal)` names a dynamic predicate.

### <a name="val-rt_find_call_dynamic"></a>`rt_find_call_dynamic`

```sml
val rt_find_call_dynamic : unit -> bool
```

`rt_find_call_dynamic ()` stages `user:'$call_dynamic'/2` if registered and returns `true`.

### <a name="val-rt_set_wakeup_hook"></a>`rt_set_wakeup_hook`

```sml
val rt_set_wakeup_hook : (PlTerm.term -> unit) -> unit
```

`rt_set_wakeup_hook f` installs the cross-unit attributed-variable wakeup hook wrapper `f`.

### <a name="val-rt_has_wakeup_hook"></a>`rt_has_wakeup_hook`

```sml
val rt_has_wakeup_hook : unit -> bool
```

`rt_has_wakeup_hook ()` is `true` when an attributed-variable wakeup hook is registered.

### <a name="val-rt_wakeup_set_sk"></a>`rt_wakeup_set_sk`

```sml
val rt_wakeup_set_sk : ((unit -> unit) -> unit) -> unit
```

`rt_wakeup_set_sk sk` stages success continuation `sk` for [`rt_wakeup_call`](#val-rt_wakeup_call).

### <a name="val-rt_wakeup_get_sk"></a>`rt_wakeup_get_sk`

```sml
val rt_wakeup_get_sk : unit -> ((unit -> unit) -> unit)
```

`rt_wakeup_get_sk ()` retrieves the staged success continuation inside a wakeup hook.

### <a name="val-rt_wakeup_set_fk"></a>`rt_wakeup_set_fk`

```sml
val rt_wakeup_set_fk : (unit -> unit) -> unit
```

`rt_wakeup_set_fk fk` stages failure continuation `fk` for [`rt_wakeup_call`](#val-rt_wakeup_call).

### <a name="val-rt_wakeup_get_fk"></a>`rt_wakeup_get_fk`

```sml
val rt_wakeup_get_fk : unit -> (unit -> unit)
```

`rt_wakeup_get_fk ()` retrieves the staged failure continuation inside a wakeup hook.

### <a name="val-rt_wakeup_call"></a>`rt_wakeup_call`

```sml
val rt_wakeup_call : PlTerm.term -> unit
```

`rt_wakeup_call item` invokes the registered wakeup hook on `$wakeup(V, Mod, Attr, Val)`.

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_support\_sig.sml; do not edit.</sub>
