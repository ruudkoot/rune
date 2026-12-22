(* Runtime control state: error-flag bailout (`D19`), `dynamic-wind` winder
   chains, multi-shot `call/cc` LCA rewinding, `with-exception-handler` /
   `raise` / `raise-continuable`, R7RS/SRFI-39 parameters, R7RS iterative
   `delay-force` promises, and specialized `Proc0`..`Proc4`/`ProcN`/`CaseLam`
   dispatch (`D22`) (docs/plans/language/scheme.md, D19-D22, M7).

   Area: Compiler and languages *)
signature SCM_CONTROL =
sig
  (* Raised when a Scheme exception escapes past all active `with-exception-handler` frames. *)
  exception ScmUncaught of ScmVal.scm_val

  (* ---- Direct-style error-flag bailout (`D19`) ---- *)

  (* Global error flag checked by fallible direct-style twins. *)
  val errFlag : bool ref

  (* Global error payload set when `errFlag` becomes `true`. *)
  val errVal : ScmVal.scm_val ref

  (* `setError exn` records `exn` in `errVal` and sets `errFlag := true`. *)
  val setError : ScmVal.scm_val -> unit

  (* `clearError ()` clears `errFlag` and resets `errVal` to `Void`. *)
  val clearError : unit -> unit

  (* `takeError ()` clears and returns `SOME exn` if `errFlag` is set, else `NONE`. *)
  val takeError : unit -> ScmVal.scm_val option

  (* `makeSimpleError (who, msg, irritants)` constructs a standard error value. *)
  val makeSimpleError : string * string * ScmVal.scm_val list -> ScmVal.scm_val

  (* ---- Dynamic extent state ---- *)

  (* Active `dynamic-wind` chain (innermost first). *)
  val winders : ScmVal.winder list ref

  (* Active `with-exception-handler` stack (innermost first). *)
  val handlers : ScmVal.proc_val list ref

  (* Active dynamic parameter cells `(paramId, cellRef)`. *)
  val params : (int * ScmVal.scm_val ref) list ref

  (* Handler type invoked on uncaught Scheme exceptions. *)
  type uncaught_hook = ScmVal.scm_val -> unit

  (* Hook invoked on uncaught exceptions (`!uncaughtHook ex`) when `handlers` is empty. *)
  val uncaughtHook : uncaught_hook ref

  (* `reset ()` resets all dynamic chains, error flags, and winder IDs. *)
  val reset : unit -> unit

  (* ---- Procedure & continuation invocation (`D21`, `D22`) ---- *)

  (* `callProc0 (p, k)` invokes `p` with 0 arguments and continuation `k`. *)
  val callProc0 : ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit

  (* `callProc1 (p, k, a1)` invokes `p` with 1 argument and continuation `k`. *)
  val callProc1 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val -> unit

  (* `callProc2 (p, k, a1, a2)` invokes `p` with 2 arguments and continuation `k`. *)
  val callProc2 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val * ScmVal.scm_val -> unit

  (* `callProc3 (p, k, a1, a2, a3)` invokes `p` with 3 arguments and continuation `k`. *)
  val callProc3 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> unit

  (* `callProc4 (p, k, a1, a2, a3, a4)` invokes `p` with 4 arguments and continuation `k`. *)
  val callProc4 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> unit

  (* `callProcN (p, k, args)` dispatches `p` on `args` via specialized or packed entry. *)
  val callProcN : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val vector -> unit

  (* `callVal (v, k, args)` invokes Scheme procedure or continuation `v` on `args`. *)
  val callVal : ScmVal.scm_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val vector -> unit

  (* `packValues xs` returns `x` when `xs = [x]`, else `MultiVal (Vector.fromList xs)`. *)
  val packValues : ScmVal.scm_val list -> ScmVal.scm_val

  (* `unpackValues v` unpacks `MultiVal` into its elements or `[v]`. *)
  val unpackValues : ScmVal.scm_val -> ScmVal.scm_val list

  (* ---- Multiple-value side-buffer ---- *)

  (* Saved snapshot of an active multiple-value return across winders/continuations. *)
  type mv_snapshot = {
    count : int,
    primary : ScmVal.scm_val,
    extra : ScmVal.scm_val list
  }

  (* Maximum number of values stored in `mvBuf` before falling back to `MultiVal`. *)
  val multipleValuesLimit : int

  (* Mutable multiple-value count cell (`1` for a single value, `0` or `>= 2` for multi-values). *)
  val mvCount : int ref

  (* Global side-buffer array holding extra return values at indices `1..mvCount - 1`. *)
  val mvBuf : ScmVal.scm_val array

  (* `setValuesVec vec` stores `vec` into the multiple-value side-buffer and returns primary. *)
  val setValuesVec : ScmVal.scm_val vector -> ScmVal.scm_val

  (* `setValuesList xs` stores `xs` into the multiple-value side-buffer and returns primary. *)
  val setValuesList : ScmVal.scm_val list -> ScmVal.scm_val

  (* `getValuesList primary` reads active multiple values from `(mvCount, mvBuf)` or `MultiVal` and resets `mvCount`. *)
  val getValuesList : ScmVal.scm_val -> ScmVal.scm_val list

  (* `saveMV primary` snapshots `(mvCount, mvBuf, primary)` and resets `mvCount` to `1`. *)
  val saveMV : ScmVal.scm_val -> mv_snapshot

  (* `restoreMV snap` restores `(mvCount, mvBuf)` from `snap` and returns its primary value. *)
  val restoreMV : mv_snapshot -> ScmVal.scm_val

  (* ---- Control primitives (`call/cc`, `dynamic-wind`, exceptions, promises, parameters) ---- *)

  (* `reifyCont k` captures the current dynamic extent `(winders, handlers, params)` into `Cont`. *)
  val reifyCont : (ScmVal.scm_val -> unit) -> ScmVal.scm_val

  (* `invokeCont (c, arg)` rewinds winders to the LCA of `!winders` and `c`'s
     winders in CPS, restores `handlers` and `params`, and tail-calls `c.k arg`. *)
  val invokeCont : ScmVal.cont_val * ScmVal.scm_val -> unit

  (* `doWind (targetWinders, doneK)` rewinds `!winders` to `targetWinders` in CPS. *)
  val doWind : ScmVal.winder list * (unit -> unit) -> unit

  (* `dynamicWind (beforeFn, thunk, afterFn, k)` implements Scheme `dynamic-wind` in CPS. *)
  val dynamicWind : ScmVal.proc_val * ScmVal.proc_val * ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit

  (* `withExnHandler (handler, thunk, k)` implements `with-exception-handler` in CPS. *)
  val withExnHandler : ScmVal.proc_val * ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit

  (* `raiseNonContinuable (obj, k)` invokes the active exception handler; if it returns,
     raises a secondary non-continuable violation. *)
  val raiseNonContinuable : ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit

  (* `raiseContinuable (obj, k)` invokes the active exception handler, resuming `k`
     if it returns normally. *)
  val raiseContinuable : ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit

  (* `makeParameter (init, convOpt, k)` constructs a parameter object, applying `convOpt` in CPS. *)
  val makeParameter : ScmVal.scm_val * ScmVal.proc_val option * (ScmVal.scm_val -> unit) -> unit

  (* `paramRef p` reads the current dynamic value of parameter `p`. *)
  val paramRef : ScmVal.scm_val -> ScmVal.scm_val

  (* `paramSetCps (p, newVal, k)` updates the active dynamic binding cell of `p` in CPS. *)
  val paramSetCps : ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit

  (* `parameterize (bindings, thunk, k)` dynamically binds `bindings` across `thunk` in CPS. *)
  val parameterize : (ScmVal.scm_val * ScmVal.scm_val) list * ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit

  (* `forcePromiseCps (p, k)` iteratively forces an R7RS `delay`/`delay-force` promise in CPS. *)
  val forcePromiseCps : ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
end
