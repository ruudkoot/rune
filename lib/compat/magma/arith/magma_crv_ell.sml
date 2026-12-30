(* Magma V2.30 typed compatibility facades for Elliptic Curves (`H131`),
   Elliptic Curves over Finite Fields (`H132`), Elliptic Curves over `Q` and
   Number Fields (`H133`), Elliptic Curves over Function Fields (`H134`),
   Models of Genus One Curves (`H135`), and Plane Quartics (`H136`).

   Implements: MAGMA_CRV_ELL where type curve_c = Ell.curve_c and type curve_padic = Ell.curve_padic *)
structure MagmaCrvEll :>
  MAGMA_CRV_ELL
    where type curve_c = Ell.curve_c
    and type curve_padic = Ell.curve_padic =
struct
  type 'a weierstrass = 'a Ell.weierstrass
  type 'a point = 'a Ell.point
  type 'a change = 'a Ell.change
  type 'a isogeny_map = 'a Ell.isogeny_map
  type curve_c = Ell.curve_c
  type curve_padic = Ell.curve_padic

  fun EllipticCurve (a1, a2, a3, a4, a6) =
    {a1 = a1, a2 = a2, a3 = a3, a4 = a4, a6 = a6}

  fun ShortWeierstrass (zero, a4, a6) =
    {a1 = zero, a2 = zero, a3 = zero, a4 = a4, a6 = a6}

  val EllipticCurveFromjInvariant = Ell.fromJCtx
  val Invariants = Ell.invariantsCtx
  val IsOnCurve = Ell.isOnCurveCtx
  val Add = Ell.addCtx
  val Neg = Ell.negCtx
  val Sub = Ell.subCtx
  val ScalarMul = Ell.mulCtx
  val WeierstrassChange = Ell.changeCurveCtx
  val TransformPoint = Ell.changePointCtx
  val TransformPointInv = Ell.changePointInvCtx
  val ComposeChange = Ell.changeComposeCtx
  val InvertChange = Ell.changeInvertCtx
  val DivisionPolynomial = Ell.divPolCtx
  val MultiplicationByMMap = Ell.xnCtx
  val IsogenyFromKernel = Ell.isogenyCtx
  val EvaluateIsogeny = Ell.isogenyApplyCtx
  val WeilPairing = Ell.weilPairingCtx

  val EllipticCurveC = Ell.initC
  val Periods = Ell.periods
  val QuasiPeriods = Ell.eta
  val EisensteinNumber = Ell.eisNum
  val WeierstrassP = Ell.wp
  val WeierstrassZeta = Ell.zeta
  val WeierstrassSigma = Ell.sigma
  val jInvariantC = Ell.ellJ
  val EllipticLogarithmC = Ell.pointToZ
  val EllipticExponentialC = Ell.zToPoint
  val EllipticCurvePadic = Ell.initPadic
end

(* Magma V2.30 typed Elliptic Curves over Finite Fields compatibility facade (`H132`).

   Implements: MAGMA_CRV_ELL_FF where type curve = Ell.curve_ff *)
structure MagmaCrvEllFF :>
  MAGMA_CRV_ELL_FF
    where type curve = Ell.curve_ff =
struct
  type curve = Ell.curve_ff
  type sea_hook = Ell.sea_hook
  type small_char_result = EllDescent.small_char_result
  type group_ff_result = EllDescent.group_ff_result
  type isogeny_graph_result = EllDescent.isogeny_graph_result

  val EllipticCurve = Ell.initFf
  val Cardinality = Ell.cardFf
  val SEA = Ell.cardFf
  val TraceOfFrobenius = Ell.traceFf
  val FrobeniusCharacteristicPolynomial = Ell.charPolyFf
  val AbelianGroup = Ell.groupFf
  val Log = Ell.logFf
  val TatePairing = Ell.tatePairingFf
  val IsSupersingular = Ell.isSupersingularFf
  val SupersingularjInvariant = Ell.supersingularJ
  val ModularEquation = Ell.modularEqn
  val SatohOrder = EllDescent.satohAgmOrder
  val AbelianGroupStructure = EllDescent.abelianGroupFF
  val IsogenyGraph = EllDescent.isogenyGraph
end

