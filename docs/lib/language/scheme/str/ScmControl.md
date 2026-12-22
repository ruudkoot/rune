# structure ScmControl

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ScmControl**

|  |  |
| --- | --- |
| Signature | [`SCM_CONTROL`](../sig/SCM_CONTROL.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_control.sml](../../../../../lib/language/scheme/runtime/scm_control.sml) |

## Synopsis

```sml
structure ScmControl :> SCM_CONTROL
```

## Members

What each means is on [`SCM_CONTROL`](../sig/SCM_CONTROL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`mv_snapshot`](../sig/SCM_CONTROL.md#type-mv_snapshot) | `{count : int, extra : ScmVal.scm_val list, primary : ScmVal.scm_val}` |
| type | [`uncaught_hook`](../sig/SCM_CONTROL.md#type-uncaught_hook) | `ScmVal.scm_val -> unit` |
| exception | [`ScmUncaught`](../sig/SCM_CONTROL.md#exn-scmuncaught) | `of ScmVal.scm_val` |
| val | [`callProc0`](../sig/SCM_CONTROL.md#val-callproc0) | `ScmVal.proc_val * uncaught_hook -> unit` |
| val | [`callProc1`](../sig/SCM_CONTROL.md#val-callproc1) | `ScmVal.proc_val * uncaught_hook * ScmVal.scm_val -> unit` |
| val | [`callProc2`](../sig/SCM_CONTROL.md#val-callproc2) | `ScmVal.proc_val * uncaught_hook * ScmVal.scm_val * ScmVal.scm_val -> unit` |
| val | [`callProc3`](../sig/SCM_CONTROL.md#val-callproc3) | `ScmVal.proc_val * uncaught_hook * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> unit` |
| val | [`callProc4`](../sig/SCM_CONTROL.md#val-callproc4) | `ScmVal.proc_val * uncaught_hook * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> unit` |
| val | [`callProcN`](../sig/SCM_CONTROL.md#val-callprocn) | `ScmVal.proc_val * uncaught_hook * ScmVal.scm_val vector -> unit` |
| val | [`callVal`](../sig/SCM_CONTROL.md#val-callval) | `ScmVal.scm_val * uncaught_hook * ScmVal.scm_val vector -> unit` |
| val | [`clearError`](../sig/SCM_CONTROL.md#val-clearerror) | `unit -> unit` |
| val | [`doWind`](../sig/SCM_CONTROL.md#val-dowind) | `ScmVal.winder list * (unit -> unit) -> unit` |
| val | [`dynamicWind`](../sig/SCM_CONTROL.md#val-dynamicwind) | `ScmVal.proc_val * ScmVal.proc_val * ScmVal.proc_val * uncaught_hook -> unit` |
| val | [`errFlag`](../sig/SCM_CONTROL.md#val-errflag) | `bool ref` |
| val | [`errVal`](../sig/SCM_CONTROL.md#val-errval) | `ScmVal.scm_val ref` |
| val | [`forcePromiseCps`](../sig/SCM_CONTROL.md#val-forcepromisecps) | `ScmVal.scm_val * uncaught_hook -> unit` |
| val | [`getValuesList`](../sig/SCM_CONTROL.md#val-getvalueslist) | `ScmVal.scm_val -> ScmVal.scm_val list` |
| val | [`handlers`](../sig/SCM_CONTROL.md#val-handlers) | `ScmVal.proc_val list ref` |
| val | [`invokeCont`](../sig/SCM_CONTROL.md#val-invokecont) | `ScmVal.cont_val * ScmVal.scm_val -> unit` |
| val | [`makeParameter`](../sig/SCM_CONTROL.md#val-makeparameter) | `ScmVal.scm_val * ScmVal.proc_val option * uncaught_hook -> unit` |
| val | [`makeSimpleError`](../sig/SCM_CONTROL.md#val-makesimpleerror) | `string * string * ScmVal.scm_val list -> ScmVal.scm_val` |
| val | [`multipleValuesLimit`](../sig/SCM_CONTROL.md#val-multiplevalueslimit) | `int` |
| val | [`mvBuf`](../sig/SCM_CONTROL.md#val-mvbuf) | `ScmVal.scm_val array` |
| val | [`mvCount`](../sig/SCM_CONTROL.md#val-mvcount) | `int ref` |
| val | [`packValues`](../sig/SCM_CONTROL.md#val-packvalues) | `ScmVal.scm_val list -> ScmVal.scm_val` |
| val | [`paramRef`](../sig/SCM_CONTROL.md#val-paramref) | `ScmVal.scm_val -> ScmVal.scm_val` |
| val | [`paramSetCps`](../sig/SCM_CONTROL.md#val-paramsetcps) | `ScmVal.scm_val * ScmVal.scm_val * uncaught_hook -> unit` |
| val | [`parameterize`](../sig/SCM_CONTROL.md#val-parameterize) | `(ScmVal.scm_val * ScmVal.scm_val) list * ScmVal.proc_val * uncaught_hook -> unit` |
| val | [`params`](../sig/SCM_CONTROL.md#val-params) | `(int * ScmVal.scm_val ref) list ref` |
| val | [`raiseContinuable`](../sig/SCM_CONTROL.md#val-raisecontinuable) | `ScmVal.scm_val * uncaught_hook -> unit` |
| val | [`raiseNonContinuable`](../sig/SCM_CONTROL.md#val-raisenoncontinuable) | `ScmVal.scm_val * uncaught_hook -> unit` |
| val | [`reifyCont`](../sig/SCM_CONTROL.md#val-reifycont) | `uncaught_hook -> ScmVal.scm_val` |
| val | [`reset`](../sig/SCM_CONTROL.md#val-reset) | `unit -> unit` |
| val | [`restoreMV`](../sig/SCM_CONTROL.md#val-restoremv) | `mv_snapshot -> ScmVal.scm_val` |
| val | [`saveMV`](../sig/SCM_CONTROL.md#val-savemv) | `ScmVal.scm_val -> mv_snapshot` |
| val | [`setError`](../sig/SCM_CONTROL.md#val-seterror) | `uncaught_hook` |
| val | [`setValuesList`](../sig/SCM_CONTROL.md#val-setvalueslist) | `ScmVal.scm_val list -> ScmVal.scm_val` |
| val | [`setValuesVec`](../sig/SCM_CONTROL.md#val-setvaluesvec) | `ScmVal.scm_val vector -> ScmVal.scm_val` |
| val | [`takeError`](../sig/SCM_CONTROL.md#val-takeerror) | `unit -> ScmVal.scm_val option` |
| val | [`uncaughtHook`](../sig/SCM_CONTROL.md#val-uncaughthook) | `uncaught_hook ref` |
| val | [`unpackValues`](../sig/SCM_CONTROL.md#val-unpackvalues) | `ScmVal.scm_val -> ScmVal.scm_val list` |
| val | [`winders`](../sig/SCM_CONTROL.md#val-winders) | `ScmVal.winder list ref` |
| val | [`withExnHandler`](../sig/SCM_CONTROL.md#val-withexnhandler) | `ScmVal.proc_val * ScmVal.proc_val * uncaught_hook -> unit` |

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_control.sml; do not edit.</sub>
