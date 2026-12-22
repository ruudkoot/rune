(* Direct-style reference interpreter for ClCore
   (docs/plans/language/lisp.md, D3, D4, and M6).

   Executes `ClCore.program` and `ClCore.cl_exp` in direct style with full
   `lambda_spec` binding, multiple values (`VALUES`, `MULTIPLE-VALUE-CALL`,
   `MULTIPLE-VALUE-PROG1`), live-extent `BLOCK`/`RETURN-FROM` and O(1)-stack
   `TAGBODY`/`GO` (`CONTROL-ERROR` on expired exits), `CATCH`/`THROW`,
   `UNWIND-PROTECT` with MV preservation and CLHS section 5.2 cleanup override,
   shallow `SpecBind`/`Progv`, `LoadTimeValue`, non-unwinding
   `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL`, and REPL/debugger hooks (M29/M30).

   Area: Compiler and languages *)
signature CL_INTERP =
sig
  (* ---- Runtime values and dynamic control frames ---- *)

  (* Real component of an exact or inexact complex number. *)
  datatype real_val =
      RInt of IntInf.int   (* exact integer real or imaginary part *)
    | RRat of Rational.t   (* exact ratio real or imaginary part *)
    | RSFlo of real        (* IEEE-754 binary32 single-float part *)
    | RDFlo of real        (* IEEE-754 binary64 double-float part *)

  (* Interpreter runtime value. *)
  datatype value =
      VNil                                                              (* `CL:NIL` / empty list / false *)
    | VT                                                                (* `CL:T` / true *)
    | VChar of int                                                      (* Unicode character code *)
    | VFix of IntInf.int                                                (* exact integer (fixnum or bignum) *)
    | VRat of Rational.t                                                (* non-integer exact ratio *)
    | VSFloat of real                                                   (* IEEE-754 binary32 single-float *)
    | VDFloat of real                                                   (* IEEE-754 binary64 double-float *)
    | VComp of real_val * real_val                                      (* complex `re + im*i` *)
    | VSym of {id : int, pkg : string option, name : string, uninterned : bool} (* symbol value *)
    | VStr of int array * bool                                          (* mutable or simple Unicode string *)
    | VCons of {id : int, car : value ref, cdr : value ref, host : exn option ref}             (* mutable cons cell *)
    | VVec of {id : int, elems : value array}                           (* simple general vector *)
    | VBitVec of {id : int, bits : bool array}                          (* simple bit-vector *)
    | VArray of {id : int, dims : int list, data : value array, fillPtr : int option ref} (* multi-dim array *)
    | VHashTab of {id : int, test : string, entries : (value * value) list ref} (* hash table *)
    | VFun of fun_rep                                                   (* callable function *)
    | VCondition of {condType : ClCore.sym_ref, message : string, slots : (string * value) list} (* condition *)
    | VPath of string                                                   (* pathname *)
    | VOpaque of exn                                                    (* external runtime/extension object *)

  (* Callable function representation: user closure or built-in primitive. *)
  and fun_rep =
      FClosure of {
        id : int,
        uid : int,
        name : ClCore.fun_name option,
        spec : ClCore.lambda_spec,
        body : ClCore.cl_exp,
        env : value ref IntMap.map,
        blockEnv : (int * bool ref) IntMap.map,
        tagEnv : (int * bool ref) IntMap.map,
        span : ClCore.span
      }
    | FPrim of string

  (* Active `HANDLER-BIND` entry on the non-unwinding dynamic handler stack. *)
  type handler_frame = {
    condType : ClCore.sym_ref,
    handler : value
  }

  (* Active `RESTART-BIND` entry on the dynamic restart stack. *)
  type restart_frame = {
    name : ClCore.sym_ref,
    function : value,
    interactive : value option,
    report : value option,
    test : value option,
    conditions : value list ref
  }

  (* Result of evaluating a `ClCore` program, expression, or function application. *)
  datatype outcome =
      Done of value list  (* normal completion returning zero or more values *)
    | Uncaught of value   (* unhandled Common Lisp condition *)
    | StepLimit           (* evaluation step budget exhausted *)

  (* ---- Configuration, runtime hooks, and debugger inspection ---- *)

  (* Result returned by a custom primitive registered in `extraPrims`. *)
  datatype prim_result =
      PrimMV of value list    (* normal return of zero or more values *)
    | PrimSignal of value     (* signal/error condition object *)

  (* Stepper action returned by `onStep` during interactive debugging. *)
  datatype step_action =
      StepContinue  (* resume execution without further stepping *)
    | StepInto      (* step into subexpressions and called functions *)
    | StepOver      (* step to the next expression at the current or outer frame *)
    | StepAbort     (* abort execution by signaling a condition *)

  (* Opaque lexical/block/tagbody environment snapshot for frame inspection. *)
  type debug_env

  (* Active call-stack frame metadata for backtraces and eval-in-frame. *)
  type frame_info = {
    id : int,
    name : string,
    span : ClCore.span,
    args : value list,
    env : debug_env
  }

  (* Optional debugger callbacks; when all fields are `NONE`, evaluation runs
     without debug closure overhead. *)
  type debug_hooks = {
    onCall : (string * ClCore.span * value list -> unit) option,
    onReturn : (string * ClCore.span * value list -> unit) option,
    onStep : (ClCore.cl_exp * debug_env -> step_action) option,
    onSignal : (value * ClCore.span -> unit) option
  }

  (* Dynamic state adapter linking `CATCH`, `HANDLER-BIND`, `RESTART-BIND`,
     and `SPECIAL` bindings to an external runtime when embedded (M10). *)
  type runtime_hooks = {
    getCatchStack : unit -> (int * value) list,
    setCatchStack : (int * value) list -> unit,
    getHandlers : unit -> handler_frame list list,
    setHandlers : handler_frame list list -> unit,
    getRestarts : unit -> restart_frame list list,
    setRestarts : restart_frame list list -> unit,
    getDynTrail : unit -> (ClCore.sym_ref * value option) list,
    setDynTrail : (ClCore.sym_ref * value option) list -> unit
  }

  (* Opaque live interpreter instance. *)
  type vm

  (* Interpreter configuration options. *)
  type config = {
    steps : int option,
    debug : debug_hooks,
    extraPrims : (string * (value list -> prim_result)) list,
    applyOpaque : (value * value list * ClCore.span -> value list option) option
  }

  (* Default debug hooks: all callbacks `NONE`. *)
  val defaultDebugHooks : debug_hooks

  (* `defaultRuntimeHooks ()` returns fresh private refs for catch tags,
     condition handlers, restarts, and dynamic binding trail. *)
  val defaultRuntimeHooks : unit -> runtime_hooks

  (* Default configuration: unlimited steps, disabled debug hooks, no extra
     primitives, and no opaque applicator. *)
  val defaultConfig : config

  (* ---- Lifecycle and execution ---- *)

  (* `create (prog, cfg)` initializes a VM with private `defaultRuntimeHooks ()`. *)
  val create : ClCore.program * config -> vm

  (* `createWithHooks (prog, cfg, hooks)` initializes a VM bound to `hooks`. *)
  val createWithHooks : ClCore.program * config * runtime_hooks -> vm

  (* `run vm` executes the initializer expression of the program in `vm`. *)
  val run : vm -> outcome

  (* `runProgram (prog, cfg)` creates a VM and executes the initializer expression of `prog`. *)
  val runProgram : ClCore.program * config -> outcome

  (* `evalExp (vm, exp)` evaluates `exp` in `vm`'s current dynamic/global state. *)
  val evalExp : vm * ClCore.cl_exp -> outcome

  (* `evalWithEnv (vm, env, exp)` evaluates `exp` with initial lexical bindings `env`. *)
  val evalWithEnv : vm * (int * value) list * ClCore.cl_exp -> outcome

  (* `apply (vm, func, args)` invokes `func` on `args` inside `vm`. *)
  val apply : vm * value * value list -> outcome

  (* `applyUnwinding (vm, func, args)` invokes `func` on `args` inside `vm`,
     allowing enclosing `BLOCK`/`TAGBODY`/`CATCH` non-local exits to unwind. *)
  val applyUnwinding : vm * value * value list -> outcome

  (* `loadProgram (vm, unitProg)` runs `unitProg` in `vm`'s live symbol/global state. *)
  val loadProgram : vm * ClCore.program -> outcome

  (* ---- Symbols, specials, debugging, and inspection ---- *)

  (* `internSym (vm, symRef)` returns the canonical `value` for `symRef` (`VNil`/`VT` for `CL:NIL`/`CL:T`). *)
  val internSym : vm * ClCore.sym_ref -> value

  (* `getSpecial (vm, symRef)` returns `SOME v` if `symRef` is bound, else `NONE`. *)
  val getSpecial : vm * ClCore.sym_ref -> value option

  (* `setSpecial (vm, symRef, v)` sets the dynamic/global value cell of `symRef` to `v`. *)
  val setSpecial : vm * ClCore.sym_ref * value -> unit

  (* `getFun (vm, fnName)` returns `SOME fn` if `fnName` is fbound, else `NONE`. *)
  val getFun : vm * ClCore.fun_name -> value option

  (* `setFun (vm, fnName, f)` binds `f` in `vm`'s global function namespace. *)
  val setFun : vm * ClCore.fun_name * value -> unit

  (* `setDebugHooks (vm, hooks)` installs or clears debugger callbacks on `vm`. *)
  val setDebugHooks : vm * debug_hooks -> unit

  (* `setStepHook (vm, hookOpt)` installs or clears an interactive expression stepper callback. *)
  val setStepHook : vm * (ClCore.cl_exp * debug_env -> step_action) option -> unit

  (* `setDebuggerHook (vm, hookOpt)` installs or clears an interactive condition debugger hook. *)
  val setDebuggerHook : vm * (vm * value * restart_frame list -> value list option) option -> unit

  (* `setInterruptPollHook (vm, hookOpt)` installs or clears a `Ctrl-C` interrupt poll callback. *)
  val setInterruptPollHook : vm * (unit -> unit) option -> unit

  (* `setConditionSubtypeHook (vm, predOpt)` installs or clears a custom `(cond, typeSym)` subtype matcher. *)
  val setConditionSubtypeHook : vm * (value * ClCore.sym_ref -> bool) option -> unit

  (* `setTraceOutputHook (vm, outOpt)` installs or clears the sink for `trace` output lines. *)
  val setTraceOutputHook : vm * (string -> unit) option -> unit

  (* `setOpaqueEqHook predOpt` installs or clears an equality predicate for external `VOpaque` payloads under `EQ`/`EQL`. *)
  val setOpaqueEqHook : (exn * exn -> bool) option -> unit

  (* `setMissingSymbolHook (vm, hookOpt)` installs or clears a callback invoked
     before failing on an unbound function or variable lookup in `vm`. *)
  val setMissingSymbolHook : vm * (unit -> unit) option -> unit

  (* `traceFun (vm, fnName)` enables indented call/return tracing for `fnName`. *)
  val traceFun : vm * ClCore.fun_name -> unit

  (* `untraceFun (vm, fnName)` disables call/return tracing for `fnName`. *)
  val untraceFun : vm * ClCore.fun_name -> unit

  (* `tracedFuns vm` returns the list of currently traced function names. *)
  val tracedFuns : vm -> ClCore.fun_name list

  (* `backtrace vm` returns active call frames from newest to oldest. *)
  val backtrace : vm -> frame_info list

  (* `frameLocals frame` returns all `(stamp, value)` lexical bindings visible in `frame`. *)
  val frameLocals : frame_info -> (int * value) list

  (* `evalInFrame (vm, frame, exp)` evaluates `exp` inside `frame`'s lexical, block, and tagbody environment. *)
  val evalInFrame : vm * frame_info * ClCore.cl_exp -> outcome

  (* `activeRestarts vm` returns all currently visible active `restart_frame` entries from newest to oldest. *)
  val activeRestarts : vm -> restart_frame list

  (* `hasHandlers vm` returns `true` iff at least one `HANDLER-BIND` frame is active. *)
  val hasHandlers : vm -> bool

  (* `stepsUsed vm` returns the step count recorded by the most recent evaluation. *)
  val stepsUsed : vm -> int

  (* `getGensymCounter vm` returns the current `GENSYM` counter of `vm`. *)
  val getGensymCounter : vm -> int

  (* `setGensymCounter (vm, n)` sets the `GENSYM` counter of `vm` to `n`. *)
  val setGensymCounter : vm * int -> unit

  (* `constToValue (vm, d)` materializes a `ClCore.const_datum` (including cyclic `CGraph`) in `vm`. *)
  val constToValue : vm * ClCore.const_datum -> value

  (* `valueEq (a, b)` tests Common Lisp `EQUAL` structural equivalence with cycle termination. *)
  val valueEq : value * value -> bool

  (* `valueToString v` formats `v` as a readable Common Lisp value string. *)
  val valueToString : value -> string
end
