(* Embedded public-domain benchmark datasets (`loadIris`, `loadWine`) and
   deterministic synthetic generators for classification, regression, manifold
   learning, and low-rank decomposition.

   Implements: ML_DATASET *)
structure MlDataset :> ML_DATASET =
struct
  type class_dataset = {
    x : Tensor.f64,
    y : Tensor.i64,
    featureNames : string vector,
    targetNames : string vector
  }

  type reg_dataset = {
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector
  }

  structure W64Set = OrdSetFn (struct
    type ord_key = Word64.word
    val compare = Word64.compare
  end)

  fun checkDenseBytes (name : string, rows : int, cols : int) : unit =
    let
      val bytes = IntInf.* (IntInf.* (IntInf.fromInt rows, IntInf.fromInt cols), IntInf.fromInt 8)
    in
      if IntInf.> (bytes, #maxBytes MlError.defaultLimits) then
        MlError.fail (MlError.LimitExceeded, name ^ " exceeds maxBytes")
      else
        ()
    end

  fun checkSampleFeature (nSamples : int, nFeatures : int) : unit =
    let
      val lim = MlError.defaultLimits
    in
      if nSamples <= 0 orelse nFeatures <= 0 then
        MlError.fail (MlError.InvalidConfig,
          "nSamples and nFeatures must be positive")
      else if nSamples > #maxSamples lim then
        MlError.fail (MlError.LimitExceeded, "nSamples exceeds maxSamples")
      else if nFeatures > #maxFeatures lim then
        MlError.fail (MlError.LimitExceeded, "nFeatures exceeds maxFeatures")
      else
        checkDenseBytes ("feature matrix", nSamples, nFeatures)
    end

  fun checkNonNegFinite (name : string, v : real) : unit =
    if not (Real.isFinite v) orelse v < 0.0 then
      MlError.fail (MlError.InvalidConfig, name ^ " must be finite and non-negative")
    else
      ()

  val irisData : RealVector.vector = RealVector.fromList [
    5.1, 3.5, 1.4, 0.2, 4.9, 3.0, 1.4, 0.2,
    4.7, 3.2, 1.3, 0.2, 4.6, 3.1, 1.5, 0.2,
    5.0, 3.6, 1.4, 0.2, 5.4, 3.9, 1.7, 0.4,
    4.6, 3.4, 1.4, 0.3, 5.0, 3.4, 1.5, 0.2,
    4.4, 2.9, 1.4, 0.2, 4.9, 3.1, 1.5, 0.1,
    5.4, 3.7, 1.5, 0.2, 4.8, 3.4, 1.6, 0.2,
    4.8, 3.0, 1.4, 0.1, 4.3, 3.0, 1.1, 0.1,
    5.8, 4.0, 1.2, 0.2, 5.7, 4.4, 1.5, 0.4,
    5.4, 3.9, 1.3, 0.4, 5.1, 3.5, 1.4, 0.3,
    5.7, 3.8, 1.7, 0.3, 5.1, 3.8, 1.5, 0.3,
    5.4, 3.4, 1.7, 0.2, 5.1, 3.7, 1.5, 0.4,
    4.6, 3.6, 1.0, 0.2, 5.1, 3.3, 1.7, 0.5,
    4.8, 3.4, 1.9, 0.2, 5.0, 3.0, 1.6, 0.2,
    5.0, 3.4, 1.6, 0.4, 5.2, 3.5, 1.5, 0.2,
    5.2, 3.4, 1.4, 0.2, 4.7, 3.2, 1.6, 0.2,
    4.8, 3.1, 1.6, 0.2, 5.4, 3.4, 1.5, 0.4,
    5.2, 4.1, 1.5, 0.1, 5.5, 4.2, 1.4, 0.2,
    4.9, 3.1, 1.5, 0.2, 5.0, 3.2, 1.2, 0.2,
    5.5, 3.5, 1.3, 0.2, 4.9, 3.6, 1.4, 0.1,
    4.4, 3.0, 1.3, 0.2, 5.1, 3.4, 1.5, 0.2,
    5.0, 3.5, 1.3, 0.3, 4.5, 2.3, 1.3, 0.3,
    4.4, 3.2, 1.3, 0.2, 5.0, 3.5, 1.6, 0.6,
    5.1, 3.8, 1.9, 0.4, 4.8, 3.0, 1.4, 0.3,
    5.1, 3.8, 1.6, 0.2, 4.6, 3.2, 1.4, 0.2,
    5.3, 3.7, 1.5, 0.2, 5.0, 3.3, 1.4, 0.2,
    7.0, 3.2, 4.7, 1.4, 6.4, 3.2, 4.5, 1.5,
    6.9, 3.1, 4.9, 1.5, 5.5, 2.3, 4.0, 1.3,
    6.5, 2.8, 4.6, 1.5, 5.7, 2.8, 4.5, 1.3,
    6.3, 3.3, 4.7, 1.6, 4.9, 2.4, 3.3, 1.0,
    6.6, 2.9, 4.6, 1.3, 5.2, 2.7, 3.9, 1.4,
    5.0, 2.0, 3.5, 1.0, 5.9, 3.0, 4.2, 1.5,
    6.0, 2.2, 4.0, 1.0, 6.1, 2.9, 4.7, 1.4,
    5.6, 2.9, 3.6, 1.3, 6.7, 3.1, 4.4, 1.4,
    5.6, 3.0, 4.5, 1.5, 5.8, 2.7, 4.1, 1.0,
    6.2, 2.2, 4.5, 1.5, 5.6, 2.5, 3.9, 1.1,
    5.9, 3.2, 4.8, 1.8, 6.1, 2.8, 4.0, 1.3,
    6.3, 2.5, 4.9, 1.5, 6.1, 2.8, 4.7, 1.2,
    6.4, 2.9, 4.3, 1.3, 6.6, 3.0, 4.4, 1.4,
    6.8, 2.8, 4.8, 1.4, 6.7, 3.0, 5.0, 1.7,
    6.0, 2.9, 4.5, 1.5, 5.7, 2.6, 3.5, 1.0,
    5.5, 2.4, 3.8, 1.1, 5.5, 2.4, 3.7, 1.0,
    5.8, 2.7, 3.9, 1.2, 6.0, 2.7, 5.1, 1.6,
    5.4, 3.0, 4.5, 1.5, 6.0, 3.4, 4.5, 1.6,
    6.7, 3.1, 4.7, 1.5, 6.3, 2.3, 4.4, 1.3,
    5.6, 3.0, 4.1, 1.3, 5.5, 2.5, 4.0, 1.3,
    5.5, 2.6, 4.4, 1.2, 6.1, 3.0, 4.6, 1.4,
    5.8, 2.6, 4.0, 1.2, 5.0, 2.3, 3.3, 1.0,
    5.6, 2.7, 4.2, 1.3, 5.7, 3.0, 4.2, 1.2,
    5.7, 2.9, 4.2, 1.3, 6.2, 2.9, 4.3, 1.3,
    5.1, 2.5, 3.0, 1.1, 5.7, 2.8, 4.1, 1.3,
    6.3, 3.3, 6.0, 2.5, 5.8, 2.7, 5.1, 1.9,
    7.1, 3.0, 5.9, 2.1, 6.3, 2.9, 5.6, 1.8,
    6.5, 3.0, 5.8, 2.2, 7.6, 3.0, 6.6, 2.1,
    4.9, 2.5, 4.5, 1.7, 7.3, 2.9, 6.3, 1.8,
    6.7, 2.5, 5.8, 1.8, 7.2, 3.6, 6.1, 2.5,
    6.5, 3.2, 5.1, 2.0, 6.4, 2.7, 5.3, 1.9,
    6.8, 3.0, 5.5, 2.1, 5.7, 2.5, 5.0, 2.0,
    5.8, 2.8, 5.1, 2.4, 6.4, 3.2, 5.3, 2.3,
    6.5, 3.0, 5.5, 1.8, 7.7, 3.8, 6.7, 2.2,
    7.7, 2.6, 6.9, 2.3, 6.0, 2.2, 5.0, 1.5,
    6.9, 3.2, 5.7, 2.3, 5.6, 2.8, 4.9, 2.0,
    7.7, 2.8, 6.7, 2.0, 6.3, 2.7, 4.9, 1.8,
    6.7, 3.3, 5.7, 2.1, 7.2, 3.2, 6.0, 1.8,
    6.2, 2.8, 4.8, 1.8, 6.1, 3.0, 4.9, 1.8,
    6.4, 2.8, 5.6, 2.1, 7.2, 3.0, 5.8, 1.6,
    7.4, 2.8, 6.1, 1.9, 7.9, 3.8, 6.4, 2.0,
    6.4, 2.8, 5.6, 2.2, 6.3, 2.8, 5.1, 1.5,
    6.1, 2.6, 5.6, 1.4, 7.7, 3.0, 6.1, 2.3,
    6.3, 3.4, 5.6, 2.4, 6.4, 3.1, 5.5, 1.8,
    6.0, 3.0, 4.8, 1.8, 6.9, 3.1, 5.4, 2.1,
    6.7, 3.1, 5.6, 2.4, 6.9, 3.1, 5.1, 2.3,
    5.8, 2.7, 5.1, 1.9, 6.8, 3.2, 5.9, 2.3,
    6.7, 3.3, 5.7, 2.5, 6.7, 3.0, 5.2, 2.3,
    6.3, 2.5, 5.0, 1.9, 6.5, 3.0, 5.2, 2.0,
    6.2, 3.4, 5.4, 2.3, 5.9, 3.0, 5.1, 1.8
  ]

  val irisTargets : int list = [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2
  ]

  val wineData : RealVector.vector = RealVector.fromList [
    14.23, 1.71, 2.43, 15.6, 127.0, 2.8, 3.06, 0.28, 2.29, 5.64, 1.04, 3.92, 1065.0,
    13.2, 1.78, 2.14, 11.2, 100.0, 2.65, 2.76, 0.26, 1.28, 4.38, 1.05, 3.4, 1050.0,
    13.16, 2.36, 2.67, 18.6, 101.0, 2.8, 3.24, 0.3, 2.81, 5.68, 1.03, 3.17, 1185.0,
    14.37, 1.95, 2.5, 16.8, 113.0, 3.85, 3.49, 0.24, 2.18, 7.8, 0.86, 3.45, 1480.0,
    13.24, 2.59, 2.87, 21.0, 118.0, 2.8, 2.69, 0.39, 1.82, 4.32, 1.04, 2.93, 735.0,
    14.2, 1.76, 2.45, 15.2, 112.0, 3.27, 3.39, 0.34, 1.97, 6.75, 1.05, 2.85, 1450.0,
    14.39, 1.87, 2.45, 14.6, 96.0, 2.5, 2.52, 0.3, 1.98, 5.25, 1.02, 3.58, 1290.0,
    14.06, 2.15, 2.61, 17.6, 121.0, 2.6, 2.51, 0.31, 1.25, 5.05, 1.06, 3.58, 1295.0,
    14.83, 1.64, 2.17, 14.0, 97.0, 2.8, 2.98, 0.29, 1.98, 5.2, 1.08, 2.85, 1045.0,
    13.86, 1.35, 2.27, 16.0, 98.0, 2.98, 3.15, 0.22, 1.85, 7.22, 1.01, 3.55, 1045.0,
    14.1, 2.16, 2.3, 18.0, 105.0, 2.95, 3.32, 0.22, 2.38, 5.75, 1.25, 3.17, 1510.0,
    14.12, 1.48, 2.32, 16.8, 95.0, 2.2, 2.43, 0.26, 1.57, 5.0, 1.17, 2.82, 1280.0,
    13.75, 1.73, 2.41, 16.0, 89.0, 2.6, 2.76, 0.29, 1.81, 5.6, 1.15, 2.9, 1320.0,
    14.75, 1.73, 2.39, 11.4, 91.0, 3.1, 3.69, 0.43, 2.81, 5.4, 1.25, 2.73, 1150.0,
    14.38, 1.87, 2.38, 12.0, 102.0, 3.3, 3.64, 0.29, 2.96, 7.5, 1.2, 3.0, 1547.0,
    13.63, 1.81, 2.7, 17.2, 112.0, 2.85, 2.91, 0.3, 1.46, 7.3, 1.28, 2.88, 1310.0,
    14.3, 1.92, 2.72, 20.0, 120.0, 2.8, 3.14, 0.33, 1.97, 6.2, 1.07, 2.65, 1280.0,
    13.83, 1.57, 2.62, 20.0, 115.0, 2.95, 3.4, 0.4, 1.72, 6.6, 1.13, 2.57, 1130.0,
    14.19, 1.59, 2.48, 16.5, 108.0, 3.3, 3.93, 0.32, 1.86, 8.7, 1.23, 2.82, 1680.0,
    13.64, 3.1, 2.56, 15.2, 116.0, 2.7, 3.03, 0.17, 1.66, 5.1, 0.96, 3.36, 845.0,
    14.06, 1.63, 2.28, 16.0, 126.0, 3.0, 3.17, 0.24, 2.1, 5.65, 1.09, 3.71, 780.0,
    12.93, 3.8, 2.65, 18.6, 102.0, 2.41, 2.41, 0.25, 1.98, 4.5, 1.03, 3.52, 770.0,
    13.71, 1.86, 2.36, 16.6, 101.0, 2.61, 2.88, 0.27, 1.69, 3.8, 1.11, 4.0, 1035.0,
    12.85, 1.6, 2.52, 17.8, 95.0, 2.48, 2.37, 0.26, 1.46, 3.93, 1.09, 3.63, 1015.0,
    13.5, 1.81, 2.61, 20.0, 96.0, 2.53, 2.61, 0.28, 1.66, 3.52, 1.12, 3.82, 845.0,
    13.05, 2.05, 3.22, 25.0, 124.0, 2.63, 2.68, 0.47, 1.92, 3.58, 1.13, 3.2, 830.0,
    13.39, 1.77, 2.62, 16.1, 93.0, 2.85, 2.94, 0.34, 1.45, 4.8, 0.92, 3.22, 1195.0,
    13.3, 1.72, 2.14, 17.0, 94.0, 2.4, 2.19, 0.27, 1.35, 3.95, 1.02, 2.77, 1285.0,
    13.87, 1.9, 2.8, 19.4, 107.0, 2.95, 2.97, 0.37, 1.76, 4.5, 1.25, 3.4, 915.0,
    14.02, 1.68, 2.21, 16.0, 96.0, 2.65, 2.33, 0.26, 1.98, 4.7, 1.04, 3.59, 1035.0,
    13.73, 1.5, 2.7, 22.5, 101.0, 3.0, 3.25, 0.29, 2.38, 5.7, 1.19, 2.71, 1285.0,
    13.58, 1.66, 2.36, 19.1, 106.0, 2.86, 3.19, 0.22, 1.95, 6.9, 1.09, 2.88, 1515.0,
    13.68, 1.83, 2.36, 17.2, 104.0, 2.42, 2.69, 0.42, 1.97, 3.84, 1.23, 2.87, 990.0,
    13.76, 1.53, 2.7, 19.5, 132.0, 2.95, 2.74, 0.5, 1.35, 5.4, 1.25, 3.0, 1235.0,
    13.51, 1.8, 2.65, 19.0, 110.0, 2.35, 2.53, 0.29, 1.54, 4.2, 1.1, 2.87, 1095.0,
    13.48, 1.81, 2.41, 20.5, 100.0, 2.7, 2.98, 0.26, 1.86, 5.1, 1.04, 3.47, 920.0,
    13.28, 1.64, 2.84, 15.5, 110.0, 2.6, 2.68, 0.34, 1.36, 4.6, 1.09, 2.78, 880.0,
    13.05, 1.65, 2.55, 18.0, 98.0, 2.45, 2.43, 0.29, 1.44, 4.25, 1.12, 2.51, 1105.0,
    13.07, 1.5, 2.1, 15.5, 98.0, 2.4, 2.64, 0.28, 1.37, 3.7, 1.18, 2.69, 1020.0,
    14.22, 3.99, 2.51, 13.2, 128.0, 3.0, 3.04, 0.2, 2.08, 5.1, 0.89, 3.53, 760.0,
    13.56, 1.71, 2.31, 16.2, 117.0, 3.15, 3.29, 0.34, 2.34, 6.13, 0.95, 3.38, 795.0,
    13.41, 3.84, 2.12, 18.8, 90.0, 2.45, 2.68, 0.27, 1.48, 4.28, 0.91, 3.0, 1035.0,
    13.88, 1.89, 2.59, 15.0, 101.0, 3.25, 3.56, 0.17, 1.7, 5.43, 0.88, 3.56, 1095.0,
    13.24, 3.98, 2.29, 17.5, 103.0, 2.64, 2.63, 0.32, 1.66, 4.36, 0.82, 3.0, 680.0,
    13.05, 1.77, 2.1, 17.0, 107.0, 3.0, 3.0, 0.28, 2.03, 5.04, 0.88, 3.35, 885.0,
    14.21, 4.04, 2.44, 18.9, 111.0, 2.85, 2.65, 0.3, 1.25, 5.24, 0.87, 3.33, 1080.0,
    14.38, 3.59, 2.28, 16.0, 102.0, 3.25, 3.17, 0.27, 2.19, 4.9, 1.04, 3.44, 1065.0,
    13.9, 1.68, 2.12, 16.0, 101.0, 3.1, 3.39, 0.21, 2.14, 6.1, 0.91, 3.33, 985.0,
    14.1, 2.02, 2.4, 18.8, 103.0, 2.75, 2.92, 0.32, 2.38, 6.2, 1.07, 2.75, 1060.0,
    13.94, 1.73, 2.27, 17.4, 108.0, 2.88, 3.54, 0.32, 2.08, 8.9, 1.12, 3.1, 1260.0,
    13.05, 1.73, 2.04, 12.4, 92.0, 2.72, 3.27, 0.17, 2.91, 7.2, 1.12, 2.91, 1150.0,
    13.83, 1.65, 2.6, 17.2, 94.0, 2.45, 2.99, 0.22, 2.29, 5.6, 1.24, 3.37, 1265.0,
    13.82, 1.75, 2.42, 14.0, 111.0, 3.88, 3.74, 0.32, 1.87, 7.05, 1.01, 3.26, 1190.0,
    13.77, 1.9, 2.68, 17.1, 115.0, 3.0, 2.79, 0.39, 1.68, 6.3, 1.13, 2.93, 1375.0,
    13.74, 1.67, 2.25, 16.4, 118.0, 2.6, 2.9, 0.21, 1.62, 5.85, 0.92, 3.2, 1060.0,
    13.56, 1.73, 2.46, 20.5, 116.0, 2.96, 2.78, 0.2, 2.45, 6.25, 0.98, 3.03, 1120.0,
    14.22, 1.7, 2.3, 16.3, 118.0, 3.2, 3.0, 0.26, 2.03, 6.38, 0.94, 3.31, 970.0,
    13.29, 1.97, 2.68, 16.8, 102.0, 3.0, 3.23, 0.31, 1.66, 6.0, 1.07, 2.84, 1270.0,
    13.72, 1.43, 2.5, 16.7, 108.0, 3.4, 3.67, 0.19, 2.04, 6.8, 0.89, 2.87, 1285.0,
    12.37, 0.94, 1.36, 10.6, 88.0, 1.98, 0.57, 0.28, 0.42, 1.95, 1.05, 1.82, 520.0,
    12.33, 1.1, 2.28, 16.0, 101.0, 2.05, 1.09, 0.63, 0.41, 3.27, 1.25, 1.67, 680.0,
    12.64, 1.36, 2.02, 16.8, 100.0, 2.02, 1.41, 0.53, 0.62, 5.75, 0.98, 1.59, 450.0,
    13.67, 1.25, 1.92, 18.0, 94.0, 2.1, 1.79, 0.32, 0.73, 3.8, 1.23, 2.46, 630.0,
    12.37, 1.13, 2.16, 19.0, 87.0, 3.5, 3.1, 0.19, 1.87, 4.45, 1.22, 2.87, 420.0,
    12.17, 1.45, 2.53, 19.0, 104.0, 1.89, 1.75, 0.45, 1.03, 2.95, 1.45, 2.23, 355.0,
    12.37, 1.21, 2.56, 18.1, 98.0, 2.42, 2.65, 0.37, 2.08, 4.6, 1.19, 2.3, 678.0,
    13.11, 1.01, 1.7, 15.0, 78.0, 2.98, 3.18, 0.26, 2.28, 5.3, 1.12, 3.18, 502.0,
    12.37, 1.17, 1.92, 19.6, 78.0, 2.11, 2.0, 0.27, 1.04, 4.68, 1.12, 3.48, 510.0,
    13.34, 0.94, 2.36, 17.0, 110.0, 2.53, 1.3, 0.55, 0.42, 3.17, 1.02, 1.93, 750.0,
    12.21, 1.19, 1.75, 16.8, 151.0, 1.85, 1.28, 0.14, 2.5, 2.85, 1.28, 3.07, 718.0,
    12.29, 1.61, 2.21, 20.4, 103.0, 1.1, 1.02, 0.37, 1.46, 3.05, 0.906, 1.82, 870.0,
    13.86, 1.51, 2.67, 25.0, 86.0, 2.95, 2.86, 0.21, 1.87, 3.38, 1.36, 3.16, 410.0,
    13.49, 1.66, 2.24, 24.0, 87.0, 1.88, 1.84, 0.27, 1.03, 3.74, 0.98, 2.78, 472.0,
    12.99, 1.67, 2.6, 30.0, 139.0, 3.3, 2.89, 0.21, 1.96, 3.35, 1.31, 3.5, 985.0,
    11.96, 1.09, 2.3, 21.0, 101.0, 3.38, 2.14, 0.13, 1.65, 3.21, 0.99, 3.13, 886.0,
    11.66, 1.88, 1.92, 16.0, 97.0, 1.61, 1.57, 0.34, 1.15, 3.8, 1.23, 2.14, 428.0,
    13.03, 0.9, 1.71, 16.0, 86.0, 1.95, 2.03, 0.24, 1.46, 4.6, 1.19, 2.48, 392.0,
    11.84, 2.89, 2.23, 18.0, 112.0, 1.72, 1.32, 0.43, 0.95, 2.65, 0.96, 2.52, 500.0,
    12.33, 0.99, 1.95, 14.8, 136.0, 1.9, 1.85, 0.35, 2.76, 3.4, 1.06, 2.31, 750.0,
    12.7, 3.87, 2.4, 23.0, 101.0, 2.83, 2.55, 0.43, 1.95, 2.57, 1.19, 3.13, 463.0,
    12.0, 0.92, 2.0, 19.0, 86.0, 2.42, 2.26, 0.3, 1.43, 2.5, 1.38, 3.12, 278.0,
    12.72, 1.81, 2.2, 18.8, 86.0, 2.2, 2.53, 0.26, 1.77, 3.9, 1.16, 3.14, 714.0,
    12.08, 1.13, 2.51, 24.0, 78.0, 2.0, 1.58, 0.4, 1.4, 2.2, 1.31, 2.72, 630.0,
    13.05, 3.86, 2.32, 22.5, 85.0, 1.65, 1.59, 0.61, 1.62, 4.8, 0.84, 2.01, 515.0,
    11.84, 0.89, 2.58, 18.0, 94.0, 2.2, 2.21, 0.22, 2.35, 3.05, 0.79, 3.08, 520.0,
    12.67, 0.98, 2.24, 18.0, 99.0, 2.2, 1.94, 0.3, 1.46, 2.62, 1.23, 3.16, 450.0,
    12.16, 1.61, 2.31, 22.8, 90.0, 1.78, 1.69, 0.43, 1.56, 2.45, 1.33, 2.26, 495.0,
    11.65, 1.67, 2.62, 26.0, 88.0, 1.92, 1.61, 0.4, 1.34, 2.6, 1.36, 3.21, 562.0,
    11.64, 2.06, 2.46, 21.6, 84.0, 1.95, 1.69, 0.48, 1.35, 2.8, 1.0, 2.75, 680.0,
    12.08, 1.33, 2.3, 23.6, 70.0, 2.2, 1.59, 0.42, 1.38, 1.74, 1.07, 3.21, 625.0,
    12.08, 1.83, 2.32, 18.5, 81.0, 1.6, 1.5, 0.52, 1.64, 2.4, 1.08, 2.27, 480.0,
    12.0, 1.51, 2.42, 22.0, 86.0, 1.45, 1.25, 0.5, 1.63, 3.6, 1.05, 2.65, 450.0,
    12.69, 1.53, 2.26, 20.7, 80.0, 1.38, 1.46, 0.58, 1.62, 3.05, 0.96, 2.06, 495.0,
    12.29, 2.83, 2.22, 18.0, 88.0, 2.45, 2.25, 0.25, 1.99, 2.15, 1.15, 3.3, 290.0,
    11.62, 1.99, 2.28, 18.0, 98.0, 3.02, 2.26, 0.17, 1.35, 3.25, 1.16, 2.96, 345.0,
    12.47, 1.52, 2.2, 19.0, 162.0, 2.5, 2.27, 0.32, 3.28, 2.6, 1.16, 2.63, 937.0,
    11.81, 2.12, 2.74, 21.5, 134.0, 1.6, 0.99, 0.14, 1.56, 2.5, 0.95, 2.26, 625.0,
    12.29, 1.41, 1.98, 16.0, 85.0, 2.55, 2.5, 0.29, 1.77, 2.9, 1.23, 2.74, 428.0,
    12.37, 1.07, 2.1, 18.5, 88.0, 3.52, 3.75, 0.24, 1.95, 4.5, 1.04, 2.77, 660.0,
    12.29, 3.17, 2.21, 18.0, 88.0, 2.85, 2.99, 0.45, 2.81, 2.3, 1.42, 2.83, 406.0,
    12.08, 2.08, 1.7, 17.5, 97.0, 2.23, 2.17, 0.26, 1.4, 3.3, 1.27, 2.96, 710.0,
    12.6, 1.34, 1.9, 18.5, 88.0, 1.45, 1.36, 0.29, 1.35, 2.45, 1.04, 2.77, 562.0,
    12.34, 2.45, 2.46, 21.0, 98.0, 2.56, 2.11, 0.34, 1.31, 2.8, 0.8, 3.38, 438.0,
    11.82, 1.72, 1.88, 19.5, 86.0, 2.5, 1.64, 0.37, 1.42, 2.06, 0.94, 2.44, 415.0,
    12.51, 1.73, 1.98, 20.5, 85.0, 2.2, 1.92, 0.32, 1.48, 2.94, 1.04, 3.57, 672.0,
    12.42, 2.55, 2.27, 22.0, 90.0, 1.68, 1.84, 0.66, 1.42, 2.7, 0.86, 3.3, 315.0,
    12.25, 1.73, 2.12, 19.0, 80.0, 1.65, 2.03, 0.37, 1.63, 3.4, 1.0, 3.17, 510.0,
    12.72, 1.75, 2.28, 22.5, 84.0, 1.38, 1.76, 0.48, 1.63, 3.3, 0.88, 2.42, 488.0,
    12.22, 1.29, 1.94, 19.0, 92.0, 2.36, 2.04, 0.39, 2.08, 2.7, 0.86, 3.02, 312.0,
    11.61, 1.35, 2.7, 20.0, 94.0, 2.74, 2.92, 0.29, 2.49, 2.65, 0.96, 3.26, 680.0,
    11.46, 3.74, 1.82, 19.5, 107.0, 3.18, 2.58, 0.24, 3.58, 2.9, 0.75, 2.81, 562.0,
    12.52, 2.43, 2.17, 21.0, 88.0, 2.55, 2.27, 0.26, 1.22, 2.0, 0.9, 2.78, 325.0,
    11.76, 2.68, 2.92, 20.0, 103.0, 1.75, 2.03, 0.6, 1.05, 3.8, 1.23, 2.5, 607.0,
    11.41, 0.74, 2.5, 21.0, 88.0, 2.48, 2.01, 0.42, 1.44, 3.08, 1.1, 2.31, 434.0,
    12.08, 1.39, 2.5, 22.5, 84.0, 2.56, 2.29, 0.43, 1.04, 2.9, 0.93, 3.19, 385.0,
    11.03, 1.51, 2.2, 21.5, 85.0, 2.46, 2.17, 0.52, 2.01, 1.9, 1.71, 2.87, 407.0,
    11.82, 1.47, 1.99, 20.8, 86.0, 1.98, 1.6, 0.3, 1.53, 1.95, 0.95, 3.33, 495.0,
    12.42, 1.61, 2.19, 22.5, 108.0, 2.0, 2.09, 0.34, 1.61, 2.06, 1.06, 2.96, 345.0,
    12.77, 3.43, 1.98, 16.0, 80.0, 1.63, 1.25, 0.43, 0.83, 3.4, 0.7, 2.12, 372.0,
    12.0, 3.43, 2.0, 19.0, 87.0, 2.0, 1.64, 0.37, 1.87, 1.28, 0.93, 3.05, 564.0,
    11.45, 2.4, 2.42, 20.0, 96.0, 2.9, 2.79, 0.32, 1.83, 3.25, 0.8, 3.39, 625.0,
    11.56, 2.05, 3.23, 28.5, 119.0, 3.18, 5.08, 0.47, 1.87, 6.0, 0.93, 3.69, 465.0,
    12.42, 4.43, 2.73, 26.5, 102.0, 2.2, 2.13, 0.43, 1.71, 2.08, 0.92, 3.12, 365.0,
    13.05, 5.8, 2.13, 21.5, 86.0, 2.62, 2.65, 0.3, 2.01, 2.6, 0.73, 3.1, 380.0,
    11.87, 4.31, 2.39, 21.0, 82.0, 2.86, 3.03, 0.21, 2.91, 2.8, 0.75, 3.64, 380.0,
    12.07, 2.16, 2.17, 21.0, 85.0, 2.6, 2.65, 0.37, 1.35, 2.76, 0.86, 3.28, 378.0,
    12.43, 1.53, 2.29, 21.5, 86.0, 2.74, 3.15, 0.39, 1.77, 3.94, 0.69, 2.84, 352.0,
    11.79, 2.13, 2.78, 28.5, 92.0, 2.13, 2.24, 0.58, 1.76, 3.0, 0.97, 2.44, 466.0,
    12.37, 1.63, 2.3, 24.5, 88.0, 2.22, 2.45, 0.4, 1.9, 2.12, 0.89, 2.78, 342.0,
    12.04, 4.3, 2.38, 22.0, 80.0, 2.1, 1.75, 0.42, 1.35, 2.6, 0.79, 2.57, 580.0,
    12.86, 1.35, 2.32, 18.0, 122.0, 1.51, 1.25, 0.21, 0.94, 4.1, 0.76, 1.29, 630.0,
    12.88, 2.99, 2.4, 20.0, 104.0, 1.3, 1.22, 0.24, 0.83, 5.4, 0.74, 1.42, 530.0,
    12.81, 2.31, 2.4, 24.0, 98.0, 1.15, 1.09, 0.27, 0.83, 5.7, 0.66, 1.36, 560.0,
    12.7, 3.55, 2.36, 21.5, 106.0, 1.7, 1.2, 0.17, 0.84, 5.0, 0.78, 1.29, 600.0,
    12.51, 1.24, 2.25, 17.5, 85.0, 2.0, 0.58, 0.6, 1.25, 5.45, 0.75, 1.51, 650.0,
    12.6, 2.46, 2.2, 18.5, 94.0, 1.62, 0.66, 0.63, 0.94, 7.1, 0.73, 1.58, 695.0,
    12.25, 4.72, 2.54, 21.0, 89.0, 1.38, 0.47, 0.53, 0.8, 3.85, 0.75, 1.27, 720.0,
    12.53, 5.51, 2.64, 25.0, 96.0, 1.79, 0.6, 0.63, 1.1, 5.0, 0.82, 1.69, 515.0,
    13.49, 3.59, 2.19, 19.5, 88.0, 1.62, 0.48, 0.58, 0.88, 5.7, 0.81, 1.82, 580.0,
    12.84, 2.96, 2.61, 24.0, 101.0, 2.32, 0.6, 0.53, 0.81, 4.92, 0.89, 2.15, 590.0,
    12.93, 2.81, 2.7, 21.0, 96.0, 1.54, 0.5, 0.53, 0.75, 4.6, 0.77, 2.31, 600.0,
    13.36, 2.56, 2.35, 20.0, 89.0, 1.4, 0.5, 0.37, 0.64, 5.6, 0.7, 2.47, 780.0,
    13.52, 3.17, 2.72, 23.5, 97.0, 1.55, 0.52, 0.5, 0.55, 4.35, 0.89, 2.06, 520.0,
    13.62, 4.95, 2.35, 20.0, 92.0, 2.0, 0.8, 0.47, 1.02, 4.4, 0.91, 2.05, 550.0,
    12.25, 3.88, 2.2, 18.5, 112.0, 1.38, 0.78, 0.29, 1.14, 8.21, 0.65, 2.0, 855.0,
    13.16, 3.57, 2.15, 21.0, 102.0, 1.5, 0.55, 0.43, 1.3, 4.0, 0.6, 1.68, 830.0,
    13.88, 5.04, 2.23, 20.0, 80.0, 0.98, 0.34, 0.4, 0.68, 4.9, 0.58, 1.33, 415.0,
    12.87, 4.61, 2.48, 21.5, 86.0, 1.7, 0.65, 0.47, 0.86, 7.65, 0.54, 1.86, 625.0,
    13.32, 3.24, 2.38, 21.5, 92.0, 1.93, 0.76, 0.45, 1.25, 8.42, 0.55, 1.62, 650.0,
    13.08, 3.9, 2.36, 21.5, 113.0, 1.41, 1.39, 0.34, 1.14, 9.4, 0.57, 1.33, 550.0,
    13.5, 3.12, 2.62, 24.0, 123.0, 1.4, 1.57, 0.22, 1.25, 8.6, 0.59, 1.3, 500.0,
    12.79, 2.67, 2.48, 22.0, 112.0, 1.48, 1.36, 0.24, 1.26, 10.8, 0.48, 1.47, 480.0,
    13.11, 1.9, 2.75, 25.5, 116.0, 2.2, 1.28, 0.26, 1.56, 7.1, 0.61, 1.33, 425.0,
    13.23, 3.3, 2.28, 18.5, 98.0, 1.8, 0.83, 0.61, 1.87, 10.52, 0.56, 1.51, 675.0,
    12.58, 1.29, 2.1, 20.0, 103.0, 1.48, 0.58, 0.53, 1.4, 7.6, 0.58, 1.55, 640.0,
    13.17, 5.19, 2.32, 22.0, 93.0, 1.74, 0.63, 0.61, 1.55, 7.9, 0.6, 1.48, 725.0,
    13.84, 4.12, 2.38, 19.5, 89.0, 1.8, 0.83, 0.48, 1.56, 9.01, 0.57, 1.64, 480.0,
    12.45, 3.03, 2.64, 27.0, 97.0, 1.9, 0.58, 0.63, 1.14, 7.5, 0.67, 1.73, 880.0,
    14.34, 1.68, 2.7, 25.0, 98.0, 2.8, 1.31, 0.53, 2.7, 13.0, 0.57, 1.96, 660.0,
    13.48, 1.67, 2.64, 22.5, 89.0, 2.6, 1.1, 0.52, 2.29, 11.75, 0.57, 1.78, 620.0,
    12.36, 3.83, 2.38, 21.0, 88.0, 2.3, 0.92, 0.5, 1.04, 7.65, 0.56, 1.58, 520.0,
    13.69, 3.26, 2.54, 20.0, 107.0, 1.83, 0.56, 0.5, 0.8, 5.88, 0.96, 1.82, 680.0,
    12.85, 3.27, 2.58, 22.0, 106.0, 1.65, 0.6, 0.6, 0.96, 5.58, 0.87, 2.11, 570.0,
    12.96, 3.45, 2.35, 18.5, 106.0, 1.39, 0.7, 0.4, 0.94, 5.28, 0.68, 1.75, 675.0,
    13.78, 2.76, 2.3, 22.0, 90.0, 1.35, 0.68, 0.41, 1.03, 9.58, 0.7, 1.68, 615.0,
    13.73, 4.36, 2.26, 22.5, 88.0, 1.28, 0.47, 0.52, 1.15, 6.62, 0.78, 1.75, 520.0,
    13.45, 3.7, 2.6, 23.0, 111.0, 1.7, 0.92, 0.43, 1.46, 10.68, 0.85, 1.56, 695.0,
    12.82, 3.37, 2.3, 19.5, 88.0, 1.48, 0.66, 0.4, 0.97, 10.26, 0.72, 1.75, 685.0,
    13.58, 2.58, 2.69, 24.5, 105.0, 1.55, 0.84, 0.39, 1.54, 8.66, 0.74, 1.8, 750.0,
    13.4, 4.6, 2.86, 25.0, 112.0, 1.98, 0.96, 0.27, 1.11, 8.5, 0.67, 1.92, 630.0,
    12.2, 3.03, 2.32, 19.0, 96.0, 1.25, 0.49, 0.4, 0.73, 5.5, 0.66, 1.83, 510.0,
    12.77, 2.39, 2.28, 19.5, 86.0, 1.39, 0.51, 0.48, 0.64, 9.899999, 0.57, 1.63, 470.0,
    14.16, 2.51, 2.48, 20.0, 91.0, 1.68, 0.7, 0.44, 1.24, 9.7, 0.62, 1.71, 660.0,
    13.71, 5.65, 2.45, 20.5, 95.0, 1.68, 0.61, 0.52, 1.06, 7.7, 0.64, 1.74, 740.0,
    13.4, 3.91, 2.48, 23.0, 102.0, 1.8, 0.75, 0.43, 1.41, 7.3, 0.7, 1.56, 750.0,
    13.27, 4.28, 2.26, 20.0, 120.0, 1.59, 0.69, 0.43, 1.35, 10.2, 0.59, 1.56, 835.0,
    13.17, 2.59, 2.37, 20.0, 120.0, 1.65, 0.68, 0.53, 1.46, 9.3, 0.6, 1.62, 840.0,
    14.13, 4.1, 2.74, 24.5, 96.0, 2.05, 0.76, 0.56, 1.35, 9.2, 0.61, 1.6, 560.0
  ]

  val wineTargets : int list = [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2
  ]

  fun loadIris () : class_dataset =
    {
      x = Tensor.fromRealVector ([150, 4], irisData),
      y = Tensor.fromList TensorDtype.i64 ([150], List.map Int64.fromInt irisTargets),
      featureNames = Vector.fromList [
        "sepal length (cm)",
        "sepal width (cm)",
        "petal length (cm)",
        "petal width (cm)"
      ],
      targetNames = Vector.fromList ["setosa", "versicolor", "virginica"]
    }

  fun loadWine () : class_dataset =
    {
      x = Tensor.fromRealVector ([178, 13], wineData),
      y = Tensor.fromList TensorDtype.i64 ([178], List.map Int64.fromInt wineTargets),
      featureNames = Vector.fromList [
        "alcohol",
        "malic_acid",
        "ash",
        "alcalinity_of_ash",
        "magnesium",
        "total_phenols",
        "flavanoids",
        "nonflavanoid_phenols",
        "proanthocyanins",
        "color_intensity",
        "hue",
        "od280/od315_of_diluted_wines",
        "proline"
      ],
      targetNames = Vector.fromList ["class_0", "class_1", "class_2"]
    }

  fun makeBlobs {nSamples, nFeatures, centers, clusterStd, seed} =
    let
      val () = checkSampleFeature (nSamples, nFeatures)
      val () =
        if centers <= 0 then
          MlError.fail (MlError.InvalidConfig, "centers must be positive")
        else if centers > #maxClasses MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "centers exceeds maxClasses")
        else
          checkDenseBytes ("centers matrix", centers, nFeatures)
      val () = checkNonNegFinite ("clusterStd", clusterStd)
      val g0 = Random.fromSeed seed
      val (cMat, g1) = Tensor.randUniform {low = ~10.0, high = 10.0} [centers, nFeatures] g0
      val (noiseMat, g2) = Tensor.randNormal {mean = 0.0, std = clusterStd} [nSamples, nFeatures] g1
      val cVec = Tensor.toRealVector cMat
      val nVec = Tensor.toRealVector noiseMat
      val yRaw = Array.tabulate (nSamples, fn i => Int64.fromInt (i mod centers))
      val xRaw = RealArray.array (nSamples * nFeatures, 0.0)
      fun fillSample (i, cIdx) =
        let
          val base = i * nFeatures
          val cBase = cIdx * nFeatures
          fun lp j =
            if j >= nFeatures then ()
            else
              (RealArray.update (xRaw, base + j,
                 RealVector.sub (cVec, cBase + j) + RealVector.sub (nVec, base + j));
               lp (j + 1))
        in
          lp 0
        end
      val () =
        let
          fun lp i =
            if i >= nSamples then ()
            else (fillSample (i, i mod centers); lp (i + 1))
        in
          lp 0
        end
      val xUnshuffled = Tensor.fromRealVector ([nSamples, nFeatures], RealArray.vector xRaw)
      val yUnshuffled = Tensor.fromVector TensorDtype.i64 ([nSamples], Array.vector yRaw)
      val (perm, _) = Tensor.randPerm nSamples g2
    in
      {
        x = MlMatrix.takeRows (xUnshuffled, perm),
        y = MlMatrix.takeLabels (yUnshuffled, perm),
        centers = cMat
      }
    end

  fun makeMoons {nSamples, noise, shuffle, seed} =
    let
      val () = checkSampleFeature (nSamples, 2)
      val () = checkNonNegFinite ("noise", noise)
      val nOut = nSamples div 2
      val nIn = nSamples - nOut
      val xArr = RealArray.array (nSamples * 2, 0.0)
      val yArr = Array.array (nSamples, Int64.fromInt 0)
      fun setRow (i, x0, x1, lbl) =
        (RealArray.update (xArr, 2 * i, x0);
         RealArray.update (xArr, 2 * i + 1, x1);
         Array.update (yArr, i, Int64.fromInt lbl))
      val () =
        let
          val denomOut = if nOut <= 1 then 1.0 else Real.fromInt (nOut - 1)
          fun lpOut i =
            if i >= nOut then ()
            else
              let
                val theta = Math.pi * Real.fromInt i / denomOut
              in
                setRow (i, Math.cos theta, Math.sin theta, 0);
                lpOut (i + 1)
              end
          val denomIn = if nIn <= 1 then 1.0 else Real.fromInt (nIn - 1)
          fun lpIn i =
            if i >= nIn then ()
            else
              let
                val theta = Math.pi * Real.fromInt i / denomIn
              in
                setRow (nOut + i, 1.0 - Math.cos theta, 1.0 - Math.sin theta - 0.5, 1);
                lpIn (i + 1)
              end
        in
          lpOut 0;
          lpIn 0
        end
      val g0 = Random.fromSeed seed
      val xClean = Tensor.fromRealVector ([nSamples, 2], RealArray.vector xArr)
      val (xNoisy, g1) =
        if noise > 0.0 then
          let
            val (eps, gNext) = Tensor.randNormal {mean = 0.0, std = noise} [nSamples, 2] g0
          in
            (Tensor.add (xClean, eps), gNext)
          end
        else
          (xClean, g0)
      val yBase = Tensor.fromVector TensorDtype.i64 ([nSamples], Array.vector yArr)
    in
      if shuffle then
        let
          val (perm, _) = Tensor.randPerm nSamples g1
        in
          {x = MlMatrix.takeRows (xNoisy, perm), y = MlMatrix.takeLabels (yBase, perm)}
        end
      else
        {x = xNoisy, y = yBase}
    end

  fun makeCircles {nSamples, noise, factor, shuffle, seed} =
    let
      val () = checkSampleFeature (nSamples, 2)
      val () = checkNonNegFinite ("noise", noise)
      val () =
        if not (Real.isFinite factor) orelse factor < 0.0 orelse factor >= 1.0 then
          MlError.fail (MlError.InvalidConfig, "factor must be in [0, 1)")
        else
          ()
      val nOut = nSamples div 2
      val nIn = nSamples - nOut
      val xArr = RealArray.array (nSamples * 2, 0.0)
      val yArr = Array.array (nSamples, Int64.fromInt 0)
      val twoPi = 2.0 * Math.pi
      val () =
        let
          val dOut = Real.fromInt (Int.max (1, nOut))
          fun lpOut i =
            if i >= nOut then ()
            else
              let
                val t = twoPi * Real.fromInt i / dOut
              in
                RealArray.update (xArr, 2 * i, Math.cos t);
                RealArray.update (xArr, 2 * i + 1, Math.sin t);
                Array.update (yArr, i, Int64.fromInt 0);
                lpOut (i + 1)
              end
          val dIn = Real.fromInt (Int.max (1, nIn))
          fun lpIn i =
            if i >= nIn then ()
            else
              let
                val t = twoPi * Real.fromInt i / dIn
                val r = nOut + i
              in
                RealArray.update (xArr, 2 * r, factor * Math.cos t);
                RealArray.update (xArr, 2 * r + 1, factor * Math.sin t);
                Array.update (yArr, r, Int64.fromInt 1);
                lpIn (i + 1)
              end
        in
          lpOut 0;
          lpIn 0
        end
      val g0 = Random.fromSeed seed
      val xClean = Tensor.fromRealVector ([nSamples, 2], RealArray.vector xArr)
      val (xNoisy, g1) =
        if noise > 0.0 then
          let
            val (eps, gNext) = Tensor.randNormal {mean = 0.0, std = noise} [nSamples, 2] g0
          in
            (Tensor.add (xClean, eps), gNext)
          end
        else
          (xClean, g0)
      val yBase = Tensor.fromVector TensorDtype.i64 ([nSamples], Array.vector yArr)
    in
      if shuffle then
        let
          val (perm, _) = Tensor.randPerm nSamples g1
        in
          {x = MlMatrix.takeRows (xNoisy, perm), y = MlMatrix.takeLabels (yBase, perm)}
        end
      else
        {x = xNoisy, y = yBase}
    end

  fun makeClassification {nSamples, nFeatures, nInformative, nRedundant, nClasses, classSep, flipY, seed} =
    let
      val () = checkSampleFeature (nSamples, nFeatures)
      val () =
        if nInformative <= 0 orelse nRedundant < 0 orelse nInformative + nRedundant > nFeatures then
          MlError.fail (MlError.InvalidConfig,
            "require nInformative >= 1, nRedundant >= 0, and nInformative + nRedundant <= nFeatures")
        else if nClasses < 2 then
          MlError.fail (MlError.InvalidConfig, "nClasses must be at least 2")
        else if nClasses > #maxClasses MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nClasses exceeds maxClasses")
        else if nInformative < 30 andalso IntInf.pow (IntInf.fromInt 2, nInformative) < IntInf.fromInt nClasses then
          MlError.fail (MlError.InvalidConfig, "nClasses exceeds 2^nInformative")
        else if not (Real.isFinite flipY) orelse flipY < 0.0 orelse flipY > 1.0 then
          MlError.fail (MlError.InvalidConfig, "flipY must be in [0, 1]")
        else
          (checkNonNegFinite ("classSep", classSep);
           checkDenseBytes ("class vertices", nClasses, nInformative);
           checkDenseBytes ("informative mixing matrix", nInformative, nInformative);
           if nRedundant > 0 then checkDenseBytes ("redundant mixing matrix", nInformative, nRedundant) else ())
      val g0 = Random.fromSeed seed
      (* Build nClasses distinct hypercube vertices in {-classSep, +classSep}^nInformative *)
      val (vertices, g1) =
        let
          fun vertexFromBits (code : Word64.word) : real list =
            List.tabulate (nInformative, fn b =>
              if b < 64 andalso Word64.andb (Word64.>> (code, Word.fromInt b), 0w1) = 0w1 then
                classSep
              else if b >= 64 then
                classSep
              else
                ~classSep)
        in
          if nInformative <= 16 then
            let
              val pow2 = Word64.toInt (Word64.<< (0w1, Word.fromInt nInformative))
              val (chosen, gNext) = Tensor.randChoice {n = pow2, k = nClasses, replace = false, weights = NONE} g0
              val cv = Tensor.toVector chosen
              val flat = List.concat (List.tabulate (nClasses, fn c =>
                vertexFromBits (Word64.fromInt (Int64.toInt (Vector.sub (cv, c))))))
            in
              (Tensor.fromList TensorDtype.f64 ([nClasses, nInformative], flat), gNext)
            end
          else
            let
              val mask =
                if nInformative >= 64 then Word64.notb 0w0
                else Word64.- (Word64.<< (0w1, Word.fromInt nInformative), 0w1)
              fun drawUnique (seen, acc, count, g) =
                if count >= nClasses then (acc, g)
                else
                  let
                    val (w, gNext) = Random.word64 g
                    val code = Word64.andb (w, mask)
                  in
                    if W64Set.member (seen, code) then
                      drawUnique (seen, acc, count, gNext)
                    else
                      drawUnique (W64Set.add (seen, code), code :: acc, count + 1, gNext)
                  end
              val (codes, gNext) = drawUnique (W64Set.empty, [], 0, g0)
              val flat = List.concat (List.map vertexFromBits (List.rev codes))
            in
              (Tensor.fromList TensorDtype.f64 ([nClasses, nInformative], flat), gNext)
            end
        end
      val (zInf, g2) = Tensor.randNormal {mean = 0.0, std = 1.0} [nSamples, nInformative] g1
      val (aRaw, g3) = Tensor.randUniform {low = ~1.0, high = 1.0} [nInformative, nInformative] g2
      val scaleInf = 1.0 / Math.sqrt (Real.fromInt nInformative)
      val aMix = Tensor.mul (aRaw, Tensor.scalar TensorDtype.f64 scaleInf)
      val xInfNoise = Blas.matmul (zInf, aMix)
      val vVec = Tensor.toRealVector vertices
      val xnVec = Tensor.toRealVector xInfNoise
      val xInfArr = RealArray.array (nSamples * nInformative, 0.0)
      val yArr = Array.array (nSamples, Int64.fromInt 0)
      val () =
        let
          fun lp i =
            if i >= nSamples then ()
            else
              let
                val c = i mod nClasses
                val base = i * nInformative
                val cBase = c * nInformative
                fun col j =
                  if j >= nInformative then ()
                  else
                    (RealArray.update (xInfArr, base + j,
                       RealVector.sub (vVec, cBase + j) + RealVector.sub (xnVec, base + j));
                     col (j + 1))
              in
                Array.update (yArr, i, Int64.fromInt c);
                col 0;
                lp (i + 1)
              end
        in
          lp 0
        end
      val xInf = Tensor.fromRealVector ([nSamples, nInformative], RealArray.vector xInfArr)
      val (xRedOpt, g4) =
        if nRedundant > 0 then
          let
            val (bRaw, gNext) = Tensor.randUniform {low = ~1.0, high = 1.0} [nInformative, nRedundant] g3
            val bMix = Tensor.mul (bRaw, Tensor.scalar TensorDtype.f64 scaleInf)
          in
            (SOME (Blas.matmul (xInf, bMix)), gNext)
          end
        else
          (NONE, g3)
      val nNoise = nFeatures - nInformative - nRedundant
      val (xNoiseOpt, g5) =
        if nNoise > 0 then
          let
            val (xn, gNext) = Tensor.randNormal {mean = 0.0, std = 1.0} [nSamples, nNoise] g4
          in
            (SOME xn, gNext)
          end
        else
          (NONE, g4)
      val parts =
        [xInf]
        @ (case xRedOpt of SOME r => [r] | NONE => [])
        @ (case xNoiseOpt of SOME z => [z] | NONE => [])
      val xFull = Tensor.concat {axis = 1} parts
      (* Flip flipY fraction of labels deterministically *)
      val g6 =
        if flipY > 0.0 then
          let
            fun lp (i, g) =
              if i >= nSamples then g
              else
                let
                  val (u, g') = Random.real g
                in
                  if u < flipY then
                    let
                      val (newC, g'') = Random.int (0, nClasses - 1) g'
                    in
                      Array.update (yArr, i, Int64.fromInt newC);
                      lp (i + 1, g'')
                    end
                  else
                    lp (i + 1, g')
                end
          in
            lp (0, g5)
          end
        else
          g5
      val yFull = Tensor.fromVector TensorDtype.i64 ([nSamples], Array.vector yArr)
      val (perm, _) = Tensor.randPerm nSamples g6
    in
      {
        x = MlMatrix.takeRows (xFull, perm),
        y = MlMatrix.takeLabels (yFull, perm)
      }
    end

  fun makeRegression {nSamples, nFeatures, nInformative, nTargets, bias, noise, seed} =
    let
      val () = checkSampleFeature (nSamples, nFeatures)
      val () =
        if nInformative < 0 orelse nInformative > nFeatures then
          MlError.fail (MlError.InvalidConfig, "nInformative must be in [0, nFeatures]")
        else if nTargets <= 0 then
          MlError.fail (MlError.InvalidConfig, "nTargets must be positive")
        else if nTargets > #maxFeatures MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nTargets exceeds maxFeatures")
        else if not (Real.isFinite bias) then
          MlError.fail (MlError.InvalidConfig, "bias must be finite")
        else
          (checkNonNegFinite ("noise", noise);
           checkDenseBytes ("target matrix", nSamples, nTargets);
           checkDenseBytes ("coefficient matrix", nFeatures, nTargets))
      val g0 = Random.fromSeed seed
      val (x, g1) = Tensor.randNormal {mean = 0.0, std = 1.0} [nSamples, nFeatures] g0
      val (coefInf, g2) =
        if nInformative > 0 then
          Tensor.randUniform {low = 0.0, high = 100.0} [nInformative, nTargets] g1
        else
          (Tensor.zeros TensorDtype.f64 [0, nTargets], g1)
      val coefMat =
        if nInformative = nFeatures then
          coefInf
        else
          Tensor.concat {axis = 0} [coefInf, Tensor.zeros TensorDtype.f64 [nFeatures - nInformative, nTargets]]
      val yClean = Tensor.add (Blas.matmul (x, coefMat), Tensor.scalar TensorDtype.f64 bias)
      val yNoisy =
        if noise > 0.0 then
          let
            val (eps, _) = Tensor.randNormal {mean = 0.0, std = noise} [nSamples, nTargets] g2
          in
            Tensor.add (yClean, eps)
          end
        else
          yClean
    in
      if nTargets = 1 then
        {
          x = x,
          y = Tensor.reshape (yNoisy, [nSamples]),
          coef = Tensor.reshape (coefMat, [nFeatures])
        }
      else
        {x = x, y = yNoisy, coef = coefMat}
    end

  fun makeFriedman1 {nSamples, nFeatures, noise, seed} =
    let
      val () = checkSampleFeature (nSamples, nFeatures)
      val () =
        if nFeatures < 5 then
          MlError.fail (MlError.InvalidConfig, "makeFriedman1 requires nFeatures >= 5")
        else
          checkNonNegFinite ("noise", noise)
      val g0 = Random.fromSeed seed
      val (x, g1) = Tensor.randUniform {low = 0.0, high = 1.0} [nSamples, nFeatures] g0
      val xVec = Tensor.toRealVector x
      val yArr = RealArray.array (nSamples, 0.0)
      val () =
        let
          fun lp i =
            if i >= nSamples then ()
            else
              let
                val b = i * nFeatures
                val x0 = RealVector.sub (xVec, b)
                val x1 = RealVector.sub (xVec, b + 1)
                val x2 = RealVector.sub (xVec, b + 2)
                val x3 = RealVector.sub (xVec, b + 3)
                val x4 = RealVector.sub (xVec, b + 4)
                val d2 = x2 - 0.5
                val v = 10.0 * Math.sin (Math.pi * x0 * x1) + 20.0 * d2 * d2 + 10.0 * x3 + 5.0 * x4
              in
                RealArray.update (yArr, i, v);
                lp (i + 1)
              end
        in
          lp 0
        end
      val yClean = Tensor.fromRealVector ([nSamples], RealArray.vector yArr)
      val yOut =
        if noise > 0.0 then
          Tensor.add (yClean, #1 (Tensor.randNormal {mean = 0.0, std = noise} [nSamples] g1))
        else
          yClean
    in
      {x = x, y = yOut}
    end

  fun makeFriedman23Helper (isF3 : bool, {nSamples, noise, seed} : {nSamples : int, noise : real, seed : Word64.word}) =
    let
      val () = checkSampleFeature (nSamples, 4)
      val () = checkNonNegFinite ("noise", noise)
      val g0 = Random.fromSeed seed
      val (uMat, g1) = Tensor.randUniform {low = 0.0, high = 1.0} [nSamples, 4] g0
      val uVec = Tensor.toRealVector uMat
      val xArr = RealArray.array (nSamples * 4, 0.0)
      val yArr = RealArray.array (nSamples, 0.0)
      val pi40 = 40.0 * Math.pi
      val pi520 = 520.0 * Math.pi
      val () =
        let
          fun lp i =
            if i >= nSamples then ()
            else
              let
                val b = i * 4
                val x0 = 100.0 * RealVector.sub (uVec, b)
                val x1 = pi40 + pi520 * RealVector.sub (uVec, b + 1)
                val x2 = RealVector.sub (uVec, b + 2)
                val x3 = 1.0 + 10.0 * RealVector.sub (uVec, b + 3)
                val term = x1 * x2 - 1.0 / (x1 * x3)
                val yv =
                  if isF3 then
                    Math.atan (term / (if Real.abs x0 < 1.0e~15 then 1.0e~15 else x0))
                  else
                    Math.sqrt (x0 * x0 + term * term)
              in
                RealArray.update (xArr, b, x0);
                RealArray.update (xArr, b + 1, x1);
                RealArray.update (xArr, b + 2, x2);
                RealArray.update (xArr, b + 3, x3);
                RealArray.update (yArr, i, yv);
                lp (i + 1)
              end
        in
          lp 0
        end
      val xOut = Tensor.fromRealVector ([nSamples, 4], RealArray.vector xArr)
      val yClean = Tensor.fromRealVector ([nSamples], RealArray.vector yArr)
      val yOut =
        if noise > 0.0 then
          Tensor.add (yClean, #1 (Tensor.randNormal {mean = 0.0, std = noise} [nSamples] g1))
        else
          yClean
    in
      {x = xOut, y = yOut}
    end

  fun makeFriedman2 spec = makeFriedman23Helper (false, spec)
  fun makeFriedman3 spec = makeFriedman23Helper (true, spec)

  fun makeSwissRoll {nSamples, noise, seed} =
    let
      val () = checkSampleFeature (nSamples, 3)
      val () = checkNonNegFinite ("noise", noise)
      val g0 = Random.fromSeed seed
      val (u, g1) = Tensor.randUniform {low = 0.0, high = 1.0} [nSamples] g0
      val (yCoord, g2) = Tensor.randUniform {low = 0.0, high = 21.0} [nSamples] g1
      val uVec = Tensor.toRealVector u
      val yVec = Tensor.toRealVector yCoord
      val tArr = RealArray.array (nSamples, 0.0)
      val xArr = RealArray.array (nSamples * 3, 0.0)
      val () =
        let
          fun lp i =
            if i >= nSamples then ()
            else
              let
                val t = 1.5 * Math.pi * (1.0 + 2.0 * RealVector.sub (uVec, i))
                val b = i * 3
              in
                RealArray.update (tArr, i, t);
                RealArray.update (xArr, b, t * Math.cos t);
                RealArray.update (xArr, b + 1, RealVector.sub (yVec, i));
                RealArray.update (xArr, b + 2, t * Math.sin t);
                lp (i + 1)
              end
        in
          lp 0
        end
      val xClean = Tensor.fromRealVector ([nSamples, 3], RealArray.vector xArr)
      val xOut =
        if noise > 0.0 then
          Tensor.add (xClean, #1 (Tensor.randNormal {mean = 0.0, std = noise} [nSamples, 3] g2))
        else
          xClean
    in
      {x = xOut, t = Tensor.fromRealVector ([nSamples], RealArray.vector tArr)}
    end

  fun makeSCurve {nSamples, noise, seed} =
    let
      val () = checkSampleFeature (nSamples, 3)
      val () = checkNonNegFinite ("noise", noise)
      val g0 = Random.fromSeed seed
      val (u, g1) = Tensor.randUniform {low = 0.0, high = 1.0} [nSamples] g0
      val (yCoord, g2) = Tensor.randUniform {low = 0.0, high = 2.0} [nSamples] g1
      val uVec = Tensor.toRealVector u
      val yVec = Tensor.toRealVector yCoord
      val tArr = RealArray.array (nSamples, 0.0)
      val xArr = RealArray.array (nSamples * 3, 0.0)
      val () =
        let
          fun lp i =
            if i >= nSamples then ()
            else
              let
                val t = 3.0 * Math.pi * (RealVector.sub (uVec, i) - 0.5)
                val sgn = if t < 0.0 then ~1.0 else if t > 0.0 then 1.0 else 0.0
                val b = i * 3
              in
                RealArray.update (tArr, i, t);
                RealArray.update (xArr, b, Math.sin t);
                RealArray.update (xArr, b + 1, RealVector.sub (yVec, i));
                RealArray.update (xArr, b + 2, sgn * (Math.cos t - 1.0));
                lp (i + 1)
              end
        in
          lp 0
        end
      val xClean = Tensor.fromRealVector ([nSamples, 3], RealArray.vector xArr)
      val xOut =
        if noise > 0.0 then
          Tensor.add (xClean, #1 (Tensor.randNormal {mean = 0.0, std = noise} [nSamples, 3] g2))
        else
          xClean
    in
      {x = xOut, t = Tensor.fromRealVector ([nSamples], RealArray.vector tArr)}
    end

  fun makeSparseUncorrelated {nSamples, nFeatures, seed} =
    let
      val () = checkSampleFeature (nSamples, nFeatures)
      val () =
        if nFeatures < 4 then
          MlError.fail (MlError.InvalidConfig, "makeSparseUncorrelated requires nFeatures >= 4")
        else
          ()
      val g0 = Random.fromSeed seed
      val (x, g1) = Tensor.randNormal {mean = 0.0, std = 1.0} [nSamples, nFeatures] g0
      val (eps, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [nSamples] g1
      val xVec = Tensor.toRealVector x
      val eVec = Tensor.toRealVector eps
      val yVec = RealVector.tabulate (nSamples, fn i =>
        let
          val b = i * nFeatures
          val x0 = RealVector.sub (xVec, b)
          val x1 = RealVector.sub (xVec, b + 1)
          val x2 = RealVector.sub (xVec, b + 2)
          val x3 = RealVector.sub (xVec, b + 3)
        in
          x0 + 2.0 * x1 - 2.0 * x2 - 1.5 * x3 + RealVector.sub (eVec, i)
        end)
    in
      {x = x, y = Tensor.fromRealVector ([nSamples], yVec)}
    end

  fun makeLowRankMatrix {nSamples, nFeatures, effectiveRank, tailStrength, seed} =
    let
      val () = checkSampleFeature (nSamples, nFeatures)
      val () =
        if effectiveRank <= 0 then
          MlError.fail (MlError.InvalidConfig, "effectiveRank must be positive")
        else if not (Real.isFinite tailStrength) orelse tailStrength < 0.0 orelse tailStrength > 1.0 then
          MlError.fail (MlError.InvalidConfig, "tailStrength must be in [0, 1]")
        else
          ()
      val k = Int.min (nSamples, nFeatures)
      val () = checkDenseBytes ("left singular factor", nSamples, k)
      val () = checkDenseBytes ("right singular factor", nFeatures, k)
      val g0 = Random.fromSeed seed
      val (aMat, g1) = Tensor.randNormal {mean = 0.0, std = 1.0} [nSamples, k] g0
      val (bMat, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [nFeatures, k] g1
      val {q = u, ...} = Lapack.qr {mode = Lapack.QrReduced} aMat
      val {q = v, ...} = Lapack.qr {mode = Lapack.QrReduced} bMat
      val eff = Real.fromInt effectiveRank
      val sVec = RealVector.tabulate (k, fn i =>
        let
          val t = Real.fromInt i / eff
          val low = (1.0 - tailStrength) * Math.exp (~ (t * t))
          val tail = tailStrength * Math.exp (~0.1 * t)
        in
          low + tail
        end)
      val sRow = Tensor.fromRealVector ([1, k], sVec)
      val uScaled = Tensor.mul (u, sRow)
    in
      Blas.matmul (uScaled, Tensor.transpose2d v)
    end
end
