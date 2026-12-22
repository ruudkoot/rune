(* Flat monomorphic runtime support ABI for compiled `rscheme` bytecode
   units (`bin/rscheme.support.layer`; docs/plans/language/scheme.md, D7,
   D19-D22, M7, M10).

   Every `rt_*` function in this ABI takes a single non-tuple monomorphic
   argument and returns a single non-tuple monomorphic result so Rune's
   `Workers` pass never alters cross-unit call arities between `-O0`, `-O1`,
   and `-O2`.

   Mutable eval/load dispatch hooks (`evalCpsHook`, `loadCpsHook`, `envHook`,
   `interactionEnvHook`) are initialized to error stubs and bound at startup
   by `ScmEvalBridge` (`M10`) when `bin/rscheme.eval.layer` is linked.

   Area: Compiler and languages *)
signature SCM_SUPPORT =
sig
  (* ---- Mutable eval/load dispatch hooks (`M10`) ---- *)

  (* Callback type for runtime `eval` CPS dispatch. *)
  type eval_cps_hook = ScmVal.scm_val vector -> unit

  (* Callback type for runtime `load` CPS dispatch. *)
  type load_cps_hook = ScmVal.scm_val vector -> unit

  (* Callback type for runtime `environment` specifier lookup. *)
  type env_hook = ScmVal.scm_val vector -> ScmVal.scm_val

  (* Callback type for runtime `interaction-environment` lookup. *)
  type interaction_env_hook = unit -> ScmVal.scm_val

  (* Hook cell for CPS `eval` (`!evalCpsHook vec`) once the eval layer is linked. *)
  val evalCpsHook : eval_cps_hook ref

  (* Hook cell for CPS `load` (`!loadCpsHook vec`) once the eval layer is linked. *)
  val loadCpsHook : load_cps_hook ref

  (* Hook cell for `environment` (`!envHook vec`) once the eval layer is linked. *)
  val envHook : env_hook ref

  (* Hook cell for `interaction-environment` (`!interactionEnvHook ()`). *)
  val interactionEnvHook : interaction_env_hook ref

  (* ---- Lifecycle & error-flag bailout (`D19`) ---- *)

  (* `rt_init ()` resets control state and standard ports at program startup. *)
  val rt_init : unit -> unit

  (* `rt_err_flag ()` reads the direct-style error bailout flag. *)
  val rt_err_flag : unit -> bool

  (* `rt_err_flag_ref ()` is the flag's cell, which a unit fetches once and
     then reads directly (mid-proposals M7). *)
  val rt_err_flag_ref : unit -> bool ref

  (* `rt_err_val ()` reads the pending Scheme error condition object. *)
  val rt_err_val : unit -> ScmVal.scm_val

  (* `rt_set_err v` sets the pending error object `v` and marks `errFlag`. *)
  val rt_set_err : ScmVal.scm_val -> unit

  (* `rt_clear_err ()` clears the direct-style error bailout flag and payload. *)
  val rt_clear_err : unit -> unit

  (* `rt_raise_err msg` sets a generic runtime error condition from `msg`. *)
  val rt_raise_err : string -> unit

  (* ---- Multiple-value side-buffer ---- *)

  (* `rt_mv_count_ref ()` returns the mutable `mvCount` reference cell. *)
  val rt_mv_count_ref : unit -> int ref

  (* `rt_mv_buf ()` returns the global `mvBuf` array. *)
  val rt_mv_buf : unit -> ScmVal.scm_val array

  (* `rt_values_vec vec` stores `vec` into `(mvCount, mvBuf)` and returns primary. *)
  val rt_values_vec : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_mv_save primary` snapshots active return values into an opaque carrier. *)
  val rt_mv_save : ScmVal.scm_val -> ScmVal.scm_val

  (* `rt_mv_restore carrier` restores return values from `carrier` and returns primary. *)
  val rt_mv_restore : ScmVal.scm_val -> ScmVal.scm_val

  (* ---- Value & literal construction helpers ---- *)

  (* `rt_intern_sym s` interns symbol name `s` and returns its canonical `Sym`. *)
  val rt_intern_sym : string -> ScmVal.scm_val

  (* `rt_sym_name v` returns the string name of symbol `v`. *)
  val rt_sym_name : ScmVal.scm_val -> string

  (* `rt_sym_id v` returns the unique interned ID of symbol `v`. *)
  val rt_sym_id : ScmVal.scm_val -> int

  (* `rt_make_str s` decodes UTF-8 `s` into a mutable Scheme string. *)
  val rt_make_str : string -> ScmVal.scm_val

  (* `rt_make_imm_str s` decodes UTF-8 `s` into an immutable literal string. *)
  val rt_make_imm_str : string -> ScmVal.scm_val

  (* `rt_str_to_utf8 v` encodes Scheme string `v` back to a UTF-8 SML string. *)
  val rt_str_to_utf8 : ScmVal.scm_val -> string

  (* `rt_make_bytevec vec` constructs a mutable Scheme bytevector copying `vec`. *)
  val rt_make_bytevec : Word8Vector.vector -> ScmVal.scm_val

  (* `rt_make_big s` parses decimal bignum literal `s` into a `Fix` or `Big`. *)
  val rt_make_big : string -> ScmVal.scm_val

  (* `rt_make_rat vec` builds a reduced exact rational from `#[num, den]`. *)
  val rt_make_rat : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_make_comp vec` builds a complex number from `#[re, im]`. *)
  val rt_make_comp : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_eqv vec` implements Scheme `eqv?` on `#[a, b]`. *)
  val rt_eqv : ScmVal.scm_val vector -> bool

  (* `rt_equal vec` implements cycle-safe Scheme `equal?` on `#[a, b]`. *)
  val rt_equal : ScmVal.scm_val vector -> bool

  (* `rt_lazy_obj_id v` returns the GC-safe monotonic lazy object ID of `v`. *)
  val rt_lazy_obj_id : ScmVal.scm_val -> int

  (* ---- Numeric slow-path & conversion ABI ---- *)

  (* `rt_num_add vec` adds all elements of `vec`. *)
  val rt_num_add : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_num_sub vec` negates or subtracts elements of `vec`. *)
  val rt_num_sub : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_num_mul vec` multiplies all elements of `vec`. *)
  val rt_num_mul : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_num_div vec` computes reciprocal or quotient over `vec`. *)
  val rt_num_div : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_num_eq vec` tests chain numeric equality `=` over `vec`. *)
  val rt_num_eq : ScmVal.scm_val vector -> bool

  (* `rt_num_lt vec` tests strictly increasing `<` over `vec`. *)
  val rt_num_lt : ScmVal.scm_val vector -> bool

  (* `rt_num_gt vec` tests strictly decreasing `>` over `vec`. *)
  val rt_num_gt : ScmVal.scm_val vector -> bool

  (* `rt_num_le vec` tests non-decreasing `<=` over `vec`. *)
  val rt_num_le : ScmVal.scm_val vector -> bool

  (* `rt_num_ge vec` tests non-increasing `>=` over `vec`. *)
  val rt_num_ge : ScmVal.scm_val vector -> bool

  (* `rt_num_to_string vec` runs `number->string` on `#[z]` or `#[z, radix]`. *)
  val rt_num_to_string : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_string_to_num vec` runs `string->number` on `#[s]` or `#[s, radix]`. *)
  val rt_string_to_num : ScmVal.scm_val vector -> ScmVal.scm_val

  (* ---- CPS control, continuations, exceptions, parameters & promises ---- *)

  (* `rt_reify_cont k` captures `k` and current dynamic chains into a `Cont`. *)
  val rt_reify_cont : (ScmVal.scm_val -> unit) -> ScmVal.scm_val

  (* `rt_invoke_cont vec` invokes continuation with `#[cont, arg]`. *)
  val rt_invoke_cont : ScmVal.scm_val vector -> unit

  (* `rt_dynamic_wind vec` runs `dynamic-wind` on `#[k, before, thunk, after]`. *)
  val rt_dynamic_wind : ScmVal.scm_val vector -> unit

  (* `rt_with_exn_handler vec` runs `with-exception-handler` on `#[k, h, thunk]`. *)
  val rt_with_exn_handler : ScmVal.scm_val vector -> unit

  (* `rt_raise vec` raises a non-continuable exception from `#[k, obj]`. *)
  val rt_raise : ScmVal.scm_val vector -> unit

  (* `rt_raise_continuable vec` raises a continuable exception from `#[k, obj]`. *)
  val rt_raise_continuable : ScmVal.scm_val vector -> unit

  (* `rt_apply_cps vec` applies a procedure or continuation via `#[k, fn, args...]`. *)
  val rt_apply_cps : ScmVal.scm_val vector -> unit

  (* `rt_force_cps vec` forces a promise via `#[k, promise]`. *)
  val rt_force_cps : ScmVal.scm_val vector -> unit

  (* `rt_param_make vec` creates a parameter object via `#[k, init, conv?]`. *)
  val rt_param_make : ScmVal.scm_val vector -> unit

  (* `rt_param_ref p` reads the current dynamic binding of parameter `p`. *)
  val rt_param_ref : ScmVal.scm_val -> ScmVal.scm_val

  (* `rt_param_set vec` updates parameter value via `#[k, p, val]`. *)
  val rt_param_set : ScmVal.scm_val vector -> unit

  (* `rt_parameterize vec` dynamically binds pairs and calls thunk via `#[k, thunk, p, v, ...]`. *)
  val rt_parameterize : ScmVal.scm_val vector -> unit

  (* ---- General primitive dispatch, I/O & process exit ---- *)

  (* `rt_prim_call vec` dispatches direct primitive `#[name, args...]`. *)
  val rt_prim_call : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_prim_cps vec` dispatches CPS primitive `#[k, name, args...]`. *)
  val rt_prim_cps : ScmVal.scm_val vector -> unit

  (* `rt_write_val v` writes `v` in `write` mode to current output port. *)
  val rt_write_val : ScmVal.scm_val -> unit

  (* `rt_display_val v` writes `v` in `display` mode to current output port. *)
  val rt_display_val : ScmVal.scm_val -> unit

  (* `rt_format_val v` formats `v` as a `write`-mode string. *)
  val rt_format_val : ScmVal.scm_val -> string

  (* `rt_flush_ports ()` flushes `current-output-port` and `current-error-port`. *)
  val rt_flush_ports : unit -> unit

  (* `rt_exit v` flushes ports and exits the process with status derived from `v`. *)
  val rt_exit : ScmVal.scm_val -> unit

  (* ---- Eval / load bridge entrypoints (`M10`) ---- *)

  (* `rt_eval_cps vec` invokes `!evalCpsHook vec` for runtime `eval`. *)
  val rt_eval_cps : ScmVal.scm_val vector -> unit

  (* `rt_load_cps vec` invokes `!loadCpsHook vec` for runtime `load`. *)
  val rt_load_cps : ScmVal.scm_val vector -> unit

  (* `rt_environment vec` invokes `!envHook vec` for `environment`. *)
  val rt_environment : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `rt_interaction_environment ()` invokes `!interactionEnvHook ()`. *)
  val rt_interaction_environment : unit -> ScmVal.scm_val
end
