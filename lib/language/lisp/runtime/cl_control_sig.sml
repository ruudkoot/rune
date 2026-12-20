(* Direct-style Common Lisp control runtime: multiple-value side buffer (`D21`),
   dynamic exit/throw tokens with live-extent checks (`D19`), non-unwinding
   `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL` stacks, built-in condition structs,
   and uniform function/funcallable-instance invocation (`D22`)
   (docs/plans/language/lisp.md, D3, D4, D19, D21, D22, M7).

   Area: Compiler and languages *)
signature CL_CONTROL =
sig
  (* ---- Exceptions and types ---- *)

  (* Raised on escaping `RETURN-FROM` or `GO` targeting `(token, primaryVal)`. *)
  exception ClExit of int * ClVal.cl_val

  (* Raised on `THROW` targeting `(catchToken, primaryVal)`. *)
  exception ClThrow of int * ClVal.cl_val

  (* Raised when a Common Lisp error condition escapes unhandled. *)
  exception ClCondition of ClVal.cl_val

  (* Snapshot of primary and extra return values across `UNWIND-PROTECT` or
     `MULTIPLE-VALUE-PROG1`. *)
  type mv_snapshot

  (* Active `HANDLER-BIND` clause entry. *)
  type handler_entry = {
    condType : ClVal.cl_val,
    handler : ClVal.cl_fun
  }

  (* ---- Multiple-value side-buffer protocol (`D21`) ---- *)

  (* ANSI `MULTIPLE-VALUES-LIMIT` (`256`). *)
  val multipleValuesLimit : int

  (* Mutable global multiple-value count cell (`1` for normal single returns). *)
  val mvCount : int ref

  (* Mutable global multiple-value buffer array (indices `0..multipleValuesLimit-1`). *)
  val mvBuf : ClVal.cl_val array

  (* `setValues0 ()` sets `mvCount := 0` and returns `Nil`. *)
  val setValues0 : unit -> ClVal.cl_val

  (* `setValues1 v` sets `mvCount := 1` and returns `v`. *)
  val setValues1 : ClVal.cl_val -> ClVal.cl_val

  (* `setValues2 (v0, v1)` stores `v1` in `mvBuf[1]`, sets `mvCount := 2`, and returns `v0`. *)
  val setValues2 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val

  (* `setValues3 (v0, v1, v2)` stores `v1, v2` in `mvBuf`, sets `mvCount := 3`, and returns `v0`. *)
  val setValues3 : ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val

  (* `setValuesVec vec` populates `mvBuf` from `vec` and returns primary value or `Nil`. *)
  val setValuesVec : ClVal.cl_val vector -> ClVal.cl_val

  (* `setValuesList xs` populates `mvBuf` from `xs` and returns primary value or `Nil`. *)
  val setValuesList : ClVal.cl_val list -> ClVal.cl_val

  (* `getValuesList primary` gathers all returned values given `primary` and resets `mvCount := 1`. *)
  val getValuesList : ClVal.cl_val -> ClVal.cl_val list

  (* `saveMV primary` captures all active return values into a `mv_snapshot` and resets `mvCount := 1`. *)
  val saveMV : ClVal.cl_val -> mv_snapshot

  (* `restoreMV snap` restores `mvCount`/`mvBuf` from `snap` and returns the primary value. *)
  val restoreMV : mv_snapshot -> ClVal.cl_val

  (* ---- Dynamic exit/throw tokens and catch stack ---- *)

  (* Active `CATCH` frame stack `(token, tagVal)`. *)
  val catchStack : (int * ClVal.cl_val) list ref

  (* `freshToken ()` allocates a unique monotonic positive control token. *)
  val freshToken : unit -> int

  (* `enterExtent ()` allocates `(token, ref true)` for an escaping `BLOCK` or `TAGBODY`. *)
  val enterExtent : unit -> int * bool ref

  (* `exitExtent (tok, alive, v)` raises `ClExit (tok, v)` if `!alive` is true, else signals `CONTROL-ERROR`. *)
  val exitExtent : int * bool ref * ClVal.cl_val -> 'a

  (* `pushCatch tag` pushes a `CATCH` frame and returns `(token, savedStack)`. *)
  val pushCatch : ClVal.cl_val -> int * (int * ClVal.cl_val) list

  (* `popCatch saved` restores the `CATCH` stack to `saved`. *)
  val popCatch : (int * ClVal.cl_val) list -> unit

  (* `throwTo (tag, v)` searches `catchStack` by `EQ` and raises `ClThrow`, or signals `CONTROL-ERROR`. *)
  val throwTo : ClVal.cl_val * ClVal.cl_val -> 'a

  (* ---- Conditions, handlers, and restarts ---- *)

  (* Non-unwinding dynamic `HANDLER-BIND` cluster stack (innermost first). *)
  val handlerStack : handler_entry list list ref

  (* Dynamic `RESTART-BIND` cluster stack (innermost first). *)
  val restartStack : ClVal.cl_restart list list ref

  (* `defaultCondSubtype (condVal, typeSpec)` checks built-in condition subtyping. *)
  val defaultCondSubtype : ClVal.cl_val * ClVal.cl_val -> bool

  (* `defaultMakeCond (ty, args)` builds a default built-in condition. *)
  val defaultMakeCond : ClVal.cl_val * ClVal.cl_val list -> ClVal.cl_val

  (* Callback type for condition subtype matching (`M20` CLOS conditions). *)
  type cond_subtype_hook = ClVal.cl_val * ClVal.cl_val -> bool

  (* Callback type for condition construction (`M20` CLOS conditions). *)
  type make_condition_hook = ClVal.cl_val * ClVal.cl_val list -> ClVal.cl_val

  (* Callback type for unhandled `error` interactive debugger (`M30`). *)
  type debugger_hook = ClVal.cl_val * ClVal.cl_restart list -> ClVal.cl_val

  (* Extensible subtype matcher hook for condition types (`M20` CLOS conditions). *)
  val condSubtypeHook : cond_subtype_hook ref

  (* Extensible condition constructor hook (`M20` CLOS conditions). *)
  val makeConditionHook : make_condition_hook ref

  (* Interactive debugger hook invoked by unhandled `error` (`M30`). *)
  val debuggerHook : debugger_hook option ref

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

  (* `conditionDesc name` returns the built-in condition `cl_struct_desc` for `name`, if any. *)
  val conditionDesc : string -> ClVal.cl_struct_desc option

  (* `isConditionStruct v` returns `true` iff `v` is a built-in condition struct. *)
  val isConditionStruct : ClVal.cl_val -> bool

  (* `makeSimpleCondition (typeName, msg, slots)` builds a built-in condition struct. *)
  val makeSimpleCondition : string * string * (string * ClVal.cl_val) list -> ClVal.cl_val

  (* `condMatchesType (condVal, typeSpec)` tests whether `condVal` matches `typeSpec`. *)
  val condMatchesType : ClVal.cl_val * ClVal.cl_val -> bool

  (* `signal condVal` runs matching handlers non-unwinding on the live stack, returning `Nil` if all decline. *)
  val signal : ClVal.cl_val -> ClVal.cl_val

  (* `error condVal` signals `condVal` and enters `debuggerHook` or raises `ClCondition` if unhandled. *)
  val error : ClVal.cl_val -> 'a

  (* `cerror (continueMsg, condVal)` binds a `CONTINUE` restart around `error`, returning `Nil` on `CONTINUE`. *)
  val cerror : string * ClVal.cl_val -> ClVal.cl_val

  (* `warn condVal` binds a `MUFFLE-WARNING` restart, signals `condVal`, and writes a warning if unhandled. *)
  val warn : ClVal.cl_val -> ClVal.cl_val

  (* `withHandlerBind (cluster, thunk)` runs `thunk ()` with `cluster` active on `handlerStack`. *)
  val withHandlerBind : handler_entry list * (unit -> 'a) -> 'a

  (* `withRestartBind (cluster, thunk)` runs `thunk ()` with `cluster` active on `restartStack`. *)
  val withRestartBind : ClVal.cl_restart list * (unit -> 'a) -> 'a

  (* `withConditionRestarts (condVal, restarts, thunk)` associates `condVal` with `restarts` across `thunk ()`. *)
  val withConditionRestarts : ClVal.cl_val * ClVal.cl_restart list * (unit -> 'a) -> 'a

  (* `computeRestarts condOpt` returns visible active restarts from newest to oldest. *)
  val computeRestarts : ClVal.cl_val option -> ClVal.cl_restart list

  (* `findRestart (designator, condOpt)` finds the innermost matching visible restart. *)
  val findRestart : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_restart option

  (* `invokeRestart (designator, args)` executes the matching restart function with `args`. *)
  val invokeRestart : ClVal.cl_val * ClVal.cl_val list -> ClVal.cl_val

  (* ---- Uniform callable invocation ---- *)

  (* `toFun v` extracts a `cl_fun` from `Fun` or funcallable `Clos`, or raises `TYPE-ERROR`. *)
  val toFun : ClVal.cl_val -> ClVal.cl_fun

  (* `callFun0 f` invokes `f` with 0 arguments. *)
  val callFun0 : ClVal.cl_fun -> ClVal.cl_val

  (* `callFun1 (f, a1)` invokes `f` with 1 argument. *)
  val callFun1 : ClVal.cl_fun * ClVal.cl_val -> ClVal.cl_val

  (* `callFun2 (f, a1, a2)` invokes `f` with 2 arguments. *)
  val callFun2 : ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val

  (* `callFun3 (f, a1, a2, a3)` invokes `f` with 3 arguments. *)
  val callFun3 : ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val

  (* `callFun4 (f, a1, a2, a3, a4)` invokes `f` with 4 arguments. *)
  val callFun4 : ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val

  (* `callFunN (f, args)` invokes `f` with argument vector `args`. *)
  val callFunN : ClVal.cl_fun * ClVal.cl_val vector -> ClVal.cl_val

  (* `callVal (v, args)` invokes callable `Fun` or funcallable `Clos` `v` with `args`. *)
  val callVal : ClVal.cl_val * ClVal.cl_val vector -> ClVal.cl_val

  (* `reset ()` resets multiple-value buffer, catch stack, handler stack, and restart stack. *)
  val reset : unit -> unit
end
