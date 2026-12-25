(* Witness-typed arbitrary-rank N-D sparse tensors (`COO` and `CSF` formats)
   with canonical sorting, duplicate summation, explicit zero preservation,
   mode-n unfolding/folding, tensor-times-vector (`ttv`), tensor-times-matrix
   (`ttm`), `mttkrp` with CSF fiber-level product caching, and contractions.

   External equivalents: PyData sparse.COO, SPLATT / TACO Compressed
   Sparse Fiber (CSF), TensorLy sparse tensors.

   Area: Mathematics, time, and finance *)
signature SPARSE_TENSOR =
sig
  (* Immutable N-D sparse tensor storage format tag. *)
  datatype format =
      Coo               (* Coordinate list layout (`coords`, `values`). *)
    | Csf of int list   (* Compressed Sparse Fiber tree forest ordered by `modeOrder`. *)

  (* Immutable witness-typed N-D sparse tensor of element type `'a`. *)
  type 'a t

  (* 64-bit IEEE binary64 N-D sparse tensor backed by unboxed `RealVector`. *)
  type f64 = real t

  (* 32-bit IEEE binary32 N-D sparse tensor backed by packed little-endian bytes. *)
  type f32 = Real32.real t

  (* 128-bit double-precision complex N-D sparse tensor backed by interleaved `RealVector`. *)
  type c128 = TensorDtype.complex128 t

  (* 64-bit single-precision complex N-D sparse tensor backed by packed little-endian bytes. *)
  type c64 = TensorDtype.complex64 t

  (* 64-bit signed integer N-D sparse tensor. *)
  type i64 = Int64.int t

  (* Boolean pattern N-D sparse tensor. *)
  type bool_t = bool t

  (* Exact arbitrary-precision `IntInf.int` N-D sparse tensor. *)
  type z_t = IntInf.int t

  (* Canonical exact `Rational.t` N-D sparse tensor. *)
  type q_t = Rational.t t

  (* ---- Construction & Conversion ---- *)

  (* `empty dt shape` constructs an empty COO sparse tensor of dtype `dt` and shape `shape`.

     Raises: `SparseError.SparseError` if any extent is negative or `shape` exceeds `SparseLimits.default`. *)
  val empty : 'a TensorDtype.dtype -> int list -> 'a t

  (* `fromEntries dt {shape, entries}` builds a canonical COO tensor summing duplicate coordinates.

     Explicit structural zeros in `entries` are preserved.

     Raises: `SparseError.SparseError` on invalid shape, out-of-bounds coordinates, or limit violation. *)
  val fromEntries : 'a TensorDtype.dtype -> {shape : int list, entries : (int list * 'a) list} -> 'a t

  (* `fromEntriesWithLimits lim dt spec` builds a canonical COO tensor enforcing resource limits `lim`.

     Raises: `SparseError.SparseError` if `lim`, shape, or coordinate bounds are violated. *)
  val fromEntriesWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {shape : int list, entries : (int list * 'a) list} -> 'a t

  (* `fromCoords dt {shape, coords, values}` constructs a COO tensor from per-axis coordinate vectors.

     Raises: `SparseError.SparseError` if vector lengths disagree, indices are out of bounds, or `SparseLimits.default` is exceeded. *)
  val fromCoords : 'a TensorDtype.dtype -> {shape : int list, coords : int vector list, values : 'a vector} -> 'a t

  (* `fromCoordsWithLimits lim dt spec` constructs a COO tensor enforcing resource limits `lim`.

     Raises: `SparseError.SparseError` if limits, lengths, or coordinate bounds are violated. *)
  val fromCoordsWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {shape : int list, coords : int vector list, values : 'a vector} -> 'a t

  (* `fromTensor {tol} t` builds a canonical COO tensor from dense `t`, keeping `|v| > tol` (or `<> 0` for exact/int/bool).

     Raises: `SparseError.SparseError` (`InvalidOption`, `NonFiniteInput`, or `LimitExceeded`). *)
  val fromTensor : {tol : real} -> 'a Tensor.t -> 'a t

  (* `toTensor t` materializes sparse `t` as a dense `Tensor.t`.

     Raises: `SparseError.SparseError` (`LimitExceeded`) if dense size exceeds `#maxDenseBytes SparseLimits.default`. *)
  val toTensor : 'a t -> 'a Tensor.t

  (* `toTensorWithLimits lim t` materializes sparse `t` as a dense `Tensor.t` enforcing limits `lim`.

     Raises: `SparseError.SparseError` (`LimitExceeded`) if dense size exceeds `#maxDenseBytes lim`. *)
  val toTensorWithLimits : SparseLimits.t -> 'a t -> 'a Tensor.t

  (* `toCoo t` converts `t` to COO format (O(1) if already COO). *)
  val toCoo : 'a t -> 'a t

  (* `toCsf modeOrder t` converts `t` to canonical Compressed Sparse Fiber format ordered by `modeOrder`.

     Raises: `SparseError.SparseError` (`InvalidOption`) if `modeOrder` is not a permutation of `0 .. rank t - 1`. *)
  val toCsf : int list -> 'a t -> 'a t

  (* ---- Queries, Structural Inspection & Explicit Zeros ---- *)

  (* `rank t` returns the number of tensor modes (`List.length (shape t)`). *)
  val rank : 'a t -> int

  (* `shape t` returns the dimension extents of `t` (`[]` for rank-0 scalars). *)
  val shape : 'a t -> int list

  (* `nnz t` returns the number of stored entries in `t` (including explicit structural zeros). *)
  val nnz : 'a t -> int

  (* `dtype t` returns the `TensorDtype.dtype` witness of `t`. *)
  val dtype : 'a t -> 'a TensorDtype.dtype

  (* `format t` returns the current storage format (`Coo` or `Csf modeOrder`) of `t`. *)
  val format : 'a t -> format

  (* `coords t` returns per-axis coordinate vectors of length `nnz t`. *)
  val coords : 'a t -> int vector list

  (* `values t` returns the stored values of `t` as an `'a vector` aligned with `coords t`. *)
  val values : 'a t -> 'a vector

  (* `valuesReal t` returns stored values of an `f64` tensor as an unboxed `RealVector.vector`.

     Raises: `SparseError.SparseError` (`InvalidDtype`) if `t` is not `F64`. *)
  val valuesReal : f64 -> RealVector.vector

  (* `sub (t, idx)` returns the logical entry `T[idx]` (summing duplicates or returning zero if absent).

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `IndexOutOfBounds`) if `idx` is invalid. *)
  val sub : 'a t * int list -> 'a

  (* `canonicalize t` sorts coordinates lexicographically and sums duplicates while preserving explicit zeros. *)
  val canonicalize : 'a t -> 'a t

  (* `eliminateZeros t` removes stored entries equal to `zero` while preserving tensor format. *)
  val eliminateZeros : 'a t -> 'a t

  (* `prune {tol} t` removes stored entries with `|v| <= tol` while preserving tensor format.

     Raises: `SparseError.SparseError` (`InvalidOption`) if `tol` is negative or non-finite. *)
  val prune : {tol : real} -> 'a t -> 'a t

  (* `cast dt t` converts stored entries of `t` to dtype `dt` while preserving shape, format, and coordinates. *)
  val cast : 'b TensorDtype.dtype -> 'a t -> 'b t

  (* ---- Structural Transformations, Matricization & Tensor Algebra ---- *)

  (* `slice (t, items)` slices `t` using NumPy-style `Tensor.slice_item` descriptors.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `IndexOutOfBounds`, `InvalidOption`, or `LimitExceeded`). *)
  val slice : 'a t * Tensor.slice_item list -> 'a t

  (* `permute (t, axes)` reorders the modes of `t` according to permutation `axes`.

     Raises: `SparseError.SparseError` (`InvalidOption`) if `axes` is not a permutation of `0 .. rank t - 1`. *)
  val permute : 'a t * int list -> 'a t

  (* `unfold mode t` matricizes `t` along `mode` into a canonical CSR `SparseMat.t`.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidOption`, or `LimitExceeded`). *)
  val unfold : int -> 'a t -> 'a SparseMat.t

  (* `fold {mode, shape} mat` folds a mode-`mode` matricized sparse matrix back into a canonical COO tensor.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidOption`, or `LimitExceeded`). *)
  val fold : {mode : int, shape : int list} -> 'a SparseMat.t -> 'a t

  (* `add (a, b)` computes sparse `a + b` preserving explicit zeros at the union of coordinate patterns.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidDtype`, or `LimitExceeded`). *)
  val add : 'a t * 'a t -> 'a t

  (* `scale (alpha, t)` multiplies all stored entries of `t` by scalar `alpha` preserving format and pattern. *)
  val scale : 'a * 'a t -> 'a t

  (* `hadamard (a, b)` computes the elementwise product `a .* b` over the intersection of coordinate patterns.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `InvalidDtype`). *)
  val hadamard : 'a t * 'a t -> 'a t

  (* `ttv {mode} (t, v)` contracts `t` along `mode` with 1-D `Tensor.t` `v`, reducing rank by 1.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidOption`, or `InvalidDtype`). *)
  val ttv : {mode : int} -> 'a t * 'a Tensor.t -> 'a t

  (* `ttm {mode} (t, u)` contracts `t` along `mode` with dense `[J, I_mode]` matrix `u`.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidOption`, `InvalidDtype`, or `LimitExceeded`). *)
  val ttm : {mode : int} -> 'a t * 'a Tensor.t -> 'a t

  (* `mttkrp {mode} (t, factors)` computes the mode-`mode` MTTKRP using CSF fiber product caching when `format = Csf _`.

     `factors` has length `rank t`, where entry `mode` is ignored and each `k <> mode` has shape `[dim_k, R]`.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidOption`, or `InvalidDtype`). *)
  val mttkrp : {mode : int} -> 'a t * 'a Tensor.t list -> 'a Tensor.t

  (* `contract {axesA, axesB} (a, b)` contracts sparse `a` along `axesA` with sparse `b` along `axesB`.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidOption`, `InvalidDtype`, or `LimitExceeded`). *)
  val contract : {axesA : int list, axesB : int list} -> 'a t * 'a t -> 'a t

  (* `contractDense {axesA, axesB} (a, b)` contracts sparse `a` along `axesA` with dense `b` along `axesB`.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidOption`, `InvalidDtype`, or `LimitExceeded`). *)
  val contractDense : {axesA : int list, axesB : int list} -> 'a t * 'a Tensor.t -> 'a Tensor.t

  (* `normFro t` computes the overflow-safe Frobenius norm `||t||_F` (summing any duplicate coordinates first). *)
  val normFro : 'a t -> real
end
