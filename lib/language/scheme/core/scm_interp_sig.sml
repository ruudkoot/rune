(* Reference CPS interpreter for ScmCore
   (docs/plans/language/scheme.md, D3 and M6).

   Executes `ScmCore.program` and `ScmCore.core_exp` in continuation-passing
   style with proper O(1) tail recursion, multi-shot `call/cc`, `dynamic-wind`
   with LCA winder rewinding and re-entrant `call/cc`, `values`/`call-with-values`,
   `with-exception-handler`/`raise`/`raise-continuable`, step budgets,
   expand-time transformer evaluation, zero-overhead-when-disabled debug hooks,
   a fixed-size 64-entry circular tail-call trace ring, and pluggable
   `runtime_hooks` for cross-boundary compilation/eval interop (M10).

   Area: Compiler and languages *)
signature SCM_INTERP =
sig
  (* ---- Runtime values ---- *)

  (* Real component of an exact or inexact complex number. *)
  datatype real_val =
      RInt of IntInf.int
    | RRat of Rational.t
    | RFlo of real

  (* Interpreter runtime value. *)
  datatype value =
      VNull
    | VBool of bool
    | VVoid
    | VEof
    | VChar of int
    | VInt of IntInf.int
    | VRat of Rational.t
    | VFlo of real
    | VComp of real_val * real_val
    | VSym of string
    | VStr of int array * bool
    | VPair of value ref * value ref * bool
    | VVec of value array * bool
    | VBytes of Word8Array.array * bool
    | VBox of value ref
    | VUninit
    | VMulti of value vector
    | VProc of proc_rep
    | VCont of cont_rep
    | VOpaque of exn

  (* Procedure value representation: user closure or built-in primitive. *)
  and proc_rep =
      PClosure of {
        id : int,
        uid : int,
        name : string option,
        clauses : (ScmCore.arity * int list * ScmCore.core_exp) list,
        env : value IntMap.map,
        span : ScmCore.span
      }
    | PPrim of int * string

  (* Reified first-class continuation carrying dynamic winders, handlers, and parameters. *)
  and cont_rep =
      KReified of {
        uid : int,
        k : value -> outcome,
        winders : winder_frame list,
        handlers : value list,
        params : (int * value) list
      }

  (* Active `dynamic-wind` entry stored on the dynamic winder chain. *)
  and winder_frame = Winder of {
    id : int,
    beforeFn : value,
    afterFn : value
  }

  (* Outcome of running a core program, expression, or procedure call. *)
  and outcome =
      Done of value       (* normal completion returning `value` (or `VMulti`) *)
    | Uncaught of value   (* unhandled Scheme exception object *)
    | StepLimit           (* step budget exhausted *)

  (* ---- Hooks and configuration ---- *)

  (* Result returned by a custom primitive registered in `extraPrims`. *)
  datatype prim_result =
      PrimVal of value
    | PrimRaise of value

  (* Entry recorded in the fixed-size 64-entry circular tail-call trace ring. *)
  type tail_entry = {
    name : string,
    span : ScmCore.span,
    argc : int
  }

  (* Optional debugger callbacks; when all fields are `NONE`, evaluation runs
     with zero hook/closure overhead. *)
  type debug_hooks = {
    onCall : (string * ScmCore.span * value list -> unit) option,
    onReturn : (string * ScmCore.span * value -> unit) option,
    onTailCall : (string * ScmCore.span * value list -> unit) option,
    onRaise : (value * ScmCore.span -> unit) option,
    onStep : (ScmCore.core_exp -> unit) option
  }

  (* Opaque lexical environment snapshot for debugger frame inspection. *)
  type debug_env

  (* Active call/frame metadata passed to `setFrameHook` during debugging. *)
  type frame_info = {
    name : string,
    span : ScmCore.span,
    isTail : bool,
    args : value list,
    paramStamps : int list,
    env : debug_env
  }

  (* State adapter linking dynamic extent and continuations to an external
     runtime, defaulting to private in-memory refs for standalone execution. *)
  type runtime_hooks = {
    getWinders : unit -> winder_frame list,
    setWinders : winder_frame list -> unit,
    getHandlers : unit -> value list,
    setHandlers : value list -> unit,
    getParams : unit -> (int * value) list,
    setParams : (int * value) list -> unit,
    reifyCont : {
      k : value -> outcome,
      winders : winder_frame list,
      handlers : value list,
      params : (int * value) list
    } -> value,
    invokeCont : value * value -> outcome option,
    liftCont : (value -> outcome) -> value
  }

  (* Interpreter configuration options. *)
  type config = {
    steps : int option,
    debug : debug_hooks,
    extraPrims : (string * (value list -> prim_result)) list,
    applyOpaque : (value * value list * (value -> outcome) * ScmCore.span -> outcome option) option
  }

  (* Default debug hooks: all callbacks `NONE` (zero overhead). *)
  val defaultDebugHooks : debug_hooks

  (* `defaultRuntimeHooks ()` returns fresh private refs for winders,
     exception handlers, and parameters, plus native `VCont` reification. *)
  val defaultRuntimeHooks : unit -> runtime_hooks

  (* Default configuration: unlimited steps, disabled debug hooks, no extra
     primitives, and no opaque-value applicator. *)
  val defaultConfig : config

  (* Opaque live interpreter instance. *)
  type vm

  (* ---- Lifecycle and execution ---- *)

  (* `create (prog, cfg)` initializes a VM with private `defaultRuntimeHooks ()`. *)
  val create : ScmCore.program * config -> vm

  (* `createWithHooks (prog, cfg, hooks)` initializes a VM bound to `hooks`. *)
  val createWithHooks : ScmCore.program * config * runtime_hooks -> vm

  (* `run vm` executes the initializer expression of the program in `vm`. *)
  val run : vm -> outcome

  (* `runProgram (prog, cfg)` creates a VM and executes the initializer expression of `prog`. *)
  val runProgram : ScmCore.program * config -> outcome

  (* `evalExp (vm, exp)` evaluates `exp` in `vm`'s current global state. *)
  val evalExp : vm * ScmCore.core_exp -> outcome

  (* `evalWithEnv (vm, env, exp)` evaluates `exp` with initial lexical
     bindings `env` in `vm`'s current global state. *)
  val evalWithEnv : vm * (int * value) list * ScmCore.core_exp -> outcome

  (* `apply (vm, proc, args)` applies procedure or continuation `proc` to `args`
     inside `vm`. *)
  val apply : vm * value * value list -> outcome

  (* `loadProgram (vm, unitProg)` registers new global slots from `unitProg`
     while preserving existing globals, then runs its initializer expression. *)
  val loadProgram : vm * ScmCore.program -> outcome

  (* ---- Globals, debugging, and inspection ---- *)

  (* `getGlobal (vm, lib, slot)` returns `SOME v` if initialized, or `NONE`. *)
  val getGlobal : vm * ScmCore.lib_ref * int -> value option

  (* `setGlobal (vm, lib, slot, v)` stores `v` into `(lib, slot)`. *)
  val setGlobal : vm * ScmCore.lib_ref * int * value -> unit

  (* `setDebugHooks (vm, hooks)` installs or clears debugger callbacks on `vm`. *)
  val setDebugHooks : vm * debug_hooks -> unit

  (* `setFrameHook (vm, hookOpt)` installs or clears a call/closure frame
     inspection callback on `vm`.

     Zero call overhead when `NONE` and other non-raise debug hooks are `NONE`. *)
  val setFrameHook : vm * (frame_info -> (value -> unit) option) option -> unit

  (* `setStepEnvHook (vm, hookOpt)` installs or clears a per-expression step
     callback receiving `(exp, env)`. *)
  val setStepEnvHook : vm * (ScmCore.core_exp * debug_env -> unit) option -> unit

  (* `debugEnvLookup (env, stamp)` looks up `stamp` inside `env`. *)
  val debugEnvLookup : debug_env * int -> value option

  (* `debugEnvBindings env` returns all `(stamp, value)` bindings in `env`. *)
  val debugEnvBindings : debug_env -> (int * value) list

  (* `setInterruptPollHook (vm, hookOpt)` installs or clears a callback invoked
     when `Ctrl-C` (`SML90.Interrupt`) is polled during evaluation. *)
  val setInterruptPollHook : vm * (unit -> unit) option -> unit

  (* `setOpaqueProcHook (vm, predOpt)` installs or clears a predicate used by
     `procedure?` to identify callable `VOpaque` values on `vm`. *)
  val setOpaqueProcHook : vm * (exn -> bool) option -> unit

  (* `hasExnHandlers vm` returns `true` iff at least one dynamic exception
     handler is currently active on `vm`. *)
  val hasExnHandlers : vm -> bool

  (* `unwrapDebugValue v` dereferences internal mutable variable/letrec*
     cell wrappers for debugger inspection. *)
  val unwrapDebugValue : value -> value

  (* `tailTrace vm` returns up to 64 recent tail calls from most recent to oldest. *)
  val tailTrace : vm -> tail_entry list

  (* `clearTailTrace vm` resets the 64-entry circular tail-call trace ring. *)
  val clearTailTrace : vm -> unit

  (* `stepsUsed vm` returns the number of evaluation steps executed in the most
     recent `run`, `evalExp`, `evalWithEnv`, `apply`, or `loadProgram`. *)
  val stepsUsed : vm -> int

  (* `constToValue d` materializes a `ScmCore.const_datum` (including cyclic
     `CGraph` graphs) as an immutable interpreter `value`. *)
  val constToValue : ScmCore.const_datum -> value

  (* `valueEq (a, b)` tests Scheme `equal?` structural equivalence with cycle
     termination. *)
  val valueEq : value * value -> bool

  (* `valueToString v` formats `v` as a readable Scheme value string. *)
  val valueToString : value -> string
end
