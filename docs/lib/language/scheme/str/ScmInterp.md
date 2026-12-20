# structure ScmInterp

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ScmInterp**

|  |  |
| --- | --- |
| Signature | [`SCM_INTERP`](../sig/SCM_INTERP.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/language/scheme/core/scm\_interp.sml](../../../../../lib/language/scheme/core/scm_interp.sml) |

## Synopsis

```sml
structure ScmInterp :> SCM_INTERP
```

## Members

What each means is on [`SCM_INTERP`](../sig/SCM_INTERP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`config`](../sig/SCM_INTERP.md#type-config) | `{applyOpaque : (value * value list * (value -> outcome) * {col : int, file : string, line : int} -> outcome option) option, debug : debug_hooks, extraPrims : (string * (value list -> prim_result)) list, steps : int option}` |
| datatype | [`cont_rep`](../sig/SCM_INTERP.md#type-cont_rep) | `KReified` |
| type | [`debug_env`](../sig/SCM_INTERP.md#type-debug_env) | *a type of its own* |
| type | [`debug_hooks`](../sig/SCM_INTERP.md#type-debug_hooks) | `{onCall : (string * {col : int, file : string, line : int} * value list -> unit) option, onRaise : (value * {col : int, file : string, line : int} -> unit) option, onReturn : (string * {col : int, file : string, line : int} * value -> unit) option, onStep : (ScmCore.core_exp -> unit) option, onTailCall : (string * {col : int, file : string, line : int} * value list -> unit) option}` |
| type | [`frame_info`](../sig/SCM_INTERP.md#type-frame_info) | `{args : value list, env : debug_env, isTail : bool, name : string, paramStamps : int list, span : {col : int, file : string, line : int}}` |
| datatype | [`outcome`](../sig/SCM_INTERP.md#type-outcome) | `Done` &#124; `Uncaught` &#124; `StepLimit` |
| datatype | [`prim_result`](../sig/SCM_INTERP.md#type-prim_result) | `PrimVal` &#124; `PrimRaise` |
| datatype | [`proc_rep`](../sig/SCM_INTERP.md#type-proc_rep) | `PClosure` &#124; `PPrim` |
| datatype | [`real_val`](../sig/SCM_INTERP.md#type-real_val) | `RInt` &#124; `RRat` &#124; `RFlo` |
| type | [`runtime_hooks`](../sig/SCM_INTERP.md#type-runtime_hooks) | `{getHandlers : unit -> value list, getParams : unit -> (int * value) list, getWinders : unit -> winder_frame list, invokeCont : value * value -> outcome option, liftCont : (value -> outcome) -> value, reifyCont : {handlers : value list, k : value -> outcome, params : (int * value) list, winders : winder_frame list} -> value, setHandlers : value list -> unit, setParams : (int * value) list -> unit, setWinders : winder_frame list -> unit}` |
| type | [`tail_entry`](../sig/SCM_INTERP.md#type-tail_entry) | `{argc : int, name : string, span : {col : int, file : string, line : int}}` |
| datatype | [`value`](../sig/SCM_INTERP.md#type-value) | `VNull` &#124; `VBool` &#124; `VVoid` &#124; `VEof` &#124; `VChar` &#124; `VInt` &#124; `VRat` &#124; `VFlo` &#124; `VComp` &#124; `VSym` &#124; `VStr` &#124; `VPair` &#124; `VVec` &#124; `VBytes` &#124; `VBox` &#124; `VUninit` &#124; `VMulti` &#124; `VProc` &#124; `VCont` &#124; `VOpaque` |
| type | [`vm`](../sig/SCM_INTERP.md#type-vm) | *a type of its own* |
| datatype | [`winder_frame`](../sig/SCM_INTERP.md#type-winder_frame) | `Winder` |
| val | [`apply`](../sig/SCM_INTERP.md#val-apply) | `vm * value * value list -> outcome` |
| val | [`clearTailTrace`](../sig/SCM_INTERP.md#val-cleartailtrace) | `vm -> unit` |
| val | [`constToValue`](../sig/SCM_INTERP.md#val-consttovalue) | `ScmCore.const_datum -> value` |
| val | [`create`](../sig/SCM_INTERP.md#val-create) | `{globals : ({libPath : string list, name : string} * int * string) list, init : ScmCore.core_exp} * config -> vm` |
| val | [`createWithHooks`](../sig/SCM_INTERP.md#val-createwithhooks) | `{globals : ({libPath : string list, name : string} * int * string) list, init : ScmCore.core_exp} * config * runtime_hooks -> vm` |
| val | [`debugEnvBindings`](../sig/SCM_INTERP.md#val-debugenvbindings) | `debug_env -> (int * value) list` |
| val | [`debugEnvLookup`](../sig/SCM_INTERP.md#val-debugenvlookup) | `debug_env * int -> value option` |
| val | [`defaultConfig`](../sig/SCM_INTERP.md#val-defaultconfig) | `config` |
| val | [`defaultDebugHooks`](../sig/SCM_INTERP.md#val-defaultdebughooks) | `debug_hooks` |
| val | [`defaultRuntimeHooks`](../sig/SCM_INTERP.md#val-defaultruntimehooks) | `unit -> runtime_hooks` |
| val | [`evalExp`](../sig/SCM_INTERP.md#val-evalexp) | `vm * ScmCore.core_exp -> outcome` |
| val | [`evalWithEnv`](../sig/SCM_INTERP.md#val-evalwithenv) | `vm * (int * value) list * ScmCore.core_exp -> outcome` |
| val | [`getGlobal`](../sig/SCM_INTERP.md#val-getglobal) | `vm * {libPath : string list, name : string} * int -> value option` |
| val | [`hasExnHandlers`](../sig/SCM_INTERP.md#val-hasexnhandlers) | `vm -> bool` |
| val | [`loadProgram`](../sig/SCM_INTERP.md#val-loadprogram) | `vm * {globals : ({libPath : string list, name : string} * int * string) list, init : ScmCore.core_exp} -> outcome` |
| val | [`run`](../sig/SCM_INTERP.md#val-run) | `vm -> outcome` |
| val | [`runProgram`](../sig/SCM_INTERP.md#val-runprogram) | `{globals : ({libPath : string list, name : string} * int * string) list, init : ScmCore.core_exp} * config -> outcome` |
| val | [`setDebugHooks`](../sig/SCM_INTERP.md#val-setdebughooks) | `vm * debug_hooks -> unit` |
| val | [`setFrameHook`](../sig/SCM_INTERP.md#val-setframehook) | `vm * (frame_info -> (value -> unit) option) option -> unit` |
| val | [`setGlobal`](../sig/SCM_INTERP.md#val-setglobal) | `vm * {libPath : string list, name : string} * int * value -> unit` |
| val | [`setInterruptPollHook`](../sig/SCM_INTERP.md#val-setinterruptpollhook) | `vm * (unit -> unit) option -> unit` |
| val | [`setOpaqueProcHook`](../sig/SCM_INTERP.md#val-setopaqueprochook) | `vm * (exn -> bool) option -> unit` |
| val | [`setStepEnvHook`](../sig/SCM_INTERP.md#val-setstepenvhook) | `vm * (ScmCore.core_exp * debug_env -> unit) option -> unit` |
| val | [`stepsUsed`](../sig/SCM_INTERP.md#val-stepsused) | `vm -> int` |
| val | [`tailTrace`](../sig/SCM_INTERP.md#val-tailtrace) | `vm -> tail_entry list` |
| val | [`unwrapDebugValue`](../sig/SCM_INTERP.md#val-unwrapdebugvalue) | `value -> value` |
| val | [`valueEq`](../sig/SCM_INTERP.md#val-valueeq) | `value * value -> bool` |
| val | [`valueToString`](../sig/SCM_INTERP.md#val-valuetostring) | `value -> string` |

---

<sub>Generated by runedoc from lib/language/scheme/core/scm\_interp.sml; do not edit.</sub>
