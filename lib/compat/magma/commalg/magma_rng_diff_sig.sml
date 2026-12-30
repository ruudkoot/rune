(* Typed Magma V2.30 differential rings and operators facade (`H121`: `RngDiff`),
   wrapping `DIFF_RING` differential fields, Ore operator arithmetic, LCLM/GCRD,
   adjoints, symmetric/exterior powers, van Hoeij/Beke factorization, and
   formal Frobenius local solutions.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H121 (`RngDiff`, `RngDiffOp`). *)
signature MAGMA_RNG_DIFF =
sig
  (* Differential field handle `(F, delta)`. *)
  type 'a rng_diff

  (* Differential operator handle `L in F[D]`. *)
  type 'a rng_diff_op

  (* `RationalDifferentialField fctx` builds `(K(t), d/dt)`.

     Equivalents: Magma V2.30 `RationalDifferentialField`. *)
  val RationalDifferentialField : 'a RingCtx.field_ctx -> 'a RatFunc.rfrac rng_diff

  (* `DifferentialOperator (F, coeffs)` builds `sum c_k D^k` in `F[D]`.

     Equivalents: Magma V2.30 `DifferentialOperatorRing`. *)
  val DifferentialOperator : 'a rng_diff * 'a vector -> 'a rng_diff_op

  (* `Order L` returns the order of differential operator `L` (`~1` for zero).

     Equivalents: Magma V2.30 `Order`. *)
  val Order : 'a rng_diff_op -> int

  (* `GreatestCommonRightDivisor (F, A, B)` computes `GCRD(A, B)` in `F[D]`.

     Equivalents: Magma V2.30 `GreatestCommonRightDivisor`. *)
  val GreatestCommonRightDivisor : 'a rng_diff * 'a rng_diff_op * 'a rng_diff_op -> 'a rng_diff_op

  (* `LeastCommonLeftMultiple (F, A, B)` computes `LCLM(A, B)` in `F[D]`.

     Equivalents: Magma V2.30 `LeastCommonLeftMultiple`. *)
  val LeastCommonLeftMultiple : 'a rng_diff * 'a rng_diff_op * 'a rng_diff_op -> 'a rng_diff_op

  (* `Adjoint (F, L)` computes the Lagrange formal adjoint of `L`.

     Equivalents: Magma V2.30 `Adjoint`. *)
  val Adjoint : 'a rng_diff * 'a rng_diff_op -> 'a rng_diff_op

  (* `SymmetricPower (bdg, F, L, m)` computes `Sym^m(L)`.

     Equivalents: Magma V2.30 `SymmetricPower`. *)
  val SymmetricPower : MathBudget.t * 'a rng_diff * 'a rng_diff_op * int -> ('a rng_diff_op, unit) MathError.decision

  (* `ExteriorPower (bdg, F, L, m)` computes `Lambda^m(L)`.

     Equivalents: Magma V2.30 `ExteriorPower`. *)
  val ExteriorPower : MathBudget.t * 'a rng_diff * 'a rng_diff_op * int -> ('a rng_diff_op, unit) MathError.decision

  (* `IndicialPolynomial (fctx, L, ptOpt)` computes the indicial polynomial of `L` at `ptOpt`.

     Equivalents: Magma V2.30 `IndicialPolynomial`. *)
  val IndicialPolynomial : 'a RingCtx.field_ctx * 'a RatFunc.rfrac rng_diff_op * 'a option -> 'a PolyCtx.poly

  (* `RationalSolutions (bdg, fctx, L)` computes a `K`-basis of rational solutions of `L(y) = 0`.

     Equivalents: Magma V2.30 `RationalSolutions`. *)
  val RationalSolutions :
      MathBudget.t * 'a RingCtx.field_ctx * 'a RatFunc.rfrac rng_diff_op
      -> ('a RatFunc.rfrac list, unit) MathError.decision

  (* `Factorisation (bdg, fctx, L)` factors `L` into irreducible operators `(factors, leadCoeff)`.

     Equivalents: Magma V2.30 `Factorisation` on `RngDiffOp`. *)
  val Factorisation :
      MathBudget.t * 'a RingCtx.field_ctx * 'a RatFunc.rfrac rng_diff_op
      -> ('a RatFunc.rfrac rng_diff_op list * 'a RatFunc.rfrac, 'a RatFunc.rfrac rng_diff_op list) MathError.decision

  (* `FormalSolutionData (bdg, ac, L, ptOpt, precTerms)` computes formal local Puiseux/log solutions around `ptOpt`.

     Equivalents: Magma V2.30 `FormalSolutionData`. *)
  val FormalSolutionData :
      MathBudget.t * 'k AlgClosure.closure * 'k RatFunc.rfrac rng_diff_op * 'k option * int
      -> ('k AlgClosure.closure * ('k AlgClosure.elt PuiseuxSeries.pser * 'k AlgClosure.elt PuiseuxSeries.pser list) list,
          unit) MathError.decision
end
