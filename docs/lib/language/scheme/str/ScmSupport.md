# structure ScmSupport

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ScmSupport**

|  |  |
| --- | --- |
| Signature | [`SCM_SUPPORT`](../sig/SCM_SUPPORT.md) |
| Status | required |
| Members | 67 |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_support.sml](../../../../../lib/language/scheme/runtime/scm_support.sml) |

## Synopsis

```sml
structure ScmSupport :> SCM_SUPPORT
```

## Members

What each means is on [`SCM_SUPPORT`](../sig/SCM_SUPPORT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`env_hook`](../sig/SCM_SUPPORT.md#type-env_hook) | `ScmVal.scm_val vector -> ScmVal.scm_val` |
| type | [`eval_cps_hook`](../sig/SCM_SUPPORT.md#type-eval_cps_hook) | `ScmVal.scm_val vector -> unit` |
| type | [`interaction_env_hook`](../sig/SCM_SUPPORT.md#type-interaction_env_hook) | `unit -> ScmVal.scm_val` |
| type | [`load_cps_hook`](../sig/SCM_SUPPORT.md#type-load_cps_hook) | `ScmVal.scm_val vector -> unit` |
| val | [`envHook`](../sig/SCM_SUPPORT.md#val-envhook) | `env_hook ref` |
| val | [`evalCpsHook`](../sig/SCM_SUPPORT.md#val-evalcpshook) | `eval_cps_hook ref` |
| val | [`interactionEnvHook`](../sig/SCM_SUPPORT.md#val-interactionenvhook) | `interaction_env_hook ref` |
| val | [`loadCpsHook`](../sig/SCM_SUPPORT.md#val-loadcpshook) | `eval_cps_hook ref` |
| val | [`rt_apply_cps`](../sig/SCM_SUPPORT.md#val-rt_apply_cps) | `eval_cps_hook` |
| val | [`rt_clear_err`](../sig/SCM_SUPPORT.md#val-rt_clear_err) | `unit -> unit` |
| val | [`rt_display_val`](../sig/SCM_SUPPORT.md#val-rt_display_val) | `ScmVal.scm_val -> unit` |
| val | [`rt_dynamic_wind`](../sig/SCM_SUPPORT.md#val-rt_dynamic_wind) | `eval_cps_hook` |
| val | [`rt_environment`](../sig/SCM_SUPPORT.md#val-rt_environment) | `env_hook` |
| val | [`rt_equal`](../sig/SCM_SUPPORT.md#val-rt_equal) | `ScmVal.scm_val vector -> bool` |
| val | [`rt_eqv`](../sig/SCM_SUPPORT.md#val-rt_eqv) | `ScmVal.scm_val vector -> bool` |
| val | [`rt_err_flag`](../sig/SCM_SUPPORT.md#val-rt_err_flag) | `unit -> bool` |
| val | [`rt_err_flag_ref`](../sig/SCM_SUPPORT.md#val-rt_err_flag_ref) | `unit -> bool ref` |
| val | [`rt_err_val`](../sig/SCM_SUPPORT.md#val-rt_err_val) | `interaction_env_hook` |
| val | [`rt_eval_cps`](../sig/SCM_SUPPORT.md#val-rt_eval_cps) | `eval_cps_hook` |
| val | [`rt_exit`](../sig/SCM_SUPPORT.md#val-rt_exit) | `ScmVal.scm_val -> unit` |
| val | [`rt_flush_ports`](../sig/SCM_SUPPORT.md#val-rt_flush_ports) | `unit -> unit` |
| val | [`rt_force_cps`](../sig/SCM_SUPPORT.md#val-rt_force_cps) | `eval_cps_hook` |
| val | [`rt_format_val`](../sig/SCM_SUPPORT.md#val-rt_format_val) | `ScmVal.scm_val -> string` |
| val | [`rt_init`](../sig/SCM_SUPPORT.md#val-rt_init) | `unit -> unit` |
| val | [`rt_interaction_environment`](../sig/SCM_SUPPORT.md#val-rt_interaction_environment) | `interaction_env_hook` |
| val | [`rt_intern_sym`](../sig/SCM_SUPPORT.md#val-rt_intern_sym) | `string -> ScmVal.scm_val` |
| val | [`rt_invoke_cont`](../sig/SCM_SUPPORT.md#val-rt_invoke_cont) | `eval_cps_hook` |
| val | [`rt_lazy_obj_id`](../sig/SCM_SUPPORT.md#val-rt_lazy_obj_id) | `ScmVal.scm_val -> int` |
| val | [`rt_load_cps`](../sig/SCM_SUPPORT.md#val-rt_load_cps) | `eval_cps_hook` |
| val | [`rt_make_big`](../sig/SCM_SUPPORT.md#val-rt_make_big) | `string -> ScmVal.scm_val` |
| val | [`rt_make_bytevec`](../sig/SCM_SUPPORT.md#val-rt_make_bytevec) | `Word8Vector.vector -> ScmVal.scm_val` |
| val | [`rt_make_comp`](../sig/SCM_SUPPORT.md#val-rt_make_comp) | `env_hook` |
| val | [`rt_make_imm_str`](../sig/SCM_SUPPORT.md#val-rt_make_imm_str) | `string -> ScmVal.scm_val` |
| val | [`rt_make_rat`](../sig/SCM_SUPPORT.md#val-rt_make_rat) | `env_hook` |
| val | [`rt_make_str`](../sig/SCM_SUPPORT.md#val-rt_make_str) | `string -> ScmVal.scm_val` |
| val | [`rt_mv_buf`](../sig/SCM_SUPPORT.md#val-rt_mv_buf) | `unit -> ScmVal.scm_val array` |
| val | [`rt_mv_count_ref`](../sig/SCM_SUPPORT.md#val-rt_mv_count_ref) | `unit -> int ref` |
| val | [`rt_mv_restore`](../sig/SCM_SUPPORT.md#val-rt_mv_restore) | `ScmVal.scm_val -> ScmVal.scm_val` |
| val | [`rt_mv_save`](../sig/SCM_SUPPORT.md#val-rt_mv_save) | `ScmVal.scm_val -> ScmVal.scm_val` |
| val | [`rt_num_add`](../sig/SCM_SUPPORT.md#val-rt_num_add) | `env_hook` |
| val | [`rt_num_div`](../sig/SCM_SUPPORT.md#val-rt_num_div) | `env_hook` |
| val | [`rt_num_eq`](../sig/SCM_SUPPORT.md#val-rt_num_eq) | `ScmVal.scm_val vector -> bool` |
| val | [`rt_num_ge`](../sig/SCM_SUPPORT.md#val-rt_num_ge) | `ScmVal.scm_val vector -> bool` |
| val | [`rt_num_gt`](../sig/SCM_SUPPORT.md#val-rt_num_gt) | `ScmVal.scm_val vector -> bool` |
| val | [`rt_num_le`](../sig/SCM_SUPPORT.md#val-rt_num_le) | `ScmVal.scm_val vector -> bool` |
| val | [`rt_num_lt`](../sig/SCM_SUPPORT.md#val-rt_num_lt) | `ScmVal.scm_val vector -> bool` |
| val | [`rt_num_mul`](../sig/SCM_SUPPORT.md#val-rt_num_mul) | `env_hook` |
| val | [`rt_num_sub`](../sig/SCM_SUPPORT.md#val-rt_num_sub) | `env_hook` |
| val | [`rt_num_to_string`](../sig/SCM_SUPPORT.md#val-rt_num_to_string) | `env_hook` |
| val | [`rt_param_make`](../sig/SCM_SUPPORT.md#val-rt_param_make) | `eval_cps_hook` |
| val | [`rt_param_ref`](../sig/SCM_SUPPORT.md#val-rt_param_ref) | `ScmVal.scm_val -> ScmVal.scm_val` |
| val | [`rt_param_set`](../sig/SCM_SUPPORT.md#val-rt_param_set) | `eval_cps_hook` |
| val | [`rt_parameterize`](../sig/SCM_SUPPORT.md#val-rt_parameterize) | `eval_cps_hook` |
| val | [`rt_prim_call`](../sig/SCM_SUPPORT.md#val-rt_prim_call) | `env_hook` |
| val | [`rt_prim_cps`](../sig/SCM_SUPPORT.md#val-rt_prim_cps) | `eval_cps_hook` |
| val | [`rt_raise`](../sig/SCM_SUPPORT.md#val-rt_raise) | `eval_cps_hook` |
| val | [`rt_raise_continuable`](../sig/SCM_SUPPORT.md#val-rt_raise_continuable) | `eval_cps_hook` |
| val | [`rt_raise_err`](../sig/SCM_SUPPORT.md#val-rt_raise_err) | `string -> unit` |
| val | [`rt_reify_cont`](../sig/SCM_SUPPORT.md#val-rt_reify_cont) | `(ScmVal.scm_val -> unit) -> ScmVal.scm_val` |
| val | [`rt_set_err`](../sig/SCM_SUPPORT.md#val-rt_set_err) | `ScmVal.scm_val -> unit` |
| val | [`rt_str_to_utf8`](../sig/SCM_SUPPORT.md#val-rt_str_to_utf8) | `ScmVal.scm_val -> string` |
| val | [`rt_string_to_num`](../sig/SCM_SUPPORT.md#val-rt_string_to_num) | `env_hook` |
| val | [`rt_sym_id`](../sig/SCM_SUPPORT.md#val-rt_sym_id) | `ScmVal.scm_val -> int` |
| val | [`rt_sym_name`](../sig/SCM_SUPPORT.md#val-rt_sym_name) | `ScmVal.scm_val -> string` |
| val | [`rt_values_vec`](../sig/SCM_SUPPORT.md#val-rt_values_vec) | `env_hook` |
| val | [`rt_with_exn_handler`](../sig/SCM_SUPPORT.md#val-rt_with_exn_handler) | `eval_cps_hook` |
| val | [`rt_write_val`](../sig/SCM_SUPPORT.md#val-rt_write_val) | `ScmVal.scm_val -> unit` |

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_support.sml; do not edit.</sub>