(* Magma V2.30 typed Elliptic Curves over `Q` and Number Fields compatibility facade (`H133`).

   Implements: MAGMA_CRV_ELL_QNF where type curve_q = Ell.curve_q and type curve_nf = Ell.curve_nf and type rank_ctx = Ell.rank_ctx *)
structure MagmaCrvEllQNF :>
  MAGMA_CRV_ELL_QNF
    where type curve_q = Ell.curve_q
    and type curve_nf = Ell.curve_nf
    and type rank_ctx = Ell.rank_ctx =
struct
  type curve_q = Ell.curve_q
  type curve_nf = Ell.curve_nf
  type rank_ctx = Ell.rank_ctx
  type rank_result = Ell.rank_result
  type local_red = Ell.local_red
  type global_red = Ell.global_red
  type ell_hook = Ell.ell_hook
  type db_entry = EllDb.entry
  type lmfdb_entry = EllDescent.lmfdb_entry
  type lmfdb_hook = EllDescent.lmfdb_hook
  type binary_quartic = EllDescent.binary_quartic
  type ternary_cubic = EllDescent.ternary_cubic
  type quadric_intersection = EllDescent.quadric_intersection
  type two_isogeny_result = EllDescent.two_isogeny_result
  type two_descent_result = EllDescent.two_descent_result
  type three_descent_result = EllDescent.three_descent_result
  type four_descent_result = EllDescent.four_descent_result
  type cassels_tate_result = EllDescent.cassels_tate_result
  type eight_descent_result = EllDescent.eight_descent_result
  type saturation_result = EllDescent.saturation_result
  type integral_points_result = EllDescent.integral_points_result

  val EllipticCurveQ = Ell.initQ
  val EllipticCurveFromEquation = Ell.fromEqn
  val WeierstrassModel = Ell.modelQ
  val Ordinate = Ell.ordinateQ
  val LocalInformation = Ell.localRed
  val ConductorInformation = Ell.globalRed
  val MinimalModel = Ell.minimalModel
  val MinimalDiscriminant = Ell.minimalDisc
  val IntegralModel = Ell.integralModel
  val MinimalTwist = Ell.minimalTwist
  val TamagawaNumber = Ell.tamagawa
  val RootNumber = Ell.rootNo
  val QuadraticTwist = Ell.twist
  val TorsionSubgroup = Ell.torsQ
  val PointOrder = Ell.orderQ
  val IsDivisible = Ell.isDivisible
  val NonSingularMultiple = Ell.nonSingularMultiple

  fun IsIsomorphic (e1 : curve_q, e2 : curve_q) : bool * Rational.t Ell.change option =
    case Ell.isIsomQ (e1, e2) of
      SOME ch => (true, SOME ch)
    | NONE => (false, NONE)

  fun HasComplexMultiplication (e : curve_q) : bool * IntInf.int option =
    case Ell.isCmQ e of
      SOME d => (true, SOME d)
    | NONE => (false, NONE)

  val IsogenyClass = Ell.isomatQ
  val IsogenyTree = Ell.isotreeQ
  val TraceOfFrobenius = Ell.ap
  val LSeriesCoefficient = Ell.ak
  val LSeriesCoefficients = Ell.an

  val ModularParametrization = Ell.taniyama
  val FormalDifferential = Ell.formalDiff
  val FormalLog = Ell.formalLog
  val FormalExp = Ell.formalExp
  val FormalW = Ell.formalW
  val FormalPoint = Ell.formalPoint
  val Height = Ell.height
  val HeightPairing = Ell.bil
  val HeightPairingMatrix = Ell.heightMatrix
  val LSeriesSpec = Ell.lSeriesSpec
  val LValueAtOne = Ell.l1
  val AnalyticRank = Ell.analyticRank
  val BSDConstant = Ell.bsd
  val ModularDegree = Ell.modDegree
  val ManinConstant = Ell.maninConstant
  val HeegnerPoint = EllDescent.heegnerPoint
  val HeegnerPointDirect = Ell.heegner
  val HeegnerDiscriminant = Ell.heegnerTwist
  val RankInit = Ell.rankInit
  val MordellWeilRank = Ell.rank
  val TwoCoverPoint = Ell.twoCover
  val Generators = Ell.generators
  val RationalPoints = Ell.ratPoints
  val PadicFrobenius = Ell.padicFrobenius
  val PadicS2 = Ell.padicS2
  val PadicLog = Ell.padicLog
  val PadicHeight = Ell.padicHeight
  val PadicHeightMatrix = Ell.padicHeightMatrix
  val PadicRegulator = Ell.padicRegulator

  val EvalBinaryQuartic = EllDescent.evalBinaryQuartic
  val EvalTernaryCubic = EllDescent.evalTernaryCubic
  val IsLocallySolvableQuartic = EllDescent.isLocallySolubleQuartic
  val TwoIsogenyDescent = EllDescent.twoIsogenyDescent
  val TwoDescent = EllDescent.twoDescent
  val ThreeDescent = EllDescent.threeDescent
  val FourDescent = EllDescent.fourDescent
  val CasselsTatePairing = EllDescent.casselsTatePairing
  val CasselsTateMatrix = EllDescent.casselsTateMatrix
  val EightDescent = EllDescent.eightDescent
  val Saturation = EllDescent.saturate
  val IntegralPoints = EllDescent.integralPoints
  val SIntegralPoints = EllDescent.sIntegralPoints
  val LookupCurve = EllDescent.lookupCurve

  val ParseCremonaLabel = EllDb.convertName
  val FormatCremonaLabel = EllDb.formatName
  val CremonaReference = EllDb.identify
  val SearchByName = EllDb.searchByName
  val SearchByConductor = EllDb.searchByConductor
  val ForEllipticCurves = EllDb.forEll

  val EllipticCurveNf = Ell.initNf
  val TorsionSubgroupNf = Ell.torsNf
  val LocalInformationNf = Ell.localRedNf
  val GlobalReductionNf = Ell.globalRedNf
