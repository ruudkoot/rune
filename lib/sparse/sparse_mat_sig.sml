(* Witness-typed multi-format 2-D sparse matrices (`CSR`, `CSC`, `COO`, `BSR`,
   `BSC`, `DIA`) supporting all 17 built-in and open boxed `TensorDtype`s,
   explicit structural zero preservation, Gustavson SpGEMM, SpADD, SpMV/SpMM,
   Kronecker products, slicing, and matrix norms.

   External equivalents: SciPy scipy.sparse (`csr_array`, `csc_array`,
   `coo_array`, `bsr_array`, `dia_array`), Eigen `SparseMatrix`, Julia
   SparseArrays.SparseMatrixCSC.

   Area: Mathematics, time, and finance *)
signature SPARSE_MAT =
sig
  (* Immutable 2-D sparse storage format tag. *)
  datatype format =
      Csr               (* Compressed Sparse Row layout (`rowPtr`, `colIdx`). *)
    | Csc               (* Compressed Sparse Column layout (`colPtr`, `rowIdx`). *)
    | Coo               (* Coordinate triplet layout (`cooRows`, `cooCols`). *)
    | Bsr of int * int  (* Block Sparse Row layout with `(blockRows, blockCols)` tiles. *)
    | Bsc of int * int  (* Block Sparse Column layout with `(blockRows, blockCols)` tiles. *)
    | Dia               (* Diagonal storage layout (`diaOffsets`, `diaData`). *)

  (* Immutable witness-typed 2-D sparse matrix of element type `'a`. *)
  type 'a t

  (* 64-bit IEEE binary64 sparse matrix backed by unboxed `RealVector`. *)
  type f64 = real t

  (* 32-bit IEEE binary32 sparse matrix backed by packed little-endian bytes. *)
  type f32 = Real32.real t

  (* 128-bit double-precision complex sparse matrix backed by interleaved `RealVector`. *)
  type c128 = TensorDtype.complex128 t

  (* 64-bit single-precision complex sparse matrix backed by packed little-endian bytes. *)
  type c64 = TensorDtype.complex64 t

  (* 64-bit signed integer sparse matrix. *)
  type i64 = Int64.int t

  (* Boolean pattern sparse matrix. *)
  type bool_t = bool t

  (* Exact arbitrary-precision `IntInf.int` sparse matrix. *)
  type z_t = IntInf.int t

  (* Canonical exact `Rational.t` sparse matrix. *)
  type q_t = Rational.t t

  (* ---- Construction & Conversion ---- *)

  (* `empty dt (rows, cols)` constructs an empty `rows x cols` CSR sparse matrix of dtype `dt`.

     Raises: `SparseError.SparseError` if `rows < 0`, `cols < 0`, or dimensions exceed `SparseLimits.default`. *)
  val empty : 'a TensorDtype.dtype -> int * int -> 'a t

  (* `eye dt n` constructs an `n x n` sparse identity matrix in CSR format.

     Raises: `SparseError.SparseError` if `n < 0`, exceeds `SparseLimits.default`, or `dt` has no identity `1`. *)
  val eye : 'a TensorDtype.dtype -> int -> 'a t

  (* `diags dt {shape, offsets, diags}` constructs a sparse DIA matrix from 1-D diagonal tensors.

     Positive offsets select superdiagonals (`c - r > 0`) and negative offsets select subdiagonals.

     Raises: `SparseError.SparseError` if shapes, offsets, or diagonal lengths are invalid. *)
  val diags : 'a TensorDtype.dtype -> {shape : int * int, offsets : int vector, diags : 'a Tensor.t list} -> 'a t

  (* `fromTriplets dt {rows, cols, entries}` builds a canonical CSR matrix summing duplicate coordinates.

     Explicit structural zeros in `entries` are preserved.

     Raises: `SparseError.SparseError` if dimensions or indices are out of bounds or exceed `SparseLimits.default`. *)
  val fromTriplets : 'a TensorDtype.dtype -> {rows : int, cols : int, entries : (int * int * 'a) list} -> 'a t

  (* `fromTripletsWithLimits lim dt spec` builds a canonical CSR matrix enforcing resource limits `lim`.

     Raises: `SparseError.SparseError` if limits, dimensions, or indices are violated. *)
  val fromTripletsWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {rows : int, cols : int, entries : (int * int * 'a) list} -> 'a t

  (* `fromCoo dt {rows, cols, rowIdx, colIdx, values}` builds an immutable COO matrix preserving entries.

     Raises: `SparseError.SparseError` if vector lengths disagree or indices are out of bounds. *)
  val fromCoo : 'a TensorDtype.dtype -> {rows : int, cols : int, rowIdx : int vector, colIdx : int vector, values : 'a vector} -> 'a t

  (* `fromCooWithLimits lim dt spec` builds a COO matrix enforcing resource limits `lim`.

     Raises: `SparseError.SparseError` if limits, lengths, or indices are violated. *)
  val fromCooWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {rows : int, cols : int, rowIdx : int vector, colIdx : int vector, values : 'a vector} -> 'a t

  (* `fromCsr dt {rows, cols, rowPtr, colIdx, values}` validates raw CSR arrays and wraps them.

     Raises: `SparseError.SparseError` if pointers are non-monotonic, indices are out of bounds, or lengths disagree. *)
  val fromCsr : 'a TensorDtype.dtype -> {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : 'a vector} -> 'a t

  (* `fromCsrWithLimits lim dt spec` builds a validated CSR matrix enforcing resource limits `lim`.

     Raises: `SparseError.SparseError` if limits or CSR invariants are violated. *)
  val fromCsrWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : 'a vector} -> 'a t

  (* `fromCsrReal {rows, cols, rowPtr, colIdx, values}` builds an `f64` CSR matrix in O(1) over unboxed `RealVector`.

     Raises: `SparseError.SparseError` if CSR invariants or `SparseLimits.default` are violated. *)
  val fromCsrReal : {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : RealVector.vector} -> f64

  (* `fromCsc dt {rows, cols, colPtr, rowIdx, values}` validates raw CSC arrays and wraps them.

     Raises: `SparseError.SparseError` if pointers are non-monotonic, indices are out of bounds, or lengths disagree. *)
  val fromCsc : 'a TensorDtype.dtype -> {rows : int, cols : int, colPtr : int vector, rowIdx : int vector, values : 'a vector} -> 'a t

  (* `fromCscWithLimits lim dt spec` builds a validated CSC matrix enforcing resource limits `lim`.

     Raises: `SparseError.SparseError` if limits or CSC invariants are violated. *)
  val fromCscWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {rows : int, cols : int, colPtr : int vector, rowIdx : int vector, values : 'a vector} -> 'a t

  (* `fromCscReal {rows, cols, colPtr, rowIdx, values}` builds an `f64` CSC matrix in O(1) over unboxed `RealVector`.

     Raises: `SparseError.SparseError` if CSC invariants or `SparseLimits.default` are violated. *)
  val fromCscReal : {rows : int, cols : int, colPtr : int vector, rowIdx : int vector, values : RealVector.vector} -> f64

  (* `fromBsr dt {rows, cols, blockShape, blockPtr, blockIdx, blocks}` builds a validated BSR matrix.

     Raises: `SparseError.SparseError` if block dimensions do not divide `(rows, cols)` or pointers/blocks are invalid. *)
  val fromBsr : 'a TensorDtype.dtype -> {rows : int, cols : int, blockShape : int * int, blockPtr : int vector, blockIdx : int vector, blocks : 'a Tensor.t} -> 'a t

  (* `fromBsrWithLimits lim dt spec` builds a validated BSR matrix enforcing resource limits `lim`.

     Raises: `SparseError.SparseError` if limits or BSR invariants are violated. *)
  val fromBsrWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> {rows : int, cols : int, blockShape : int * int, blockPtr : int vector, blockIdx : int vector, blocks : 'a Tensor.t} -> 'a t

  (* `fromBsc dt {rows, cols, blockShape, blockPtr, blockIdx, blocks}` builds a validated BSC matrix.

     Raises: `SparseError.SparseError` if block dimensions do not divide `(rows, cols)` or pointers/blocks are invalid. *)
  val fromBsc : 'a TensorDtype.dtype -> {rows : int, cols : int, blockShape : int * int, blockPtr : int vector, blockIdx : int vector, blocks : 'a Tensor.t} -> 'a t

  (* `fromDia dt {rows, cols, offsets, diags}` constructs a validated DIA matrix from raw diagonal arrays.

     Raises: `SparseError.SparseError` if `diags` is not rank-2 `[numDiags, L]` or offsets are invalid or duplicated. *)
  val fromDia : 'a TensorDtype.dtype -> {rows : int, cols : int, offsets : int vector, diags : 'a Tensor.t} -> 'a t

  (* `fromTensor {tol} t` builds a CSR matrix from rank-2 dense `t`, keeping entries with `|v| > tol` (or `<> 0` for exact/int/bool).

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidOption`, or `NonFiniteInput`). *)
  val fromTensor : {tol : real} -> 'a Tensor.t -> 'a t

  (* `toTensor a` materializes sparse `a` as a dense `[rows a, cols a]` `Tensor.t`.

     Raises: `SparseError.SparseError` (`LimitExceeded`) if dense size exceeds `#maxDenseBytes SparseLimits.default`. *)
  val toTensor : 'a t -> 'a Tensor.t

  (* `toTensorWithLimits lim a` materializes sparse `a` as a dense `Tensor.t` enforcing limits `lim`.

     Raises: `SparseError.SparseError` (`LimitExceeded`) if dense size exceeds `maxDenseBytes`. *)
  val toTensorWithLimits : SparseLimits.t -> 'a t -> 'a Tensor.t

  (* `toCsr a` converts `a` to canonical CSR format (O(1) if already canonical CSR). *)
  val toCsr : 'a t -> 'a t

  (* `toCsc a` converts `a` to canonical CSC format (O(1) if already canonical CSC). *)
  val toCsc : 'a t -> 'a t

  (* `toCoo a` converts `a` to COO format (O(1) if already COO). *)
  val toCoo : 'a t -> 'a t

  (* `toBsr blockShape a` converts `a` to BSR format with tile size `blockShape`.

     Raises: `SparseError.SparseError` if `blockShape` is invalid or does not divide `shape a`. *)
  val toBsr : int * int -> 'a t -> 'a t

  (* `toBsc blockShape a` converts `a` to BSC format with tile size `blockShape`.

     Raises: `SparseError.SparseError` if `blockShape` is invalid or does not divide `shape a`. *)
  val toBsc : int * int -> 'a t -> 'a t

  (* `toDia a` converts `a` to DIA format storing distinct populated diagonals. *)
  val toDia : 'a t -> 'a t

  (* `convert fmt a` converts `a` to target format `fmt`. *)
  val convert : format -> 'a t -> 'a t

  (* `cast dt a` converts all stored entries of `a` to dtype `dt` while preserving format and sparsity pattern. *)
  val cast : 'b TensorDtype.dtype -> 'a t -> 'b t

  (* ---- Queries, Structural Inspection & Explicit Zeros ---- *)

  (* `dtype a` returns the `TensorDtype.dtype` witness of `a`. *)
  val dtype : 'a t -> 'a TensorDtype.dtype

  (* `format a` returns the current storage format of `a`. *)
  val format : 'a t -> format

  (* `rows a` returns the number of rows of `a`. *)
  val rows : 'a t -> int

  (* `cols a` returns the number of columns of `a`. *)
  val cols : 'a t -> int

  (* `shape a` returns `(rows a, cols a)`. *)
  val shape : 'a t -> int * int

  (* `nnz a` returns the number of stored entries in `a` (including explicit zeros). *)
  val nnz : 'a t -> int

  (* `density a` returns `real (nnz a) / real (rows a * cols a)`, or `0.0` for empty shapes. *)
  val density : 'a t -> real

  (* `isCanonical a` returns `true` iff `a` has sorted indices without duplicate coordinates. *)
  val isCanonical : 'a t -> bool

  (* `isStructurallySymmetric a` returns `true` iff `a` is square and `A` and `A^T` share identical positions. *)
  val isStructurallySymmetric : 'a t -> bool

  (* `isSymmetric {tol} a` returns `true` iff `a` is square and `|A[i, j] - A[j, i]| <= tol` everywhere. *)
  val isSymmetric : {tol : real} -> 'a t -> bool

  (* `isHermitian {tol} a` returns `true` iff `a` is square and `|A[i, j] - conj(A[j, i])| <= tol` everywhere. *)
  val isHermitian : {tol : real} -> 'a t -> bool

  (* `rowPtr a` returns the CSR row pointer vector of length `rows a + 1`.

     Raises: `SparseError.SparseError` (`InvalidFormat`) if `a` is not in `Csr` format. *)
  val rowPtr : 'a t -> int vector

  (* `colIdx a` returns the CSR column index vector of length `nnz a`.

     Raises: `SparseError.SparseError` (`InvalidFormat`) if `a` is not in `Csr` format. *)
  val colIdx : 'a t -> int vector

  (* `colPtr a` returns the CSC column pointer vector of length `cols a + 1`.

     Raises: `SparseError.SparseError` (`InvalidFormat`) if `a` is not in `Csc` format. *)
  val colPtr : 'a t -> int vector

  (* `rowIdx a` returns the CSC row index vector of length `nnz a`.

     Raises: `SparseError.SparseError` (`InvalidFormat`) if `a` is not in `Csc` format. *)
  val rowIdx : 'a t -> int vector

  (* `cooRows a` returns the COO row index vector of length `nnz a`.

     Raises: `SparseError.SparseError` (`InvalidFormat`) if `a` is not in `Coo` format. *)
  val cooRows : 'a t -> int vector

  (* `cooCols a` returns the COO column index vector of length `nnz a`.

     Raises: `SparseError.SparseError` (`InvalidFormat`) if `a` is not in `Coo` format. *)
  val cooCols : 'a t -> int vector

  (* `blockPtr a` returns the BSR/BSC block pointer vector.

     Raises: `SparseError.SparseError` (`InvalidFormat`) if `a` is not in `Bsr` or `Bsc` format. *)
  val blockPtr : 'a t -> int vector

  (* `blockIdx a` returns the BSR/BSC minor block index vector.

     Raises: `SparseError.SparseError` (`InvalidFormat`) if `a` is not in `Bsr` or `Bsc` format. *)
  val blockIdx : 'a t -> int vector

  (* `blocks a` returns the rank-3 `[nblocks, br, bc]` block data tensor of a BSR/BSC matrix.

     Raises: `SparseError.SparseError` (`InvalidFormat`) if `a` is not in `Bsr` or `Bsc` format. *)
  val blocks : 'a t -> 'a Tensor.t

  (* `blockShape a` returns `SOME (br, bc)` for BSR/BSC matrices, else `NONE`. *)
  val blockShape : 'a t -> (int * int) option

  (* `diaOffsets a` returns the DIA diagonal offset vector.

     Raises: `SparseError.SparseError` (`InvalidFormat`) if `a` is not in `Dia` format. *)
  val diaOffsets : 'a t -> int vector

  (* `diaData a` returns the rank-2 `[numDiags, L]` diagonal values tensor of a DIA matrix.

     Raises: `SparseError.SparseError` (`InvalidFormat`) if `a` is not in `Dia` format. *)
  val diaData : 'a t -> 'a Tensor.t

  (* `valuesReal a` returns raw stored values in `a`'s current format as an unboxed `RealVector.vector`.

     Raises: `SparseError.SparseError` (`InvalidDtype`) if `a` is not `F64`. *)
  val valuesReal : f64 -> RealVector.vector

  (* `values a` returns raw stored values in `a`'s current format as an `'a vector`. *)
  val values : 'a t -> 'a vector

  (* `sub (a, r, c)` returns the logical entry `A[r, c]` across any format (or zero if absent).

     Raises: `SparseError.SparseError` (`IndexOutOfBounds`) if `r` or `c` is out of range. *)
  val sub : 'a t * int * int -> 'a

  (* `rowEntries (a, r)` returns the stored `(col, val)` pairs of row `r` in ascending column order.

     Raises: `SparseError.SparseError` (`IndexOutOfBounds`) if `r` is out of range. *)
  val rowEntries : 'a t * int -> (int * 'a) list

  (* `colEntries (a, c)` returns the stored `(row, val)` pairs of column `c` in ascending row order.

     Raises: `SparseError.SparseError` (`IndexOutOfBounds`) if `c` is out of range. *)
  val colEntries : 'a t * int -> (int * 'a) list

  (* `diag k a` extracts the `k`-th diagonal of `a` as a 1-D `'a Tensor.t`. *)
  val diag : int -> 'a t -> 'a Tensor.t

  (* `canonicalize a` sorts indices and sums duplicate coordinates while preserving explicit zeros. *)
  val canonicalize : 'a t -> 'a t

  (* `sumDuplicates a` sums duplicate entries in `a` while preserving explicit zeros. *)
  val sumDuplicates : 'a t -> 'a t

  (* `eliminateZeros a` strips stored entries equal to `zero` in `a`'s current format. *)
  val eliminateZeros : 'a t -> 'a t

  (* `prune {tol} a` strips stored entries with `|v| <= tol`.

     Raises: `SparseError.SparseError` (`InvalidOption`) if `tol` is negative or non-finite. *)
  val prune : {tol : real} -> 'a t -> 'a t

  (* ---- Structural & Indexing Operations ---- *)

  (* `transpose a` returns `a^T` (zero-copy O(1) swap between CSR and CSC). *)
  val transpose : 'a t -> 'a t

  (* `conj a` returns the elementwise complex conjugate of `a` (no-op on real/int/bool dtypes). *)
  val conj : 'a t -> 'a t

  (* `adjoint a` returns the conjugate transpose `a^H`. *)
  val adjoint : 'a t -> 'a t

  (* `tril k a` keeps entries with `col - row <= k` (inclusive). *)
  val tril : int -> 'a t -> 'a t

  (* `triu k a` keeps entries with `col - row >= k` (inclusive). *)
  val triu : int -> 'a t -> 'a t

  (* `sliceRows (a, idxs)` constructs a matrix whose rows are rows `idxs` of `a` in order.

     Raises: `SparseError.SparseError` (`IndexOutOfBounds`) if any index is outside `[0, rows a)`. *)
  val sliceRows : 'a t * int vector -> 'a t

  (* `sliceCols (a, idxs)` constructs a matrix whose columns are columns `idxs` of `a` in order.

     Raises: `SparseError.SparseError` (`IndexOutOfBounds`) if any index is outside `[0, cols a)`. *)
  val sliceCols : 'a t * int vector -> 'a t

  (* `permute {rowPerm, colPerm} a` reorders rows and/or columns as `A[p, q]`.

     Raises: `SparseError.SparseError` (`IndexOutOfBounds`, `DimensionMismatch`, or `InvalidOption`) on invalid permutations. *)
  val permute : {rowPerm : int vector option, colPerm : int vector option} -> 'a t -> 'a t

  (* `scaleRows (a, w)` scales row `r` of `a` by `w[r]` for 1-D `Tensor.t` `w` of length `rows a`.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidDtype`, or `NonFiniteInput`). *)
  val scaleRows : 'a t * 'a Tensor.t -> 'a t

  (* `scaleCols (a, w)` scales column `c` of `a` by `w[c]` for 1-D `Tensor.t` `w` of length `cols a`.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidDtype`, or `NonFiniteInput`). *)
  val scaleCols : 'a t * 'a Tensor.t -> 'a t

  (* `colNormsSq a` returns a 1-D `[cols a]` `Tensor.f64` of squared L2 column norms. *)
  val colNormsSq : f64 -> Tensor.f64

  (* `rowNormsSq a` returns a 1-D `[rows a]` `Tensor.f64` of squared L2 row norms. *)
  val rowNormsSq : f64 -> Tensor.f64

  (* `hstack ms` horizontally concatenates matrices with equal row counts.

     Raises: `SparseError.SparseError` (`InvalidOption`, `DimensionMismatch`, or `InvalidDtype`). *)
  val hstack : 'a t list -> 'a t

  (* `vstack ms` vertically concatenates matrices with equal column counts.

     Raises: `SparseError.SparseError` (`InvalidOption`, `DimensionMismatch`, or `InvalidDtype`). *)
  val vstack : 'a t list -> 'a t

  (* `blockDiag ms` constructs the block-diagonal sparse matrix from `ms`.

     Raises: `SparseError.SparseError` (`InvalidOption` or `InvalidDtype`). *)
  val blockDiag : 'a t list -> 'a t

  (* `bmat grid` constructs a block sparse matrix from a 2-D grid of optional blocks.

     Raises: `SparseError.SparseError` (`InvalidOption`, `DimensionMismatch`, or `InvalidDtype`). *)
  val bmat : 'a t option list list -> 'a t

  (* `kron (a, b)` computes the Kronecker product `A (x) B` of shape `(ma*mb, na*nb)`.

     Raises: `SparseError.SparseError` (`InvalidDtype` or `LimitExceeded`). *)
  val kron : 'a t * 'a t -> 'a t

  (* `kronsum (a, b)` computes the Kronecker sum `A (+) B = A (x) I_nb + I_na (x) B` for square `a` and `b`.

     Raises: `SparseError.SparseError` (`NotSquare`, `InvalidDtype`, or `LimitExceeded`). *)
  val kronsum : 'a t * 'a t -> 'a t

  (* ---- Sparse Arithmetic, SpMV, SpMM, SpGEMM & Norms ---- *)

  (* `scale (alpha, a)` multiplies all stored entries of `a` by scalar `alpha` (preserving pattern). *)
  val scale : 'a * 'a t -> 'a t

  (* `neg a` negates all stored entries of `a`. *)
  val neg : 'a t -> 'a t

  (* `add (a, b)` computes sparse `A + B` preserving explicit zeros at the union of patterns.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `InvalidDtype`). *)
  val add : 'a t * 'a t -> 'a t

  (* `subMat (a, b)` computes sparse `A - B`.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `InvalidDtype`). *)
  val subMat : 'a t * 'a t -> 'a t

  (* `axpby {alpha, a, beta, b}` computes `alpha * A + beta * B` via single-pass sparse merge.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `InvalidDtype`). *)
  val axpby : {alpha : 'a, a : 'a t, beta : 'a, b : 'a t} -> 'a t

  (* `hadamard (a, b)` computes the elementwise product `A .* B` over the intersection of patterns.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `InvalidDtype`). *)
  val hadamard : 'a t * 'a t -> 'a t

  (* `matMul (a, b)` computes sparse `A * B` via Gustavson O(flops) SpGEMM.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidDtype`, or `LimitExceeded`). *)
  val matMul : 'a t * 'a t -> 'a t

  (* `matMulWithLimits lim (a, b)` computes sparse `A * B` enforcing pre-allocation limit `#maxNnz lim`.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidDtype`, or `LimitExceeded`). *)
  val matMulWithLimits : SparseLimits.t -> 'a t * 'a t -> 'a t

  (* `matVec (a, x)` computes `A * x` for 1-D `[cols a]` `Tensor.t` `x`.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `InvalidDtype`). *)
  val matVec : 'a t * 'a Tensor.t -> 'a Tensor.t

  (* `matVecT (a, y)` computes `A^T * y` for 1-D `[rows a]` `Tensor.t` `y`.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `InvalidDtype`). *)
  val matVecT : 'a t * 'a Tensor.t -> 'a Tensor.t

  (* `matVecH (a, y)` computes conjugate-transposed `A^H * y` for 1-D `[rows a]` `Tensor.t` `y`.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `InvalidDtype`). *)
  val matVecH : 'a t * 'a Tensor.t -> 'a Tensor.t

  (* `matVecReal (a, x)` computes `A * x` directly over unboxed `RealVector.vector`.

     Raises: `SparseError.SparseError` (`DimensionMismatch`). *)
  val matVecReal : f64 * RealVector.vector -> RealVector.vector

  (* `matVecTReal (a, y)` computes `A^T * y` directly over unboxed `RealVector.vector`.

     Raises: `SparseError.SparseError` (`DimensionMismatch`). *)
  val matVecTReal : f64 * RealVector.vector -> RealVector.vector

  (* `matMulDense (a, x)` computes `A * X` for 2-D `[cols a, k]` `Tensor.t` `X`.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `InvalidDtype`). *)
  val matMulDense : 'a t * 'a Tensor.t -> 'a Tensor.t

  (* `matMulDenseT (a, x)` computes `A^T * X` for 2-D `[rows a, k]` `Tensor.t` `X`.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `InvalidDtype`). *)
  val matMulDenseT : 'a t * 'a Tensor.t -> 'a Tensor.t

  (* `matMulDenseH (a, x)` computes `A^H * X` for 2-D `[rows a, k]` `Tensor.t` `X`.

     Raises: `SparseError.SparseError` (`DimensionMismatch` or `InvalidDtype`). *)
  val matMulDenseH : 'a t * 'a Tensor.t -> 'a Tensor.t

  (* `normFro a` computes the overflow-safe Frobenius norm `||A||_F`. *)
  val normFro : 'a t -> real

  (* `norm1 a` computes the maximum absolute column sum `||A||_1`. *)
  val norm1 : 'a t -> real

  (* `normInf a` computes the maximum absolute row sum `||A||_inf`. *)
  val normInf : 'a t -> real

  (* `normMax a` computes the maximum element modulus `max |A[i, j]|`. *)
  val normMax : 'a t -> real

  (* `trace a` returns the sum of diagonal entries `sum_i A[i, i]`. *)
  val trace : 'a t -> 'a
end
