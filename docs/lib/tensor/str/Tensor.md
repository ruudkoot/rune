# structure Tensor

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Tensor**

|  |  |
| --- | --- |
| Signature | [`TENSOR`](../sig/TENSOR.md) |
| Status | required |
| Members | 235 |
| Tests | not listed |
| Source | [lib/tensor/tensor.sml](../../../../lib/tensor/tensor.sml) |

## Synopsis

```sml
structure Tensor : TENSOR
```

Immutable N-dimensional strided unboxed/boxed tensors (`'a t`), explicit
mutable tensor buffers (`'a Mut.t`), NumPy Array API indexing/broadcasting,
elementwise ufuncs, pairwise-compensated reductions, sorting, random
initializers, and shared numerical/ML helpers.

## Members

What each means is on [`TENSOR`](../sig/TENSOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bf16`](../sig/TENSOR.md#type-bf16) | `TensorDtype.BFloat16.t t` |
| type | [`c128`](../sig/TENSOR.md#type-c128) | `{im : real, re : real} t` |
| type | [`c64`](../sig/TENSOR.md#type-c64) | `{im : Real32.real, re : Real32.real} t` |
| datatype | [`dist_metric`](../sig/TENSOR.md#type-dist_metric) | `DistEuclidean` &#124; `DistSqEuclidean` &#124; `DistManhattan` &#124; `DistChebyshev` &#124; `DistCosine` &#124; `DistMinkowski` |
| type | [`f16`](../sig/TENSOR.md#type-f16) | `TensorDtype.Float16.t t` |
| type | [`f32`](../sig/TENSOR.md#type-f32) | `Real32.real t` |
| type | [`f64`](../sig/TENSOR.md#type-f64) | `real t` |
| type | [`i32`](../sig/TENSOR.md#type-i32) | `Int32.int t` |
| type | [`i64`](../sig/TENSOR.md#type-i64) | `Int64.int t` |
| type | [`mask`](../sig/TENSOR.md#type-mask) | `bool t` |
| datatype | [`norm_kind`](../sig/TENSOR.md#type-norm_kind) | `NormL1` &#124; `NormL2` &#124; `NormInf` &#124; `NormNegInf` &#124; `NormFrobenius` &#124; `NormLp` |
| datatype | [`order`](../sig/TENSOR.md#type-order) | `COrder` &#124; `FOrder` |
| type | [`q_t`](../sig/TENSOR.md#type-q_t) | `Rational.t t` |
| type | [`reduce_opts`](../sig/TENSOR.md#type-reduce_opts) | `{axes : int list option, keepdims : bool}` |
| datatype | [`search_side`](../sig/TENSOR.md#type-search_side) | `SearchLeft` &#124; `SearchRight` |
| datatype | [`slice_item`](../sig/TENSOR.md#type-slice_item) | `All` &#124; `Idx` &#124; `Range` &#124; `NewAxis` &#124; `Ellipsis` |
| type | [`t`](../sig/TENSOR.md#type-t) | *a type of its own* |
| type | [`tensor`](../sig/TENSOR.md#type-tensor) | `'a t` |
| type | [`u8`](../sig/TENSOR.md#type-u8) | `Word8.word t` |
| type | [`z_t`](../sig/TENSOR.md#type-z_t) | `IntInf.int t` |
| val | [`abs`](../sig/TENSOR.md#val-abs) | `'a t -> 'a t` |
| val | [`absC128`](../sig/TENSOR.md#val-absc128) | `c128 -> f64` |
| val | [`absC64`](../sig/TENSOR.md#val-absc64) | `c64 -> f32` |
| val | [`acos`](../sig/TENSOR.md#val-acos) | `'a t -> 'a t` |
| val | [`acosh`](../sig/TENSOR.md#val-acosh) | `'a t -> 'a t` |
| val | [`add`](../sig/TENSOR.md#val-add) | `'a t * 'a t -> 'a t` |
| val | [`all`](../sig/TENSOR.md#val-all) | `reduce_opts -> mask -> mask` |
| val | [`allClose`](../sig/TENSOR.md#val-allclose) | `{atol : real, equalNan : bool, rtol : real} -> 'a t * 'a t -> bool` |
| val | [`angleC128`](../sig/TENSOR.md#val-anglec128) | `c128 -> f64` |
| val | [`angleC64`](../sig/TENSOR.md#val-anglec64) | `c64 -> f32` |
| val | [`any`](../sig/TENSOR.md#val-any) | `reduce_opts -> mask -> mask` |
| val | [`arange`](../sig/TENSOR.md#val-arange) | `{start : real, step : real, stop : real} -> f64` |
| val | [`arangeInt`](../sig/TENSOR.md#val-arangeint) | `{start : int, step : int, stop : int} -> i64` |
| val | [`argmax`](../sig/TENSOR.md#val-argmax) | `{axis : int option, keepdims : bool} -> 'a t -> i64` |
| val | [`argmin`](../sig/TENSOR.md#val-argmin) | `{axis : int option, keepdims : bool} -> 'a t -> i64` |
| val | [`argsort`](../sig/TENSOR.md#val-argsort) | `{axis : int, descending : bool} -> 'a t -> i64` |
| val | [`argwhere`](../sig/TENSOR.md#val-argwhere) | `'a t -> i64` |
| val | [`asOrder`](../sig/TENSOR.md#val-asorder) | `Tensor.order -> 'a t -> 'a t` |
| val | [`asStrided`](../sig/TENSOR.md#val-asstrided) | `{offset : int, shape : int list, strides : int list} -> 'a t -> 'a t` |
| val | [`asin`](../sig/TENSOR.md#val-asin) | `'a t -> 'a t` |
| val | [`asinh`](../sig/TENSOR.md#val-asinh) | `'a t -> 'a t` |
| val | [`atan`](../sig/TENSOR.md#val-atan) | `'a t -> 'a t` |
| val | [`atan2`](../sig/TENSOR.md#val-atan2) | `f64 * f64 -> f64` |
| val | [`atanh`](../sig/TENSOR.md#val-atanh) | `'a t -> 'a t` |
| val | [`bincount`](../sig/TENSOR.md#val-bincount) | `{minlength : int} -> i64 -> i64` |
| val | [`bitAnd`](../sig/TENSOR.md#val-bitand) | `'a t * 'a t -> 'a t` |
| val | [`bitNot`](../sig/TENSOR.md#val-bitnot) | `'a t -> 'a t` |
| val | [`bitOr`](../sig/TENSOR.md#val-bitor) | `'a t * 'a t -> 'a t` |
| val | [`bitXor`](../sig/TENSOR.md#val-bitxor) | `'a t * 'a t -> 'a t` |
| val | [`booleanMask`](../sig/TENSOR.md#val-booleanmask) | `'a t * mask -> 'a t` |
| val | [`broadcastArrays`](../sig/TENSOR.md#val-broadcastarrays) | `'a t list -> 'a t list` |
| val | [`broadcastShapes`](../sig/TENSOR.md#val-broadcastshapes) | `int list * int list -> int list` |
| val | [`broadcastTo`](../sig/TENSOR.md#val-broadcastto) | `'a t * int list -> 'a t` |
| val | [`cast`](../sig/TENSOR.md#val-cast) | `'a TensorDtype.dtype -> 'b t -> 'a t` |
| val | [`cbrt`](../sig/TENSOR.md#val-cbrt) | `'a t -> 'a t` |
| val | [`cdist`](../sig/TENSOR.md#val-cdist) | `dist_metric -> f64 * f64 -> f64` |
| val | [`ceil`](../sig/TENSOR.md#val-ceil) | `'a t -> 'a t` |
| val | [`chunk`](../sig/TENSOR.md#val-chunk) | `{axis : int, chunks : int} -> 'a t -> 'a t list` |
| val | [`clip`](../sig/TENSOR.md#val-clip) | `{max : 'a option, min : 'a option} -> 'a t -> 'a t` |
| val | [`col2im`](../sig/TENSOR.md#val-col2im) | `{dilation : int * int, kernel : int * int, outputSize : int * int, padding : int * int, stride : int * int} -> 'a t -> 'a t` |
| val | [`col2im1d`](../sig/TENSOR.md#val-col2im1d) | `{dilation : int, kernel : int, outputLen : int, padding : int, stride : int} -> 'a t -> 'a t` |
| val | [`col2im3d`](../sig/TENSOR.md#val-col2im3d) | `{dilation : int * int * int, kernel : int * int * int, outputSize : int * int * int, padding : int * int * int, stride : int * int * int} -> 'a t -> 'a t` |
| val | [`concat`](../sig/TENSOR.md#val-concat) | `{axis : int} -> 'a t list -> 'a t` |
| val | [`conj`](../sig/TENSOR.md#val-conj) | `'a t -> 'a t` |
| val | [`contiguous`](../sig/TENSOR.md#val-contiguous) | `'a t -> 'a t` |
| val | [`copy`](../sig/TENSOR.md#val-copy) | `'a t -> 'a t` |
| val | [`cos`](../sig/TENSOR.md#val-cos) | `'a t -> 'a t` |
| val | [`cosh`](../sig/TENSOR.md#val-cosh) | `'a t -> 'a t` |
| val | [`cumprod`](../sig/TENSOR.md#val-cumprod) | `{axis : int} -> 'a t -> 'a t` |
| val | [`cumsum`](../sig/TENSOR.md#val-cumsum) | `{axis : int} -> 'a t -> 'a t` |
| val | [`diag`](../sig/TENSOR.md#val-diag) | `'a t * int -> 'a t` |
| val | [`diagonal`](../sig/TENSOR.md#val-diagonal) | `{axis1 : int, axis2 : int, offset : int} -> 'a t -> 'a t` |
| val | [`diff`](../sig/TENSOR.md#val-diff) | `{axis : int, n : int} -> 'a t -> 'a t` |
| val | [`dim`](../sig/TENSOR.md#val-dim) | `'a t * int -> int` |
| val | [`div`](../sig/TENSOR.md#val-div) | `'a t * 'a t -> 'a t` |
| val | [`dtype`](../sig/TENSOR.md#val-dtype) | `'a t -> 'a TensorDtype.dtype` |
| val | [`dtypeId`](../sig/TENSOR.md#val-dtypeid) | `'a t -> TensorDtype.dtype_id` |
| val | [`eq`](../sig/TENSOR.md#val-eq) | `'a t * 'a t -> mask` |
| val | [`exp`](../sig/TENSOR.md#val-exp) | `'a t -> 'a t` |
| val | [`exp2`](../sig/TENSOR.md#val-exp2) | `'a t -> 'a t` |
| val | [`expm1`](../sig/TENSOR.md#val-expm1) | `'a t -> 'a t` |
| val | [`eye`](../sig/TENSOR.md#val-eye) | `'a TensorDtype.dtype -> {cols : int, k : int, rows : int} -> 'a t` |
| val | [`flatten`](../sig/TENSOR.md#val-flatten) | `'a t -> 'a t` |
| val | [`flip`](../sig/TENSOR.md#val-flip) | `'a t * int list -> 'a t` |
| val | [`floor`](../sig/TENSOR.md#val-floor) | `'a t -> 'a t` |
| val | [`floorDiv`](../sig/TENSOR.md#val-floordiv) | `'a t * 'a t -> 'a t` |
| val | [`fma`](../sig/TENSOR.md#val-fma) | `'a t * 'a t * 'a t -> 'a t` |
| val | [`fromBytes`](../sig/TENSOR.md#val-frombytes) | `'a TensorDtype.dtype -> {bytes : Word8Vector.vector, order : Tensor.order, shape : int list} -> 'a t` |
| val | [`fromComplex128RealVector`](../sig/TENSOR.md#val-fromcomplex128realvector) | `int list * RealVector.vector -> c128` |
| val | [`fromList`](../sig/TENSOR.md#val-fromlist) | `'a TensorDtype.dtype -> int list * 'a list -> 'a t` |
| val | [`fromRealVector`](../sig/TENSOR.md#val-fromrealvector) | `int list * RealVector.vector -> f64` |
| val | [`fromVector`](../sig/TENSOR.md#val-fromvector) | `'a TensorDtype.dtype -> int list * 'a vector -> 'a t` |
| val | [`full`](../sig/TENSOR.md#val-full) | `'a TensorDtype.dtype -> int list * 'a -> 'a t` |
| val | [`fullLike`](../sig/TENSOR.md#val-fulllike) | `'a t * 'a -> 'a t` |
| val | [`gather`](../sig/TENSOR.md#val-gather) | `{axis : int} -> 'a t * i64 -> 'a t` |
| val | [`ge`](../sig/TENSOR.md#val-ge) | `'a t * 'a t -> mask` |
| val | [`get`](../sig/TENSOR.md#val-get) | `'a t * int list -> 'a` |
| val | [`gt`](../sig/TENSOR.md#val-gt) | `'a t * 'a t -> mask` |
| val | [`hstack`](../sig/TENSOR.md#val-hstack) | `'a t list -> 'a t` |
| val | [`identity`](../sig/TENSOR.md#val-identity) | `'a TensorDtype.dtype -> int -> 'a t` |
| val | [`im2col`](../sig/TENSOR.md#val-im2col) | `{dilation : int * int, kernel : int * int, padding : int * int, stride : int * int} -> 'a t -> 'a t` |
| val | [`im2col1d`](../sig/TENSOR.md#val-im2col1d) | `{dilation : int, kernel : int, padding : int, stride : int} -> 'a t -> 'a t` |
| val | [`im2col3d`](../sig/TENSOR.md#val-im2col3d) | `{dilation : int * int * int, kernel : int * int * int, padding : int * int * int, stride : int * int * int} -> 'a t -> 'a t` |
| val | [`imagPartC128`](../sig/TENSOR.md#val-imagpartc128) | `c128 -> f64` |
| val | [`imagPartC64`](../sig/TENSOR.md#val-imagpartc64) | `c64 -> f32` |
| val | [`indexSelect`](../sig/TENSOR.md#val-indexselect) | `{axis : int} -> 'a t * int vector -> 'a t` |
| val | [`isCContiguous`](../sig/TENSOR.md#val-isccontiguous) | `'a t -> bool` |
| val | [`isClose`](../sig/TENSOR.md#val-isclose) | `{atol : real, equalNan : bool, rtol : real} -> 'a t * 'a t -> mask` |
| val | [`isContiguous`](../sig/TENSOR.md#val-iscontiguous) | `'a t -> bool` |
| val | [`isEmpty`](../sig/TENSOR.md#val-isempty) | `'a t -> bool` |
| val | [`isFContiguous`](../sig/TENSOR.md#val-isfcontiguous) | `'a t -> bool` |
| val | [`isFinite`](../sig/TENSOR.md#val-isfinite) | `'a t -> mask` |
| val | [`isInf`](../sig/TENSOR.md#val-isinf) | `'a t -> mask` |
| val | [`isNan`](../sig/TENSOR.md#val-isnan) | `'a t -> mask` |
| val | [`isScalar`](../sig/TENSOR.md#val-isscalar) | `'a t -> bool` |
| val | [`item`](../sig/TENSOR.md#val-item) | `'a t -> 'a` |
| val | [`kaimingNormal`](../sig/TENSOR.md#val-kaimingnormal) | `{fanIn : int, negativeSlope : real} -> int list -> Random.gen -> f64 * Random.gen` |
| val | [`kaimingUniform`](../sig/TENSOR.md#val-kaiminguniform) | `{fanIn : int, negativeSlope : real} -> int list -> Random.gen -> f64 * Random.gen` |
| val | [`le`](../sig/TENSOR.md#val-le) | `'a t * 'a t -> mask` |
| val | [`linspace`](../sig/TENSOR.md#val-linspace) | `{endpoint : bool, num : int, start : real, stop : real} -> f64` |
| val | [`ln`](../sig/TENSOR.md#val-ln) | `'a t -> 'a t` |
| val | [`log10`](../sig/TENSOR.md#val-log10) | `'a t -> 'a t` |
| val | [`log1p`](../sig/TENSOR.md#val-log1p) | `'a t -> 'a t` |
| val | [`log2`](../sig/TENSOR.md#val-log2) | `'a t -> 'a t` |
| val | [`logSoftmax`](../sig/TENSOR.md#val-logsoftmax) | `{axis : int} -> 'a t -> 'a t` |
| val | [`logicalAnd`](../sig/TENSOR.md#val-logicaland) | `mask * mask -> mask` |
| val | [`logicalNot`](../sig/TENSOR.md#val-logicalnot) | `mask -> mask` |
| val | [`logicalOr`](../sig/TENSOR.md#val-logicalor) | `mask * mask -> mask` |
| val | [`logicalXor`](../sig/TENSOR.md#val-logicalxor) | `mask * mask -> mask` |
| val | [`logspace`](../sig/TENSOR.md#val-logspace) | `{base : real, endpoint : bool, num : int, start : real, stop : real} -> f64` |
| val | [`logsumexp`](../sig/TENSOR.md#val-logsumexp) | `reduce_opts -> 'a t -> 'a t` |
| val | [`lt`](../sig/TENSOR.md#val-lt) | `'a t * 'a t -> mask` |
| val | [`makeComplex128`](../sig/TENSOR.md#val-makecomplex128) | `f64 * f64 -> c128` |
| val | [`makeComplex64`](../sig/TENSOR.md#val-makecomplex64) | `f32 * f32 -> c64` |
| val | [`map`](../sig/TENSOR.md#val-map) | `'a TensorDtype.dtype -> ('b -> 'a) -> 'b t -> 'a t` |
| val | [`map2`](../sig/TENSOR.md#val-map2) | `'a TensorDtype.dtype -> ('b * 'c -> 'a) -> 'b t * 'c t -> 'a t` |
| val | [`max`](../sig/TENSOR.md#val-max) | `reduce_opts -> 'a t -> 'a t` |
| val | [`maximum`](../sig/TENSOR.md#val-maximum) | `'a t * 'a t -> 'a t` |
| val | [`mean`](../sig/TENSOR.md#val-mean) | `reduce_opts -> 'a t -> 'a t` |
| val | [`meshgrid`](../sig/TENSOR.md#val-meshgrid) | `{indexing : Tensor.order} -> 'a t list -> 'a t list` |
| val | [`min`](../sig/TENSOR.md#val-min) | `reduce_opts -> 'a t -> 'a t` |
| val | [`minimum`](../sig/TENSOR.md#val-minimum) | `'a t * 'a t -> 'a t` |
| val | [`moveAxis`](../sig/TENSOR.md#val-moveaxis) | `'a t * int * int -> 'a t` |
| val | [`mul`](../sig/TENSOR.md#val-mul) | `'a t * 'a t -> 'a t` |
| val | [`nanMax`](../sig/TENSOR.md#val-nanmax) | `reduce_opts -> 'a t -> 'a t` |
| val | [`nanMean`](../sig/TENSOR.md#val-nanmean) | `reduce_opts -> 'a t -> 'a t` |
| val | [`nanMin`](../sig/TENSOR.md#val-nanmin) | `reduce_opts -> 'a t -> 'a t` |
| val | [`nanStd`](../sig/TENSOR.md#val-nanstd) | `{axes : int list option, ddof : int, keepdims : bool} -> 'a t -> 'a t` |
| val | [`nanSum`](../sig/TENSOR.md#val-nansum) | `reduce_opts -> 'a t -> 'a t` |
| val | [`nanVar`](../sig/TENSOR.md#val-nanvar) | `{axes : int list option, ddof : int, keepdims : bool} -> 'a t -> 'a t` |
| val | [`ne`](../sig/TENSOR.md#val-ne) | `'a t * 'a t -> mask` |
| val | [`neg`](../sig/TENSOR.md#val-neg) | `'a t -> 'a t` |
| val | [`nonzero`](../sig/TENSOR.md#val-nonzero) | `'a t -> i64 list` |
| val | [`norm`](../sig/TENSOR.md#val-norm) | `{axes : int list option, keepdims : bool, kind : norm_kind} -> 'a t -> f64` |
| val | [`offset`](../sig/TENSOR.md#val-offset) | `'a t -> int` |
| val | [`ones`](../sig/TENSOR.md#val-ones) | `'a TensorDtype.dtype -> int list -> 'a t` |
| val | [`onesLike`](../sig/TENSOR.md#val-oneslike) | `'a t -> 'a t` |
| val | [`padConstant`](../sig/TENSOR.md#val-padconstant) | `{value : 'a, widths : (int * int) list} -> 'a t -> 'a t` |
| val | [`padEdge`](../sig/TENSOR.md#val-padedge) | `{widths : (int * int) list} -> 'a t -> 'a t` |
| val | [`padReflect`](../sig/TENSOR.md#val-padreflect) | `{widths : (int * int) list} -> 'a t -> 'a t` |
| val | [`padSymmetric`](../sig/TENSOR.md#val-padsymmetric) | `{widths : (int * int) list} -> 'a t -> 'a t` |
| val | [`padWrap`](../sig/TENSOR.md#val-padwrap) | `{widths : (int * int) list} -> 'a t -> 'a t` |
| val | [`partition`](../sig/TENSOR.md#val-partition) | `{axis : int, kth : int} -> 'a t -> 'a t` |
| val | [`pdist`](../sig/TENSOR.md#val-pdist) | `dist_metric -> f64 -> f64` |
| val | [`permute`](../sig/TENSOR.md#val-permute) | `'a t * int list -> 'a t` |
| val | [`pow`](../sig/TENSOR.md#val-pow) | `'a t * 'a t -> 'a t` |
| val | [`prod`](../sig/TENSOR.md#val-prod) | `reduce_opts -> 'a t -> 'a t` |
| val | [`quantile`](../sig/TENSOR.md#val-quantile) | `{axis : int option, keepdims : bool, q : real} -> 'a t -> f64` |
| val | [`randChoice`](../sig/TENSOR.md#val-randchoice) | `{k : int, n : int, replace : bool, weights : f64 option} -> Random.gen -> i64 * Random.gen` |
| val | [`randInt`](../sig/TENSOR.md#val-randint) | `{high : int, low : int} -> int list -> Random.gen -> i64 * Random.gen` |
| val | [`randNormal`](../sig/TENSOR.md#val-randnormal) | `{mean : real, std : real} -> int list -> Random.gen -> f64 * Random.gen` |
| val | [`randPerm`](../sig/TENSOR.md#val-randperm) | `int -> Random.gen -> i64 * Random.gen` |
| val | [`randUniform`](../sig/TENSOR.md#val-randuniform) | `{high : real, low : real} -> int list -> Random.gen -> f64 * Random.gen` |
| val | [`rank`](../sig/TENSOR.md#val-rank) | `'a t -> int` |
| val | [`ravel`](../sig/TENSOR.md#val-ravel) | `'a t -> 'a t` |
| val | [`realPartC128`](../sig/TENSOR.md#val-realpartc128) | `c128 -> f64` |
| val | [`realPartC64`](../sig/TENSOR.md#val-realpartc64) | `c64 -> f32` |
| val | [`rem`](../sig/TENSOR.md#val-rem) | `'a t * 'a t -> 'a t` |
| val | [`repeat`](../sig/TENSOR.md#val-repeat) | `{axis : int option, repeats : int} -> 'a t -> 'a t` |
| val | [`reshape`](../sig/TENSOR.md#val-reshape) | `'a t * int list -> 'a t` |
| val | [`roll`](../sig/TENSOR.md#val-roll) | `{axes : int list, shifts : int list} -> 'a t -> 'a t` |
| val | [`round`](../sig/TENSOR.md#val-round) | `'a t -> 'a t` |
| val | [`scalar`](../sig/TENSOR.md#val-scalar) | `'a TensorDtype.dtype -> 'a -> 'a t` |
| val | [`scatter`](../sig/TENSOR.md#val-scatter) | `{axis : int} -> {dst : 'a t, index : i64, src : 'a t} -> 'a t` |
| val | [`scatterAdd`](../sig/TENSOR.md#val-scatteradd) | `{axis : int} -> {dst : 'a t, index : i64, src : 'a t} -> 'a t` |
| val | [`searchsorted`](../sig/TENSOR.md#val-searchsorted) | `{side : search_side} -> 'a t * 'a t -> i64` |
| val | [`shape`](../sig/TENSOR.md#val-shape) | `'a t -> int list` |
| val | [`shapeVec`](../sig/TENSOR.md#val-shapevec) | `'a t -> int vector` |
| val | [`shiftL`](../sig/TENSOR.md#val-shiftl) | `'a t * 'a t -> 'a t` |
| val | [`shiftR`](../sig/TENSOR.md#val-shiftr) | `'a t * 'a t -> 'a t` |
| val | [`sign`](../sig/TENSOR.md#val-sign) | `'a t -> 'a t` |
| val | [`sin`](../sig/TENSOR.md#val-sin) | `'a t -> 'a t` |
| val | [`sinh`](../sig/TENSOR.md#val-sinh) | `'a t -> 'a t` |
| val | [`size`](../sig/TENSOR.md#val-size) | `'a t -> int` |
| val | [`slice`](../sig/TENSOR.md#val-slice) | `'a t * slice_item list -> 'a t` |
| val | [`softmax`](../sig/TENSOR.md#val-softmax) | `{axis : int} -> 'a t -> 'a t` |
| val | [`sort`](../sig/TENSOR.md#val-sort) | `{axis : int, descending : bool} -> 'a t -> 'a t` |
| val | [`split`](../sig/TENSOR.md#val-split) | `{axis : int, sizes : int list} -> 'a t -> 'a t list` |
| val | [`sqrt`](../sig/TENSOR.md#val-sqrt) | `'a t -> 'a t` |
| val | [`squeeze`](../sig/TENSOR.md#val-squeeze) | `'a t * int list option -> 'a t` |
| val | [`stack`](../sig/TENSOR.md#val-stack) | `{axis : int} -> 'a t list -> 'a t` |
| val | [`std`](../sig/TENSOR.md#val-std) | `{axes : int list option, ddof : int, keepdims : bool} -> 'a t -> 'a t` |
| val | [`strides`](../sig/TENSOR.md#val-strides) | `'a t -> int list` |
| val | [`sub`](../sig/TENSOR.md#val-sub) | `'a t * 'a t -> 'a t` |
| val | [`sum`](../sig/TENSOR.md#val-sum) | `reduce_opts -> 'a t -> 'a t` |
| val | [`swapAxes`](../sig/TENSOR.md#val-swapaxes) | `'a t * int * int -> 'a t` |
| val | [`tabulate`](../sig/TENSOR.md#val-tabulate) | `'a TensorDtype.dtype -> int list * (int list -> 'a) -> 'a t` |
| val | [`take`](../sig/TENSOR.md#val-take) | `{axis : int option} -> 'a t * i64 -> 'a t` |
| val | [`takeAlongAxis`](../sig/TENSOR.md#val-takealongaxis) | `{axis : int} -> 'a t * i64 -> 'a t` |
| val | [`tan`](../sig/TENSOR.md#val-tan) | `'a t -> 'a t` |
| val | [`tanh`](../sig/TENSOR.md#val-tanh) | `'a t -> 'a t` |
| val | [`tile`](../sig/TENSOR.md#val-tile) | `'a t * int list -> 'a t` |
| val | [`toCompactBytes`](../sig/TENSOR.md#val-tocompactbytes) | `'a t -> Word8Vector.vector` |
| val | [`toComplex128RealVector`](../sig/TENSOR.md#val-tocomplex128realvector) | `c128 -> RealVector.vector` |
| val | [`toList`](../sig/TENSOR.md#val-tolist) | `'a t -> 'a list` |
| val | [`toRealVector`](../sig/TENSOR.md#val-torealvector) | `f64 -> RealVector.vector` |
| val | [`toVector`](../sig/TENSOR.md#val-tovector) | `'a t -> 'a vector` |
| val | [`topk`](../sig/TENSOR.md#val-topk) | `{axis : int, k : int, largest : bool, sorted : bool} -> 'a t -> {indices : i64, values : 'a t}` |
| val | [`trace`](../sig/TENSOR.md#val-trace) | `{axis1 : int, axis2 : int, offset : int} -> 'a t -> 'a t` |
| val | [`transpose`](../sig/TENSOR.md#val-transpose) | `'a t -> 'a t` |
| val | [`transpose2d`](../sig/TENSOR.md#val-transpose2d) | `'a t -> 'a t` |
| val | [`tril`](../sig/TENSOR.md#val-tril) | `'a t * int -> 'a t` |
| val | [`triu`](../sig/TENSOR.md#val-triu) | `'a t * int -> 'a t` |
| val | [`trunc`](../sig/TENSOR.md#val-trunc) | `'a t -> 'a t` |
| val | [`unfold`](../sig/TENSOR.md#val-unfold) | `{axis : int, size : int, step : int} -> 'a t -> 'a t` |
| val | [`unique`](../sig/TENSOR.md#val-unique) | `'a t -> {counts : i64, inverse : i64, values : 'a t}` |
| val | [`unsqueeze`](../sig/TENSOR.md#val-unsqueeze) | `'a t * int -> 'a t` |
| val | [`variance`](../sig/TENSOR.md#val-variance) | `{axes : int list option, ddof : int, keepdims : bool} -> 'a t -> 'a t` |
| val | [`vstack`](../sig/TENSOR.md#val-vstack) | `'a t list -> 'a t` |
| val | [`where'`](../sig/TENSOR.md#val-where-prime) | `mask * 'a t * 'a t -> 'a t` |
| val | [`xavierNormal`](../sig/TENSOR.md#val-xaviernormal) | `{fanIn : int, fanOut : int, gain : real} -> int list -> Random.gen -> f64 * Random.gen` |
| val | [`xavierUniform`](../sig/TENSOR.md#val-xavieruniform) | `{fanIn : int, fanOut : int, gain : real} -> int list -> Random.gen -> f64 * Random.gen` |
| val | [`zeros`](../sig/TENSOR.md#val-zeros) | `'a TensorDtype.dtype -> int list -> 'a t` |
| val | [`zerosLike`](../sig/TENSOR.md#val-zeroslike) | `'a t -> 'a t` |
| structure | [`Mut`](../str/Tensor.Mut.md) |  |

---

<sub>Generated by runedoc from lib/tensor/tensor.sml; do not edit.</sub>