end

(* Magma V2.30 typed Elliptic Curves over Function Fields compatibility facade (`H134`).

   Implements: MAGMA_CRV_ELL_FUN where type 'a curve = 'a EllFun.curve and type 'a alg_curve = 'a EllFun.alg_curve *)
structure MagmaCrvEllFun :>
  MAGMA_CRV_ELL_FUN
    where type 'a curve = 'a EllFun.curve
    and type 'a alg_curve = 'a EllFun.alg_curve =
struct
  type 'a curve = 'a EllFun.curve
  type 'a alg_curve = 'a EllFun.alg_curve
  type kodaira = EllFun.kodaira
  type reduction_type = EllFun.reduction_type
  type 'a place = 'a EllFun.place
  type 'a local_info = 'a EllFun.local_info
  type 'a conductor_divisor = 'a EllFun.conductor_divisor
  type 'a torsion_info = 'a EllFun.torsion_info
  type selmer_bound = EllFun.selmer_bound
  type l_function = EllFun.l_function
  type 'a alg_local_info = 'a EllFun.alg_local_info

  val EllipticCurveQ = EllFun.initQ
  val EllipticCurveFF = EllFun.initFf
  val BaseField = EllFun.field
  val WeierstrassModel = EllFun.model
  val Discriminant = EllFun.discriminant
  val jInvariant = EllFun.jInvariant
  val IsIsotrivial = EllFun.isIsotrivial
  val IsConstantCurve = EllFun.isConstant
  val IsOnCurve = EllFun.isOnCurve
  val PointEqual = EllFun.pointEqual
  val Add = EllFun.add
  val Neg = EllFun.neg
  val Sub = EllFun.sub
  val ScalarMul = EllFun.mul
  val ChangeCurve = EllFun.changeCurve
  val ChangePoint = EllFun.changePoint
  val KodairaToString = EllFun.kodairaToString
  val PlaceDegree = EllFun.placeDegree
  val LocalInformation = EllFun.localInformation
  val BadPlaces = EllFun.badPlaces
  val Conductor = EllFun.conductor
  val KodairaSymbol = EllFun.kodairaSymbol
  val TamagawaNumber = EllFun.tamagawaNumber
  val MinimalModel = EllFun.minimalModel
  val GeometricEulerCharacteristic = EllFun.geometricEulerChar
  val TorsionSubgroup = EllFun.torsionSubgroup
  val Height = EllFun.height
  val HeightPairing = EllFun.heightPairing
  val TwoSelmerGroup = EllFun.twoSelmerRank
  val LFunction = EllFun.lFunction
  val EllipticCurveAlgFun = EllFun.initAlgFun
  val AlgModel = EllFun.algModel
  val AlgAdd = EllFun.algAdd
  val AlgLocalInformation = EllFun.algLocalInformation
  val AlgConductor = EllFun.algConductor
