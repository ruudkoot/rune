(* Flat monomorphic runtime support ABI for compiled `rlisp` bytecode
   units (`bin/rlisp.support.layer`; docs/plans/language/lisp.md, D7,
   D19-D22, M7, M10).

   Every `rt_*` function takes a single non-tuple monomorphic argument and
   returns a single non-tuple monomorphic result so Rune's `Workers` pass
   never alters cross-unit call arities between `-O0`, `-O1`, and `-O2`.

   Mutable reverse hooks (`evalHook`, `loadHook`, `compileHook`,
   `compileFileHook`, `macroexpandHook`, `readEvalHook`) are initialized to
   clear error stubs until `ClEvalBridge` (`M10`) binds them when
   `bin/rlisp.eval.layer` is linked.

   Area: Compiler and languages *)
signature CL_SUPPORT =
sig
  (* ---- Mutable eval/compile reverse hooks (`M10`) ---- *)

  (* Callback type for runtime `CL:EVAL`. *)
  type eval_hook = ClVal.cl_val -> ClVal.cl_val

  (* Callback type for runtime `CL:LOAD`. *)
  type load_hook = ClVal.cl_val vector -> ClVal.cl_val

  (* Callback type for runtime `CL:COMPILE`. *)
  type compile_hook = ClVal.cl_val vector -> ClVal.cl_val

  (* Callback type for runtime `CL:COMPILE-FILE`. *)
  type compile_file_hook = ClVal.cl_val vector -> ClVal.cl_val

  (* Callback type for runtime `CL:MACROEXPAND` / `CL:MACROEXPAND-1`. *)
  type macroexpand_hook = ClVal.cl_val vector -> ClVal.cl_val

  (* Callback type for runtime reader `#.` sharp-dot evaluation. *)
  type read_eval_hook = ClVal.cl_val -> ClVal.cl_val

  (* Hook cell for `CL:EVAL` (`!evalHook form`). *)
  val evalHook : eval_hook ref

  (* Hook cell for `CL:LOAD` (`!loadHook vec`). *)
  val loadHook : load_hook ref

  (* Hook cell for `CL:COMPILE` (`!compileHook vec`). *)
  val compileHook : compile_hook ref

  (* Hook cell for `CL:COMPILE-FILE` (`!compileFileHook vec`). *)
  val compileFileHook : compile_file_hook ref

  (* Hook cell for `CL:MACROEXPAND` (`!macroexpandHook vec`). *)
  val macroexpandHook : macroexpand_hook ref

  (* Hook cell for `#.` reader eval (`!readEvalHook form`). *)
  val readEvalHook : read_eval_hook ref

  (* ---- Lifecycle, tags, and multiple-value protocol (`D20`, `D21`) ---- *)

  (* `rt_init ()` resets control state, dynamic trail, and standard streams. *)
  val rt_init : unit -> unit

  (* `rt_val_tag v` returns the alphabetical constructor tag `0..21` of `v`. *)
  val rt_val_tag : ClVal.cl_val -> int

  (* `rt_real_tag r` returns the alphabetical constructor tag `0..4` of `r`. *)
  val rt_real_tag : ClVal.cl_real -> int

  (* `rt_mv_count_ref ()` returns the mutable `mvCount` reference cell. *)
  val rt_mv_count_ref : unit -> int ref

  (* `rt_mv_buf ()` returns the global `mvBuf` array. *)
  val rt_mv_buf : unit -> ClVal.cl_val array

  (* `rt_values_list lst` sets multiple values from Lisp list `lst` and returns primary. *)
  val rt_values_list : ClVal.cl_val -> ClVal.cl_val

  (* `rt_values_vec vec` sets multiple values from vector `vec` and returns primary. *)
  val rt_values_vec : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_mv_capture primary` returns all current return values as a Lisp list and resets `mvCount`. *)
  val rt_mv_capture : ClVal.cl_val -> ClVal.cl_val

  (* `rt_mv_save primary` snapshots active return values into an opaque carrier. *)
  val rt_mv_save : ClVal.cl_val -> ClVal.cl_val

  (* `rt_mv_restore carrier` restores return values from `carrier` and returns primary. *)
  val rt_mv_restore : ClVal.cl_val -> ClVal.cl_val

  (* ---- Symbols, packages, and shallow `SPECIAL` trail (`D22`) ---- *)

  (* `rt_intern_cl name` interns `name` in `COMMON-LISP`. *)
  val rt_intern_cl : string -> ClVal.cl_val

  (* `rt_intern_kw name` interns `name` in `KEYWORD`. *)
  val rt_intern_kw : string -> ClVal.cl_val

  (* `rt_intern_in vec` interns `#[pkgNameStr, symNameStr]` (creating package or raising error). *)
  val rt_intern_in : string vector -> ClVal.cl_val

  (* `rt_make_uninterned name` creates a fresh uninterned symbol named `name`. *)
  val rt_make_uninterned : string -> ClVal.cl_val

  (* `rt_sym_val_ref symVal` returns `ClSym.cellValRef` for direct shallow `SpecRef`/`SpecSet`. *)
  val rt_sym_val_ref : ClVal.cl_val -> ClVal.cl_val ref

  (* `rt_sym_val symVal` reads `symVal`'s dynamic value or signals `UNBOUND-VARIABLE`. *)
  val rt_sym_val : ClVal.cl_val -> ClVal.cl_val

  (* `rt_set_sym_val vec` assigns `#[symVal, newVal]` checking constantness. *)
  val rt_set_sym_val : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_sym_fun symVal` reads `symVal`'s function binding or signals `UNDEFINED-FUNCTION`. *)
  val rt_sym_fun : ClVal.cl_val -> ClVal.cl_val

  (* `rt_set_sym_fun vec` binds `#[symVal, fnVal]` in the function namespace. *)
  val rt_set_sym_fun : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_sym_setf_fun symVal` reads `(SETF symVal)` function binding or signals `UNDEFINED-FUNCTION`. *)
  val rt_sym_setf_fun : ClVal.cl_val -> ClVal.cl_val

  (* `rt_set_sym_setf_fun vec` binds `#[symVal, fnVal]` in the `(SETF ...)` function namespace. *)
  val rt_set_sym_setf_fun : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_fun_guard_ref symVal` returns the direct-call validity ref for `symVal`. *)
  val rt_fun_guard_ref : ClVal.cl_val -> bool ref

  (* `rt_setf_fun_guard_ref symVal` returns the direct-call validity ref for `(SETF symVal)`. *)
  val rt_setf_fun_guard_ref : ClVal.cl_val -> bool ref

  (* `rt_spec_mark ()` returns the current dynamic unwind trail depth mark. *)
  val rt_spec_mark : unit -> int

  (* `rt_spec_push vec` pushes dynamic binding `#[symVal, newVal]` onto the unwind trail. *)
  val rt_spec_push : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_spec_unwind mark` unwinds the dynamic `SPECIAL` trail back to `mark`. *)
  val rt_spec_unwind : int -> unit

  (* `rt_progv vec` executes `PROGV` on `#[symsList, valsList, thunkFun]`. *)
  val rt_progv : ClVal.cl_val vector -> ClVal.cl_val

  (* ---- Direct-style control, exits, catch/throw, and conditions (`D19`) ---- *)

  (* `rt_fresh_token ()` allocates a unique dynamic exit/catch token. *)
  val rt_fresh_token : unit -> int

  (* `rt_make_exit_exn vec` builds `ClControl.ClExit (tok, val)` from `#[Fixnum tok, val]`. *)
  val rt_make_exit_exn : ClVal.cl_val vector -> exn

  (* `rt_exn_is_exit ex` returns the token if `ex` is `ClExit`, else `~1`. *)
  val rt_exn_is_exit : exn -> int

  (* `rt_exn_exit_val ex` extracts the value from `ClExit` (else `Nil`). *)
  val rt_exn_exit_val : exn -> ClVal.cl_val

  (* `rt_raise_expired_exit msg` signals `CONTROL-ERROR` on an expired `BLOCK`/`TAGBODY`. *)
  val rt_raise_expired_exit : string -> ClVal.cl_val

  (* `rt_catch_push tag` pushes a `CATCH` tag frame and returns its token. *)
  val rt_catch_push : ClVal.cl_val -> int

  (* `rt_catch_pop tok` pops `CATCH` frames down to `tok`. *)
  val rt_catch_pop : int -> unit

  (* `rt_make_throw_exn vec` resolves `#[tag, val]` on `catchStack` and builds `ClThrow`. *)
  val rt_make_throw_exn : ClVal.cl_val vector -> exn

  (* `rt_exn_is_throw ex` returns the token if `ex` is `ClThrow`, else `~1`. *)
  val rt_exn_is_throw : exn -> int

  (* `rt_exn_throw_val ex` extracts the value from `ClThrow` (else `Nil`). *)
  val rt_exn_throw_val : exn -> ClVal.cl_val

  (* `rt_handler_bind vec` executes `HANDLER-BIND` on `#[pairsList, thunkFun]`. *)
  val rt_handler_bind : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_restart_bind vec` executes `RESTART-BIND` on `#[specsList, thunkFun]`. *)
  val rt_restart_bind : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_signal condVal` signals `condVal` non-unwinding on the live stack. *)
  val rt_signal : ClVal.cl_val -> ClVal.cl_val

  (* `rt_error condVal` signals `condVal` and enters debugger or raises `ClCondition`. *)
  val rt_error : ClVal.cl_val -> ClVal.cl_val

  (* `rt_invoke_restart vec` invokes restart `#[designator, arg0, ...]`. *)
  val rt_invoke_restart : ClVal.cl_val vector -> ClVal.cl_val

  (* ---- Function application, literals, equality, primitives & I/O ---- *)

  (* `rt_funcall vec` calls `#[fnVal, arg0, ...]`. *)
  val rt_funcall : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_apply vec` applies `#[fnVal, arg0, ..., argList]`. *)
  val rt_apply : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_prim_call vec` dispatches `#[primNameStrOrSym, arg0, ...]`. *)
  val rt_prim_call : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_make_bignum s` parses decimal bignum literal `s` into `Fixnum` or `Bignum`. *)
  val rt_make_bignum : string -> ClVal.cl_val

  (* `rt_make_rat vec` builds a canonical rational from `#[num, den]`. *)
  val rt_make_rat : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_make_complex vec` builds a canonical complex number from `#[re, im]`. *)
  val rt_make_complex : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_make_string s` decodes UTF-8 `s` into a mutable CL string. *)
  val rt_make_string : string -> ClVal.cl_val

  (* `rt_make_bitvec vec` constructs a packed `BIT-VECTOR` from `vec`. *)
  val rt_make_bitvec : bool vector -> ClVal.cl_val

  (* `rt_parse_namestring s` parses physical/logical namestring `s` into a pathname. *)
  val rt_parse_namestring : string -> ClVal.cl_val

  (* `rt_eq vec` tests `CL:EQ` on `#[a, b]`. *)
  val rt_eq : ClVal.cl_val vector -> bool

  (* `rt_eql vec` tests `CL:EQL` on `#[a, b]`. *)
  val rt_eql : ClVal.cl_val vector -> bool

  (* `rt_equal vec` tests cycle-safe `CL:EQUAL` on `#[a, b]`. *)
  val rt_equal : ClVal.cl_val vector -> bool

  (* `rt_equalp vec` tests cycle-safe `CL:EQUALP` on `#[a, b]`. *)
  val rt_equalp : ClVal.cl_val vector -> bool

  (* `rt_obj_id v` returns the GC-safe monotonic lazy object ID of `v`. *)
  val rt_obj_id : ClVal.cl_val -> int

  (* `rt_sxhash v` returns the deterministic `CL:SXHASH` of `v`. *)
  val rt_sxhash : ClVal.cl_val -> int

  (* `rt_num_add vec` adds all numbers in `vec`. *)
  val rt_num_add : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_num_sub vec` negates or subtracts numbers in `vec`. *)
  val rt_num_sub : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_num_mul vec` multiplies all numbers in `vec`. *)
  val rt_num_mul : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_num_div vec` computes reciprocal or quotient over `vec`. *)
  val rt_num_div : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_num_eq vec` tests `CL:=` over `vec`. *)
  val rt_num_eq : ClVal.cl_val vector -> bool

  (* `rt_num_lt vec` tests `CL:<` over `vec`. *)
  val rt_num_lt : ClVal.cl_val vector -> bool

  (* `rt_num_gt vec` tests `CL:>` over `vec`. *)
  val rt_num_gt : ClVal.cl_val vector -> bool

  (* `rt_num_le vec` tests `CL:<=` over `vec`. *)
  val rt_num_le : ClVal.cl_val vector -> bool

  (* `rt_num_ge vec` tests `CL:>=` over `vec`. *)
  val rt_num_ge : ClVal.cl_val vector -> bool

  (* `rt_typep vec` tests `CL:TYPEP` on `#[obj, typeSpec]`. *)
  val rt_typep : ClVal.cl_val vector -> bool

  (* `rt_subtypep vec` tests `CL:SUBTYPEP` on `#[t1, t2]`, setting 2 values. *)
  val rt_subtypep : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_type_of v` returns `CL:TYPE-OF` for `v`. *)
  val rt_type_of : ClVal.cl_val -> ClVal.cl_val

  (* `rt_coerce vec` runs `CL:COERCE` on `#[obj, targetType]`. *)
  val rt_coerce : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_format_val v` formats `v` using `ClStream.formatSimple`. *)
  val rt_format_val : ClVal.cl_val -> string

  (* `rt_print_val v` prints `v` to `*STANDARD-OUTPUT*` and returns `v`. *)
  val rt_print_val : ClVal.cl_val -> ClVal.cl_val

  (* `rt_flush_streams ()` flushes standard output and error streams. *)
  val rt_flush_streams : unit -> unit

  (* `rt_exit v` flushes streams and exits with code derived from `v`. *)
  val rt_exit : ClVal.cl_val -> unit

  (* ---- Eval / compile / macroexpand reverse-hook entrypoints (`M10`) ---- *)

  (* `rt_eval form` invokes `!evalHook form`. *)
  val rt_eval : ClVal.cl_val -> ClVal.cl_val

  (* `rt_load vec` invokes `!loadHook vec`. *)
  val rt_load : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_compile vec` invokes `!compileHook vec`. *)
  val rt_compile : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_compile_file vec` invokes `!compileFileHook vec`. *)
  val rt_compile_file : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_macroexpand vec` invokes `!macroexpandHook vec`. *)
  val rt_macroexpand : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_read_eval form` invokes `!readEvalHook form`. *)
  val rt_read_eval : ClVal.cl_val -> ClVal.cl_val

  (* ---- Lazy subsystem initialization (`M4`) ---- *)

  (* `rt_register_subsys vec` registers lazy initializer closure in `vec`
     (`#[id, fnVal]`) for subsystem `id`. *)
  val rt_register_subsys : ClVal.cl_val vector -> ClVal.cl_val

  (* `rt_ensure_subsystems mask` initializes subsystems selected by `mask` bits
     and their dependencies in canonical order. *)
  val rt_ensure_subsystems : int -> unit

  (* `rt_ensure_all_subsystems ()` initializes all registered subsystems in
     canonical order. *)
  val rt_ensure_all_subsystems : unit -> unit

  (* ---- Fast CLOS runtime ABI entrypoints (`M6`) ---- *)

  (* `rt_clos_pic_id_ref ()` returns the staged PIC4 cache id ref for `rt_clos_pic4_1`/`2`. *)
  val rt_clos_pic_id_ref : unit -> int ref

  (* `rt_clos_arg1_ref ()` returns the staged first-argument ref for `rt_clos_pic4_2`. *)
  val rt_clos_arg1_ref : unit -> ClVal.cl_val ref

  (* `rt_clos_pic4_1 a0` dispatches a 1-arg generic function using `rt_clos_pic_id_ref`. *)
  val rt_clos_pic4_1 : ClVal.cl_val -> ClVal.cl_val

  (* `rt_clos_pic4_2 a1` dispatches a 2-arg generic function using `rt_clos_pic_id_ref` and `rt_clos_arg1_ref`. *)
  val rt_clos_pic4_2 : ClVal.cl_val -> ClVal.cl_val

  (* `rt_clos_slots inst` returns the backing slot array of CLOS instance `inst`. *)
  val rt_clos_slots : ClVal.cl_val -> ClVal.cl_val array

  (* `rt_clos_slot_idx_ref ()` returns the staged slot index ref for `rt_clos_slot_ref`/`set`. *)
  val rt_clos_slot_idx_ref : unit -> int ref

  (* `rt_clos_slot_val_ref ()` returns the staged value/fallback ref for `rt_clos_slot_ref`/`set`. *)
  val rt_clos_slot_val_ref : unit -> ClVal.cl_val ref

  (* `rt_clos_slot_ref inst` reads staged slot index or returns staged fallback if unbound. *)
  val rt_clos_slot_ref : ClVal.cl_val -> ClVal.cl_val

  (* `rt_clos_slot_set inst` writes staged value to staged slot index of `inst`. *)
  val rt_clos_slot_set : ClVal.cl_val -> ClVal.cl_val

  (* `rt_clos_ensure_current inst` migrates `inst` if obsolete and returns its wrapper id. *)
  val rt_clos_ensure_current : ClVal.cl_val -> int

  (* `rt_clos_instance_class inst` ensures `inst` is current and returns its class metaobject. *)
  val rt_clos_instance_class : ClVal.cl_val -> ClVal.cl_val

  (* `rt_clos_funcallable_fn clos` returns the installed `cl_fun` value of `clos`. *)
  val rt_clos_funcallable_fn : ClVal.cl_val -> ClVal.cl_val
end
