# signature CL_INTERP

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_INTERP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 53 of 53 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/core/cl\_interp\_sig.sml](../../../../../lib/language/lisp/core/cl_interp_sig.sml) |

## Synopsis

```sml
signature CL_INTERP
structure ClInterp :> CL_INTERP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClInterp`](../str/ClInterp.md) |  | [lib/language/lisp/core/cl\_interp.sml](../../../../../lib/language/lisp/core/cl_interp.sml) |

Direct-style reference interpreter for ClCore
(docs/plans/language/lisp.md, D3, D4, and M6).

Executes [`ClCore.program`](../sig/CL_CORE.md#type-program) and [`ClCore.cl_exp`](../sig/CL_CORE.md#type-cl_exp) in direct style with full
`lambda_spec` binding, multiple values (`VALUES`, `MULTIPLE-VALUE-CALL`,
`MULTIPLE-VALUE-PROG1`), live-extent `BLOCK`/`RETURN-FROM` and O(1)-stack
`TAGBODY`/`GO` (`CONTROL-ERROR` on expired exits), `CATCH`/`THROW`,
`UNWIND-PROTECT` with MV preservation and CLHS section 5.2 cleanup override,
shallow `SpecBind`/`Progv`, `LoadTimeValue`, non-unwinding
`HANDLER-BIND`/`RESTART-BIND`/`SIGNAL`, and REPL/debugger hooks (M29/M30).

## Contents

[Runtime values and dynamic control frames](#runtime-values-and-dynamic-control-frames) &middot;
[Configuration, runtime hooks, and debugger inspection](#configuration-runtime-hooks-and-debugger-inspection) &middot;
[Lifecycle and execution](#lifecycle-and-execution) &middot;
[Symbols, specials, debugging, and inspection](#symbols-specials-debugging-and-inspection)

## Interface

<pre>
signature CL_INTERP =
sig
  datatype <a href="#type-real_val">real_val</a> =
      <a href="#con-rint">RInt</a> of IntInf.int
    | <a href="#con-rrat">RRat</a> of Rational.t
    | <a href="#con-rsflo">RSFlo</a> of real
    | <a href="#con-rdflo">RDFlo</a> of real
  datatype <a href="#type-value">value</a> =
      <a href="#con-vnil">VNil</a>
    | <a href="#con-vt">VT</a>
    | <a href="#con-vchar">VChar</a> of int
    | <a href="#con-vfix">VFix</a> of IntInf.int
    | <a href="#con-vrat">VRat</a> of Rational.t
    | <a href="#con-vsfloat">VSFloat</a> of real
    | <a href="#con-vdfloat">VDFloat</a> of real
    | <a href="#con-vcomp">VComp</a> of real_val * real_val
    | <a href="#con-vsym">VSym</a> of {<a href="#fld-vsym.id">id</a> : int, <a href="#fld-vsym.pkg">pkg</a> : string option, <a href="#fld-vsym.name">name</a> : string, <a href="#fld-vsym.uninterned">uninterned</a> : bool}
    | <a href="#con-vstr">VStr</a> of int array * bool
    | <a href="#con-vcons">VCons</a> of {<a href="#fld-vcons.id">id</a> : int, <a href="#fld-vcons.car">car</a> : value ref, <a href="#fld-vcons.cdr">cdr</a> : value ref, <a href="#fld-vcons.host">host</a> : exn option ref}
    | <a href="#con-vvec">VVec</a> of {<a href="#fld-vvec.id">id</a> : int, <a href="#fld-vvec.elems">elems</a> : value array}
    | <a href="#con-vbitvec">VBitVec</a> of {<a href="#fld-vbitvec.id">id</a> : int, <a href="#fld-vbitvec.bits">bits</a> : bool array}
    | <a href="#con-varray">VArray</a> of {<a href="#fld-varray.id">id</a> : int, <a href="#fld-varray.dims">dims</a> : int list, <a href="#fld-varray.data">data</a> : value array, <a href="#fld-varray.fillptr">fillPtr</a> : int option ref}
    | <a href="#con-vhashtab">VHashTab</a> of {<a href="#fld-vhashtab.id">id</a> : int, <a href="#fld-vhashtab.test">test</a> : string, <a href="#fld-vhashtab.entries">entries</a> : (value * value) list ref}
    | <a href="#con-vfun">VFun</a> of fun_rep
    | <a href="#con-vcondition">VCondition</a> of {<a href="#fld-vcondition.condtype">condType</a> : ClCore.sym_ref, <a href="#fld-vcondition.message">message</a> : string, <a href="#fld-vcondition.slots">slots</a> : (string * value) list}
    | <a href="#con-vpath">VPath</a> of string
    | <a href="#con-vopaque">VOpaque</a> of exn
  and <a href="#type-fun_rep">fun_rep</a> =
      <a href="#con-fclosure">FClosure</a> of {
        <a href="#fld-fclosure.id">id</a> : int,
        <a href="#fld-fclosure.uid">uid</a> : int,
        <a href="#fld-fclosure.name">name</a> : ClCore.fun_name option,
        <a href="#fld-fclosure.spec">spec</a> : ClCore.lambda_spec,
        <a href="#fld-fclosure.body">body</a> : ClCore.cl_exp,
        <a href="#fld-fclosure.env">env</a> : value ref IntMap.map,
        <a href="#fld-fclosure.blockenv">blockEnv</a> : (int * bool ref) IntMap.map,
        <a href="#fld-fclosure.tagenv">tagEnv</a> : (int * bool ref) IntMap.map,
        <a href="#fld-fclosure.span">span</a> : ClCore.span
      }
    | <a href="#con-fprim">FPrim</a> of string
  type <a href="#type-handler_frame">handler_frame</a> = {
    <a href="#fld-handler_frame.condtype">condType</a> : ClCore.sym_ref,
    <a href="#fld-handler_frame.handler">handler</a> : value
  }
  type <a href="#type-restart_frame">restart_frame</a> = {
    <a href="#fld-restart_frame.name">name</a> : ClCore.sym_ref,
    <a href="#fld-restart_frame.function">function</a> : value,
    <a href="#fld-restart_frame.interactive">interactive</a> : value option,
    <a href="#fld-restart_frame.report">report</a> : value option,
    <a href="#fld-restart_frame.test">test</a> : value option,
    <a href="#fld-restart_frame.conditions">conditions</a> : value list ref
  }
  datatype <a href="#type-outcome">outcome</a> =
      <a href="#con-done">Done</a> of value list
    | <a href="#con-uncaught">Uncaught</a> of value
    | <a href="#con-steplimit">StepLimit</a>
  datatype <a href="#type-prim_result">prim_result</a> =
      <a href="#con-primmv">PrimMV</a> of value list
    | <a href="#con-primsignal">PrimSignal</a> of value
  datatype <a href="#type-step_action">step_action</a> =
      <a href="#con-stepcontinue">StepContinue</a>
    | <a href="#con-stepinto">StepInto</a>
    | <a href="#con-stepover">StepOver</a>
    | <a href="#con-stepabort">StepAbort</a>
  type <a href="#type-debug_env">debug_env</a>
  type <a href="#type-frame_info">frame_info</a> = {
    <a href="#fld-frame_info.id">id</a> : int,
    <a href="#fld-frame_info.name">name</a> : string,
    <a href="#fld-frame_info.span">span</a> : ClCore.span,
    <a href="#fld-frame_info.args">args</a> : value list,
    <a href="#fld-frame_info.env">env</a> : debug_env
  }
  type <a href="#type-debug_hooks">debug_hooks</a> = {
    <a href="#fld-debug_hooks.oncall">onCall</a> : (string * ClCore.span * value list -&gt; unit) option,
    <a href="#fld-debug_hooks.onreturn">onReturn</a> : (string * ClCore.span * value list -&gt; unit) option,
    <a href="#fld-debug_hooks.onstep">onStep</a> : (ClCore.cl_exp * debug_env -&gt; step_action) option,
    <a href="#fld-debug_hooks.onsignal">onSignal</a> : (value * ClCore.span -&gt; unit) option
  }
  type <a href="#type-runtime_hooks">runtime_hooks</a> = {
    <a href="#fld-runtime_hooks.getcatchstack">getCatchStack</a> : unit -&gt; (int * value) list,
    <a href="#fld-runtime_hooks.setcatchstack">setCatchStack</a> : (int * value) list -&gt; unit,
    <a href="#fld-runtime_hooks.gethandlers">getHandlers</a> : unit -&gt; handler_frame list list,
    <a href="#fld-runtime_hooks.sethandlers">setHandlers</a> : handler_frame list list -&gt; unit,
    <a href="#fld-runtime_hooks.getrestarts">getRestarts</a> : unit -&gt; restart_frame list list,
    <a href="#fld-runtime_hooks.setrestarts">setRestarts</a> : restart_frame list list -&gt; unit,
    <a href="#fld-runtime_hooks.getdyntrail">getDynTrail</a> : unit -&gt; (ClCore.sym_ref * value option) list,
    <a href="#fld-runtime_hooks.setdyntrail">setDynTrail</a> : (ClCore.sym_ref * value option) list -&gt; unit
  }
  type <a href="#type-vm">vm</a>
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.steps">steps</a> : int option,
    <a href="#fld-config.debug">debug</a> : debug_hooks,
    <a href="#fld-config.extraprims">extraPrims</a> : (string * (value list -&gt; prim_result)) list,
    <a href="#fld-config.applyopaque">applyOpaque</a> : (value * value list * ClCore.span -&gt; value list option) option
  }
  val <a href="#val-defaultdebughooks">defaultDebugHooks</a> : debug_hooks
  val <a href="#val-defaultruntimehooks">defaultRuntimeHooks</a> : unit -&gt; runtime_hooks
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-create">create</a> : ClCore.program * config -&gt; vm
  val <a href="#val-createwithhooks">createWithHooks</a> : ClCore.program * config * runtime_hooks -&gt; vm
  val <a href="#val-run">run</a> : vm -&gt; outcome
  val <a href="#val-runprogram">runProgram</a> : ClCore.program * config -&gt; outcome
  val <a href="#val-evalexp">evalExp</a> : vm * ClCore.cl_exp -&gt; outcome
  val <a href="#val-evalwithenv">evalWithEnv</a> : vm * (int * value) list * ClCore.cl_exp -&gt; outcome
  val <a href="#val-apply">apply</a> : vm * value * value list -&gt; outcome
  val <a href="#val-applyunwinding">applyUnwinding</a> : vm * value * value list -&gt; outcome
  val <a href="#val-loadprogram">loadProgram</a> : vm * ClCore.program -&gt; outcome
  val <a href="#val-internsym">internSym</a> : vm * ClCore.sym_ref -&gt; value
  val <a href="#val-getspecial">getSpecial</a> : vm * ClCore.sym_ref -&gt; value option
  val <a href="#val-setspecial">setSpecial</a> : vm * ClCore.sym_ref * value -&gt; unit
  val <a href="#val-getfun">getFun</a> : vm * ClCore.fun_name -&gt; value option
  val <a href="#val-setfun">setFun</a> : vm * ClCore.fun_name * value -&gt; unit
  val <a href="#val-setdebughooks">setDebugHooks</a> : vm * debug_hooks -&gt; unit
  val <a href="#val-setstephook">setStepHook</a> : vm * (ClCore.cl_exp * debug_env -&gt; step_action) option -&gt; unit
  val <a href="#val-setdebuggerhook">setDebuggerHook</a> : vm * (vm * value * restart_frame list -&gt; value list option) option -&gt; unit
  val <a href="#val-setinterruptpollhook">setInterruptPollHook</a> : vm * (unit -&gt; unit) option -&gt; unit
  val <a href="#val-setconditionsubtypehook">setConditionSubtypeHook</a> : vm * (value * ClCore.sym_ref -&gt; bool) option -&gt; unit
  val <a href="#val-settraceoutputhook">setTraceOutputHook</a> : vm * (string -&gt; unit) option -&gt; unit
  val <a href="#val-setopaqueeqhook">setOpaqueEqHook</a> : (exn * exn -&gt; bool) option -&gt; unit
  val <a href="#val-setmissingsymbolhook">setMissingSymbolHook</a> : vm * (unit -&gt; unit) option -&gt; unit
  val <a href="#val-tracefun">traceFun</a> : vm * ClCore.fun_name -&gt; unit
  val <a href="#val-untracefun">untraceFun</a> : vm * ClCore.fun_name -&gt; unit
  val <a href="#val-tracedfuns">tracedFuns</a> : vm -&gt; ClCore.fun_name list
  val <a href="#val-backtrace">backtrace</a> : vm -&gt; frame_info list
  val <a href="#val-framelocals">frameLocals</a> : frame_info -&gt; (int * value) list
  val <a href="#val-evalinframe">evalInFrame</a> : vm * frame_info * ClCore.cl_exp -&gt; outcome
  val <a href="#val-activerestarts">activeRestarts</a> : vm -&gt; restart_frame list
  val <a href="#val-hashandlers">hasHandlers</a> : vm -&gt; bool
  val <a href="#val-stepsused">stepsUsed</a> : vm -&gt; int
  val <a href="#val-getgensymcounter">getGensymCounter</a> : vm -&gt; int
  val <a href="#val-setgensymcounter">setGensymCounter</a> : vm * int -&gt; unit
  val <a href="#val-consttovalue">constToValue</a> : vm * ClCore.const_datum -&gt; value
  val <a href="#val-valueeq">valueEq</a> : value * value -&gt; bool
  val <a href="#val-valuetostring">valueToString</a> : value -&gt; string
end
</pre>

## Runtime values and dynamic control frames

### <a name="type-real_val"></a>`real_val`

```sml
datatype real_val =
    RInt of IntInf.int
  | RRat of Rational.t
  | RSFlo of real
  | RDFlo of real
```

Real component of an exact or inexact complex number.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rint"></a>`RInt` | `IntInf.int` | exact integer real or imaginary part |
| <a name="con-rrat"></a>`RRat` | `Rational.t` | exact ratio real or imaginary part |
| <a name="con-rsflo"></a>`RSFlo` | `real` | IEEE-754 binary32 single-float part |
| <a name="con-rdflo"></a>`RDFlo` | `real` | IEEE-754 binary64 double-float part |

### <a name="type-value"></a>`value`

```sml
datatype value =
    VNil
  | VT
  | VChar of int
  | VFix of IntInf.int
  | VRat of Rational.t
  | VSFloat of real
  | VDFloat of real
  | VComp of real_val * real_val
  | VSym of {id : int, pkg : string option, name : string, uninterned : bool}
  | VStr of int array * bool
  | VCons of {id : int, car : value ref, cdr : value ref, host : exn option ref}
  | VVec of {id : int, elems : value array}
  | VBitVec of {id : int, bits : bool array}
  | VArray of {id : int, dims : int list, data : value array, fillPtr : int option ref}
  | VHashTab of {id : int, test : string, entries : (value * value) list ref}
  | VFun of fun_rep
  | VCondition of {condType : ClCore.sym_ref, message : string, slots : (string * value) list}
  | VPath of string
  | VOpaque of exn
```

Interpreter runtime value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vnil"></a>`VNil` |  | `CL:NIL` / empty list / false |
| <a name="con-vt"></a>`VT` |  | `CL:T` / true |
| <a name="con-vchar"></a>`VChar` | `int` | Unicode character code |
| <a name="con-vfix"></a>`VFix` | `IntInf.int` | exact integer (fixnum or bignum) |
| <a name="con-vrat"></a>`VRat` | `Rational.t` | non-integer exact ratio |
| <a name="con-vsfloat"></a>`VSFloat` | `real` | IEEE-754 binary32 single-float |
| <a name="con-vdfloat"></a>`VDFloat` | `real` | IEEE-754 binary64 double-float |
| <a name="con-vcomp"></a>`VComp` | `real_val * real_val` | complex `re + im*i` |
| <a name="con-vsym"></a>`VSym` | `{id : int, pkg : string option, name : string, uninterned : bool}` | symbol value |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vsym.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vsym.pkg"></a>`pkg` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vsym.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vsym.uninterned"></a>`uninterned` | `bool` |  |
| <a name="con-vstr"></a>`VStr` | `int array * bool` | mutable or simple Unicode string |
| <a name="con-vcons"></a>`VCons` | `{id : int, car : value ref, cdr : value ref, host : exn option ref}` | mutable cons cell |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vcons.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vcons.car"></a>`car` | `value ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vcons.cdr"></a>`cdr` | `value ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vcons.host"></a>`host` | `exn option ref` |  |
| <a name="con-vvec"></a>`VVec` | `{id : int, elems : value array}` | simple general vector |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vvec.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vvec.elems"></a>`elems` | `value array` |  |
| <a name="con-vbitvec"></a>`VBitVec` | `{id : int, bits : bool array}` | simple bit-vector |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vbitvec.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vbitvec.bits"></a>`bits` | `bool array` |  |
| <a name="con-varray"></a>`VArray` | `{id : int, dims : int list, data : value array, fillPtr : int option ref}` | multi-dim array |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-varray.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-varray.dims"></a>`dims` | `int list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-varray.data"></a>`data` | `value array` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-varray.fillptr"></a>`fillPtr` | `int option ref` |  |
| <a name="con-vhashtab"></a>`VHashTab` | `{id : int, test : string, entries : (value * value) list ref}` | hash table |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vhashtab.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vhashtab.test"></a>`test` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vhashtab.entries"></a>`entries` | `(value * value) list ref` |  |
| <a name="con-vfun"></a>`VFun` | `fun_rep` | callable function |
| <a name="con-vcondition"></a>`VCondition` | `{condType : ClCore.sym_ref, message : string, slots : (string * value) list}` | condition |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vcondition.condtype"></a>`condType` | `ClCore.sym_ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vcondition.message"></a>`message` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vcondition.slots"></a>`slots` | `(string * value) list` |  |
| <a name="con-vpath"></a>`VPath` | `string` | pathname |
| <a name="con-vopaque"></a>`VOpaque` | `exn` | external runtime/extension object |

### <a name="type-fun_rep"></a>`fun_rep`

```sml
datatype fun_rep =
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
```

Callable function representation: user closure or built-in primitive.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fclosure"></a>`FClosure` | `{ id : int, uid : int, name : ClCore.fun_name option, spec : ClCore.lambda_spec, body : ClCore.cl_exp, env : value ref IntMap.map, blockEnv : (int * bool ref) IntMap.map, tagEnv : (int * bool ref) IntMap.map, span : ClCore.span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fclosure.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fclosure.uid"></a>`uid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fclosure.name"></a>`name` | `ClCore.fun_name option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fclosure.spec"></a>`spec` | `ClCore.lambda_spec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fclosure.body"></a>`body` | `ClCore.cl_exp` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fclosure.env"></a>`env` | `value ref IntMap.map` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fclosure.blockenv"></a>`blockEnv` | `(int * bool ref) IntMap.map` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fclosure.tagenv"></a>`tagEnv` | `(int * bool ref) IntMap.map` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fclosure.span"></a>`span` | `ClCore.span` |  |
| <a name="con-fprim"></a>`FPrim` | `string` |  |

### <a name="type-handler_frame"></a>`handler_frame`

```sml
type handler_frame = {
  condType : ClCore.sym_ref,
  handler : value
}
```

Active `HANDLER-BIND` entry on the non-unwinding dynamic handler stack.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-handler_frame.condtype"></a>`condType` | `ClCore.sym_ref` |  |
| <a name="fld-handler_frame.handler"></a>`handler` | `value` |  |

### <a name="type-restart_frame"></a>`restart_frame`

```sml
type restart_frame = {
  name : ClCore.sym_ref,
  function : value,
  interactive : value option,
  report : value option,
  test : value option,
  conditions : value list ref
}
```

Active `RESTART-BIND` entry on the dynamic restart stack.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-restart_frame.name"></a>`name` | `ClCore.sym_ref` |  |
| <a name="fld-restart_frame.function"></a>`function` | `value` |  |
| <a name="fld-restart_frame.interactive"></a>`interactive` | `value option` |  |
| <a name="fld-restart_frame.report"></a>`report` | `value option` |  |
| <a name="fld-restart_frame.test"></a>`test` | `value option` |  |
| <a name="fld-restart_frame.conditions"></a>`conditions` | `value list ref` |  |

### <a name="type-outcome"></a>`outcome`

```sml
datatype outcome =
    Done of value list
  | Uncaught of value
  | StepLimit
```

Result of evaluating a [`ClCore`](../str/ClCore.md) program, expression, or function application.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-done"></a>`Done` | `value list` | normal completion returning zero or more values |
| <a name="con-uncaught"></a>`Uncaught` | `value` | unhandled Common Lisp condition |
| <a name="con-steplimit"></a>`StepLimit` |  | evaluation step budget exhausted |

## Configuration, runtime hooks, and debugger inspection

### <a name="type-prim_result"></a>`prim_result`

```sml
datatype prim_result =
    PrimMV of value list
  | PrimSignal of value
```

Result returned by a custom primitive registered in `extraPrims`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-primmv"></a>`PrimMV` | `value list` | normal return of zero or more values |
| <a name="con-primsignal"></a>`PrimSignal` | `value` | signal/error condition object |

### <a name="type-step_action"></a>`step_action`

```sml
datatype step_action =
    StepContinue
  | StepInto
  | StepOver
  | StepAbort
```

Stepper action returned by `onStep` during interactive debugging.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stepcontinue"></a>`StepContinue` |  | resume execution without further stepping |
| <a name="con-stepinto"></a>`StepInto` |  | step into subexpressions and called functions |
| <a name="con-stepover"></a>`StepOver` |  | step to the next expression at the current or outer frame |
| <a name="con-stepabort"></a>`StepAbort` |  | abort execution by signaling a condition |

### <a name="type-debug_env"></a>`debug_env`

```sml
type debug_env
```

Opaque lexical/block/tagbody environment snapshot for frame inspection.

### <a name="type-frame_info"></a>`frame_info`

```sml
type frame_info = {
  id : int,
  name : string,
  span : ClCore.span,
  args : value list,
  env : debug_env
}
```

Active call-stack frame metadata for backtraces and eval-in-frame.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frame_info.id"></a>`id` | `int` |  |
| <a name="fld-frame_info.name"></a>`name` | `string` |  |
| <a name="fld-frame_info.span"></a>`span` | `ClCore.span` |  |
| <a name="fld-frame_info.args"></a>`args` | `value list` |  |
| <a name="fld-frame_info.env"></a>`env` | `debug_env` |  |

### <a name="type-debug_hooks"></a>`debug_hooks`

```sml
type debug_hooks = {
  onCall : (string * ClCore.span * value list -> unit) option,
  onReturn : (string * ClCore.span * value list -> unit) option,
  onStep : (ClCore.cl_exp * debug_env -> step_action) option,
  onSignal : (value * ClCore.span -> unit) option
}
```

Optional debugger callbacks; when all fields are `NONE`, evaluation runs
without debug closure overhead.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-debug_hooks.oncall"></a>`onCall` | `(string * ClCore.span * value list -> unit) option` |  |
| <a name="fld-debug_hooks.onreturn"></a>`onReturn` | `(string * ClCore.span * value list -> unit) option` |  |
| <a name="fld-debug_hooks.onstep"></a>`onStep` | `(ClCore.cl_exp * debug_env -> step_action) option` |  |
| <a name="fld-debug_hooks.onsignal"></a>`onSignal` | `(value * ClCore.span -> unit) option` |  |

### <a name="type-runtime_hooks"></a>`runtime_hooks`

```sml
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
```

Dynamic state adapter linking `CATCH`, `HANDLER-BIND`, `RESTART-BIND`,
and [`SPECIAL`](../../../math/float/sig/SPECIAL.md) bindings to an external runtime when embedded (M10).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-runtime_hooks.getcatchstack"></a>`getCatchStack` | `unit -> (int * value) list` |  |
| <a name="fld-runtime_hooks.setcatchstack"></a>`setCatchStack` | `(int * value) list -> unit` |  |
| <a name="fld-runtime_hooks.gethandlers"></a>`getHandlers` | `unit -> handler_frame list list` |  |
| <a name="fld-runtime_hooks.sethandlers"></a>`setHandlers` | `handler_frame list list -> unit` |  |
| <a name="fld-runtime_hooks.getrestarts"></a>`getRestarts` | `unit -> restart_frame list list` |  |
| <a name="fld-runtime_hooks.setrestarts"></a>`setRestarts` | `restart_frame list list -> unit` |  |
| <a name="fld-runtime_hooks.getdyntrail"></a>`getDynTrail` | `unit -> (ClCore.sym_ref * value option) list` |  |
| <a name="fld-runtime_hooks.setdyntrail"></a>`setDynTrail` | `(ClCore.sym_ref * value option) list -> unit` |  |

### <a name="type-vm"></a>`vm`

```sml
type vm
```

Opaque live interpreter instance.

### <a name="type-config"></a>`config`

```sml
type config = {
  steps : int option,
  debug : debug_hooks,
  extraPrims : (string * (value list -> prim_result)) list,
  applyOpaque : (value * value list * ClCore.span -> value list option) option
}
```

Interpreter configuration options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.steps"></a>`steps` | `int option` |  |
| <a name="fld-config.debug"></a>`debug` | `debug_hooks` |  |
| <a name="fld-config.extraprims"></a>`extraPrims` | `(string * (value list -> prim_result)) list` |  |
| <a name="fld-config.applyopaque"></a>`applyOpaque` | `(value * value list * ClCore.span -> value list option) option` |  |

### <a name="val-defaultdebughooks"></a>`defaultDebugHooks`

```sml
val defaultDebugHooks : debug_hooks
```

Default debug hooks: all callbacks `NONE`.

### <a name="val-defaultruntimehooks"></a>`defaultRuntimeHooks`

```sml
val defaultRuntimeHooks : unit -> runtime_hooks
```

`defaultRuntimeHooks ()` returns fresh private refs for catch tags,
condition handlers, restarts, and dynamic binding trail.

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default configuration: unlimited steps, disabled debug hooks, no extra
primitives, and no opaque applicator.

## Lifecycle and execution

### <a name="val-create"></a>`create`

```sml
val create : ClCore.program * config -> vm
```

`create (prog, cfg)` initializes a VM with private `defaultRuntimeHooks ()`.

### <a name="val-createwithhooks"></a>`createWithHooks`

```sml
val createWithHooks : ClCore.program * config * runtime_hooks -> vm
```

`createWithHooks (prog, cfg, hooks)` initializes a VM bound to `hooks`.

### <a name="val-run"></a>`run`

```sml
val run : vm -> outcome
```

`run vm` executes the initializer expression of the program in `vm`.

### <a name="val-runprogram"></a>`runProgram`

```sml
val runProgram : ClCore.program * config -> outcome
```

`runProgram (prog, cfg)` creates a VM and executes the initializer expression of `prog`.

### <a name="val-evalexp"></a>`evalExp`

```sml
val evalExp : vm * ClCore.cl_exp -> outcome
```

`evalExp (vm, exp)` evaluates `exp` in `vm`'s current dynamic/global state.

### <a name="val-evalwithenv"></a>`evalWithEnv`

```sml
val evalWithEnv : vm * (int * value) list * ClCore.cl_exp -> outcome
```

`evalWithEnv (vm, env, exp)` evaluates `exp` with initial lexical bindings `env`.

### <a name="val-apply"></a>`apply`

```sml
val apply : vm * value * value list -> outcome
```

`apply (vm, func, args)` invokes `func` on `args` inside `vm`.

### <a name="val-applyunwinding"></a>`applyUnwinding`

```sml
val applyUnwinding : vm * value * value list -> outcome
```

`applyUnwinding (vm, func, args)` invokes `func` on `args` inside `vm`,
allowing enclosing `BLOCK`/`TAGBODY`/`CATCH` non-local exits to unwind.

### <a name="val-loadprogram"></a>`loadProgram`

```sml
val loadProgram : vm * ClCore.program -> outcome
```

`loadProgram (vm, unitProg)` runs `unitProg` in `vm`'s live symbol/global state.

## Symbols, specials, debugging, and inspection

### <a name="val-internsym"></a>`internSym`

```sml
val internSym : vm * ClCore.sym_ref -> value
```

`internSym (vm, symRef)` returns the canonical [`value`](#type-value) for `symRef` ([`VNil`](#con-vnil)/[`VT`](#con-vt) for `CL:NIL`/`CL:T`).

### <a name="val-getspecial"></a>`getSpecial`

```sml
val getSpecial : vm * ClCore.sym_ref -> value option
```

`getSpecial (vm, symRef)` returns `SOME v` if `symRef` is bound, else `NONE`.

### <a name="val-setspecial"></a>`setSpecial`

```sml
val setSpecial : vm * ClCore.sym_ref * value -> unit
```

`setSpecial (vm, symRef, v)` sets the dynamic/global value cell of `symRef` to `v`.

### <a name="val-getfun"></a>`getFun`

```sml
val getFun : vm * ClCore.fun_name -> value option
```

`getFun (vm, fnName)` returns `SOME fn` if `fnName` is fbound, else `NONE`.

### <a name="val-setfun"></a>`setFun`

```sml
val setFun : vm * ClCore.fun_name * value -> unit
```

`setFun (vm, fnName, f)` binds `f` in `vm`'s global function namespace.

### <a name="val-setdebughooks"></a>`setDebugHooks`

```sml
val setDebugHooks : vm * debug_hooks -> unit
```

`setDebugHooks (vm, hooks)` installs or clears debugger callbacks on `vm`.

### <a name="val-setstephook"></a>`setStepHook`

```sml
val setStepHook : vm * (ClCore.cl_exp * debug_env -> step_action) option -> unit
```

`setStepHook (vm, hookOpt)` installs or clears an interactive expression stepper callback.

### <a name="val-setdebuggerhook"></a>`setDebuggerHook`

```sml
val setDebuggerHook : vm * (vm * value * restart_frame list -> value list option) option -> unit
```

`setDebuggerHook (vm, hookOpt)` installs or clears an interactive condition debugger hook.

### <a name="val-setinterruptpollhook"></a>`setInterruptPollHook`

```sml
val setInterruptPollHook : vm * (unit -> unit) option -> unit
```

`setInterruptPollHook (vm, hookOpt)` installs or clears a `Ctrl-C` interrupt poll callback.

### <a name="val-setconditionsubtypehook"></a>`setConditionSubtypeHook`

```sml
val setConditionSubtypeHook : vm * (value * ClCore.sym_ref -> bool) option -> unit
```

`setConditionSubtypeHook (vm, predOpt)` installs or clears a custom `(cond, typeSym)` subtype matcher.

### <a name="val-settraceoutputhook"></a>`setTraceOutputHook`

```sml
val setTraceOutputHook : vm * (string -> unit) option -> unit
```

`setTraceOutputHook (vm, outOpt)` installs or clears the sink for `trace` output lines.

### <a name="val-setopaqueeqhook"></a>`setOpaqueEqHook`

```sml
val setOpaqueEqHook : (exn * exn -> bool) option -> unit
```

`setOpaqueEqHook predOpt` installs or clears an equality predicate for external [`VOpaque`](#con-vopaque) payloads under `EQ`/`EQL`.

### <a name="val-setmissingsymbolhook"></a>`setMissingSymbolHook`

```sml
val setMissingSymbolHook : vm * (unit -> unit) option -> unit
```

`setMissingSymbolHook (vm, hookOpt)` installs or clears a callback invoked
before failing on an unbound function or variable lookup in `vm`.

### <a name="val-tracefun"></a>`traceFun`

```sml
val traceFun : vm * ClCore.fun_name -> unit
```

`traceFun (vm, fnName)` enables indented call/return tracing for `fnName`.

### <a name="val-untracefun"></a>`untraceFun`

```sml
val untraceFun : vm * ClCore.fun_name -> unit
```

`untraceFun (vm, fnName)` disables call/return tracing for `fnName`.

### <a name="val-tracedfuns"></a>`tracedFuns`

```sml
val tracedFuns : vm -> ClCore.fun_name list
```

`tracedFuns vm` returns the list of currently traced function names.

### <a name="val-backtrace"></a>`backtrace`

```sml
val backtrace : vm -> frame_info list
```

`backtrace vm` returns active call frames from newest to oldest.

### <a name="val-framelocals"></a>`frameLocals`

```sml
val frameLocals : frame_info -> (int * value) list
```

`frameLocals frame` returns all `(stamp, value)` lexical bindings visible in `frame`.

### <a name="val-evalinframe"></a>`evalInFrame`

```sml
val evalInFrame : vm * frame_info * ClCore.cl_exp -> outcome
```

`evalInFrame (vm, frame, exp)` evaluates `exp` inside `frame`'s lexical, block, and tagbody environment.

### <a name="val-activerestarts"></a>`activeRestarts`

```sml
val activeRestarts : vm -> restart_frame list
```

`activeRestarts vm` returns all currently visible active [`restart_frame`](#type-restart_frame) entries from newest to oldest.

### <a name="val-hashandlers"></a>`hasHandlers`

```sml
val hasHandlers : vm -> bool
```

`hasHandlers vm` returns `true` iff at least one `HANDLER-BIND` frame is active.

### <a name="val-stepsused"></a>`stepsUsed`

```sml
val stepsUsed : vm -> int
```

`stepsUsed vm` returns the step count recorded by the most recent evaluation.

### <a name="val-getgensymcounter"></a>`getGensymCounter`

```sml
val getGensymCounter : vm -> int
```

`getGensymCounter vm` returns the current `GENSYM` counter of `vm`.

### <a name="val-setgensymcounter"></a>`setGensymCounter`

```sml
val setGensymCounter : vm * int -> unit
```

`setGensymCounter (vm, n)` sets the `GENSYM` counter of `vm` to `n`.

### <a name="val-consttovalue"></a>`constToValue`

```sml
val constToValue : vm * ClCore.const_datum -> value
```

`constToValue (vm, d)` materializes a [`ClCore.const_datum`](../sig/CL_CORE.md#type-const_datum) (including cyclic `CGraph`) in `vm`.

### <a name="val-valueeq"></a>`valueEq`

```sml
val valueEq : value * value -> bool
```

`valueEq (a, b)` tests Common Lisp `EQUAL` structural equivalence with cycle termination.

### <a name="val-valuetostring"></a>`valueToString`

```sml
val valueToString : value -> string
```

`valueToString v` formats `v` as a readable Common Lisp value string.

---

<sub>Generated by runedoc from lib/language/lisp/core/cl\_interp\_sig.sml; do not edit.</sub>
