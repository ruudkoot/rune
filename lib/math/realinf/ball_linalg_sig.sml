(* Certified arbitrary-precision real and complex dense linear algebra,
   eigenvalues, Cholesky/Jacobi/QR decompositions, and vector norms.

   Area: Mathematics, time, and finance

   Equivalents: FLINT `arb_mat_t`, `acb_mat_t`; PARI/GP `qfcholesky`, `qfjacobi`,
   `matqr`, `mathouseholder`, `mateigen`, `norml2`, `normlp`. *)
signature BALL_LINALG =
sig
  (* ---- Types and bounds ---- *)

  (* Certified dense matrix over `RealBall.t`. *)
  type real_mat

  (* Certified dense matrix over `ComplexBall.t`. *)
  type complex_mat

  (* Default maximum matrix dimension (`512`) to prevent quadratic/cubic DoS allocation. *)
  val maxMatrixDim : int

  (* ---- Real dense matrices ---- *)

  (* `realFromRows rows` constructs a real ball matrix from a non-empty vector of equal-length row vectors.

     Raises: `MathError.Error` with `DimensionMismatch` on empty/ragged rows or `Budget` if exceeding `maxMatrixDim`.

     Example: `realRows (realFromRows (Vector.fromList [Vector.fromList [RealBall.one, RealBall.zero]])) = 1` *)
  val realFromRows : RealBall.t vector vector -> real_mat

  (* `realFromLists rows` constructs a real ball matrix from non-empty rectangular row lists.

     Raises: `MathError.Error` with `DimensionMismatch` on empty/ragged rows or `Budget` if exceeding `maxMatrixDim`.

     Example: `realRows (realFromLists [[RealBall.one, RealBall.zero]]) = 1` *)
  val realFromLists : RealBall.t list list -> real_mat

  (* `realMat rows` constructs a real ball matrix from non-empty rectangular row lists (`realFromLists`).

     Raises: `MathError.Error` with `DimensionMismatch` on empty/ragged rows or `Budget` if exceeding `maxMatrixDim`.

     Example: `realRows (realIdentity 3) = 3 andalso realCols (realIdentity 3) = 3` *)
  val realMat : RealBall.t list list -> real_mat

  (* `realIdentity n` constructs the `n x n` exact real identity matrix. *)
  val realIdentity : int -> real_mat

  (* `realZero (m, n)` constructs the `m x n` exact zero matrix. *)
  val realZero : int * int -> real_mat

  (* `realRows a` returns the number of rows of `a`. *)
  val realRows : real_mat -> int

  (* `realCols a` returns the number of columns of `a`. *)
  val realCols : real_mat -> int

  (* `realSub (a, r, c)` returns entry `(r, c)` of `a` (0-indexed).

     Raises: `MathError.Error` with `Domain` if `(r, c)` is out of bounds. *)
  val realSub : real_mat * int * int -> RealBall.t

  (* `realToLists a` extracts the row-major entries of `a`. *)
  val realToLists : real_mat -> RealBall.t list list

  (* `realTranspose a` returns the transpose `a^T`. *)
  val realTranspose : real_mat -> real_mat

  (* `realFrobeniusNorm prec a` computes a certified enclosure of the Frobenius norm `||a||_F`. *)
  val realFrobeniusNorm : int -> real_mat -> RealBall.t

  (* `realInfNorm prec a` computes a certified enclosure of the infinity operator norm `||a||_inf`. *)
  val realInfNorm : int -> real_mat -> RealBall.t

  (* `realAdd prec (a, b)` computes `a + b`. *)
  val realAdd : int -> real_mat * real_mat -> real_mat

  (* `realSubMat prec (a, b)` computes `a - b`. *)
  val realSubMat : int -> real_mat * real_mat -> real_mat

  (* `realScale prec (s, a)` scales every entry of `a` by `s`. *)
  val realScale : int -> RealBall.t * real_mat -> real_mat

  (* `realMul prec (a, b)` computes the certified matrix product `a * b`. *)
  val realMul : int -> real_mat * real_mat -> real_mat

  (* `realPow prec (a, n)` computes `a^n` for square `a` and `n >= 0`. *)
  val realPow : int -> real_mat * int -> real_mat

  (* `realTrace prec a` computes the trace of square matrix `a`. *)
  val realTrace : int -> real_mat -> RealBall.t

  (* `realLu prec a` computes partial-pivot `P * a = L * U`, or `NONE` if a pivot cannot be proven nonzero. *)
  val realLu : int -> real_mat -> {perm : int list, l : real_mat, u : real_mat, sign : int} option

  (* `realSolve prec (a, b)` solves `a * X = b` via Rump's verified Krawczyk residual refinement, or `NONE`. *)
  val realSolve : int -> real_mat * real_mat -> real_mat option

  (* `realInv prec a` computes the verified inverse `a^(-1)`, or `NONE` if nonsingularity cannot be certified. *)
  val realInv : int -> real_mat -> real_mat option

  (* `realDet prec a` computes a certified enclosure of `det(a)`. *)
  val realDet : int -> real_mat -> RealBall.t

  (* `realCharPoly prec a` computes the characteristic polynomial `det(x * I - a)` as a `BallSeries.real_series`. *)
  val realCharPoly : int -> real_mat -> BallSeries.real_series

  (* `realQr prec a` computes certified Householder factorization `a = Q * R`. *)
  val realQr : int -> real_mat -> {q : real_mat, r : real_mat}

  (* `realCholesky prec a` computes lower-triangular `L` with `a = L * L^T`, or `NONE` if not provably SPD. *)
  val realCholesky : int -> real_mat -> real_mat option

  (* `realExpMat prec a` computes the certified matrix exponential `exp(a)` via scaling and squaring. *)
  val realExpMat : int -> real_mat -> real_mat

  (* `realEigenvaluesSym prec a` computes certified enclosures of all eigenvalues of symmetric matrix `a`. *)
  val realEigenvaluesSym : int -> real_mat -> RealBall.t list

  (* ---- Complex dense matrices ---- *)

  (* `complexFromRows rows` constructs a complex ball matrix from a non-empty vector of equal-length row vectors.

     Raises: `MathError.Error` with `DimensionMismatch` on empty/ragged rows or `Budget` if exceeding `maxMatrixDim`. *)
  val complexFromRows : ComplexBall.t vector vector -> complex_mat

  (* `complexFromLists rows` constructs a complex ball matrix from non-empty rectangular row lists. *)
  val complexFromLists : ComplexBall.t list list -> complex_mat

  (* `complexMat rows` constructs a complex ball matrix from non-empty rectangular row lists (`complexFromLists`). *)
  val complexMat : ComplexBall.t list list -> complex_mat

  (* `complexIdentity n` constructs the `n x n` exact complex identity matrix. *)
  val complexIdentity : int -> complex_mat

  (* `complexZero (m, n)` constructs the `m x n` exact complex zero matrix. *)
  val complexZero : int * int -> complex_mat

  (* `complexRows a` returns the number of rows of `a`. *)
  val complexRows : complex_mat -> int

  (* `complexCols a` returns the number of columns of `a`. *)
  val complexCols : complex_mat -> int

  (* `complexSub (a, r, c)` returns entry `(r, c)` of `a` (0-indexed). *)
  val complexSub : complex_mat * int * int -> ComplexBall.t

  (* `complexToLists a` extracts the row-major entries of `a`. *)
  val complexToLists : complex_mat -> ComplexBall.t list list

  (* `complexTranspose a` returns the transpose `a^T`. *)
  val complexTranspose : complex_mat -> complex_mat

  (* `complexConjTranspose a` returns the Hermitian conjugate transpose `a^H`. *)
  val complexConjTranspose : complex_mat -> complex_mat

  (* `complexFrobeniusNorm prec a` computes a certified enclosure of `||a||_F`. *)
  val complexFrobeniusNorm : int -> complex_mat -> RealBall.t

  (* `complexInfNorm prec a` computes a certified enclosure of `||a||_inf`. *)
  val complexInfNorm : int -> complex_mat -> RealBall.t

  (* `complexAdd prec (a, b)` computes `a + b`. *)
  val complexAdd : int -> complex_mat * complex_mat -> complex_mat

  (* `complexSubMat prec (a, b)` computes `a - b`. *)
  val complexSubMat : int -> complex_mat * complex_mat -> complex_mat

  (* `complexScale prec (s, a)` scales every entry of `a` by `s`. *)
  val complexScale : int -> ComplexBall.t * complex_mat -> complex_mat

  (* `complexMul prec (a, b)` computes the certified complex matrix product `a * b`. *)
  val complexMul : int -> complex_mat * complex_mat -> complex_mat

  (* `complexPow prec (a, n)` computes `a^n` for square `a` and `n >= 0`. *)
  val complexPow : int -> complex_mat * int -> complex_mat

  (* `complexTrace prec a` computes the trace of square matrix `a`. *)
  val complexTrace : int -> complex_mat -> ComplexBall.t

  (* `complexLu prec a` computes partial-pivot `P * a = L * U`, or `NONE` if a pivot cannot be proven nonzero. *)
  val complexLu : int -> complex_mat -> {perm : int list, l : complex_mat, u : complex_mat, sign : int} option

  (* `complexSolve prec (a, b)` solves `a * X = b` via Rump's verified Krawczyk residual refinement, or `NONE`. *)
  val complexSolve : int -> complex_mat * complex_mat -> complex_mat option

  (* `complexInv prec a` computes the verified inverse `a^(-1)`, or `NONE`. *)
  val complexInv : int -> complex_mat -> complex_mat option

  (* `complexDet prec a` computes a certified enclosure of `det(a)`. *)
  val complexDet : int -> complex_mat -> ComplexBall.t

  (* `complexCharPoly prec a` computes `det(z * I - a)` as a `BallSeries.complex_series`. *)
  val complexCharPoly : int -> complex_mat -> BallSeries.complex_series

  (* `complexQr prec a` computes certified complex Householder factorization `a = Q * R`. *)
  val complexQr : int -> complex_mat -> {q : complex_mat, r : complex_mat}

  (* `complexCholesky prec a` computes lower-triangular `L` with `a = L * L^H`, or `NONE` if not provably HPD. *)
  val complexCholesky : int -> complex_mat -> complex_mat option

  (* `complexExpMat prec a` computes the certified complex matrix exponential `exp(a)`. *)
  val complexExpMat : int -> complex_mat -> complex_mat

  (* `complexEigenvalues prec a` computes certified eigenvalue enclosures of square matrix `a`. *)
  val complexEigenvalues : int -> complex_mat -> ComplexBall.t list

  (* ---- Decompositions, eigensystems, and vector norms ---- *)

  (* `cholesky prec g` computes upper-triangular Cholesky factor `R` (`R^T * R = g`) of positive-definite `g`.

     Equivalents: PARI/GP `qfcholesky`. *)
  val cholesky : int -> real_mat -> real_mat option

  (* `jacobi prec g` computes certified eigenvalues and orthonormal eigenvectors of real symmetric `g`.

     Raises: `MathError.Error` with `Domain` if `g` is not symmetric or `DimensionMismatch` if non-square.

     Equivalents: PARI/GP `qfjacobi`. *)
  val jacobi : int -> real_mat -> {values : RealBall.t vector, vectors : real_mat}

  (* `matQr prec a` computes certified QR factorization `(Q, R)` of complex ball matrix `a`.

     Equivalents: PARI/GP `matqr`. *)
  val matQr : int -> complex_mat -> {q : complex_mat, r : complex_mat}

  (* `matHouseholder prec (qFactor, rhs)` applies a Householder/unitary factor `qFactor` to `rhs` (`Q^H * rhs`).

     Equivalents: PARI/GP `mathouseholder`. *)
  val matHouseholder : int -> complex_mat * complex_mat -> complex_mat

  (* `matEigen prec a` computes certified eigenvalues and eigenvectors of square complex matrix `a`.

     Equivalents: PARI/GP `mateigen`. *)
  val matEigen : int -> complex_mat -> {values : ComplexBall.t list, vectors : complex_mat}

  (* `normL2 prec xs` computes the squared Euclidean norm `sum |x_i|^2` (matching PARI's `norml2`).

     Equivalents: PARI/GP `norml2`. *)
  val normL2 : int -> ComplexBall.t vector -> RealBall.t

  (* `normLp prec (xs, pOpt)` computes the `L^p` norm (`L^oo` when `pOpt = NONE`).

     Equivalents: PARI/GP `normlp`. *)
  val normLp : int -> ComplexBall.t vector * RealBall.t option -> RealBall.t
end
