(* Typed Magma V2.30 polynomial ideal facade (`H116`: `Ideal`), dispatching
   directly to `PolyIdeal`.

   Implements: MAGMA_IDEAL *)
structure MagmaIdeal :> MAGMA_IDEAL =
struct
  type 'a ideal = {
    field : 'a RingCtx.field_ctx,
    ideal : 'a PolyIdeal.ideal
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

  fun wrap (fctx : 'a RingCtx.field_ctx) (id : 'a PolyIdeal.ideal) : 'a ideal =
    {field = fctx, ideal = id}

  fun Ideal (fctx : 'a RingCtx.field_ctx, r : GroebnerCtx.ring, gens : 'a MPoly.mpoly list)
        : 'a ideal =
    {field = fctx, ideal = PolyIdeal.fromGens fctx (r, gens)}

  fun Basis (bdg : MathBudget.t, id : 'a ideal)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
      val caBdg = CommAlgBudget.fromMathBudget bdg
    in
      mapDec fctx (fn (_, gb) => toMPs fctx gb)
        (PolyIdeal.groebnerBasis caBdg fctx (#ideal id))
    end

  fun IsIn (bdg : MathBudget.t, f : 'a MPoly.mpoly, id : 'a ideal) : bool =
    PolyIdeal.isMember (CommAlgBudget.fromMathBudget bdg) (#field id) (#ideal id, f)

  fun IsEqual (bdg : MathBudget.t, i1 : 'a ideal, i2 : 'a ideal) : bool =
    PolyIdeal.equal (CommAlgBudget.fromMathBudget bdg) (#field i1) (#ideal i1, #ideal i2)

  fun Meet (bdg : MathBudget.t, i1 : 'a ideal, i2 : 'a ideal)
        : ('a ideal, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field i1
    in
      mapDec fctx (wrap fctx)
        (PolyIdeal.intersect (CommAlgBudget.fromMathBudget bdg) fctx (#ideal i1, #ideal i2))
    end

  fun ColonIdeal (bdg : MathBudget.t, i1 : 'a ideal, i2 : 'a ideal)
        : ('a ideal, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field i1
    in
      mapDec fctx (wrap fctx)
        (PolyIdeal.colon (CommAlgBudget.fromMathBudget bdg) fctx (#ideal i1, #ideal i2))
    end

  fun Saturation (bdg : MathBudget.t, i1 : 'a ideal, i2 : 'a ideal)
        : ('a ideal * int, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field i1
    in
      mapDec fctx (fn (satId, k) => (wrap fctx satId, k))
        (PolyIdeal.saturation (CommAlgBudget.fromMathBudget bdg) fctx (#ideal i1, #ideal i2))
    end

  fun EliminationIdeal (bdg : MathBudget.t, id : 'a ideal, elimVars : int list)
        : ('a ideal, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
    in
      mapDec fctx (wrap fctx)
        (PolyIdeal.eliminate (CommAlgBudget.fromMathBudget bdg) fctx (#ideal id, elimVars))
    end

  fun Dimension (bdg : MathBudget.t, id : 'a ideal)
        : (int, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
    in
      mapDec fctx (fn d => d)
        (PolyIdeal.dimension (CommAlgBudget.fromMathBudget bdg) fctx (#ideal id))
    end

  fun HilbertSeries (bdg : MathBudget.t, id : 'a ideal)
        : (IntPoly.t * int, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
    in
      mapDec fctx (fn hd => (#numerator hd, #denominatorExp hd))
        (PolyIdeal.hilbertData (CommAlgBudget.fromMathBudget bdg) fctx (#ideal id))
    end

  fun HilbertPolynomial (bdg : MathBudget.t, id : 'a ideal)
        : (RatPoly.t, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
    in
      mapDec fctx #hilbertPoly
        (PolyIdeal.hilbertData (CommAlgBudget.fromMathBudget bdg) fctx (#ideal id))
    end

  fun Radical
        (bdg : MathBudget.t,
         factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list,
         id : 'a ideal)
        : ('a ideal, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
    in
      mapDec fctx (wrap fctx)
        (PolyIdeal.radical (CommAlgBudget.fromMathBudget bdg) fctx factorUni (#ideal id))
    end

  fun PrimaryDecomposition
        (bdg : MathBudget.t,
         factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list,
         id : 'a ideal)
        : ('a ideal list * 'a ideal list, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
    in
      mapDec fctx
        (fn comps =>
          (List.map (fn c => wrap fctx (#primary c)) comps,
           List.map (fn c => wrap fctx (#associatedPrime c)) comps))
        (PolyIdeal.primaryDecomposition (CommAlgBudget.fromMathBudget bdg) fctx factorUni (#ideal id))
    end

  fun TriangularDecomposition
        (bdg : MathBudget.t,
         factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list,
         id : 'a ideal)
        : ('a ideal list, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
      val r = PolyIdeal.ringOf (#ideal id)
    in
      mapDec fctx
        (fn tsets =>
          List.map (fn ts => wrap fctx (PolyIdeal.fromGens fctx (r, #polys ts))) tsets)
        (PolyIdeal.triangularDecomposition
          (CommAlgBudget.fromMathBudget bdg) fctx factorUni (#ideal id))
    end

  fun Variety
        (bdg : MathBudget.t,
         factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list,
         id : 'a ideal)
        : ('a vector list, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
    in
      mapDec fctx (fn pts => pts)
        (PolyIdeal.variety (CommAlgBudget.fromMathBudget bdg) fctx factorUni (#ideal id))
    end

  fun VarietyAlgClosure
        (bdg : MathBudget.t,
         ac : 'k AlgClosure.closure,
         id : 'k ideal)
        : ('k AlgClosure.closure * 'k AlgClosure.elt vector list, 'k MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
    in
      mapDec fctx (fn res => res)
        (PolyIdeal.varietyAlgClosure (CommAlgBudget.fromMathBudget bdg) (ac, #ideal id))
    end

  fun Normalization
        (bdg : MathBudget.t,
         factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list,
         id : 'a ideal)
        : ({spec : MPoly.ring_spec, relations : 'a MPoly.mpoly list}, 'a MPoly.mpoly list) MathError.decision =
    let
      val fctx = #field id
    in
      mapDec fctx (fn nr => {spec = #algebraSpec nr, relations = #relations nr})
        (PolyIdeal.normalization (CommAlgBudget.fromMathBudget bdg) fctx factorUni (#ideal id))
    end
end
