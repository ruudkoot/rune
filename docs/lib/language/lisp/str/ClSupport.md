# structure ClSupport

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClSupport**

|  |  |
| --- | --- |
| Signature | [`CL_SUPPORT`](../sig/CL_SUPPORT.md) |
| Status | required |
| Members | 107 |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_support.sml](../../../../../lib/language/lisp/runtime/cl_support.sml) |

## Synopsis

```sml
structure ClSupport :> CL_SUPPORT
```

Flat monomorphic runtime support ABI ([`CL_SUPPORT`](../sig/CL_SUPPORT.md)).

## Members

What each means is on [`CL_SUPPORT`](../sig/CL_SUPPORT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`compile_file_hook`](../sig/CL_SUPPORT.md#type-compile_file_hook) | `ClVal.cl_val vector -> ClVal.cl_val` |
| type | [`compile_hook`](../sig/CL_SUPPORT.md#type-compile_hook) | `ClVal.cl_val vector -> ClVal.cl_val` |
| type | [`eval_hook`](../sig/CL_SUPPORT.md#type-eval_hook) | `ClVal.cl_val -> ClVal.cl_val` |
| type | [`load_hook`](../sig/CL_SUPPORT.md#type-load_hook) | `ClVal.cl_val vector -> ClVal.cl_val` |
| type | [`macroexpand_hook`](../sig/CL_SUPPORT.md#type-macroexpand_hook) | `ClVal.cl_val vector -> ClVal.cl_val` |
| type | [`read_eval_hook`](../sig/CL_SUPPORT.md#type-read_eval_hook) | `ClVal.cl_val -> ClVal.cl_val` |
| val | [`compileFileHook`](../sig/CL_SUPPORT.md#val-compilefilehook) | `load_hook ref` |
| val | [`compileHook`](../sig/CL_SUPPORT.md#val-compilehook) | `load_hook ref` |
| val | [`evalHook`](../sig/CL_SUPPORT.md#val-evalhook) | `eval_hook ref` |
| val | [`loadHook`](../sig/CL_SUPPORT.md#val-loadhook) | `load_hook ref` |
| val | [`macroexpandHook`](../sig/CL_SUPPORT.md#val-macroexpandhook) | `load_hook ref` |
| val | [`readEvalHook`](../sig/CL_SUPPORT.md#val-readevalhook) | `eval_hook ref` |
| val | [`rt_apply`](../sig/CL_SUPPORT.md#val-rt_apply) | `load_hook` |
| val | [`rt_catch_pop`](../sig/CL_SUPPORT.md#val-rt_catch_pop) | `int -> unit` |
| val | [`rt_catch_push`](../sig/CL_SUPPORT.md#val-rt_catch_push) | `ClVal.cl_val -> int` |
| val | [`rt_clos_arg1_ref`](../sig/CL_SUPPORT.md#val-rt_clos_arg1_ref) | `unit -> ClVal.cl_val ref` |
| val | [`rt_clos_ensure_current`](../sig/CL_SUPPORT.md#val-rt_clos_ensure_current) | `ClVal.cl_val -> int` |
| val | [`rt_clos_funcallable_fn`](../sig/CL_SUPPORT.md#val-rt_clos_funcallable_fn) | `eval_hook` |
| val | [`rt_clos_instance_class`](../sig/CL_SUPPORT.md#val-rt_clos_instance_class) | `eval_hook` |
| val | [`rt_clos_pic4_1`](../sig/CL_SUPPORT.md#val-rt_clos_pic4_1) | `eval_hook` |
| val | [`rt_clos_pic4_2`](../sig/CL_SUPPORT.md#val-rt_clos_pic4_2) | `eval_hook` |
| val | [`rt_clos_pic_id_ref`](../sig/CL_SUPPORT.md#val-rt_clos_pic_id_ref) | `unit -> int ref` |
| val | [`rt_clos_slot_idx_ref`](../sig/CL_SUPPORT.md#val-rt_clos_slot_idx_ref) | `unit -> int ref` |
| val | [`rt_clos_slot_ref`](../sig/CL_SUPPORT.md#val-rt_clos_slot_ref) | `eval_hook` |
| val | [`rt_clos_slot_set`](../sig/CL_SUPPORT.md#val-rt_clos_slot_set) | `eval_hook` |
| val | [`rt_clos_slot_val_ref`](../sig/CL_SUPPORT.md#val-rt_clos_slot_val_ref) | `unit -> ClVal.cl_val ref` |
| val | [`rt_clos_slots`](../sig/CL_SUPPORT.md#val-rt_clos_slots) | `ClVal.cl_val -> ClVal.cl_val array` |
| val | [`rt_coerce`](../sig/CL_SUPPORT.md#val-rt_coerce) | `load_hook` |
| val | [`rt_compile`](../sig/CL_SUPPORT.md#val-rt_compile) | `load_hook` |
| val | [`rt_compile_file`](../sig/CL_SUPPORT.md#val-rt_compile_file) | `load_hook` |
| val | [`rt_ensure_all_subsystems`](../sig/CL_SUPPORT.md#val-rt_ensure_all_subsystems) | `unit -> unit` |
| val | [`rt_ensure_subsystems`](../sig/CL_SUPPORT.md#val-rt_ensure_subsystems) | `int -> unit` |
| val | [`rt_eq`](../sig/CL_SUPPORT.md#val-rt_eq) | `ClVal.cl_val vector -> bool` |
| val | [`rt_eql`](../sig/CL_SUPPORT.md#val-rt_eql) | `ClVal.cl_val vector -> bool` |
| val | [`rt_equal`](../sig/CL_SUPPORT.md#val-rt_equal) | `ClVal.cl_val vector -> bool` |
| val | [`rt_equalp`](../sig/CL_SUPPORT.md#val-rt_equalp) | `ClVal.cl_val vector -> bool` |
| val | [`rt_error`](../sig/CL_SUPPORT.md#val-rt_error) | `eval_hook` |
| val | [`rt_eval`](../sig/CL_SUPPORT.md#val-rt_eval) | `eval_hook` |
| val | [`rt_exit`](../sig/CL_SUPPORT.md#val-rt_exit) | `ClVal.cl_val -> unit` |
| val | [`rt_exn_exit_val`](../sig/CL_SUPPORT.md#val-rt_exn_exit_val) | `exn -> ClVal.cl_val` |
| val | [`rt_exn_is_exit`](../sig/CL_SUPPORT.md#val-rt_exn_is_exit) | `exn -> int` |
| val | [`rt_exn_is_throw`](../sig/CL_SUPPORT.md#val-rt_exn_is_throw) | `exn -> int` |
| val | [`rt_exn_throw_val`](../sig/CL_SUPPORT.md#val-rt_exn_throw_val) | `exn -> ClVal.cl_val` |
| val | [`rt_flush_streams`](../sig/CL_SUPPORT.md#val-rt_flush_streams) | `unit -> unit` |
| val | [`rt_format_val`](../sig/CL_SUPPORT.md#val-rt_format_val) | `ClVal.cl_val -> string` |
| val | [`rt_fresh_token`](../sig/CL_SUPPORT.md#val-rt_fresh_token) | `unit -> int` |
| val | [`rt_fun_guard_ref`](../sig/CL_SUPPORT.md#val-rt_fun_guard_ref) | `ClVal.cl_val -> bool ref` |
| val | [`rt_funcall`](../sig/CL_SUPPORT.md#val-rt_funcall) | `load_hook` |
| val | [`rt_handler_bind`](../sig/CL_SUPPORT.md#val-rt_handler_bind) | `load_hook` |
| val | [`rt_init`](../sig/CL_SUPPORT.md#val-rt_init) | `unit -> unit` |
| val | [`rt_intern_cl`](../sig/CL_SUPPORT.md#val-rt_intern_cl) | `string -> ClVal.cl_val` |
| val | [`rt_intern_in`](../sig/CL_SUPPORT.md#val-rt_intern_in) | `string vector -> ClVal.cl_val` |
| val | [`rt_intern_kw`](../sig/CL_SUPPORT.md#val-rt_intern_kw) | `string -> ClVal.cl_val` |
| val | [`rt_invoke_restart`](../sig/CL_SUPPORT.md#val-rt_invoke_restart) | `load_hook` |
| val | [`rt_load`](../sig/CL_SUPPORT.md#val-rt_load) | `load_hook` |
| val | [`rt_macroexpand`](../sig/CL_SUPPORT.md#val-rt_macroexpand) | `load_hook` |
| val | [`rt_make_bignum`](../sig/CL_SUPPORT.md#val-rt_make_bignum) | `string -> ClVal.cl_val` |
| val | [`rt_make_bitvec`](../sig/CL_SUPPORT.md#val-rt_make_bitvec) | `bool vector -> ClVal.cl_val` |
| val | [`rt_make_complex`](../sig/CL_SUPPORT.md#val-rt_make_complex) | `load_hook` |
| val | [`rt_make_exit_exn`](../sig/CL_SUPPORT.md#val-rt_make_exit_exn) | `ClVal.cl_val vector -> exn` |
| val | [`rt_make_rat`](../sig/CL_SUPPORT.md#val-rt_make_rat) | `load_hook` |
| val | [`rt_make_string`](../sig/CL_SUPPORT.md#val-rt_make_string) | `string -> ClVal.cl_val` |
| val | [`rt_make_throw_exn`](../sig/CL_SUPPORT.md#val-rt_make_throw_exn) | `ClVal.cl_val vector -> exn` |
| val | [`rt_make_uninterned`](../sig/CL_SUPPORT.md#val-rt_make_uninterned) | `string -> ClVal.cl_val` |
| val | [`rt_mv_buf`](../sig/CL_SUPPORT.md#val-rt_mv_buf) | `unit -> ClVal.cl_val array` |
| val | [`rt_mv_capture`](../sig/CL_SUPPORT.md#val-rt_mv_capture) | `eval_hook` |
| val | [`rt_mv_count_ref`](../sig/CL_SUPPORT.md#val-rt_mv_count_ref) | `unit -> int ref` |
| val | [`rt_mv_restore`](../sig/CL_SUPPORT.md#val-rt_mv_restore) | `eval_hook` |
| val | [`rt_mv_save`](../sig/CL_SUPPORT.md#val-rt_mv_save) | `eval_hook` |
| val | [`rt_num_add`](../sig/CL_SUPPORT.md#val-rt_num_add) | `load_hook` |
| val | [`rt_num_div`](../sig/CL_SUPPORT.md#val-rt_num_div) | `load_hook` |
| val | [`rt_num_eq`](../sig/CL_SUPPORT.md#val-rt_num_eq) | `ClVal.cl_val vector -> bool` |
| val | [`rt_num_ge`](../sig/CL_SUPPORT.md#val-rt_num_ge) | `ClVal.cl_val vector -> bool` |
| val | [`rt_num_gt`](../sig/CL_SUPPORT.md#val-rt_num_gt) | `ClVal.cl_val vector -> bool` |
| val | [`rt_num_le`](../sig/CL_SUPPORT.md#val-rt_num_le) | `ClVal.cl_val vector -> bool` |
| val | [`rt_num_lt`](../sig/CL_SUPPORT.md#val-rt_num_lt) | `ClVal.cl_val vector -> bool` |
| val | [`rt_num_mul`](../sig/CL_SUPPORT.md#val-rt_num_mul) | `load_hook` |
| val | [`rt_num_sub`](../sig/CL_SUPPORT.md#val-rt_num_sub) | `load_hook` |
| val | [`rt_obj_id`](../sig/CL_SUPPORT.md#val-rt_obj_id) | `ClVal.cl_val -> int` |
| val | [`rt_parse_namestring`](../sig/CL_SUPPORT.md#val-rt_parse_namestring) | `string -> ClVal.cl_val` |
| val | [`rt_prim_call`](../sig/CL_SUPPORT.md#val-rt_prim_call) | `load_hook` |
| val | [`rt_print_val`](../sig/CL_SUPPORT.md#val-rt_print_val) | `eval_hook` |
| val | [`rt_progv`](../sig/CL_SUPPORT.md#val-rt_progv) | `load_hook` |
| val | [`rt_raise_expired_exit`](../sig/CL_SUPPORT.md#val-rt_raise_expired_exit) | `string -> ClVal.cl_val` |
| val | [`rt_read_eval`](../sig/CL_SUPPORT.md#val-rt_read_eval) | `eval_hook` |
| val | [`rt_real_tag`](../sig/CL_SUPPORT.md#val-rt_real_tag) | `ClVal.cl_real -> int` |
| val | [`rt_register_subsys`](../sig/CL_SUPPORT.md#val-rt_register_subsys) | `load_hook` |
| val | [`rt_restart_bind`](../sig/CL_SUPPORT.md#val-rt_restart_bind) | `load_hook` |
| val | [`rt_set_sym_fun`](../sig/CL_SUPPORT.md#val-rt_set_sym_fun) | `load_hook` |
| val | [`rt_set_sym_setf_fun`](../sig/CL_SUPPORT.md#val-rt_set_sym_setf_fun) | `load_hook` |
| val | [`rt_set_sym_val`](../sig/CL_SUPPORT.md#val-rt_set_sym_val) | `load_hook` |
| val | [`rt_setf_fun_guard_ref`](../sig/CL_SUPPORT.md#val-rt_setf_fun_guard_ref) | `ClVal.cl_val -> bool ref` |
| val | [`rt_signal`](../sig/CL_SUPPORT.md#val-rt_signal) | `eval_hook` |
| val | [`rt_spec_mark`](../sig/CL_SUPPORT.md#val-rt_spec_mark) | `unit -> int` |
| val | [`rt_spec_push`](../sig/CL_SUPPORT.md#val-rt_spec_push) | `load_hook` |
| val | [`rt_spec_unwind`](../sig/CL_SUPPORT.md#val-rt_spec_unwind) | `int -> unit` |
| val | [`rt_subtypep`](../sig/CL_SUPPORT.md#val-rt_subtypep) | `load_hook` |
| val | [`rt_sxhash`](../sig/CL_SUPPORT.md#val-rt_sxhash) | `ClVal.cl_val -> int` |
| val | [`rt_sym_fun`](../sig/CL_SUPPORT.md#val-rt_sym_fun) | `eval_hook` |
| val | [`rt_sym_setf_fun`](../sig/CL_SUPPORT.md#val-rt_sym_setf_fun) | `eval_hook` |
| val | [`rt_sym_val`](../sig/CL_SUPPORT.md#val-rt_sym_val) | `eval_hook` |
| val | [`rt_sym_val_ref`](../sig/CL_SUPPORT.md#val-rt_sym_val_ref) | `ClVal.cl_val -> ClVal.cl_val ref` |
| val | [`rt_type_of`](../sig/CL_SUPPORT.md#val-rt_type_of) | `eval_hook` |
| val | [`rt_typep`](../sig/CL_SUPPORT.md#val-rt_typep) | `ClVal.cl_val vector -> bool` |
| val | [`rt_val_tag`](../sig/CL_SUPPORT.md#val-rt_val_tag) | `ClVal.cl_val -> int` |
| val | [`rt_values_list`](../sig/CL_SUPPORT.md#val-rt_values_list) | `eval_hook` |
| val | [`rt_values_vec`](../sig/CL_SUPPORT.md#val-rt_values_vec) | `load_hook` |

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_support.sml; do not edit.</sub>
