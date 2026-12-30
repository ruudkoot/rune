(* Typed Magma V2.30 Groebner basis facade (`H115`: `GB`), dispatching directly
   to `GroebnerCtx`, `F4`, `Fglm`, `GbWalk`, `HilbertGb`, and `PolyIdeal`.

   Implements: MAGMA_GB *)
structure MagmaGB :> MAGMA_GB =
struct
  datatype gb_engine =
      AutoEngine
    | BuchbergerEngine
    | F4Engine
    | FglmEngine
    | WalkEngine
    | HilbertEngine

  type gb_options = {
    engine : gb_engine,
    budget : MathBudget.t
  }

  val defaultOptions : gb_options = {
    engine = AutoEngine,
    budget = MathBudget.default
  }

  fun toMPs (rCtx : 'a RingCtx.ring_ctx) (ps : 'a GroebnerCtx.poly list) : 'a MPoly.mpoly list =
    List.map (GroebnerCtx.toMPoly rCtx) ps

  fun fromMPs (rCtx : 'a RingCtx.ring_ctx) (r : GroebnerCtx.ring) (ps : 'a MPoly.mpoly list)
        : 'a GroebnerCtx.poly list =
    List.map (fn p => GroebnerCtx.fromMPoly rCtx (r, p)) ps

  fun mapBasisInfo (rCtx : 'a RingCtx.ring_ctx)
        (d : ('a GroebnerCtx.basis_info, 'a GroebnerCtx.partial_info) MathError.decision)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    case d of
      MathError.Decided info => MathError.Decided (toMPs rCtx (#basis info))
    | MathError.Undetermined {reason, partial} =>
        MathError.Undetermined {reason = reason, partial = toMPs rCtx (#partialBasis partial)}

  fun mapF4Decision (rCtx : 'a RingCtx.ring_ctx)
        (d : ('a F4.stats, 'a F4.partial) MathError.decision)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    case d of
      MathError.Decided st => MathError.Decided (toMPs rCtx (#basis st))
    | MathError.Undetermined {reason, partial} =>
        MathError.Undetermined {reason = reason, partial = toMPs rCtx (#partialBasis partial)}

  fun mapPolyListPartial (rCtx : 'a RingCtx.ring_ctx) (f : 'b -> 'a GroebnerCtx.poly list)
        (d : ('b, 'a GroebnerCtx.poly list) MathError.decision)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    case d of
      MathError.Decided v => MathError.Decided (toMPs rCtx (f v))
    | MathError.Undetermined {reason, partial} =>
        MathError.Undetermined {reason = reason, partial = toMPs rCtx partial}

  fun GroebnerBasis
        (opts : gb_options,
         fctx : 'a RingCtx.field_ctx,
         r : GroebnerCtx.ring,
         gens : 'a MPoly.mpoly list)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val gBdg = GroebnerCtx.fromMathBudget (#budget opts)
      val caBdg = CommAlgBudget.fromMathBudget (#budget opts)
      val n = Vector.length (#vars (#spec r))
      val isGlob = GroebnerCtx.isGlobalOrder (n, #order r)
      fun runViaGrevLex (convertFn : 'a GroebnerCtx.poly list -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision) =
        let
          val () =
            if isGlob then ()
            else MathError.raiseError (MathError.Domain, "MagmaGB.GroebnerBasis",
                   "order conversion engine requires a global monomial order")
          val rGrev : GroebnerCtx.ring = {spec = #spec r, order = GroebnerCtx.GrevLex}
          val gGensGrev = fromMPs rCtx rGrev gens
        in
          case F4.groebner caBdg F4.defaultOptions fctx (rGrev, gGensGrev) of
            MathError.Undetermined {reason, partial} =>
              MathError.Undetermined {reason = reason, partial = toMPs rCtx (#partialBasis partial)}
          | MathError.Decided st =>
              let
                val grevGb = #basis st
              in
                if List.null grevGb then MathError.Decided []
                else
                  case #order r of
                    GroebnerCtx.GrevLex => MathError.Decided (toMPs rCtx grevGb)
                  | _ => convertFn grevGb
              end
        end
    in
      case #engine opts of
        BuchbergerEngine =>
          mapBasisInfo rCtx (GroebnerCtx.groebnerField gBdg fctx (r, fromMPs rCtx r gens))
      | F4Engine =>
          mapF4Decision rCtx (F4.groebner caBdg F4.defaultOptions fctx (r, fromMPs rCtx r gens))
      | AutoEngine =>
          if isGlob then
            mapF4Decision rCtx (F4.groebner caBdg F4.defaultOptions fctx (r, fromMPs rCtx r gens))
          else
            mapBasisInfo rCtx (GroebnerCtx.groebnerField gBdg fctx (r, fromMPs rCtx r gens))
      | FglmEngine =>
          runViaGrevLex (fn grevGb =>
            mapPolyListPartial rCtx #basis
              (Fglm.convert caBdg fctx {sourceGb = grevGb, targetOrder = #order r}))
      | WalkEngine =>
          runViaGrevLex (fn grevGb =>
            mapPolyListPartial rCtx #basis
              (GbWalk.walk caBdg fctx
                {sourceGb = grevGb, targetOrder = #order r, mode = GbWalk.FractalWalk}))
      | HilbertEngine =>
          runViaGrevLex (fn grevGb =>
            mapPolyListPartial rCtx #basis
              (HilbertGb.changeOrderDriven caBdg fctx {sourceGb = grevGb, targetOrder = #order r}))
    end

  fun GroebnerBasisZ
        (opts : gb_options,
         r : GroebnerCtx.ring,
         gens : IntInf.int MPoly.mpoly list)
        : (IntInf.int MPoly.mpoly list, IntInf.int MPoly.mpoly list) MathError.decision =
    let
      val ectx = RingCtx.intEuclideanCtx
      val rCtx = #ring ectx
      val gBdg = GroebnerCtx.fromMathBudget (#budget opts)
      val gGens = fromMPs rCtx r gens
    in
      mapBasisInfo rCtx (GroebnerCtx.groebnerEuclidean gBdg ectx (r, gGens))
    end

  fun NormalForm
        (fctx : 'a RingCtx.field_ctx,
         r : GroebnerCtx.ring,
         f : 'a MPoly.mpoly,
         gb : 'a MPoly.mpoly list)
        : 'a MPoly.mpoly =
    let
      val rCtx = #ring fctx
      val gf = GroebnerCtx.fromMPoly rCtx (r, f)
      val gGb = fromMPs rCtx r gb
    in
      GroebnerCtx.toMPoly rCtx (GroebnerCtx.normalFormField fctx (gf, gGb))
    end

  fun ChangeOrder
        (opts : gb_options,
         fctx : 'a RingCtx.field_ctx,
         {sourceRing, sourceGb, targetOrder}
           : {sourceRing : GroebnerCtx.ring,
              sourceGb : 'a MPoly.mpoly list,
              targetOrder : GroebnerCtx.mono_order})
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val caBdg = CommAlgBudget.fromMathBudget (#budget opts)
      val gBdg = GroebnerCtx.fromMathBudget (#budget opts)
      val n = Vector.length (#vars (#spec sourceRing))
      val tgtGlob = GroebnerCtx.isGlobalOrder (n, targetOrder)
      val rTgt : GroebnerCtx.ring = {spec = #spec sourceRing, order = targetOrder}
      val gSrc = List.filter (fn p => not (GroebnerCtx.isZero p)) (fromMPs rCtx sourceRing sourceGb)
    in
      if List.null gSrc then
        MathError.Decided []
      else
        case #engine opts of
          FglmEngine =>
            mapPolyListPartial rCtx #basis
              (Fglm.convert caBdg fctx {sourceGb = gSrc, targetOrder = targetOrder})
        | WalkEngine =>
            mapPolyListPartial rCtx #basis
              (GbWalk.walk caBdg fctx
                {sourceGb = gSrc, targetOrder = targetOrder, mode = GbWalk.FractalWalk})
        | HilbertEngine =>
            mapPolyListPartial rCtx #basis
              (HilbertGb.changeOrderDriven caBdg fctx
                {sourceGb = gSrc, targetOrder = targetOrder})
        | F4Engine =>
            mapF4Decision rCtx (F4.groebner caBdg F4.defaultOptions fctx (rTgt, fromMPs rCtx rTgt sourceGb))
        | BuchbergerEngine =>
            mapBasisInfo rCtx (GroebnerCtx.groebnerField gBdg fctx (rTgt, fromMPs rCtx rTgt sourceGb))
        | AutoEngine =>
            if tgtGlob andalso GroebnerCtx.isGlobalOrder (n, #order sourceRing) then
              if Fglm.isZeroDimensional gSrc then
                mapPolyListPartial rCtx #basis
                  (Fglm.convert caBdg fctx {sourceGb = gSrc, targetOrder = targetOrder})
              else
                mapPolyListPartial rCtx #basis
                  (GbWalk.walk caBdg fctx
                    {sourceGb = gSrc, targetOrder = targetOrder, mode = GbWalk.FractalWalk})
            else
              mapBasisInfo rCtx (GroebnerCtx.groebnerField gBdg fctx (rTgt, fromMPs rCtx rTgt sourceGb))
    end

  fun EliminationIdeal
        (opts : gb_options,
         fctx : 'a RingCtx.field_ctx,
         r : GroebnerCtx.ring,
         gens : 'a MPoly.mpoly list,
         keepFromIdx : int)
        : ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val n = Vector.length (#vars (#spec r))
      val () =
        if keepFromIdx < 0 orelse keepFromIdx > n then
          MathError.raiseError (MathError.Domain, "MagmaGB.EliminationIdeal",
            "keepFromIdx out of range")
        else ()
    in
      case #engine opts of
        BuchbergerEngine =>
          let
            val gBdg = GroebnerCtx.fromMathBudget (#budget opts)
            val gGens = fromMPs rCtx r gens
          in
            mapBasisInfo rCtx (GroebnerCtx.eliminateField gBdg fctx (r, gGens, keepFromIdx))
          end
      | _ =>
          if keepFromIdx = 0 then
            GroebnerBasis (opts, fctx, r, gens)
          else
            let
              val caBdg = CommAlgBudget.fromMathBudget (#budget opts)
              val id0 = PolyIdeal.fromGens fctx (r, gens)
              val elimVars = List.tabulate (keepFromIdx, fn i => i)
            in
              case PolyIdeal.eliminate caBdg fctx (id0, elimVars) of
                MathError.Undetermined {reason, partial} =>
                  MathError.Undetermined {reason = reason, partial = toMPs rCtx partial}
              | MathError.Decided elimId =>
                  (case PolyIdeal.groebnerBasis caBdg fctx elimId of
                     MathError.Undetermined {reason, partial} =>
                       MathError.Undetermined {reason = reason, partial = toMPs rCtx partial}
                   | MathError.Decided (_, gb) =>
                       MathError.Decided (toMPs rCtx gb))
            end
    end
end
