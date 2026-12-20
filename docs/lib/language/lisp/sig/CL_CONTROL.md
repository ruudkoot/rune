# signature CL_CONTROL

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_CONTROL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 69 of 69 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_control\_sig.sml](../../../../../lib/language/lisp/runtime/cl_control_sig.sml) |

## Synopsis

```sml
signature CL_CONTROL
structure ClControl :> CL_CONTROL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClControl`](../str/ClControl.md) | Direct-style Common Lisp control runtime ([`CL_CONTROL`](CL_CONTROL.md)). | [lib/language/lisp/runtime/cl\_control.sml](../../../../../lib/language/lisp/runtime/cl_control.sml) |

Direct-style Common Lisp control runtime: multiple-value side buffer (`D21`),
dynamic exit/throw tokens with live-extent checks (`D19`), non-unwinding
`HANDLER-BIND`/`RESTART-BIND`/`SIGNAL` stacks, built-in condition structs,
and uniform function/funcallable-instance invocation (`D22`)
(docs/plans/language/lisp.md, D3, D4, D19, D21, D22, M7).

## Contents

[Exceptions and types](#exceptions-and-types) &middot;
[Multiple-value side-buffer protocol (\`D21\`)](#multiple-value-side-buffer-protocol-d21) &middot;
[Dynamic exit/throw tokens and catch stack](#dynamic-exitthrow-tokens-and-catch-stack) &middot;
[Conditions, handlers, and restarts](#conditions-handlers-and-restarts) &middot;
[Mutable eval/compile reverse hooks (\`M10\`)](#mutable-evalcompile-reverse-hooks-m10) &middot;
[Uniform callable invocation](#uniform-callable-invocation)

## Interface

<pre>
signature CL_CONTROL =
sig
  exception <a href="#exn-clexit">ClExit</a> of int * ClVal.cl_val
  exception <a href="#exn-clthrow">ClThrow</a> of int * ClVal.cl_val
  exception <a href="#exn-clcondition">ClCondition</a> of ClVal.cl_val
  type <a href="#type-mv_snapshot">mv_snapshot</a>
  type <a href="#type-handler_entry">handler_entry</a> = {
    <a href="#fld-handler_entry.condtype">condType</a> : ClVal.cl_val,
    <a href="#fld-handler_entry.handler">handler</a> : ClVal.cl_fun
  }
  val <a href="#val-multiplevalueslimit">multipleValuesLimit</a> : int
  val <a href="#val-mvcount">mvCount</a> : int ref
  val <a href="#val-mvbuf">mvBuf</a> : ClVal.cl_val array
  val <a href="#val-setvalues0">setValues0</a> : unit -&gt; ClVal.cl_val
  val <a href="#val-setvalues1">setValues1</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-setvalues2">setValues2</a> : ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-setvalues3">setValues3</a> : ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-setvaluesvec">setValuesVec</a> : ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-setvalueslist">setValuesList</a> : ClVal.cl_val list -&gt; ClVal.cl_val
  val <a href="#val-getvalueslist">getValuesList</a> : ClVal.cl_val -&gt; ClVal.cl_val list
  val <a href="#val-savemv">saveMV</a> : ClVal.cl_val -&gt; mv_snapshot
  val <a href="#val-restoremv">restoreMV</a> : mv_snapshot -&gt; ClVal.cl_val
  val <a href="#val-catchstack">catchStack</a> : (int * ClVal.cl_val) list ref
  val <a href="#val-freshtoken">freshToken</a> : unit -&gt; int
  val <a href="#val-enterextent">enterExtent</a> : unit -&gt; int * bool ref
  val <a href="#val-exitextent">exitExtent</a> : int * bool ref * ClVal.cl_val -&gt; 'a
  val <a href="#val-pushcatch">pushCatch</a> : ClVal.cl_val -&gt; int * (int * ClVal.cl_val) list
  val <a href="#val-popcatch">popCatch</a> : (int * ClVal.cl_val) list -&gt; unit
  val <a href="#val-throwto">throwTo</a> : ClVal.cl_val * ClVal.cl_val -&gt; 'a
  val <a href="#val-handlerstack">handlerStack</a> : handler_entry list list ref
  val <a href="#val-restartstack">restartStack</a> : ClVal.cl_restart list list ref
  val <a href="#val-defaultcondsubtype">defaultCondSubtype</a> : ClVal.cl_val * ClVal.cl_val -&gt; bool
  val <a href="#val-defaultmakecond">defaultMakeCond</a> : ClVal.cl_val * ClVal.cl_val list -&gt; ClVal.cl_val
  type <a href="#type-cond_subtype_hook">cond_subtype_hook</a> = ClVal.cl_val * ClVal.cl_val -&gt; bool
  type <a href="#type-make_condition_hook">make_condition_hook</a> = ClVal.cl_val * ClVal.cl_val list -&gt; ClVal.cl_val
  type <a href="#type-debugger_hook">debugger_hook</a> = ClVal.cl_val * ClVal.cl_restart list -&gt; ClVal.cl_val
  val <a href="#val-condsubtypehook">condSubtypeHook</a> : cond_subtype_hook ref
  val <a href="#val-makeconditionhook">makeConditionHook</a> : make_condition_hook ref
  val <a href="#val-debuggerhook">debuggerHook</a> : debugger_hook option ref
  type <a href="#type-eval_hook">eval_hook</a> = ClVal.cl_val -&gt; ClVal.cl_val
  type <a href="#type-load_hook">load_hook</a> = ClVal.cl_val vector -&gt; ClVal.cl_val
  type <a href="#type-compile_hook">compile_hook</a> = ClVal.cl_val vector -&gt; ClVal.cl_val
  type <a href="#type-compile_file_hook">compile_file_hook</a> = ClVal.cl_val vector -&gt; ClVal.cl_val
  type <a href="#type-macroexpand_hook">macroexpand_hook</a> = ClVal.cl_val vector -&gt; ClVal.cl_val
  type <a href="#type-read_eval_hook">read_eval_hook</a> = ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-evalhook">evalHook</a> : eval_hook ref
  val <a href="#val-loadhook">loadHook</a> : load_hook ref
  val <a href="#val-compilehook">compileHook</a> : compile_hook ref
  val <a href="#val-compilefilehook">compileFileHook</a> : compile_file_hook ref
  val <a href="#val-macroexpandhook">macroexpandHook</a> : macroexpand_hook ref
  val <a href="#val-readevalhook">readEvalHook</a> : read_eval_hook ref
  val <a href="#val-conditiondesc">conditionDesc</a> : string -&gt; ClVal.cl_struct_desc option
  val <a href="#val-isconditionstruct">isConditionStruct</a> : ClVal.cl_val -&gt; bool
  val <a href="#val-makesimplecondition">makeSimpleCondition</a> : string * string * (string * ClVal.cl_val) list -&gt; ClVal.cl_val
  val <a href="#val-condmatchestype">condMatchesType</a> : ClVal.cl_val * ClVal.cl_val -&gt; bool
  val <a href="#val-signal">signal</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-error">error</a> : ClVal.cl_val -&gt; 'a
  val <a href="#val-cerror">cerror</a> : string * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-warn">warn</a> : ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-withhandlerbind">withHandlerBind</a> : handler_entry list * (unit -&gt; 'a) -&gt; 'a
  val <a href="#val-withrestartbind">withRestartBind</a> : ClVal.cl_restart list * (unit -&gt; 'a) -&gt; 'a
  val <a href="#val-withconditionrestarts">withConditionRestarts</a> : ClVal.cl_val * ClVal.cl_restart list * (unit -&gt; 'a) -&gt; 'a
  val <a href="#val-computerestarts">computeRestarts</a> : ClVal.cl_val option -&gt; ClVal.cl_restart list
  val <a href="#val-findrestart">findRestart</a> : ClVal.cl_val * ClVal.cl_val option -&gt; ClVal.cl_restart option
  val <a href="#val-invokerestart">invokeRestart</a> : ClVal.cl_val * ClVal.cl_val list -&gt; ClVal.cl_val
  val <a href="#val-tofun">toFun</a> : ClVal.cl_val -&gt; ClVal.cl_fun
  val <a href="#val-callfun0">callFun0</a> : ClVal.cl_fun -&gt; ClVal.cl_val
  val <a href="#val-callfun1">callFun1</a> : ClVal.cl_fun * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-callfun2">callFun2</a> : ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-callfun3">callFun3</a> : ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-callfun4">callFun4</a> : ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-callfunn">callFunN</a> : ClVal.cl_fun * ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-callval">callVal</a> : ClVal.cl_val * ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-reset">reset</a> : unit -&gt; unit
end
</pre>

## Exceptions and types

### <a name="exn-clexit"></a>`ClExit`

```sml
exception ClExit of int * ClVal.cl_val
```

Raised on escaping `RETURN-FROM` or `GO` targeting `(token, primaryVal)`.

### <a name="exn-clthrow"></a>`ClThrow`

```sml
exception ClThrow of int * ClVal.cl_val
```

Raised on `THROW` targeting `(catchToken, primaryVal)`.

### <a name="exn-clcondition"></a>`ClCondition`

```sml
exception ClCondition of ClVal.cl_val
```

Raised when a Common Lisp error condition escapes unhandled.

### <a name="type-mv_snapshot"></a>`mv_snapshot`

```sml
type mv_snapshot
```

Snapshot of primary and extra return values across `UNWIND-PROTECT` or
`MULTIPLE-VALUE-PROG1`.

### <a name="type-handler_entry"></a>`handler_entry`

```sml
type handler_entry = {
  condType : ClVal.cl_val,
  handler : ClVal.cl_fun
}
```

Active `HANDLER-BIND` clause entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-handler_entry.condtype"></a>`condType` | `ClVal.cl_val` |  |
| <a name="fld-handler_entry.handler"></a>`handler` | `ClVal.cl_fun` |  |

## Multiple-value side-buffer protocol (\`D21\`)

### <a name="val-multiplevalueslimit"></a>`multipleValuesLimit`

```sml
val multipleValuesLimit : int
```

ANSI `MULTIPLE-VALUES-LIMIT` (`256`).

### <a name="val-mvcount"></a>`mvCount`

```sml
val mvCount : int ref
```

Mutable global multiple-value count cell (`1` for normal single returns).

### <a name="val-mvbuf"></a>`mvBuf`

```sml
val mvBuf : ClVal.cl_val array
```

Mutable global multiple-value buffer array (indices `0..multipleValuesLimit-1`).

### <a name="val-setvalues0"></a>`setValues0`

```sml
val setValues0 : unit -> ClVal.cl_val
```

`setValues0 ()` sets `mvCount := 0` and returns `Nil`.

### <a name="val-setvalues1"></a>`setValues1`

```sml
val setValues1 : ClVal.cl_val -> ClVal.cl_val
```

`setValues1 v` sets `mvCount := 1` and returns `v`.

### <a name="val-setvalues2"></a>`setValues2`

```sml
val setValues2 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val
```

`setValues2 (v0, v1)` stores `v1` in `mvBuf[1]`, sets `mvCount := 2`, and returns `v0`.

### <a name="val-setvalues3"></a>`setValues3`

```sml
val setValues3 : ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val
```

`setValues3 (v0, v1, v2)` stores `v1, v2` in [`mvBuf`](#val-mvbuf), sets `mvCount := 3`, and returns `v0`.

### <a name="val-setvaluesvec"></a>`setValuesVec`

```sml
val setValuesVec : ClVal.cl_val vector -> ClVal.cl_val
```

`setValuesVec vec` populates [`mvBuf`](#val-mvbuf) from `vec` and returns primary value or `Nil`.

### <a name="val-setvalueslist"></a>`setValuesList`

```sml
val setValuesList : ClVal.cl_val list -> ClVal.cl_val
```

`setValuesList xs` populates [`mvBuf`](#val-mvbuf) from `xs` and returns primary value or `Nil`.

### <a name="val-getvalueslist"></a>`getValuesList`

```sml
val getValuesList : ClVal.cl_val -> ClVal.cl_val list
```

`getValuesList primary` gathers all returned values given `primary` and resets `mvCount := 1`.

### <a name="val-savemv"></a>`saveMV`

```sml
val saveMV : ClVal.cl_val -> mv_snapshot
```

`saveMV primary` captures all active return values into a [`mv_snapshot`](#type-mv_snapshot) and resets `mvCount := 1`.

### <a name="val-restoremv"></a>`restoreMV`

```sml
val restoreMV : mv_snapshot -> ClVal.cl_val
```

`restoreMV snap` restores [`mvCount`](#val-mvcount)/[`mvBuf`](#val-mvbuf) from `snap` and returns the primary value.

## Dynamic exit/throw tokens and catch stack

### <a name="val-catchstack"></a>`catchStack`

```sml
val catchStack : (int * ClVal.cl_val) list ref
```

Active `CATCH` frame stack `(token, tagVal)`.

### <a name="val-freshtoken"></a>`freshToken`

```sml
val freshToken : unit -> int
```

`freshToken ()` allocates a unique monotonic positive control token.

### <a name="val-enterextent"></a>`enterExtent`

```sml
val enterExtent : unit -> int * bool ref
```

`enterExtent ()` allocates `(token, ref true)` for an escaping `BLOCK` or `TAGBODY`.

### <a name="val-exitextent"></a>`exitExtent`

```sml
val exitExtent : int * bool ref * ClVal.cl_val -> 'a
```

`exitExtent (tok, alive, v)` raises `ClExit (tok, v)` if `!alive` is true, else signals `CONTROL-ERROR`.

### <a name="val-pushcatch"></a>`pushCatch`

```sml
val pushCatch : ClVal.cl_val -> int * (int * ClVal.cl_val) list
```

`pushCatch tag` pushes a `CATCH` frame and returns `(token, savedStack)`.

### <a name="val-popcatch"></a>`popCatch`

```sml
val popCatch : (int * ClVal.cl_val) list -> unit
```

`popCatch saved` restores the `CATCH` stack to `saved`.

### <a name="val-throwto"></a>`throwTo`

```sml
val throwTo : ClVal.cl_val * ClVal.cl_val -> 'a
```

`throwTo (tag, v)` searches [`catchStack`](#val-catchstack) by `EQ` and raises [`ClThrow`](#exn-clthrow), or signals `CONTROL-ERROR`.

## Conditions, handlers, and restarts

### <a name="val-handlerstack"></a>`handlerStack`

```sml
val handlerStack : handler_entry list list ref
```

Non-unwinding dynamic `HANDLER-BIND` cluster stack (innermost first).

### <a name="val-restartstack"></a>`restartStack`

```sml
val restartStack : ClVal.cl_restart list list ref
```

Dynamic `RESTART-BIND` cluster stack (innermost first).

### <a name="val-defaultcondsubtype"></a>`defaultCondSubtype`

```sml
val defaultCondSubtype : ClVal.cl_val * ClVal.cl_val -> bool
```

`defaultCondSubtype (condVal, typeSpec)` checks built-in condition subtyping.

### <a name="val-defaultmakecond"></a>`defaultMakeCond`

```sml
val defaultMakeCond : ClVal.cl_val * ClVal.cl_val list -> ClVal.cl_val
```

`defaultMakeCond (ty, args)` builds a default built-in condition.

### <a name="type-cond_subtype_hook"></a>`cond_subtype_hook`

```sml
type cond_subtype_hook = ClVal.cl_val * ClVal.cl_val -> bool
```

Callback type for condition subtype matching (`M20` CLOS conditions).

### <a name="type-make_condition_hook"></a>`make_condition_hook`

```sml
type make_condition_hook = ClVal.cl_val * ClVal.cl_val list -> ClVal.cl_val
```

Callback type for condition construction (`M20` CLOS conditions).

### <a name="type-debugger_hook"></a>`debugger_hook`

```sml
type debugger_hook = ClVal.cl_val * ClVal.cl_restart list -> ClVal.cl_val
```

Callback type for unhandled [`error`](#val-error) interactive debugger (`M30`).

### <a name="val-condsubtypehook"></a>`condSubtypeHook`

```sml
val condSubtypeHook : cond_subtype_hook ref
```

Extensible subtype matcher hook for condition types (`M20` CLOS conditions).

### <a name="val-makeconditionhook"></a>`makeConditionHook`

```sml
val makeConditionHook : make_condition_hook ref
```

Extensible condition constructor hook (`M20` CLOS conditions).

### <a name="val-debuggerhook"></a>`debuggerHook`

```sml
val debuggerHook : debugger_hook option ref
```

Interactive debugger hook invoked by unhandled [`error`](#val-error) (`M30`).

## Mutable eval/compile reverse hooks (\`M10\`)

### <a name="type-eval_hook"></a>`eval_hook`

```sml
type eval_hook = ClVal.cl_val -> ClVal.cl_val
```

Callback type for runtime `CL:EVAL`.

### <a name="type-load_hook"></a>`load_hook`

```sml
type load_hook = ClVal.cl_val vector -> ClVal.cl_val
```

Callback type for runtime `CL:LOAD`.

### <a name="type-compile_hook"></a>`compile_hook`

```sml
type compile_hook = ClVal.cl_val vector -> ClVal.cl_val
```

Callback type for runtime `CL:COMPILE`.

### <a name="type-compile_file_hook"></a>`compile_file_hook`

```sml
type compile_file_hook = ClVal.cl_val vector -> ClVal.cl_val
```

Callback type for runtime `CL:COMPILE-FILE`.

### <a name="type-macroexpand_hook"></a>`macroexpand_hook`

```sml
type macroexpand_hook = ClVal.cl_val vector -> ClVal.cl_val
```

Callback type for runtime `CL:MACROEXPAND` / `CL:MACROEXPAND-1`.

### <a name="type-read_eval_hook"></a>`read_eval_hook`

```sml
type read_eval_hook = ClVal.cl_val -> ClVal.cl_val
```

Callback type for runtime reader `#.` sharp-dot evaluation.

### <a name="val-evalhook"></a>`evalHook`

```sml
val evalHook : eval_hook ref
```

Hook cell for `CL:EVAL` (`!evalHook form`).

### <a name="val-loadhook"></a>`loadHook`

```sml
val loadHook : load_hook ref
```

Hook cell for `CL:LOAD` (`!loadHook vec`).

### <a name="val-compilehook"></a>`compileHook`

```sml
val compileHook : compile_hook ref
```

Hook cell for `CL:COMPILE` (`!compileHook vec`).

### <a name="val-compilefilehook"></a>`compileFileHook`

```sml
val compileFileHook : compile_file_hook ref
```

Hook cell for `CL:COMPILE-FILE` (`!compileFileHook vec`).

### <a name="val-macroexpandhook"></a>`macroexpandHook`

```sml
val macroexpandHook : macroexpand_hook ref
```

Hook cell for `CL:MACROEXPAND` (`!macroexpandHook vec`).

### <a name="val-readevalhook"></a>`readEvalHook`

```sml
val readEvalHook : read_eval_hook ref
```

Hook cell for `#.` reader eval (`!readEvalHook form`).

### <a name="val-conditiondesc"></a>`conditionDesc`

```sml
val conditionDesc : string -> ClVal.cl_struct_desc option
```

`conditionDesc name` returns the built-in condition `cl_struct_desc` for `name`, if any.

### <a name="val-isconditionstruct"></a>`isConditionStruct`

```sml
val isConditionStruct : ClVal.cl_val -> bool
```

`isConditionStruct v` returns `true` iff `v` is a built-in condition struct.

### <a name="val-makesimplecondition"></a>`makeSimpleCondition`

```sml
val makeSimpleCondition : string * string * (string * ClVal.cl_val) list -> ClVal.cl_val
```

`makeSimpleCondition (typeName, msg, slots)` builds a built-in condition struct.

### <a name="val-condmatchestype"></a>`condMatchesType`

```sml
val condMatchesType : ClVal.cl_val * ClVal.cl_val -> bool
```

`condMatchesType (condVal, typeSpec)` tests whether `condVal` matches `typeSpec`.

### <a name="val-signal"></a>`signal`

```sml
val signal : ClVal.cl_val -> ClVal.cl_val
```

`signal condVal` runs matching handlers non-unwinding on the live stack, returning `Nil` if all decline.

### <a name="val-error"></a>`error`

```sml
val error : ClVal.cl_val -> 'a
```

`error condVal` signals `condVal` and enters [`debuggerHook`](#val-debuggerhook) or raises [`ClCondition`](#exn-clcondition) if unhandled.

### <a name="val-cerror"></a>`cerror`

```sml
val cerror : string * ClVal.cl_val -> ClVal.cl_val
```

`cerror (continueMsg, condVal)` binds a `CONTINUE` restart around [`error`](#val-error), returning `Nil` on `CONTINUE`.

### <a name="val-warn"></a>`warn`

```sml
val warn : ClVal.cl_val -> ClVal.cl_val
```

`warn condVal` binds a `MUFFLE-WARNING` restart, signals `condVal`, and writes a warning if unhandled.

### <a name="val-withhandlerbind"></a>`withHandlerBind`

```sml
val withHandlerBind : handler_entry list * (unit -> 'a) -> 'a
```

`withHandlerBind (cluster, thunk)` runs `thunk ()` with `cluster` active on [`handlerStack`](#val-handlerstack).

### <a name="val-withrestartbind"></a>`withRestartBind`

```sml
val withRestartBind : ClVal.cl_restart list * (unit -> 'a) -> 'a
```

`withRestartBind (cluster, thunk)` runs `thunk ()` with `cluster` active on [`restartStack`](#val-restartstack).

### <a name="val-withconditionrestarts"></a>`withConditionRestarts`

```sml
val withConditionRestarts : ClVal.cl_val * ClVal.cl_restart list * (unit -> 'a) -> 'a
```

`withConditionRestarts (condVal, restarts, thunk)` associates `condVal` with `restarts` across `thunk ()`.

### <a name="val-computerestarts"></a>`computeRestarts`

```sml
val computeRestarts : ClVal.cl_val option -> ClVal.cl_restart list
```

`computeRestarts condOpt` returns visible active restarts from newest to oldest.

### <a name="val-findrestart"></a>`findRestart`

```sml
val findRestart : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_restart option
```

`findRestart (designator, condOpt)` finds the innermost matching visible restart.

### <a name="val-invokerestart"></a>`invokeRestart`

```sml
val invokeRestart : ClVal.cl_val * ClVal.cl_val list -> ClVal.cl_val
```

`invokeRestart (designator, args)` executes the matching restart function with `args`.

## Uniform callable invocation

### <a name="val-tofun"></a>`toFun`

```sml
val toFun : ClVal.cl_val -> ClVal.cl_fun
```

`toFun v` extracts a `cl_fun` from `Fun` or funcallable `Clos`, or raises `TYPE-ERROR`.

### <a name="val-callfun0"></a>`callFun0`

```sml
val callFun0 : ClVal.cl_fun -> ClVal.cl_val
```

`callFun0 f` invokes `f` with 0 arguments.

### <a name="val-callfun1"></a>`callFun1`

```sml
val callFun1 : ClVal.cl_fun * ClVal.cl_val -> ClVal.cl_val
```

`callFun1 (f, a1)` invokes `f` with 1 argument.

### <a name="val-callfun2"></a>`callFun2`

```sml
val callFun2 : ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val
```

`callFun2 (f, a1, a2)` invokes `f` with 2 arguments.

### <a name="val-callfun3"></a>`callFun3`

```sml
val callFun3 : ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val
```

`callFun3 (f, a1, a2, a3)` invokes `f` with 3 arguments.

### <a name="val-callfun4"></a>`callFun4`

```sml
val callFun4 : ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val
```

`callFun4 (f, a1, a2, a3, a4)` invokes `f` with 4 arguments.

### <a name="val-callfunn"></a>`callFunN`

```sml
val callFunN : ClVal.cl_fun * ClVal.cl_val vector -> ClVal.cl_val
```

`callFunN (f, args)` invokes `f` with argument vector `args`.

### <a name="val-callval"></a>`callVal`

```sml
val callVal : ClVal.cl_val * ClVal.cl_val vector -> ClVal.cl_val
```

`callVal (v, args)` invokes callable `Fun` or funcallable `Clos` `v` with `args`.

### <a name="val-reset"></a>`reset`

```sml
val reset : unit -> unit
```

`reset ()` resets multiple-value buffer, catch stack, handler stack, and restart stack.

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_control\_sig.sml; do not edit.</sub>
