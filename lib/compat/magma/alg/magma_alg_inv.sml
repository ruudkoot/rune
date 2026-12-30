(* Typed Magma V2.30 algebra-with-involution compatibility facade
   (`H96`: `*`-algebras), dispatching directly to `InvAlg`.

   Implements: MAGMA_ALG_INV where type 'k alg = 'k InvAlg.t and type 'k elt = 'k InvAlg.elt and type 'k taft_decomp = 'k InvAlg.taft_decomp *)
structure MagmaAlgInv :>
  MAGMA_ALG_INV
    where type 'k alg = 'k InvAlg.t
    and type 'k elt = 'k InvAlg.elt
    and type 'k taft_decomp = 'k InvAlg.taft_decomp =
struct
  type budget = NcalgBudget.t
  type 'k alg = 'k InvAlg.t
  type 'k elt = 'k InvAlg.elt
  type 'k taft_decomp = 'k InvAlg.taft_decomp

  datatype star_type =
      SymplecticStar
    | OrthogonalStar
    | UnitaryStar
    | ExchangeStar

  fun toStarType (st : InvAlg.star_simple_type) : star_type =
    case st of
      InvAlg.SymplecticStar => SymplecticStar
    | InvAlg.OrthogonalStar => OrthogonalStar
    | InvAlg.UnitaryStar => UnitaryStar
    | InvAlg.ExchangeStar => ExchangeStar

  val StarAlgebra = InvAlg.fromMatrixGensAndStar
  val AdjointAlgebra = InvAlg.adjointAlgebra
  val Dimension = InvAlg.dim
  val Star = InvAlg.star
  val SymmetricSpace = InvAlg.symmetricSpace
  val SkewSymmetricSpace = InvAlg.skewSymmetricSpace
  val TaftDecomposition = InvAlg.taftDecomposition
  val RecogniseStarAlgebra = InvAlg.taftDecompositionFinite

  fun SimpleStarType
        (bdg : budget)
        (ffCtx : 'k RingCtx.finite_field_ctx)
        (rng : Random.gen, a : 'k alg) : star_type * Random.gen =
    let
      val (st, rng') = InvAlg.classifySimpleStar bdg ffCtx (rng, a)
    in
      (toStarType st, rng')
    end

  fun IsometryGroup
        (bdg : budget)
        (ffCtx : 'k RingCtx.finite_field_ctx)
        (rng : Random.gen, forms : 'k MatCtx.mat list) : 'k MatCtx.mat list * Random.gen =
    let
      val (ig, rng') = InvAlg.isometryGroup bdg ffCtx (rng, forms)
    in
      (#generators ig, rng')
    end

  fun PseudoIsometryGroup
        (bdg : budget)
        (ffCtx : 'k RingCtx.finite_field_ctx)
        (rng : Random.gen, forms : 'k MatCtx.mat list) : 'k MatCtx.mat list * Random.gen =
    let
      val (ig, rng') = InvAlg.pseudoIsometryGroup bdg ffCtx (rng, forms)
    in
      (#generators ig, rng')
    end
end
