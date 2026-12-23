# signature CL_SUPPORT

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_SUPPORT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 107 of 107 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_support\_sig.sml](../../../../../lib/language/lisp/runtime/cl_support_sig.sml) |

## Synopsis

```sml
signature CL_SUPPORT
structure ClSupport :> CL_SUPPORT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClSupport`](../str/ClSupport.md) | Flat monomorphic runtime support ABI ([`CL_SUPPORT`](CL_SUPPORT.md)). | [lib/language/lisp/runtime/cl\_support.sml](../../../../../lib/language/lisp/runtime/cl_support.sml) |

Flat monomorphic runtime support ABI for compiled `rlisp` bytecode
units (`bin/rlisp.support.layer`; docs/plans/language/lisp.md, D7,
D19-D22, M7, M10).

Every `rt_*` function takes a single non-tuple monomorphic argument and
returns a single non-tuple monomorphic result so Rune's `Workers` pass
never alters cross-unit call arities between `-O0`, `-O1`, and `-O2`.

Mutable reverse hooks ([`evalHook`](#val-evalhook), [`loadHook`](#val-loadhook), [`compileHook`](#val-compilehook),
[`compileFileHook`](#val-compilefilehook), [`macroexpandHook`](#val-macroexpandhook), [`readEvalHook`](#val-readevalhook)) are initialized to
clear error stubs until `ClEvalBridge` (`M10`) binds them when
`bin/rlisp.eval.layer` is linked.

## Contents

[Mutable eval/compile reverse hooks (\`M10\`)](#mutable-evalcompile-reverse-hooks-m10) &middot;
[Lifecycle, tags, and multiple-value protocol (\`D20\`, \`D21\`)](#lifecycle-tags-and-multiple-value-protocol-d20-d21) &middot;
[Symbols, packages, and shallow \`SPECIAL\` trail (\`D22\`)](#symbols-packages-and-shallow-special-trail-d22) &middot;
[Direct-style control, exits, catch/throw, and conditions (\`D19\`)](#direct-style-control-exits-catchthrow-and-conditions-d19) &middot;
[Function application, literals, equality, primitives &amp; I/O](#function-application-literals-equality-primitives--io) &middot;
[Eval / compile / macroexpand reverse-hook entrypoints (\`M10\`)](#eval--compile--macroexpand-reverse-hook-entrypoints-m10) &middot;
[Lazy subsystem initialization (\`M4\`)](#lazy-subsystem-initialization-m4) &middot;
[Fast CLOS runtime ABI entrypoints (\`M6\`)](#fast-clos-runtime-abi-entrypoints-m6)

## Interface

<pre>
signature CL_SUPPORT =
sig
  type <a href="#type-eval_hook">eval_hook</a> = ClVal.cl_val -&gt; ClVal.cl_val
  type <a href="#type-load_hook">load_hook</a> = ClVal.cl_val vector -&gt; ClVal.cl_val
  type <a href="#type-compile_hook">compile_hook</a> = ClVal.cl_val vector -&gt; ClVal.cl_val
  type <a href="#type-compile_file_hook">compile_file_hook</a> = ClVal.cl_val vector -&gt; ClVal.cl_val
  type <a href="#type-macroexpand_hook">macroexpand_hook</a> = ClVal.cl_val vector -&gt; ClVal.cl_val
  type <a href="#type-read_eval_hook">read_eval_hook</a> = ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-evalhook">evalHook</a> : eval_hook ref
  val <a href="#val-loadhook">loadHook</a> : load_hook ref
  val <a href="#val-compilehook">compileHook</a> : compile_hook ref
  val <a href="#val-compilefilehook">compileFileHook</a> : compile_file_hook ref
  val <a href="#val-macroexpandhook">macroexpandHook</a> : macroexpand_hook ref
  val <a href="#val-readevalhook">readEvalHook</a> : read_eval_hook ref
  val <a href="#val-rt_init">rt_init</a> : unit -&gt; unit
  val <a href="#val-rt_val_tag">rt_val_tag</a> : ClVal.cl_val -&gt; int
  val <a href="#val-rt_real_tag">rt_real_tag</a> : ClVal.cl_real -&gt; int
  val <a href="#val-rt_mv_count_ref">rt_mv_count_ref</a> : unit -&gt; int ref
  val <a href="#val-rt_mv_buf">rt_mv_buf</a> : unit -&gt; ClVal.cl_val array
  val <a href="#val-rt_values_list">rt_values_list</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_values_vec">rt_values_vec</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_mv_capture">rt_mv_capture</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_mv_save">rt_mv_save</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_mv_restore">rt_mv_restore</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_intern_cl">rt_intern_cl</a> : string -&gt; ClVal.cl_val
  val <a href="#val-rt_intern_kw">rt_intern_kw</a> : string -&gt; ClVal.cl_val
  val <a href="#val-rt_intern_in">rt_intern_in</a> : string vector -&gt; ClVal.cl_val
  val <a href="#val-rt_make_uninterned">rt_make_uninterned</a> : string -&gt; ClVal.cl_val
  val <a href="#val-rt_sym_val_ref">rt_sym_val_ref</a> : ClVal.cl_val -&gt; ClVal.cl_val ref
  val <a href="#val-rt_sym_val">rt_sym_val</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_set_sym_val">rt_set_sym_val</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_sym_fun">rt_sym_fun</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_set_sym_fun">rt_set_sym_fun</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_sym_setf_fun">rt_sym_setf_fun</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_set_sym_setf_fun">rt_set_sym_setf_fun</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_fun_guard_ref">rt_fun_guard_ref</a> : ClVal.cl_val -&gt; bool ref
  val <a href="#val-rt_setf_fun_guard_ref">rt_setf_fun_guard_ref</a> : ClVal.cl_val -&gt; bool ref
  val <a href="#val-rt_spec_mark">rt_spec_mark</a> : unit -&gt; int
  val <a href="#val-rt_spec_push">rt_spec_push</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_spec_unwind">rt_spec_unwind</a> : int -&gt; unit
  val <a href="#val-rt_progv">rt_progv</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_fresh_token">rt_fresh_token</a> : unit -&gt; int
  val <a href="#val-rt_make_exit_exn">rt_make_exit_exn</a> : ClVal.cl_val vector -&gt; exn
  val <a href="#val-rt_exn_is_exit">rt_exn_is_exit</a> : exn -&gt; int
  val <a href="#val-rt_exn_exit_val">rt_exn_exit_val</a> : exn -&gt; ClVal.cl_val
  val <a href="#val-rt_raise_expired_exit">rt_raise_expired_exit</a> : string -&gt; ClVal.cl_val
  val <a href="#val-rt_catch_push">rt_catch_push</a> : ClVal.cl_val -&gt; int
  val <a href="#val-rt_catch_pop">rt_catch_pop</a> : int -&gt; unit
  val <a href="#val-rt_make_throw_exn">rt_make_throw_exn</a> : ClVal.cl_val vector -&gt; exn
  val <a href="#val-rt_exn_is_throw">rt_exn_is_throw</a> : exn -&gt; int
  val <a href="#val-rt_exn_throw_val">rt_exn_throw_val</a> : exn -&gt; ClVal.cl_val
  val <a href="#val-rt_handler_bind">rt_handler_bind</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_restart_bind">rt_restart_bind</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_signal">rt_signal</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_error">rt_error</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_invoke_restart">rt_invoke_restart</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_funcall">rt_funcall</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_apply">rt_apply</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_prim_call">rt_prim_call</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_make_bignum">rt_make_bignum</a> : string -&gt; ClVal.cl_val
  val <a href="#val-rt_make_rat">rt_make_rat</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_make_complex">rt_make_complex</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_make_string">rt_make_string</a> : string -&gt; ClVal.cl_val
  val <a href="#val-rt_make_bitvec">rt_make_bitvec</a> : bool vector -&gt; ClVal.cl_val
  val <a href="#val-rt_parse_namestring">rt_parse_namestring</a> : string -&gt; ClVal.cl_val
  val <a href="#val-rt_eq">rt_eq</a> : ClVal.cl_val vector -&gt; bool
  val <a href="#val-rt_eql">rt_eql</a> : ClVal.cl_val vector -&gt; bool
  val <a href="#val-rt_equal">rt_equal</a> : ClVal.cl_val vector -&gt; bool
  val <a href="#val-rt_equalp">rt_equalp</a> : ClVal.cl_val vector -&gt; bool
  val <a href="#val-rt_obj_id">rt_obj_id</a> : ClVal.cl_val -&gt; int
  val <a href="#val-rt_sxhash">rt_sxhash</a> : ClVal.cl_val -&gt; int
  val <a href="#val-rt_num_add">rt_num_add</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_num_sub">rt_num_sub</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_num_mul">rt_num_mul</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_num_div">rt_num_div</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_num_eq">rt_num_eq</a> : ClVal.cl_val vector -&gt; bool
  val <a href="#val-rt_num_lt">rt_num_lt</a> : ClVal.cl_val vector -&gt; bool
  val <a href="#val-rt_num_gt">rt_num_gt</a> : ClVal.cl_val vector -&gt; bool
  val <a href="#val-rt_num_le">rt_num_le</a> : ClVal.cl_val vector -&gt; bool
  val <a href="#val-rt_num_ge">rt_num_ge</a> : ClVal.cl_val vector -&gt; bool
  val <a href="#val-rt_typep">rt_typep</a> : ClVal.cl_val vector -&gt; bool
  val <a href="#val-rt_subtypep">rt_subtypep</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_type_of">rt_type_of</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_coerce">rt_coerce</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_format_val">rt_format_val</a> : ClVal.cl_val -&gt; string
  val <a href="#val-rt_print_val">rt_print_val</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_flush_streams">rt_flush_streams</a> : unit -&gt; unit
  val <a href="#val-rt_exit">rt_exit</a> : ClVal.cl_val -&gt; unit
  val <a href="#val-rt_eval">rt_eval</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_load">rt_load</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_compile">rt_compile</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_compile_file">rt_compile_file</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_macroexpand">rt_macroexpand</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_read_eval">rt_read_eval</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_register_subsys">rt_register_subsys</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-rt_ensure_subsystems">rt_ensure_subsystems</a> : int -&gt; unit
  val <a href="#val-rt_ensure_all_subsystems">rt_ensure_all_subsystems</a> : unit -&gt; unit
  val <a href="#val-rt_clos_pic_id_ref">rt_clos_pic_id_ref</a> : unit -&gt; int ref
  val <a href="#val-rt_clos_arg1_ref">rt_clos_arg1_ref</a> : unit -&gt; ClVal.cl_val ref
  val <a href="#val-rt_clos_pic4_1">rt_clos_pic4_1</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_clos_pic4_2">rt_clos_pic4_2</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_clos_slots">rt_clos_slots</a> : ClVal.cl_val -&gt; ClVal.cl_val array
  val <a href="#val-rt_clos_slot_idx_ref">rt_clos_slot_idx_ref</a> : unit -&gt; int ref
  val <a href="#val-rt_clos_slot_val_ref">rt_clos_slot_val_ref</a> : unit -&gt; ClVal.cl_val ref
  val <a href="#val-rt_clos_slot_ref">rt_clos_slot_ref</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_clos_slot_set">rt_clos_slot_set</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_clos_ensure_current">rt_clos_ensure_current</a> : ClVal.cl_val -&gt; int
  val <a href="#val-rt_clos_instance_class">rt_clos_instance_class</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-rt_clos_funcallable_fn">rt_clos_funcallable_fn</a> : ClVal.cl_val -&gt; ClVal.cl_val
end
</pre>

## Mutable eval/compile reverse hooks (\`M10\`)

### <a name="type-eval_hook"></a>`eval_hook`

```sml
type eval_hook = ClVal.cl_val -> ClVal.cl_val
```

Callback type for runtime `CL:EVAL`.

### <a name="type-load_hook"></a>`load_hook`

```sml
type load_hook = ClVal.cl_val vector -> ClVal.cl_val
```

Callback type for runtime `CL:LOAD`.

### <a name="type-compile_hook"></a>`compile_hook`

```sml
type compile_hook = ClVal.cl_val vector -> ClVal.cl_val
```

Callback type for runtime `CL:COMPILE`.

### <a name="type-compile_file_hook"></a>`compile_file_hook`

```sml
type compile_file_hook = ClVal.cl_val vector -> ClVal.cl_val
```

Callback type for runtime `CL:COMPILE-FILE`.

### <a name="type-macroexpand_hook"></a>`macroexpand_hook`

```sml
type macroexpand_hook = ClVal.cl_val vector -> ClVal.cl_val
```

Callback type for runtime `CL:MACROEXPAND` / `CL:MACROEXPAND-1`.

### <a name="type-read_eval_hook"></a>`read_eval_hook`

```sml
type read_eval_hook = ClVal.cl_val -> ClVal.cl_val
```

Callback type for runtime reader `#.` sharp-dot evaluation.

### <a name="val-evalhook"></a>`evalHook`

```sml
val evalHook : eval_hook ref
```

Hook cell for `CL:EVAL` (`!evalHook form`).

### <a name="val-loadhook"></a>`loadHook`

```sml
val loadHook : load_hook ref
```

Hook cell for `CL:LOAD` (`!loadHook vec`).

### <a name="val-compilehook"></a>`compileHook`

```sml
val compileHook : compile_hook ref
```

Hook cell for `CL:COMPILE` (`!compileHook vec`).

### <a name="val-compilefilehook"></a>`compileFileHook`

```sml
val compileFileHook : compile_file_hook ref
```

Hook cell for `CL:COMPILE-FILE` (`!compileFileHook vec`).

### <a name="val-macroexpandhook"></a>`macroexpandHook`

```sml
val macroexpandHook : macroexpand_hook ref
```

Hook cell for `CL:MACROEXPAND` (`!macroexpandHook vec`).

### <a name="val-readevalhook"></a>`readEvalHook`

```sml
val readEvalHook : read_eval_hook ref
```

Hook cell for `#.` reader eval (`!readEvalHook form`).

## Lifecycle, tags, and multiple-value protocol (\`D20\`, \`D21\`)

### <a name="val-rt_init"></a>`rt_init`

```sml
val rt_init : unit -> unit
```

`rt_init ()` resets control state, dynamic trail, and standard streams.

### <a name="val-rt_val_tag"></a>`rt_val_tag`

```sml
val rt_val_tag : ClVal.cl_val -> int
```

`rt_val_tag v` returns the alphabetical constructor tag `0..21` of `v`.

### <a name="val-rt_real_tag"></a>`rt_real_tag`

```sml
val rt_real_tag : ClVal.cl_real -> int
```

`rt_real_tag r` returns the alphabetical constructor tag `0..4` of `r`.

### <a name="val-rt_mv_count_ref"></a>`rt_mv_count_ref`

```sml
val rt_mv_count_ref : unit -> int ref
```

`rt_mv_count_ref ()` returns the mutable `mvCount` reference cell.

### <a name="val-rt_mv_buf"></a>`rt_mv_buf`

```sml
val rt_mv_buf : unit -> ClVal.cl_val array
```

`rt_mv_buf ()` returns the global `mvBuf` array.

### <a name="val-rt_values_list"></a>`rt_values_list`

```sml
val rt_values_list : ClVal.cl_val -> ClVal.cl_val
```

`rt_values_list lst` sets multiple values from Lisp list `lst` and returns primary.

### <a name="val-rt_values_vec"></a>`rt_values_vec`

```sml
val rt_values_vec : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_values_vec vec` sets multiple values from vector `vec` and returns primary.

### <a name="val-rt_mv_capture"></a>`rt_mv_capture`

```sml
val rt_mv_capture : ClVal.cl_val -> ClVal.cl_val
```

`rt_mv_capture primary` returns all current return values as a Lisp list and resets `mvCount`.

### <a name="val-rt_mv_save"></a>`rt_mv_save`

```sml
val rt_mv_save : ClVal.cl_val -> ClVal.cl_val
```

`rt_mv_save primary` snapshots active return values into an opaque carrier.

### <a name="val-rt_mv_restore"></a>`rt_mv_restore`

```sml
val rt_mv_restore : ClVal.cl_val -> ClVal.cl_val
```

`rt_mv_restore carrier` restores return values from `carrier` and returns primary.

## Symbols, packages, and shallow \`SPECIAL\` trail (\`D22\`)

### <a name="val-rt_intern_cl"></a>`rt_intern_cl`

```sml
val rt_intern_cl : string -> ClVal.cl_val
```

`rt_intern_cl name` interns `name` in `COMMON-LISP`.

### <a name="val-rt_intern_kw"></a>`rt_intern_kw`

```sml
val rt_intern_kw : string -> ClVal.cl_val
```

`rt_intern_kw name` interns `name` in `KEYWORD`.

### <a name="val-rt_intern_in"></a>`rt_intern_in`

```sml
val rt_intern_in : string vector -> ClVal.cl_val
```

`rt_intern_in vec` interns `#[pkgNameStr, symNameStr]` (creating package or raising error).

### <a name="val-rt_make_uninterned"></a>`rt_make_uninterned`

```sml
val rt_make_uninterned : string -> ClVal.cl_val
```

`rt_make_uninterned name` creates a fresh uninterned symbol named `name`.

### <a name="val-rt_sym_val_ref"></a>`rt_sym_val_ref`

```sml
val rt_sym_val_ref : ClVal.cl_val -> ClVal.cl_val ref
```

`rt_sym_val_ref symVal` returns [`ClSym.cellValRef`](../sig/CL_SYM.md#val-cellvalref) for direct shallow `SpecRef`/`SpecSet`.

### <a name="val-rt_sym_val"></a>`rt_sym_val`

```sml
val rt_sym_val : ClVal.cl_val -> ClVal.cl_val
```

`rt_sym_val symVal` reads `symVal`'s dynamic value or signals `UNBOUND-VARIABLE`.

### <a name="val-rt_set_sym_val"></a>`rt_set_sym_val`

```sml
val rt_set_sym_val : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_set_sym_val vec` assigns `#[symVal, newVal]` checking constantness.

### <a name="val-rt_sym_fun"></a>`rt_sym_fun`

```sml
val rt_sym_fun : ClVal.cl_val -> ClVal.cl_val
```

`rt_sym_fun symVal` reads `symVal`'s function binding or signals `UNDEFINED-FUNCTION`.

### <a name="val-rt_set_sym_fun"></a>`rt_set_sym_fun`

```sml
val rt_set_sym_fun : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_set_sym_fun vec` binds `#[symVal, fnVal]` in the function namespace.

### <a name="val-rt_sym_setf_fun"></a>`rt_sym_setf_fun`

```sml
val rt_sym_setf_fun : ClVal.cl_val -> ClVal.cl_val
```

`rt_sym_setf_fun symVal` reads `(SETF symVal)` function binding or signals `UNDEFINED-FUNCTION`.

### <a name="val-rt_set_sym_setf_fun"></a>`rt_set_sym_setf_fun`

```sml
val rt_set_sym_setf_fun : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_set_sym_setf_fun vec` binds `#[symVal, fnVal]` in the `(SETF ...)` function namespace.

### <a name="val-rt_fun_guard_ref"></a>`rt_fun_guard_ref`

```sml
val rt_fun_guard_ref : ClVal.cl_val -> bool ref
```

`rt_fun_guard_ref symVal` returns the direct-call validity ref for `symVal`.

### <a name="val-rt_setf_fun_guard_ref"></a>`rt_setf_fun_guard_ref`

```sml
val rt_setf_fun_guard_ref : ClVal.cl_val -> bool ref
```

`rt_setf_fun_guard_ref symVal` returns the direct-call validity ref for `(SETF symVal)`.

### <a name="val-rt_spec_mark"></a>`rt_spec_mark`

```sml
val rt_spec_mark : unit -> int
```

`rt_spec_mark ()` returns the current dynamic unwind trail depth mark.

### <a name="val-rt_spec_push"></a>`rt_spec_push`

```sml
val rt_spec_push : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_spec_push vec` pushes dynamic binding `#[symVal, newVal]` onto the unwind trail.

### <a name="val-rt_spec_unwind"></a>`rt_spec_unwind`

```sml
val rt_spec_unwind : int -> unit
```

`rt_spec_unwind mark` unwinds the dynamic [`SPECIAL`](../../../math/float/sig/SPECIAL.md) trail back to `mark`.

### <a name="val-rt_progv"></a>`rt_progv`

```sml
val rt_progv : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_progv vec` executes `PROGV` on `#[symsList, valsList, thunkFun]`.

## Direct-style control, exits, catch/throw, and conditions (\`D19\`)

### <a name="val-rt_fresh_token"></a>`rt_fresh_token`

```sml
val rt_fresh_token : unit -> int
```

`rt_fresh_token ()` allocates a unique dynamic exit/catch token.

### <a name="val-rt_make_exit_exn"></a>`rt_make_exit_exn`

```sml
val rt_make_exit_exn : ClVal.cl_val vector -> exn
```

`rt_make_exit_exn vec` builds `ClControl.ClExit (tok, val)` from `#[Fixnum tok, val]`.

### <a name="val-rt_exn_is_exit"></a>`rt_exn_is_exit`

```sml
val rt_exn_is_exit : exn -> int
```

`rt_exn_is_exit ex` returns the token if `ex` is `ClExit`, else `~1`.

### <a name="val-rt_exn_exit_val"></a>`rt_exn_exit_val`

```sml
val rt_exn_exit_val : exn -> ClVal.cl_val
```

`rt_exn_exit_val ex` extracts the value from `ClExit` (else `Nil`).

### <a name="val-rt_raise_expired_exit"></a>`rt_raise_expired_exit`

```sml
val rt_raise_expired_exit : string -> ClVal.cl_val
```

`rt_raise_expired_exit msg` signals `CONTROL-ERROR` on an expired `BLOCK`/`TAGBODY`.

### <a name="val-rt_catch_push"></a>`rt_catch_push`

```sml
val rt_catch_push : ClVal.cl_val -> int
```

`rt_catch_push tag` pushes a `CATCH` tag frame and returns its token.

### <a name="val-rt_catch_pop"></a>`rt_catch_pop`

```sml
val rt_catch_pop : int -> unit
```

`rt_catch_pop tok` pops `CATCH` frames down to `tok`.

### <a name="val-rt_make_throw_exn"></a>`rt_make_throw_exn`

```sml
val rt_make_throw_exn : ClVal.cl_val vector -> exn
```

`rt_make_throw_exn vec` resolves `#[tag, val]` on `catchStack` and builds `ClThrow`.

### <a name="val-rt_exn_is_throw"></a>`rt_exn_is_throw`

```sml
val rt_exn_is_throw : exn -> int
```

`rt_exn_is_throw ex` returns the token if `ex` is `ClThrow`, else `~1`.

### <a name="val-rt_exn_throw_val"></a>`rt_exn_throw_val`

```sml
val rt_exn_throw_val : exn -> ClVal.cl_val
```

`rt_exn_throw_val ex` extracts the value from `ClThrow` (else `Nil`).

### <a name="val-rt_handler_bind"></a>`rt_handler_bind`

```sml
val rt_handler_bind : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_handler_bind vec` executes `HANDLER-BIND` on `#[pairsList, thunkFun]`.

### <a name="val-rt_restart_bind"></a>`rt_restart_bind`

```sml
val rt_restart_bind : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_restart_bind vec` executes `RESTART-BIND` on `#[specsList, thunkFun]`.

### <a name="val-rt_signal"></a>`rt_signal`

```sml
val rt_signal : ClVal.cl_val -> ClVal.cl_val
```

`rt_signal condVal` signals `condVal` non-unwinding on the live stack.

### <a name="val-rt_error"></a>`rt_error`

```sml
val rt_error : ClVal.cl_val -> ClVal.cl_val
```

`rt_error condVal` signals `condVal` and enters debugger or raises `ClCondition`.

### <a name="val-rt_invoke_restart"></a>`rt_invoke_restart`

```sml
val rt_invoke_restart : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_invoke_restart vec` invokes restart `#[designator, arg0, ...]`.

## Function application, literals, equality, primitives &amp; I/O

### <a name="val-rt_funcall"></a>`rt_funcall`

```sml
val rt_funcall : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_funcall vec` calls `#[fnVal, arg0, ...]`.

### <a name="val-rt_apply"></a>`rt_apply`

```sml
val rt_apply : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_apply vec` applies `#[fnVal, arg0, ..., argList]`.

### <a name="val-rt_prim_call"></a>`rt_prim_call`

```sml
val rt_prim_call : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_prim_call vec` dispatches `#[primNameStrOrSym, arg0, ...]`.

### <a name="val-rt_make_bignum"></a>`rt_make_bignum`

```sml
val rt_make_bignum : string -> ClVal.cl_val
```

`rt_make_bignum s` parses decimal bignum literal `s` into `Fixnum` or `Bignum`.

### <a name="val-rt_make_rat"></a>`rt_make_rat`

```sml
val rt_make_rat : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_make_rat vec` builds a canonical rational from `#[num, den]`.

### <a name="val-rt_make_complex"></a>`rt_make_complex`

```sml
val rt_make_complex : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_make_complex vec` builds a canonical complex number from `#[re, im]`.

### <a name="val-rt_make_string"></a>`rt_make_string`

```sml
val rt_make_string : string -> ClVal.cl_val
```

`rt_make_string s` decodes UTF-8 `s` into a mutable CL string.

### <a name="val-rt_make_bitvec"></a>`rt_make_bitvec`

```sml
val rt_make_bitvec : bool vector -> ClVal.cl_val
```

`rt_make_bitvec vec` constructs a packed `BIT-VECTOR` from `vec`.

### <a name="val-rt_parse_namestring"></a>`rt_parse_namestring`

```sml
val rt_parse_namestring : string -> ClVal.cl_val
```

`rt_parse_namestring s` parses physical/logical namestring `s` into a pathname.

### <a name="val-rt_eq"></a>`rt_eq`

```sml
val rt_eq : ClVal.cl_val vector -> bool
```

`rt_eq vec` tests `CL:EQ` on `#[a, b]`.

### <a name="val-rt_eql"></a>`rt_eql`

```sml
val rt_eql : ClVal.cl_val vector -> bool
```

`rt_eql vec` tests `CL:EQL` on `#[a, b]`.

### <a name="val-rt_equal"></a>`rt_equal`

```sml
val rt_equal : ClVal.cl_val vector -> bool
```

`rt_equal vec` tests cycle-safe `CL:EQUAL` on `#[a, b]`.

### <a name="val-rt_equalp"></a>`rt_equalp`

```sml
val rt_equalp : ClVal.cl_val vector -> bool
```

`rt_equalp vec` tests cycle-safe `CL:EQUALP` on `#[a, b]`.

### <a name="val-rt_obj_id"></a>`rt_obj_id`

```sml
val rt_obj_id : ClVal.cl_val -> int
```

`rt_obj_id v` returns the GC-safe monotonic lazy object ID of `v`.

### <a name="val-rt_sxhash"></a>`rt_sxhash`

```sml
val rt_sxhash : ClVal.cl_val -> int
```

`rt_sxhash v` returns the deterministic `CL:SXHASH` of `v`.

### <a name="val-rt_num_add"></a>`rt_num_add`

```sml
val rt_num_add : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_num_add vec` adds all numbers in `vec`.

### <a name="val-rt_num_sub"></a>`rt_num_sub`

```sml
val rt_num_sub : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_num_sub vec` negates or subtracts numbers in `vec`.

### <a name="val-rt_num_mul"></a>`rt_num_mul`

```sml
val rt_num_mul : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_num_mul vec` multiplies all numbers in `vec`.

### <a name="val-rt_num_div"></a>`rt_num_div`

```sml
val rt_num_div : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_num_div vec` computes reciprocal or quotient over `vec`.

### <a name="val-rt_num_eq"></a>`rt_num_eq`

```sml
val rt_num_eq : ClVal.cl_val vector -> bool
```

`rt_num_eq vec` tests `CL:=` over `vec`.

### <a name="val-rt_num_lt"></a>`rt_num_lt`

```sml
val rt_num_lt : ClVal.cl_val vector -> bool
```

`rt_num_lt vec` tests `CL:<` over `vec`.

### <a name="val-rt_num_gt"></a>`rt_num_gt`

```sml
val rt_num_gt : ClVal.cl_val vector -> bool
```

`rt_num_gt vec` tests `CL:>` over `vec`.

### <a name="val-rt_num_le"></a>`rt_num_le`

```sml
val rt_num_le : ClVal.cl_val vector -> bool
```

`rt_num_le vec` tests `CL:<=` over `vec`.

### <a name="val-rt_num_ge"></a>`rt_num_ge`

```sml
val rt_num_ge : ClVal.cl_val vector -> bool
```

`rt_num_ge vec` tests `CL:>=` over `vec`.

### <a name="val-rt_typep"></a>`rt_typep`

```sml
val rt_typep : ClVal.cl_val vector -> bool
```

`rt_typep vec` tests `CL:TYPEP` on `#[obj, typeSpec]`.

### <a name="val-rt_subtypep"></a>`rt_subtypep`

```sml
val rt_subtypep : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_subtypep vec` tests `CL:SUBTYPEP` on `#[t1, t2]`, setting 2 values.

### <a name="val-rt_type_of"></a>`rt_type_of`

```sml
val rt_type_of : ClVal.cl_val -> ClVal.cl_val
```

`rt_type_of v` returns `CL:TYPE-OF` for `v`.

### <a name="val-rt_coerce"></a>`rt_coerce`

```sml
val rt_coerce : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_coerce vec` runs `CL:COERCE` on `#[obj, targetType]`.

### <a name="val-rt_format_val"></a>`rt_format_val`

```sml
val rt_format_val : ClVal.cl_val -> string
```

`rt_format_val v` formats `v` using [`ClStream.formatSimple`](../sig/CL_STREAM.md#val-formatsimple).

### <a name="val-rt_print_val"></a>`rt_print_val`

```sml
val rt_print_val : ClVal.cl_val -> ClVal.cl_val
```

`rt_print_val v` prints `v` to `*STANDARD-OUTPUT*` and returns `v`.

### <a name="val-rt_flush_streams"></a>`rt_flush_streams`

```sml
val rt_flush_streams : unit -> unit
```

`rt_flush_streams ()` flushes standard output and error streams.

### <a name="val-rt_exit"></a>`rt_exit`

```sml
val rt_exit : ClVal.cl_val -> unit
```

`rt_exit v` flushes streams and exits with code derived from `v`.

## Eval / compile / macroexpand reverse-hook entrypoints (\`M10\`)

### <a name="val-rt_eval"></a>`rt_eval`

```sml
val rt_eval : ClVal.cl_val -> ClVal.cl_val
```

`rt_eval form` invokes `!evalHook form`.

### <a name="val-rt_load"></a>`rt_load`

```sml
val rt_load : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_load vec` invokes `!loadHook vec`.

### <a name="val-rt_compile"></a>`rt_compile`

```sml
val rt_compile : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_compile vec` invokes `!compileHook vec`.

### <a name="val-rt_compile_file"></a>`rt_compile_file`

```sml
val rt_compile_file : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_compile_file vec` invokes `!compileFileHook vec`.

### <a name="val-rt_macroexpand"></a>`rt_macroexpand`

```sml
val rt_macroexpand : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_macroexpand vec` invokes `!macroexpandHook vec`.

### <a name="val-rt_read_eval"></a>`rt_read_eval`

```sml
val rt_read_eval : ClVal.cl_val -> ClVal.cl_val
```

`rt_read_eval form` invokes `!readEvalHook form`.

## Lazy subsystem initialization (\`M4\`)

### <a name="val-rt_register_subsys"></a>`rt_register_subsys`

```sml
val rt_register_subsys : ClVal.cl_val vector -> ClVal.cl_val
```

`rt_register_subsys vec` registers lazy initializer closure in `vec`
(`#[id, fnVal]`) for subsystem `id`.

### <a name="val-rt_ensure_subsystems"></a>`rt_ensure_subsystems`

```sml
val rt_ensure_subsystems : int -> unit
```

`rt_ensure_subsystems mask` initializes subsystems selected by `mask` bits
and their dependencies in canonical order.

### <a name="val-rt_ensure_all_subsystems"></a>`rt_ensure_all_subsystems`

```sml
val rt_ensure_all_subsystems : unit -> unit
```

`rt_ensure_all_subsystems ()` initializes all registered subsystems in
canonical order.

## Fast CLOS runtime ABI entrypoints (\`M6\`)

### <a name="val-rt_clos_pic_id_ref"></a>`rt_clos_pic_id_ref`

```sml
val rt_clos_pic_id_ref : unit -> int ref
```

`rt_clos_pic_id_ref ()` returns the staged PIC4 cache id ref for [`rt_clos_pic4_1`](#val-rt_clos_pic4_1)/`2`.

### <a name="val-rt_clos_arg1_ref"></a>`rt_clos_arg1_ref`

```sml
val rt_clos_arg1_ref : unit -> ClVal.cl_val ref
```

`rt_clos_arg1_ref ()` returns the staged first-argument ref for [`rt_clos_pic4_2`](#val-rt_clos_pic4_2).

### <a name="val-rt_clos_pic4_1"></a>`rt_clos_pic4_1`

```sml
val rt_clos_pic4_1 : ClVal.cl_val -> ClVal.cl_val
```

`rt_clos_pic4_1 a0` dispatches a 1-arg generic function using [`rt_clos_pic_id_ref`](#val-rt_clos_pic_id_ref).

### <a name="val-rt_clos_pic4_2"></a>`rt_clos_pic4_2`

```sml
val rt_clos_pic4_2 : ClVal.cl_val -> ClVal.cl_val
```

`rt_clos_pic4_2 a1` dispatches a 2-arg generic function using [`rt_clos_pic_id_ref`](#val-rt_clos_pic_id_ref) and [`rt_clos_arg1_ref`](#val-rt_clos_arg1_ref).

### <a name="val-rt_clos_slots"></a>`rt_clos_slots`

```sml
val rt_clos_slots : ClVal.cl_val -> ClVal.cl_val array
```

`rt_clos_slots inst` returns the backing slot array of CLOS instance `inst`.

### <a name="val-rt_clos_slot_idx_ref"></a>`rt_clos_slot_idx_ref`

```sml
val rt_clos_slot_idx_ref : unit -> int ref
```

`rt_clos_slot_idx_ref ()` returns the staged slot index ref for [`rt_clos_slot_ref`](#val-rt_clos_slot_ref)/`set`.

### <a name="val-rt_clos_slot_val_ref"></a>`rt_clos_slot_val_ref`

```sml
val rt_clos_slot_val_ref : unit -> ClVal.cl_val ref
```

`rt_clos_slot_val_ref ()` returns the staged value/fallback ref for [`rt_clos_slot_ref`](#val-rt_clos_slot_ref)/`set`.

### <a name="val-rt_clos_slot_ref"></a>`rt_clos_slot_ref`

```sml
val rt_clos_slot_ref : ClVal.cl_val -> ClVal.cl_val
```

`rt_clos_slot_ref inst` reads staged slot index or returns staged fallback if unbound.

### <a name="val-rt_clos_slot_set"></a>`rt_clos_slot_set`

```sml
val rt_clos_slot_set : ClVal.cl_val -> ClVal.cl_val
```

`rt_clos_slot_set inst` writes staged value to staged slot index of `inst`.

### <a name="val-rt_clos_ensure_current"></a>`rt_clos_ensure_current`

```sml
val rt_clos_ensure_current : ClVal.cl_val -> int
```

`rt_clos_ensure_current inst` migrates `inst` if obsolete and returns its wrapper id.

### <a name="val-rt_clos_instance_class"></a>`rt_clos_instance_class`

```sml
val rt_clos_instance_class : ClVal.cl_val -> ClVal.cl_val
```

`rt_clos_instance_class inst` ensures `inst` is current and returns its class metaobject.

### <a name="val-rt_clos_funcallable_fn"></a>`rt_clos_funcallable_fn`

```sml
val rt_clos_funcallable_fn : ClVal.cl_val -> ClVal.cl_val
```

`rt_clos_funcallable_fn clos` returns the installed `cl_fun` value of `clos`.

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_support\_sig.sml; do not edit.</sub>
