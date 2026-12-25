(* General n-ary quadratic forms over exact integers and rationals.

   Provides evaluation, Lagrange/Gauss diagonalization, Sylvester signature,
   determinant minimization, Simon's `qfsolve` isotropic vector solver, and
   `qfparam` conic parametrization.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `qfbil`, `qfeval`, `qfnorm`, `qfgaussred`, `qfsign`,
   `qfminimize`, `qfsolve`, `qfparam`; SageMath `QuadraticForm`. *)
signature QUAD_FORM =
sig
  (* Outcome of Simon's `qfsolve` over `Q`: isotropic vector or local obstruction prime / `~1` for `oo`. *)
  datatype solve_result =
      Isotropic of IntInf.int vector    (* Nonzero integer solution `x` with `x^T * G * x = 0`. *)
    | LocalObstruction of IntInf.int    (* Prime `p` (or `~1` for real place) where `G` is anisotropic. *)

  (* ---- Evaluation, Gauss reduction, and signature ---- *)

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
end
