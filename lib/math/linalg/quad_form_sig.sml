(* General n-ary quadratic forms and arbitrary-precision numerical matrix
   decompositions over `BallLinAlg`.

   Provides Gauss reduction, signature, Cholesky, Jacobi eigendecomposition,
   determinant minimization, Simon's `qfsolve` isotropic vector solver,
   `qfparam` conic parametrization, and QR / Householder / eigenvalue / Lp-norm
   wrappers.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `qfbil`, `qfeval`, `qfnorm`, `qfgaussred`, `qfsign`,
   `qfcholesky`, `qfjacobi`, `qfminimize`, `qfsolve`, `qfparam`, `matqr`,
   `mathouseholder`, `mateigen`, `norml2`, `normlp`; SageMath `QuadraticForm`. *)
signature QUAD_FORM =
sig
  (* Outcome of Simon's `qfsolve` over `Q`: isotropic vector or local obstruction prime / `~1` for `oo`. *)
  datatype solve_result =
      Isotropic of IntInf.int vector    (* Nonzero integer solution `x` with `x^T * G * x = 0`. *)
    | LocalObstruction of IntInf.int    (* Prime `p` (or `~1` for real place) where `G` is anisotropic. *)

  (* ---- Evaluation, Gauss reduction, signature, Cholesky, Jacobi ---- *)

  (* `bil (g, x, y)` evaluates the symmetric bilinear form `x^T * g * y`.

     Equivalents: PARI/GP `qfbil`. *)
  val bil : RatMat.t * Rational.t vector * Rational.t vector -> Rational.t

  (* `eval (g, x)` evaluates the quadratic form `x^T * g * x` (and matrix form `X^T * g * X` via `evalMat`).

     Equivalents: PARI/GP `qfeval`, `qfnorm`. *)
  val eval : RatMat.t * Rational.t vector -> Rational.t

  (* `evalMat (g, xMat)` evaluates `xMat^T * g * xMat`. *)
  val evalMat : RatMat.t * RatMat.t -> RatMat.t

  (* `gaussRed g` computes Lagrange/Gauss diagonalization of symmetric `g`, returning transform and diagonal weights.

     Equivalents: PARI/GP `qfgaussred`. *)
  val gaussRed : RatMat.t -> {transform : RatMat.t, diag : Rational.t vector}

  (* `sign g` returns `(pos, neg)` counts of positive and negative eigenvalues of symmetric `g`.

     Equivalents: PARI/GP `qfsign`. *)
  val sign : RatMat.t -> int * int

  (* `cholesky prec g` computes the upper-triangular Cholesky factor `R` (`R^T * R = g`) of positive-definite `g`.

     Equivalents: PARI/GP `qfcholesky`. *)
  val cholesky : int -> BallLinAlg.real_mat -> BallLinAlg.real_mat option

  (* `jacobi prec g` computes certified eigenvalues and orthonormal eigenvectors of real symmetric `g`.

     Equivalents: PARI/GP `qfjacobi`. *)
  val jacobi : int -> BallLinAlg.real_mat -> {values : RealBall.t vector, vectors : BallLinAlg.real_mat}

  (* ---- Minimization, isotropic solving (Simon), and parametrization ---- *)

  (* `minimize g` minimizes the determinant of symmetric integer matrix `g`, returning `(minG, transform, scale)`.

     Equivalents: PARI/GP `qfminimize`. *)
  val minimize : IntMat.t -> {form : IntMat.t, transform : RatMat.t, scale : IntInf.int}

  (* `solve g` finds a nontrivial rational isotropic vector `x^T * g * x = 0` or certifies a local Hasse obstruction.

     Equivalents: PARI/GP `qfsolve`. *)
  val solve : IntMat.t -> solve_result

  (* `param (g, sol, degFlag)` parametrizes all rational points on the ternary conic `x^T * g * x = 0` from known point `sol`.

     Equivalents: PARI/GP `qfparam`. *)
  val param : IntMat.t * IntInf.int vector * bool -> IntPoly.t vector

  (* ---- Arbitrary-precision QR, Householder, eigenvalues, and Lp norms ---- *)

  (* `matQr prec a` computes certified QR factorization `(Q, R)` of real/complex ball matrix `a`.

     Equivalents: PARI/GP `matqr`. *)
  val matQr : int -> BallLinAlg.complex_mat -> {q : BallLinAlg.complex_mat, r : BallLinAlg.complex_mat}

  (* `matHouseholder prec (qFactor, rhs)` applies a Householder reflector decomposition to `rhs`.

     Equivalents: PARI/GP `mathouseholder`. *)
  val matHouseholder : int -> BallLinAlg.complex_mat * BallLinAlg.complex_mat -> BallLinAlg.complex_mat

  (* `matEigen prec a` computes certified eigenvalues and eigenvectors of complex matrix `a`.

     Equivalents: PARI/GP `mateigen`. *)
  val matEigen : int -> BallLinAlg.complex_mat -> {values : ComplexBall.t list, vectors : BallLinAlg.complex_mat}

  (* `normL2 prec xs` computes the squared Euclidean norm `sum |x_i|^2` (matching PARI's `norml2`).

     Equivalents: PARI/GP `norml2`. *)
  val normL2 : int -> ComplexBall.t vector -> RealBall.t

  (* `normLp prec (xs, pOpt)` computes the `L^p` norm (`L^oo` when `pOpt = NONE`).

     Equivalents: PARI/GP `normlp`. *)
  val normLp : int -> ComplexBall.t vector * RealBall.t option -> RealBall.t
end
