(* libraries: test/unit random tensor sparse math/float stats/core ml *)
(* Unit tests for MlPreproc (scalers, power/quantile, poly/splines, encoders,
   imputers/MICE) and MlFeature (VarianceThreshold, ANOVA F, chi2, Kraskov/Ross
   KdTree MI, SelectKBest/Percentile/FromModel, RFE/RFECV) plus MlPipe integration. *)
structure MlPreprocFeatureTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  val nan = 0.0 / 0.0
  val posInf = 1.0 / 0.0

  fun testScalers () =
    let
      val x = Tensor.fromList TensorDtype.f64 ([4, 3], [
        1.0, 10.0, 5.0,
        2.0, 20.0, 5.0,
        3.0, 30.0, 5.0,
        4.0, 40.0, 5.0
      ])
      (* StandardScaler *)
      val ss = MlPreproc.fitStandardScaler MlPreproc.defaultStandardScalerConfig x
      val xSs = MlPreproc.transformStandardScaler ss x
      val xSsInv = MlPreproc.inverseTransformStandardScaler ss xSs
      val ssP = MlPreproc.standardScalerParams ss
      val ssRT = MlPreproc.fromStandardScalerSpec {mean = #mean ssP, scale = #scale ssP}
      val ssNoMean = MlPreproc.fitStandardScaler {withMean = false, withStd = true} x

      (* MinMaxScaler *)
      val mm = MlPreproc.fitMinMaxScaler {featureRange = (~1.0, 3.0)} x
      val xMm = MlPreproc.transformMinMaxScaler mm x
      val xMmInv = MlPreproc.inverseTransformMinMaxScaler mm xMm
      val mmP = MlPreproc.minMaxScalerParams mm
      val mmRT = MlPreproc.fromMinMaxScalerSpec mmP

      (* RobustScaler with outlier *)
      val xOut = Tensor.fromList TensorDtype.f64 ([5, 2], [
        1.0, 10.0,
        2.0, 20.0,
        3.0, 30.0,
        4.0, 40.0,
        1000.0, ~1000.0
      ])
      val rs = MlPreproc.fitRobustScaler MlPreproc.defaultRobustScalerConfig xOut
      val xRs = MlPreproc.transformRobustScaler rs xOut
      val xRsInv = MlPreproc.inverseTransformRobustScaler rs xRs
      val rsP = MlPreproc.robustScalerParams rs
      val rsRT = MlPreproc.fromRobustScalerSpec {center = #center rsP, scale = #scale rsP}

      (* MaxAbsScaler dense + sparse *)
      val sp = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 3, cols = 3,
        entries = [(0, 0, ~4.0), (1, 1, 2.0), (2, 0, 2.0)]
      }
      val maDense = MlPreproc.fitMaxAbsScaler (MlMatrix.Dense x)
      val xMaDense = MlMatrix.toDense (MlPreproc.transformMaxAbsScaler maDense (MlMatrix.Dense x))
      val xMaDenseInv = MlMatrix.toDense (MlPreproc.inverseTransformMaxAbsScaler maDense (MlMatrix.Dense xMaDense))
      val maSp = MlPreproc.fitMaxAbsScaler (MlMatrix.Sparse sp)
      val spScaled =
        case MlPreproc.transformMaxAbsScaler maSp (MlMatrix.Sparse sp) of
          MlMatrix.Sparse s => s
        | MlMatrix.Dense _ => MlError.fail (MlError.InvalidInput, "expected sparse")
      val spInv = MlMatrix.toDense (MlPreproc.inverseTransformMaxAbsScaler maSp (MlMatrix.Sparse spScaled))
      val maP = MlPreproc.maxAbsScalerParams maSp
      val maRT = MlPreproc.fromMaxAbsScalerSpec {scale = #scale maP, maxAbs = #maxAbs maP}

      (* Normalizer dense + sparse with zero row *)
      val xNormIn = Tensor.fromList TensorDtype.f64 ([3, 2], [
        3.0, 4.0,
        0.0, 0.0,
        ~1.0, 2.0
      ])
      val xL2 = MlMatrix.toDense (MlPreproc.normalize MlPreproc.NormL2 (MlMatrix.Dense xNormIn))
      val xL1 = MlMatrix.toDense (MlPreproc.normalize MlPreproc.NormL1 (MlMatrix.Dense xNormIn))
      val xMax = MlMatrix.toDense (MlPreproc.normalize MlPreproc.NormMax (MlMatrix.Dense xNormIn))
      val spNorm =
        case MlPreproc.normalize MlPreproc.NormL2 (MlMatrix.Sparse sp) of
          MlMatrix.Sparse s => s
        | MlMatrix.Dense _ => MlError.fail (MlError.InvalidInput, "expected sparse")
    in
      check ("StandardScaler mean=0, const col=0, inverse exact",
        approx (1.0e~12, Tensor.get (Tensor.mean {axes = SOME [0], keepdims = false} xSs, [0]), 0.0)
        andalso approx (1.0e~12, Tensor.get (#scale ssP, [2]), 1.0)
        andalso approx (1.0e~12, Tensor.get (xSs, [0, 2]), 0.0)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (x, xSsInv)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                 (xSs, MlPreproc.transformStandardScaler ssRT x)
        andalso approx (1.0e~12, Tensor.get (#mean (MlPreproc.standardScalerParams ssNoMean), [0]), 0.0));
      check ("MinMaxScaler range and inverse",
        approx (1.0e~12, Tensor.get (xMm, [0, 0]), ~1.0)
        andalso approx (1.0e~12, Tensor.get (xMm, [3, 0]), 3.0)
        andalso approx (1.0e~12, Tensor.get (xMm, [0, 2]), ~1.0)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (x, xMmInv)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                 (xMm, MlPreproc.transformMinMaxScaler mmRT x));
      check ("RobustScaler median=3 and inverse",
        approx (1.0e~12, Tensor.get (#center rsP, [0]), 3.0)
        andalso approx (1.0e~12, Tensor.get (#scale rsP, [0]), 2.0)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (xOut, xRsInv)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                 (xRs, MlPreproc.transformRobustScaler rsRT xOut));
      check ("MaxAbsScaler dense and sparse preserves nnz",
        approx (1.0e~12, Tensor.get (xMaDense, [3, 0]), 1.0)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (x, xMaDenseInv)
        andalso SparseMat.nnz spScaled = 3
        andalso approx (1.0e~12, Tensor.get (SparseMat.toTensor spScaled, [0, 0]), ~1.0)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                 (SparseMat.toTensor sp, spInv)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                 (SparseMat.toTensor spScaled,
                  MlMatrix.toDense (MlPreproc.transformMaxAbsScaler maRT (MlMatrix.Sparse sp))));
      check ("Normalizer L2/L1/Max dense and sparse",
        approx (1.0e~12, Tensor.get (xL2, [0, 0]), 0.6)
        andalso approx (1.0e~12, Tensor.get (xL2, [0, 1]), 0.8)
        andalso approx (1.0e~12, Tensor.get (xL2, [1, 0]), 0.0)
        andalso approx (1.0e~12, Tensor.get (xL1, [2, 0]), ~1.0 / 3.0)
        andalso approx (1.0e~12, Tensor.get (xMax, [2, 1]), 1.0)
        andalso approx (1.0e~12, Tensor.get (SparseMat.toTensor spNorm, [0, 0]), ~1.0));
      Expect.raises ("MinMaxScaler invalid range raises", isMlErr MlError.InvalidConfig,
        fn () => MlPreproc.fitMinMaxScaler {featureRange = (2.0, 1.0)} x);
      Expect.raises ("RobustScaler invalid quantileRange raises", isMlErr MlError.InvalidConfig,
        fn () => MlPreproc.fitRobustScaler {withCentering = true, withScaling = true, quantileRange = (80.0, 20.0)} x)
    end

  fun testNonLinearTransforms () =
    let
      (* QuantileTransformer uniform & normal *)
      val (xRand, _) = Tensor.randUniform {low = 0.0, high = 10.0} [40, 2] (Random.fromSeed 0w11)
      val qtUnif = MlPreproc.fitQuantileTransformer {nQuantiles = 40, outputDistribution = "uniform", seed = 0w1} xRand
      val zUnif = MlPreproc.transformQuantileTransformer qtUnif xRand
      val xUnifInv = MlPreproc.inverseTransformQuantileTransformer qtUnif zUnif
      val qtNorm = MlPreproc.fitQuantileTransformer {nQuantiles = 40, outputDistribution = "normal", seed = 0w1} xRand
      val zNorm = MlPreproc.transformQuantileTransformer qtNorm xRand
      val xNormInv = MlPreproc.inverseTransformQuantileTransformer qtNorm zNorm
      val qtSub = MlPreproc.fitQuantileTransformer {nQuantiles = 10, outputDistribution = "uniform", seed = 0w1} xRand
      val zSub = MlPreproc.transformQuantileTransformer qtSub xRand
      val qtP = MlPreproc.quantileParams qtNorm
      val qtRT = MlPreproc.fromQuantileSpec qtP

      (* PowerTransformer Yeo-Johnson (pos+zero+neg) and Box-Cox (pos) *)
      val xYj = Tensor.fromList TensorDtype.f64 ([8, 2], [
        ~3.0, 0.1,
        ~1.0, 0.3,
        0.0, 0.8,
        0.5, 1.5,
        1.2, 2.7,
        2.5, 5.0,
        4.0, 10.0,
        9.0, 25.0
      ])
      val ptYj = MlPreproc.fitPowerTransformer {method = MlPreproc.YeoJohnson, standardize = true} xYj
      val zYj = MlPreproc.transformPowerTransformer ptYj xYj
      val xYjInv = MlPreproc.inverseTransformPowerTransformer ptYj zYj
      val ptYjP = MlPreproc.powerParams ptYj
      val ptYjRT = MlPreproc.fromPowerSpec ptYjP

      val xBc = Tensor.fromList TensorDtype.f64 ([8, 1], [0.2, 0.5, 0.9, 1.4, 2.2, 4.1, 8.5, 18.0])
      val ptBc = MlPreproc.fitPowerTransformer {method = MlPreproc.BoxCox, standardize = true} xBc
      val zBc = MlPreproc.transformPowerTransformer ptBc xBc
      val xBcInv = MlPreproc.inverseTransformPowerTransformer ptBc zBc

      (* Binarizer dense + sparse *)
      val xBinIn = Tensor.fromList TensorDtype.f64 ([2, 3], [0.2, 0.8, ~0.5, 1.5, 0.5, 0.6])
      val xBinOut = MlMatrix.toDense (MlPreproc.binarize {threshold = 0.5} (MlMatrix.Dense xBinIn))
      val spBin = SparseMat.fromTriplets TensorDtype.f64 {rows = 2, cols = 3, entries = [(0, 1, 0.8), (1, 0, 1.5), (1, 1, 0.3)]}
      val spBinOut =
        case MlPreproc.binarize {threshold = 0.5} (MlMatrix.Sparse spBin) of
          MlMatrix.Sparse s => s
        | MlMatrix.Dense _ => MlError.fail (MlError.InvalidInput, "expected sparse")

      (* PolynomialFeatures + IntInf overflow check *)
      val xPoly = Tensor.fromList TensorDtype.f64 ([2, 2], [2.0, 3.0, 4.0, 5.0])
      val pf = MlPreproc.fitPolynomialFeatures {degree = 2, interactionOnly = false, includeBias = true} xPoly
      val xPf = MlPreproc.transformPolynomialFeatures pf xPoly
      val pfInter = MlPreproc.fitPolynomialFeatures {degree = 2, interactionOnly = true, includeBias = false} xPoly
      val xPfInter = MlPreproc.transformPolynomialFeatures pfInter xPoly
      val pfP = MlPreproc.polynomialParams pf
      val pfRT = MlPreproc.fromPolynomialSpec pfP

      (* SplineTransformer partition of unity inside and extrapolating *)
      val xSpl = Tensor.fromList TensorDtype.f64 ([5, 1], [0.0, 0.25, 0.5, 0.75, 1.0])
      val spUniform = MlPreproc.fitSplineTransformer {nKnots = 4, degree = 3, knots = "uniform", extrapolation = "constant"} xSpl
      val bUniform = MlPreproc.transformSplineTransformer spUniform xSpl
      val rowSumsU = Tensor.sum {axes = SOME [1], keepdims = false} bUniform
      val spLinear = MlPreproc.fitSplineTransformer {nKnots = 4, degree = 3, knots = "quantile", extrapolation = "linear"} xSpl
      val xSplExt = Tensor.fromList TensorDtype.f64 ([2, 1], [~0.5, 1.5])
      val bLinearExt = MlPreproc.transformSplineTransformer spLinear xSplExt
      val rowSumsExt = Tensor.sum {axes = SOME [1], keepdims = false} bLinearExt
      val spCont = MlPreproc.fitSplineTransformer {nKnots = 4, degree = 3, knots = "uniform", extrapolation = "continue"} xSpl
      val bContExt = MlPreproc.transformSplineTransformer spCont xSplExt
      val rowSumsCont = Tensor.sum {axes = SOME [1], keepdims = false} bContExt
      val spErr = MlPreproc.fitSplineTransformer {nKnots = 4, degree = 3, knots = "uniform", extrapolation = "error"} xSpl
      val spP = MlPreproc.splineParams spUniform
      val spRT = MlPreproc.fromSplineSpec {knots = #knots spP, degree = #degree spP, extrapolation = #extrapolation spP}
    in
      check ("QuantileTransformer uniform/normal inverse and spec round-trip",
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (xRand, xUnifInv)
        andalso Tensor.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (xRand, xNormInv)
        andalso Tensor.get (Tensor.min {axes = NONE, keepdims = false} zSub, []) >= 0.0
        andalso Tensor.get (Tensor.max {axes = NONE, keepdims = false} zSub, []) <= 1.0
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                 (zNorm, MlPreproc.transformQuantileTransformer qtRT xRand));
      check ("PowerTransformer YeoJohnson and BoxCox inverse & standardization",
        approx (1.0e~11, Tensor.get (Tensor.mean {axes = SOME [0], keepdims = false} zYj, [0]), 0.0)
        andalso approx (1.0e~11, Tensor.get (Tensor.std {axes = SOME [0], keepdims = false, ddof = 0} zYj, [1]), 1.0)
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (xYj, xYjInv)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                 (zYj, MlPreproc.transformPowerTransformer ptYjRT xYj)
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (xBc, xBcInv)
        andalso Tensor.get (#lambdas ptYjP, [1]) < 0.5);
      Expect.raises ("BoxCox rejects non-positive input", isMlErr MlError.InvalidInput,
        fn () => MlPreproc.fitPowerTransformer {method = MlPreproc.BoxCox, standardize = true} xYj);
      check ("Binarizer dense and sparse",
        Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (xBinOut, Tensor.fromList TensorDtype.f64 ([2, 3], [0.0, 1.0, 0.0, 1.0, 0.0, 1.0]))
        andalso SparseMat.nnz spBinOut = 2);
      Expect.raises ("Binarizer sparse negative threshold rejected", isMlErr MlError.UnsupportedOperation,
        fn () => MlPreproc.binarize {threshold = ~0.1} (MlMatrix.Sparse spBin));
      check ("PolynomialFeatures values, interactionOnly, spec round-trip",
        Tensor.shape xPf = [2, 6]
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
                  (xPf, Tensor.fromList TensorDtype.f64 ([2, 6], [1.0, 2.0, 3.0, 4.0, 6.0, 9.0, 1.0, 4.0, 5.0, 16.0, 20.0, 25.0]))
        andalso Tensor.shape xPfInter = [2, 3]
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
                  (xPfInter, Tensor.fromList TensorDtype.f64 ([2, 3], [2.0, 3.0, 6.0, 4.0, 5.0, 20.0]))
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
                 (xPf, MlPreproc.transformPolynomialFeatures pfRT xPoly));
      Expect.raises ("PolynomialFeatures IntInf binomial overflow caught pre-allocation",
        isMlErr MlError.LimitExceeded,
        fn () => MlPreproc.fitPolynomialFeatures {degree = 6, interactionOnly = false, includeBias = true}
                   (Tensor.ones TensorDtype.f64 [1, 500]));
      check ("SplineTransformer partition of unity inside and under extrapolation",
        Tensor.shape bUniform = [5, 6]
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                 (rowSumsU, Tensor.ones TensorDtype.f64 [5])
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                 (rowSumsExt, Tensor.ones TensorDtype.f64 [2])
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                 (rowSumsCont, Tensor.ones TensorDtype.f64 [2])
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                 (bUniform, MlPreproc.transformSplineTransformer spRT xSpl));
      Expect.raises ("SplineTransformer extrapolation=error raises", isMlErr MlError.InvalidInput,
        fn () => MlPreproc.transformSplineTransformer spErr xSplExt)
    end

  fun testEncodersAndDiscretizers () =
    let
      (* LabelEncoder *)
      val le = MlPreproc.fitLabelEncoder (Vector.fromList ["cat", "dog", "bird", "cat"])
      val yEnc = MlPreproc.encodeLabels le (Vector.fromList ["dog", "bird", "cat"])
      val yDec = MlPreproc.decodeLabels le yEnc
      val leRT = MlPreproc.fromLabelEncoderSpec (MlPreproc.labelClasses le)

      (* OneHotEncoder dense + sparse *)
      val xCat = Tensor.fromList TensorDtype.f64 ([4, 2], [
        10.0, 1.0,
        20.0, 2.0,
        10.0, 2.0,
        30.0, 1.0
      ])
      val ohe = MlPreproc.fitOneHot {handleUnknown = "error"} xCat
      val xOheD = MlPreproc.transformOneHotDense ohe xCat
      val xOheS = MlPreproc.transformOneHotSparse ohe xCat
      val xOheInv = MlPreproc.inverseTransformOneHot ohe xOheD
      val oheIgn = MlPreproc.fitOneHot {handleUnknown = "ignore"} xCat
      val xUnk = Tensor.fromList TensorDtype.f64 ([1, 2], [99.0, 2.0])
      val xOheUnk = MlPreproc.transformOneHotDense oheIgn xUnk
      val oheRT = MlPreproc.fromOneHotSpec {categories = MlPreproc.oneHotCategories ohe, handleUnknown = "error"}

      (* OrdinalEncoder *)
      val oe = MlPreproc.fitOrdinalEncoder {handleUnknown = "use_encoded_value", unknownValue = SOME ~1.0} xCat
      val xOrd = MlPreproc.transformOrdinalEncoder oe xCat
      val xOrdInv = MlPreproc.inverseTransformOrdinalEncoder oe xOrd
      val xOrdUnk = MlPreproc.transformOrdinalEncoder oe xUnk
      val oeRT = MlPreproc.fromOrdinalSpec {
        categories = MlPreproc.ordinalCategories oe,
        handleUnknown = "use_encoded_value",
        unknownValue = SOME ~1.0
      }

      (* TargetEncoder binary & regression cross-fitting *)
      val xTe = Tensor.fromList TensorDtype.f64 ([10, 1], [
        0.0, 0.0, 0.0, 0.0, 1.0,
        1.0, 1.0, 1.0, 2.0, 2.0
      ])
      val yTeCls = Tensor.fromList TensorDtype.i64 ([10], List.map Int64.fromInt [0, 0, 0, 1, 1, 1, 1, 1, 0, 1])
      val yTeReg = Tensor.fromList TensorDtype.f64 ([10], [0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0, 1.0])
      val (teCls, xTeClsCf) = MlPreproc.fitTransformTargetEncoderClass {cv = 2, smooth = SOME 1.0, seed = 0w7} (xTe, yTeCls)
      val xTeClsFull = MlPreproc.transformTargetEncoder teCls xTe
      val (teReg, xTeRegCf) = MlPreproc.fitTransformTargetEncoderReg {cv = 2, smooth = NONE, seed = 0w7} (xTe, yTeReg)
      val teP = MlPreproc.targetEncoderParams teReg
      val teRT = MlPreproc.fromTargetEncoderSpec teP

      (* KBinsDiscretizer *)
      val xKb = Tensor.fromList TensorDtype.f64 ([6, 1], [0.0, 1.0, 2.0, 3.0, 4.0, 5.0])
      val kbOrd = MlPreproc.fitKBinsDiscretizer {nBins = 3, strategy = "uniform", encode = "ordinal"} xKb
      val xKbOrd = MlPreproc.transformKBinsDiscretizer kbOrd xKb
      val xKbInv = MlPreproc.inverseTransformKBinsDiscretizer kbOrd xKbOrd
      val kbOh = MlPreproc.fitKBinsDiscretizer {nBins = 3, strategy = "kmeans", encode = "onehot-dense"} xKb
      val xKbOh = MlPreproc.transformKBinsDiscretizer kbOh xKb
      val kbP = MlPreproc.kbinsParams kbOrd
      val kbRT = MlPreproc.fromKBinsSpec {binEdges = #binEdges kbP, encode = #encode kbP}
    in
      check ("LabelEncoder encode/decode and spec",
        MlPreproc.labelClasses le = Vector.fromList ["bird", "cat", "dog"]
        andalso Tensor.toList yEnc = List.map Int64.fromInt [2, 0, 1]
        andalso yDec = Vector.fromList ["dog", "bird", "cat"]
        andalso Tensor.toList (MlPreproc.encodeLabels leRT (Vector.fromList ["bird"])) = [Int64.fromInt 0]);
      Expect.raises ("LabelEncoder unseen label raises", isMlErr MlError.InvalidLabel,
        fn () => MlPreproc.encodeLabels le (Vector.fromList ["fish"]));
      check ("OneHotEncoder dense/sparse parity, ignore unknown, inverse",
        Tensor.shape xOheD = [4, 5]
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false} (xOheD, SparseMat.toTensor xOheS)
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false} (xCat, xOheInv)
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
                  (xOheUnk, Tensor.fromList TensorDtype.f64 ([1, 5], [0.0, 0.0, 0.0, 0.0, 1.0]))
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
                 (xOheD, MlPreproc.transformOneHotDense oheRT xCat));
      Expect.raises ("OneHotEncoder error on unknown raises", isMlErr MlError.InvalidInput,
        fn () => MlPreproc.transformOneHotDense ohe xUnk);
      check ("OrdinalEncoder transform, inverse, unknown value",
        Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (xOrd, Tensor.fromList TensorDtype.f64 ([4, 2], [0.0, 0.0, 1.0, 1.0, 0.0, 1.0, 2.0, 0.0]))
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false} (xCat, xOrdInv)
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
                  (xOrdUnk, Tensor.fromList TensorDtype.f64 ([1, 2], [~1.0, 1.0]))
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
                 (xOrd, MlPreproc.transformOrdinalEncoder oeRT xCat));
      check ("TargetEncoder cross-fit vs full-fit and spec round-trip",
        Tensor.shape xTeClsCf = [10, 1]
        andalso Tensor.shape xTeRegCf = [10, 1]
        andalso Tensor.get (xTeClsFull, [4, 0]) > Tensor.get (xTeClsFull, [0, 0])
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
                 (MlPreproc.transformTargetEncoder teReg xTe, MlPreproc.transformTargetEncoder teRT xTe));
      check ("KBinsDiscretizer ordinal, kmeans onehot, inverse",
        Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (xKbOrd, Tensor.fromList TensorDtype.f64 ([6, 1], [0.0, 0.0, 1.0, 1.0, 2.0, 2.0]))
        andalso Tensor.shape xKbOh = [6, 3]
        andalso approx (1.0e~12, Tensor.get (xKbInv, [0, 0]), 5.0 / 6.0)
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
                 (xKbOrd, MlPreproc.transformKBinsDiscretizer kbRT xKb))
    end

  fun testImputers () =
    let
      val xMiss = Tensor.fromList TensorDtype.f64 ([5, 2], [
        1.0, 10.0,
        2.0, 20.0,
        nan, 20.0,
        3.0, nan,
        10.0, 30.0
      ])
      val impMean = MlPreproc.fitSimpleImputer {strategy = MlPreproc.ImputeMean} xMiss
      val impMed = MlPreproc.fitSimpleImputer {strategy = MlPreproc.ImputeMedian} xMiss
      val impMode = MlPreproc.fitSimpleImputer {strategy = MlPreproc.ImputeMostFrequent} xMiss
      val impConst = MlPreproc.fitSimpleImputer {strategy = MlPreproc.ImputeConstant ~9.0} xMiss
      val impP = MlPreproc.simpleImputerStats impMean
      val impRT = MlPreproc.fromSimpleImputerSpec {statistics = #statistics impP}

      (* KnnImputer: column 1 = 2 * column 0 *)
      val xKnnTr = Tensor.fromList TensorDtype.f64 ([5, 2], [
        1.0, 2.0,
        2.0, 4.0,
        3.0, 6.0,
        4.0, 8.0,
        5.0, 10.0
      ])
      val xKnnTe = Tensor.fromList TensorDtype.f64 ([2, 2], [
        2.0, nan,
        4.0, nan
      ])
      val knnImp = MlPreproc.fitKnnImputer {nNeighbors = 1, weights = MlNeighbors.DistanceWeights} xKnnTr
      val xKnnOut = MlPreproc.transformKnnImputer knnImp xKnnTe

      (* IterativeImputer (MICE): x2 = 2*x0 - x1 + 1 *)
      val xMiceTr = Tensor.fromList TensorDtype.f64 ([8, 3], [
        0.0, 0.0, 1.0,
        1.0, 0.0, 3.0,
        0.0, 1.0, 0.0,
        1.0, 1.0, 2.0,
        2.0, 1.0, 4.0,
        3.0, 2.0, nan,
        2.0, 3.0, 2.0,
        4.0, 1.0, 8.0
      ])
      val mice = MlPreproc.fitIterativeImputer {
        maxIter = 10, tol = 1.0e~4, initialStrategy = MlPreproc.ImputeMean, alpha = 1.0e~6
      } xMiceTr
      val xMiceOut = MlPreproc.transformIterativeImputer mice xMiceTr
      val xMiceTe = Tensor.fromList TensorDtype.f64 ([1, 3], [5.0, 2.0, nan])
      val xMiceTeOut = MlPreproc.transformIterativeImputer mice xMiceTe
    in
      check ("SimpleImputer Mean/Median/Mode/Constant and spec",
        approx (1.0e~12, Tensor.get (MlPreproc.transformSimpleImputer impMean xMiss, [2, 0]), 4.0)
        andalso approx (1.0e~12, Tensor.get (MlPreproc.transformSimpleImputer impMed xMiss, [2, 0]), 2.5)
        andalso approx (1.0e~12, Tensor.get (MlPreproc.transformSimpleImputer impMode xMiss, [3, 1]), 20.0)
        andalso approx (1.0e~12, Tensor.get (MlPreproc.transformSimpleImputer impConst xMiss, [2, 0]), ~9.0)
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
                 (MlPreproc.transformSimpleImputer impMean xMiss,
                  MlPreproc.transformSimpleImputer impRT xMiss));
      Expect.raises ("SimpleImputer rejects Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlPreproc.fitSimpleImputer {strategy = MlPreproc.ImputeMean}
                   (Tensor.fromList TensorDtype.f64 ([2, 1], [1.0, posInf])));
      Expect.raises ("SimpleImputer rejects all-NaN column", isMlErr MlError.InvalidInput,
        fn () => MlPreproc.fitSimpleImputer {strategy = MlPreproc.ImputeMean}
                   (Tensor.fromList TensorDtype.f64 ([2, 1], [nan, nan])));
      check ("KnnImputer recovers exact values",
        approx (1.0e~12, Tensor.get (xKnnOut, [0, 1]), 4.0)
        andalso approx (1.0e~12, Tensor.get (xKnnOut, [1, 1]), 8.0));
      check ("IterativeImputer (MICE) recovers linear relationship",
        approx (1.0e~3, Tensor.get (xMiceOut, [5, 2]), 5.0)
        andalso approx (1.0e~3, Tensor.get (xMiceTeOut, [0, 2]), 9.0))
    end

  fun testFeatureSelection () =
    let
      (* VarianceThreshold *)
      val xVar = Tensor.fromList TensorDtype.f64 ([4, 3], [
        1.0, 5.0, 0.0,
        2.0, 5.0, 1.0,
        3.0, 5.0, 0.0,
        4.0, 5.0, 1.0
      ])
      val vt = MlFeature.fitVarianceThreshold {threshold = 0.3} xVar
      val xVt = MlFeature.transformVarianceThreshold vt xVar
      val xVtInv = MlFeature.inverseTransformVarianceThreshold vt xVt

      (* fClassif and SelectKBest on Iris *)
      val iris = MlDataset.loadIris ()
      val fRes = MlFeature.fClassif (#x iris, #y iris)
      val skbIris = MlFeature.fitSelectKBestClass {scoreFunc = MlFeature.fClassif, k = 2} (#x iris, #y iris)
      val spIris = MlFeature.fitSelectPercentileClass {scoreFunc = MlFeature.fClassif, percentile = 50.0} (#x iris, #y iris)

      (* fRegression exact formula check *)
      val xRegF = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0, 5.0,
        2.0, 1.0,
        3.0, 4.0,
        4.0, 2.0,
        5.0, 3.0,
        6.0, 2.0
      ])
      val yRegF = Tensor.fromList TensorDtype.f64 ([6], [2.1, 3.9, 6.2, 7.8, 10.1, 11.9])
      val fRegRes = MlFeature.fRegression (xRegF, yRegF)

      (* chi2 non-negative & negative rejection *)
      val xChi = Tensor.fromList TensorDtype.f64 ([6, 2], [
        10.0, 1.0,
        12.0, 1.0,
        11.0, 1.0,
        0.0, 1.0,
        0.0, 1.0,
        1.0, 1.0
      ])
      val yChi = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 0, 0, 1, 1, 1])
      val chiRes = MlFeature.chi2 (xChi, yChi)

      (* Mutual Information: non-linear quadratic y = x0^2 *)
      val g0 = Random.fromSeed 0w99
      val (xMiRaw, _) = Tensor.randUniform {low = ~3.0, high = 3.0} [120, 2] g0
      val xvMi = Tensor.toRealVector xMiRaw
      val yMiReg = Tensor.fromRealVector ([120],
        RealVector.tabulate (120, fn r =>
          let val v = RealVector.sub (xvMi, r * 2) in v * v end))
      val miReg = MlFeature.mutualInfoRegression {nNeighbors = 3, seed = 0w42} (xMiRaw, yMiReg)
      val yMiCls = Tensor.fromVector TensorDtype.i64 ([120],
        Vector.tabulate (120, fn r =>
          let val v = RealVector.sub (xvMi, r * 2)
          in Int64.fromInt (if Real.abs v < 1.5 then 0 else 1) end))
      val miCls = MlFeature.mutualInfoClassif {nNeighbors = 3, seed = 0w42} (xMiRaw, yMiCls)

      (* SelectFromModel, RFE, RFECV *)
      val regDs = MlDataset.makeRegression {
        nSamples = 60, nFeatures = 6, nInformative = 2, nTargets = 1, noise = 0.05, bias = 0.5, seed = 0w77
      }
      val sfm = MlFeature.fitSelectFromModelReg {
        fitImportance = MlFeature.lassoImportance {alpha = 0.1},
        threshold = NONE,
        maxFeatures = SOME 3
      } (#x regDs, #y regDs)
      val rfe = MlFeature.fitRfeReg {
        fitImportance = MlFeature.ridgeImportance {alpha = 1.0},
        nFeaturesToSelect = 2,
        step = 1
      } (#x regDs, #y regDs)
      val rfecv = MlFeature.fitRfecvReg {
        estimator = MlLinear.asRidge {alpha = 1.0, fitIntercept = true, tol = 1.0e~6, maxIter = 500},
        fitImportance = MlFeature.ridgeImportance {alpha = 1.0},
        minFeaturesToSelect = 1,
        step = 1,
        cv = 3,
        seed = 0w12
      } (#x regDs, #y regDs)

      (* MlPipe end-to-end pipeline with SimpleImputer + StandardScaler + SelectKBest *)
      val pipe = MlPipe.pipelineClassifier (
        [MlPreproc.asSimpleImputer {strategy = MlPreproc.ImputeMean},
         MlPreproc.asStandardScaler MlPreproc.defaultStandardScalerConfig,
         MlFeature.asSelectKBestClass {scoreFunc = MlFeature.fClassif, k = 3}],
        MlLinear.asLogistic MlLinear.defaultLogisticConfig
      )
      val fittedPipe = #fit pipe (#x iris, #y iris, NONE)
      val accIris = MlMetrics.accuracy {yTrue = #y iris, yPred = #predict fittedPipe (#x iris), sampleWeight = NONE}
    in
      check ("VarianceThreshold support, transform, inverse",
        Tensor.toList (MlFeature.getSupport vt) = [true, false, false]
        andalso Tensor.shape xVt = [4, 1]
        andalso Tensor.shape xVtInv = [4, 3]
        andalso approx (1.0e~12, Tensor.get (xVtInv, [1, 1]), 0.0));
      check ("fClassif and SelectKBest/Percentile on Iris pick petal length & width",
        Tensor.get (#scores fRes, [2]) > Tensor.get (#scores fRes, [0])
        andalso Tensor.get (#pvalues fRes, [2]) < 1.0e~20
        andalso Tensor.toList (MlFeature.kBestSupport skbIris) = [false, false, true, true]
        andalso Tensor.toList (MlFeature.percentileSupport spIris) = [false, false, true, true]);
      check ("fRegression detects strong linear feature",
        Tensor.get (#scores fRegRes, [0]) > 500.0
        andalso Tensor.get (#pvalues fRegRes, [0]) < 1.0e~4
        andalso Tensor.get (#scores fRegRes, [1]) < 2.0);
      check ("chi2 scores informative > constant and rejects negative inputs",
        Tensor.get (#scores chiRes, [0]) > 20.0
        andalso approx (1.0e~12, Tensor.get (#scores chiRes, [1]), 0.0)
        andalso Tensor.get (#pvalues chiRes, [0]) < 1.0e~4);
      Expect.raises ("chi2 rejects negative feature", isMlErr MlError.InvalidInput,
        fn () => MlFeature.chi2 (Tensor.fromList TensorDtype.f64 ([2, 1], [1.0, ~0.5]),
                   Tensor.fromList TensorDtype.i64 ([2], [Int64.fromInt 0, Int64.fromInt 1])));
      check ("Kraskov/Ross KdTree MI detects non-linear dependence",
        Tensor.get (miReg, [0]) > 0.5
        andalso Tensor.get (miReg, [1]) < 0.2
        andalso Tensor.get (miCls, [0]) > 0.3
        andalso Tensor.get (miCls, [1]) < 0.15);
      check ("SelectFromModel, RFE, RFECV select informative features",
        Tensor.shape (MlFeature.transformSelectFromModel sfm (#x regDs)) = [60, 2]
        andalso Tensor.shape (MlFeature.transformRfe rfe (#x regDs)) = [60, 2]
        andalso Tensor.size (MlFeature.rfeRanking rfe) = 6
        andalso Tensor.shape (MlFeature.transformRfecv rfecv (#x regDs)) =
                  [60, Tensor.dim (MlFeature.transformRfecv rfecv (#x regDs), 1)]
        andalso Tensor.size (#meanScores (MlFeature.rfecvGridScores rfecv)) = 6);
      check ("MlPipe pipelineClassifier with MlPreproc + MlFeature on Iris achieves > 0.94",
        accIris > 0.94)
    end

  fun testNumericalAndSecurityEdgeCases () =
    let
      (* StandardScaler: large offset (cancellation), huge scale (overflow), constant 0.1 *)
      val xScaleEdge = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.0e12,       1.0e200, 0.1,
        1.0e12 + 1.0, 2.0e200, 0.1,
        1.0e12 + 2.0, 3.0e200, 0.1
      ])
      val ssEdge = MlPreproc.fitStandardScaler MlPreproc.defaultStandardScalerConfig xScaleEdge
      val zSsEdge = MlPreproc.transformStandardScaler ssEdge xScaleEdge
      val ssEdgeP = MlPreproc.standardScalerParams ssEdge
      val expectedStd0 = Math.sqrt (2.0 / 3.0)

      (* MinMaxScaler: full f64 range [~1e308, 1e308] without hi - lo overflow *)
      val xMmHuge = Tensor.fromList TensorDtype.f64 ([2, 1], [~1.0e308, 1.0e308])
      val mmHuge = MlPreproc.fitMinMaxScaler {featureRange = (0.0, 1.0)} xMmHuge
      val zMmHuge = MlPreproc.transformMinMaxScaler mmHuge xMmHuge

      (* Normalizer: overflow-safe 1e308 and underflow-safe 1e~315 (dense + sparse) *)
      val xNormExt = Tensor.fromList TensorDtype.f64 ([3, 2], [
        1.0e308,  1.0e308,
        1.0e~315, 1.0e~315,
        0.0,      0.0
      ])
      val nL1Ext = MlMatrix.toDense (MlPreproc.normalize MlPreproc.NormL1 (MlMatrix.Dense xNormExt))
      val nL2Ext = MlMatrix.toDense (MlPreproc.normalize MlPreproc.NormL2 (MlMatrix.Dense xNormExt))
      val spNormExt = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 2, cols = 2,
        entries = [(0, 0, 1.0e308), (0, 1, 1.0e308), (1, 0, 1.0e~315), (1, 1, 1.0e~315)]
      }
      val spNormL2 = MlMatrix.toDense (MlPreproc.normalize MlPreproc.NormL2 (MlMatrix.Sparse spNormExt))
      val invSqrt2 = 1.0 / Math.sqrt 2.0

      (* PowerTransformer near lambda = 0 and lambda = 2 (log1p inverse precision) *)
      val ptNear = MlPreproc.fromPowerSpec {
        lambdas = Tensor.fromList TensorDtype.f64 ([4], [1.0e~7, 0.0, 2.0 - 1.0e~7, 2.0]),
        mean = Tensor.zeros TensorDtype.f64 [4],
        scale = Tensor.ones TensorDtype.f64 [4],
        method = MlPreproc.YeoJohnson,
        standardize = false
      }
      val xPtNear = Tensor.fromList TensorDtype.f64 ([2, 4], [
        ~2.5, ~2.5, ~2.5, ~2.5,
         3.5,  3.5,  3.5,  3.5
      ])
      val xPtNearInv = MlPreproc.inverseTransformPowerTransformer ptNear
        (MlPreproc.transformPowerTransformer ptNear xPtNear)

      (* OrdinalEncoder & KBinsDiscretizer: huge invalid codes raise InvalidInput, not Overflow *)
      val xCatSmall = Tensor.fromList TensorDtype.f64 ([3, 1], [1.0, 2.0, 3.0])
      val oeSmall = MlPreproc.fitOrdinalEncoder {handleUnknown = "error", unknownValue = NONE} xCatSmall
      val kbSmall = MlPreproc.fitKBinsDiscretizer {nBins = 3, strategy = "uniform", encode = "ordinal"} xCatSmall
      val xHugeCode = Tensor.fromList TensorDtype.f64 ([1, 1], [1.0e20])

      (* KBinsDiscretizer: tiny-scale feature retains all 3 bins *)
      val xKbTiny = Tensor.fromList TensorDtype.f64 ([4, 1], [1.0e~15, 2.0e~15, 3.0e~15, 4.0e~15])
      val kbTiny = MlPreproc.fitKBinsDiscretizer {nBins = 3, strategy = "uniform", encode = "ordinal"} xKbTiny
      val zKbTiny = MlPreproc.transformKBinsDiscretizer kbTiny xKbTiny

      (* TargetEncoder: large-offset targets avoid sumSqY - cnt*mc^2 cancellation *)
      val xTeOff = Tensor.fromList TensorDtype.f64 ([4, 1], [0.0, 0.0, 1.0, 1.0])
      val yTeOff = Tensor.fromList TensorDtype.f64 ([4], [1.0e9, 1.0e9 + 2.0, 1.0e9 + 10.0, 1.0e9 + 12.0])
      val teOff = MlPreproc.fitTargetEncoderReg {cv = 2, smooth = NONE, seed = 0w7} (xTeOff, yTeOff)
      val zTeOff = MlPreproc.transformTargetEncoder teOff xTeOff

      (* KnnImputer: tiny-scale distance weights + batched (>= 8) missingness pattern *)
      val xKnnTinyTr = Tensor.fromList TensorDtype.f64 ([3, 2], [
        1.0e~20,  10.0,
        2.0e~20,  20.0,
        10.0e~20, 100.0
      ])
      val knnTiny = MlPreproc.fitKnnImputer {nNeighbors = 2, weights = MlNeighbors.DistanceWeights} xKnnTinyTr
      val zKnnTiny = MlPreproc.transformKnnImputer knnTiny
        (Tensor.fromList TensorDtype.f64 ([1, 2], [1.2e~20, nan]))
      val xKnnBatchTe = Tensor.fromList TensorDtype.f64 ([10, 2], [
        1.2e~20, nan,
        1.2e~20, nan,
        1.2e~20, nan,
        1.2e~20, nan,
        1.2e~20, nan,
        1.2e~20, nan,
        1.2e~20, nan,
        1.2e~20, nan,
        1.2e~20, nan,
        1.2e~20, nan
      ])
      val zKnnBatch = MlPreproc.transformKnnImputer knnTiny xKnnBatchTe

      (* VarianceThreshold: large offset + exact constant 0.1 *)
      val xVtEdge = Tensor.fromList TensorDtype.f64 ([3, 2], [
        1.0e12,       0.1,
        1.0e12 + 1.0, 0.1,
        1.0e12 + 2.0, 0.1
      ])
      val vtEdge = MlFeature.fitVarianceThreshold {threshold = 0.0} xVtEdge
      val vtVars = MlFeature.variances vtEdge

      (* fClassif & fRegression: constant 0.1 -> exact (0.0, 1.0), plus large offset & scale *)
      val xFEdge = Tensor.fromList TensorDtype.f64 ([6, 3], [
        0.1, 1.0e12,       1.0e200,
        0.1, 1.0e12 + 1.0, 2.0e200,
        0.1, 1.0e12 + 2.0, 3.0e200,
        0.1, 1.0e12 + 10.0, 11.0e200,
        0.1, 1.0e12 + 11.0, 12.0e200,
        0.1, 1.0e12 + 12.0, 13.0e200
      ])
      val yFCls = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 0, 0, 1, 1, 1])
      val yFReg = Tensor.fromList TensorDtype.f64 ([6], [1.0, 2.0, 3.0, 11.0, 12.0, 13.0])
      val fClsEdge = MlFeature.fClassif (xFEdge, yFCls)
      val fRegEdge = MlFeature.fRegression (xFEdge, yFReg)

      (* SelectFromModel: equal importances [0.1, 0.1, 0.1] with threshold=NONE *)
      val sfmEq = MlFeature.fitSelectFromModelReg {
        fitImportance = fn _ => Tensor.fromList TensorDtype.f64 ([3], [0.1, 0.1, 0.1]),
        threshold = NONE,
        maxFeatures = NONE
      } (xFEdge, yFReg)

      (* MlPipe.pipelineRegressor with supervised regression transformers *)
      val regDs = MlDataset.makeRegression {
        nSamples = 40, nFeatures = 4, nInformative = 2, nTargets = 1, noise = 0.05, bias = 1.0, seed = 0w51
      }
      val regPipeKBest = MlPipe.pipelineRegressor (
        [MlFeature.asSelectKBestReg {scoreFunc = MlFeature.fRegression, k = 2}],
        MlLinear.asRidge {alpha = 1.0e~3, fitIntercept = true, tol = 1.0e~6, maxIter = 500}
      )
      val fRegPipeKBest = #fit regPipeKBest (#x regDs, #y regDs, NONE)
      val r2PipeKBest = MlMetrics.r2 {
        yTrue = #y regDs, yPred = #predict fRegPipeKBest (#x regDs), sampleWeight = NONE
      }
      val xTePipe = Tensor.fromList TensorDtype.f64 ([8, 1], [0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0])
      val yTePipe = Tensor.fromList TensorDtype.f64 ([8], [1.0, 1.0, 1.0, 1.0, 5.0, 5.0, 5.0, 5.0])
      val regPipeTe = MlPipe.pipelineRegressor (
        [MlPreproc.asTargetEncoderReg {cv = 2, smooth = SOME 0.1, seed = 0w9}],
        MlLinear.asRidge {alpha = 1.0e~3, fitIntercept = true, tol = 1.0e~6, maxIter = 500}
      )
      val fRegPipeTe = #fit regPipeTe (xTePipe, yTePipe, NONE)
      val r2PipeTe = MlMetrics.r2 {
        yTrue = yTePipe, yPred = #predict fRegPipeTe xTePipe, sampleWeight = NONE
      }
    in
      check ("StandardScaler cancellation/overflow/constant-0.1 stability",
        approx (1.0e~10, Tensor.get (#scale ssEdgeP, [0]), expectedStd0)
        andalso approx (1.0e~10, Tensor.get (zSsEdge, [0, 0]), ~1.0 / expectedStd0)
        andalso approx (1.0e~10, Tensor.get (zSsEdge, [2, 1]), 1.0 / expectedStd0)
        andalso approx (1.0e~12, Tensor.get (#scale ssEdgeP, [2]), 1.0)
        andalso approx (1.0e~12, Tensor.get (zSsEdge, [0, 2]), 0.0));
      check ("MinMaxScaler full f64 range [~1e308, 1e308]",
        approx (1.0e~12, Tensor.get (zMmHuge, [0, 0]), 0.0)
        andalso approx (1.0e~12, Tensor.get (zMmHuge, [1, 0]), 1.0));
      check ("Normalizer overflow-safe 1e308 & underflow-safe 1e~315 dense/sparse",
        approx (1.0e~12, Tensor.get (nL1Ext, [0, 0]), 0.5)
        andalso approx (1.0e~12, Tensor.get (nL2Ext, [0, 0]), invSqrt2)
        andalso approx (1.0e~12, Tensor.get (nL2Ext, [1, 0]), invSqrt2)
        andalso approx (1.0e~12, Tensor.get (nL2Ext, [2, 0]), 0.0)
        andalso approx (1.0e~12, Tensor.get (spNormL2, [0, 0]), invSqrt2)
        andalso approx (1.0e~12, Tensor.get (spNormL2, [1, 0]), invSqrt2));
      check ("PowerTransformer inverse precision near lambda=0 and lambda=2",
        Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (xPtNear, xPtNearInv));
      Expect.raises ("PolynomialFeatures huge (p=10000, degree=10000) raises LimitExceeded fast",
        isMlErr MlError.LimitExceeded,
        fn () => MlPreproc.fitPolynomialFeatures {degree = 10000, interactionOnly = false, includeBias = true}
                   (Tensor.ones TensorDtype.f64 [1, 10000]));
      Expect.raises ("OrdinalEncoder inverse rejects 1e20 as InvalidInput (not Overflow)",
        isMlErr MlError.InvalidInput,
        fn () => MlPreproc.inverseTransformOrdinalEncoder oeSmall xHugeCode);
      Expect.raises ("KBinsDiscretizer inverse rejects 1e20 as InvalidInput (not Overflow)",
        isMlErr MlError.InvalidInput,
        fn () => MlPreproc.inverseTransformKBinsDiscretizer kbSmall xHugeCode);
      check ("KBinsDiscretizer preserves bins on tiny-scale 1e~15 data",
        approx (1.0e~12, Tensor.get (zKbTiny, [0, 0]), 0.0)
        andalso approx (1.0e~12, Tensor.get (zKbTiny, [3, 0]), 2.0));
      check ("TargetEncoder large-offset variance stability",
        approx (1.0e~6, Tensor.get (zTeOff, [0, 0]), 1.0e9 + 56.0 / 51.0)
        andalso approx (1.0e~6, Tensor.get (zTeOff, [2, 0]), 1.0e9 + 556.0 / 51.0));
      check ("KnnImputer tiny-scale distance weights and batched missingness path",
        approx (1.0e~10, Tensor.get (zKnnTiny, [0, 1]), 12.0)
        andalso approx (1.0e~10, Tensor.get (zKnnBatch, [0, 1]), 12.0)
        andalso approx (1.0e~10, Tensor.get (zKnnBatch, [9, 1]), 12.0));
      check ("VarianceThreshold large-offset variance and exact constant 0.1",
        approx (1.0e~10, Tensor.get (vtVars, [0]), 2.0 / 3.0)
        andalso Real.== (Tensor.get (vtVars, [1]), 0.0)
        andalso Tensor.toList (MlFeature.getSupport vtEdge) = [true, false]);
      check ("fClassif & fRegression constant-0.1 exact (0,1) and large-offset/scale",
        Real.== (Tensor.get (#scores fClsEdge, [0]), 0.0)
        andalso Real.== (Tensor.get (#pvalues fClsEdge, [0]), 1.0)
        andalso approx (1.0e~8, Tensor.get (#scores fClsEdge, [1]), 150.0)
        andalso approx (1.0e~8, Tensor.get (#scores fClsEdge, [2]), 150.0)
        andalso Real.== (Tensor.get (#scores fRegEdge, [0]), 0.0)
        andalso Real.== (Tensor.get (#pvalues fRegEdge, [0]), 1.0)
        andalso Tensor.get (#scores fRegEdge, [1]) > 1.0e12
        andalso Tensor.get (#scores fRegEdge, [2]) > 1.0e12);
      check ("SelectFromModel equal importances [0.1,0.1,0.1] selects all",
        Tensor.toList (MlFeature.fromModelSupport sfmEq) = [true, true, true]);
      check ("MlPipe.pipelineRegressor passes y to SelectKBestReg and TargetEncoderReg",
        r2PipeKBest > 0.99 andalso r2PipeTe > 0.99)
    end

  val tests =
    Test.describe "ml/preproc-feature"
      [Test.it "scalers-and-normalizer" testScalers,
       Test.it "nonlinear-transforms" testNonLinearTransforms,
       Test.it "encoders-and-discretizers" testEncodersAndDiscretizers,
       Test.it "imputers-simple-knn-mice" testImputers,
       Test.it "feature-selection-and-pipe" testFeatureSelection,
       Test.it "numerical-and-security-edge-cases" testNumericalAndSecurityEdgeCases]
end

structure MlPreprocFeatureTestsMain =
  Main (struct val name = "ml/preproc-feature" val tests = MlPreprocFeatureTests.tests end)
val () = MlPreprocFeatureTestsMain.main ()
