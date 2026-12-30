(* Magma V2.30 typed compatibility facades for Hyperelliptic Curves (`H137`),
   Modular Curves (`H140`), Small Modular Curves (`H141`), Congruence Subgroups
   of `PSL_2(R)` (`H142`), and Arithmetic Fuchsian Groups and Shimura Curves
   (`H143`).

   Implements: MAGMA_CRV_HYP where type 'a divisor = 'a JacHyp.divisor *)
structure MagmaCrvHyp :>
  MAGMA_CRV_HYP
    where type 'a divisor = 'a JacHyp.divisor =
struct
  type 'a curve = 'a Hyperell.curve
  type 'a point = 'a Hyperell.point
  type 'a change = 'a Hyperell.change
  type igusa_invs = Hyperell.igusa_invs
  type genus2_red = Hyperell.genus2_red
  type 'a divisor = 'a JacHyp.divisor
  type igusa_clebsch = JacHyp.igusa_clebsch
  type shioda_invs = JacHyp.shioda_invs
  type group_ff_result = JacHyp.group_ff_result
  type two_selmer_result = JacHyp.two_selmer_result
  type torsion_result = JacHyp.torsion_result
  type chabauty_result = JacHyp.chabauty_result
  type kummer_point = JacHyp.kummer_point
  type kummer_surface = JacHyp.kummer_surface
  type richelot_result = JacHyp.richelot_result

  fun HyperellipticCurve (p, q) = {p = p, q = q}
  val Discriminant = Hyperell.discQ
  val Genus = Hyperell.genus
  val IsOnCurve = Hyperell.isOnCurveCtx
  val Ordinate = Hyperell.ordinateQ
  val ChangeCurve = Hyperell.changeCurveCtx
  val ChangePoint = Hyperell.changePointCtx
  val ChangePointInv = Hyperell.changePointInvCtx
  val ComposeChange = Hyperell.changeComposeCtx
  val InvertChange = Hyperell.changeInvertCtx
  val Genus2Reduction = Hyperell.genus2Red
  val ReducedModel = Hyperell.red
  val MinimalWeierstrassModel = Hyperell.minimalModel
  val MinimalDiscriminant = Hyperell.minimalDisc
  val ExtremalModels = Hyperell.extremalModels
  val PadicFrobenius = Hyperell.padicFrobenius
  val FrobeniusCharacteristicPolynomial = Hyperell.charPoly
  val Genus2CharacteristicPolynomial = Hyperell.genus2CharPoly
  val BigPeriodMatrix = Hyperell.periods
  val RationalPoints = Hyperell.ratPoints
  val Automorphisms = Hyperell.auto

  fun IsIsomorphic (c1 : Rational.t curve, c2 : Rational.t curve) : bool * Rational.t change list =
    let
      val isos = Hyperell.isIsom (c1, c2)
    in
      (not (List.null isos), isos)
    end

  val ZeroDivisor = JacHyp.zero
  val IsZeroDivisor = JacHyp.isZero
  val MumfordU = JacHyp.mumfordU
  val MumfordV = JacHyp.mumfordV
  val JacobianElt = JacHyp.fromMumford
  val DivisorFromPoint = JacHyp.fromPoint
  val DivisorFromPointPair = JacHyp.fromPointPair
  val DivisorEqual = JacHyp.equal
  val DivisorNeg = JacHyp.neg
  val DivisorAdd = JacHyp.add
  val DivisorSub = JacHyp.sub
  val DivisorMul = JacHyp.mul
  val JacobianOrderFF = JacHyp.orderFF
  val LPolynomialFF = JacHyp.lPolyFF
  val AbelianGroupFF = JacHyp.groupStructureFF
  val IgusaClebschInvariants = JacHyp.igusaClebschInvariants
  val IgusaInvariants = JacHyp.igusaInvariants
  val AbsoluteInvariants = JacHyp.absoluteIgusaInvariants
  val ShiodaInvariants = JacHyp.shiodaInvariants
  val TwoSelmerGroup = JacHyp.twoSelmerGroup
  val TorsionSubgroup = JacHyp.torsionSubgroup
  val Chabauty0 = JacHyp.chabauty0
  val Chabauty = JacHyp.chabautyColeman
  val KummerSurface = JacHyp.kummerSurface
  val ToKummer = JacHyp.toKummer
  val IsOnKummer = JacHyp.isOnKummer
  val KummerDouble = JacHyp.kummerDouble
  val NaiveHeight = JacHyp.naiveHeight
  val CanonicalHeight = JacHyp.canonicalHeight
  val RichelotIsogenousSurfaces = JacHyp.richelotIsogeny
end

(* Magma V2.30 typed Modular Curves compatibility facade (`H140`).

   Implements: MAGMA_CRV_MOD *)
structure MagmaCrvMod :> MAGMA_CRV_MOD =
struct
  type poly_kind = ModCurve.poly_kind
  type modular_poly = ModCurve.modular_poly
  type curve_model = ModCurve.curve_model
  type x0_curve = ModCurve.x0_curve
  type lmfdb_hook = ModCurve.lmfdb_hook

  val jInvariantSeries = ModCurve.jSeries
  val EtaQuotientSeries = ModCurve.etaQuotient
  val ModularPolynomial = ModCurve.modularPoly
  fun ClassicalModularPolynomial (level : int) : modular_poly =
    ModCurve.modularPoly (ModCurve.Classical, level)
  fun AtkinModularPolynomial (level : int) : modular_poly =
    ModCurve.modularPoly (ModCurve.Atkin, level)
  fun CanonicalModularPolynomial (level : int) : modular_poly =
    ModCurve.modularPoly (ModCurve.Canonical, level)
  val EvaluateModularPolynomial = ModCurve.evalModularPolyCtx
  val EvaluateModularPolynomialQ = ModCurve.evalModularPolyQ
  val SpecializeX = ModCurve.specializeX
  val X0Genus = ModCurve.x0Genus
  val X0Invariants = ModCurve.x0Invariants
  val jInvariant = ModCurve.jMapGenus0
  val AtkinLehnerInvolution = ModCurve.atkinLehnerGenus0
  val AtkinLehnerInvolutionEll = ModCurve.atkinLehnerEll
  val ModuliCurves = ModCurve.moduliCurves
