# structure TensorDtype

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **TensorDtype**

|  |  |
| --- | --- |
| Signature | [`TENSOR_DTYPE`](../sig/TENSOR_DTYPE.md) |
| Status | required |
| Members | 51 |
| Tests | not listed |
| Source | [lib/tensor/tensor\_dtype.sml](../../../../lib/tensor/tensor_dtype.sml) |

## Synopsis

```sml
structure TensorDtype : TENSOR_DTYPE
```

## Members

What each means is on [`TENSOR_DTYPE`](../sig/TENSOR_DTYPE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`complex128`](../sig/TENSOR_DTYPE.md#type-complex128) | `{im : real, re : real}` |
| type | [`complex64`](../sig/TENSOR_DTYPE.md#type-complex64) | `{im : Real32.real, re : Real32.real}` |
| type | [`custom_ops`](../sig/TENSOR_DTYPE.md#type-custom_ops) | `{exact : bool, field : 'a field_ops option, name : string, ord : 'a ord_ops option, ring : 'a ring_ops option, toString : 'a -> string, zero : 'a}` |
| type | [`dtype`](../sig/TENSOR_DTYPE.md#type-dtype) | *a type of its own* |
| datatype | [`dtype_id`](../sig/TENSOR_DTYPE.md#type-dtype_id) | `F64` &#124; `F32` &#124; `F16` &#124; `BF16` &#124; `C128` &#124; `C64` &#124; `I64` &#124; `I32` &#124; `I16` &#124; `I8` &#124; `U64` &#124; `U32` &#124; `U16` &#124; `U8` &#124; `Bool` &#124; `IntInf` &#124; `Rational` &#124; `Boxed` |
| type | [`field_ops`](../sig/TENSOR_DTYPE.md#type-field_ops) | `{abs : ('a -> real) option, div : 'a * 'a -> 'a, inv : 'a -> 'a, isZero : 'a -> bool, ring : 'a ring_ops}` |
| type | [`ord_ops`](../sig/TENSOR_DTYPE.md#type-ord_ops) | `{compare : 'a * 'a -> order, eq : 'a * 'a -> bool, toString : 'a -> string}` |
| type | [`ring_ops`](../sig/TENSOR_DTYPE.md#type-ring_ops) | `{add : 'a * 'a -> 'a, eq : 'a * 'a -> bool, mul : 'a * 'a -> 'a, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}` |
| val | [`bf16`](../sig/TENSOR_DTYPE.md#val-bf16) | `BFloat16.t dtype` |
| val | [`bool`](../sig/TENSOR_DTYPE.md#val-bool) | `bool dtype` |
| val | [`boxed`](../sig/TENSOR_DTYPE.md#val-boxed) | `'a custom_ops -> 'a dtype` |
| val | [`c128`](../sig/TENSOR_DTYPE.md#val-c128) | `complex128 dtype` |
| val | [`c64`](../sig/TENSOR_DTYPE.md#val-c64) | `complex64 dtype` |
| val | [`canSafeCast`](../sig/TENSOR_DTYPE.md#val-cansafecast) | `dtype_id * dtype_id -> bool` |
| val | [`exactField`](../sig/TENSOR_DTYPE.md#val-exactfield) | `string * 'a field_ops -> 'a dtype` |
| val | [`exactRing`](../sig/TENSOR_DTYPE.md#val-exactring) | `string * 'a ring_ops -> 'a dtype` |
| val | [`f16`](../sig/TENSOR_DTYPE.md#val-f16) | `Float16.t dtype` |
| val | [`f32`](../sig/TENSOR_DTYPE.md#val-f32) | `Real32.real dtype` |
| val | [`f64`](../sig/TENSOR_DTYPE.md#val-f64) | `real dtype` |
| val | [`field`](../sig/TENSOR_DTYPE.md#val-field) | `string * 'a field_ops -> 'a dtype` |
| val | [`fieldOps`](../sig/TENSOR_DTYPE.md#val-fieldops) | `'a dtype -> 'a field_ops option` |
| val | [`formatElem`](../sig/TENSOR_DTYPE.md#val-formatelem) | `'a dtype -> 'a -> string` |
| val | [`i16`](../sig/TENSOR_DTYPE.md#val-i16) | `Int16.int dtype` |
| val | [`i32`](../sig/TENSOR_DTYPE.md#val-i32) | `Int32.int dtype` |
| val | [`i64`](../sig/TENSOR_DTYPE.md#val-i64) | `Int64.int dtype` |
| val | [`i8`](../sig/TENSOR_DTYPE.md#val-i8) | `Int8.int dtype` |
| val | [`id`](../sig/TENSOR_DTYPE.md#val-id) | `'a dtype -> dtype_id` |
| val | [`idName`](../sig/TENSOR_DTYPE.md#val-idname) | `dtype_id -> string` |
| val | [`intInf`](../sig/TENSOR_DTYPE.md#val-intinf) | `IntInf.int dtype` |
| val | [`isBool`](../sig/TENSOR_DTYPE.md#val-isbool) | `dtype_id -> bool` |
| val | [`isComplex`](../sig/TENSOR_DTYPE.md#val-iscomplex) | `dtype_id -> bool` |
| val | [`isExact`](../sig/TENSOR_DTYPE.md#val-isexact) | `dtype_id -> bool` |
| val | [`isFloat`](../sig/TENSOR_DTYPE.md#val-isfloat) | `dtype_id -> bool` |
| val | [`isInt`](../sig/TENSOR_DTYPE.md#val-isint) | `dtype_id -> bool` |
| val | [`isSignedInt`](../sig/TENSOR_DTYPE.md#val-issignedint) | `dtype_id -> bool` |
| val | [`isUnboxed`](../sig/TENSOR_DTYPE.md#val-isunboxed) | `dtype_id -> bool` |
| val | [`isUnsignedInt`](../sig/TENSOR_DTYPE.md#val-isunsignedint) | `dtype_id -> bool` |
| val | [`itemSize`](../sig/TENSOR_DTYPE.md#val-itemsize) | `dtype_id -> int option` |
| val | [`name`](../sig/TENSOR_DTYPE.md#val-name) | `'a dtype -> string` |
| val | [`ordOps`](../sig/TENSOR_DTYPE.md#val-ordops) | `'a dtype -> 'a ord_ops option` |
| val | [`promoteId`](../sig/TENSOR_DTYPE.md#val-promoteid) | `dtype_id * dtype_id -> dtype_id option` |
| val | [`rational`](../sig/TENSOR_DTYPE.md#val-rational) | `Rational.t dtype` |
| val | [`ring`](../sig/TENSOR_DTYPE.md#val-ring) | `string * 'a ring_ops -> 'a dtype` |
| val | [`ringOps`](../sig/TENSOR_DTYPE.md#val-ringops) | `'a dtype -> 'a ring_ops option` |
| val | [`u16`](../sig/TENSOR_DTYPE.md#val-u16) | `Word16.word dtype` |
| val | [`u32`](../sig/TENSOR_DTYPE.md#val-u32) | `Word32.word dtype` |
| val | [`u64`](../sig/TENSOR_DTYPE.md#val-u64) | `Word64.word dtype` |
| val | [`u8`](../sig/TENSOR_DTYPE.md#val-u8) | `Word8.word dtype` |
| val | [`zeroOf`](../sig/TENSOR_DTYPE.md#val-zeroof) | `'a dtype -> 'a` |
| structure | [`BFloat16`](../str/TensorDtype.BFloat16.md) |  |
| structure | [`Float16`](../str/TensorDtype.Float16.md) |  |

---

<sub>Generated by runedoc from lib/tensor/tensor\_dtype.sml; do not edit.</sub>
