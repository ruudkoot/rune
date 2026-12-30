(* Typed Magma V2.30 algebraic power series ring facade (`H53`: `RngPowAlg`),
   wrapping `AlgSeries` exact implicit-polynomial + Hensel-lifted power series.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H53 (`RngPowAlg`). *)
signature MAGMA_RNG_POW_ALG =
sig
  (* Algebraic power series domain handle over `K[[x_0, ..., x_{n-1}]]_alg`. *)
  type 'a rng_pow_alg

  (* `AlgebraicPowerSeriesDomain (fctx, vars)` constructs the algebraic power series domain handle.

     Equivalents: Magma V2.30 `AlgebraicPowerSeries`. *)
  val AlgebraicPowerSeriesDomain : 'a RingCtx.field_ctx * string vector -> 'a rng_pow_alg

  (* `AlgebraicPowerSeries (D, {poly, initApprox, initPrec})` constructs an exact algebraic power series from implicit `poly(x, y) = 0`.

     Equivalents: Magma V2.30 `AlgebraicPowerSeries`. *)
  val AlgebraicPowerSeries :
      'a rng_pow_alg * {poly : 'a MPoly.mpoly, initApprox : 'a MPoly.mpoly, initPrec : int}
      -> 'a AlgSeries.aser

  (* `PolyToSeries (D, p)` converts polynomial `p` to an exact algebraic power series.

     Equivalents: Magma V2.30 `PolyToSeries`. *)
  val PolyToSeries : 'a rng_pow_alg * 'a MPoly.mpoly -> 'a AlgSeries.aser

  (* `DefiningPolynomial s` returns the square-free implicit defining polynomial `F(x, y)` of `s`.

     Equivalents: Magma V2.30 `DefiningPolynomial`. *)
  val DefiningPolynomial : 'a AlgSeries.aser -> 'a MPoly.mpoly

  (* `Expand (D, s, deg)` expands `s` to exact total degree `deg`.

     Equivalents: Magma V2.30 `Expand`. *)
  val Expand : 'a rng_pow_alg * 'a AlgSeries.aser * int -> 'a MPoly.mpoly

  (* `IsEqual (D, a, b)` decides exact equality `a = b` of two algebraic power series.

     Equivalents: Magma V2.30 `IsEqual`. *)
  val IsEqual : 'a rng_pow_alg * 'a AlgSeries.aser * 'a AlgSeries.aser -> bool

  (* `Add (D, a, b)` computes the exact algebraic sum `a + b`.

     Equivalents: Magma V2.30 `+` on `RngPowAlgElt`. *)
  val Add : 'a rng_pow_alg * 'a AlgSeries.aser * 'a AlgSeries.aser -> 'a AlgSeries.aser

  (* `Mul (D, a, b)` computes the exact algebraic product `a * b`.

     Equivalents: Magma V2.30 `*` on `RngPowAlgElt`. *)
  val Mul : 'a rng_pow_alg * 'a AlgSeries.aser * 'a AlgSeries.aser -> 'a AlgSeries.aser

  (* `Evaluate (D, s, replacements)` substitutes zero-constant-term polynomials into `s`.

     Equivalents: Magma V2.30 `Evaluate`. *)
  val Evaluate : 'a rng_pow_alg * 'a AlgSeries.aser * 'a MPoly.mpoly vector -> 'a AlgSeries.aser
end
