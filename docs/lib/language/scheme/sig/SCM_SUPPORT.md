# signature SCM_SUPPORT

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_SUPPORT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 67 of 67 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_support\_sig.sml](../../../../../lib/language/scheme/runtime/scm_support_sig.sml) |

## Synopsis

```sml
signature SCM_SUPPORT
structure ScmSupport :> SCM_SUPPORT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmSupport`](../str/ScmSupport.md) |  | [lib/language/scheme/runtime/scm\_support.sml](../../../../../lib/language/scheme/runtime/scm_support.sml) |

Flat monomorphic runtime support ABI for compiled `rscheme` bytecode
units (`bin/rscheme.support.layer`; docs/plans/language/scheme.md, D7,
D19-D22, M7, M10).

Every `rt_*` function in this ABI takes a single non-tuple monomorphic
argument and returns a single non-tuple monomorphic result so Rune's
`Workers` pass never alters cross-unit call arities between `-O0`, `-O1`,
and `-O2`.

Mutable eval/load dispatch hooks ([`evalCpsHook`](#val-evalcpshook), [`loadCpsHook`](#val-loadcpshook), [`envHook`](#val-envhook),
[`interactionEnvHook`](#val-interactionenvhook)) are initialized to error stubs and bound at startup
by `ScmEvalBridge` (`M10`) when `bin/rscheme.eval.layer` is linked.

## Contents

[Mutable eval/load dispatch hooks (\`M10\`)](#mutable-evalload-dispatch-hooks-m10) &middot;
[Lifecycle &amp; error-flag bailout (\`D19\`)](#lifecycle--error-flag-bailout-d19) &middot;
[Multiple-value side-buffer](#multiple-value-side-buffer) &middot;
[Value &amp; literal construction helpers](#value--literal-construction-helpers) &middot;
[Numeric slow-path &amp; conversion ABI](#numeric-slow-path--conversion-abi) &middot;
[CPS control, continuations, exceptions, parameters &amp; promises](#cps-control-continuations-exceptions-parameters--promises) &middot;
[General primitive dispatch, I/O &amp; process exit](#general-primitive-dispatch-io--process-exit) &middot;
[Eval / load bridge entrypoints (\`M10\`)](#eval--load-bridge-entrypoints-m10)

## Interface

<pre>
signature SCM_SUPPORT =
sig
  type <a href="#type-eval_cps_hook">eval_cps_hook</a> = ScmVal.scm_val vector -&gt; unit
  type <a href="#type-load_cps_hook">load_cps_hook</a> = ScmVal.scm_val vector -&gt; unit
  type <a href="#type-env_hook">env_hook</a> = ScmVal.scm_val vector -&gt; ScmVal.scm_val
  type <a href="#type-interaction_env_hook">interaction_env_hook</a> = unit -&gt; ScmVal.scm_val
  val <a href="#val-evalcpshook">evalCpsHook</a> : eval_cps_hook ref
  val <a href="#val-loadcpshook">loadCpsHook</a> : load_cps_hook ref
  val <a href="#val-envhook">envHook</a> : env_hook ref
  val <a href="#val-interactionenvhook">interactionEnvHook</a> : interaction_env_hook ref
  val <a href="#val-rt_init">rt_init</a> : unit -&gt; unit
  val <a href="#val-rt_err_flag">rt_err_flag</a> : unit -&gt; bool
  val <a href="#val-rt_err_flag_ref">rt_err_flag_ref</a> : unit -&gt; bool ref
  val <a href="#val-rt_err_val">rt_err_val</a> : unit -&gt; ScmVal.scm_val
  val <a href="#val-rt_set_err">rt_set_err</a> : ScmVal.scm_val -&gt; unit
  val <a href="#val-rt_clear_err">rt_clear_err</a> : unit -&gt; unit
  val <a href="#val-rt_raise_err">rt_raise_err</a> : string -&gt; unit
  val <a href="#val-rt_mv_count_ref">rt_mv_count_ref</a> : unit -&gt; int ref
  val <a href="#val-rt_mv_buf">rt_mv_buf</a> : unit -&gt; ScmVal.scm_val array
  val <a href="#val-rt_values_vec">rt_values_vec</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_mv_save">rt_mv_save</a> : ScmVal.scm_val -&gt; ScmVal.scm_val
  val <a href="#val-rt_mv_restore">rt_mv_restore</a> : ScmVal.scm_val -&gt; ScmVal.scm_val
  val <a href="#val-rt_intern_sym">rt_intern_sym</a> : string -&gt; ScmVal.scm_val
  val <a href="#val-rt_sym_name">rt_sym_name</a> : ScmVal.scm_val -&gt; string
  val <a href="#val-rt_sym_id">rt_sym_id</a> : ScmVal.scm_val -&gt; int
  val <a href="#val-rt_make_str">rt_make_str</a> : string -&gt; ScmVal.scm_val
  val <a href="#val-rt_make_imm_str">rt_make_imm_str</a> : string -&gt; ScmVal.scm_val
  val <a href="#val-rt_str_to_utf8">rt_str_to_utf8</a> : ScmVal.scm_val -&gt; string
  val <a href="#val-rt_make_bytevec">rt_make_bytevec</a> : Word8Vector.vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_make_big">rt_make_big</a> : string -&gt; ScmVal.scm_val
  val <a href="#val-rt_make_rat">rt_make_rat</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_make_comp">rt_make_comp</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_eqv">rt_eqv</a> : ScmVal.scm_val vector -&gt; bool
  val <a href="#val-rt_equal">rt_equal</a> : ScmVal.scm_val vector -&gt; bool
  val <a href="#val-rt_lazy_obj_id">rt_lazy_obj_id</a> : ScmVal.scm_val -&gt; int
  val <a href="#val-rt_num_add">rt_num_add</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_num_sub">rt_num_sub</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_num_mul">rt_num_mul</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_num_div">rt_num_div</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_num_eq">rt_num_eq</a> : ScmVal.scm_val vector -&gt; bool
  val <a href="#val-rt_num_lt">rt_num_lt</a> : ScmVal.scm_val vector -&gt; bool
  val <a href="#val-rt_num_gt">rt_num_gt</a> : ScmVal.scm_val vector -&gt; bool
  val <a href="#val-rt_num_le">rt_num_le</a> : ScmVal.scm_val vector -&gt; bool
  val <a href="#val-rt_num_ge">rt_num_ge</a> : ScmVal.scm_val vector -&gt; bool
  val <a href="#val-rt_num_to_string">rt_num_to_string</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_string_to_num">rt_string_to_num</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_reify_cont">rt_reify_cont</a> : (ScmVal.scm_val -&gt; unit) -&gt; ScmVal.scm_val
  val <a href="#val-rt_invoke_cont">rt_invoke_cont</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_dynamic_wind">rt_dynamic_wind</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_with_exn_handler">rt_with_exn_handler</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_raise">rt_raise</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_raise_continuable">rt_raise_continuable</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_apply_cps">rt_apply_cps</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_force_cps">rt_force_cps</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_param_make">rt_param_make</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_param_ref">rt_param_ref</a> : ScmVal.scm_val -&gt; ScmVal.scm_val
  val <a href="#val-rt_param_set">rt_param_set</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_parameterize">rt_parameterize</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_prim_call">rt_prim_call</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_prim_cps">rt_prim_cps</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_write_val">rt_write_val</a> : ScmVal.scm_val -&gt; unit
  val <a href="#val-rt_display_val">rt_display_val</a> : ScmVal.scm_val -&gt; unit
  val <a href="#val-rt_format_val">rt_format_val</a> : ScmVal.scm_val -&gt; string
  val <a href="#val-rt_flush_ports">rt_flush_ports</a> : unit -&gt; unit
  val <a href="#val-rt_exit">rt_exit</a> : ScmVal.scm_val -&gt; unit
  val <a href="#val-rt_eval_cps">rt_eval_cps</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_load_cps">rt_load_cps</a> : ScmVal.scm_val vector -&gt; unit
  val <a href="#val-rt_environment">rt_environment</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-rt_interaction_environment">rt_interaction_environment</a> : unit -&gt; ScmVal.scm_val
end
</pre>

## Mutable eval/load dispatch hooks (\`M10\`)

### <a name="type-eval_cps_hook"></a>`eval_cps_hook`

```sml
type eval_cps_hook = ScmVal.scm_val vector -> unit
```

Callback type for runtime `eval` CPS dispatch.

### <a name="type-load_cps_hook"></a>`load_cps_hook`

```sml
type load_cps_hook = ScmVal.scm_val vector -> unit
```

Callback type for runtime `load` CPS dispatch.

### <a name="type-env_hook"></a>`env_hook`

```sml
type env_hook = ScmVal.scm_val vector -> ScmVal.scm_val
```

Callback type for runtime `environment` specifier lookup.

### <a name="type-interaction_env_hook"></a>`interaction_env_hook`

```sml
type interaction_env_hook = unit -> ScmVal.scm_val
```

Callback type for runtime `interaction-environment` lookup.

### <a name="val-evalcpshook"></a>`evalCpsHook`

```sml
val evalCpsHook : eval_cps_hook ref
```

Hook cell for CPS `eval` (`!evalCpsHook vec`) once the eval layer is linked.

### <a name="val-loadcpshook"></a>`loadCpsHook`

```sml
val loadCpsHook : load_cps_hook ref
```

Hook cell for CPS `load` (`!loadCpsHook vec`) once the eval layer is linked.

### <a name="val-envhook"></a>`envHook`

```sml
val envHook : env_hook ref
```

Hook cell for `environment` (`!envHook vec`) once the eval layer is linked.

### <a name="val-interactionenvhook"></a>`interactionEnvHook`

```sml
val interactionEnvHook : interaction_env_hook ref
```

Hook cell for `interaction-environment` (`!interactionEnvHook ()`).

## Lifecycle &amp; error-flag bailout (\`D19\`)

### <a name="val-rt_init"></a>`rt_init`

```sml
val rt_init : unit -> unit
```

`rt_init ()` resets control state and standard ports at program startup.

### <a name="val-rt_err_flag"></a>`rt_err_flag`

```sml
val rt_err_flag : unit -> bool
```

`rt_err_flag ()` reads the direct-style error bailout flag.

### <a name="val-rt_err_flag_ref"></a>`rt_err_flag_ref`

```sml
val rt_err_flag_ref : unit -> bool ref
```

`rt_err_flag_ref ()` is the flag's cell, which a unit fetches once and
then reads directly (mid-proposals M7).

### <a name="val-rt_err_val"></a>`rt_err_val`

```sml
val rt_err_val : unit -> ScmVal.scm_val
```

`rt_err_val ()` reads the pending Scheme error condition object.

### <a name="val-rt_set_err"></a>`rt_set_err`

```sml
val rt_set_err : ScmVal.scm_val -> unit
```

`rt_set_err v` sets the pending error object `v` and marks `errFlag`.

### <a name="val-rt_clear_err"></a>`rt_clear_err`

```sml
val rt_clear_err : unit -> unit
```

`rt_clear_err ()` clears the direct-style error bailout flag and payload.

### <a name="val-rt_raise_err"></a>`rt_raise_err`

```sml
val rt_raise_err : string -> unit
```

`rt_raise_err msg` sets a generic runtime error condition from `msg`.

## Multiple-value side-buffer

### <a name="val-rt_mv_count_ref"></a>`rt_mv_count_ref`

```sml
val rt_mv_count_ref : unit -> int ref
```

`rt_mv_count_ref ()` returns the mutable `mvCount` reference cell.

### <a name="val-rt_mv_buf"></a>`rt_mv_buf`

```sml
val rt_mv_buf : unit -> ScmVal.scm_val array
```

`rt_mv_buf ()` returns the global `mvBuf` array.

### <a name="val-rt_values_vec"></a>`rt_values_vec`

```sml
val rt_values_vec : ScmVal.scm_val vector -> ScmVal.scm_val
```

`rt_values_vec vec` stores `vec` into `(mvCount, mvBuf)` and returns primary.

### <a name="val-rt_mv_save"></a>`rt_mv_save`

```sml
val rt_mv_save : ScmVal.scm_val -> ScmVal.scm_val
```

`rt_mv_save primary` snapshots active return values into an opaque carrier.

### <a name="val-rt_mv_restore"></a>`rt_mv_restore`

```sml
val rt_mv_restore : ScmVal.scm_val -> ScmVal.scm_val
```

`rt_mv_restore carrier` restores return values from `carrier` and returns primary.

## Value &amp; literal construction helpers

### <a name="val-rt_intern_sym"></a>`rt_intern_sym`

```sml
val rt_intern_sym : string -> ScmVal.scm_val
```

`rt_intern_sym s` interns symbol name `s` and returns its canonical `Sym`.

### <a name="val-rt_sym_name"></a>`rt_sym_name`

```sml
val rt_sym_name : ScmVal.scm_val -> string
```

`rt_sym_name v` returns the string name of symbol `v`.

### <a name="val-rt_sym_id"></a>`rt_sym_id`

```sml
val rt_sym_id : ScmVal.scm_val -> int
```

`rt_sym_id v` returns the unique interned ID of symbol `v`.

### <a name="val-rt_make_str"></a>`rt_make_str`

```sml
val rt_make_str : string -> ScmVal.scm_val
```

`rt_make_str s` decodes UTF-8 `s` into a mutable Scheme string.

### <a name="val-rt_make_imm_str"></a>`rt_make_imm_str`

```sml
val rt_make_imm_str : string -> ScmVal.scm_val
```

`rt_make_imm_str s` decodes UTF-8 `s` into an immutable literal string.

### <a name="val-rt_str_to_utf8"></a>`rt_str_to_utf8`

```sml
val rt_str_to_utf8 : ScmVal.scm_val -> string
```

`rt_str_to_utf8 v` encodes Scheme string `v` back to a UTF-8 SML string.

### <a name="val-rt_make_bytevec"></a>`rt_make_bytevec`

```sml
val rt_make_bytevec : Word8Vector.vector -> ScmVal.scm_val
```

`rt_make_bytevec vec` constructs a mutable Scheme bytevector copying `vec`.

### <a name="val-rt_make_big"></a>`rt_make_big`

```sml
val rt_make_big : string -> ScmVal.scm_val
```

`rt_make_big s` parses decimal bignum literal `s` into a `Fix` or `Big`.

### <a name="val-rt_make_rat"></a>`rt_make_rat`

```sml
val rt_make_rat : ScmVal.scm_val vector -> ScmVal.scm_val
```

`rt_make_rat vec` builds a reduced exact rational from `#[num, den]`.

### <a name="val-rt_make_comp"></a>`rt_make_comp`

```sml
val rt_make_comp : ScmVal.scm_val vector -> ScmVal.scm_val
```

`rt_make_comp vec` builds a complex number from `#[re, im]`.

### <a name="val-rt_eqv"></a>`rt_eqv`

```sml
val rt_eqv : ScmVal.scm_val vector -> bool
```

`rt_eqv vec` implements Scheme `eqv?` on `#[a, b]`.

### <a name="val-rt_equal"></a>`rt_equal`

```sml
val rt_equal : ScmVal.scm_val vector -> bool
```

`rt_equal vec` implements cycle-safe Scheme `equal?` on `#[a, b]`.

### <a name="val-rt_lazy_obj_id"></a>`rt_lazy_obj_id`

```sml
val rt_lazy_obj_id : ScmVal.scm_val -> int
```

`rt_lazy_obj_id v` returns the GC-safe monotonic lazy object ID of `v`.

## Numeric slow-path &amp; conversion ABI

### <a name="val-rt_num_add"></a>`rt_num_add`

```sml
val rt_num_add : ScmVal.scm_val vector -> ScmVal.scm_val
```

`rt_num_add vec` adds all elements of `vec`.

### <a name="val-rt_num_sub"></a>`rt_num_sub`

```sml
val rt_num_sub : ScmVal.scm_val vector -> ScmVal.scm_val
```

`rt_num_sub vec` negates or subtracts elements of `vec`.

### <a name="val-rt_num_mul"></a>`rt_num_mul`

```sml
val rt_num_mul : ScmVal.scm_val vector -> ScmVal.scm_val
```

`rt_num_mul vec` multiplies all elements of `vec`.

### <a name="val-rt_num_div"></a>`rt_num_div`

```sml
val rt_num_div : ScmVal.scm_val vector -> ScmVal.scm_val
```

`rt_num_div vec` computes reciprocal or quotient over `vec`.

### <a name="val-rt_num_eq"></a>`rt_num_eq`

```sml
val rt_num_eq : ScmVal.scm_val vector -> bool
```

`rt_num_eq vec` tests chain numeric equality `=` over `vec`.

### <a name="val-rt_num_lt"></a>`rt_num_lt`

```sml
val rt_num_lt : ScmVal.scm_val vector -> bool
```

`rt_num_lt vec` tests strictly increasing `<` over `vec`.

### <a name="val-rt_num_gt"></a>`rt_num_gt`

```sml
val rt_num_gt : ScmVal.scm_val vector -> bool
```

`rt_num_gt vec` tests strictly decreasing `>` over `vec`.

### <a name="val-rt_num_le"></a>`rt_num_le`

```sml
val rt_num_le : ScmVal.scm_val vector -> bool
```

`rt_num_le vec` tests non-decreasing `<=` over `vec`.

### <a name="val-rt_num_ge"></a>`rt_num_ge`

```sml
val rt_num_ge : ScmVal.scm_val vector -> bool
```

`rt_num_ge vec` tests non-increasing `>=` over `vec`.

### <a name="val-rt_num_to_string"></a>`rt_num_to_string`

```sml
val rt_num_to_string : ScmVal.scm_val vector -> ScmVal.scm_val
```

`rt_num_to_string vec` runs `number->string` on `#[z]` or `#[z, radix]`.

### <a name="val-rt_string_to_num"></a>`rt_string_to_num`

```sml
val rt_string_to_num : ScmVal.scm_val vector -> ScmVal.scm_val
```

`rt_string_to_num vec` runs `string->number` on `#[s]` or `#[s, radix]`.

## CPS control, continuations, exceptions, parameters &amp; promises

### <a name="val-rt_reify_cont"></a>`rt_reify_cont`

```sml
val rt_reify_cont : (ScmVal.scm_val -> unit) -> ScmVal.scm_val
```

`rt_reify_cont k` captures `k` and current dynamic chains into a `Cont`.

### <a name="val-rt_invoke_cont"></a>`rt_invoke_cont`

```sml
val rt_invoke_cont : ScmVal.scm_val vector -> unit
```

`rt_invoke_cont vec` invokes continuation with `#[cont, arg]`.

### <a name="val-rt_dynamic_wind"></a>`rt_dynamic_wind`

```sml
val rt_dynamic_wind : ScmVal.scm_val vector -> unit
```

`rt_dynamic_wind vec` runs `dynamic-wind` on `#[k, before, thunk, after]`.

### <a name="val-rt_with_exn_handler"></a>`rt_with_exn_handler`

```sml
val rt_with_exn_handler : ScmVal.scm_val vector -> unit
```

`rt_with_exn_handler vec` runs `with-exception-handler` on `#[k, h, thunk]`.

### <a name="val-rt_raise"></a>`rt_raise`

```sml
val rt_raise : ScmVal.scm_val vector -> unit
```

`rt_raise vec` raises a non-continuable exception from `#[k, obj]`.

### <a name="val-rt_raise_continuable"></a>`rt_raise_continuable`

```sml
val rt_raise_continuable : ScmVal.scm_val vector -> unit
```

`rt_raise_continuable vec` raises a continuable exception from `#[k, obj]`.

### <a name="val-rt_apply_cps"></a>`rt_apply_cps`

```sml
val rt_apply_cps : ScmVal.scm_val vector -> unit
```

`rt_apply_cps vec` applies a procedure or continuation via `#[k, fn, args...]`.

### <a name="val-rt_force_cps"></a>`rt_force_cps`

```sml
val rt_force_cps : ScmVal.scm_val vector -> unit
```

`rt_force_cps vec` forces a promise via `#[k, promise]`.

### <a name="val-rt_param_make"></a>`rt_param_make`

```sml
val rt_param_make : ScmVal.scm_val vector -> unit
```

`rt_param_make vec` creates a parameter object via `#[k, init, conv?]`.

### <a name="val-rt_param_ref"></a>`rt_param_ref`

```sml
val rt_param_ref : ScmVal.scm_val -> ScmVal.scm_val
```

`rt_param_ref p` reads the current dynamic binding of parameter `p`.

### <a name="val-rt_param_set"></a>`rt_param_set`

```sml
val rt_param_set : ScmVal.scm_val vector -> unit
```

`rt_param_set vec` updates parameter value via `#[k, p, val]`.

### <a name="val-rt_parameterize"></a>`rt_parameterize`

```sml
val rt_parameterize : ScmVal.scm_val vector -> unit
```

`rt_parameterize vec` dynamically binds pairs and calls thunk via `#[k, thunk, p, v, ...]`.

## General primitive dispatch, I/O &amp; process exit

### <a name="val-rt_prim_call"></a>`rt_prim_call`

```sml
val rt_prim_call : ScmVal.scm_val vector -> ScmVal.scm_val
```

`rt_prim_call vec` dispatches direct primitive `#[name, args...]`.

### <a name="val-rt_prim_cps"></a>`rt_prim_cps`

```sml
val rt_prim_cps : ScmVal.scm_val vector -> unit
```

`rt_prim_cps vec` dispatches CPS primitive `#[k, name, args...]`.

### <a name="val-rt_write_val"></a>`rt_write_val`

```sml
val rt_write_val : ScmVal.scm_val -> unit
```

`rt_write_val v` writes `v` in `write` mode to current output port.

### <a name="val-rt_display_val"></a>`rt_display_val`

```sml
val rt_display_val : ScmVal.scm_val -> unit
```

`rt_display_val v` writes `v` in `display` mode to current output port.

### <a name="val-rt_format_val"></a>`rt_format_val`

```sml
val rt_format_val : ScmVal.scm_val -> string
```

`rt_format_val v` formats `v` as a `write`\-mode string.

### <a name="val-rt_flush_ports"></a>`rt_flush_ports`

```sml
val rt_flush_ports : unit -> unit
```

`rt_flush_ports ()` flushes `current-output-port` and `current-error-port`.

### <a name="val-rt_exit"></a>`rt_exit`

```sml
val rt_exit : ScmVal.scm_val -> unit
```

`rt_exit v` flushes ports and exits the process with status derived from `v`.

## Eval / load bridge entrypoints (\`M10\`)

### <a name="val-rt_eval_cps"></a>`rt_eval_cps`

```sml
val rt_eval_cps : ScmVal.scm_val vector -> unit
```

`rt_eval_cps vec` invokes `!evalCpsHook vec` for runtime `eval`.

### <a name="val-rt_load_cps"></a>`rt_load_cps`

```sml
val rt_load_cps : ScmVal.scm_val vector -> unit
```

`rt_load_cps vec` invokes `!loadCpsHook vec` for runtime `load`.

### <a name="val-rt_environment"></a>`rt_environment`

```sml
val rt_environment : ScmVal.scm_val vector -> ScmVal.scm_val
```

`rt_environment vec` invokes `!envHook vec` for `environment`.

### <a name="val-rt_interaction_environment"></a>`rt_interaction_environment`

```sml
val rt_interaction_environment : unit -> ScmVal.scm_val
```

`rt_interaction_environment ()` invokes `!interactionEnvHook ()`.

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_support\_sig.sml; do not edit.</sub>
