# signature CL_ARRAY

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_ARRAY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_array\_sig.sml](../../../../../lib/language/lisp/runtime/cl_array_sig.sml) |

## Synopsis

```sml
signature CL_ARRAY
structure ClArray :> CL_ARRAY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClArray`](../str/ClArray.md) | Specialized packed and general multi-dimensional Common Lisp arrays ([`CL_ARRAY`](CL_ARRAY.md)). | [lib/language/lisp/runtime/cl\_array.sml](../../../../../lib/language/lisp/runtime/cl_array.sml) |

Specialized packed and general multi-dimensional Common Lisp arrays: `BIT`
([`Word8Array`](../../../basis/str/Word8Array.md)), `(UNSIGNED-BYTE 8)` ([`Word8Array`](../../../basis/str/Word8Array.md)), `CHARACTER` (`int array`),
`DOUBLE-FLOAT` ([`RealArray`](../../../basis/str/RealArray.md)), and `T` (`cl_val array`), with fill-pointers,
adjustability, displacement, `adjust-array`, and all 16 `bit-*` boolean ops
(docs/plans/language/lisp.md, M7, M15).

## Contents

[Constructors](#constructors) &middot;
[Predicates and metadata](#predicates-and-metadata) &middot;
[Indexing, mutation, fill-pointer ops, and adjust-array](#indexing-mutation-fill-pointer-ops-and-adjust-array) &middot;
[Bit-array boolean operations (all 16 ops)](#bit-array-boolean-operations-all-16-ops)

## Interface

<pre>
signature CL_ARRAY =
sig
  datatype <a href="#type-bit_target">bit_target</a> =
      <a href="#con-bitfresh">BitFresh</a>
    | <a href="#con-bitinplace">BitInPlace</a>
    | <a href="#con-bitinto">BitInto</a> of ClVal.cl_array
  val <a href="#val-makearray">makeArray</a> : {
    <a href="#fld-makearray.dims">dims</a> : int list,
    <a href="#fld-makearray.elemtype">elemType</a> : ClVal.cl_array_elem_type,
    <a href="#fld-makearray.initialelement">initialElement</a> : ClVal.cl_val option,
    <a href="#fld-makearray.initialcontents">initialContents</a> : ClVal.cl_val option,
    <a href="#fld-makearray.fillptr">fillPtr</a> : int option,
    <a href="#fld-makearray.adjustable">adjustable</a> : bool,
    <a href="#fld-makearray.displacedto">displacedTo</a> : ClVal.cl_array option,
    <a href="#fld-makearray.displacedoffset">displacedOffset</a> : int
  } -&gt; ClVal.cl_array
  val <a href="#val-makestring">makeString</a> : int * int -&gt; ClVal.cl_array
  val <a href="#val-stringfromutf8">stringFromUtf8</a> : string -&gt; ClVal.cl_array
  val <a href="#val-stringtoutf8">stringToUtf8</a> : ClVal.cl_array -&gt; string
  val <a href="#val-makebitvector">makeBitVector</a> : bool list -&gt; ClVal.cl_array
  val <a href="#val-makevector">makeVector</a> : ClVal.cl_val list -&gt; ClVal.cl_array
  val <a href="#val-isvector">isVector</a> : ClVal.cl_array -&gt; bool
  val <a href="#val-issimplearray">isSimpleArray</a> : ClVal.cl_array -&gt; bool
  val <a href="#val-isstring">isString</a> : ClVal.cl_array -&gt; bool
  val <a href="#val-isbitvector">isBitVector</a> : ClVal.cl_array -&gt; bool
  val <a href="#val-elemtype">elemType</a> : ClVal.cl_array -&gt; ClVal.cl_array_elem_type
  val <a href="#val-rank">rank</a> : ClVal.cl_array -&gt; int
  val <a href="#val-dimensions">dimensions</a> : ClVal.cl_array -&gt; int list
  val <a href="#val-dimension">dimension</a> : ClVal.cl_array * int -&gt; int
  val <a href="#val-totalsize">totalSize</a> : ClVal.cl_array -&gt; int
  val <a href="#val-length">length</a> : ClVal.cl_array -&gt; int
  val <a href="#val-hasfillpointer">hasFillPointer</a> : ClVal.cl_array -&gt; bool
  val <a href="#val-fillpointer">fillPointer</a> : ClVal.cl_array -&gt; int
  val <a href="#val-setfillpointer">setFillPointer</a> : ClVal.cl_array * int -&gt; int
  val <a href="#val-adjustablep">adjustableP</a> : ClVal.cl_array -&gt; bool
  val <a href="#val-displacement">displacement</a> : ClVal.cl_array -&gt; ClVal.cl_array option * int
  val <a href="#val-rowmajorindex">rowMajorIndex</a> : ClVal.cl_array * int list -&gt; int
  val <a href="#val-rowmajoraref">rowMajorAref</a> : ClVal.cl_array * int -&gt; ClVal.cl_val
  val <a href="#val-rowmajoraset">rowMajorAset</a> : ClVal.cl_array * int * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-aref">aref</a> : ClVal.cl_array * int list -&gt; ClVal.cl_val
  val <a href="#val-aset">aset</a> : ClVal.cl_array * int list * ClVal.cl_val -&gt; ClVal.cl_val
  val <a href="#val-vectorpush">vectorPush</a> : ClVal.cl_val * ClVal.cl_array -&gt; int option
  val <a href="#val-vectorpushextend">vectorPushExtend</a> : ClVal.cl_val * ClVal.cl_array * int option -&gt; int
  val <a href="#val-vectorpop">vectorPop</a> : ClVal.cl_array -&gt; ClVal.cl_val
  val <a href="#val-adjustarray">adjustArray</a> : ClVal.cl_array * {
    <a href="#fld-adjustarray.dims">dims</a> : int list,
    <a href="#fld-adjustarray.initialelement">initialElement</a> : ClVal.cl_val option,
    <a href="#fld-adjustarray.initialcontents">initialContents</a> : ClVal.cl_val option,
    <a href="#fld-adjustarray.fillptr">fillPtr</a> : int option option,
    <a href="#fld-adjustarray.displacedto">displacedTo</a> : ClVal.cl_array option,
    <a href="#fld-adjustarray.displacedoffset">displacedOffset</a> : int
  } -&gt; ClVal.cl_array
  val <a href="#val-bitop">bitOp</a> : int * ClVal.cl_array * ClVal.cl_array * bit_target -&gt; ClVal.cl_array
  val <a href="#val-bitnot">bitNot</a> : ClVal.cl_array * bit_target -&gt; ClVal.cl_array
end
</pre>

### <a name="type-bit_target"></a>`bit_target`

```sml
datatype bit_target =
    BitFresh
  | BitInPlace
  | BitInto of ClVal.cl_array
```

Target selector for destructive or allocating `bit-*` operations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bitfresh"></a>`BitFresh` |  | allocate a fresh result bit array |
| <a name="con-bitinplace"></a>`BitInPlace` |  | write result into the first input array |
| <a name="con-bitinto"></a>`BitInto` | `ClVal.cl_array` | write result into the specified array |

## Constructors

### <a name="val-makearray"></a>`makeArray`

```sml
val makeArray : {
  dims : int list,
  elemType : ClVal.cl_array_elem_type,
  initialElement : ClVal.cl_val option,
  initialContents : ClVal.cl_val option,
  fillPtr : int option,
  adjustable : bool,
  displacedTo : ClVal.cl_array option,
  displacedOffset : int
} -> ClVal.cl_array
```

`makeArray spec` constructs a rank \>= 0 specialized or general array.

**Raises** [`ClControl.ClCondition`](../sig/CL_CONTROL.md#exn-clcondition) on invalid dimensions, fill-pointer, or
displacement bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makearray.dims"></a>`dims` | `int list` |  |
| <a name="fld-makearray.elemtype"></a>`elemType` | `ClVal.cl_array_elem_type` |  |
| <a name="fld-makearray.initialelement"></a>`initialElement` | `ClVal.cl_val option` |  |
| <a name="fld-makearray.initialcontents"></a>`initialContents` | `ClVal.cl_val option` |  |
| <a name="fld-makearray.fillptr"></a>`fillPtr` | `int option` |  |
| <a name="fld-makearray.adjustable"></a>`adjustable` | `bool` |  |
| <a name="fld-makearray.displacedto"></a>`displacedTo` | `ClVal.cl_array option` |  |
| <a name="fld-makearray.displacedoffset"></a>`displacedOffset` | `int` |  |

### <a name="val-makestring"></a>`makeString`

```sml
val makeString : int * int -> ClVal.cl_array
```

`makeString (len, fillCp)` constructs a mutable `CHARACTER` vector of length `len`.

### <a name="val-stringfromutf8"></a>`stringFromUtf8`

```sml
val stringFromUtf8 : string -> ClVal.cl_array
```

`stringFromUtf8 s` creates a mutable `CHARACTER` vector from UTF-8 string `s`.

### <a name="val-stringtoutf8"></a>`stringToUtf8`

```sml
val stringToUtf8 : ClVal.cl_array -> string
```

`stringToUtf8 a` encodes active characters of `a` into a UTF-8 string.

### <a name="val-makebitvector"></a>`makeBitVector`

```sml
val makeBitVector : bool list -> ClVal.cl_array
```

`makeBitVector bits` creates a packed `BIT` vector from `bits`.

### <a name="val-makevector"></a>`makeVector`

```sml
val makeVector : ClVal.cl_val list -> ClVal.cl_array
```

`makeVector elems` creates a general `T` simple vector from `elems`.

## Predicates and metadata

### <a name="val-isvector"></a>`isVector`

```sml
val isVector : ClVal.cl_array -> bool
```

`isVector a` returns `true` iff `a` has rank `1`.

### <a name="val-issimplearray"></a>`isSimpleArray`

```sml
val isSimpleArray : ClVal.cl_array -> bool
```

`isSimpleArray a` returns `true` iff `a` has no fill-pointer, is not adjustable, and is not displaced.

### <a name="val-isstring"></a>`isString`

```sml
val isString : ClVal.cl_array -> bool
```

`isString a` returns `true` iff `a` is a rank-1 `CHARACTER` array.

### <a name="val-isbitvector"></a>`isBitVector`

```sml
val isBitVector : ClVal.cl_array -> bool
```

`isBitVector a` returns `true` iff `a` is a rank-1 `BIT` array.

### <a name="val-elemtype"></a>`elemType`

```sml
val elemType : ClVal.cl_array -> ClVal.cl_array_elem_type
```

`elemType a` returns the specialized `cl_array_elem_type` of `a`.

### <a name="val-rank"></a>`rank`

```sml
val rank : ClVal.cl_array -> int
```

`rank a` returns the number of dimensions of `a`.

### <a name="val-dimensions"></a>`dimensions`

```sml
val dimensions : ClVal.cl_array -> int list
```

`dimensions a` returns the dimension list of `a`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : ClVal.cl_array * int -> int
```

`dimension (a, axis)` returns the size of `axis` of `a`.

**Raises** [`ClControl.ClCondition`](../sig/CL_CONTROL.md#exn-clcondition) if `axis` is out of range.

### <a name="val-totalsize"></a>`totalSize`

```sml
val totalSize : ClVal.cl_array -> int
```

`totalSize a` returns the total number of elements of `a`.

### <a name="val-length"></a>`length`

```sml
val length : ClVal.cl_array -> int
```

`length a` returns the active length of vector `a` (respecting `fill-pointer`).

### <a name="val-hasfillpointer"></a>`hasFillPointer`

```sml
val hasFillPointer : ClVal.cl_array -> bool
```

`hasFillPointer a` returns `true` iff `a` has a fill-pointer.

### <a name="val-fillpointer"></a>`fillPointer`

```sml
val fillPointer : ClVal.cl_array -> int
```

`fillPointer a` returns the current fill-pointer of `a`.

**Raises** [`ClControl.ClCondition`](../sig/CL_CONTROL.md#exn-clcondition) if `a` has no fill-pointer.

### <a name="val-setfillpointer"></a>`setFillPointer`

```sml
val setFillPointer : ClVal.cl_array * int -> int
```

`setFillPointer (a, fp)` sets the fill-pointer of `a` to `fp`.

**Raises** [`ClControl.ClCondition`](../sig/CL_CONTROL.md#exn-clcondition) if `a` has no fill-pointer or `fp` is out of bounds.

### <a name="val-adjustablep"></a>`adjustableP`

```sml
val adjustableP : ClVal.cl_array -> bool
```

`adjustableP a` returns `true` iff `a` is adjustable.

### <a name="val-displacement"></a>`displacement`

```sml
val displacement : ClVal.cl_array -> ClVal.cl_array option * int
```

`displacement a` returns `(displacedTo, displacedOffset)` of `a`.

## Indexing, mutation, fill-pointer ops, and adjust-array

### <a name="val-rowmajorindex"></a>`rowMajorIndex`

```sml
val rowMajorIndex : ClVal.cl_array * int list -> int
```

`rowMajorIndex (a, subscripts)` computes the row-major linear index for `subscripts`.

**Raises** [`ClControl.ClCondition`](../sig/CL_CONTROL.md#exn-clcondition) on rank mismatch or out-of-bounds subscript.

### <a name="val-rowmajoraref"></a>`rowMajorAref`

```sml
val rowMajorAref : ClVal.cl_array * int -> ClVal.cl_val
```

`rowMajorAref (a, idx)` reads element at linear row-major index `idx` (following displacement).

### <a name="val-rowmajoraset"></a>`rowMajorAset`

```sml
val rowMajorAset : ClVal.cl_array * int * ClVal.cl_val -> ClVal.cl_val
```

`rowMajorAset (a, idx, v)` writes `v` at linear row-major index `idx` (following displacement).

### <a name="val-aref"></a>`aref`

```sml
val aref : ClVal.cl_array * int list -> ClVal.cl_val
```

`aref (a, subscripts)` reads the element at `subscripts`.

### <a name="val-aset"></a>`aset`

```sml
val aset : ClVal.cl_array * int list * ClVal.cl_val -> ClVal.cl_val
```

`aset (a, subscripts, v)` writes `v` at `subscripts` and returns `v`.

### <a name="val-vectorpush"></a>`vectorPush`

```sml
val vectorPush : ClVal.cl_val * ClVal.cl_array -> int option
```

`vectorPush (v, a)` appends `v` at the fill-pointer if room remains, returning old pointer or `NONE`.

### <a name="val-vectorpushextend"></a>`vectorPushExtend`

```sml
val vectorPushExtend : ClVal.cl_val * ClVal.cl_array * int option -> int
```

`vectorPushExtend (v, a, extOpt)` appends `v` at the fill-pointer, growing `a` if full.

### <a name="val-vectorpop"></a>`vectorPop`

```sml
val vectorPop : ClVal.cl_array -> ClVal.cl_val
```

`vectorPop a` decrements the fill-pointer and returns the popped element.

### <a name="val-adjustarray"></a>`adjustArray`

```sml
val adjustArray : ClVal.cl_array * {
  dims : int list,
  initialElement : ClVal.cl_val option,
  initialContents : ClVal.cl_val option,
  fillPtr : int option option,
  displacedTo : ClVal.cl_array option,
  displacedOffset : int
} -> ClVal.cl_array
```

`adjustArray (a, spec)` resizes or re-displaces `a`, returning the adjusted array.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adjustarray.dims"></a>`dims` | `int list` |  |
| <a name="fld-adjustarray.initialelement"></a>`initialElement` | `ClVal.cl_val option` |  |
| <a name="fld-adjustarray.initialcontents"></a>`initialContents` | `ClVal.cl_val option` |  |
| <a name="fld-adjustarray.fillptr"></a>`fillPtr` | `int option option` |  |
| <a name="fld-adjustarray.displacedto"></a>`displacedTo` | `ClVal.cl_array option` |  |
| <a name="fld-adjustarray.displacedoffset"></a>`displacedOffset` | `int` |  |

## Bit-array boolean operations (all 16 ops)

### <a name="val-bitop"></a>`bitOp`

```sml
val bitOp : int * ClVal.cl_array * ClVal.cl_array * bit_target -> ClVal.cl_array
```

`bitOp (opCode, a1, a2, target)` applies 2-input boolean op `0..15` elementwise to bit arrays.

### <a name="val-bitnot"></a>`bitNot`

```sml
val bitNot : ClVal.cl_array * bit_target -> ClVal.cl_array
```

`bitNot (a, target)` complements every bit of bit array `a`.

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_array\_sig.sml; do not edit.</sub>
