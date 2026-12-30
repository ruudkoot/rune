(* Magma V2.30 typed compatibility facades for Quaternion Algebras (`H95`) and
   Rational Curves and Conics (`H130`).

   Implements: MAGMA_ALG_QUAT where type quat_q = QuatAlg.quat_q and type elt_q = QuatAlg.elt_q and type order_q = QuatAlg.order_q and type ideal_q = QuatAlg.ideal_q and type quat_nf = QuatAlg.quat_nf and type elt_nf = QuatAlg.elt_nf and type order_nf = QuatAlg.order_nf and type ideal_nf = QuatAlg.ideal_nf and type 'a quat_fun = 'a QuatAlg.quat_fun and type 'a elt_fun = 'a QuatAlg.elt_fun and type 'a order_fun = 'a QuatAlg.order_fun and type 'a ideal_fun = 'a QuatAlg.ideal_fun and type csa = CsAlg.t and type csa_elt = CsAlg.elt and type csa_lat = CsAlg.lattice *)
structure MagmaAlgQuat :>
  MAGMA_ALG_QUAT
    where type quat_q = QuatAlg.quat_q
    and type elt_q = QuatAlg.elt_q
    and type order_q = QuatAlg.order_q
    and type ideal_q = QuatAlg.ideal_q
    and type quat_nf = QuatAlg.quat_nf
    and type elt_nf = QuatAlg.elt_nf
    and type order_nf = QuatAlg.order_nf
    and type ideal_nf = QuatAlg.ideal_nf
    and type 'a quat_fun = 'a QuatAlg.quat_fun
    and type 'a elt_fun = 'a QuatAlg.elt_fun
    and type 'a order_fun = 'a QuatAlg.order_fun
    and type 'a ideal_fun = 'a QuatAlg.ideal_fun
    and type csa = CsAlg.t
    and type csa_elt = CsAlg.elt
    and type csa_lat = CsAlg.lattice =
