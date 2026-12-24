(* Embedded public-domain benchmark datasets (`loadIris`, `loadWine`) and
   deterministic synthetic generators for classification, regression, manifold
   learning, and low-rank decomposition.

   Area: Machine learning, NLP, and vision *)
signature ML_DATASET =
sig
  (* Loaded classification dataset with features, class labels, and metadata names. *)
  type class_dataset = {
    x : Tensor.f64,
    y : Tensor.i64,
    featureNames : string vector,
    targetNames : string vector
  }

  (* Loaded regression dataset with features, targets, and feature names. *)
  type reg_dataset = {
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector
  }

  (* `loadIris ()` returns the 150x4 3-class UCI Iris benchmark dataset. *)
  val loadIris : unit -> class_dataset

  (* `loadWine ()` returns the 178x13 3-class UCI Wine benchmark dataset. *)
  val loadWine : unit -> class_dataset

  (* `makeBlobs {nSamples, nFeatures, centers, clusterStd, seed}` generates isotropic Gaussian blobs and true centroids.

     Raises: `MlError.MlError` on invalid sample/feature/center counts, negative std, or limit exceeded. *)
  val makeBlobs : {nSamples : int, nFeatures : int, centers : int, clusterStd : real, seed : Word64.word}
                  -> {x : Tensor.f64, y : Tensor.i64, centers : Tensor.f64}

  (* `makeMoons {nSamples, noise, shuffle, seed}` generates two interleaving half-circle moons for binary classification.

     Raises: `MlError.MlError` on non-positive sample count, negative/non-finite noise, or limit exceeded. *)
  val makeMoons : {nSamples : int, noise : real, shuffle : bool, seed : Word64.word}
                  -> {x : Tensor.f64, y : Tensor.i64}

  (* `makeCircles {nSamples, noise, factor, shuffle, seed}` generates concentric inner and outer circles for binary classification.

     Raises: `MlError.MlError` on invalid sample count, noise, or `factor` outside `[0, 1)`. *)
  val makeCircles : {nSamples : int, noise : real, factor : real, shuffle : bool, seed : Word64.word}
                    -> {x : Tensor.f64, y : Tensor.i64}

  (* `makeClassification spec` generates a multi-class classification dataset with informative, redundant, and noise features.

     Raises: `MlError.MlError` on invalid feature/class/noise/flip counts or limit exceeded. *)
  val makeClassification : {
    nSamples : int, nFeatures : int, nInformative : int, nRedundant : int,
    nClasses : int, classSep : real, flipY : real, seed : Word64.word
  } -> {x : Tensor.f64, y : Tensor.i64}

  (* `makeRegression spec` generates a linear regression dataset and its ground-truth coefficient matrix or vector.

     Raises: `MlError.MlError` on invalid dimensions, negative noise, or limit exceeded. *)
  val makeRegression : {
    nSamples : int, nFeatures : int, nInformative : int, nTargets : int,
    bias : real, noise : real, seed : Word64.word
  } -> {x : Tensor.f64, y : Tensor.f64, coef : Tensor.f64}

  (* `makeFriedman1 {nSamples, nFeatures, noise, seed}` generates the Friedman #1 nonlinear regression benchmark (`nFeatures >= 5`).

     Raises: `MlError.MlError` on invalid sample count, `nFeatures < 5`, negative noise, or limit exceeded. *)
  val makeFriedman1 : {nSamples : int, nFeatures : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}

  (* `makeFriedman2 {nSamples, noise, seed}` generates the 4-feature Friedman #2 nonlinear regression benchmark.

     Raises: `MlError.MlError` on non-positive sample count, negative noise, or limit exceeded. *)
  val makeFriedman2 : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}

  (* `makeFriedman3 {nSamples, noise, seed}` generates the 4-feature Friedman #3 arctangent regression benchmark.

     Raises: `MlError.MlError` on non-positive sample count, negative noise, or limit exceeded. *)
  val makeFriedman3 : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}

  (* `makeSwissRoll {nSamples, noise, seed}` generates a 3-D Swiss roll manifold dataset and latent position `t`.

     Raises: `MlError.MlError` on non-positive sample count, negative noise, or limit exceeded. *)
  val makeSwissRoll : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, t : Tensor.f64}

  (* `makeSCurve {nSamples, noise, seed}` generates a 3-D S-curve manifold dataset and latent position `t`.

     Raises: `MlError.MlError` on non-positive sample count, negative noise, or limit exceeded. *)
  val makeSCurve : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, t : Tensor.f64}

  (* `makeSparseUncorrelated {nSamples, nFeatures, seed}` generates sparse uncorrelated regression data (`nFeatures >= 4`).

     Raises: `MlError.MlError` on invalid sample count, `nFeatures < 4`, or limit exceeded. *)
  val makeSparseUncorrelated : {nSamples : int, nFeatures : int, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}

  (* `makeLowRankMatrix {nSamples, nFeatures, effectiveRank, tailStrength, seed}` generates a matrix with decaying singular value spectrum.

     Raises: `MlError.MlError` on invalid dimensions, rank, tail strength outside `[0, 1]`, or limit exceeded. *)
  val makeLowRankMatrix : {nSamples : int, nFeatures : int, effectiveRank : int, tailStrength : real, seed : Word64.word} -> Tensor.f64
end
