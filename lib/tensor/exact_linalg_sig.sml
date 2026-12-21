(* Exact linear algebra over `Rational.t`, arbitrary boxed fields (`TensorDtype.field`),
   and exact `IntInf.int` matrices including fraction-free Bareiss elimination,
   Hermite Normal Form (HNF), Smith Normal Form (SNF) with unimodular certificates,
   and integer lattice kernels.

   External equivalents: PARI/GP (`mathnf`, `matsnf`, `matdet`, `matker`,
   `matsolve`, `charpoly`), SymPy (Matrix.rref, `nullspace`, `hermite_normal_form`,
   `smith_normal_form`), SageMath (`hermite_form`, `smith_form`, `saturation`).

   Area: Mathematics, time, and finance *)
signature EXACT_LIN_ALG =
sig
  (* Orientation of Hermite Normal Form. *)
  datatype hnf_mode =
      RowHnf (* Row-echelon HNF: `U * A = H` with `U in GL_m(Z)`. *)
    | ColHnf (* Column-echelon HNF (PARI/GP `mathnf` convention): `A * U = H` with `U in GL_n(Z)`. *)

  (* ---- Exact Field Linear Algebra (`Rational.t` or any `TensorDtype.field`) ---- *)

  (* `rref a` computes the reduced row-echelon form, pivot columns, and rank of `a`.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val rref : 'a Tensor.t -> {rref : 'a Tensor.t, pivots : int list, rank : int}

  (* `rrefWithTransform a` computes `{rref, transform, pivots, rank}` with `transform * a = rref`.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val rrefWithTransform : 'a Tensor.t -> {rref : 'a Tensor.t, transform : 'a Tensor.t, pivots : int list, rank : int}

  (* `lu a` computes exact pivoted LU factorization `{perm, l, u, sign}` with `P * a = l * u`.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val lu : 'a Tensor.t -> {perm : int vector, l : 'a Tensor.t, u : 'a Tensor.t, sign : int}

  (* `det a` computes the exact determinant of square matrix `a`.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val det : 'a Tensor.t -> 'a

  (* `inv a` computes the exact multiplicative inverse of square matrix `a`.

     Raises: `TensorError` with `SingularMatrix`, `UnsupportedDtype`, or `ShapeMismatch`. *)
  val inv : 'a Tensor.t -> 'a Tensor.t

  (* `solve (a, b)` solves `a * x = b` exactly for invertible square `a` and vector/matrix `b`.

     Raises: `TensorError` with `SingularMatrix`, `DtypeMismatch`, or `ShapeMismatch`. *)
  val solve : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `solveAll (a, b)` returns `SOME {particular, nullBasis}` if `a * x = b` is consistent, else `NONE`.

     Raises: `TensorError` with `DtypeMismatch`, `UnsupportedDtype`, or `ShapeMismatch`. *)
  val solveAll : 'a Tensor.t * 'a Tensor.t -> {particular : 'a Tensor.t, nullBasis : 'a Tensor.t list} option

  (* `rank a` returns the exact matrix rank of `a`.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val rank : 'a Tensor.t -> int

  (* `nullspace a` returns an exact basis of `{x : a * x = 0}` as 1-D vectors.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val nullspace : 'a Tensor.t -> 'a Tensor.t list

  (* `colspace a` returns an exact basis of the column space of `a` as 1-D vectors.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val colspace : 'a Tensor.t -> 'a Tensor.t list

  (* `charPoly a` computes `det(x * I - a) = sum_{k=0}^n c_k x^k` in ascending degree.

     Uses the division-free Berkowitz algorithm over any exact commutative ring
     (`IntInf`, `Rational`, `TensorDtype.ring`, or `TensorDtype.field`).

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val charPoly : 'a Tensor.t -> 'a vector

  (* ---- Exact Integer Matrices (`IntInf.int`) ---- *)

  (* `bareissDet a` computes the exact integer determinant of square `a` via Bareiss elimination.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val bareissDet : Tensor.z_t -> IntInf.int

  (* `bareissSolve (a, b)` solves `a * x = b` over `IntInf` returning `{numer, denom}` with `denom > 0`.

     Satisfies `a * numer = denom * b` exactly without fractions.

     Raises: `TensorError` with `SingularMatrix`, `DtypeMismatch`, or `ShapeMismatch`. *)
  val bareissSolve : Tensor.z_t * Tensor.z_t -> {numer : Tensor.z_t, denom : IntInf.int}

  (* `hnf mode a` computes the canonical Hermite Normal Form of integer matrix `a`.

     - `RowHnf`: first `r` rows nonzero with strictly increasing pivots `H[i, j_i] > 0`
       and `0 <= H[k, j_i] < H[i, j_i]` for `k < i`.
     - `ColHnf`: PARI/GP `mathnf` convention where the first `n - r` columns are zero
       and the trailing `r` columns form the upper-echelon `mathnf` basis.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val hnf : hnf_mode -> Tensor.z_t -> Tensor.z_t

  (* `hnfWithTransform mode a` computes `{h, u, rank}` with unimodular certificate `u`.

     Satisfies `u * a = h` (`RowHnf`) or `a * u = h` (`ColHnf`) with `|det u| = 1`.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val hnfWithTransform : hnf_mode -> Tensor.z_t -> {h : Tensor.z_t, u : Tensor.z_t, rank : int}

  (* `snf a` computes the Smith Normal Form `{s, invariantFactors}` of integer matrix `a`.

     Diagonal entries satisfy `d_1 | d_2 | ... | d_r` with `d_i > 0`.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val snf : Tensor.z_t -> {s : Tensor.z_t, invariantFactors : IntInf.int list}

  (* `snfWithTransforms a` computes `{s, u, v, invariantFactors}` with `u * a * v = s`.

     Guarantees `|det u| = 1`, `|det v| = 1`, and `d_1 | d_2 | ... | d_r` (`d_i > 0`).

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val snfWithTransforms : Tensor.z_t -> {
    s : Tensor.z_t,
    u : Tensor.z_t,
    v : Tensor.z_t,
    invariantFactors : IntInf.int list
  }

  (* `intKernel a` computes a Z-basis of `{x in Z^n : a * x = 0}` as 1-D integer tensors.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val intKernel : Tensor.z_t -> Tensor.z_t list

  (* `saturate b` computes the canonical Row HNF basis of `(Q * rowspace(b)) intersect Z^n`.

     Returns an `[rank, n]` matrix whose rows generate the saturated sublattice.

     Raises: `TensorError` with `UnsupportedDtype` or `ShapeMismatch`. *)
  val saturate : Tensor.z_t -> Tensor.z_t
end
