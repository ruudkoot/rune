(* Typed Magma V2.30 local polynomial ring facade (`H117`: `RngMPolLoc`),
   dispatching directly to `LocalPoly`.

   Implements: MAGMA_RNG_MPOL_LOC *)
structure MagmaRngMPolLoc :> MAGMA_RNG_MPOL_LOC =
struct
  type 'a rng_mpol_loc = {
    field : 'a RingCtx.field_ctx,
    lr : 'a LocalPoly.local_ring
  }

  type 'a loc_ideal = {
    field : 'a RingCtx.field_ctx,
    id : 'a LocalPoly.local_ideal
  }

  fun toMPs (fctx : 'a RingCtx.field_ctx) (ps : 'a GroebnerCtx.poly list) : 'a MPoly.mpoly list =
    List.map (GroebnerCtx.toMPoly (#ring fctx)) ps

  fun mapDec (fctx : 'a RingCtx.field_ctx) (f : 'b -> 'c)
        (d : ('b, 'a GroebnerCtx.poly list) MathError.decision)
        : ('c, 'a MPoly.mpoly list) MathError.decision =
    case d of
      MathError.Decided v => MathError.Decided (f v)
    | MathError.Undetermined {reason, partial} =>
        MathError.Undetermined {reason = reason, partial = toMPs fctx partial}

  fun LocalPolynomialRing
        (fctx : 'a RingCtx.field_ctx, vars : string vector, order : GroebnerCtx.mono_order)
        : 'a rng_mpol_loc =
    {field = fctx, lr = LocalPoly.init (fctx, {vars = vars}, order)}

  fun Ideal (r : 'a rng_mpol_loc, gens : 'a MPoly.mpoly list) : 'a loc_ideal =
    {field = #field r, id = LocalPoly.ideal (#lr r, gens)}

  fun StandardBasis (bdg : MathBudget.t, id : 'a loc_ideal)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
    in
      mapDec fctx (fn (_, sb) => toMPs fctx sb)
        (LocalPoly.standardBasis (CommAlgBudget.fromMathBudget bdg) (#id id))
    end

  fun NormalForm (bdg : MathBudget.t, f : 'a MPoly.mpoly, id : 'a loc_ideal)
        : ('a MPoly.mpoly, 'a MPoly.mpoly list) MathError.decision =
    mapDec (#field id) (fn nf => nf)
      (LocalPoly.moraNormalForm (CommAlgBudget.fromMathBudget bdg) (#id id, f))

  fun IsIn (bdg : MathBudget.t, f : 'a MPoly.mpoly, id : 'a loc_ideal) : bool =
    LocalPoly.isMember (CommAlgBudget.fromMathBudget bdg) (#id id, f)

  fun Dimension (bdg : MathBudget.t, id : 'a loc_ideal)
        : (int, 'a MPoly.mpoly list) MathError.decision =
    mapDec (#field id) (fn d => d)
      (LocalPoly.localDimension (CommAlgBudget.fromMathBudget bdg) (#id id))

  fun MilnorNumber (bdg : MathBudget.t, r : 'a rng_mpol_loc, f : 'a MPoly.mpoly)
        : (int option, 'a MPoly.mpoly list) MathError.decision =
    mapDec (#field r) (fn mu => mu)
      (LocalPoly.milnorNumber (CommAlgBudget.fromMathBudget bdg) (#lr r, f))

  fun TjurinaNumber (bdg : MathBudget.t, r : 'a rng_mpol_loc, f : 'a MPoly.mpoly)
        : (int option, 'a MPoly.mpoly list) MathError.decision =
    mapDec (#field r) (fn tau => tau)
      (LocalPoly.tjurinaNumber (CommAlgBudget.fromMathBudget bdg) (#lr r, f))
end