end

(* Magma V2.30 typed Small Modular Curves compatibility facade (`H141`).

   Implements: MAGMA_SMALL_MOD_CRV where type curve = SmallModCurve.curve and type lmfdb_hook = SmallModCurve.lmfdb_hook *)
structure MagmaSmallModCrv :>
  MAGMA_SMALL_MOD_CRV
    where type curve = SmallModCurve.curve
    and type lmfdb_hook = SmallModCurve.lmfdb_hook =
struct
  type curve = SmallModCurve.curve
  type lmfdb_hook = SmallModCurve.lmfdb_hook

  val SupportedLevels = SmallModCurve.supportedLevels
  val SmallModularCurve = SmallModCurve.smallModularCurve
  val jInvariant = SmallModCurve.jInvariant
  val AtkinLehnerInvolution = SmallModCurve.atkinLehner
  val IsogenousCurves = SmallModCurve.isogenyPair
end

(* Magma V2.30 typed Congruence Subgroups of `PSL_2(R)` compatibility facade (`H142`).

   Implements: MAGMA_GRP_PSL2 where type grp = CongSubgrp.t *)
structure MagmaGrpPSL2 :>
  MAGMA_GRP_PSL2
    where type grp = CongSubgrp.t =
struct
  type grp = CongSubgrp.t
  type mat = CongSubgrp.mat
  type edge_label = CongSubgrp.edge_label
  type farey_symbol = CongSubgrp.farey_symbol
  type domain_vertex = CongSubgrp.domain_vertex
  type cusp_info = CongSubgrp.cusp_info
  type word = CongSubgrp.word

  val PSL2Z = CongSubgrp.psl2z
  val Gamma0 = CongSubgrp.gamma0
  val Gamma1 = CongSubgrp.gamma1
  val Gamma = CongSubgrp.gamma
  val CongruenceSubgroup = CongSubgrp.fromPredicate
  val FromFareySymbol = CongSubgrp.fromFareySymbol
  val Meet = CongSubgrp.intersect
  val Name = CongSubgrp.name
  val Level = CongSubgrp.level
  val Index = CongSubgrp.index
  val Cusps = CongSubgrp.cusps
  val NumberOfCusps = CongSubgrp.numCusps
  val CuspWidth = CongSubgrp.cuspWidth
  val EquivalentCusps = CongSubgrp.cuspEquivalent
  val EllipticPoints = CongSubgrp.ellipticPoints
  val EllipticPointReps = CongSubgrp.ellipticReps
  val Genus = CongSubgrp.genus
  val FareySymbol = CongSubgrp.fareySymbol
  val Generators = CongSubgrp.generators
  val FundamentalDomain = CongSubgrp.fundamentalDomain
  val CosetRepresentatives = CongSubgrp.cosetReps
  val Contains = CongSubgrp.member
  val FindWord = CongSubgrp.wordDecomposition
  val EvaluateWord = CongSubgrp.evalWord
  val IsSubgroup = CongSubgrp.isSubgroup
  val IsEqual = CongSubgrp.equal
end

(* Magma V2.30 typed Arithmetic Fuchsian Groups and Shimura Curves compatibility facade (`H143`).

   Implements: MAGMA_GRP_PSL2_SHIM where type shimura = ShimuraCurve.t *)
structure MagmaGrpPSL2Shim :>
  MAGMA_GRP_PSL2_SHIM
    where type shimura = ShimuraCurve.t =
struct
  type shimura = ShimuraCurve.t
  type sl2_ball = ShimuraCurve.sl2_ball
  type su11_ball = ShimuraCurve.su11_ball
  type side_pairing = ShimuraCurve.side_pairing
  type vertex_cycle = ShimuraCurve.vertex_cycle
  type signature_data = ShimuraCurve.signature_data
  type fundamental_domain = ShimuraCurve.fundamental_domain

  val FuchsianGroup = ShimuraCurve.init
  val ShimuraCurve = ShimuraCurve.fromDiscLevel
  val QuaternionAlgebra = ShimuraCurve.algebra
  val QuaternionOrder = ShimuraCurve.order
  val Discriminant = ShimuraCurve.discriminant
  val Level = ShimuraCurve.level
  val ArithmeticVolumeOverPi = ShimuraCurve.eichlerAreaOverPi
  val ArithmeticVolume = ShimuraCurve.eichlerArea
  val EllipticCounts = ShimuraCurve.ellipticCounts
  val Genus = ShimuraCurve.genus
  val Signature = ShimuraCurve.curveSignature
  val EmbedSL2 = ShimuraCurve.embedSL2
  val ActUpperHalfPlane = ShimuraCurve.actH
  val ToUnitDisc = ShimuraCurve.toUnitDisc
  val FromUnitDisc = ShimuraCurve.fromUnitDisc
  val FundamentalDomain = ShimuraCurve.fundamentalDomain
  val ReduceToFundamentalDomain = ShimuraCurve.reducePoint
  val Group = ShimuraCurve.presentation
end
