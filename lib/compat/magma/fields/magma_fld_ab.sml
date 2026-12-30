(* Magma V2.30 typed compatibility facades for Class Field Theory (`H41`),
   Etale Algebras over `Q` (`H42`), and Dirichlet and Hecke Characters (`H43`).

   Implements: MAGMA_FLD_AB where type rcg = Bnr.t *)
structure MagmaFldAb :>
  MAGMA_FLD_AB
    where type rcg = Bnr.t =
struct
  type rcg = Bnr.t
  type fld_ab = NfExt.abelian_ext

  fun RayClassGroup (b : Bnf.t, modl : Ideal.modulus) : rcg =
    Bnr.init (b, modl, true)

  val RayClassGroupAbelian = Bnr.group
  val RayClassNumber = Bnr.classNo
  val AbelianExtension = NfExt.abelianExtension

  fun Conductor (ext : fld_ab) : Ideal.modulus = #conductor ext
  fun Discriminant (ext : fld_ab) = #disc ext
  fun Degree (ext : fld_ab) : IntInf.int = #degree ext
  fun GaloisGroup (ext : fld_ab) : AbelianGroup.t = #galoisGroup ext
  fun ArtinMap (ext : fld_ab, idl : Ideal.t) : AbelianGroup.elt = (#artinMap ext) idl

  val DefiningEquations = NfExt.abelianDefiningPolys
  val NormGroup = Rnf.normGroup
  val IsAbelian = Rnf.isAbelian
  val IsGalois = Bnr.isGalois
  val KummerExtension = Rnf.kummer
  val StarkUnits = Bnr.starkUnit
  val Compositum = Bnr.compositum
  val GrunwaldWang = Bnr.grunwaldWang
end

(* Magma V2.30 typed Etale Algebras over `Q` compatibility facade (`H42`).

   Implements: MAGMA_ALG_ET_Q where type alg = EtaleAlg.t and type elt = EtaleAlg.elt and type ord = EtaleAlg.order and type idl = EtaleAlg.ideal *)
structure MagmaAlgEtQ :>
  MAGMA_ALG_ET_Q
    where type alg = EtaleAlg.t
    and type elt = EtaleAlg.elt
    and type ord = EtaleAlg.order
    and type idl = EtaleAlg.ideal =
struct
  type alg = EtaleAlg.t
  type elt = EtaleAlg.elt
  type ord = EtaleAlg.order
  type idl = EtaleAlg.ideal
  type picard_data = EtaleAlg.picard_data
  type icm_data = EtaleAlg.icm_data

  fun EtaleAlgebra (poly : IntPoly.t) : alg = EtaleAlg.fromPoly (poly, 128)
  fun EtaleAlgebraRat (poly : RatPoly.t) : alg = EtaleAlg.fromRatPoly (poly, 128)

  val EtaleAlgebraFromFields = EtaleAlg.fromFields
  val Components = EtaleAlg.components
  val Dimension = EtaleAlg.dimension
  val OrthogonalIdempotents = EtaleAlg.idempotents
  val Discriminant = EtaleAlg.discriminant
  val MaximalOrder = EtaleAlg.maximalOrder
  val EquationOrder = EtaleAlg.equationOrder
  val Order = EtaleAlg.orderFromGens
  val Basis = EtaleAlg.orderBasis
  val Index = EtaleAlg.orderIndex
  val Conductor = EtaleAlg.conductor
  val TraceDualIdeal = EtaleAlg.traceDual
  val IsGorenstein = EtaleAlg.isGorenstein
  val IsBass = EtaleAlg.isBass
  val OverOrders = EtaleAlg.overorders
  val Ideal = EtaleAlg.idealFromGens
  val ColonIdeal = EtaleAlg.colonIdeal
  val MultiplicatorRing = EtaleAlg.multiplicatorRing
  val IsInvertible = EtaleAlg.isInvertible
  val IsWeakEquivalent = EtaleAlg.isWeaklyEquivalent
  val WKICM = EtaleAlg.weakEquivalenceClasses
  val PicardGroup = EtaleAlg.picardGroup
  val ICM = EtaleAlg.idealClassMonoid

  fun IsIsomorphic (ord : ord, i1 : idl, i2 : idl) : bool * elt option =
    case EtaleAlg.isIsomorphicIdeal (ord, i1, i2) of
      SOME a => (true, SOME a)
    | NONE => (false, NONE)

  val Norm = EtaleAlg.norm
  val Trace = EtaleAlg.trace
  val MinimalPolynomial = EtaleAlg.minPoly
end

(* Magma V2.30 typed Dirichlet and Hecke Characters compatibility facade (`H43`).

   Implements: MAGMA_GRP_DRCH where type drch_grp = ZnStar.group and type drch_elt = ZnStar.dchar and type gchar_grp = GChar.t and type gchar_elt = GChar.chi *)
structure MagmaGrpDrch :>
  MAGMA_GRP_DRCH
    where type drch_grp = ZnStar.group
    and type drch_elt = ZnStar.dchar
    and type gchar_grp = GChar.t
    and type gchar_elt = GChar.chi =
struct
  type drch_grp = ZnStar.group
  type drch_elt = ZnStar.dchar
  type hecke_grp = NfExt.hecke_group
  type hecke_elt = NfExt.hecke_char
  type gchar_grp = GChar.t
  type gchar_elt = GChar.chi

  val DirichletGroup = NfExt.dirichletGroup
  val Modulus = ZnStar.modulus
  val Elements = NfExt.dirichletElements
  val ConreyCharacter = NfExt.dirichletFromConrey
  val Conductor = NfExt.dirichletConductor
  val Order = NfExt.dirichletOrder
  val IsPrimitive = NfExt.dirichletIsPrimitive
  val IsOdd = ZnStar.charIsOdd
  val Evaluate = NfExt.dirichletEval
  val EvaluateRational = NfExt.dirichletEvalRat

  fun GaussSum (prec : int) (g : drch_grp, chi : drch_elt) : ComplexBall.t =
    ZnStar.charGauss prec (g, chi, IntInf.fromInt 1)

  val Multiply = ZnStar.charMul
  val Conjugate = ZnStar.charConj
  val AssociatedPrimitiveCharacter = ZnStar.charToPrimitive
  val KroneckerCharacter = ZnStar.charToKronecker
  val HeckeCharacterGroup = NfExt.heckeGroup
  val HeckeElements = NfExt.heckeElements
  val HeckeConductor = NfExt.heckeConductor
  val HeckeOrder = NfExt.heckeOrder
  val HeckeEvaluate = NfExt.heckeEval
  val HeckeRootNumber = NfExt.heckeRootNumber
  val GrossencharacterGroup = GChar.init
  val GrossencharacterAlgebraic = GChar.algebraic
  val GrossencharacterEvaluate = GChar.eval
  val GrossencharacterConductor = GChar.conductor
end