struct
  type quat_q = QuatAlg.quat_q
  type elt_q = QuatAlg.elt_q
  type order_q = QuatAlg.order_q
  type ideal_q = QuatAlg.ideal_q
  type q_place = QuatAlg.q_place
  type matrix_iso_q = QuatAlg.matrix_iso_q

  type quat_nf = QuatAlg.quat_nf
  type elt_nf = QuatAlg.elt_nf
  type order_nf = QuatAlg.order_nf
  type ideal_nf = QuatAlg.ideal_nf
  type nf_place = QuatAlg.nf_place
  type matrix_iso_nf = QuatAlg.matrix_iso_nf

  type 'a quat_fun = 'a QuatAlg.quat_fun
  type 'a elt_fun = 'a QuatAlg.elt_fun
  type 'a order_fun = 'a QuatAlg.order_fun
  type 'a ideal_fun = 'a QuatAlg.ideal_fun
  type 'a fun_place = 'a QuatAlg.fun_place
  type 'a matrix_iso_fun = 'a QuatAlg.matrix_iso_fun

  type csa = CsAlg.t
  type csa_elt = CsAlg.elt
  type csa_lat = CsAlg.lattice
  type csa_place = CsAlg.place

  val QuaternionAlgebra = QuatAlg.fromHilbertQ
  val QuaternionAlgebraFromDisc = QuatAlg.fromDiscQ
  val Parameters = QuatAlg.paramsQ
  val Zero = QuatAlg.zeroQ
  val One = QuatAlg.oneQ
  val IGen = QuatAlg.iGenQ
  val JGen = QuatAlg.jGenQ
  val KGen = QuatAlg.kGenQ
  val FromBase = QuatAlg.fromBaseQ
  val FromCoords = QuatAlg.fromCoordsQ
  val Coordinates = QuatAlg.toCoordsQ
  val Add = QuatAlg.addQ
  val Sub = QuatAlg.subQ
  val Neg = QuatAlg.negQ
  val Scale = QuatAlg.scaleQ
  val Mul = QuatAlg.mulQ
  val Square = QuatAlg.sqrQ
  val Pow = QuatAlg.powQ
  val Inverse = QuatAlg.invOptQ
  val Trace = QuatAlg.traceQ
  val Norm = QuatAlg.normQ
  val Conjugate = QuatAlg.conjugateQ
  val CharacteristicPolynomial = QuatAlg.charPolyQ
  val HilbertSymbol = QuatAlg.hilbertSymbolQ
  val RamifiedPlaces = QuatAlg.ramifiedPlacesQ
  val Discriminant = QuatAlg.discriminantQ
  val IsDefinite = QuatAlg.isDefiniteQ
  val IsSplit = QuatAlg.isSplitQ

  fun IsMatrixRing (alg : quat_q) : bool * matrix_iso_q option =
    case QuatAlg.isMatrixRingQ alg of
      SOME iso => (true, SOME iso)
    | NONE => (false, NONE)

  val NormSpace = QuatAlg.normSpaceQ
  val Conic = QuatAlg.normConicQ
  val ToCsAlg = QuatAlg.toCsAlgQ

  val QuaternionOrder = QuatAlg.orderFromBasisQ
  val MaximalOrder = QuatAlg.maximalOrderQ
  val EichlerOrder = QuatAlg.eichlerOrderQ
  val PMaximalOrder = QuatAlg.pMaximalOrderQ
  val OrderIntersection = QuatAlg.orderIntersectionQ
  val OrderEqual = QuatAlg.orderEqualQ
  val OrderAlgebra = QuatAlg.orderAlgQ
  val Basis = QuatAlg.orderBasisQ
  val OrderContains = QuatAlg.orderContainsQ
  val OrderDiscriminant = QuatAlg.orderDiscriminantQ
  val Level = QuatAlg.orderLevelQ
  val IsMaximal = QuatAlg.isMaximalOrderQ
  val IsEichler = QuatAlg.isEichlerOrderQ

  val IdealFromOrder = QuatAlg.idealFromOrderQ
  val IdealFromBasis = QuatAlg.idealFromBasisQ
  val LeftIdeal = QuatAlg.idealFromGensQ
  val IdealEqual = QuatAlg.idealEqualQ
  val IdealAlgebra = QuatAlg.idealAlgQ
  val IdealBasis = QuatAlg.idealBasisQ
  val IdealContains = QuatAlg.idealContainsQ
  val IdealSubset = QuatAlg.idealSubsetQ
  val IdealNorm = QuatAlg.idealNormQ
  val LeftOrder = QuatAlg.leftOrderQ
  val RightOrder = QuatAlg.rightOrderQ
  val ConjugateIdeal = QuatAlg.conjugateIdealQ
  val IdealAdd = QuatAlg.idealAddQ
  val IdealIntersect = QuatAlg.idealIntersectQ
  val IdealMul = QuatAlg.idealMulQ
  val ColonIdealLeft = QuatAlg.idealColonLeftQ
  val ColonIdealRight = QuatAlg.idealColonRightQ
  val ConnectingIdeal = QuatAlg.connectingIdealQ
  val Units = QuatAlg.unitGroupQ
  val UnitGroupOrder = QuatAlg.unitGroupOrderQ
  val Mass = QuatAlg.eichlerMassQ
  val PNeighbors = QuatAlg.pNeighborsQ
  val LeftIdealClasses = QuatAlg.leftIdealClassesQ
  val ClassNumber = QuatAlg.classNumberQ

  fun IsIsomorphic (i1 : ideal_q, i2 : ideal_q) : bool * elt_q option =
    case QuatAlg.isIsomorphicIdealQ (i1, i2) of
      SOME alpha => (true, SOME alpha)
    | NONE => (false, NONE)

  val GramMatrix = QuatAlg.gramMatrixQ
  val RepresentationNumbers = QuatAlg.representationNumbersQ
  val ThetaSeries = QuatAlg.thetaSeriesQ

  val QuaternionAlgebraNf = QuatAlg.fromHilbertNf
  val QuaternionAlgebraFromDiscNf = QuatAlg.fromDiscNf
  val CenterNf = QuatAlg.centerNf
  val ParametersNf = QuatAlg.paramsNf
  val FromCoordsNf = QuatAlg.fromCoordsNf
  val CoordinatesNf = QuatAlg.toCoordsNf
  val AddNf = QuatAlg.addNf
  val MulNf = QuatAlg.mulNf
  val TraceNf = QuatAlg.traceNf
  val NormNf = QuatAlg.normNf
  val ConjugateNf = QuatAlg.conjugateNf
  val HilbertSymbolNf = QuatAlg.hilbertSymbolNf
  val RamifiedPlacesNf = QuatAlg.ramifiedPlacesNf
  val DiscriminantNf = QuatAlg.discriminantNf
  val IsDefiniteNf = QuatAlg.isDefiniteNf
  val IsSplitNf = QuatAlg.isSplitNf

  fun IsMatrixRingNf (alg : quat_nf) : bool * matrix_iso_nf option =
    case QuatAlg.isMatrixRingNf alg of
      SOME iso => (true, SOME iso)
    | NONE => (false, NONE)

  val NormSpaceNf = QuatAlg.normSpaceNf
  val ConicNf = QuatAlg.normConicNf
  val ToCsAlgNf = QuatAlg.toCsAlgNf
  val QuaternionOrderNf = QuatAlg.orderFromPseudoMatNf
  val PseudoBasisNf = QuatAlg.orderPseudoMatNf
  val MaximalOrderNf = QuatAlg.maximalOrderNf
  val EichlerOrderNf = QuatAlg.eichlerOrderNf
  val PMaximalOrderNf = QuatAlg.pMaximalOrderNf
  val OrderDiscriminantNf = QuatAlg.orderDiscriminantNf
  val LevelNf = QuatAlg.orderLevelNf
  val IsMaximalNf = QuatAlg.isMaximalOrderNf
  val IsEichlerNf = QuatAlg.isEichlerOrderNf
  val LeftIdealNf = QuatAlg.idealFromGensNf
  val IdealNormNf = QuatAlg.idealNormNf
  val LeftOrderNf = QuatAlg.leftOrderNf
  val RightOrderNf = QuatAlg.rightOrderNf
  val ConnectingIdealNf = QuatAlg.connectingIdealNf
  val UnitsNormOneNf = QuatAlg.unitGroupNormOneNf
  val UnitIndexNf = QuatAlg.unitIndexNf
  val MassNf = QuatAlg.eichlerMassNf
  val PNeighborsNf = QuatAlg.pNeighborsNf
  val LeftIdealClassesNf = QuatAlg.leftIdealClassesNf
  val ClassNumberNf = QuatAlg.classNumberNf

  fun IsIsomorphicNf (bnf : Bnf.t, i1 : ideal_nf, i2 : ideal_nf) : bool * elt_nf option =
    case QuatAlg.isIsomorphicIdealNf (bnf, i1, i2) of
      SOME alpha => (true, SOME alpha)
    | NONE => (false, NONE)

  val QuaternionAlgebraFun = QuatAlg.fromHilbertFun
  val QuaternionAlgebraFunFF = QuatAlg.fromHilbertFunFF
  val ArtinSchreierQuaternionFun = QuatAlg.fromArtinSchreierFun
  val ArtinSchreierQuaternionFunFF = QuatAlg.fromArtinSchreierFunFF
  val BaseFieldFun = QuatAlg.baseFieldFun
  val ParametersFun = QuatAlg.paramsFun
  val IsArtinSchreierFun = QuatAlg.isArtinSchreierFun
  val FromCoordsFun = QuatAlg.fromCoordsFun
  val AddFun = QuatAlg.addFun
  val MulFun = QuatAlg.mulFun
  val TraceFun = QuatAlg.traceFun
  val NormFun = QuatAlg.normFun
  val ConjugateFun = QuatAlg.conjugateFun
  val HilbertSymbolFun = QuatAlg.hilbertSymbolFun
  val RamifiedPlacesFun = QuatAlg.ramifiedPlacesFun
  val DiscriminantFun = QuatAlg.discriminantFun
  val IsSplitFun = QuatAlg.isSplitFun

  fun IsMatrixRingFun (alg : 'a quat_fun) : bool * 'a matrix_iso_fun option =
    case QuatAlg.isMatrixRingFun alg of
      SOME iso => (true, SOME iso)
    | NONE => (false, NONE)

  val NormSpaceFun = QuatAlg.normSpaceFun
  val ConicFun = QuatAlg.normConicFun
  val MaximalOrderFun = QuatAlg.maximalOrderFun
  val EichlerOrderFun = QuatAlg.eichlerOrderFun
  val PMaximalOrderFun = QuatAlg.pMaximalOrderFun
  val OrderBasisFun = QuatAlg.orderBasisFun
  val OrderDiscriminantFun = QuatAlg.orderDiscriminantFun
  val LevelFun = QuatAlg.orderLevelFun
  val IsMaximalFun = QuatAlg.isMaximalOrderFun
  val IsEichlerFun = QuatAlg.isEichlerOrderFun
  val LeftIdealFun = QuatAlg.idealFromGensFun
  val IdealNormFun = QuatAlg.idealNormFun
  val LeftOrderFun = QuatAlg.leftOrderFun
  val RightOrderFun = QuatAlg.rightOrderFun

  val CsAlgQuaternion = CsAlg.initQuaternion
  val CsAlgFromHasse = CsAlg.initFromHasse
  val CsAlgDegree = CsAlg.degree
  val CsAlgDiscriminant = CsAlg.disc
  val CsAlgHasseInvariant = CsAlg.hasse
  val CsAlgSchurIndex = CsAlg.index
  val CsAlgIsSplit = CsAlg.isSplit
  val CsAlgRamifiedPlaces = CsAlg.ramifiedPlaces
  val CsAlgEichlerBasis = CsAlg.eichlerBasis
end

(* Magma V2.30 typed Rational Curves and Conics compatibility facade (`H130`).

   Implements: MAGMA_CRV_CON *)
structure MagmaCrvCon :> MAGMA_CRV_CON =
struct
  type 'a conic = 'a Conic.conic
  type 'a point = 'a Conic.point
  type 'a legendre_model = 'a Conic.legendre_model
  type 'a parametrization = 'a Conic.parametrization
  type 'a quat_algebra = 'a Conic.quat_algebra
  type bad_primes_q = Conic.bad_primes_q
  type bad_primes_nf = Conic.bad_primes_nf

  val Conic = Conic.make
  val DiagonalConic = Conic.fromDiagonal
  val Eval = Conic.eval
  val IsOnConic = Conic.isOnConic
  val PointsEqual = Conic.pointsEqual
  val Discriminant = Conic.discriminant
  val IsNonsingular = Conic.isNonsingular
  val Transform = Conic.transform
  val LegendrePolynomial = Conic.legendreModel
  val QuaternionAlgebra = Conic.quaternionAlgebra
  val Parametrization = Conic.parametrization
  val ApplyParametrization = Conic.applyParam
  val InvertParametrization = Conic.invertParam
  val BadPrimes = Conic.badPrimesQ
  val HasRationalPoint = Conic.hasRationalPointQ
  val RationalPoint = Conic.rationalPointQ
  val HasRationalPointFF = Conic.hasRationalPointFf
  val RationalPointFF = Conic.rationalPointFf
  val BadPrimesNf = Conic.badPrimesNf
  val HasRationalPointNf = Conic.hasRationalPointNf
  val RationalPointNf = Conic.rationalPointNf
  val HasRationalPointFunFF = Conic.hasRationalPointFunFf
  val RationalPointFunFF = Conic.rationalPointFunFf
  val RationalPointFunQ = Conic.rationalPointFunQ
end
