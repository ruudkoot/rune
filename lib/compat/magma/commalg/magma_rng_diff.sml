(* Typed Magma V2.30 differential rings and operators facade (`H121`: `RngDiff`),
   dispatching directly to `DiffRing`.

   Implements: MAGMA_RNG_DIFF *)
structure MagmaRngDiff :> MAGMA_RNG_DIFF =
struct
  type 'a rng_diff = 'a DiffRing.diff_field
  type 'a rng_diff_op = 'a DiffRing.diff_op

  fun RationalDifferentialField (fctx : 'a RingCtx.field_ctx) : 'a RatFunc.rfrac rng_diff =
    DiffRing.ratFuncDiffField fctx

  fun DifferentialOperator (f : 'a rng_diff, coeffs : 'a vector) : 'a rng_diff_op =
    DiffRing.opFromCoeffs (f, coeffs)

  fun Order (lop : 'a rng_diff_op) : int =
    DiffRing.opOrder lop

  fun GreatestCommonRightDivisor (f : 'a rng_diff, a : 'a rng_diff_op, b : 'a rng_diff_op)
        : 'a rng_diff_op =
    DiffRing.gcrd (f, a, b)

  fun LeastCommonLeftMultiple (f : 'a rng_diff, a : 'a rng_diff_op, b : 'a rng_diff_op)
        : 'a rng_diff_op =
    DiffRing.lclm (f, a, b)

  fun Adjoint (f : 'a rng_diff, lop : 'a rng_diff_op) : 'a rng_diff_op =
    DiffRing.adjoint (f, lop)

  fun SymmetricPower (bdg : MathBudget.t, f : 'a rng_diff, lop : 'a rng_diff_op, m : int)
        : ('a rng_diff_op, unit) MathError.decision =
    DiffRing.symmetricPower (CommAlgBudget.fromMathBudget bdg) (f, lop, m)

  fun ExteriorPower (bdg : MathBudget.t, f : 'a rng_diff, lop : 'a rng_diff_op, m : int)
        : ('a rng_diff_op, unit) MathError.decision =
    DiffRing.exteriorPower (CommAlgBudget.fromMathBudget bdg) (f, lop, m)

  fun IndicialPolynomial
        (fctx : 'a RingCtx.field_ctx, lop : 'a RatFunc.rfrac rng_diff_op, ptOpt : 'a option)
        : 'a PolyCtx.poly =
    DiffRing.indicialPolynomial (fctx, lop, ptOpt)

  fun RationalSolutions
        (bdg : MathBudget.t, fctx : 'a RingCtx.field_ctx, lop : 'a RatFunc.rfrac rng_diff_op)
        : ('a RatFunc.rfrac list, unit) MathError.decision =
    DiffRing.rationalSolutions (CommAlgBudget.fromMathBudget bdg) (fctx, lop)

  fun Factorisation
        (bdg : MathBudget.t, fctx : 'a RingCtx.field_ctx, lop : 'a RatFunc.rfrac rng_diff_op)
        : ('a RatFunc.rfrac rng_diff_op list * 'a RatFunc.rfrac,
           'a RatFunc.rfrac rng_diff_op list) MathError.decision =
    case DiffRing.factorOperator (CommAlgBudget.fromMathBudget bdg) (fctx, lop) of
      MathError.Decided (lc, facs) => MathError.Decided (facs, lc)
    | MathError.Undetermined u => MathError.Undetermined u

  fun FormalSolutionData
        (bdg : MathBudget.t,
         ac : 'k AlgClosure.closure,
         lop : 'k RatFunc.rfrac rng_diff_op,
         ptOpt : 'k option,
         precTerms : int)
        : ('k AlgClosure.closure
           * ('k AlgClosure.elt PuiseuxSeries.pser * 'k AlgClosure.elt PuiseuxSeries.pser list) list,
           unit) MathError.decision =
    case DiffRing.formalSolutions
           (CommAlgBudget.fromMathBudget bdg) (ac, lop, ptOpt, precTerms) of
      MathError.Decided (ac', sols) =>
        MathError.Decided (ac', List.map (fn s => (#expPart s, #logTerms s)) sols)
    | MathError.Undetermined u => MathError.Undetermined u
end
