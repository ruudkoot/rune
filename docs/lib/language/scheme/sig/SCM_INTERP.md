# signature SCM_INTERP

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_INTERP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/core/scm\_interp\_sig.sml](../../../../../lib/language/scheme/core/scm_interp_sig.sml) |

## Synopsis

```sml
signature SCM_INTERP
structure ScmInterp :> SCM_INTERP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmInterp`](../str/ScmInterp.md) |  | [lib/language/scheme/core/scm\_interp.sml](../../../../../lib/language/scheme/core/scm_interp.sml) |

Reference CPS interpreter for ScmCore
(docs/plans/language/scheme.md, D3 and M6).

Executes [`ScmCore.program`](../sig/SCM_CORE.md#type-program) and [`ScmCore.core_exp`](../sig/SCM_CORE.md#type-core_exp) in continuation-passing
style with proper O(1) tail recursion, multi-shot `call/cc`, `dynamic-wind`
with LCA winder rewinding and re-entrant `call/cc`, `values`/`call-with-values`,
`with-exception-handler`/`raise`/`raise-continuable`, step budgets,
expand-time transformer evaluation, zero-overhead-when-disabled debug hooks,
a fixed-size 64-entry circular tail-call trace ring, and pluggable
[`runtime_hooks`](#type-runtime_hooks) for cross-boundary compilation/eval interop (M10).

## Contents

[Runtime values](#runtime-values) &middot;
[Hooks and configuration](#hooks-and-configuration) &middot;
[Lifecycle and execution](#lifecycle-and-execution) &middot;
[Globals, debugging, and inspection](#globals-debugging-and-inspection)

## Interface

<pre>
signature SCM_INTERP =
sig
  datatype <a href="#type-real_val">real_val</a> =
      <a href="#con-rint">RInt</a> of IntInf.int
    | <a href="#con-rrat">RRat</a> of Rational.t
    | <a href="#con-rflo">RFlo</a> of real
  datatype <a href="#type-value">value</a> =
      <a href="#con-vnull">VNull</a>
    | <a href="#con-vbool">VBool</a> of bool
    | <a href="#con-vvoid">VVoid</a>
    | <a href="#con-veof">VEof</a>
    | <a href="#con-vchar">VChar</a> of int
    | <a href="#con-vint">VInt</a> of IntInf.int
    | <a href="#con-vrat">VRat</a> of Rational.t
    | <a href="#con-vflo">VFlo</a> of real
    | <a href="#con-vcomp">VComp</a> of real_val * real_val
    | <a href="#con-vsym">VSym</a> of string
    | <a href="#con-vstr">VStr</a> of int array * bool
    | <a href="#con-vpair">VPair</a> of value ref * value ref * bool
    | <a href="#con-vvec">VVec</a> of value array * bool
    | <a href="#con-vbytes">VBytes</a> of Word8Array.array * bool
    | <a href="#con-vbox">VBox</a> of value ref
    | <a href="#con-vuninit">VUninit</a>
    | <a href="#con-vmulti">VMulti</a> of value vector
    | <a href="#con-vproc">VProc</a> of proc_rep
    | <a href="#con-vcont">VCont</a> of cont_rep
    | <a href="#con-vopaque">VOpaque</a> of exn
  and <a href="#type-proc_rep">proc_rep</a> =
      <a href="#con-pclosure">PClosure</a> of {
        <a href="#fld-pclosure.id">id</a> : int,
        <a href="#fld-pclosure.uid">uid</a> : int,
        <a href="#fld-pclosure.name">name</a> : string option,
        <a href="#fld-pclosure.clauses">clauses</a> : (ScmCore.arity * int list * ScmCore.core_exp) list,
        <a href="#fld-pclosure.env">env</a> : value IntMap.map,
        <a href="#fld-pclosure.span">span</a> : ScmCore.span
      }
    | <a href="#con-pprim">PPrim</a> of int * string
  and <a href="#type-cont_rep">cont_rep</a> =
      <a href="#con-kreified">KReified</a> of {
        <a href="#fld-kreified.uid">uid</a> : int,
        <a href="#fld-kreified.k">k</a> : value -&gt; outcome,
        <a href="#fld-kreified.winders">winders</a> : winder_frame list,
        <a href="#fld-kreified.handlers">handlers</a> : value list,
        <a href="#fld-kreified.params">params</a> : (int * value) list
      }
  and <a href="#type-winder_frame">winder_frame</a> = <a href="#con-winder">Winder</a> of {
    <a href="#fld-winder.id">id</a> : int,
    <a href="#fld-winder.beforefn">beforeFn</a> : value,
    <a href="#fld-winder.afterfn">afterFn</a> : value
  }
  and <a href="#type-outcome">outcome</a> =
      <a href="#con-done">Done</a> of value
    | <a href="#con-uncaught">Uncaught</a> of value
    | <a href="#con-steplimit">StepLimit</a>
  datatype <a href="#type-prim_result">prim_result</a> =
      <a href="#con-primval">PrimVal</a> of value
    | <a href="#con-primraise">PrimRaise</a> of value
  type <a href="#type-tail_entry">tail_entry</a> = {
    <a href="#fld-tail_entry.name">name</a> : string,
    <a href="#fld-tail_entry.span">span</a> : ScmCore.span,
    <a href="#fld-tail_entry.argc">argc</a> : int
  }
  type <a href="#type-debug_hooks">debug_hooks</a> = {
    <a href="#fld-debug_hooks.oncall">onCall</a> : (string * ScmCore.span * value list -&gt; unit) option,
    <a href="#fld-debug_hooks.onreturn">onReturn</a> : (string * ScmCore.span * value -&gt; unit) option,
    <a href="#fld-debug_hooks.ontailcall">onTailCall</a> : (string * ScmCore.span * value list -&gt; unit) option,
    <a href="#fld-debug_hooks.onraise">onRaise</a> : (value * ScmCore.span -&gt; unit) option,
    <a href="#fld-debug_hooks.onstep">onStep</a> : (ScmCore.core_exp -&gt; unit) option
  }
  type <a href="#type-debug_env">debug_env</a>
  type <a href="#type-frame_info">frame_info</a> = {
    <a href="#fld-frame_info.name">name</a> : string,
    <a href="#fld-frame_info.span">span</a> : ScmCore.span,
    <a href="#fld-frame_info.istail">isTail</a> : bool,
    <a href="#fld-frame_info.args">args</a> : value list,
    <a href="#fld-frame_info.paramstamps">paramStamps</a> : int list,
    <a href="#fld-frame_info.env">env</a> : debug_env
  }
  type <a href="#type-runtime_hooks">runtime_hooks</a> = {
    <a href="#fld-runtime_hooks.getwinders">getWinders</a> : unit -&gt; winder_frame list,
    <a href="#fld-runtime_hooks.setwinders">setWinders</a> : winder_frame list -&gt; unit,
    <a href="#fld-runtime_hooks.gethandlers">getHandlers</a> : unit -&gt; value list,
    <a href="#fld-runtime_hooks.sethandlers">setHandlers</a> : value list -&gt; unit,
    <a href="#fld-runtime_hooks.getparams">getParams</a> : unit -&gt; (int * value) list,
    <a href="#fld-runtime_hooks.setparams">setParams</a> : (int * value) list -&gt; unit,
    <a href="#fld-runtime_hooks.reifycont">reifyCont</a> : {
      k : value -&gt; outcome,
      winders : winder_frame list,
      handlers : value list,
      params : (int * value) list
    } -&gt; value,
    <a href="#fld-runtime_hooks.invokecont">invokeCont</a> : value * value -&gt; outcome option,
    <a href="#fld-runtime_hooks.liftcont">liftCont</a> : (value -&gt; outcome) -&gt; value
  }
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.steps">steps</a> : int option,
    <a href="#fld-config.debug">debug</a> : debug_hooks,
    <a href="#fld-config.extraprims">extraPrims</a> : (string * (value list -&gt; prim_result)) list,
    <a href="#fld-config.applyopaque">applyOpaque</a> : (value * value list * (value -&gt; outcome) * ScmCore.span -&gt; outcome option) option
  }
  val <a href="#val-defaultdebughooks">defaultDebugHooks</a> : debug_hooks
  val <a href="#val-defaultruntimehooks">defaultRuntimeHooks</a> : unit -&gt; runtime_hooks
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  type <a href="#type-vm">vm</a>
  val <a href="#val-create">create</a> : ScmCore.program * config -&gt; vm
  val <a href="#val-createwithhooks">createWithHooks</a> : ScmCore.program * config * runtime_hooks -&gt; vm
  val <a href="#val-run">run</a> : vm -&gt; outcome
  val <a href="#val-runprogram">runProgram</a> : ScmCore.program * config -&gt; outcome
  val <a href="#val-evalexp">evalExp</a> : vm * ScmCore.core_exp -&gt; outcome
  val <a href="#val-evalwithenv">evalWithEnv</a> : vm * (int * value) list * ScmCore.core_exp -&gt; outcome
  val <a href="#val-apply">apply</a> : vm * value * value list -&gt; outcome
  val <a href="#val-loadprogram">loadProgram</a> : vm * ScmCore.program -&gt; outcome
  val <a href="#val-getglobal">getGlobal</a> : vm * ScmCore.lib_ref * int -&gt; value option
  val <a href="#val-setglobal">setGlobal</a> : vm * ScmCore.lib_ref * int * value -&gt; unit
  val <a href="#val-setdebughooks">setDebugHooks</a> : vm * debug_hooks -&gt; unit
  val <a href="#val-setframehook">setFrameHook</a> : vm * (frame_info -&gt; (value -&gt; unit) option) option -&gt; unit
  val <a href="#val-setstepenvhook">setStepEnvHook</a> : vm * (ScmCore.core_exp * debug_env -&gt; unit) option -&gt; unit
  val <a href="#val-debugenvlookup">debugEnvLookup</a> : debug_env * int -&gt; value option
  val <a href="#val-debugenvbindings">debugEnvBindings</a> : debug_env -&gt; (int * value) list
  val <a href="#val-setinterruptpollhook">setInterruptPollHook</a> : vm * (unit -&gt; unit) option -&gt; unit
  val <a href="#val-setopaqueprochook">setOpaqueProcHook</a> : vm * (exn -&gt; bool) option -&gt; unit
  val <a href="#val-hasexnhandlers">hasExnHandlers</a> : vm -&gt; bool
  val <a href="#val-unwrapdebugvalue">unwrapDebugValue</a> : value -&gt; value
  val <a href="#val-tailtrace">tailTrace</a> : vm -&gt; tail_entry list
  val <a href="#val-cleartailtrace">clearTailTrace</a> : vm -&gt; unit
  val <a href="#val-stepsused">stepsUsed</a> : vm -&gt; int
  val <a href="#val-consttovalue">constToValue</a> : ScmCore.const_datum -&gt; value
  val <a href="#val-valueeq">valueEq</a> : value * value -&gt; bool
  val <a href="#val-valuetostring">valueToString</a> : value -&gt; string
end
</pre>

## Runtime values

### <a name="type-real_val"></a>`real_val`

```sml
datatype real_val =
    RInt of IntInf.int
  | RRat of Rational.t
  | RFlo of real
```

Real component of an exact or inexact complex number.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rint"></a>`RInt` | `IntInf.int` |  |
| <a name="con-rrat"></a>`RRat` | `Rational.t` |  |
| <a name="con-rflo"></a>`RFlo` | `real` |  |

### <a name="type-value"></a>`value`

```sml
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
```

Interpreter runtime value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vnull"></a>`VNull` |  |  |
| <a name="con-vbool"></a>`VBool` | `bool` |  |
| <a name="con-vvoid"></a>`VVoid` |  |  |
| <a name="con-veof"></a>`VEof` |  |  |
| <a name="con-vchar"></a>`VChar` | `int` |  |
| <a name="con-vint"></a>`VInt` | `IntInf.int` |  |
| <a name="con-vrat"></a>`VRat` | `Rational.t` |  |
| <a name="con-vflo"></a>`VFlo` | `real` |  |
| <a name="con-vcomp"></a>`VComp` | `real_val * real_val` |  |
| <a name="con-vsym"></a>`VSym` | `string` |  |
| <a name="con-vstr"></a>`VStr` | `int array * bool` |  |
| <a name="con-vpair"></a>`VPair` | `value ref * value ref * bool` |  |
| <a name="con-vvec"></a>`VVec` | `value array * bool` |  |
| <a name="con-vbytes"></a>`VBytes` | `Word8Array.array * bool` |  |
| <a name="con-vbox"></a>`VBox` | `value ref` |  |
| <a name="con-vuninit"></a>`VUninit` |  |  |
| <a name="con-vmulti"></a>`VMulti` | `value vector` |  |
| <a name="con-vproc"></a>`VProc` | `proc_rep` |  |
| <a name="con-vcont"></a>`VCont` | `cont_rep` |  |
| <a name="con-vopaque"></a>`VOpaque` | `exn` |  |

### <a name="type-proc_rep"></a>`proc_rep`

```sml
datatype proc_rep =
    PClosure of {
      id : int,
      uid : int,
      name : string option,
      clauses : (ScmCore.arity * int list * ScmCore.core_exp) list,
      env : value IntMap.map,
      span : ScmCore.span
    }
  | PPrim of int * string
```

Procedure value representation: user closure or built-in primitive.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pclosure"></a>`PClosure` | `{ id : int, uid : int, name : string option, clauses : (ScmCore.arity * int list * ScmCore.core_exp) list, env : value IntMap.map, span : ScmCore.span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pclosure.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pclosure.uid"></a>`uid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pclosure.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pclosure.clauses"></a>`clauses` | `(ScmCore.arity * int list * ScmCore.core_exp) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pclosure.env"></a>`env` | `value IntMap.map` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pclosure.span"></a>`span` | `ScmCore.span` |  |
| <a name="con-pprim"></a>`PPrim` | `int * string` |  |

### <a name="type-cont_rep"></a>`cont_rep`

```sml
datatype cont_rep =
    KReified of {
      uid : int,
      k : value -> outcome,
      winders : winder_frame list,
      handlers : value list,
      params : (int * value) list
    }
```

Reified first-class continuation carrying dynamic winders, handlers, and parameters.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kreified"></a>`KReified` | `{ uid : int, k : value -> outcome, winders : winder_frame list, handlers : value list, params : (int * value) list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kreified.uid"></a>`uid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kreified.k"></a>`k` | `value -> outcome` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kreified.winders"></a>`winders` | `winder_frame list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kreified.handlers"></a>`handlers` | `value list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kreified.params"></a>`params` | `(int * value) list` |  |

### <a name="type-winder_frame"></a>`winder_frame`

```sml
datatype winder_frame = Winder of {
  id : int,
  beforeFn : value,
  afterFn : value
}
```

Active `dynamic-wind` entry stored on the dynamic winder chain.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-winder"></a>`Winder` | `{ id : int, beforeFn : value, afterFn : value }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-winder.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-winder.beforefn"></a>`beforeFn` | `value` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-winder.afterfn"></a>`afterFn` | `value` |  |

### <a name="type-outcome"></a>`outcome`

```sml
datatype outcome =
    Done of value
  | Uncaught of value
  | StepLimit
```

Outcome of running a core program, expression, or procedure call.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-done"></a>`Done` | `value` | normal completion returning [`value`](#type-value) (or [`VMulti`](#con-vmulti)) |
| <a name="con-uncaught"></a>`Uncaught` | `value` | unhandled Scheme exception object |
| <a name="con-steplimit"></a>`StepLimit` |  | step budget exhausted |

## Hooks and configuration

### <a name="type-prim_result"></a>`prim_result`

```sml
datatype prim_result =
    PrimVal of value
  | PrimRaise of value
```

Result returned by a custom primitive registered in `extraPrims`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-primval"></a>`PrimVal` | `value` |  |
| <a name="con-primraise"></a>`PrimRaise` | `value` |  |

### <a name="type-tail_entry"></a>`tail_entry`

```sml
type tail_entry = {
  name : string,
  span : ScmCore.span,
  argc : int
}
```

Entry recorded in the fixed-size 64-entry circular tail-call trace ring.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tail_entry.name"></a>`name` | `string` |  |
| <a name="fld-tail_entry.span"></a>`span` | `ScmCore.span` |  |
| <a name="fld-tail_entry.argc"></a>`argc` | `int` |  |

### <a name="type-debug_hooks"></a>`debug_hooks`

```sml
type debug_hooks = {
  onCall : (string * ScmCore.span * value list -> unit) option,
  onReturn : (string * ScmCore.span * value -> unit) option,
  onTailCall : (string * ScmCore.span * value list -> unit) option,
  onRaise : (value * ScmCore.span -> unit) option,
  onStep : (ScmCore.core_exp -> unit) option
}
```

Optional debugger callbacks; when all fields are `NONE`, evaluation runs
with zero hook/closure overhead.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-debug_hooks.oncall"></a>`onCall` | `(string * ScmCore.span * value list -> unit) option` |  |
| <a name="fld-debug_hooks.onreturn"></a>`onReturn` | `(string * ScmCore.span * value -> unit) option` |  |
| <a name="fld-debug_hooks.ontailcall"></a>`onTailCall` | `(string * ScmCore.span * value list -> unit) option` |  |
| <a name="fld-debug_hooks.onraise"></a>`onRaise` | `(value * ScmCore.span -> unit) option` |  |
| <a name="fld-debug_hooks.onstep"></a>`onStep` | `(ScmCore.core_exp -> unit) option` |  |

### <a name="type-debug_env"></a>`debug_env`

```sml
type debug_env
```

Opaque lexical environment snapshot for debugger frame inspection.

### <a name="type-frame_info"></a>`frame_info`

```sml
type frame_info = {
  name : string,
  span : ScmCore.span,
  isTail : bool,
  args : value list,
  paramStamps : int list,
  env : debug_env
}
```

Active call/frame metadata passed to [`setFrameHook`](#val-setframehook) during debugging.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frame_info.name"></a>`name` | `string` |  |
| <a name="fld-frame_info.span"></a>`span` | `ScmCore.span` |  |
| <a name="fld-frame_info.istail"></a>`isTail` | `bool` |  |
| <a name="fld-frame_info.args"></a>`args` | `value list` |  |
| <a name="fld-frame_info.paramstamps"></a>`paramStamps` | `int list` |  |
| <a name="fld-frame_info.env"></a>`env` | `debug_env` |  |

### <a name="type-runtime_hooks"></a>`runtime_hooks`

```sml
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
```

State adapter linking dynamic extent and continuations to an external
runtime, defaulting to private in-memory refs for standalone execution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-runtime_hooks.getwinders"></a>`getWinders` | `unit -> winder_frame list` |  |
| <a name="fld-runtime_hooks.setwinders"></a>`setWinders` | `winder_frame list -> unit` |  |
| <a name="fld-runtime_hooks.gethandlers"></a>`getHandlers` | `unit -> value list` |  |
| <a name="fld-runtime_hooks.sethandlers"></a>`setHandlers` | `value list -> unit` |  |
| <a name="fld-runtime_hooks.getparams"></a>`getParams` | `unit -> (int * value) list` |  |
| <a name="fld-runtime_hooks.setparams"></a>`setParams` | `(int * value) list -> unit` |  |
| <a name="fld-runtime_hooks.reifycont"></a>`reifyCont` | `{ k : value -> outcome, winders : winder_frame list, handlers : value list, params : (int * value) list } -> value` |  |
| <a name="fld-runtime_hooks.invokecont"></a>`invokeCont` | `value * value -> outcome option` |  |
| <a name="fld-runtime_hooks.liftcont"></a>`liftCont` | `(value -> outcome) -> value` |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  steps : int option,
  debug : debug_hooks,
  extraPrims : (string * (value list -> prim_result)) list,
  applyOpaque : (value * value list * (value -> outcome) * ScmCore.span -> outcome option) option
}
```

Interpreter configuration options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.steps"></a>`steps` | `int option` |  |
| <a name="fld-config.debug"></a>`debug` | `debug_hooks` |  |
| <a name="fld-config.extraprims"></a>`extraPrims` | `(string * (value list -> prim_result)) list` |  |
| <a name="fld-config.applyopaque"></a>`applyOpaque` | `(value * value list * (value -> outcome) * ScmCore.span -> outcome option) option` |  |

### <a name="val-defaultdebughooks"></a>`defaultDebugHooks`

```sml
val defaultDebugHooks : debug_hooks
```

Default debug hooks: all callbacks `NONE` (zero overhead).

### <a name="val-defaultruntimehooks"></a>`defaultRuntimeHooks`

```sml
val defaultRuntimeHooks : unit -> runtime_hooks
```

`defaultRuntimeHooks ()` returns fresh private refs for winders,
exception handlers, and parameters, plus native [`VCont`](#con-vcont) reification.

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default configuration: unlimited steps, disabled debug hooks, no extra
primitives, and no opaque-value applicator.

### <a name="type-vm"></a>`vm`

```sml
type vm
```

Opaque live interpreter instance.

## Lifecycle and execution

### <a name="val-create"></a>`create`

```sml
val create : ScmCore.program * config -> vm
```

`create (prog, cfg)` initializes a VM with private `defaultRuntimeHooks ()`.

### <a name="val-createwithhooks"></a>`createWithHooks`

```sml
val createWithHooks : ScmCore.program * config * runtime_hooks -> vm
```

`createWithHooks (prog, cfg, hooks)` initializes a VM bound to `hooks`.

### <a name="val-run"></a>`run`

```sml
val run : vm -> outcome
```

`run vm` executes the initializer expression of the program in `vm`.

### <a name="val-runprogram"></a>`runProgram`

```sml
val runProgram : ScmCore.program * config -> outcome
```

`runProgram (prog, cfg)` creates a VM and executes the initializer expression of `prog`.

### <a name="val-evalexp"></a>`evalExp`

```sml
val evalExp : vm * ScmCore.core_exp -> outcome
```

`evalExp (vm, exp)` evaluates `exp` in `vm`'s current global state.

### <a name="val-evalwithenv"></a>`evalWithEnv`

```sml
val evalWithEnv : vm * (int * value) list * ScmCore.core_exp -> outcome
```

`evalWithEnv (vm, env, exp)` evaluates `exp` with initial lexical
bindings `env` in `vm`'s current global state.

### <a name="val-apply"></a>`apply`

```sml
val apply : vm * value * value list -> outcome
```

`apply (vm, proc, args)` applies procedure or continuation `proc` to `args`
inside `vm`.

### <a name="val-loadprogram"></a>`loadProgram`

```sml
val loadProgram : vm * ScmCore.program -> outcome
```

`loadProgram (vm, unitProg)` registers new global slots from `unitProg`
while preserving existing globals, then runs its initializer expression.

## Globals, debugging, and inspection

### <a name="val-getglobal"></a>`getGlobal`

```sml
val getGlobal : vm * ScmCore.lib_ref * int -> value option
```

`getGlobal (vm, lib, slot)` returns `SOME v` if initialized, or `NONE`.

### <a name="val-setglobal"></a>`setGlobal`

```sml
val setGlobal : vm * ScmCore.lib_ref * int * value -> unit
```

`setGlobal (vm, lib, slot, v)` stores `v` into `(lib, slot)`.

### <a name="val-setdebughooks"></a>`setDebugHooks`

```sml
val setDebugHooks : vm * debug_hooks -> unit
```

`setDebugHooks (vm, hooks)` installs or clears debugger callbacks on `vm`.

### <a name="val-setframehook"></a>`setFrameHook`

```sml
val setFrameHook : vm * (frame_info -> (value -> unit) option) option -> unit
```

`setFrameHook (vm, hookOpt)` installs or clears a call/closure frame
inspection callback on `vm`.

Zero call overhead when `NONE` and other non-raise debug hooks are `NONE`.

### <a name="val-setstepenvhook"></a>`setStepEnvHook`

```sml
val setStepEnvHook : vm * (ScmCore.core_exp * debug_env -> unit) option -> unit
```

`setStepEnvHook (vm, hookOpt)` installs or clears a per-expression step
callback receiving `(exp, env)`.

### <a name="val-debugenvlookup"></a>`debugEnvLookup`

```sml
val debugEnvLookup : debug_env * int -> value option
```

`debugEnvLookup (env, stamp)` looks up `stamp` inside `env`.

### <a name="val-debugenvbindings"></a>`debugEnvBindings`

```sml
val debugEnvBindings : debug_env -> (int * value) list
```

`debugEnvBindings env` returns all `(stamp, value)` bindings in `env`.

### <a name="val-setinterruptpollhook"></a>`setInterruptPollHook`

```sml
val setInterruptPollHook : vm * (unit -> unit) option -> unit
```

`setInterruptPollHook (vm, hookOpt)` installs or clears a callback invoked
when `Ctrl-C` ([`SML90.Interrupt`](../../../basis/sig/SML90.md#exn-interrupt)) is polled during evaluation.

### <a name="val-setopaqueprochook"></a>`setOpaqueProcHook`

```sml
val setOpaqueProcHook : vm * (exn -> bool) option -> unit
```

`setOpaqueProcHook (vm, predOpt)` installs or clears a predicate used by
`procedure?` to identify callable [`VOpaque`](#con-vopaque) values on `vm`.

### <a name="val-hasexnhandlers"></a>`hasExnHandlers`

```sml
val hasExnHandlers : vm -> bool
```

`hasExnHandlers vm` returns `true` iff at least one dynamic exception
handler is currently active on `vm`.

### <a name="val-unwrapdebugvalue"></a>`unwrapDebugValue`

```sml
val unwrapDebugValue : value -> value
```

`unwrapDebugValue v` dereferences internal mutable variable/letrec\*
cell wrappers for debugger inspection.

### <a name="val-tailtrace"></a>`tailTrace`

```sml
val tailTrace : vm -> tail_entry list
```

`tailTrace vm` returns up to 64 recent tail calls from most recent to oldest.

### <a name="val-cleartailtrace"></a>`clearTailTrace`

```sml
val clearTailTrace : vm -> unit
```

`clearTailTrace vm` resets the 64-entry circular tail-call trace ring.

### <a name="val-stepsused"></a>`stepsUsed`

```sml
val stepsUsed : vm -> int
```

`stepsUsed vm` returns the number of evaluation steps executed in the most
recent [`run`](#val-run), [`evalExp`](#val-evalexp), [`evalWithEnv`](#val-evalwithenv), [`apply`](#val-apply), or [`loadProgram`](#val-loadprogram).

### <a name="val-consttovalue"></a>`constToValue`

```sml
val constToValue : ScmCore.const_datum -> value
```

`constToValue d` materializes a [`ScmCore.const_datum`](../sig/SCM_CORE.md#type-const_datum) (including cyclic
`CGraph` graphs) as an immutable interpreter [`value`](#type-value).

### <a name="val-valueeq"></a>`valueEq`

```sml
val valueEq : value * value -> bool
```

`valueEq (a, b)` tests Scheme `equal?` structural equivalence with cycle
termination.

### <a name="val-valuetostring"></a>`valueToString`

```sml
val valueToString : value -> string
```

`valueToString v` formats `v` as a readable Scheme value string.

---

<sub>Generated by runedoc from lib/language/scheme/core/scm\_interp\_sig.sml; do not edit.</sub>
