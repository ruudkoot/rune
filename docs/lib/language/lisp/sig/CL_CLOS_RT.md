# signature CL_CLOS_RT

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_CLOS_RT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_clos\_rt\_sig.sml](../../../../../lib/language/lisp/runtime/cl_clos_rt_sig.sml) |

## Synopsis

```sml
signature CL_CLOS_RT
structure ClClosRt :> CL_CLOS_RT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClClosRt`](../str/ClClosRt.md) | Metaobject-first CLOS runtime support and PIC4 cache ([`CL_CLOS_RT`](CL_CLOS_RT.md)). | [lib/language/lisp/runtime/cl\_clos\_rt.sml](../../../../../lib/language/lisp/runtime/cl_clos_rt.sml) |

Metaobject-first CLOS runtime support: `ClassWrapper`, obsolete instance
lazy updates, slot accessors, and 4-entry polymorphic inline dispatch cache
(`PIC4`) (docs/plans/language/lisp.md, D8, D22, M7, M17, M18).

## Contents

[Class wrappers &amp; instances](#class-wrappers--instances) &middot;
[4-entry polymorphic inline cache (\`PIC4\`)](#4-entry-polymorphic-inline-cache-pic4)

## Interface

<pre>
signature CL_CLOS_RT =
sig
  type <a href="#type-pic4">pic4</a>
  val <a href="#val-makewrapper">makeWrapper</a> : {
    <a href="#fld-makewrapper.classobj">classObj</a> : ClVal.cl_val,
    <a href="#fld-makewrapper.classname">className</a> : ClSym.sym,
    <a href="#fld-makewrapper.slotnames">slotNames</a> : ClSym.sym list,
    <a href="#fld-makewrapper.updatefn">updateFn</a> : (ClVal.cl_clos_instance -&gt; unit) option
  } -&gt; ClVal.class_wrapper
  val <a href="#val-wrapperid">wrapperId</a> : ClVal.class_wrapper -&gt; int
  val <a href="#val-isobsolete">isObsolete</a> : ClVal.class_wrapper -&gt; bool
  val <a href="#val-markobsolete">markObsolete</a> : ClVal.class_wrapper -&gt; unit
  val <a href="#val-lookupwrapper">lookupWrapper</a> : int -&gt; ClVal.class_wrapper
  val <a href="#val-wrapperclassobj">wrapperClassObj</a> : ClVal.class_wrapper -&gt; ClVal.cl_val
  val <a href="#val-setwrapperclassobj">setWrapperClassObj</a> : ClVal.class_wrapper * ClVal.cl_val -&gt; unit
  val <a href="#val-wrapperclassname">wrapperClassName</a> : ClVal.class_wrapper -&gt; ClSym.sym
  val <a href="#val-wrapperslotnames">wrapperSlotNames</a> : ClVal.class_wrapper -&gt; ClSym.sym list
  val <a href="#val-setwrapperupdatefn">setWrapperUpdateFn</a> : ClVal.class_wrapper * (ClVal.cl_clos_instance -&gt; unit) option -&gt; unit
  val <a href="#val-makeinstance">makeInstance</a> : ClVal.class_wrapper * ClVal.cl_val array * ClVal.cl_fun option -&gt; ClVal.cl_clos_instance
  val <a href="#val-makeunboundinstance">makeUnboundInstance</a> : ClVal.class_wrapper * int * ClVal.cl_fun option -&gt; ClVal.cl_clos_instance
  val <a href="#val-ensurecurrent">ensureCurrent</a> : ClVal.cl_clos_instance -&gt; ClVal.class_wrapper
  val <a href="#val-ensurecurrentid">ensureCurrentId</a> : ClVal.cl_clos_instance -&gt; int
  val <a href="#val-instanceslotarray">instanceSlotArray</a> : ClVal.cl_clos_instance -&gt; ClVal.cl_val array
  val <a href="#val-instancewrapper">instanceWrapper</a> : ClVal.cl_clos_instance -&gt; ClVal.class_wrapper
  val <a href="#val-setinstancewrapper">setInstanceWrapper</a> : ClVal.cl_clos_instance * ClVal.class_wrapper -&gt; unit
  val <a href="#val-instanceclassobj">instanceClassObj</a> : ClVal.cl_clos_instance -&gt; ClVal.cl_val
  val <a href="#val-instanceslotcount">instanceSlotCount</a> : ClVal.cl_clos_instance -&gt; int
  val <a href="#val-setinstanceslots">setInstanceSlots</a> : ClVal.cl_clos_instance * ClVal.cl_val array -&gt; unit
  val <a href="#val-slotindexopt">slotIndexOpt</a> : ClVal.class_wrapper * ClSym.sym -&gt; int option
  val <a href="#val-instanceslotat">instanceSlotAt</a> : ClVal.cl_clos_instance * int -&gt; ClVal.cl_val
  val <a href="#val-instanceslotator">instanceSlotAtOr</a> : ClVal.cl_clos_instance * int * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-resetslots">resetSlots</a> : ClVal.cl_clos_instance * ClVal.class_wrapper * int * (int * ClVal.cl_val) list -&gt; ClVal.cl_clos_instance
  val <a href="#val-setinstanceslotat">setInstanceSlotAt</a> : ClVal.cl_clos_instance * int * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-instanceslotboundpat">instanceSlotBoundpAt</a> : ClVal.cl_clos_instance * int -&gt; bool
  val <a href="#val-instanceslotmakunboundat">instanceSlotMakunboundAt</a> : ClVal.cl_clos_instance * int -&gt; unit
  val <a href="#val-slotexistsp">slotExistsP</a> : ClVal.cl_clos_instance * ClSym.sym -&gt; bool
  val <a href="#val-slotvalue">slotValue</a> : ClVal.cl_clos_instance * ClSym.sym -&gt; ClVal.cl_val
  val <a href="#val-setslotvalue">setSlotValue</a> : ClVal.cl_clos_instance * ClSym.sym * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-slotboundp">slotBoundp</a> : ClVal.cl_clos_instance * ClSym.sym -&gt; bool
  val <a href="#val-slotmakunbound">slotMakunbound</a> : ClVal.cl_clos_instance * ClSym.sym -&gt; ClVal.cl_clos_instance
  val <a href="#val-setfuncallableinstancefunction">setFuncallableInstanceFunction</a> : ClVal.cl_clos_instance * ClVal.cl_fun -&gt; unit
  val <a href="#val-isfuncallableinstance">isFuncallableInstance</a> : ClVal.cl_clos_instance -&gt; bool
  val <a href="#val-funcallablefnopt">funcallableFnOpt</a> : ClVal.cl_clos_instance -&gt; ClVal.cl_fun option
  val <a href="#val-makepic4">makePic4</a> : int * (ClVal.cl_val vector -&gt; ClVal.cl_fun) -&gt; pic4
  val <a href="#val-invalidatepic4">invalidatePic4</a> : pic4 -&gt; unit
  val <a href="#val-dispatchpic41">dispatchPic41</a> : pic4 * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-dispatchpic42">dispatchPic42</a> : pic4 * ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-dispatchpic4n">dispatchPic4N</a> : pic4 * ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-makepic4id">makePic4Id</a> : int * (ClVal.cl_val vector -&gt; ClVal.cl_fun) -&gt; int
  val <a href="#val-invalidatepic4id">invalidatePic4Id</a> : int -&gt; unit
  val <a href="#val-dispatchpic4id">dispatchPic4Id</a> : int * ClVal.cl_val vector -&gt; ClVal.cl_val
  val <a href="#val-dispatchpic4id1">dispatchPic4Id1</a> : int * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-dispatchpic4id2">dispatchPic4Id2</a> : int * ClVal.cl_val * ClVal.cl_val -&gt; ClVal.cl_val
end
</pre>

### <a name="type-pic4"></a>`pic4`

```sml
type pic4
```

4-entry polymorphic class-wrapper inline cache (`D22` / `E4`).

## Class wrappers &amp; instances

### <a name="val-makewrapper"></a>`makeWrapper`

```sml
val makeWrapper : {
  classObj : ClVal.cl_val,
  className : ClSym.sym,
  slotNames : ClSym.sym list,
  updateFn : (ClVal.cl_clos_instance -> unit) option
} -> ClVal.class_wrapper
```

`makeWrapper spec` allocates a fresh non-obsolete `class_wrapper`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makewrapper.classobj"></a>`classObj` | `ClVal.cl_val` |  |
| <a name="fld-makewrapper.classname"></a>`className` | `ClSym.sym` |  |
| <a name="fld-makewrapper.slotnames"></a>`slotNames` | `ClSym.sym list` |  |
| <a name="fld-makewrapper.updatefn"></a>`updateFn` | `(ClVal.cl_clos_instance -> unit) option` |  |

### <a name="val-wrapperid"></a>`wrapperId`

```sml
val wrapperId : ClVal.class_wrapper -> int
```

`wrapperId w` returns the unique monotonic wrapper identifier.

### <a name="val-isobsolete"></a>`isObsolete`

```sml
val isObsolete : ClVal.class_wrapper -> bool
```

`isObsolete w` returns `true` iff `w` has been invalidated by class redefinition.

### <a name="val-markobsolete"></a>`markObsolete`

```sml
val markObsolete : ClVal.class_wrapper -> unit
```

`markObsolete w` marks wrapper `w` obsolete for lazy instance migration.

### <a name="val-lookupwrapper"></a>`lookupWrapper`

```sml
val lookupWrapper : int -> ClVal.class_wrapper
```

`lookupWrapper id` returns the `class_wrapper` registered under `id`, signaling an error if absent.

### <a name="val-wrapperclassobj"></a>`wrapperClassObj`

```sml
val wrapperClassObj : ClVal.class_wrapper -> ClVal.cl_val
```

`wrapperClassObj w` returns the class metaobject bound to wrapper `w`.

### <a name="val-setwrapperclassobj"></a>`setWrapperClassObj`

```sml
val setWrapperClassObj : ClVal.class_wrapper * ClVal.cl_val -> unit
```

`setWrapperClassObj (w, cls)` updates the class metaobject bound to `w`.

### <a name="val-wrapperclassname"></a>`wrapperClassName`

```sml
val wrapperClassName : ClVal.class_wrapper -> ClSym.sym
```

`wrapperClassName w` returns the class name symbol of wrapper `w`.

### <a name="val-wrapperslotnames"></a>`wrapperSlotNames`

```sml
val wrapperSlotNames : ClVal.class_wrapper -> ClSym.sym list
```

`wrapperSlotNames w` returns the ordered instance slot names of `w`.

### <a name="val-setwrapperupdatefn"></a>`setWrapperUpdateFn`

```sml
val setWrapperUpdateFn : ClVal.class_wrapper * (ClVal.cl_clos_instance -> unit) option -> unit
```

`setWrapperUpdateFn (w, fnOpt)` sets or clears the lazy migration callback of `w`.

### <a name="val-makeinstance"></a>`makeInstance`

```sml
val makeInstance : ClVal.class_wrapper * ClVal.cl_val array * ClVal.cl_fun option -> ClVal.cl_clos_instance
```

`makeInstance (w, slots, fnOpt)` allocates a CLOS standard or funcallable instance.

### <a name="val-makeunboundinstance"></a>`makeUnboundInstance`

```sml
val makeUnboundInstance : ClVal.class_wrapper * int * ClVal.cl_fun option -> ClVal.cl_clos_instance
```

`makeUnboundInstance (w, nSlots, fnOpt)` allocates a CLOS instance with `nSlots` unbound slots.

### <a name="val-ensurecurrent"></a>`ensureCurrent`

```sml
val ensureCurrent : ClVal.cl_clos_instance -> ClVal.class_wrapper
```

`ensureCurrent inst` runs any pending lazy obsolete-instance migration and returns `inst`'s current wrapper.

### <a name="val-ensurecurrentid"></a>`ensureCurrentId`

```sml
val ensureCurrentId : ClVal.cl_clos_instance -> int
```

`ensureCurrentId inst` ensures `inst` is current and returns its wrapper integer id.

### <a name="val-instanceslotarray"></a>`instanceSlotArray`

```sml
val instanceSlotArray : ClVal.cl_clos_instance -> ClVal.cl_val array
```

`instanceSlotArray inst` returns the mutable backing slot array of `inst`.

### <a name="val-instancewrapper"></a>`instanceWrapper`

```sml
val instanceWrapper : ClVal.cl_clos_instance -> ClVal.class_wrapper
```

`instanceWrapper inst` returns `inst`'s stored wrapper without triggering migration.

### <a name="val-setinstancewrapper"></a>`setInstanceWrapper`

```sml
val setInstanceWrapper : ClVal.cl_clos_instance * ClVal.class_wrapper -> unit
```

`setInstanceWrapper (inst, w)` updates `inst`'s wrapper directly during migration.

### <a name="val-instanceclassobj"></a>`instanceClassObj`

```sml
val instanceClassObj : ClVal.cl_clos_instance -> ClVal.cl_val
```

`instanceClassObj inst` ensures `inst` is current and returns its class metaobject.

### <a name="val-instanceslotcount"></a>`instanceSlotCount`

```sml
val instanceSlotCount : ClVal.cl_clos_instance -> int
```

`instanceSlotCount inst` returns the length of `inst`'s slot vector.

### <a name="val-setinstanceslots"></a>`setInstanceSlots`

```sml
val setInstanceSlots : ClVal.cl_clos_instance * ClVal.cl_val array -> unit
```

`setInstanceSlots (inst, slots)` replaces `inst`'s slot storage array.

### <a name="val-slotindexopt"></a>`slotIndexOpt`

```sml
val slotIndexOpt : ClVal.class_wrapper * ClSym.sym -> int option
```

`slotIndexOpt (w, slotSym)` returns `SOME idx` if `slotSym` is an instance slot in `w`.

### <a name="val-instanceslotat"></a>`instanceSlotAt`

```sml
val instanceSlotAt : ClVal.cl_clos_instance * int -> ClVal.cl_val
```

`instanceSlotAt (inst, idx)` reads raw slot index `idx` of `inst` (may return [`ClVal.Unbound`](../sig/CL_VAL.md#con-unbound)).

### <a name="val-instanceslotator"></a>`instanceSlotAtOr`

```sml
val instanceSlotAtOr : ClVal.cl_clos_instance * int * ClVal.cl_val -> ClVal.cl_val
```

`instanceSlotAtOr (inst, idx, fallback)` reads slot index `idx` of `inst`, returning `fallback` if [`ClVal.Unbound`](../sig/CL_VAL.md#con-unbound).

### <a name="val-resetslots"></a>`resetSlots`

```sml
val resetSlots : ClVal.cl_clos_instance * ClVal.class_wrapper * int * (int * ClVal.cl_val) list -> ClVal.cl_clos_instance
```

`resetSlots (inst, newW, nSlots, initPairs)` migrates `inst`'s wrapper to `newW` with a fresh `nSlots` unbound array populated by `initPairs`.

### <a name="val-setinstanceslotat"></a>`setInstanceSlotAt`

```sml
val setInstanceSlotAt : ClVal.cl_clos_instance * int * ClVal.cl_val -> ClVal.cl_val
```

`setInstanceSlotAt (inst, idx, v)` writes `v` to raw slot index `idx` of `inst` and returns `v`.

### <a name="val-instanceslotboundpat"></a>`instanceSlotBoundpAt`

```sml
val instanceSlotBoundpAt : ClVal.cl_clos_instance * int -> bool
```

`instanceSlotBoundpAt (inst, idx)` returns `true` iff raw slot index `idx` is not [`ClVal.Unbound`](../sig/CL_VAL.md#con-unbound).

### <a name="val-instanceslotmakunboundat"></a>`instanceSlotMakunboundAt`

```sml
val instanceSlotMakunboundAt : ClVal.cl_clos_instance * int -> unit
```

`instanceSlotMakunboundAt (inst, idx)` resets raw slot index `idx` of `inst` to [`ClVal.Unbound`](../sig/CL_VAL.md#con-unbound).

### <a name="val-slotexistsp"></a>`slotExistsP`

```sml
val slotExistsP : ClVal.cl_clos_instance * ClSym.sym -> bool
```

`slotExistsP (inst, slotSym)` returns `true` iff `slotSym` is an instance slot on `inst`'s current wrapper.

### <a name="val-slotvalue"></a>`slotValue`

```sml
val slotValue : ClVal.cl_clos_instance * ClSym.sym -> ClVal.cl_val
```

`slotValue (inst, slotSym)` reads slot `slotSym` of `inst`, signaling `UNBOUND-SLOT` if unbound.

### <a name="val-setslotvalue"></a>`setSlotValue`

```sml
val setSlotValue : ClVal.cl_clos_instance * ClSym.sym * ClVal.cl_val -> ClVal.cl_val
```

`setSlotValue (inst, slotSym, v)` updates slot `slotSym` of `inst` and returns `v`.

### <a name="val-slotboundp"></a>`slotBoundp`

```sml
val slotBoundp : ClVal.cl_clos_instance * ClSym.sym -> bool
```

`slotBoundp (inst, slotSym)` returns `true` iff `slotSym` exists and is not `Unbound`.

### <a name="val-slotmakunbound"></a>`slotMakunbound`

```sml
val slotMakunbound : ClVal.cl_clos_instance * ClSym.sym -> ClVal.cl_clos_instance
```

`slotMakunbound (inst, slotSym)` resets `slotSym` of `inst` to `Unbound` and returns `inst`.

### <a name="val-setfuncallableinstancefunction"></a>`setFuncallableInstanceFunction`

```sml
val setFuncallableInstanceFunction : ClVal.cl_clos_instance * ClVal.cl_fun -> unit
```

`setFuncallableInstanceFunction (inst, f)` installs `f` on `inst`.

### <a name="val-isfuncallableinstance"></a>`isFuncallableInstance`

```sml
val isFuncallableInstance : ClVal.cl_clos_instance -> bool
```

`isFuncallableInstance inst` returns `true` iff `inst` has an installed funcallable function.

### <a name="val-funcallablefnopt"></a>`funcallableFnOpt`

```sml
val funcallableFnOpt : ClVal.cl_clos_instance -> ClVal.cl_fun option
```

`funcallableFnOpt inst` returns the installed funcallable function of `inst`, if any.

## 4-entry polymorphic inline cache (\`PIC4\`)

### <a name="val-makepic4"></a>`makePic4`

```sml
val makePic4 : int * (ClVal.cl_val vector -> ClVal.cl_fun) -> pic4
```

`makePic4 (arity, resolve)` creates an empty 4-entry polymorphic dispatch cache.

### <a name="val-invalidatepic4"></a>`invalidatePic4`

```sml
val invalidatePic4 : pic4 -> unit
```

`invalidatePic4 pic` clears all cached wrapper entries in `pic`.

### <a name="val-dispatchpic41"></a>`dispatchPic41`

```sml
val dispatchPic41 : pic4 * ClVal.cl_val -> ClVal.cl_val
```

`dispatchPic41 (pic, a0)` dispatches a 1-argument generic function via `pic`.

### <a name="val-dispatchpic42"></a>`dispatchPic42`

```sml
val dispatchPic42 : pic4 * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val
```

`dispatchPic42 (pic, a0, a1)` dispatches a 2-argument generic function via `pic`.

### <a name="val-dispatchpic4n"></a>`dispatchPic4N`

```sml
val dispatchPic4N : pic4 * ClVal.cl_val vector -> ClVal.cl_val
```

`dispatchPic4N (pic, args)` dispatches an N-argument generic function via `pic`.

### <a name="val-makepic4id"></a>`makePic4Id`

```sml
val makePic4Id : int * (ClVal.cl_val vector -> ClVal.cl_fun) -> int
```

`makePic4Id (arity, resolve)` allocates a [`pic4`](#type-pic4) in the runtime handle table and returns its integer id.

### <a name="val-invalidatepic4id"></a>`invalidatePic4Id`

```sml
val invalidatePic4Id : int -> unit
```

`invalidatePic4Id id` clears the [`pic4`](#type-pic4) registered under `id`.

### <a name="val-dispatchpic4id"></a>`dispatchPic4Id`

```sml
val dispatchPic4Id : int * ClVal.cl_val vector -> ClVal.cl_val
```

`dispatchPic4Id (id, args)` dispatches `args` through the [`pic4`](#type-pic4) registered under `id`.

### <a name="val-dispatchpic4id1"></a>`dispatchPic4Id1`

```sml
val dispatchPic4Id1 : int * ClVal.cl_val -> ClVal.cl_val
```

`dispatchPic4Id1 (id, a0)` dispatches 1-argument call through [`pic4`](#type-pic4) registered under `id`.

### <a name="val-dispatchpic4id2"></a>`dispatchPic4Id2`

```sml
val dispatchPic4Id2 : int * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val
```

`dispatchPic4Id2 (id, a0, a1)` dispatches 2-argument call through [`pic4`](#type-pic4) registered under `id`.

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_clos\_rt\_sig.sml; do not edit.</sub>
