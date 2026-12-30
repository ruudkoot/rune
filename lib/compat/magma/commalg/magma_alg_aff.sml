(* Typed Magma V2.30 affine algebra facade (`H118`: `AlgAff`), dispatching
   directly to `AffineAlg`.

   Implements: MAGMA_ALG_AFF *)
structure MagmaAlgAff :> MAGMA_ALG_AFF =
struct
  type 'a alg_aff = {
    field : 'a RingCtx.field_ctx,
    alg : 'a AffineAlg.alg
  }

  type 'a alg_aff_elt = 'a AffineAlg.elt

  fun toMPs (fctx : 'a RingCtx.field_ctx) (ps : 'a GroebnerCtx.poly list) : 'a MPoly.mpoly list =
    List.map (GroebnerCtx.toMPoly (#ring fctx)) ps

  fun AffineAlgebra
        (bdg : MathBudget.t,
         fctx : 'a RingCtx.field_ctx,
         r : GroebnerCtx.ring,
         rels : 'a MPoly.mpoly list)
        : ('a alg_aff, 'a MPoly.mpoly list) MathError.decision =
    case AffineAlg.init (CommAlgBudget.fromMathBudget bdg) fctx (r, rels) of
      MathError.Decided a => MathError.Decided {field = fctx, alg = a}
    | MathError.Undetermined {reason, partial} =>
        MathError.Undetermined {reason = reason, partial = toMPs fctx partial}

  fun Elt (a : 'a alg_aff, p : 'a MPoly.mpoly) : 'a alg_aff_elt =
    AffineAlg.fromMPoly (#alg a, p)

  fun NormalForm (x : 'a alg_aff_elt) : 'a MPoly.mpoly =
    AffineAlg.lift x

  fun Dimension (a : 'a alg_aff) : int =
    AffineAlg.dimension (#alg a)

  fun IsFiniteDimensional (a : 'a alg_aff) : bool =
    AffineAlg.isFiniteDimensional (#alg a)

  fun VectorSpaceBasis (a : 'a alg_aff) : 'a alg_aff_elt vector option =
    AffineAlg.vectorSpaceBasis (#alg a)

  fun RepresentationMatrix (a : 'a alg_aff, x : 'a alg_aff_elt) : 'a MatCtx.mat option =
    AffineAlg.representationMatrix (#alg a, x)

  fun MinimalPolynomial (a : 'a alg_aff, x : 'a alg_aff_elt) : 'a PolyCtx.poly option =
    AffineAlg.minimalPolynomial (#alg a, x)

  fun NoetherNormalisation (bdg : MathBudget.t, rng : Random.gen, a : 'a alg_aff)
        : ({freeVars : int list, transform : 'a MPoly.mpoly vector} * Random.gen,
           'a MPoly.mpoly list) MathError.decision =
    case AffineAlg.noetherNormalization (CommAlgBudget.fromMathBudget bdg) (rng, #alg a) of
      MathError.Decided (nn, rng') =>
        MathError.Decided ({freeVars = #freeVars nn, transform = #transform nn}, rng')
    | MathError.Undetermined {reason, partial} =>
        MathError.Undetermined {reason = reason, partial = toMPs (#field a) partial}

  fun Hom (src : 'a alg_aff, dst : 'a alg_aff, images : 'a alg_aff_elt vector)
        : ('a alg_aff_elt, 'a alg_aff_elt) MathMap.hom =
    AffineAlg.hom (#alg src, #alg dst, images)
end
