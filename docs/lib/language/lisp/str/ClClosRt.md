# structure ClClosRt

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClClosRt**

|  |  |
| --- | --- |
| Signature | [`CL_CLOS_RT`](../sig/CL_CLOS_RT.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_clos\_rt.sml](../../../../../lib/language/lisp/runtime/cl_clos_rt.sml) |

## Synopsis

```sml
structure ClClosRt :> CL_CLOS_RT
```

Metaobject-first CLOS runtime support and PIC4 cache ([`CL_CLOS_RT`](../sig/CL_CLOS_RT.md)).

## Members

What each means is on [`CL_CLOS_RT`](../sig/CL_CLOS_RT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`pic4`](../sig/CL_CLOS_RT.md#type-pic4) | *a type of its own* |
| val | [`dispatchPic41`](../sig/CL_CLOS_RT.md#val-dispatchpic41) | `pic4 * ClVal.cl_val -> ClVal.cl_val` |
| val | [`dispatchPic42`](../sig/CL_CLOS_RT.md#val-dispatchpic42) | `pic4 * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val` |
| val | [`dispatchPic4Id`](../sig/CL_CLOS_RT.md#val-dispatchpic4id) | `int * ClVal.cl_val vector -> ClVal.cl_val` |
| val | [`dispatchPic4Id1`](../sig/CL_CLOS_RT.md#val-dispatchpic4id1) | `int * ClVal.cl_val -> ClVal.cl_val` |
| val | [`dispatchPic4Id2`](../sig/CL_CLOS_RT.md#val-dispatchpic4id2) | `int * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val` |
| val | [`dispatchPic4N`](../sig/CL_CLOS_RT.md#val-dispatchpic4n) | `pic4 * ClVal.cl_val vector -> ClVal.cl_val` |
| val | [`ensureCurrent`](../sig/CL_CLOS_RT.md#val-ensurecurrent) | `ClVal.cl_clos_instance -> ClVal.class_wrapper` |
| val | [`ensureCurrentId`](../sig/CL_CLOS_RT.md#val-ensurecurrentid) | `ClVal.cl_clos_instance -> int` |
| val | [`funcallableFnOpt`](../sig/CL_CLOS_RT.md#val-funcallablefnopt) | `ClVal.cl_clos_instance -> ClVal.cl_fun option` |
| val | [`instanceClassObj`](../sig/CL_CLOS_RT.md#val-instanceclassobj) | `ClVal.cl_clos_instance -> ClVal.cl_val` |
| val | [`instanceSlotArray`](../sig/CL_CLOS_RT.md#val-instanceslotarray) | `ClVal.cl_clos_instance -> ClVal.cl_val array` |
| val | [`instanceSlotAt`](../sig/CL_CLOS_RT.md#val-instanceslotat) | `ClVal.cl_clos_instance * int -> ClVal.cl_val` |
| val | [`instanceSlotAtOr`](../sig/CL_CLOS_RT.md#val-instanceslotator) | `ClVal.cl_clos_instance * int * ClVal.cl_val -> ClVal.cl_val` |
| val | [`instanceSlotBoundpAt`](../sig/CL_CLOS_RT.md#val-instanceslotboundpat) | `ClVal.cl_clos_instance * int -> bool` |
| val | [`instanceSlotCount`](../sig/CL_CLOS_RT.md#val-instanceslotcount) | `ClVal.cl_clos_instance -> int` |
| val | [`instanceSlotMakunboundAt`](../sig/CL_CLOS_RT.md#val-instanceslotmakunboundat) | `ClVal.cl_clos_instance * int -> unit` |
| val | [`instanceWrapper`](../sig/CL_CLOS_RT.md#val-instancewrapper) | `ClVal.cl_clos_instance -> ClVal.class_wrapper` |
| val | [`invalidatePic4`](../sig/CL_CLOS_RT.md#val-invalidatepic4) | `pic4 -> unit` |
| val | [`invalidatePic4Id`](../sig/CL_CLOS_RT.md#val-invalidatepic4id) | `int -> unit` |
| val | [`isFuncallableInstance`](../sig/CL_CLOS_RT.md#val-isfuncallableinstance) | `ClVal.cl_clos_instance -> bool` |
| val | [`isObsolete`](../sig/CL_CLOS_RT.md#val-isobsolete) | `ClVal.class_wrapper -> bool` |
| val | [`lookupWrapper`](../sig/CL_CLOS_RT.md#val-lookupwrapper) | `int -> ClVal.class_wrapper` |
| val | [`makeInstance`](../sig/CL_CLOS_RT.md#val-makeinstance) | `ClVal.class_wrapper * ClVal.cl_val array * ClVal.cl_fun option -> ClVal.cl_clos_instance` |
| val | [`makePic4`](../sig/CL_CLOS_RT.md#val-makepic4) | `int * (ClVal.cl_val vector -> ClVal.cl_fun) -> pic4` |
| val | [`makePic4Id`](../sig/CL_CLOS_RT.md#val-makepic4id) | `int * (ClVal.cl_val vector -> ClVal.cl_fun) -> int` |
| val | [`makeUnboundInstance`](../sig/CL_CLOS_RT.md#val-makeunboundinstance) | `ClVal.class_wrapper * int * ClVal.cl_fun option -> ClVal.cl_clos_instance` |
| val | [`makeWrapper`](../sig/CL_CLOS_RT.md#val-makewrapper) | `{className : ClSym.sym, classObj : ClVal.cl_val, slotNames : ClSym.sym list, updateFn : (ClVal.cl_clos_instance -> unit) option} -> ClVal.class_wrapper` |
| val | [`markObsolete`](../sig/CL_CLOS_RT.md#val-markobsolete) | `ClVal.class_wrapper -> unit` |
| val | [`resetSlots`](../sig/CL_CLOS_RT.md#val-resetslots) | `ClVal.cl_clos_instance * ClVal.class_wrapper * int * (int * ClVal.cl_val) list -> ClVal.cl_clos_instance` |
| val | [`setFuncallableInstanceFunction`](../sig/CL_CLOS_RT.md#val-setfuncallableinstancefunction) | `ClVal.cl_clos_instance * ClVal.cl_fun -> unit` |
| val | [`setInstanceSlotAt`](../sig/CL_CLOS_RT.md#val-setinstanceslotat) | `ClVal.cl_clos_instance * int * ClVal.cl_val -> ClVal.cl_val` |
| val | [`setInstanceSlots`](../sig/CL_CLOS_RT.md#val-setinstanceslots) | `ClVal.cl_clos_instance * ClVal.cl_val array -> unit` |
| val | [`setInstanceWrapper`](../sig/CL_CLOS_RT.md#val-setinstancewrapper) | `ClVal.cl_clos_instance * ClVal.class_wrapper -> unit` |
| val | [`setSlotValue`](../sig/CL_CLOS_RT.md#val-setslotvalue) | `ClVal.cl_clos_instance * ClSym.sym * ClVal.cl_val -> ClVal.cl_val` |
| val | [`setWrapperClassObj`](../sig/CL_CLOS_RT.md#val-setwrapperclassobj) | `ClVal.class_wrapper * ClVal.cl_val -> unit` |
| val | [`setWrapperUpdateFn`](../sig/CL_CLOS_RT.md#val-setwrapperupdatefn) | `ClVal.class_wrapper * (ClVal.cl_clos_instance -> unit) option -> unit` |
| val | [`slotBoundp`](../sig/CL_CLOS_RT.md#val-slotboundp) | `ClVal.cl_clos_instance * ClSym.sym -> bool` |
| val | [`slotExistsP`](../sig/CL_CLOS_RT.md#val-slotexistsp) | `ClVal.cl_clos_instance * ClSym.sym -> bool` |
| val | [`slotIndexOpt`](../sig/CL_CLOS_RT.md#val-slotindexopt) | `ClVal.class_wrapper * ClSym.sym -> int option` |
| val | [`slotMakunbound`](../sig/CL_CLOS_RT.md#val-slotmakunbound) | `ClVal.cl_clos_instance * ClSym.sym -> ClVal.cl_clos_instance` |
| val | [`slotValue`](../sig/CL_CLOS_RT.md#val-slotvalue) | `ClVal.cl_clos_instance * ClSym.sym -> ClVal.cl_val` |
| val | [`wrapperClassName`](../sig/CL_CLOS_RT.md#val-wrapperclassname) | `ClVal.class_wrapper -> ClSym.sym` |
| val | [`wrapperClassObj`](../sig/CL_CLOS_RT.md#val-wrapperclassobj) | `ClVal.class_wrapper -> ClVal.cl_val` |
| val | [`wrapperId`](../sig/CL_CLOS_RT.md#val-wrapperid) | `ClVal.class_wrapper -> int` |
| val | [`wrapperSlotNames`](../sig/CL_CLOS_RT.md#val-wrapperslotnames) | `ClVal.class_wrapper -> ClSym.sym list` |

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_clos\_rt.sml; do not edit.</sub>
