# signature PL_SUPPORT

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_SUPPORT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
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
[Built-in dispatch, output, and process termination](#built-in-dispatch-output-and-process-termination)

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

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_support\_sig.sml; do not edit.</sub>
