(* Tom Fisher's models of genus one curves of degrees `n = 2, 3, 4, 5`:
   binary quartics, ternary cubics, intersections of two quadrics in `P^3`,
   and `5x5` skew-symmetric linear matrices (Pfaffians in `P^4`).

   Provides exact classical/Aronhold/Fisher invariants `(c4, c6, Delta)`,
   covariant Hessians, Jacobian elliptic curves, equivalence testing,
   Cremona-Fisher-Stoll prime-by-prime minimization and `SL_n(Z)` LLL
   reduction, `n`-covering maps `C -> E`, and constructors from `Ell`.

   Area: Mathematics

   Equivalents: Magma V2.30 H135 `GenusOneModel`, `cInvariants`, `Discriminant`,
   `Hessian`, `Jacobian`, `IsEquivalent`, `Minimise`, `Reduce`, `nCovering`,
   `Double`, `Equations`. *)
signature GENUS1_MODEL =
sig
  (* ---- Types ---- *)

  (* Binary quartic `a*x^4 + b*x^3*z + c*x^2*z^2 + d*x*z^3 + e*z^4` (degree-2 model `y^2 = g(x, z)`). *)
  type 'a deg2 = {
    a : 'a,  (* Coefficient of `x^4`. *)
    b : 'a,  (* Coefficient of `x^3*z`. *)
    c : 'a,  (* Coefficient of `x^2*z^2`. *)
    d : 'a,  (* Coefficient of `x*z^3`. *)
    e : 'a   (* Coefficient of `z^4`. *)
  }

  (* Ternary cubic `a*x^3 + b*y^3 + c*z^3 + a2*x^2*y + a3*x^2*z + b1*x*y^2 + b3*y^2*z + c1*x*z^2 + c2*y*z^2 + m*x*y*z = 0`. *)
  type 'a deg3 = {
    a : 'a,   (* Coefficient of `x^3`. *)
    b : 'a,   (* Coefficient of `y^3`. *)
    c : 'a,   (* Coefficient of `z^3`. *)
    a2 : 'a,  (* Coefficient of `x^2*y`. *)
    a3 : 'a,  (* Coefficient of `x^2*z`. *)
    b1 : 'a,  (* Coefficient of `x*y^2`. *)
    b3 : 'a,  (* Coefficient of `y^2*z`. *)
    c1 : 'a,  (* Coefficient of `x*z^2`. *)
    c2 : 'a,  (* Coefficient of `y*z^2`. *)
    m : 'a    (* Coefficient of `x*y*z`. *)
  }

  (* Intersection of two quadrics `x^T * m1 * x = x^T * m2 * x = 0` in `P^3` (`4x4` symmetric matrices). *)
  type 'a deg4 = {
    m1 : 'a MatCtx.mat,  (* Symmetric `4x4` matrix of the first quadric `Q_1`. *)
    m2 : 'a MatCtx.mat   (* Symmetric `4x4` matrix of the second quadric `Q_2`. *)
  }

  (* Degree-5 genus-1 model `M(x_0, ..., x_4) = sum x_k * mats[k]` of five `5x5` skew-symmetric matrices. *)
  type 'a deg5 = {
    mats : 'a MatCtx.mat vector  (* Length-5 vector of `5x5` skew-symmetric matrices over `K`. *)
  }

  (* Unified genus-one model of degree `2, 3, 4,` or `5`. *)
  datatype 'a model =
      Deg2 of 'a deg2   (* Degree-2 binary quartic model. *)
    | Deg3 of 'a deg3   (* Degree-3 ternary cubic model. *)
    | Deg4 of 'a deg4   (* Degree-4 quadric intersection in `P^3`. *)
    | Deg5 of 'a deg5   (* Degree-5 `5x5` skew-symmetric Pfaffian model in `P^4`. *)

  (* Classical invariants `(c4, c6, disc, j)` of a genus-one model. *)
  type 'a invariants = {
    c4 : 'a,    (* Weight-4 invariant `c_4`. *)
    c6 : 'a,    (* Weight-6 invariant `c_6`. *)
    disc : 'a,  (* Discriminant `Delta = (c_4^3 - c_6^2) / 1728`. *)
    j : 'a      (* Modular `j`-invariant `c_4^3 / Delta`. *)
  }

  (* Transformation acting on a genus-one model (variable matrix `u`, optional equation/row matrix `g`, and scalar `scale`). *)
  type 'a transform = {
    u : 'a MatCtx.mat,        (* `n x n` coordinate change matrix on variables. *)
    g : 'a MatCtx.mat option, (* `2x2` pencil matrix for degree 4 or `5x5` matrix for degree 5. *)
    scale : 'a                (* Overall equation scaling factor. *)
  }

  (* Minimization or reduction outcome pairing transformed model, transformation, and invariants. *)
  type red_result = {
    model : Rational.t model,
    transform : Rational.t transform,
    invariants : Rational.t invariants
  }

  (* ---- Constructors and inspection ---- *)

  (* `degree m` returns the model degree `n` in `{2, 3, 4, 5}`. *)
  val degree : 'a model -> int

  (* `makeDeg2 (a, b, c, d, e)` constructs a degree-2 binary quartic model.

     Equivalents: Magma V2.30 H135 `GenusOneModel(2, [a, b, c, d, e])`. *)
  val makeDeg2 : 'a * 'a * 'a * 'a * 'a -> 'a model

  (* `makeDeg3 coeffs` constructs a degree-3 ternary cubic model from `deg3` coefficients.

     Equivalents: Magma V2.30 H135 `GenusOneModel(3, coeffs)`. *)
  val makeDeg3 : 'a deg3 -> 'a model

  (* `makeDeg4 ctx (m1, m2)` constructs a validated degree-4 model from symmetric `4x4` matrices `m1, m2`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` if matrices are not symmetric `4x4`.

     Equivalents: Magma V2.30 H135 `GenusOneModel(4, [Q1, Q2])`. *)
  val makeDeg4 : 'a RingCtx.field_ctx -> 'a MatCtx.mat * 'a MatCtx.mat -> 'a model

  (* `makeDeg5 ctx mats` constructs a validated degree-5 model from five `5x5` skew-symmetric matrices.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` if matrices are not five `5x5` skew-symmetric matrices.

     Equivalents: Magma V2.30 H135 `GenusOneModel(5, M)`. *)
  val makeDeg5 : 'a RingCtx.field_ctx -> 'a MatCtx.mat vector -> 'a model

  (* `fromEllipticCurve ctx (n, w)` constructs the canonical trivial degree-`n` (`n in {2, 3, 4, 5}`) model of short/general Weierstrass curve `w`.

     Raises: `MathError.Error` with `Domain` if `n` is not in `{2, 3, 4, 5}` or `Unsupported` in char `2` or `3`.

     Equivalents: Magma V2.30 H135 `GenusOneModel(n, E)`. *)
  val fromEllipticCurve : 'a RingCtx.field_ctx -> int * 'a Ell.weierstrass -> 'a model

  (* `pencilQuartic ctx d4` returns the degree-2 pencil quartic `4 * det(u * m1 + v * m2)` of a degree-4 model. *)
  val pencilQuartic : 'a RingCtx.field_ctx -> 'a deg4 -> 'a deg2

  (* `pfaffians ctx d5` returns the five `5x5` symmetric matrices of the `4x4` Pfaffian quadrics defining `d5` in `P^4`.

     Equivalents: Magma V2.30 H135 `Equations`. *)
  val pfaffians : 'a RingCtx.field_ctx -> 'a deg5 -> 'a MatCtx.mat vector

  (* ---- Invariants, covariants, Jacobian, and covering maps ---- *)

  (* `invariantsDeg2IJ ctx d2` returns classical binary quartic invariants `{i, j, disc}` with `disc = (4*i^3 - j^2)/27`. *)
  val invariantsDeg2IJ : 'a RingCtx.field_ctx -> 'a deg2 -> {i : 'a, j : 'a, disc : 'a}

  (* `cInvariants ctx m` returns Fisher's exact invariants `{c4, c6, disc, j}` for models of degrees `2, 3, 4,` or `5`.

     Raises: `MathError.Error` with `Singular` if `disc = 0` or `Unsupported` in char `2` or `3`.

     Equivalents: Magma V2.30 H135 `cInvariants`, `Discriminant`. *)
  val cInvariants : 'a RingCtx.field_ctx -> 'a model -> 'a invariants

  (* `cInvariantsQ m` computes Fisher's exact invariants over `Q` (supporting degree-5 models even without rational points).

     Raises: `MathError.Error` with `Singular` if `disc = 0`. *)
  val cInvariantsQ : Rational.t model -> Rational.t invariants

  (* `cInvariantsFf (ff, m)` computes Fisher's exact invariants over finite field `ff` of characteristic `>= 5`.

     Raises: `MathError.Error` with `Singular` or `Unsupported`. *)
  val cInvariantsFf : FiniteField.field * FiniteField.elt model -> FiniteField.elt invariants

  (* `hessian ctx m` computes the covariant Hessian model of degree `2, 3,` or `4` (preserving the same model degree).

     Raises: `MathError.Error` with `Unsupported` for degree `5` or char `2, 3`.

     Equivalents: Magma V2.30 H135 `Hessian`. *)
  val hessian : 'a RingCtx.field_ctx -> 'a model -> 'a model

  (* `jacobian ctx m` returns the Jacobian elliptic curve `y^2 = x^3 - 27*c4*x - 54*c6` of smooth model `m`.

     Raises: `MathError.Error` with `Singular` if `m` is singular.

     Equivalents: Magma V2.30 H135 `Jacobian`. *)
  val jacobian : 'a RingCtx.field_ctx -> 'a model -> 'a Ell.weierstrass

  (* `jacobianQ m` returns the initialized `Ell.curve_q` Jacobian of rational model `m`.

     Raises: `MathError.Error` with `Singular` if `m` is singular. *)
  val jacobianQ : Rational.t model -> Ell.curve_q

  (* `applyTransform ctx (tr, m)` applies transformation `tr` to genus-one model `m`.

     Raises: `MathError.Error` with `DimensionMismatch` on invalid matrix dimensions. *)
  val applyTransform : 'a RingCtx.field_ctx -> 'a transform * 'a model -> 'a model

  (* `isEquivalent ctx (m1, m2)` tests whether models `m1` and `m2` of the same degree have equivalent `(c4, c6)` up to `u^4, u^6` in `K`.

     Equivalents: Magma V2.30 H135 `IsEquivalent`. *)
  val isEquivalent : 'a RingCtx.field_ctx -> 'a model * 'a model -> bool

  (* `nCovering ctx (m, pt)` evaluates the degree-`n^2` covering map `C -> E` (`n in {2, 3, 4}`) at projective point `pt` on `m`.

     For `n = 2`, `pt` has length `3` as `(x, y, z)` with `y^2 = g(x, z)`; for `n = 3`, `(x, y, z)` on `F = 0`; for `n = 4`, `(x0, x1, x2, x3)` on `Q1 = Q2 = 0`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Unsupported`.

     Equivalents: Magma V2.30 H135 `nCovering`. *)
  val nCovering : 'a RingCtx.field_ctx -> 'a model * 'a vector -> 'a Ell.point

  (* ---- Cremona-Fisher-Stoll minimization and `SL_n(Z)` reduction over `Q` ---- *)

  (* `minimise m` performs Cremona-Fisher-Stoll prime-by-prime minimization reducing `|Delta|` for `m / Q`.

     Raises: `MathError.Error` with `Singular` if `m` is singular.

     Equivalents: Magma V2.30 H135 `Minimise`. *)
  val minimise : Rational.t model -> red_result

  (* `reduce m` performs Cremona-Stoll `SL_n(Z)` covariant LLL reduction shrinking coefficients while preserving `(c4, c6, Delta)` exactly.

     Raises: `MathError.Error` with `Singular` if `m` is singular.

     Equivalents: Magma V2.30 H135 `Reduce`. *)
  val reduce : Rational.t model -> red_result

  (* `minimiseAndReduce m` runs `minimise` followed by `reduce` and returns the composite transformation. *)
  val minimiseAndReduce : Rational.t model -> red_result
end
