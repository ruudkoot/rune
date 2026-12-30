(* Typed Magma V2.30 Lie algebra and universal enveloping algebra facade
   (`H110`: `MagmaAlgLie`), dispatching directly to `LieAlg`, `LieStruct`,
   `Uea`, and `Cartan`.

   Implements: MAGMA_ALG_LIE where type root_dtm = RootDatum.t and type 'k alg = 'k LieAlg.t and type 'k ideal = 'k LieAlg.ideal and type cartan_type_kind = LieAlg.cartan_type_kind and type 'k fp_lie = 'k LieAlg.fp_lie and type 'k fp_truncation = 'k LieAlg.fp_truncation and type 'k chevalley_basis = 'k LieStruct.chevalley_basis and type 'k nilpotent_orbit = 'k LieStruct.nilpotent_orbit and type 'k uea = 'k Uea.t and type 'k uea_elt = 'k Uea.elt *)
structure MagmaAlgLie :>
  MAGMA_ALG_LIE
    where type root_dtm = RootDatum.t
    and type 'k alg = 'k LieAlg.t
    and type 'k ideal = 'k LieAlg.ideal
    and type cartan_type_kind = LieAlg.cartan_type_kind
    and type 'k fp_lie = 'k LieAlg.fp_lie
    and type 'k fp_truncation = 'k LieAlg.fp_truncation
    and type 'k chevalley_basis = 'k LieStruct.chevalley_basis
    and type 'k nilpotent_orbit = 'k LieStruct.nilpotent_orbit
    and type 'k uea = 'k Uea.t
    and type 'k uea_elt = 'k Uea.elt =
struct
  type budget = LieBudget.t
  type root_dtm = RootDatum.t
  type 'k alg = 'k LieAlg.t
  type 'k ideal = 'k LieAlg.ideal
  type cartan_type_kind = LieAlg.cartan_type_kind
  type 'k fp_lie = 'k LieAlg.fp_lie
  type 'k fp_truncation = 'k LieAlg.fp_truncation
  type 'k chevalley_basis = 'k LieStruct.chevalley_basis
  type 'k nilpotent_orbit = 'k LieStruct.nilpotent_orbit
  type 'k uea = 'k Uea.t
  type 'k uea_elt = 'k Uea.elt

  val DefaultBudget = LieBudget.default

  val LieAlgebra = LieAlg.fromStructureConstants
  val LieAlgebraFromRootDatum = LieAlg.chevalley
  val MatrixLieAlgebra = LieAlg.fromMatrixGenerators
  val SimpleLieAlgebra = LieAlg.simpleByName
  val GeneralLinearLieAlgebra = LieAlg.gl
  val SpecialLinearLieAlgebra = LieAlg.sl
  val OrthogonalLieAlgebra = LieAlg.so
  val SymplecticLieAlgebra = LieAlg.sp
  val AbelianLieAlgebra = LieAlg.abelian
  val CartanTypeLieAlgebra = LieAlg.cartanTypeModular
  val FreeLieAlgebra = LieAlg.freeLie
  val TruncateFPLie = LieAlg.fpTruncate
  val Dimension = LieAlg.dim
  val Bracket = LieAlg.bracket

  fun Subalgebra (bdg : budget) (arg : 'k alg * 'k vector list)
        : 'k alg * ('k vector, 'k vector) MathMap.hom =
    let
      val {subalg, inclusion, ...} = LieAlg.subalgebra bdg arg
    in
      (subalg, inclusion)
    end

  val Ideal = LieAlg.ideal

  fun Quotient (arg : 'k alg * 'k ideal) : 'k alg * ('k vector, 'k vector) MathMap.hom =
    let
      val {quot, projection, ...} = LieAlg.quotient arg
    in
      (quot, projection)
    end

  val IsLieAlgebra = LieStruct.isLieAlgebra
  val DerivedSeries = LieStruct.derivedSeries
  val LowerCentralSeries = LieStruct.lowerCentralSeries
  val UpperCentralSeries = LieStruct.upperCentralSeries
  val SolvableRadical = LieStruct.solvableRadical
  val Nilradical = LieStruct.nilradical
  val KillingMatrix = LieStruct.killingForm
  val IsSemisimple = LieStruct.isSemisimple
  val IsReductive = LieStruct.isReductive
  val IsSolvable = LieStruct.isSolvable
  val IsNilpotent = LieStruct.isNilpotent
  val CartanSubalgebra = LieStruct.cartanSubalgebra

  fun RootSpaceDecomposition (bdg : budget) (arg : 'k alg * 'k VecSpace.t)
        : 'k vector list * 'k vector list list =
    let
      val {rootSpaces, ...} = LieStruct.rootSpaceDecomposition bdg arg
    in
      (List.map #root rootSpaces, List.map #basis rootSpaces)
    end

  val ChevalleyBasis = LieStruct.chevalleyBasis

  fun LeviDecomposition (bdg : budget) (l : 'k alg) : 'k alg * 'k alg =
    let
      val {leviSubalg, radicalSubalg, ...} = LieStruct.leviDecomposition bdg l
    in
      (leviSubalg, radicalSubalg)
    end

  fun SemisimpleType (bdg : budget) (l : 'k alg) : string =
    Cartan.formatName (LieStruct.semisimpleType bdg l)

  fun ReductiveType (bdg : budget) (l : 'k alg) : string * int =
    let
      val {semisimple, toralDim, ...} = LieStruct.reductiveType bdg l
    in
      (Cartan.formatName semisimple, toralDim)
    end

  val NilpotentOrbits = LieStruct.nilpotentOrbits
  val UniversalEnvelopingAlgebra = Uea.make
  val CasimirElement = Uea.casimirElement
end