end

(* Magma V2.30 typed Models of Genus One Curves compatibility facade (`H135`).

   Implements: MAGMA_CRV_G1 *)
structure MagmaCrvG1 :> MAGMA_CRV_G1 =
struct
  type 'a deg2 = 'a Genus1Model.deg2
  type 'a deg3 = 'a Genus1Model.deg3
  type 'a deg4 = 'a Genus1Model.deg4
  type 'a deg5 = 'a Genus1Model.deg5
  type 'a model = 'a Genus1Model.model
  type 'a invariants = 'a Genus1Model.invariants
  type 'a transform = 'a Genus1Model.transform
  type red_result = Genus1Model.red_result

  val Degree = Genus1Model.degree
  val GenusOneModelDeg2 = Genus1Model.makeDeg2
  val GenusOneModelDeg3 = Genus1Model.makeDeg3
  val GenusOneModelDeg4 = Genus1Model.makeDeg4
  val GenusOneModelDeg5 = Genus1Model.makeDeg5
  val GenusOneModelFromEllipticCurve = Genus1Model.fromEllipticCurve
  val PencilQuartic = Genus1Model.pencilQuartic
  val Equations = Genus1Model.pfaffians
  val Deg2InvariantsIJ = Genus1Model.invariantsDeg2IJ
  val cInvariants = Genus1Model.cInvariants
  val cInvariantsQ = Genus1Model.cInvariantsQ
  val cInvariantsFF = Genus1Model.cInvariantsFf
  val Hessian = Genus1Model.hessian
  val Jacobian = Genus1Model.jacobian
  val JacobianQ = Genus1Model.jacobianQ
  val ApplyTransform = Genus1Model.applyTransform
  val IsEquivalent = Genus1Model.isEquivalent
  val nCovering = Genus1Model.nCovering
  val Minimise = Genus1Model.minimise
  val Reduce = Genus1Model.reduce
  val MinimiseAndReduce = Genus1Model.minimiseAndReduce
end

(* Magma V2.30 typed Plane Quartics compatibility facade (`H136`).

   Implements: MAGMA_CRV_G3 *)
structure MagmaCrvG3 :> MAGMA_CRV_G3 =
struct
  type 'a quartic = 'a PlaneQuartic.quartic
  type 'a line = 'a PlaneQuartic.line
  type 'a dixmier_ohno = 'a PlaneQuartic.dixmier_ohno
  type 'a auto_group = 'a PlaneQuartic.auto_group

  val PlaneQuartic = PlaneQuartic.fromCoeffs
  val PlaneQuarticFromTerms = PlaneQuartic.fromTerms
  val ToMPoly = PlaneQuartic.toMPoly
  val FromMPoly = PlaneQuartic.fromMPoly
  val KleinQuartic = PlaneQuartic.klein
  val FermatQuartic = PlaneQuartic.fermat
  val Eval = PlaneQuartic.eval
  val Transform = PlaneQuartic.transform
  val Discriminant = PlaneQuartic.discriminant
  val DiscriminantQ = PlaneQuartic.discriminantQ
  val IsNonsingular = PlaneQuartic.isNonsingular
  val DixmierOhnoInvariants = PlaneQuartic.dixmierOhnoInvariants
  val DixmierOhnoInvariantsQ = PlaneQuartic.dixmierOhnoInvariantsQ
  val DixmierOhnoToList = PlaneQuartic.dixmierOhnoToList
  val DixmierOhnoInvariantsEqual = PlaneQuartic.isIsomorphicGeometric
  val PlaneQuarticFromDixmierOhnoInvariantsQ = PlaneQuartic.reconstructFromDixmierOhnoQ
  val PlaneQuarticFromDixmierOhnoInvariantsFF = PlaneQuartic.reconstructFromDixmierOhnoFf
  val IsBitangent = PlaneQuartic.isBitangent
  val BitangentsFF = PlaneQuartic.bitangentsFf
  val BitangentsQ = PlaneQuartic.bitangentsQ
  val AutomorphismGroupFF = PlaneQuartic.automorphismGroupFf
  val AutomorphismGroupQ = PlaneQuartic.automorphismGroupQ
  val QuadraticTwist = PlaneQuartic.quadraticTwist
  val TwistsFF = PlaneQuartic.twistsFf
end
