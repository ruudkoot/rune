# signature SCM_CONTROL

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_CONTROL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_control\_sig.sml](../../../../../lib/language/scheme/runtime/scm_control_sig.sml) |

## Synopsis

```sml
signature SCM_CONTROL
structure ScmControl :> SCM_CONTROL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmControl`](../str/ScmControl.md) |  | [lib/language/scheme/runtime/scm\_control.sml](../../../../../lib/language/scheme/runtime/scm_control.sml) |

Runtime control state: error-flag bailout (`D19`), `dynamic-wind` winder
chains, multi-shot `call/cc` LCA rewinding, `with-exception-handler` /
`raise` / `raise-continuable`, R7RS/SRFI-39 parameters, R7RS iterative
`delay-force` promises, and specialized `Proc0`..`Proc4`/`ProcN`/`CaseLam`
dispatch (`D22`) (docs/plans/language/scheme.md, D19-D22, M7).

## Contents

[Direct-style error-flag bailout (\`D19\`)](#direct-style-error-flag-bailout-d19) &middot;
[Dynamic extent state](#dynamic-extent-state) &middot;
[Procedure &amp; continuation invocation (\`D21\`, \`D22\`)](#procedure--continuation-invocation-d21-d22) &middot;
[Multiple-value side-buffer](#multiple-value-side-buffer) &middot;
[Control primitives (\`call/cc\`, \`dynamic-wind\`, exceptions, promises, parameters)](#control-primitives-callcc-dynamic-wind-exceptions-promises-parameters)

## Interface

<pre>
signature SCM_CONTROL =
sig
  exception <a href="#exn-scmuncaught">ScmUncaught</a> of ScmVal.scm_val
  val <a href="#val-errflag">errFlag</a> : bool ref
  val <a href="#val-errval">errVal</a> : ScmVal.scm_val ref
  val <a href="#val-seterror">setError</a> : ScmVal.scm_val -&gt; unit
  val <a href="#val-clearerror">clearError</a> : unit -&gt; unit
  val <a href="#val-takeerror">takeError</a> : unit -&gt; ScmVal.scm_val option
  val <a href="#val-makesimpleerror">makeSimpleError</a> : string * string * ScmVal.scm_val list -&gt; ScmVal.scm_val
  val <a href="#val-winders">winders</a> : ScmVal.winder list ref
  val <a href="#val-handlers">handlers</a> : ScmVal.proc_val list ref
  val <a href="#val-params">params</a> : (int * ScmVal.scm_val ref) list ref
  type <a href="#type-uncaught_hook">uncaught_hook</a> = ScmVal.scm_val -&gt; unit
  val <a href="#val-uncaughthook">uncaughtHook</a> : uncaught_hook ref
  val <a href="#val-reset">reset</a> : unit -&gt; unit
  val <a href="#val-callproc0">callProc0</a> : ScmVal.proc_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-callproc1">callProc1</a> : ScmVal.proc_val * (ScmVal.scm_val -&gt; unit) * ScmVal.scm_val -&gt; unit
  val <a href="#val-callproc2">callProc2</a> : ScmVal.proc_val * (ScmVal.scm_val -&gt; unit) * ScmVal.scm_val * ScmVal.scm_val -&gt; unit
  val <a href="#val-callproc3">callProc3</a> : ScmVal.proc_val * (ScmVal.scm_val -&gt; unit) * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; unit
  val <a href="#val-callproc4">callProc4</a> : ScmVal.proc_val * (ScmVal.scm_val -&gt; unit) * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -&gt; unit
  val <a href="#val-callprocn">callProcN</a> : ScmVal.proc_val * (ScmVal.scm_val -&gt; unit) * ScmVal.scm_val vector -&gt; unit
  val <a href="#val-callval">callVal</a> : ScmVal.scm_val * (ScmVal.scm_val -&gt; unit) * ScmVal.scm_val vector -&gt; unit
  val <a href="#val-packvalues">packValues</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val
  val <a href="#val-unpackvalues">unpackValues</a> : ScmVal.scm_val -&gt; ScmVal.scm_val list
  type <a href="#type-mv_snapshot">mv_snapshot</a> = {
    <a href="#fld-mv_snapshot.count">count</a> : int,
    <a href="#fld-mv_snapshot.primary">primary</a> : ScmVal.scm_val,
    <a href="#fld-mv_snapshot.extra">extra</a> : ScmVal.scm_val list
  }
  val <a href="#val-multiplevalueslimit">multipleValuesLimit</a> : int
  val <a href="#val-mvcount">mvCount</a> : int ref
  val <a href="#val-mvbuf">mvBuf</a> : ScmVal.scm_val array
  val <a href="#val-setvaluesvec">setValuesVec</a> : ScmVal.scm_val vector -&gt; ScmVal.scm_val
  val <a href="#val-setvalueslist">setValuesList</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val
  val <a href="#val-getvalueslist">getValuesList</a> : ScmVal.scm_val -&gt; ScmVal.scm_val list
  val <a href="#val-savemv">saveMV</a> : ScmVal.scm_val -&gt; mv_snapshot
  val <a href="#val-restoremv">restoreMV</a> : mv_snapshot -&gt; ScmVal.scm_val
  val <a href="#val-reifycont">reifyCont</a> : (ScmVal.scm_val -&gt; unit) -&gt; ScmVal.scm_val
  val <a href="#val-invokecont">invokeCont</a> : ScmVal.cont_val * ScmVal.scm_val -&gt; unit
  val <a href="#val-dowind">doWind</a> : ScmVal.winder list * (unit -&gt; unit) -&gt; unit
  val <a href="#val-dynamicwind">dynamicWind</a> : ScmVal.proc_val * ScmVal.proc_val * ScmVal.proc_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-withexnhandler">withExnHandler</a> : ScmVal.proc_val * ScmVal.proc_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-raisenoncontinuable">raiseNonContinuable</a> : ScmVal.scm_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-raisecontinuable">raiseContinuable</a> : ScmVal.scm_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-makeparameter">makeParameter</a> : ScmVal.scm_val * ScmVal.proc_val option * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-paramref">paramRef</a> : ScmVal.scm_val -&gt; ScmVal.scm_val
  val <a href="#val-paramsetcps">paramSetCps</a> : ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-parameterize">parameterize</a> : (ScmVal.scm_val * ScmVal.scm_val) list * ScmVal.proc_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
  val <a href="#val-forcepromisecps">forcePromiseCps</a> : ScmVal.scm_val * (ScmVal.scm_val -&gt; unit) -&gt; unit
end
</pre>

### <a name="exn-scmuncaught"></a>`ScmUncaught`

```sml
exception ScmUncaught of ScmVal.scm_val
```

Raised when a Scheme exception escapes past all active `with-exception-handler` frames.

## Direct-style error-flag bailout (\`D19\`)

### <a name="val-errflag"></a>`errFlag`

```sml
val errFlag : bool ref
```

Global error flag checked by fallible direct-style twins.

### <a name="val-errval"></a>`errVal`

```sml
val errVal : ScmVal.scm_val ref
```

Global error payload set when [`errFlag`](#val-errflag) becomes `true`.

### <a name="val-seterror"></a>`setError`

```sml
val setError : ScmVal.scm_val -> unit
```

`setError exn` records `exn` in [`errVal`](#val-errval) and sets `errFlag := true`.

### <a name="val-clearerror"></a>`clearError`

```sml
val clearError : unit -> unit
```

`clearError ()` clears [`errFlag`](#val-errflag) and resets [`errVal`](#val-errval) to `Void`.

### <a name="val-takeerror"></a>`takeError`

```sml
val takeError : unit -> ScmVal.scm_val option
```

`takeError ()` clears and returns `SOME exn` if [`errFlag`](#val-errflag) is set, else `NONE`.

### <a name="val-makesimpleerror"></a>`makeSimpleError`

```sml
val makeSimpleError : string * string * ScmVal.scm_val list -> ScmVal.scm_val
```

`makeSimpleError (who, msg, irritants)` constructs a standard error value.

## Dynamic extent state

### <a name="val-winders"></a>`winders`

```sml
val winders : ScmVal.winder list ref
```

Active `dynamic-wind` chain (innermost first).

### <a name="val-handlers"></a>`handlers`

```sml
val handlers : ScmVal.proc_val list ref
```

Active `with-exception-handler` stack (innermost first).

### <a name="val-params"></a>`params`

```sml
val params : (int * ScmVal.scm_val ref) list ref
```

Active dynamic parameter cells `(paramId, cellRef)`.

### <a name="type-uncaught_hook"></a>`uncaught_hook`

```sml
type uncaught_hook = ScmVal.scm_val -> unit
```

Handler type invoked on uncaught Scheme exceptions.

### <a name="val-uncaughthook"></a>`uncaughtHook`

```sml
val uncaughtHook : uncaught_hook ref
```

Hook invoked on uncaught exceptions (`!uncaughtHook ex`) when [`handlers`](#val-handlers) is empty.

### <a name="val-reset"></a>`reset`

```sml
val reset : unit -> unit
```

`reset ()` resets all dynamic chains, error flags, and winder IDs.

## Procedure &amp; continuation invocation (\`D21\`, \`D22\`)

### <a name="val-callproc0"></a>`callProc0`

```sml
val callProc0 : ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit
```

`callProc0 (p, k)` invokes `p` with 0 arguments and continuation `k`.

### <a name="val-callproc1"></a>`callProc1`

```sml
val callProc1 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val -> unit
```

`callProc1 (p, k, a1)` invokes `p` with 1 argument and continuation `k`.

### <a name="val-callproc2"></a>`callProc2`

```sml
val callProc2 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val * ScmVal.scm_val -> unit
```

`callProc2 (p, k, a1, a2)` invokes `p` with 2 arguments and continuation `k`.

### <a name="val-callproc3"></a>`callProc3`

```sml
val callProc3 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> unit
```

`callProc3 (p, k, a1, a2, a3)` invokes `p` with 3 arguments and continuation `k`.

### <a name="val-callproc4"></a>`callProc4`

```sml
val callProc4 : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> unit
```

`callProc4 (p, k, a1, a2, a3, a4)` invokes `p` with 4 arguments and continuation `k`.

### <a name="val-callprocn"></a>`callProcN`

```sml
val callProcN : ScmVal.proc_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val vector -> unit
```

`callProcN (p, k, args)` dispatches `p` on `args` via specialized or packed entry.

### <a name="val-callval"></a>`callVal`

```sml
val callVal : ScmVal.scm_val * (ScmVal.scm_val -> unit) * ScmVal.scm_val vector -> unit
```

`callVal (v, k, args)` invokes Scheme procedure or continuation `v` on `args`.

### <a name="val-packvalues"></a>`packValues`

```sml
val packValues : ScmVal.scm_val list -> ScmVal.scm_val
```

`packValues xs` returns `x` when `xs = [x]`, else `MultiVal (Vector.fromList xs)`.

### <a name="val-unpackvalues"></a>`unpackValues`

```sml
val unpackValues : ScmVal.scm_val -> ScmVal.scm_val list
```

`unpackValues v` unpacks `MultiVal` into its elements or `[v]`.

## Multiple-value side-buffer

### <a name="type-mv_snapshot"></a>`mv_snapshot`

```sml
type mv_snapshot = {
  count : int,
  primary : ScmVal.scm_val,
  extra : ScmVal.scm_val list
}
```

Saved snapshot of an active multiple-value return across winders/continuations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mv_snapshot.count"></a>`count` | `int` |  |
| <a name="fld-mv_snapshot.primary"></a>`primary` | `ScmVal.scm_val` |  |
| <a name="fld-mv_snapshot.extra"></a>`extra` | `ScmVal.scm_val list` |  |

### <a name="val-multiplevalueslimit"></a>`multipleValuesLimit`

```sml
val multipleValuesLimit : int
```

Maximum number of values stored in [`mvBuf`](#val-mvbuf) before falling back to `MultiVal`.

### <a name="val-mvcount"></a>`mvCount`

```sml
val mvCount : int ref
```

Mutable multiple-value count cell (`1` for a single value, `0` or `>= 2` for multi-values).

### <a name="val-mvbuf"></a>`mvBuf`

```sml
val mvBuf : ScmVal.scm_val array
```

Global side-buffer array holding extra return values at indices `1..mvCount - 1`.

### <a name="val-setvaluesvec"></a>`setValuesVec`

```sml
val setValuesVec : ScmVal.scm_val vector -> ScmVal.scm_val
```

`setValuesVec vec` stores `vec` into the multiple-value side-buffer and returns primary.

### <a name="val-setvalueslist"></a>`setValuesList`

```sml
val setValuesList : ScmVal.scm_val list -> ScmVal.scm_val
```

`setValuesList xs` stores `xs` into the multiple-value side-buffer and returns primary.

### <a name="val-getvalueslist"></a>`getValuesList`

```sml
val getValuesList : ScmVal.scm_val -> ScmVal.scm_val list
```

`getValuesList primary` reads active multiple values from `(mvCount, mvBuf)` or `MultiVal` and resets [`mvCount`](#val-mvcount).

### <a name="val-savemv"></a>`saveMV`

```sml
val saveMV : ScmVal.scm_val -> mv_snapshot
```

`saveMV primary` snapshots `(mvCount, mvBuf, primary)` and resets [`mvCount`](#val-mvcount) to `1`.

### <a name="val-restoremv"></a>`restoreMV`

```sml
val restoreMV : mv_snapshot -> ScmVal.scm_val
```

`restoreMV snap` restores `(mvCount, mvBuf)` from `snap` and returns its primary value.

## Control primitives (\`call/cc\`, \`dynamic-wind\`, exceptions, promises, parameters)

### <a name="val-reifycont"></a>`reifyCont`

```sml
val reifyCont : (ScmVal.scm_val -> unit) -> ScmVal.scm_val
```

`reifyCont k` captures the current dynamic extent `(winders, handlers, params)` into `Cont`.

### <a name="val-invokecont"></a>`invokeCont`

```sml
val invokeCont : ScmVal.cont_val * ScmVal.scm_val -> unit
```

`invokeCont (c, arg)` rewinds winders to the LCA of `!winders` and `c`'s
winders in CPS, restores [`handlers`](#val-handlers) and [`params`](#val-params), and tail-calls `c.k arg`.

### <a name="val-dowind"></a>`doWind`

```sml
val doWind : ScmVal.winder list * (unit -> unit) -> unit
```

`doWind (targetWinders, doneK)` rewinds `!winders` to `targetWinders` in CPS.

### <a name="val-dynamicwind"></a>`dynamicWind`

```sml
val dynamicWind : ScmVal.proc_val * ScmVal.proc_val * ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit
```

`dynamicWind (beforeFn, thunk, afterFn, k)` implements Scheme `dynamic-wind` in CPS.

### <a name="val-withexnhandler"></a>`withExnHandler`

```sml
val withExnHandler : ScmVal.proc_val * ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit
```

`withExnHandler (handler, thunk, k)` implements `with-exception-handler` in CPS.

### <a name="val-raisenoncontinuable"></a>`raiseNonContinuable`

```sml
val raiseNonContinuable : ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
```

`raiseNonContinuable (obj, k)` invokes the active exception handler; if it returns,
raises a secondary non-continuable violation.

### <a name="val-raisecontinuable"></a>`raiseContinuable`

```sml
val raiseContinuable : ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
```

`raiseContinuable (obj, k)` invokes the active exception handler, resuming `k`
if it returns normally.

### <a name="val-makeparameter"></a>`makeParameter`

```sml
val makeParameter : ScmVal.scm_val * ScmVal.proc_val option * (ScmVal.scm_val -> unit) -> unit
```

`makeParameter (init, convOpt, k)` constructs a parameter object, applying `convOpt` in CPS.

### <a name="val-paramref"></a>`paramRef`

```sml
val paramRef : ScmVal.scm_val -> ScmVal.scm_val
```

`paramRef p` reads the current dynamic value of parameter `p`.

### <a name="val-paramsetcps"></a>`paramSetCps`

```sml
val paramSetCps : ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
```

`paramSetCps (p, newVal, k)` updates the active dynamic binding cell of `p` in CPS.

### <a name="val-parameterize"></a>`parameterize`

```sml
val parameterize : (ScmVal.scm_val * ScmVal.scm_val) list * ScmVal.proc_val * (ScmVal.scm_val -> unit) -> unit
```

`parameterize (bindings, thunk, k)` dynamically binds `bindings` across `thunk` in CPS.

### <a name="val-forcepromisecps"></a>`forcePromiseCps`

```sml
val forcePromiseCps : ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
```

`forcePromiseCps (p, k)` iteratively forces an R7RS `delay`/`delay-force` promise in CPS.

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_control\_sig.sml; do not edit.</sub>
