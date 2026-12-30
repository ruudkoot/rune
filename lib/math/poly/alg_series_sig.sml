(* Exact algebraic formal power series in `K[[x_1, ..., x_n]]_alg` using the
   Alonso-Castro-Jimenez / Duval representation: a square-free implicit
   defining polynomial `F(x_1, ..., x_n, y) = 0` paired with a root-separating
   Hensel-liftable truncation.

   Supports exact arithmetic (`add`, `sub`, `neg`, `mul`, `inv`, `divF`) via
   multivariate resultants and square-free reduction, arbitrary-degree
   quadratic and singular Hensel expansion, exact equality testing, `n`-th
   roots, substitution, and conversion to `LazySeries.mser`.

   Area: Mathematics

   Equivalents: Magma `AlgebraicPowerSeries`, `DefiningPolynomial`, `Expand`,
   `IsEqual`, `SimplifyRep`, `Evaluate`. *)
signature ALG_SERIES_CTX =
sig
  (* Exact algebraic power series over coefficient type `'a`. *)
  type 'a aser

  (* ---- Construction and inspection ---- *)

  (* `zero ctx spec` returns the exact algebraic zero series in `spec`. *)
  val zero : 'a RingCtx.field_ctx -> MPoly.ring_spec -> 'a aser

  (* `const ctx (spec, c)` returns the exact constant algebraic series `c`. *)
  val const : 'a RingCtx.field_ctx -> MPoly.ring_spec * 'a -> 'a aser

  (* `fromPoly ctx p` embeds multivariate polynomial `p` as exact algebraic series `y - p(x) = 0`. *)
  val fromPoly : 'a RingCtx.field_ctx -> 'a MPoly.mpoly -> 'a aser

  (* `fromImplicitRegular ctx {spec, poly, constTerm}` builds an algebraic series for regular root `constTerm` of `poly(x, y) = 0`.

     Requires `poly(0, constTerm) = 0` and `(d poly / dy)(0, constTerm) <> 0`.

     Raises: `MathError.Error` with `Domain` or `Singular` if `constTerm` is not a simple root at the origin. *)
  val fromImplicitRegular :
      'a RingCtx.field_ctx
      -> {spec : MPoly.ring_spec, poly : 'a MPoly.mpoly, constTerm : 'a}
      -> 'a aser

  (* `fromImplicit ctx {spec, poly, initApprox, initPrec}` builds an algebraic series from `poly(x, y) = 0` and separating truncation `initApprox`.

     Requires `initApprox` to satisfy `poly(x, initApprox) = 0` modulo `m^{initPrec + 1}`.

     Raises: `MathError.Error` with `Domain` or `Precision` if `initApprox` does not satisfy `poly = 0` or fails to separate the branch. *)
  val fromImplicit :
      'a RingCtx.field_ctx
      -> {spec : MPoly.ring_spec, poly : 'a MPoly.mpoly, initApprox : 'a MPoly.mpoly, initPrec : int}
      -> 'a aser

  (* `spec s` returns the base variable descriptor of `s`. *)
  val spec : 'a aser -> MPoly.ring_spec

  (* `definingPoly s` returns the square-free implicit defining polynomial `F(x_0, ..., x_{n-1}, y)` (with `y` as the last variable).

     Equivalents: Magma `DefiningPolynomial`. *)
  val definingPoly : 'a aser -> 'a MPoly.mpoly

  (* `currentApprox s` returns the currently lifted truncation and its validated precision. *)
  val currentApprox : 'a aser -> 'a MPoly.mpoly * int

  (* `isRegular s` returns `true` iff `(dF/dy)(0, s(0)) <> 0`. *)
  val isRegular : 'a aser -> bool

  (* ---- Expansion, lazy view, and exact equality ---- *)

  (* `expand ctx (s, deg)` Hensel-lifts `s` and returns its exact truncation up to total degree `deg`.

     Raises: `MathError.Error` with `Domain` if `deg < 0`.

     Equivalents: Magma `Expand`. *)
  val expand : 'a RingCtx.field_ctx -> 'a aser * int -> 'a MPoly.mpoly

  (* `expandWithState ctx (s, deg)` returns `(s', trunc)` where `s'` carries the lifted immutable approximation at precision `>= deg`. *)
  val expandWithState : 'a RingCtx.field_ctx -> 'a aser * int -> 'a aser * 'a MPoly.mpoly

  (* `toLazySeries ctx s` views exact algebraic series `s` as an on-demand `LazySeries.mser`. *)
  val toLazySeries : 'a RingCtx.field_ctx -> 'a aser -> 'a LazySeries.mser

  (* `isZero ctx s` decides exact zero-equivalence of `s`. *)
  val isZero : 'a RingCtx.field_ctx -> 'a aser -> bool

  (* `equal ctx (a, b)` decides exact equality `a = b` in `K[[x_1, ..., x_n]]_alg`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ.

     Equivalents: Magma `IsEqual`. *)
  val equal : 'a RingCtx.field_ctx -> 'a aser * 'a aser -> bool

  (* ---- Exact algebraic arithmetic and roots ---- *)

  (* `neg ctx a` returns `-a`. *)
  val neg : 'a RingCtx.field_ctx -> 'a aser -> 'a aser

  (* `add ctx (a, b)` computes exact algebraic sum `a + b` via multivariate resultant and square-free reduction.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ. *)
  val add : 'a RingCtx.field_ctx -> 'a aser * 'a aser -> 'a aser

  (* `sub ctx (a, b)` computes exact algebraic difference `a - b`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ. *)
  val sub : 'a RingCtx.field_ctx -> 'a aser * 'a aser -> 'a aser

  (* `mul ctx (a, b)` computes exact algebraic product `a * b` via homogenized multivariate resultant.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ. *)
  val mul : 'a RingCtx.field_ctx -> 'a aser * 'a aser -> 'a aser

  (* `inv ctx a` computes exact algebraic inverse `1 / a` (requiring nonzero constant term).

     Raises: `MathError.Error` with `DivByZero` if constant term of `a` is zero. *)
  val inv : 'a RingCtx.field_ctx -> 'a aser -> 'a aser

  (* `divF ctx (a, b)` computes exact algebraic quotient `a / b`.

     Raises: `MathError.Error` with `RingMismatch` or `DivByZero`. *)
  val divF : 'a RingCtx.field_ctx -> 'a aser * 'a aser -> 'a aser

  (* `nthRoot ctx (a, n, rootConst)` computes the exact algebraic `n`-th root of `a` with constant term `rootConst` (`rootConst^n = a(0)`).

     Raises: `MathError.Error` with `Domain` if `n < 1`, `rootConst^n <> a(0)`, or `n * rootConst^(n-1) = 0`. *)
  val nthRoot : 'a RingCtx.field_ctx -> 'a aser * int * 'a -> 'a aser

  (* `subst ctx (s, replacements)` substitutes polynomials `replacements` (each with zero constant term) for base variables in `s`.

     Raises: `MathError.Error` with `DimensionMismatch`, `RingMismatch`, or `Domain` on invalid inputs. *)
  val subst : 'a RingCtx.field_ctx -> 'a aser * 'a MPoly.mpoly vector -> 'a aser
end
