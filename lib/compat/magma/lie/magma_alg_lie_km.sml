(* Typed Magma V2.30 Kac-Moody Lie algebra compatibility facade (`H111`:
   `MagmaAlgLieKM`), dispatching directly to `KacMoody`.

   Implements: MAGMA_ALG_LIE_KM where type km_alg = KacMoody.t *)
structure MagmaAlgLieKM :>
  MAGMA_ALG_LIE_KM
    where type km_alg = KacMoody.t =
struct
  type budget = LieBudget.t
  type km_alg = KacMoody.t
  type km_root = KacMoody.km_root
  type weight_mult = KacMoody.weight_mult
  type affine_elt = KacMoody.affine_elt

  val DefaultBudget = LieBudget.default

  val KacMoodyLieAlgebra = KacMoody.fromGCM
  val AffineLieAlgebra = KacMoody.affineFromFiniteName
  val TwistedAffineLieAlgebra = KacMoody.twistedAffine
  val CartanMatrix = KacMoody.gcm
  val Rank = KacMoody.rank

  fun IsFiniteType (km : km_alg) : bool =
    KacMoody.kind km = KacMoody.FiniteType

  fun IsAffineType (km : km_alg) : bool =
    KacMoody.kind km = KacMoody.AffineType

  fun IsIndefiniteType (km : km_alg) : bool =
    KacMoody.kind km = KacMoody.IndefiniteType

  val IsSymmetrizable = KacMoody.isSymmetrizable
  val IsRealRoot = KacMoody.isRealRoot
  val IsImaginaryRoot = KacMoody.isImaginaryRoot
  val RootMultiplicity = KacMoody.rootMultiplicity
  val PositiveRootsUpToHeight = KacMoody.positiveRootsUpToHeight
  val NullRoot = KacMoody.nullRootOpt
  val CanonicalCentralElement = KacMoody.canonicalCentralOpt
  val AffineBracket = KacMoody.affineBracket
  val WeylKacCharacter = KacMoody.weylKacCharacter
end
