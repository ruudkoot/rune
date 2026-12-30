(* Clifford algebras `Cl(V, Q)` (`H97`) over arbitrary runtime fields
   `'k RingCtx.field_ctx` including full characteristic-2 support.

   Represents `Cl(V, Q)` of dimension `2^n` via bitmask-indexed basis elements
   with quadratic form `Q(v) = v * A * v^T` (`v^2 = Q(v) * 1`, `u*v + v*u = B(u, v) * 1`),
   providing Z/2-grading, even subalgebra `Cl_0`, main/reversion/Clifford
   conjugations, center, spinor norm, twisted adjoint action, and faithful
   spinor/matrix representations.

   Area: Mathematics

   Equivalents: Magma V2.30 `H97` (`Clifford Algebras`), `CliffordAlgebra`,
   `EvenSubalgebra`, `MainInvolution`, `MainAntiautomorphism`, `Centre`,
   `SpinorNorm`, `HomogeneousComponent`, `RepresentationMatrix`; SymPy
   `CliffordAlgebra`. *)
signature CLIFFORD_ALG =
sig
  (* ---- Types ---- *)

  (* Explicit algebra resource budget matching `NCALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  (* Clifford algebra `Cl(V, Q)` over `'k RingCtx.field_ctx` of vector dimension `n` and algebra dimension `2^n`. *)
  type 'k t

  (* Element of `Cl(V, Q)` represented over the `2^n` canonical bitmask basis `e_S`. *)
  type 'k elt

  (* Z/2-grading parity of a homogeneous Clifford element. *)
  datatype parity =
      Even    (* Lies in the even subalgebra `Cl_0(V, Q)`. *)
    | Odd     (* Lies in the odd subspace `Cl_1(V, Q)`. *)

  (* Faithful matrix or spinor representation of `Cl(V, Q)` over `'k RingCtx.field_ctx`. *)
  type 'k spinor_rep = {
    repDim : int,
    field : 'k RingCtx.field_ctx,
    genImages : 'k MatCtx.mat vector,
    eval : 'k elt -> 'k MatCtx.mat,
    isFaithful : bool
  }

  (* ---- Construction and inspection ---- *)

  (* `fromQuadMatrix bdg (ctx, qMat)` builds `Cl(K^n, Q)` with `Q(v) = v * qMat * v^T` (valid in all characteristics including char `2`).

     Enforces `0 <= n <= #maxCliffordDim bdg`.

     Raises: `MathError.Error` with `DimensionMismatch`, `Domain`, or `Budget` if `qMat` is non-square or `n` exceeds budget.

     Equivalents: Magma V2.30 `CliffordAlgebra`. *)
  val fromQuadMatrix : budget -> 'k RingCtx.field_ctx * 'k MatCtx.mat -> 'k t

  (* `fromDiagonal bdg (ctx, diag)` builds `Cl(K^n, Q)` for diagonal quadratic form `Q(v) = sum diag[i] * v_i^2`.

     Raises: `MathError.Error` with `Budget` if `Vector.length diag > #maxCliffordDim bdg`. *)
  val fromDiagonal : budget -> 'k RingCtx.field_ctx * 'k vector -> 'k t

  (* `fromPolarSpace bdg space` builds `Cl(V, Q)` from an orthogonal `PolarSpace.t` (`OrthogonalSym` or `OrthogonalQuad`).

     Raises: `MathError.Error` with `Domain` or `Budget` if `space` is not orthogonal or dimension exceeds budget.

     Equivalents: Magma V2.30 `CliffordAlgebra(V)`. *)
  val fromPolarSpace : budget -> 'k PolarSpace.t -> 'k t

  (* `field cl` returns the base `RingCtx.field_ctx`. *)
  val field : 'k t -> 'k RingCtx.field_ctx

  (* `vectorDim cl` returns `n = dim(V)`. *)
  val vectorDim : 'k t -> int

  (* `dim cl` returns `2^n = dim(Cl(V, Q))`. *)
  val dim : 'k t -> int

  (* `quadMatrix cl` returns the upper-triangular quadratic form matrix `A` with `Q(v) = v * A * v^T`. *)
  val quadMatrix : 'k t -> 'k MatCtx.mat

  (* `bilinearMatrix cl` returns the symmetric polar form matrix `B = A + A^T` with `u*v + v*u = B(u, v) * 1`. *)
  val bilinearMatrix : 'k t -> 'k MatCtx.mat

  (* `zero cl` returns `0` in `cl`. *)
  val zero : 'k t -> 'k elt

  (* `one cl` returns `1 = e_0` in `cl`. *)
  val one : 'k t -> 'k elt

  (* `fromScalar (cl, c)` embeds scalar `c * 1` into `cl`. *)
  val fromScalar : 'k t * 'k -> 'k elt

  (* `fromVector (cl, v)` embeds degree-1 vector `v in V` into `cl`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length v <> vectorDim cl`. *)
  val fromVector : 'k t * 'k vector -> 'k elt

  (* `basisElt (cl, mask)` returns basis blade `e_{i_1} * ... * e_{i_k}` indexed by bitmask `mask` (`0 <= mask < dim cl`).

     Raises: `MathError.Error` with `Domain` if `mask` is out of range. *)
  val basisElt : 'k t * int -> 'k elt

  (* `fromBitmaskTerms (cl, terms)` builds an element from `(mask, coeff)` pairs, combining duplicates.

     Raises: `MathError.Error` with `Domain` if any bitmask is out of range. *)
  val fromBitmaskTerms : 'k t * (int * 'k) list -> 'k elt

  (* `fromCoords (cl, cs)` builds an element from a length-`2^n` bitmask coordinate vector.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length cs <> dim cl`. *)
  val fromCoords : 'k t * 'k vector -> 'k elt

  (* `toCoords (cl, x)` returns the length-`2^n` bitmask coordinate vector of `x`. *)
  val toCoords : 'k t * 'k elt -> 'k vector

  (* `isZero (cl, x)` tests whether `x = 0`. *)
  val isZero : 'k t * 'k elt -> bool

  (* `equal (cl, x, y)` tests equality `x = y`. *)
  val equal : 'k t * 'k elt * 'k elt -> bool

  (* `toString (cl, x)` formats `x` in readable blade notation. *)
  val toString : 'k t * 'k elt -> string

  (* ---- Arithmetic, Z/2-grading, and conjugations ---- *)

  (* `add (cl, x, y)` computes `x + y`. *)
  val add : 'k t * 'k elt * 'k elt -> 'k elt

  (* `sub (cl, x, y)` computes `x - y`. *)
  val sub : 'k t * 'k elt * 'k elt -> 'k elt

  (* `neg (cl, x)` computes `-x`. *)
  val neg : 'k t * 'k elt -> 'k elt

  (* `scale (cl, c, x)` computes `c * x`. *)
  val scale : 'k t * 'k * 'k elt -> 'k elt

  (* `mul (cl, x, y)` computes the Clifford product `x * y`. *)
  val mul : 'k t * 'k elt * 'k elt -> 'k elt

  (* `pow (cl, x, k)` computes `x^k` for signed integer `k`.

     Raises: `MathError.Error` with `DivByZero` if `k < 0` and `x` is not invertible. *)
  val pow : 'k t * 'k elt * IntInf.int -> 'k elt

  (* `invOpt (cl, x)` returns `SOME (x^-1)` if `x` is invertible in `cl`, else `NONE`. *)
  val invOpt : 'k t * 'k elt -> 'k elt option

  (* `evenPart (cl, x)` projects `x` onto the even subalgebra `Cl_0(V, Q)`. *)
  val evenPart : 'k t * 'k elt -> 'k elt

  (* `oddPart (cl, x)` projects `x` onto the odd subspace `Cl_1(V, Q)`. *)
  val oddPart : 'k t * 'k elt -> 'k elt

  (* `isEven (cl, x)` returns `true` iff `oddPart (cl, x)` is zero. *)
  val isEven : 'k t * 'k elt -> bool

  (* `isOdd (cl, x)` returns `true` iff `evenPart (cl, x)` is zero. *)
  val isOdd : 'k t * 'k elt -> bool

  (* `parityOpt (cl, x)` returns `SOME Even` or `SOME Odd` for nonzero Z/2-homogeneous `x`, else `NONE`. *)
  val parityOpt : 'k t * 'k elt -> parity option

  (* `gradePart (cl, x, k)` returns the degree-`k` blade projection of `x` (`0 <= k <= vectorDim cl`).

     Equivalents: Magma V2.30 `HomogeneousComponent`. *)
  val gradePart : 'k t * 'k elt * int -> 'k elt

  (* `mainInvolution (cl, x)` applies the grade automorphism `alpha(v) = -v` (`alpha(e_S) = (-1)^|S| e_S`).

     Equivalents: Magma V2.30 `MainInvolution`. *)
  val mainInvolution : 'k t * 'k elt -> 'k elt

  (* `reversion (cl, x)` applies the main anti-involution `beta(v_1 * ... * v_k) = v_k * ... * v_1`.

     Equivalents: Magma V2.30 `MainAntiautomorphism`. *)
  val reversion : 'k t * 'k elt -> 'k elt

  (* `cliffordConjugation (cl, x)` applies `bar(x) = alpha(beta(x))`. *)
  val cliffordConjugation : 'k t * 'k elt -> 'k elt

  (* ---- Even subalgebra, center, spinor norm, and representations ---- *)

  (* `evenSubalgebra cl` returns the basis and right-multiplication tables of `Cl_0(V, Q)`.

     Equivalents: Magma V2.30 `EvenSubalgebra`. *)
  val evenSubalgebra : 'k t -> {dim : int, basis : 'k elt vector, mulTables : 'k MatCtx.mat vector}

  (* `center cl` returns a basis of `Z(Cl(V, Q))` and the pseudoscalar generator when central.

     Equivalents: Magma V2.30 `Centre`. *)
  val center : 'k t -> {dim : int, basis : 'k elt vector, pseudoscalarOpt : 'k elt option}

  (* `isInLipschitzGroup (cl, x)` tests whether invertible Z/2-homogeneous `x` normalizes `V` via `alpha(x) * V * x^-1 <= V`. *)
  val isInLipschitzGroup : 'k t * 'k elt -> bool

  (* `spinorNorm (cl, x)` returns `SOME (x * beta(x))` as a scalar in `K` when `x` lies in the Lipschitz group, else `NONE`.

     Equivalents: Magma V2.30 `SpinorNorm`. *)
  val spinorNorm : 'k t * 'k elt -> 'k option

  (* `twistedAdjointAction (cl, x)` returns the orthogonal matrix on `V` induced by `v |-> alpha(x) * v * x^-1` for Lipschitz `x`, else `NONE`. *)
  val twistedAdjointAction : 'k t * 'k elt -> 'k MatCtx.mat option

  (* `regularMatrixRep cl` constructs the faithful `2^n`-dimensional regular matrix representation of `cl`.

     Equivalents: Magma V2.30 `RepresentationMatrix`. *)
  val regularMatrixRep : 'k t -> 'k spinor_rep

  (* `spinorRep bdg cl` constructs a compact faithful spinor matrix representation of `cl` over `field cl`.

     Uses minimal left ideals (isotropic Witt blades when split) falling back to faithful matrix realization. *)
  val spinorRep : budget -> 'k t -> 'k spinor_rep

  (* `toMulTables cl` returns the `2^n` right-multiplication matrices of `cl`. *)
  val toMulTables : 'k t -> 'k MatCtx.mat vector

  (* `algebraCtx cl` exposes `cl` as a first-class `RingCtx.algebra_ctx`. *)
  val algebraCtx : 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
end
