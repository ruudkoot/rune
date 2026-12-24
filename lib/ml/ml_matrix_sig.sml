(* Design matrix abstraction (`Tensor.f64` dense or `SparseLinAlg.csr_mat`
   sparse), dataset/label/target/weight validators, and row indexing utilities.

   Area: Machine learning, NLP, and vision *)
signature ML_MATRIX =
sig
  (* Unified feature design matrix accepting dense tensors or sparse CSR matrices. *)
  datatype design =
      Dense of Tensor.f64            (* Dense `[nSamples, nFeatures]` `Tensor.f64` matrix. *)
    | Sparse of SparseLinAlg.csr_mat (* Sparse `[nSamples, nFeatures]` CSR matrix. *)

  (* `nSamples d` returns the sample count (row count) of design matrix `d`.

     Raises: `MlError.MlError` if dense `d` is not rank-2. *)
  val nSamples : design -> int

  (* `nFeatures d` returns the feature count (column count) of design matrix `d`.

     Raises: `MlError.MlError` if dense `d` is not rank-2. *)
  val nFeatures : design -> int

  (* `toDense d` returns `d` as a contiguous `[nSamples, nFeatures]` `Tensor.f64`.

     Raises: `MlError.MlError` if dense `d` is not rank-2 or sparse `d` exceeds limits. *)
  val toDense : design -> Tensor.f64

  (* `validateDense2d {allowNaN} x` verifies `x` is non-empty 2-D `Tensor.f64`, within resource limits, and finite (allowing `NaN` only if `allowNaN`).

     Raises: `MlError.MlError` (`ShapeMismatch`, `EmptyData`, `LimitExceeded`, or `NonFiniteInput`). *)
  val validateDense2d : {allowNaN : bool} -> Tensor.f64 -> int * int

  (* `validateSparse a` verifies `a` is non-empty, within resource limits, and has finite entries.

     Raises: `MlError.MlError` (`EmptyData`, `LimitExceeded`, or `NonFiniteInput`). *)
  val validateSparse : SparseLinAlg.csr_mat -> int * int

  (* `validateLabels (n, y)` verifies `y` is 1-D `Tensor.i64` of length `n > 0` and returns sorted unique `classes` and `counts`.

     Raises: `MlError.MlError` (`ShapeMismatch`, `EmptyData`, or `LimitExceeded`). *)
  val validateLabels : int * Tensor.i64 -> {classes : Tensor.i64, counts : Tensor.i64}

  (* `validateTarget1d (n, y)` verifies `y` is finite 1-D `Tensor.f64` of length `n > 0`.

     Raises: `MlError.MlError` (`ShapeMismatch`, `EmptyData`, or `NonFiniteInput`). *)
  val validateTarget1d : int * Tensor.f64 -> unit

  (* `validateTarget2d (n, y)` verifies `y` is finite 2-D `[n, t]` `Tensor.f64` with `n > 0`, `t > 0`, returning `t`.

     Raises: `MlError.MlError` (`ShapeMismatch`, `EmptyData`, `LimitExceeded`, or `NonFiniteInput`). *)
  val validateTarget2d : int * Tensor.f64 -> int

  (* `validateWeights (n, wOpt)` validates optional 1-D non-negative finite weights of length `n` with positive sum, defaulting to ones.

     Raises: `MlError.MlError` (`EmptyData`, `ShapeMismatch`, `NonFiniteInput`, or `InvalidInput`). *)
  val validateWeights : int * Tensor.f64 option -> Tensor.f64

  (* `takeRows (x, idx)` gathers rows of 2-D `Tensor.f64` `x` at 1-D `Tensor.i64` indices `idx`.

     Raises: `MlError.MlError` (`ShapeMismatch` or `InvalidInput`). *)
  val takeRows : Tensor.f64 * Tensor.i64 -> Tensor.f64

  (* `takeRowsDesign (d, idx)` gathers rows of design matrix `d` at 1-D `Tensor.i64` indices `idx`.

     Raises: `MlError.MlError` (`ShapeMismatch` or `InvalidInput`). *)
  val takeRowsDesign : design * Tensor.i64 -> design

  (* `takeLabels (y, idx)` gathers elements of 1-D `Tensor.i64` `y` at 1-D `Tensor.i64` indices `idx`.

     Raises: `MlError.MlError` (`ShapeMismatch` or `InvalidInput`). *)
  val takeLabels : Tensor.i64 * Tensor.i64 -> Tensor.i64

  (* `takeTargets (y, idx)` gathers elements or rows along axis 0 of 1-D or 2-D `Tensor.f64` `y` at `idx`.

     Raises: `MlError.MlError` (`ShapeMismatch` or `InvalidInput`). *)
  val takeTargets : Tensor.f64 * Tensor.i64 -> Tensor.f64
end
