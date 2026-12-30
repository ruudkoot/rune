(* Typed Magma V2.30 root datum compatibility facade (`H107`: `MagmaRootDtm`),
   dispatching directly to `RootDatum`.

   Implements: MAGMA_ROOT_DTM where type root_dtm = RootDatum.t and type isogeny_type = RootDatum.isogeny_type and type datum_hom = RootDatum.datum_hom *)
structure MagmaRootDtm :>
  MAGMA_ROOT_DTM
    where type root_dtm = RootDatum.t
    and type isogeny_type = RootDatum.isogeny_type
    and type datum_hom = RootDatum.datum_hom =
struct
  type budget = LieBudget.t
  type root_dtm = RootDatum.t
  type isogeny_type = RootDatum.isogeny_type
  type datum_hom = RootDatum.datum_hom

  val DefaultBudget = LieBudget.default

  val RootDatum = RootDatum.fromName

  fun RootDatumFromMatrices (bdg : budget) (simpleRoots : IntMat.t, simpleCoroots : IntMat.t) : root_dtm =
    RootDatum.fromRootsAndCoroots bdg {simpleRoots = simpleRoots, simpleCoroots = simpleCoroots}

  fun IrreducibleRootDatum (bdg : budget) (family : string, r : int, isog : isogeny_type) : root_dtm =
    if r < 1 then
      MathError.raiseError (MathError.Domain, "MagmaRootDtm.IrreducibleRootDatum",
        "rank must be positive")
    else
      let
        val rd = RootDatum.fromName bdg (family ^ Int.toString r, isog)
      in
        if RootDatum.isIrreducible rd then rd
        else
          MathError.raiseError (MathError.Domain, "MagmaRootDtm.IrreducibleRootDatum",
            "specified Cartan family and rank is not irreducible")
      end

  fun TwistedRootDatum (bdg : budget) (name : string, isog : isogeny_type, order : int, perm : Perm.t) : root_dtm =
    RootDatum.twisted bdg (name, isog, RootDatum.Twisted {order = order, perm = perm})

  val ToralRootDatum = RootDatum.toral
  val ExtendedRootDatum = RootDatum.extended
  val NonReducedBC = RootDatum.nonReducedBC
  val Dual = RootDatum.dual
  val DirectSum = RootDatum.directSum

  val Rank = RootDatum.rank
  val Dimension = RootDatum.dimension
  val CartanMatrix = RootDatum.cartanMatrix
  val IsogenyType = RootDatum.isogenyType
  val IsAdjoint = RootDatum.isAdjoint
  val IsSimplyConnected = RootDatum.isSimplyConnected
  val IsSemisimple = RootDatum.isSemisimple
  val IsTwisted = RootDatum.isTwisted
  val IsReduced = RootDatum.isReduced
  val FundamentalGroup = RootDatum.fundamentalGroup
  val IsogenyGroup = RootDatum.isogenyGroup
  val CoisogenyGroup = RootDatum.coisogenyGroup
  val SimpleRoots = RootDatum.simpleRoots
  val SimpleCoroots = RootDatum.simpleCoroots

  fun IsIsomorphic (pair : root_dtm * root_dtm) : bool * datum_hom option =
    case RootDatum.isIsomorphic pair of
      SOME h => (true, SOME h)
    | NONE => (false, NONE)

  fun IsIsogenous (pair : root_dtm * root_dtm) : bool * datum_hom option =
    case RootDatum.isIsogenous pair of
      SOME h => (true, SOME h)
    | NONE => (false, NONE)
end
