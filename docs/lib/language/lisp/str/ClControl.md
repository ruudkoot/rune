# structure ClControl

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClControl**

|  |  |
| --- | --- |
| Signature | [`CL_CONTROL`](../sig/CL_CONTROL.md) |
| Status | required |
| Members | 69 |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_control.sml](../../../../../lib/language/lisp/runtime/cl_control.sml) |

## Synopsis

```sml
structure ClControl :> CL_CONTROL
```

Direct-style Common Lisp control runtime ([`CL_CONTROL`](../sig/CL_CONTROL.md)).

## Members

What each means is on [`CL_CONTROL`](../sig/CL_CONTROL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`compile_file_hook`](../sig/CL_CONTROL.md#type-compile_file_hook) | `ClVal.cl_val vector -> ClVal.cl_val` |
| type | [`compile_hook`](../sig/CL_CONTROL.md#type-compile_hook) | `ClVal.cl_val vector -> ClVal.cl_val` |
| type | [`cond_subtype_hook`](../sig/CL_CONTROL.md#type-cond_subtype_hook) | `ClVal.cl_val * ClVal.cl_val -> bool` |
| type | [`debugger_hook`](../sig/CL_CONTROL.md#type-debugger_hook) | `ClVal.cl_val * ClVal.cl_restart list -> ClVal.cl_val` |
| type | [`eval_hook`](../sig/CL_CONTROL.md#type-eval_hook) | `ClVal.cl_val -> ClVal.cl_val` |
| type | [`handler_entry`](../sig/CL_CONTROL.md#type-handler_entry) | `{condType : ClVal.cl_val, handler : ClVal.cl_fun}` |
| type | [`load_hook`](../sig/CL_CONTROL.md#type-load_hook) | `ClVal.cl_val vector -> ClVal.cl_val` |
| type | [`macroexpand_hook`](../sig/CL_CONTROL.md#type-macroexpand_hook) | `ClVal.cl_val vector -> ClVal.cl_val` |
| type | [`make_condition_hook`](../sig/CL_CONTROL.md#type-make_condition_hook) | `ClVal.cl_val * ClVal.cl_val list -> ClVal.cl_val` |
| type | [`mv_snapshot`](../sig/CL_CONTROL.md#type-mv_snapshot) | *a type of its own* |
| type | [`read_eval_hook`](../sig/CL_CONTROL.md#type-read_eval_hook) | `ClVal.cl_val -> ClVal.cl_val` |
| exception | [`ClCondition`](../sig/CL_CONTROL.md#exn-clcondition) | `of ClVal.cl_val` |
| exception | [`ClExit`](../sig/CL_CONTROL.md#exn-clexit) | `of int * ClVal.cl_val` |
| exception | [`ClThrow`](../sig/CL_CONTROL.md#exn-clthrow) | `of int * ClVal.cl_val` |
| val | [`callFun0`](../sig/CL_CONTROL.md#val-callfun0) | `ClVal.cl_fun -> ClVal.cl_val` |
| val | [`callFun1`](../sig/CL_CONTROL.md#val-callfun1) | `ClVal.cl_fun * ClVal.cl_val -> ClVal.cl_val` |
| val | [`callFun2`](../sig/CL_CONTROL.md#val-callfun2) | `ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val` |
| val | [`callFun3`](../sig/CL_CONTROL.md#val-callfun3) | `ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val` |
| val | [`callFun4`](../sig/CL_CONTROL.md#val-callfun4) | `ClVal.cl_fun * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val` |
| val | [`callFunN`](../sig/CL_CONTROL.md#val-callfunn) | `ClVal.cl_fun * ClVal.cl_val vector -> ClVal.cl_val` |
| val | [`callVal`](../sig/CL_CONTROL.md#val-callval) | `ClVal.cl_val * ClVal.cl_val vector -> ClVal.cl_val` |
| val | [`catchStack`](../sig/CL_CONTROL.md#val-catchstack) | `(int * ClVal.cl_val) list ref` |
| val | [`cerror`](../sig/CL_CONTROL.md#val-cerror) | `string * ClVal.cl_val -> ClVal.cl_val` |
| val | [`compileFileHook`](../sig/CL_CONTROL.md#val-compilefilehook) | `load_hook ref` |
| val | [`compileHook`](../sig/CL_CONTROL.md#val-compilehook) | `load_hook ref` |
| val | [`computeRestarts`](../sig/CL_CONTROL.md#val-computerestarts) | `ClVal.cl_val option -> ClVal.cl_restart list` |
| val | [`condMatchesType`](../sig/CL_CONTROL.md#val-condmatchestype) | `cond_subtype_hook` |
| val | [`condSubtypeHook`](../sig/CL_CONTROL.md#val-condsubtypehook) | `cond_subtype_hook ref` |
| val | [`conditionDesc`](../sig/CL_CONTROL.md#val-conditiondesc) | `string -> ClVal.cl_struct_desc option` |
| val | [`debuggerHook`](../sig/CL_CONTROL.md#val-debuggerhook) | `debugger_hook option ref` |
| val | [`defaultCondSubtype`](../sig/CL_CONTROL.md#val-defaultcondsubtype) | `cond_subtype_hook` |
| val | [`defaultMakeCond`](../sig/CL_CONTROL.md#val-defaultmakecond) | `make_condition_hook` |
| val | [`enterExtent`](../sig/CL_CONTROL.md#val-enterextent) | `unit -> int * bool ref` |
| val | [`error`](../sig/CL_CONTROL.md#val-error) | `ClVal.cl_val -> 'a` |
| val | [`evalHook`](../sig/CL_CONTROL.md#val-evalhook) | `eval_hook ref` |
| val | [`exitExtent`](../sig/CL_CONTROL.md#val-exitextent) | `int * bool ref * ClVal.cl_val -> 'a` |
| val | [`findRestart`](../sig/CL_CONTROL.md#val-findrestart) | `ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_restart option` |
| val | [`freshToken`](../sig/CL_CONTROL.md#val-freshtoken) | `unit -> int` |
| val | [`getValuesList`](../sig/CL_CONTROL.md#val-getvalueslist) | `ClVal.cl_val -> ClVal.cl_val list` |
| val | [`handlerStack`](../sig/CL_CONTROL.md#val-handlerstack) | `handler_entry list list ref` |
| val | [`invokeRestart`](../sig/CL_CONTROL.md#val-invokerestart) | `make_condition_hook` |
| val | [`isConditionStruct`](../sig/CL_CONTROL.md#val-isconditionstruct) | `ClVal.cl_val -> bool` |
| val | [`loadHook`](../sig/CL_CONTROL.md#val-loadhook) | `load_hook ref` |
| val | [`macroexpandHook`](../sig/CL_CONTROL.md#val-macroexpandhook) | `load_hook ref` |
| val | [`makeConditionHook`](../sig/CL_CONTROL.md#val-makeconditionhook) | `make_condition_hook ref` |
| val | [`makeSimpleCondition`](../sig/CL_CONTROL.md#val-makesimplecondition) | `string * string * (string * ClVal.cl_val) list -> ClVal.cl_val` |
| val | [`multipleValuesLimit`](../sig/CL_CONTROL.md#val-multiplevalueslimit) | `int` |
| val | [`mvBuf`](../sig/CL_CONTROL.md#val-mvbuf) | `ClVal.cl_val array` |
| val | [`mvCount`](../sig/CL_CONTROL.md#val-mvcount) | `int ref` |
| val | [`popCatch`](../sig/CL_CONTROL.md#val-popcatch) | `(int * ClVal.cl_val) list -> unit` |
| val | [`pushCatch`](../sig/CL_CONTROL.md#val-pushcatch) | `ClVal.cl_val -> int * (int * ClVal.cl_val) list` |
| val | [`readEvalHook`](../sig/CL_CONTROL.md#val-readevalhook) | `eval_hook ref` |
| val | [`reset`](../sig/CL_CONTROL.md#val-reset) | `unit -> unit` |
| val | [`restartStack`](../sig/CL_CONTROL.md#val-restartstack) | `ClVal.cl_restart list list ref` |
| val | [`restoreMV`](../sig/CL_CONTROL.md#val-restoremv) | `mv_snapshot -> ClVal.cl_val` |
| val | [`saveMV`](../sig/CL_CONTROL.md#val-savemv) | `ClVal.cl_val -> mv_snapshot` |
| val | [`setValues0`](../sig/CL_CONTROL.md#val-setvalues0) | `unit -> ClVal.cl_val` |
| val | [`setValues1`](../sig/CL_CONTROL.md#val-setvalues1) | `eval_hook` |
| val | [`setValues2`](../sig/CL_CONTROL.md#val-setvalues2) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val` |
| val | [`setValues3`](../sig/CL_CONTROL.md#val-setvalues3) | `ClVal.cl_val * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val` |
| val | [`setValuesList`](../sig/CL_CONTROL.md#val-setvalueslist) | `ClVal.cl_val list -> ClVal.cl_val` |
| val | [`setValuesVec`](../sig/CL_CONTROL.md#val-setvaluesvec) | `load_hook` |
| val | [`signal`](../sig/CL_CONTROL.md#val-signal) | `eval_hook` |
| val | [`throwTo`](../sig/CL_CONTROL.md#val-throwto) | `ClVal.cl_val * ClVal.cl_val -> 'a` |
| val | [`toFun`](../sig/CL_CONTROL.md#val-tofun) | `ClVal.cl_val -> ClVal.cl_fun` |
| val | [`warn`](../sig/CL_CONTROL.md#val-warn) | `eval_hook` |
| val | [`withConditionRestarts`](../sig/CL_CONTROL.md#val-withconditionrestarts) | `ClVal.cl_val * ClVal.cl_restart list * (unit -> 'a) -> 'a` |
| val | [`withHandlerBind`](../sig/CL_CONTROL.md#val-withhandlerbind) | `handler_entry list * (unit -> 'a) -> 'a` |
| val | [`withRestartBind`](../sig/CL_CONTROL.md#val-withrestartbind) | `ClVal.cl_restart list * (unit -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_control.sml; do not edit.</sub>
