(* Streaming NIST Matrix Market (`.mtx`) reader and writer with O(1) header
   inspection, pre-allocation resource limits (`maxFormatBytes`, `maxDim`,
   `maxNnz`, `maxDenseBytes`), symmetry validation, and explicit zero
   preservation.

   External equivalents: SciPy mmread and mmwrite, NIST Matrix Market format,
   R Matrix readMM and writeMM, Julia MatrixMarket.

   Area: Mathematics, time, and finance *)
signature SPARSE_MTX =
sig
  (* Matrix Market data organization format. *)
  datatype mtx_format =
      Coordinate  (* Sparse coordinate triplet format (`i j val`). *)
    | Array       (* Dense column-major array format. *)

  (* Matrix Market scalar value field type. *)
  datatype mtx_field =
      RealField     (* Floating-point real values (`F64`). *)
    | ComplexField  (* Floating-point complex pairs `re im` (`C128`). *)
    | IntegerField  (* Signed integer values (`I64`). *)
    | PatternField  (* Structural nonzero pattern without numeric values (`Bool`). *)

  (* Matrix Market matrix symmetry qualifier. *)
  datatype mtx_symmetry =
      General        (* General rectangular or unsymmetric square matrix. *)
    | Symmetric      (* Square symmetric matrix (`A[i, j] = A[j, i]`), lower triangle stored. *)
    | SkewSymmetric  (* Square skew-symmetric matrix (`A[i, j] = -A[j, i]`), strictly lower triangle stored. *)
    | Hermitian      (* Square Hermitian complex matrix (`A[i, j] = conj(A[j, i])`), lower triangle stored. *)

  (* Parsed Matrix Market banner, comment lines, and dimension metadata. *)
  type header = {
    format : mtx_format,      (* Coordinate or Array layout. *)
    field : mtx_field,        (* Scalar value field kind. *)
    symmetry : mtx_symmetry,  (* Symmetry qualifier. *)
    rows : int,               (* Number of matrix rows. *)
    cols : int,               (* Number of matrix columns. *)
    nnz : int,                (* Stored entry count (or `rows * cols` for general Array). *)
    comments : string list    (* Header `%` comment lines following the banner. *)
  }

  (* `inspectSource lim src` streams the Matrix Market banner and size line in O(1) entry memory.

     Enforces `maxFormatBytes`, `maxDim`, `maxNnz`, and for `Array` format checks
     `rows * cols <= maxNnz` and `rows * cols <= maxDenseBytes` without allocating matrix arrays.

     Raises: `SparseError.SparseError` (`LimitExceeded`, `InvalidFormat`, or `NotSquare`). *)
  val inspectSource : SparseError.limits -> ByteSource.source -> header

  (* `readSource lim {expandSymmetry} src` streams a Matrix Market source into `header * DynSparse.t`.

     Preserves explicit structural zeros, enforces square shape and lower-triangle
     entries (`row >= col`) for symmetric/skew-symmetric/Hermitian inputs, enforces
     `2 * nnz <= maxNnz` when `expandSymmetry = true`, checks skew-symmetric zero diagonal
     and Hermitian real diagonal, and rejects `NaN`/`+/-Inf` with `NonFiniteInput`.

     Raises: `SparseError.SparseError` (`LimitExceeded`, `InvalidFormat`, `IndexOutOfBounds`,
     `NotSquare`, or `NonFiniteInput`). *)
  val readSource : SparseError.limits -> {expandSymmetry : bool} -> ByteSource.source -> header * DynSparse.t

  (* `readFile lim {expandSymmetry} path` reads a Matrix Market `.mtx` file enforcing limits `lim`.

     Raises: `SparseError.SparseError` or `IO.Io` on file, format, limit, or non-finite value errors. *)
  val readFile : SparseError.limits -> {expandSymmetry : bool} -> string -> header * DynSparse.t

  (* `writeSink {symmetry, comments} (sink, dyn)` writes `dyn` in Matrix Market coordinate format to `sink`.

     Validates square shape and symmetry/skew-symmetry/Hermitian consistency when
     `symmetry <> General` and emits only the lower triangle (`row >= col`).

     Raises: `SparseError.SparseError` (`InvalidDtype`, `InvalidOption`, `NotSquare`,
     `NotSymmetric`, `NotHermitian`, or `NonFiniteInput`). *)
  val writeSink : {symmetry : mtx_symmetry, comments : string list} -> ByteSink.sink * DynSparse.t -> unit

  (* `writeFile {symmetry, comments} (path, dyn)` atomically writes `dyn` in Matrix Market format to `path`.

     Raises: `SparseError.SparseError` or `IO.Io` on write, dtype, symmetry, or non-finite errors. *)
  val writeFile : {symmetry : mtx_symmetry, comments : string list} -> string * DynSparse.t -> unit
end
