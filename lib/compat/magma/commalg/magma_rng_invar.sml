(* Typed Magma V2.30 invariant theory facade (`H120`: `RngInvar`), dispatching
   directly to `InvarRing`.

   Implements: MAGMA_RNG_INVAR *)
structure MagmaRngInvar :> MAGMA_RNG_INVAR =
struct
  type 'a rng_invar = {
    field : 'a RingCtx.field_ctx,
    invar : 'a InvarRing.invar_ring
  }

  fun InvariantRingMatrix
        (fctx : 'a RingCtx.field_ctx, vars : string vector, matGens : 'a MatCtx.mat list)
        : 'a rng_invar =
    {field = fctx, invar = InvarRing.init (fctx, {vars = vars}, InvarRing.MatrixGroup matGens)}

  fun InvariantRingPerm
        (fctx : 'a RingCtx.field_ctx, vars : string vector, permGens : Perm.t list)
        : 'a rng_invar =
    {field = fctx, invar = InvarRing.init (fctx, {vars = vars}, InvarRing.PermGroup permGens)}

  fun InvariantRingTorus
        (fctx : 'a RingCtx.field_ctx, vars : string vector, weights : IntInf.int vector vector)
        : 'a rng_invar =
    {field = fctx, invar = InvarRing.init (fctx, {vars = vars}, InvarRing.TorusAction weights)}

  fun IsInvariant (r : 'a rng_invar, f : 'a MPoly.mpoly) : bool =
    InvarRing.isInvariant (#invar r, f)

  fun MolienSeries (bdg : MathBudget.t, r : 'a rng_invar)
        : (Rational.t RatFunc.rfrac, unit) MathError.decision =
    InvarRing.molienSeries (CommAlgBudget.fromMathBudget bdg) (#invar r)

  fun ReynoldsOperator (bdg : MathBudget.t, r : 'a rng_invar, f : 'a MPoly.mpoly)
        : ('a MPoly.mpoly, unit) MathError.decision =
    InvarRing.reynoldsOperator (CommAlgBudget.fromMathBudget bdg) (#invar r, f)

  fun InvariantsOfDegree (bdg : MathBudget.t, r : 'a rng_invar, d : int)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    InvarRing.invariantsOfDegree (CommAlgBudget.fromMathBudget bdg) (#invar r, d)

  fun PrimaryInvariants (bdg : MathBudget.t, r : 'a rng_invar)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    InvarRing.primaryInvariants (CommAlgBudget.fromMathBudget bdg) (#invar r)

  fun SecondaryInvariants
        (bdg : MathBudget.t, r : 'a rng_invar, primaries : 'a MPoly.mpoly list)
        : ('a MPoly.mpoly list * 'a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    case InvarRing.secondaryInvariants (CommAlgBudget.fromMathBudget bdg) (#invar r, primaries) of
      MathError.Decided h => MathError.Decided (#secondary h, #irreducibleSecondary h)
    | MathError.Undetermined u => MathError.Undetermined u

  fun FundamentalInvariants (bdg : MathBudget.t, r : 'a rng_invar)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    InvarRing.fundamentalInvariants (CommAlgBudget.fromMathBudget bdg) (#invar r)

  fun DerksenIdeal (bdg : MathBudget.t, r : 'a rng_invar)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    case InvarRing.derksenIdeal (CommAlgBudget.fromMathBudget bdg) (#invar r) of
      MathError.Decided gens => MathError.Decided gens
    | MathError.Undetermined {reason, partial} =>
        MathError.Undetermined {
          reason = reason,
          partial = List.map (GroebnerCtx.toMPoly (#ring (#field r))) partial
        }
end
