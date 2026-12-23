# structure ClInterp

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClInterp**

|  |  |
| --- | --- |
| Signature | [`CL_INTERP`](../sig/CL_INTERP.md) |
| Status | required |
| Members | 53 |
| Tests | not listed |
| Source | [lib/language/lisp/core/cl\_interp.sml](../../../../../lib/language/lisp/core/cl_interp.sml) |

## Synopsis

```sml
structure ClInterp :> CL_INTERP
```

## Members

What each means is on [`CL_INTERP`](../sig/CL_INTERP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`config`](../sig/CL_INTERP.md#type-config) | `{applyOpaque : (value * value list * {col : int, file : string, line : int} -> value list option) option, debug : debug_hooks, extraPrims : (string * (value list -> prim_result)) list, steps : int option}` |
| type | [`debug_env`](../sig/CL_INTERP.md#type-debug_env) | *a type of its own* |
| type | [`debug_hooks`](../sig/CL_INTERP.md#type-debug_hooks) | `{onCall : (string * {col : int, file : string, line : int} * value list -> unit) option, onReturn : (string * {col : int, file : string, line : int} * value list -> unit) option, onSignal : (value * {col : int, file : string, line : int} -> unit) option, onStep : (ClCore.cl_exp * debug_env -> step_action) option}` |
| type | [`frame_info`](../sig/CL_INTERP.md#type-frame_info) | `{args : value list, env : debug_env, id : int, name : string, span : {col : int, file : string, line : int}}` |
| datatype | [`fun_rep`](../sig/CL_INTERP.md#type-fun_rep) | `FClosure` &#124; `FPrim` |
| type | [`handler_frame`](../sig/CL_INTERP.md#type-handler_frame) | `{condType : {name : string, pkg : string option}, handler : value}` |
| datatype | [`outcome`](../sig/CL_INTERP.md#type-outcome) | `Done` &#124; `Uncaught` &#124; `StepLimit` |
| datatype | [`prim_result`](../sig/CL_INTERP.md#type-prim_result) | `PrimMV` &#124; `PrimSignal` |
| datatype | [`real_val`](../sig/CL_INTERP.md#type-real_val) | `RInt` &#124; `RRat` &#124; `RSFlo` &#124; `RDFlo` |
| type | [`restart_frame`](../sig/CL_INTERP.md#type-restart_frame) | `{conditions : value list ref, function : value, interactive : value option, name : {name : string, pkg : string option}, report : value option, test : value option}` |
| type | [`runtime_hooks`](../sig/CL_INTERP.md#type-runtime_hooks) | `{getCatchStack : unit -> (int * value) list, getDynTrail : unit -> ({name : string, pkg : string option} * value option) list, getHandlers : unit -> handler_frame list list, getRestarts : unit -> restart_frame list list, setCatchStack : (int * value) list -> unit, setDynTrail : ({name : string, pkg : string option} * value option) list -> unit, setHandlers : handler_frame list list -> unit, setRestarts : restart_frame list list -> unit}` |
| datatype | [`step_action`](../sig/CL_INTERP.md#type-step_action) | `StepContinue` &#124; `StepInto` &#124; `StepOver` &#124; `StepAbort` |
| datatype | [`value`](../sig/CL_INTERP.md#type-value) | `VNil` &#124; `VT` &#124; `VChar` &#124; `VFix` &#124; `VRat` &#124; `VSFloat` &#124; `VDFloat` &#124; `VComp` &#124; `VSym` &#124; `VStr` &#124; `VCons` &#124; `VVec` &#124; `VBitVec` &#124; `VArray` &#124; `VHashTab` &#124; `VFun` &#124; `VCondition` &#124; `VPath` &#124; `VOpaque` |
| type | [`vm`](../sig/CL_INTERP.md#type-vm) | *a type of its own* |
| val | [`activeRestarts`](../sig/CL_INTERP.md#val-activerestarts) | `vm -> restart_frame list` |
| val | [`apply`](../sig/CL_INTERP.md#val-apply) | `vm * value * value list -> outcome` |
| val | [`applyUnwinding`](../sig/CL_INTERP.md#val-applyunwinding) | `vm * value * value list -> outcome` |
| val | [`backtrace`](../sig/CL_INTERP.md#val-backtrace) | `vm -> frame_info list` |
| val | [`constToValue`](../sig/CL_INTERP.md#val-consttovalue) | `vm * ClCore.const_datum -> value` |
| val | [`create`](../sig/CL_INTERP.md#val-create) | `{decls : {name : string, pkg : string option} list, init : ClCore.cl_exp, package : string option} * config -> vm` |
| val | [`createWithHooks`](../sig/CL_INTERP.md#val-createwithhooks) | `{decls : {name : string, pkg : string option} list, init : ClCore.cl_exp, package : string option} * config * runtime_hooks -> vm` |
| val | [`defaultConfig`](../sig/CL_INTERP.md#val-defaultconfig) | `config` |
| val | [`defaultDebugHooks`](../sig/CL_INTERP.md#val-defaultdebughooks) | `debug_hooks` |
| val | [`defaultRuntimeHooks`](../sig/CL_INTERP.md#val-defaultruntimehooks) | `unit -> runtime_hooks` |
| val | [`evalExp`](../sig/CL_INTERP.md#val-evalexp) | `vm * ClCore.cl_exp -> outcome` |
| val | [`evalInFrame`](../sig/CL_INTERP.md#val-evalinframe) | `vm * frame_info * ClCore.cl_exp -> outcome` |
| val | [`evalWithEnv`](../sig/CL_INTERP.md#val-evalwithenv) | `vm * (int * value) list * ClCore.cl_exp -> outcome` |
| val | [`frameLocals`](../sig/CL_INTERP.md#val-framelocals) | `frame_info -> (int * value) list` |
| val | [`getFun`](../sig/CL_INTERP.md#val-getfun) | `vm * ClCore.fun_name -> value option` |
| val | [`getGensymCounter`](../sig/CL_INTERP.md#val-getgensymcounter) | `vm -> int` |
| val | [`getSpecial`](../sig/CL_INTERP.md#val-getspecial) | `vm * {name : string, pkg : string option} -> value option` |
| val | [`hasHandlers`](../sig/CL_INTERP.md#val-hashandlers) | `vm -> bool` |
| val | [`internSym`](../sig/CL_INTERP.md#val-internsym) | `vm * {name : string, pkg : string option} -> value` |
| val | [`loadProgram`](../sig/CL_INTERP.md#val-loadprogram) | `vm * {decls : {name : string, pkg : string option} list, init : ClCore.cl_exp, package : string option} -> outcome` |
| val | [`run`](../sig/CL_INTERP.md#val-run) | `vm -> outcome` |
| val | [`runProgram`](../sig/CL_INTERP.md#val-runprogram) | `{decls : {name : string, pkg : string option} list, init : ClCore.cl_exp, package : string option} * config -> outcome` |
| val | [`setConditionSubtypeHook`](../sig/CL_INTERP.md#val-setconditionsubtypehook) | `vm * (value * {name : string, pkg : string option} -> bool) option -> unit` |
| val | [`setDebugHooks`](../sig/CL_INTERP.md#val-setdebughooks) | `vm * debug_hooks -> unit` |
| val | [`setDebuggerHook`](../sig/CL_INTERP.md#val-setdebuggerhook) | `vm * (vm * value * restart_frame list -> value list option) option -> unit` |
| val | [`setFun`](../sig/CL_INTERP.md#val-setfun) | `vm * ClCore.fun_name * value -> unit` |
| val | [`setGensymCounter`](../sig/CL_INTERP.md#val-setgensymcounter) | `vm * int -> unit` |
| val | [`setInterruptPollHook`](../sig/CL_INTERP.md#val-setinterruptpollhook) | `vm * (unit -> unit) option -> unit` |
| val | [`setMissingSymbolHook`](../sig/CL_INTERP.md#val-setmissingsymbolhook) | `vm * (unit -> unit) option -> unit` |
| val | [`setOpaqueEqHook`](../sig/CL_INTERP.md#val-setopaqueeqhook) | `(exn * exn -> bool) option -> unit` |
| val | [`setSpecial`](../sig/CL_INTERP.md#val-setspecial) | `vm * {name : string, pkg : string option} * value -> unit` |
| val | [`setStepHook`](../sig/CL_INTERP.md#val-setstephook) | `vm * (ClCore.cl_exp * debug_env -> step_action) option -> unit` |
| val | [`setTraceOutputHook`](../sig/CL_INTERP.md#val-settraceoutputhook) | `vm * (string -> unit) option -> unit` |
| val | [`stepsUsed`](../sig/CL_INTERP.md#val-stepsused) | `vm -> int` |
| val | [`traceFun`](../sig/CL_INTERP.md#val-tracefun) | `vm * ClCore.fun_name -> unit` |
| val | [`tracedFuns`](../sig/CL_INTERP.md#val-tracedfuns) | `vm -> ClCore.fun_name list` |
| val | [`untraceFun`](../sig/CL_INTERP.md#val-untracefun) | `vm * ClCore.fun_name -> unit` |
| val | [`valueEq`](../sig/CL_INTERP.md#val-valueeq) | `value * value -> bool` |
| val | [`valueToString`](../sig/CL_INTERP.md#val-valuetostring) | `value -> string` |

---

<sub>Generated by runedoc from lib/language/lisp/core/cl\_interp.sml; do not edit.</sub>
