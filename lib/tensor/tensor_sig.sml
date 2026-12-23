(* Immutable N-dimensional strided unboxed/boxed tensors (`'a t`), explicit
   mutable tensor buffers (`'a Mut.t`), NumPy Array API indexing/broadcasting,
   elementwise ufuncs, pairwise-compensated reductions, sorting, random
   initializers, and shared numerical/ML helpers.

   External equivalents: NumPy `ndarray`, PyTorch torch.Tensor,
   Julia `AbstractArray`/`Array`, Rust `ndarray::ArrayBase`.

   Area: Mathematics, time, and finance *)
signature TENSOR =
sig
  (* Immutable strided N-dimensional tensor of element type `'a`. *)
  type 'a t

  (* Alias for `'a t` used inside nested signatures such as `Mut`. *)
  type 'a tensor = 'a t

  (* 64-bit IEEE binary64 tensor backed by unboxed `RealVector`/`RealArray`. *)
  type f64 = real t

  (* 32-bit IEEE binary32 tensor packed in little-endian bytes. *)
  type f32 = Real32.real t

  (* 16-bit IEEE binary16 tensor packed in little-endian bytes. *)
  type f16 = TensorDtype.Float16.t t

  (* 16-bit bfloat16 tensor packed in little-endian bytes. *)
  type bf16 = TensorDtype.BFloat16.t t

  (* 128-bit complex tensor stored as interleaved `RealVector`/`RealArray` pairs. *)
  type c128 = TensorDtype.complex128 t

  (* 64-bit single-precision complex tensor packed in little-endian bytes. *)
  type c64 = TensorDtype.complex64 t

  (* 64-bit signed integer tensor. *)
  type i64 = Int64.int t

  (* 32-bit signed integer tensor. *)
  type i32 = Int32.int t

  (* 8-bit unsigned byte tensor. *)
  type u8 = Word8.word t

  (* Boolean mask tensor stored at one byte per element. *)
  type mask = bool t

  (* Exact arbitrary-precision integer tensor. *)
  type z_t = IntInf.int t

  (* Canonical exact rational tensor. *)
  type q_t = Rational.t t

  (* Memory layout order for contiguous tensor construction and conversion. *)
  datatype order =
      COrder (* Row-major (last axis contiguous) memory layout. *)
    | FOrder (* Column-major (first axis contiguous) memory layout. *)

  (* Basic strided slice descriptor along one or more axes in O(1) zero-copy. *)
  datatype slice_item =
      All                                                        (* Keep full extent of the axis (`:`). *)
    | Idx of int                                                 (* Select single element (supports negative indexing) and drop axis. *)
    | Range of {start : int option, stop : int option, step : int option} (* Strided slice `start:stop:step` with Python clamping. *)
    | NewAxis                                                    (* Insert a singleton dimension (`1`) with zero stride. *)
    | Ellipsis                                                   (* Expand to zero or more `All` items to fill tensor rank. *)

  (* Tie-breaking side for `searchsorted` binary search on sorted 1-D sequences. *)
  datatype search_side =
      SearchLeft  (* Return smallest index `i` where `sorted[i] >= value`. *)
    | SearchRight (* Return smallest index `i` where `sorted[i] > value`. *)

  (* Vector or matrix norm kind for `norm`. *)
  datatype norm_kind =
      NormL1         (* Sum of absolute values (`||x||_1`). *)
    | NormL2         (* Overflow-safe Euclidean 2-norm (`||x||_2`). *)
    | NormInf        (* Maximum absolute value (`max |x_i|`). *)
    | NormNegInf     (* Minimum absolute value (`min |x_i|`). *)
    | NormFrobenius  (* Overflow-safe Frobenius root-sum-of-squares norm. *)
    | NormLp of real (* General `p`-norm (`(sum |x_i|^p)^(1/p)`). *)

  (* Distance metric selector for pairwise distance matrices (`cdist`, `pdist`). *)
  datatype dist_metric =
      DistEuclidean         (* Euclidean L2 distance `sqrt(sum (x_k - y_k)^2)`. *)
    | DistSqEuclidean       (* Squared Euclidean distance `sum (x_k - y_k)^2`. *)
    | DistManhattan         (* Manhattan L1 distance `sum |x_k - y_k|`. *)
    | DistChebyshev         (* Chebyshev L-inf distance `max |x_k - y_k|`. *)
    | DistCosine            (* Cosine distance `1 - (x . y) / (||x||_2 * ||y||_2)`. *)
    | DistMinkowski of real (* Minkowski Lp distance `(sum |x_k - y_k|^p)^(1/p)` for `p > 0`. *)

  (* Axis reduction options controlling reduced axes and rank preservation. *)
  type reduce_opts = {axes : int list option, keepdims : bool}

  (* ---- Explicit Mutable Tensor Handles ---- *)

  (* Mutable strided tensor buffers for in-place accumulation and workspaces. *)
  structure Mut :
  sig
    (* Mutable strided N-dimensional tensor buffer of element type `'a`. *)
    type 'a t

    (* `zeros dt shape` allocates a mutable zero-filled tensor of dtype `dt` and shape `shape`. *)
    val zeros : 'a TensorDtype.dtype -> int list -> 'a t

    (* `full dt (shape, value)` allocates a mutable tensor filled with `value`. *)
    val full : 'a TensorDtype.dtype -> int list * 'a -> 'a t

    (* `empty dt shape` allocates an initialized mutable tensor buffer of shape `shape`. *)
    val empty : 'a TensorDtype.dtype -> int list -> 'a t

    (* `thaw x` copies immutable tensor `x` into a fresh contiguous mutable buffer. *)
    val thaw : 'a tensor -> 'a t

    (* `freeze m` returns a safe immutable C-contiguous snapshot copy of `m`. *)
    val freeze : 'a t -> 'a tensor

    (* `withMut dt shape f` allocates a mutable buffer, runs `f`, and freezes the result. *)
    val withMut : 'a TensorDtype.dtype -> int list -> ('a t -> unit) -> 'a tensor

    (* `shape m` returns the dimension sizes of `m`. *)
    val shape : 'a t -> int list

    (* `strides m` returns the element strides of `m`. *)
    val strides : 'a t -> int list

    (* `rank m` returns the number of axes of `m`. *)
    val rank : 'a t -> int

    (* `size m` returns the total logical element count of `m`. *)
    val size : 'a t -> int

    (* `dtype m` returns the element witness of `m`. *)
    val dtype : 'a t -> 'a TensorDtype.dtype

    (* `get (m, coords)` reads the element at multi-index `coords` (supports negative indices). *)
    val get : 'a t * int list -> 'a

    (* `set (m, coords, value)` writes `value` at multi-index `coords`. *)
    val set : 'a t * int list * 'a -> unit

    (* `fill (m, value)` sets every element reachable through `m`'s view to `value`. *)
    val fill : 'a t * 'a -> unit

    (* `sliceView (m, items)` returns an aliasing mutable view sliced by `items`. *)
    val sliceView : 'a t * slice_item list -> 'a t

    (* `transposeView (m, axes)` returns an aliasing mutable view permuted by `axes`. *)
    val transposeView : 'a t * int list -> 'a t

    (* `copyInto {src, dst}` copies (broadcasting `src` if needed) into `dst`. *)
    val copyInto : {src : 'a tensor, dst : 'a t} -> unit

    (* `addInto {a, b, dst}` computes elementwise `a + b` into `dst` with broadcasting. *)
    val addInto : {a : 'a tensor, b : 'a tensor, dst : 'a t} -> unit

    (* `mulInto {a, b, dst}` computes elementwise `a * b` into `dst` with broadcasting. *)
    val mulInto : {a : 'a tensor, b : 'a tensor, dst : 'a t} -> unit

    (* `scaleInto {alpha, x, dst}` computes `alpha * x` into `dst`. *)
    val scaleInto : {alpha : 'a, x : 'a tensor, dst : 'a t} -> unit
  end

  (* ---- Metadata & Memory Layout Queries ---- *)

  (* `dtype x` returns the element dtype witness of `x`. *)
  val dtype : 'a t -> 'a TensorDtype.dtype

  (* `dtypeId x` returns the runtime `dtype_id` of `x`. *)
  val dtypeId : 'a t -> TensorDtype.dtype_id

  (* `shape x` returns the dimension sizes of `x` (`[]` for 0-D scalars). *)
  val shape : 'a t -> int list

  (* `shapeVec x` returns the dimension sizes of `x` as an `int vector`. *)
  val shapeVec : 'a t -> int vector

  (* `strides x` returns the element strides along each axis of `x`. *)
  val strides : 'a t -> int list

  (* `rank x` returns the number of dimensions of `x` (`ndim` in NumPy). *)
  val rank : 'a t -> int

  (* `dim (x, axis)` returns the extent of `axis` (supports negative axis indexing). *)
  val dim : 'a t * int -> int

  (* `size x` returns the total number of elements (`1` for 0-D scalars, `0` if empty). *)
  val size : 'a t -> int

  (* `offset x` returns the base element offset into `x`'s backing store. *)
  val offset : 'a t -> int

  (* `isScalar x` returns `true` iff `x` has rank `0`. *)
  val isScalar : 'a t -> bool

  (* `isEmpty x` returns `true` iff `size x = 0`. *)
  val isEmpty : 'a t -> bool

  (* `isCContiguous x` returns `true` iff `x` is C-order (row-major) contiguous. *)
  val isCContiguous : 'a t -> bool

  (* `isFContiguous x` returns `true` iff `x` is Fortran-order (column-major) contiguous. *)
  val isFContiguous : 'a t -> bool

  (* `isContiguous x` returns `true` iff `x` is C-order contiguous. *)
  val isContiguous : 'a t -> bool

  (* `contiguous x` returns `x` in O(1) if already compact C-contiguous, else copies. *)
  val contiguous : 'a t -> 'a t

  (* `asOrder ord x` returns `x` in memory layout `ord`, avoiding copy if already matching. *)
  val asOrder : order -> 'a t -> 'a t

  (* `copy x` allocates a fresh owned C-contiguous copy of `x`. *)
  val copy : 'a t -> 'a t

  (* ---- Constructors & Zero-Copy Storage Bridges ---- *)

  (* `scalar dt v` constructs a 0-D scalar tensor (`shape = []`) holding `v`. *)
  val scalar : 'a TensorDtype.dtype -> 'a -> 'a t

  (* `zeros dt shape` constructs a C-contiguous tensor filled with zero. *)
  val zeros : 'a TensorDtype.dtype -> int list -> 'a t

  (* `zerosLike x` constructs a zero-filled tensor matching `x`'s dtype and shape. *)
  val zerosLike : 'a t -> 'a t

  (* `ones dt shape` constructs a C-contiguous tensor filled with multiplicative identity `1`. *)
  val ones : 'a TensorDtype.dtype -> int list -> 'a t

  (* `onesLike x` constructs a one-filled tensor matching `x`'s dtype and shape. *)
  val onesLike : 'a t -> 'a t

  (* `full dt (shape, v)` constructs a C-contiguous tensor filled with `v`. *)
  val full : 'a TensorDtype.dtype -> int list * 'a -> 'a t

  (* `fullLike (x, v)` constructs a tensor matching `x`'s dtype and shape filled with `v`. *)
  val fullLike : 'a t * 'a -> 'a t

  (* `fromList dt (shape, xs)` constructs a C-contiguous tensor from flat row-major list `xs`. *)
  val fromList : 'a TensorDtype.dtype -> int list * 'a list -> 'a t

  (* `fromVector dt (shape, v)` constructs a C-contiguous tensor from flat row-major vector `v`. *)
  val fromVector : 'a TensorDtype.dtype -> int list * 'a vector -> 'a t

  (* `fromRealVector (shape, v)` wraps unboxed `RealVector.vector` in O(1) zero-copy as `f64`. *)
  val fromRealVector : int list * RealVector.vector -> f64

  (* `toRealVector x` returns `RealVector.vector` in O(1) if compact C-contiguous, else copies. *)
  val toRealVector : f64 -> RealVector.vector

  (* `fromComplex128RealVector (shape, v)` wraps interleaved `[re, im, ...]` `RealVector.vector` in O(1) zero-copy as `c128`. *)
  val fromComplex128RealVector : int list * RealVector.vector -> c128

  (* `toComplex128RealVector x` returns interleaved `[re, im, ...]` `RealVector.vector` in O(1) if compact C-contiguous, else copies. *)
  val toComplex128RealVector : c128 -> RealVector.vector

  (* `fromBytes dt {shape, order, bytes}` constructs an unboxed tensor from little-endian bytes. *)
  val fromBytes : 'a TensorDtype.dtype -> {shape : int list, order : order, bytes : Word8Vector.vector} -> 'a t

  (* `toCompactBytes x` returns packed C-order little-endian bytes for unboxed tensors. *)
  val toCompactBytes : 'a t -> Word8Vector.vector

  (* `tabulate dt (shape, f)` builds a tensor where element at coordinate `idx` is `f idx`. *)
  val tabulate : 'a TensorDtype.dtype -> int list * (int list -> 'a) -> 'a t

  (* `arange {start, stop, step}` builds 1-D `f64` values in `[start, stop)` stepping by `step`. *)
  val arange : {start : real, stop : real, step : real} -> f64

  (* `arangeInt {start, stop, step}` builds 1-D `i64` values in `[start, stop)` stepping by `step`. *)
  val arangeInt : {start : int, stop : int, step : int} -> i64

  (* `linspace {start, stop, num, endpoint}` builds `num` evenly spaced `f64` samples. *)
  val linspace : {start : real, stop : real, num : int, endpoint : bool} -> f64

  (* `logspace {start, stop, num, base, endpoint}` builds `num` logarithmically spaced `f64` samples. *)
  val logspace : {start : real, stop : real, num : int, base : real, endpoint : bool} -> f64

  (* `eye dt {rows, cols, k}` constructs a `rows x cols` matrix with ones on the `k`-th diagonal. *)
  val eye : 'a TensorDtype.dtype -> {rows : int, cols : int, k : int} -> 'a t

  (* `identity dt n` constructs the `n x n` identity matrix of dtype `dt`. *)
  val identity : 'a TensorDtype.dtype -> int -> 'a t

  (* `diag (x, k)` constructs a 2-D diagonal matrix from 1-D `x`, or views the `k`-th diagonal of 2-D `x`. *)
  val diag : 'a t * int -> 'a t

  (* `meshgrid {indexing}` broadcasts 1-D coordinate vectors into N-D grids (`COrder` = `"ij"`, `FOrder` = `"xy"`). *)
  val meshgrid : {indexing : order} -> 'a t list -> 'a t list

  (* ---- Random & Neural-Network Initializers (via `lib/random`) ---- *)

  (* `randUniform {low, high} shape gen` draws uniform `f64` samples in `[low, high)`. *)
  val randUniform : {low : real, high : real} -> int list -> Random.gen -> f64 * Random.gen

  (* `randNormal {mean, std} shape gen` draws normal `f64` samples via Box-Muller over `Random.real`. *)
  val randNormal : {mean : real, std : real} -> int list -> Random.gen -> f64 * Random.gen

  (* `randInt {low, high} shape gen` draws uniform `i64` integers in `[low, high)`. *)
  val randInt : {low : int, high : int} -> int list -> Random.gen -> i64 * Random.gen

  (* `randPerm n gen` returns a uniformly random permutation of `0 .. n-1` as 1-D `i64`. *)
  val randPerm : int -> Random.gen -> i64 * Random.gen

  (* `randChoice spec gen` draws `k` indices in `[0, n)` with or without replacement as 1-D `i64`.

     Supports unweighted and weighted sampling (`replace = true` or `false`), using Floyd's sparse algorithm for large unweighted draws without replacement and Efraimidis-Spirakis exponential keys for weighted draws without replacement.

     Raises: `TensorError.TensorError` (`TensorError.InvalidShape`, `TensorError.ShapeMismatch`, or `TensorError.NonFiniteInput`). *)
  val randChoice : {n : int, k : int, replace : bool, weights : f64 option} -> Random.gen -> i64 * Random.gen

  (* `xavierUniform {fanIn, fanOut, gain} shape gen` draws Glorot uniform weights. *)
  val xavierUniform : {fanIn : int, fanOut : int, gain : real} -> int list -> Random.gen -> f64 * Random.gen

  (* `xavierNormal {fanIn, fanOut, gain} shape gen` draws Glorot normal weights. *)
  val xavierNormal : {fanIn : int, fanOut : int, gain : real} -> int list -> Random.gen -> f64 * Random.gen

  (* `kaimingUniform {fanIn, negativeSlope} shape gen` draws He uniform weights for ReLU/LeakyReLU. *)
  val kaimingUniform : {fanIn : int, negativeSlope : real} -> int list -> Random.gen -> f64 * Random.gen

  (* `kaimingNormal {fanIn, negativeSlope} shape gen` draws He normal weights for ReLU/LeakyReLU. *)
  val kaimingNormal : {fanIn : int, negativeSlope : real} -> int list -> Random.gen -> f64 * Random.gen

  (* ---- Element Access & Extraction ---- *)

  (* `item x` extracts the single scalar value from a size-1 tensor. *)
  val item : 'a t -> 'a

  (* `get (x, coords)` reads the element at multi-index `coords` (supports negative indices). *)
  val get : 'a t * int list -> 'a

  (* `toList x` returns the elements of `x` as a flat row-major list. *)
  val toList : 'a t -> 'a list

  (* `toVector x` returns the elements of `x` as a flat row-major vector. *)
  val toVector : 'a t -> 'a vector

  (* ---- O(1) Zero-Copy Views, Reshaping & Broadcasting ---- *)

  (* `reshape (x, shape)` reshapes `x` (supporting one `~1` inferred axis), zero-copy when compatible. *)
  val reshape : 'a t * int list -> 'a t

  (* `flatten x` returns a fresh 1-D C-contiguous copy of `x`. *)
  val flatten : 'a t -> 'a t

  (* `ravel x` returns a 1-D tensor view (zero-copy when possible) of `x`. *)
  val ravel : 'a t -> 'a t

  (* `transpose x` reverses all axes of `x` in O(1) zero-copy. *)
  val transpose : 'a t -> 'a t

  (* `transpose2d x` swaps the last two axes (`...ij -> ...ji`) in O(1) zero-copy. *)
  val transpose2d : 'a t -> 'a t

  (* `permute (x, axes)` reorders the axes of `x` according to `axes` in O(1) zero-copy. *)
  val permute : 'a t * int list -> 'a t

  (* `swapAxes (x, a, b)` exchanges axes `a` and `b` in O(1) zero-copy. *)
  val swapAxes : 'a t * int * int -> 'a t

  (* `moveAxis (x, src, dst)` moves axis `src` to position `dst` in O(1) zero-copy. *)
  val moveAxis : 'a t * int * int -> 'a t

  (* `squeeze (x, axesOpt)` drops all size-1 axes (or specified `axesOpt`) in O(1) zero-copy. *)
  val squeeze : 'a t * int list option -> 'a t

  (* `unsqueeze (x, axis)` inserts a size-1 dimension at `axis` in O(1) zero-copy. *)
  val unsqueeze : 'a t * int -> 'a t

  (* `broadcastShapes (s1, s2)` computes the NumPy-broadcast shape of `s1` and `s2`. *)
  val broadcastShapes : int list * int list -> int list

  (* `broadcastTo (x, shape)` returns an O(1) zero-stride broadcast view of `x` with shape `shape`. *)
  val broadcastTo : 'a t * int list -> 'a t

  (* `broadcastArrays xs` broadcasts all tensors in `xs` to their common shape in O(1) zero-copy. *)
  val broadcastArrays : 'a t list -> 'a t list

  (* `slice (x, items)` returns an O(1) zero-copy strided slice of `x`. *)
  val slice : 'a t * slice_item list -> 'a t

  (* `flip (x, axes)` reverses elements along `axes` via O(1) negative-stride views. *)
  val flip : 'a t * int list -> 'a t

  (* `diagonal {offset, axis1, axis2} x` returns an O(1) view along the `offset` diagonal. *)
  val diagonal : {offset : int, axis1 : int, axis2 : int} -> 'a t -> 'a t

  (* `asStrided {shape, strides, offset} x` creates an `IntInf`-bounds-checked strided view of `x`. *)
  val asStrided : {shape : int list, strides : int list, offset : int} -> 'a t -> 'a t

  (* `unfold {axis, size, step} x` returns an O(1) sliding-window view along `axis`. *)
  val unfold : {axis : int, size : int, step : int} -> 'a t -> 'a t

  (* ---- Structural Composition, Advanced Indexing & Convolution Patching ---- *)

  (* `concat {axis} xs` concatenates tensors `xs` along existing axis `axis`. *)
  val concat : {axis : int} -> 'a t list -> 'a t

  (* `stack {axis} xs` joins equal-shape tensors `xs` along a newly inserted axis `axis`. *)
  val stack : {axis : int} -> 'a t list -> 'a t

  (* `vstack xs` stacks tensors vertically along axis `0` (promoting 1-D `[n]` to `[1, n]`). *)
  val vstack : 'a t list -> 'a t

  (* `hstack xs` stacks tensors horizontally along axis `1` (or axis `0` for 1-D tensors). *)
  val hstack : 'a t list -> 'a t

  (* `split {axis, sizes} x` splits `x` into O(1) zero-copy slices of lengths `sizes` along `axis`. *)
  val split : {axis : int, sizes : int list} -> 'a t -> 'a t list

  (* `chunk {axis, chunks} x` splits `x` into up to `chunks` O(1) zero-copy pieces along `axis`. *)
  val chunk : {axis : int, chunks : int} -> 'a t -> 'a t list

  (* `tile (x, reps)` constructs a tensor by repeating `x` `reps` times along each axis. *)
  val tile : 'a t * int list -> 'a t

  (* `repeat {axis, repeats} x` repeats each element or slice of `x` `repeats` times. *)
  val repeat : {axis : int option, repeats : int} -> 'a t -> 'a t

  (* `roll {shifts, axes} x` cyclically shifts elements of `x` along `axes` by `shifts`. *)
  val roll : {shifts : int list, axes : int list} -> 'a t -> 'a t

  (* `padConstant {widths, value} x` pads `x` with constant `value` according to `widths`. *)
  val padConstant : {widths : (int * int) list, value : 'a} -> 'a t -> 'a t

  (* `padReflect {widths} x` pads `x` by reflecting across boundaries without repeating edge values. *)
  val padReflect : {widths : (int * int) list} -> 'a t -> 'a t

  (* `padSymmetric {widths} x` pads `x` by mirroring across boundaries repeating edge values. *)
  val padSymmetric : {widths : (int * int) list} -> 'a t -> 'a t

  (* `padEdge {widths} x` pads `x` by replicating boundary values along each axis. *)
  val padEdge : {widths : (int * int) list} -> 'a t -> 'a t

  (* `padWrap {widths} x` pads `x` periodically by wrapping around each axis. *)
  val padWrap : {widths : (int * int) list} -> 'a t -> 'a t

  (* `triu (x, k)` zeros elements below the `k`-th diagonal of the last two axes. *)
  val triu : 'a t * int -> 'a t

  (* `tril (x, k)` zeros elements above the `k`-th diagonal of the last two axes. *)
  val tril : 'a t * int -> 'a t

  (* `take {axis} (x, indices)` gathers elements at `indices` along `axis` (or flattened if `NONE`). *)
  val take : {axis : int option} -> 'a t * i64 -> 'a t

  (* `takeAlongAxis {axis} (x, indices)` gathers values matching `indices` along `axis` with broadcasting. *)
  val takeAlongAxis : {axis : int} -> 'a t * i64 -> 'a t

  (* `gather {axis} (x, indices)` collects elements along `axis` at positions given by `indices`. *)
  val gather : {axis : int} -> 'a t * i64 -> 'a t

  (* `scatter {axis} {dst, index, src}` returns a copy of `dst` with `src` written at `index` along `axis`. *)
  val scatter : {axis : int} -> {dst : 'a t, index : i64, src : 'a t} -> 'a t

  (* `scatterAdd {axis} {dst, index, src}` returns a copy of `dst` with `src` added at `index` along `axis`. *)
  val scatterAdd : {axis : int} -> {dst : 'a t, index : i64, src : 'a t} -> 'a t

  (* `indexSelect {axis} (x, indices)` selects slices along `axis` at integer vector `indices`. *)
  val indexSelect : {axis : int} -> 'a t * int vector -> 'a t

  (* `booleanMask (x, m)` packs elements or slices of `x` where boolean mask `m` is `true`. *)
  val booleanMask : 'a t * mask -> 'a t

  (* `where' (cond, x, y)` broadcasts and selects `x` where `cond` is `true`, else `y`. *)
  val where' : mask * 'a t * 'a t -> 'a t

  (* `nonzero x` returns per-axis 1-D `i64` coordinate tensors of non-zero elements in `x`. *)
  val nonzero : 'a t -> i64 list

  (* `argwhere x` returns an `[nnz, rank]` `i64` matrix of non-zero element coordinates. *)
  val argwhere : 'a t -> i64

  (* `im2col1d params x` unfolds 2-D `[C, L]` or 3-D `[N, C, L]` input into `[C*kernel, L_out]` or `[N, C*kernel, L_out]`. *)
  val im2col1d : {kernel : int, stride : int, padding : int, dilation : int} -> 'a t -> 'a t

  (* `col2im1d params col` folds 1-D patch columns back into `[C, outputLen]` or `[N, C, outputLen]` (exact `im2col1d` adjoint). *)
  val col2im1d : {outputLen : int, kernel : int, stride : int, padding : int, dilation : int} -> 'a t -> 'a t

  (* `im2col {kernel, stride, padding, dilation} x` unfolds 3-D/4-D image patches into columns for GEMM. *)
  val im2col : {kernel : int * int, stride : int * int, padding : int * int, dilation : int * int} -> 'a t -> 'a t

  (* `col2im {outputSize, kernel, stride, padding, dilation} col` folds columns back (exact `im2col` adjoint). *)
  val col2im : {outputSize : int * int, kernel : int * int, stride : int * int, padding : int * int, dilation : int * int} -> 'a t -> 'a t

  (* `im2col3d params x` unfolds 4-D `[C, D, H, W]` or 5-D `[N, C, D, H, W]` input into `[C*kD*kH*kW, L_out]` or `[N, C*kD*kH*kW, L_out]`. *)
  val im2col3d : {kernel : int * int * int, stride : int * int * int, padding : int * int * int, dilation : int * int * int} -> 'a t -> 'a t

  (* `col2im3d params col` folds 3-D patch columns back into `[C, oD, oH, oW]` or `[N, C, oD, oH, oW]` (exact `im2col3d` adjoint). *)
  val col2im3d : {outputSize : int * int * int, kernel : int * int * int, stride : int * int * int, padding : int * int * int, dilation : int * int * int} -> 'a t -> 'a t

  (* ---- Casting & Higher-Order Maps ---- *)

  (* `cast dt x` converts elements of `x` to target dtype `dt`. *)
  val cast : 'b TensorDtype.dtype -> 'a t -> 'b t

  (* `map dt f x` applies scalar function `f` elementwise producing a tensor of dtype `dt`. *)
  val map : 'b TensorDtype.dtype -> ('a -> 'b) -> 'a t -> 'b t

  (* `map2 dt f (a, b)` broadcasts `a` and `b` and applies `f` elementwise producing dtype `dt`. *)
  val map2 : 'c TensorDtype.dtype -> ('a * 'b -> 'c) -> 'a t * 'b t -> 'c t

  (* ---- Elementwise Arithmetic, Comparisons & Bitwise/Logical Ufuncs ---- *)

  (* `add (a, b)` computes elementwise `a + b` with NumPy broadcasting. *)
  val add : 'a t * 'a t -> 'a t

  (* `sub (a, b)` computes elementwise `a - b` with NumPy broadcasting. *)
  val sub : 'a t * 'a t -> 'a t

  (* `mul (a, b)` computes elementwise `a * b` with NumPy broadcasting. *)
  val mul : 'a t * 'a t -> 'a t

  (* `a div b` computes elementwise `a / b` with NumPy broadcasting. *)
  val div : 'a t * 'a t -> 'a t

  (* `floorDiv (a, b)` computes elementwise floor division `floor(a / b)` with broadcasting. *)
  val floorDiv : 'a t * 'a t -> 'a t

  (* `rem (a, b)` computes elementwise remainder `a - floor(a / b) * b` with broadcasting. *)
  val rem : 'a t * 'a t -> 'a t

  (* `pow (a, b)` computes elementwise `a^b` with broadcasting. *)
  val pow : 'a t * 'a t -> 'a t

  (* `neg x` computes elementwise additive negation `-x`. *)
  val neg : 'a t -> 'a t

  (* `abs x` computes elementwise absolute value `|x|`. *)
  val abs : 'a t -> 'a t

  (* `sign x` computes elementwise sign (`-1`, `0`, `1`, propagating `NaN`). *)
  val sign : 'a t -> 'a t

  (* `clip {min, max} x` clamps elements of `x` to `[min, max]` while propagating `NaN`. *)
  val clip : {min : 'a option, max : 'a option} -> 'a t -> 'a t

  (* `fma (a, b, c)` broadcasts `(a, b, c)` and computes elementwise `a * b + c`. *)
  val fma : 'a t * 'a t * 'a t -> 'a t

  (* `maximum (a, b)` computes elementwise maximum with broadcasting, propagating `NaN`. *)
  val maximum : 'a t * 'a t -> 'a t

  (* `minimum (a, b)` computes elementwise minimum with broadcasting, propagating `NaN`. *)
  val minimum : 'a t * 'a t -> 'a t

  (* `eq (a, b)` computes elementwise equality mask with broadcasting. *)
  val eq : 'a t * 'a t -> mask

  (* `ne (a, b)` computes elementwise inequality mask with broadcasting. *)
  val ne : 'a t * 'a t -> mask

  (* `lt (a, b)` computes elementwise `<` comparison mask with broadcasting. *)
  val lt : 'a t * 'a t -> mask

  (* `le (a, b)` computes elementwise `<=` comparison mask with broadcasting. *)
  val le : 'a t * 'a t -> mask

  (* `gt (a, b)` computes elementwise `>` comparison mask with broadcasting. *)
  val gt : 'a t * 'a t -> mask

  (* `ge (a, b)` computes elementwise `>=` comparison mask with broadcasting. *)
  val ge : 'a t * 'a t -> mask

  (* `isClose {rtol, atol, equalNan} (a, b)` tests `|a - b| <= atol + rtol * |b|` elementwise. *)
  val isClose : {rtol : real, atol : real, equalNan : bool} -> 'a t * 'a t -> mask

  (* `allClose {rtol, atol, equalNan} (a, b)` returns `true` iff all elements satisfy `isClose`. *)
  val allClose : {rtol : real, atol : real, equalNan : bool} -> 'a t * 'a t -> bool

  (* `isNan x` returns a boolean mask identifying IEEE `NaN` elements. *)
  val isNan : 'a t -> mask

  (* `isInf x` returns a boolean mask identifying `+/-Inf` elements. *)
  val isInf : 'a t -> mask

  (* `isFinite x` returns a boolean mask identifying finite elements. *)
  val isFinite : 'a t -> mask

  (* `logicalAnd (a, b)` computes elementwise logical conjunction with broadcasting. *)
  val logicalAnd : mask * mask -> mask

  (* `logicalOr (a, b)` computes elementwise logical disjunction with broadcasting. *)
  val logicalOr : mask * mask -> mask

  (* `logicalXor (a, b)` computes elementwise logical exclusive-or with broadcasting. *)
  val logicalXor : mask * mask -> mask

  (* `logicalNot x` computes elementwise logical negation. *)
  val logicalNot : mask -> mask

  (* `bitAnd (a, b)` computes elementwise bitwise AND on integer/word/bool tensors. *)
  val bitAnd : 'a t * 'a t -> 'a t

  (* `bitOr (a, b)` computes elementwise bitwise OR on integer/word/bool tensors. *)
  val bitOr : 'a t * 'a t -> 'a t

  (* `bitXor (a, b)` computes elementwise bitwise XOR on integer/word/bool tensors. *)
  val bitXor : 'a t * 'a t -> 'a t

  (* `bitNot x` computes elementwise bitwise complement on integer/word/bool tensors. *)
  val bitNot : 'a t -> 'a t

  (* `shiftL (a, b)` computes elementwise bitwise left shift `a << b` with broadcasting. *)
  val shiftL : 'a t * 'a t -> 'a t

  (* `shiftR (a, b)` computes elementwise arithmetic/logical right shift `a >> b` with broadcasting. *)
  val shiftR : 'a t * 'a t -> 'a t

  (* ---- Elementary Float/Complex Math & Shared ML Helpers ---- *)

  (* `exp x` computes elementwise `e^x` for float and complex tensors. *)
  val exp : 'a t -> 'a t

  (* `exp2 x` computes elementwise `2^x` for float and complex tensors. *)
  val exp2 : 'a t -> 'a t

  (* `expm1 x` computes elementwise `e^x - 1` accurately near zero. *)
  val expm1 : 'a t -> 'a t

  (* `ln x` computes elementwise natural logarithm `ln x` for float and complex tensors. *)
  val ln : 'a t -> 'a t

  (* `log2 x` computes elementwise base-2 logarithm for float and complex tensors. *)
  val log2 : 'a t -> 'a t

  (* `log10 x` computes elementwise base-10 logarithm for float and complex tensors. *)
  val log10 : 'a t -> 'a t

  (* `log1p x` computes elementwise `ln(1 + x)` accurately near zero. *)
  val log1p : 'a t -> 'a t

  (* `sqrt x` computes elementwise principal square root for float and complex tensors. *)
  val sqrt : 'a t -> 'a t

  (* `cbrt x` computes elementwise real cube root for float tensors. *)
  val cbrt : 'a t -> 'a t

  (* `sin x` computes elementwise sine for float and complex tensors. *)
  val sin : 'a t -> 'a t

  (* `cos x` computes elementwise cosine for float and complex tensors. *)
  val cos : 'a t -> 'a t

  (* `tan x` computes elementwise tangent for float and complex tensors. *)
  val tan : 'a t -> 'a t

  (* `asin x` computes elementwise principal arc sine for float and complex tensors. *)
  val asin : 'a t -> 'a t

  (* `acos x` computes elementwise principal arc cosine for float and complex tensors. *)
  val acos : 'a t -> 'a t

  (* `atan x` computes elementwise principal arc tangent for float and complex tensors. *)
  val atan : 'a t -> 'a t

  (* `atan2 (y, x)` computes elementwise four-quadrant arc tangent `atan2(y, x)` with broadcasting. *)
  val atan2 : f64 * f64 -> f64

  (* `sinh x` computes elementwise hyperbolic sine for float and complex tensors. *)
  val sinh : 'a t -> 'a t

  (* `cosh x` computes elementwise hyperbolic cosine for float and complex tensors. *)
  val cosh : 'a t -> 'a t

  (* `tanh x` computes elementwise hyperbolic tangent for float and complex tensors. *)
  val tanh : 'a t -> 'a t

  (* `asinh x` computes elementwise inverse hyperbolic sine for float and complex tensors. *)
  val asinh : 'a t -> 'a t

  (* `acosh x` computes elementwise inverse hyperbolic cosine for float and complex tensors. *)
  val acosh : 'a t -> 'a t

  (* `atanh x` computes elementwise inverse hyperbolic tangent for float and complex tensors. *)
  val atanh : 'a t -> 'a t

  (* `floor x` computes elementwise floor `floor(x)` on float tensors. *)
  val floor : 'a t -> 'a t

  (* `ceil x` computes elementwise ceiling `ceil(x)` on float tensors. *)
  val ceil : 'a t -> 'a t

  (* `round x` computes elementwise round-to-nearest-even on float tensors. *)
  val round : 'a t -> 'a t

  (* `trunc x` computes elementwise truncation toward zero on float tensors. *)
  val trunc : 'a t -> 'a t

  (* `conj x` returns the complex conjugate (or copy for real/integer tensors). *)
  val conj : 'a t -> 'a t

  (* `realPartC128 z` extracts the real part of `c128` as `f64`. *)
  val realPartC128 : c128 -> f64

  (* `imagPartC128 z` extracts the imaginary part of `c128` as `f64`. *)
  val imagPartC128 : c128 -> f64

  (* `realPartC64 z` extracts the real part of `c64` as `f32`. *)
  val realPartC64 : c64 -> f32

  (* `imagPartC64 z` extracts the imaginary part of `c64` as `f32`. *)
  val imagPartC64 : c64 -> f32

  (* `makeComplex128 (re, im)` combines broadcast `f64` real and imaginary tensors into `c128`. *)
  val makeComplex128 : f64 * f64 -> c128

  (* `makeComplex64 (re, im)` combines broadcast `f32` real and imaginary tensors into `c64`. *)
  val makeComplex64 : f32 * f32 -> c64

  (* `angleC128 z` computes the principal phase angle `atan2(im, re)` of `c128` as `f64`. *)
  val angleC128 : c128 -> f64

  (* `angleC64 z` computes the principal phase angle `atan2(im, re)` of `c64` as `f32`. *)
  val angleC64 : c64 -> f32

  (* `absC128 z` computes overflow-safe complex modulus `|z|` of `c128` as `f64`. *)
  val absC128 : c128 -> f64

  (* `absC64 z` computes overflow-safe complex modulus `|z|` of `c64` as `f32`. *)
  val absC64 : c64 -> f32

  (* `logsumexp {axes, keepdims} x` computes overflow-safe `ln(sum(exp(x)))` along `axes`. *)
  val logsumexp : {axes : int list option, keepdims : bool} -> 'a t -> 'a t

  (* `softmax {axis} x` computes `exp(x) / sum(exp(x))` shifted by max along `axis`. *)
  val softmax : {axis : int} -> 'a t -> 'a t

  (* `logSoftmax {axis} x` computes `x - logsumexp(x)` along `axis` without cancellation. *)
  val logSoftmax : {axis : int} -> 'a t -> 'a t

  (* ---- Pairwise/Kahan Compensated Reductions, Scans & NaN-Aware Reductions ---- *)

  (* `sum opts x` sums elements along `opts` using block-128 pairwise summation for floats. *)
  val sum : reduce_opts -> 'a t -> 'a t

  (* `prod opts x` multiplies elements along `opts`. *)
  val prod : reduce_opts -> 'a t -> 'a t

  (* `mean opts x` computes arithmetic mean along `opts` via pairwise summation. *)
  val mean : reduce_opts -> 'a t -> 'a t

  (* `variance {axes, keepdims, ddof} x` computes two-pass pairwise variance with `ddof`. *)
  val variance : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t

  (* `std {axes, keepdims, ddof} x` computes two-pass pairwise standard deviation with `ddof`. *)
  val std : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t

  (* `min opts x` finds the minimum element along `opts`, propagating `NaN`. *)
  val min : reduce_opts -> 'a t -> 'a t

  (* `max opts x` finds the maximum element along `opts`, propagating `NaN`. *)
  val max : reduce_opts -> 'a t -> 'a t

  (* `argmin {axis, keepdims} x` returns `i64` indices of minimum elements along `axis`. *)
  val argmin : {axis : int option, keepdims : bool} -> 'a t -> i64

  (* `argmax {axis, keepdims} x` returns `i64` indices of maximum elements along `axis`. *)
  val argmax : {axis : int option, keepdims : bool} -> 'a t -> i64

  (* `all opts m` reduces boolean mask `m` by logical conjunction along `opts`. *)
  val all : reduce_opts -> mask -> mask

  (* `any opts m` reduces boolean mask `m` by logical disjunction along `opts`. *)
  val any : reduce_opts -> mask -> mask

  (* `nanSum opts x` sums elements along `opts` treating `NaN` as zero. *)
  val nanSum : reduce_opts -> 'a t -> 'a t

  (* `nanMean opts x` computes the mean along `opts` ignoring `NaN` elements. *)
  val nanMean : reduce_opts -> 'a t -> 'a t

  (* `nanMin opts x` finds the minimum along `opts` ignoring `NaN` elements. *)
  val nanMin : reduce_opts -> 'a t -> 'a t

  (* `nanMax opts x` finds the maximum along `opts` ignoring `NaN` elements. *)
  val nanMax : reduce_opts -> 'a t -> 'a t

  (* `nanVar {axes, keepdims, ddof} x` computes variance along `opts` ignoring `NaN` elements. *)
  val nanVar : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t

  (* `nanStd {axes, keepdims, ddof} x` computes standard deviation along `opts` ignoring `NaN`. *)
  val nanStd : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t

  (* `cumsum {axis} x` computes Neumaier-compensated cumulative sums along `axis`. *)
  val cumsum : {axis : int} -> 'a t -> 'a t

  (* `cumprod {axis} x` computes cumulative products along `axis`. *)
  val cumprod : {axis : int} -> 'a t -> 'a t

  (* `diff {axis, n} x` computes the `n`-th discrete forward difference along `axis`. *)
  val diff : {axis : int, n : int} -> 'a t -> 'a t

  (* `norm {kind, axes, keepdims} x` computes overflow-safe `f64` vector/Frobenius norms. *)
  val norm : {kind : norm_kind, axes : int list option, keepdims : bool} -> 'a t -> f64

  (* `quantile {q, axis, keepdims} x` computes the linear-interpolated `q`-quantile in `[0, 1]`. *)
  val quantile : {q : real, axis : int option, keepdims : bool} -> 'a t -> f64

  (* `trace {offset, axis1, axis2} x` sums elements along the `offset` diagonal of `(axis1, axis2)`. *)
  val trace : {offset : int, axis1 : int, axis2 : int} -> 'a t -> 'a t

  (* ---- Sorting, Selection & Set Operations ---- *)

  (* `sort {axis, descending} x` sorts slices along `axis` (`NaN` placed at the end). *)
  val sort : {axis : int, descending : bool} -> 'a t -> 'a t

  (* `argsort {axis, descending} x` returns `i64` sorting indices along `axis`. *)
  val argsort : {axis : int, descending : bool} -> 'a t -> i64

  (* `topk {axis, k, largest, sorted} x` returns the `k` largest/smallest values and `i64` indices. *)
  val topk : {axis : int, k : int, largest : bool, sorted : bool} -> 'a t -> {values : 'a t, indices : i64}

  (* `partition {axis, kth} x` partitions slices along `axis` around element `kth`. *)
  val partition : {axis : int, kth : int} -> 'a t -> 'a t

  (* `searchsorted {side} (sorted, values)` finds insertion indices for `values` in 1-D `sorted`. *)
  val searchsorted : {side : search_side} -> 'a t * 'a t -> i64

  (* `unique x` returns sorted unique 1-D `values`, flat `inverse` indices, and `counts`. *)
  val unique : 'a t -> {values : 'a t, inverse : i64, counts : i64}

  (* `bincount {minlength} ids` counts occurrences of non-negative 1-D `i64` integer IDs. *)
  val bincount : {minlength : int} -> i64 -> i64

  (* ---- Pairwise Distances ---- *)

  (* `cdist metric (x, y)` computes the `[m, n]` pairwise distance matrix between rows of `x` (`[m, d]`) and `y` (`[n, d]`).

     Uses the BLAS `dgemm` Gram trick with a direct-difference relative cancellation guard for Euclidean/SquaredEuclidean and L2 row normalization plus `dgemm` for Cosine.

     Raises: `TensorError.TensorError` (`TensorError.ShapeMismatch`, `TensorError.InvalidShape`, or `TensorError.NonFiniteInput`). *)
  val cdist : dist_metric -> f64 * f64 -> f64

  (* `pdist metric x` computes the symmetric `[n, n]` pairwise distance matrix among rows of `x` (`[n, d]`) with exact `0.0` diagonal.

     Raises: `TensorError.TensorError` (`TensorError.ShapeMismatch`, `TensorError.InvalidShape`, or `TensorError.NonFiniteInput`). *)
  val pdist : dist_metric -> f64 -> f64
end
