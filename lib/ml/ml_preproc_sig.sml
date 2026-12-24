(* Preprocessing transformers for scaling, non-linear power/quantile maps,
   polynomial/spline basis expansion, categorical/ordinal/target encoding,
   discretization, and univariate/k-NN/iterative MICE imputation.

   External equivalents: scikit-learn sklearn.preprocessing and
   sklearn.impute, R `recipes`/`mice`, Julia `MLJModels`/`FeatureTransforms`.

   Area: Machine learning, NLP, and vision *)
signature ML_PREPROC =
sig
  (* ---- Configuration Datatypes & Opaque Transformer Types ---- *)

  (* Row-wise vector normalization norm for `fitNormalizer` and `normalize`. *)
  datatype norm_type =
      NormL1  (* Scale each row to unit L1 norm `sum |x_j| = 1`. *)
    | NormL2  (* Scale each row to unit Euclidean L2 norm `sqrt(sum x_j^2) = 1`. *)
    | NormMax (* Scale each row to unit L-infinity norm `max |x_j| = 1`. *)

  (* Parametric power family for `fitPowerTransformer`. *)
  datatype power_method =
      YeoJohnson (* Yeo-Johnson transform supporting positive, zero, and negative values. *)
    | BoxCox     (* Box-Cox transform requiring strictly positive inputs (`x > 0`). *)

  (* Imputation fill strategy for `fitSimpleImputer` and `fitIterativeImputer`. *)
  datatype impute_strategy =
      ImputeMean             (* Replace missing `NaN` entries with the column arithmetic mean. *)
    | ImputeMedian           (* Replace missing `NaN` entries with the column median. *)
    | ImputeMostFrequent     (* Replace missing `NaN` entries with the column mode. *)
    | ImputeConstant of real (* Replace missing `NaN` entries with a fixed finite constant. *)

  (* Fitted per-feature zero-mean and/or unit-variance scaler. *)
  type standard_scaler

  (* Fitted per-feature affine min-max range scaler. *)
  type min_max_scaler

  (* Fitted median/IQR outlier-robust scaler. *)
  type robust_scaler

  (* Fitted maximum-absolute-value scaler preserving sparse zero entries. *)
  type max_abs_scaler

  (* Fitted row-wise sample normalizer. *)
  type normalizer

  (* Fitted monotonic quantile mapping to uniform or Gaussian marginals. *)
  type quantile_transformer

  (* Fitted MLE Yeo-Johnson or Box-Cox power transformer. *)
  type power_transformer

  (* Fitted threshold indicator binarizer. *)
  type binarizer

  (* Fitted polynomial and interaction feature generator. *)
  type polynomial_features

  (* Fitted B-spline basis expansion transformer. *)
  type spline_transformer

  (* Fitted bijective string-to-integer class label encoder. *)
  type label_encoder

  (* Fitted categorical one-hot indicator encoder supporting dense and sparse CSR output. *)
  type one_hot_encoder

  (* Fitted integer-indexed categorical ordinal encoder. *)
  type ordinal_encoder

  (* Fitted cross-fitted empirical-Bayes target encoder. *)
  type target_encoder

  (* Fitted continuous feature binner (`"uniform"`, `"quantile"`, or `"kmeans"`). *)
  type kbins_discretizer

  (* Fitted univariate missing-value (`NaN`) imputer. *)
  type simple_imputer

  (* Fitted k-nearest-neighbors missing-value imputer. *)
  type knn_imputer

  (* Fitted multivariate chained-equations (MICE) Ridge imputer. *)
  type iterative_imputer

  (* ---- Scalers & Row Normalization ---- *)

  (* Default configuration for `fitStandardScaler` (`withMean = true`, `withStd = true`). *)
  val defaultStandardScalerConfig : {withMean : bool, withStd : bool}

  (* `fitStandardScaler cfg x` computes per-feature means and population standard deviations of `x`.

     Raises: `MlError.MlError` on invalid shape, empty data, or non-finite inputs. *)
  val fitStandardScaler : {withMean : bool, withStd : bool} -> Tensor.f64 -> standard_scaler

  (* `transformStandardScaler model x` centers and scales rows of `x`.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformStandardScaler : standard_scaler -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformStandardScaler model x` maps scaled features back to the original feature space.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val inverseTransformStandardScaler : standard_scaler -> Tensor.f64 -> Tensor.f64

  (* `standardScalerParams model` returns fitted `mean`, `scale`, and `nFeatures`. *)
  val standardScalerParams : standard_scaler -> {mean : Tensor.f64, scale : Tensor.f64, nFeatures : int}

  (* `fromStandardScalerSpec {mean, scale}` reconstructs a `standard_scaler` from validated vectors.

     Raises: `MlError.MlError` on shape mismatch, non-positive `scale`, or non-finite values. *)
  val fromStandardScalerSpec : {mean : Tensor.f64, scale : Tensor.f64} -> standard_scaler

  (* Default configuration for `fitMinMaxScaler` (`featureRange = (0.0, 1.0)`). *)
  val defaultMinMaxScalerConfig : {featureRange : real * real}

  (* `fitMinMaxScaler cfg x` fits affine scaling mapping each feature into `featureRange`.

     Raises: `MlError.MlError` on invalid `featureRange`, empty data, or non-finite inputs. *)
  val fitMinMaxScaler : {featureRange : real * real} -> Tensor.f64 -> min_max_scaler

  (* `transformMinMaxScaler model x` applies the fitted min-max affine scaling to `x`.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformMinMaxScaler : min_max_scaler -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformMinMaxScaler model x` inverts the fitted min-max affine scaling.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val inverseTransformMinMaxScaler : min_max_scaler -> Tensor.f64 -> Tensor.f64

  (* `minMaxScalerParams model` returns fitted `scale`, `minOffset`, `dataMin`, and `dataMax`. *)
  val minMaxScalerParams : min_max_scaler -> {scale : Tensor.f64, minOffset : Tensor.f64, dataMin : Tensor.f64, dataMax : Tensor.f64}

  (* `fromMinMaxScalerSpec {scale, minOffset, dataMin, dataMax}` reconstructs a `min_max_scaler`.

     Raises: `MlError.MlError` on shape mismatch, non-positive `scale`, or non-finite values. *)
  val fromMinMaxScalerSpec : {scale : Tensor.f64, minOffset : Tensor.f64, dataMin : Tensor.f64, dataMax : Tensor.f64} -> min_max_scaler

  (* Default configuration for `fitRobustScaler` (`withCentering = true`, `withScaling = true`, `quantileRange = (25.0, 75.0)`). *)
  val defaultRobustScalerConfig : {withCentering : bool, withScaling : bool, quantileRange : real * real}

  (* `fitRobustScaler cfg x` fits median centering and quantile-range scaling over `x`.

     Raises: `MlError.MlError` on invalid `quantileRange`, empty data, or non-finite inputs. *)
  val fitRobustScaler : {withCentering : bool, withScaling : bool, quantileRange : real * real} -> Tensor.f64 -> robust_scaler

  (* `transformRobustScaler model x` centers and scales `x` using median and IQR estimates.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformRobustScaler : robust_scaler -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformRobustScaler model x` inverts the robust scaling transformation.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val inverseTransformRobustScaler : robust_scaler -> Tensor.f64 -> Tensor.f64

  (* `robustScalerParams model` returns fitted `center`, `scale`, and `nFeatures`. *)
  val robustScalerParams : robust_scaler -> {center : Tensor.f64, scale : Tensor.f64, nFeatures : int}

  (* `fromRobustScalerSpec {center, scale}` reconstructs a `robust_scaler` from validated vectors.

     Raises: `MlError.MlError` on shape mismatch, non-positive `scale`, or non-finite values. *)
  val fromRobustScalerSpec : {center : Tensor.f64, scale : Tensor.f64} -> robust_scaler

  (* `fitMaxAbsScaler d` scales each feature by its maximum absolute value on dense or sparse `d`.

     Raises: `MlError.MlError` on empty data, invalid shape, or non-finite inputs. *)
  val fitMaxAbsScaler : MlMatrix.design -> max_abs_scaler

  (* `transformMaxAbsScaler model d` scales dense or sparse `d` into `[-1, 1]` per feature.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformMaxAbsScaler : max_abs_scaler -> MlMatrix.design -> MlMatrix.design

  (* `inverseTransformMaxAbsScaler model d` multiplies dense or sparse `d` by `scale`.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val inverseTransformMaxAbsScaler : max_abs_scaler -> MlMatrix.design -> MlMatrix.design

  (* `maxAbsScalerParams model` returns fitted `scale`, `maxAbs`, and `nFeatures`. *)
  val maxAbsScalerParams : max_abs_scaler -> {scale : Tensor.f64, maxAbs : Tensor.f64, nFeatures : int}

  (* `fromMaxAbsScalerSpec {scale, maxAbs}` reconstructs a `max_abs_scaler` from validated vectors.

     Raises: `MlError.MlError` on shape mismatch, non-positive `scale`, or non-finite values. *)
  val fromMaxAbsScalerSpec : {scale : Tensor.f64, maxAbs : Tensor.f64} -> max_abs_scaler

  (* `fitNormalizer norm d` creates a stateless row-wise normalizer validated against `d`.

     Raises: `MlError.MlError` on empty data, invalid shape, or non-finite inputs. *)
  val fitNormalizer : norm_type -> MlMatrix.design -> normalizer

  (* `transformNormalizer model d` normalizes each row of dense or sparse `d` to unit norm.

     Raises: `MlError.MlError` on empty data, invalid shape, or non-finite inputs. *)
  val transformNormalizer : normalizer -> MlMatrix.design -> MlMatrix.design

  (* `normalize norm d` normalizes each row of dense or sparse `d` to unit `norm`.

     Raises: `MlError.MlError` on empty data, invalid shape, or non-finite inputs. *)
  val normalize : norm_type -> MlMatrix.design -> MlMatrix.design

  (* ---- Non-Linear Transformations & Basis Expansions ---- *)

  (* Default configuration for `fitQuantileTransformer` (`nQuantiles = 1000`, `"uniform"`). *)
  val defaultQuantileConfig : {nQuantiles : int, outputDistribution : string, seed : Word64.word}

  (* `fitQuantileTransformer cfg x` estimates empirical quantile landmarks for monotonic marginal mapping.

     Raises: `MlError.MlError` on invalid `nQuantiles` or `outputDistribution`, empty data, or non-finite inputs. *)
  val fitQuantileTransformer : {nQuantiles : int, outputDistribution : string, seed : Word64.word} -> Tensor.f64 -> quantile_transformer

  (* `transformQuantileTransformer model x` maps features onto uniform `[0, 1]` or standard normal marginals.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformQuantileTransformer : quantile_transformer -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformQuantileTransformer model x` maps transformed marginals back to original quantiles.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val inverseTransformQuantileTransformer : quantile_transformer -> Tensor.f64 -> Tensor.f64

  (* `quantileParams model` returns fitted `[nLandmarks, nFeatures]` `quantiles`, `references`, and `outputDistribution`. *)
  val quantileParams : quantile_transformer -> {quantiles : Tensor.f64, references : Tensor.f64, outputDistribution : string}

  (* `fromQuantileSpec {quantiles, references, outputDistribution}` reconstructs a `quantile_transformer`.

     Raises: `MlError.MlError` on shape mismatch, non-monotonic landmarks, or unsupported distribution. *)
  val fromQuantileSpec : {quantiles : Tensor.f64, references : Tensor.f64, outputDistribution : string} -> quantile_transformer

  (* Default configuration for `fitPowerTransformer` (`YeoJohnson`, `standardize = true`). *)
  val defaultPowerConfig : {method : power_method, standardize : bool}

  (* `fitPowerTransformer cfg x` fits per-feature Box-Cox or Yeo-Johnson MLE parameters via `Optimize.brent`.

     Raises: `MlError.MlError` on non-positive inputs for `BoxCox`, empty data, or non-finite inputs. *)
  val fitPowerTransformer : {method : power_method, standardize : bool} -> Tensor.f64 -> power_transformer

  (* `transformPowerTransformer model x` applies the fitted power transform and optional standardization.

     Raises: `MlError.MlError` on feature mismatch, non-positive inputs for `BoxCox`, or non-finite inputs. *)
  val transformPowerTransformer : power_transformer -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformPowerTransformer model x` inverts standardization and the power transformation.

     Raises: `MlError.MlError` on feature mismatch, out-of-domain values, or non-finite inputs. *)
  val inverseTransformPowerTransformer : power_transformer -> Tensor.f64 -> Tensor.f64

  (* `powerParams model` returns fitted `lambdas`, `mean`, `scale`, `method`, and `standardize`. *)
  val powerParams : power_transformer -> {lambdas : Tensor.f64, mean : Tensor.f64, scale : Tensor.f64, method : power_method, standardize : bool}

  (* `fromPowerSpec {lambdas, mean, scale, method, standardize}` reconstructs a `power_transformer`.

     Raises: `MlError.MlError` on shape mismatch, non-positive `scale`, or non-finite values. *)
  val fromPowerSpec : {lambdas : Tensor.f64, mean : Tensor.f64, scale : Tensor.f64, method : power_method, standardize : bool} -> power_transformer

  (* `fitBinarizer {threshold} x` validates `threshold` and `x` to build a feature binarizer.

     Raises: `MlError.MlError` on non-finite `threshold`, empty data, or non-finite inputs. *)
  val fitBinarizer : {threshold : real} -> Tensor.f64 -> binarizer

  (* `transformBinarizer model d` thresholds dense or sparse `d` to `0.0` (`<= threshold`) or `1.0`.

     Raises: `MlError.MlError` on negative threshold with sparse input or non-finite inputs. *)
  val transformBinarizer : binarizer -> MlMatrix.design -> MlMatrix.design

  (* `binarize {threshold} d` thresholds dense or sparse `d` directly into `0.0` and `1.0`.

     Raises: `MlError.MlError` on non-finite `threshold`, negative threshold on sparse `d`, or non-finite inputs. *)
  val binarize : {threshold : real} -> MlMatrix.design -> MlMatrix.design

  (* Default configuration for `fitPolynomialFeatures` (`degree = 2`, `interactionOnly = false`, `includeBias = true`). *)
  val defaultPolynomialConfig : {degree : int, interactionOnly : bool, includeBias : bool}

  (* `fitPolynomialFeatures cfg x` generates monomial exponent combinations up to `degree`.

     Raises: `MlError.MlError` (`LimitExceeded`) when binomial feature count exceeds `maxFeatures`, or on invalid config. *)
  val fitPolynomialFeatures : {degree : int, interactionOnly : bool, includeBias : bool} -> Tensor.f64 -> polynomial_features

  (* `transformPolynomialFeatures model x` evaluates polynomial feature products for rows of `x`.

     Raises: `MlError.MlError` on feature mismatch, `LimitExceeded`, or non-finite inputs. *)
  val transformPolynomialFeatures : polynomial_features -> Tensor.f64 -> Tensor.f64

  (* `polynomialPowers model` returns the `[nOutputFeatures, nInputFeatures]` integer exponent matrix. *)
  val polynomialPowers : polynomial_features -> Tensor.i64

  (* `polynomialParams model` returns fitted `powers`, `nInputFeatures`, `degree`, `interactionOnly`, and `includeBias`. *)
  val polynomialParams : polynomial_features -> {powers : Tensor.i64, nInputFeatures : int, degree : int, interactionOnly : bool, includeBias : bool}

  (* `fromPolynomialSpec spec` reconstructs a `polynomial_features` transformer after validation.

     Raises: `MlError.MlError` on invalid shapes, negative exponents, or exceeded limits. *)
  val fromPolynomialSpec : {powers : Tensor.i64, nInputFeatures : int, degree : int, interactionOnly : bool, includeBias : bool} -> polynomial_features

  (* Default configuration for `fitSplineTransformer` (`nKnots = 5`, `degree = 3`, `"uniform"`, `"constant"`). *)
  val defaultSplineConfig : {nKnots : int, degree : int, knots : string, extrapolation : string}

  (* `fitSplineTransformer cfg x` computes per-feature B-spline knots from `x`.

     Raises: `MlError.MlError` on invalid configuration, `LimitExceeded`, or non-finite inputs. *)
  val fitSplineTransformer : {nKnots : int, degree : int, knots : string, extrapolation : string} -> Tensor.f64 -> spline_transformer

  (* `transformSplineTransformer model x` evaluates Cox-de Boor B-spline basis functions on `x`.

     Raises: `MlError.MlError` on feature mismatch, out-of-range inputs when `extrapolation = "error"`, or non-finite inputs. *)
  val transformSplineTransformer : spline_transformer -> Tensor.f64 -> Tensor.f64

  (* `splineParams model` returns `[nFeatures, nKnots]` `knots`, `degree`, `extrapolation`, and `nFeaturesOut`. *)
  val splineParams : spline_transformer -> {knots : Tensor.f64, degree : int, extrapolation : string, nFeaturesOut : int}

  (* `fromSplineSpec {knots, degree, extrapolation}` reconstructs a `spline_transformer` from validated knots.

     Raises: `MlError.MlError` on non-monotonic knots, invalid `degree` or `extrapolation`, or non-finite values. *)
  val fromSplineSpec : {knots : Tensor.f64, degree : int, extrapolation : string} -> spline_transformer

  (* ---- Encoders & Discretizers ---- *)

  (* `fitLabelEncoder labels` sorts unique strings in `labels` into a canonical `0..K-1` mapping.

     Raises: `MlError.MlError` on empty `labels` or exceeded `maxClasses`. *)
  val fitLabelEncoder : string vector -> label_encoder

  (* `encodeLabels enc labels` maps string labels to `0..K-1` `Tensor.i64` class indices.

     Raises: `MlError.MlError` (`InvalidLabel`) if any label is unseen. *)
  val encodeLabels : label_encoder -> string vector -> Tensor.i64

  (* `decodeLabels enc y` maps `0..K-1` `Tensor.i64` indices back to string labels.

     Raises: `MlError.MlError` (`InvalidLabel` or `ShapeMismatch`) on invalid rank or out-of-range index. *)
  val decodeLabels : label_encoder -> Tensor.i64 -> string vector

  (* `labelClasses enc` returns the sorted vector of known class names. *)
  val labelClasses : label_encoder -> string vector

  (* `fromLabelEncoderSpec classes` reconstructs a `label_encoder` from sorted unique class names.

     Raises: `MlError.MlError` on empty, unsorted, or duplicate `classes`. *)
  val fromLabelEncoderSpec : string vector -> label_encoder

  (* `fitOneHot {handleUnknown} x` extracts sorted unique category values per column of `x`.

     Raises: `MlError.MlError` on invalid `handleUnknown` (`"error"` or `"ignore"`), empty data, or non-finite inputs. *)
  val fitOneHot : {handleUnknown : string} -> Tensor.f64 -> one_hot_encoder

  (* `transformOneHotDense enc x` encodes rows of `x` into a dense binary indicator matrix.

     Raises: `MlError.MlError` on feature mismatch, unseen categories with `"error"`, or non-finite inputs. *)
  val transformOneHotDense : one_hot_encoder -> Tensor.f64 -> Tensor.f64

  (* `transformOneHotSparse enc x` encodes rows of `x` into a sparse CSR binary indicator matrix.

     Raises: `MlError.MlError` on feature mismatch, unseen categories with `"error"`, or non-finite inputs. *)
  val transformOneHotSparse : one_hot_encoder -> Tensor.f64 -> SparseLinAlg.csr_mat

  (* `inverseTransformOneHot enc x` decodes one-hot indicator rows back into original category values.

     Raises: `MlError.MlError` on column mismatch, non-finite inputs, or ambiguous rows. *)
  val inverseTransformOneHot : one_hot_encoder -> Tensor.f64 -> Tensor.f64

  (* `oneHotCategories enc` returns the per-feature sorted category vectors. *)
  val oneHotCategories : one_hot_encoder -> Tensor.f64 vector

  (* `fromOneHotSpec {categories, handleUnknown}` reconstructs a `one_hot_encoder`.

     Raises: `MlError.MlError` on invalid `handleUnknown`, empty or unsorted categories, or exceeded limits. *)
  val fromOneHotSpec : {categories : Tensor.f64 vector, handleUnknown : string} -> one_hot_encoder

  (* `fitOrdinalEncoder {handleUnknown, unknownValue} x` fits sorted `0..K_j-1` category indices per column.

     Raises: `MlError.MlError` on invalid config (`"error"` or `"use_encoded_value"`), empty data, or non-finite inputs. *)
  val fitOrdinalEncoder : {handleUnknown : string, unknownValue : real option} -> Tensor.f64 -> ordinal_encoder

  (* `transformOrdinalEncoder enc x` maps categorical values in `x` to integer-valued `f64` codes.

     Raises: `MlError.MlError` on feature mismatch, unseen categories with `"error"`, or non-finite inputs. *)
  val transformOrdinalEncoder : ordinal_encoder -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformOrdinalEncoder enc x` maps integer-valued ordinal codes back to category values.

     Raises: `MlError.MlError` on feature mismatch, out-of-range codes, or non-finite inputs. *)
  val inverseTransformOrdinalEncoder : ordinal_encoder -> Tensor.f64 -> Tensor.f64

  (* `ordinalCategories enc` returns the per-feature sorted category vectors. *)
  val ordinalCategories : ordinal_encoder -> Tensor.f64 vector

  (* `fromOrdinalSpec {categories, handleUnknown, unknownValue}` reconstructs an `ordinal_encoder`.

     Raises: `MlError.MlError` on invalid config, empty or unsorted categories, or non-finite values. *)
  val fromOrdinalSpec : {categories : Tensor.f64 vector, handleUnknown : string, unknownValue : real option} -> ordinal_encoder

  (* Default configuration for target encoding (`cv = 5`, `smooth = NONE`, `seed = 0w42`). *)
  val defaultTargetEncoderConfig : {cv : int, smooth : real option, seed : Word64.word}

  (* `fitTargetEncoderClass cfg (x, y)` fits full-data empirical-Bayes target encodings for classification.

     Raises: `MlError.MlError` on invalid config, fewer than 2 classes, shape mismatch, or non-finite inputs. *)
  val fitTargetEncoderClass : {cv : int, smooth : real option, seed : Word64.word} -> Tensor.f64 * Tensor.i64 -> target_encoder

  (* `fitTransformTargetEncoderClass cfg (x, y)` returns full-fit `target_encoder` and cross-fitted training features.

     Raises: `MlError.MlError` on invalid config, fewer than 2 classes, shape mismatch, or non-finite inputs. *)
  val fitTransformTargetEncoderClass : {cv : int, smooth : real option, seed : Word64.word} -> Tensor.f64 * Tensor.i64 -> target_encoder * Tensor.f64

  (* `fitTargetEncoderReg cfg (x, y)` fits full-data empirical-Bayes target encodings for regression.

     Raises: `MlError.MlError` on invalid config, shape mismatch, or non-finite inputs. *)
  val fitTargetEncoderReg : {cv : int, smooth : real option, seed : Word64.word} -> Tensor.f64 * Tensor.f64 -> target_encoder

  (* `fitTransformTargetEncoderReg cfg (x, y)` returns full-fit `target_encoder` and cross-fitted training features.

     Raises: `MlError.MlError` on invalid config, shape mismatch, or non-finite inputs. *)
  val fitTransformTargetEncoderReg : {cv : int, smooth : real option, seed : Word64.word} -> Tensor.f64 * Tensor.f64 -> target_encoder * Tensor.f64

  (* `transformTargetEncoder enc x` maps categorical values in `x` using fitted empirical-Bayes encodings.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformTargetEncoder : target_encoder -> Tensor.f64 -> Tensor.f64

  (* `targetEncoderParams enc` returns fitted `categories`, `encodings`, `targetMeans`, `nFeatures`, and `nTargets`. *)
  val targetEncoderParams : target_encoder -> {categories : Tensor.f64 vector, encodings : Tensor.f64 vector, targetMeans : Tensor.f64, nFeatures : int, nTargets : int}

  (* `fromTargetEncoderSpec spec` reconstructs a `target_encoder` from validated encoding tables.

     Raises: `MlError.MlError` on inconsistent shapes, unsorted categories, or non-finite values. *)
  val fromTargetEncoderSpec : {categories : Tensor.f64 vector, encodings : Tensor.f64 vector, targetMeans : Tensor.f64, nFeatures : int, nTargets : int} -> target_encoder

  (* Default configuration for `fitKBinsDiscretizer` (`nBins = 5`, `strategy = "quantile"`, `encode = "onehot-dense"`). *)
  val defaultKBinsConfig : {nBins : int, strategy : string, encode : string}

  (* `fitKBinsDiscretizer cfg x` computes per-feature bin edges via `"uniform"`, `"quantile"`, or `"kmeans"`.

     Raises: `MlError.MlError` on invalid configuration, empty data, or non-finite inputs. *)
  val fitKBinsDiscretizer : {nBins : int, strategy : string, encode : string} -> Tensor.f64 -> kbins_discretizer

  (* `transformKBinsDiscretizer model x` bins `x` into ordinal indices or one-hot dense indicators.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformKBinsDiscretizer : kbins_discretizer -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformKBinsDiscretizer model x` maps binned representations back to bin-center values.

     Raises: `MlError.MlError` on feature mismatch, invalid bin indices, or non-finite inputs. *)
  val inverseTransformKBinsDiscretizer : kbins_discretizer -> Tensor.f64 -> Tensor.f64

  (* `kbinsParams model` returns per-feature `binEdges`, `encode` mode, and `nFeatures`. *)
  val kbinsParams : kbins_discretizer -> {binEdges : Tensor.f64 vector, encode : string, nFeatures : int}

  (* `fromKBinsSpec {binEdges, encode}` reconstructs a `kbins_discretizer` from validated bin edges.

     Raises: `MlError.MlError` on invalid `encode`, non-increasing edges, or non-finite values. *)
  val fromKBinsSpec : {binEdges : Tensor.f64 vector, encode : string} -> kbins_discretizer

  (* ---- Missing-Value Imputers ---- *)

  (* `fitSimpleImputer {strategy} x` computes per-column fill statistics ignoring `NaN` entries.

     Raises: `MlError.MlError` on all-`NaN` columns (unless `ImputeConstant`), `Inf`, or invalid shapes. *)
  val fitSimpleImputer : {strategy : impute_strategy} -> Tensor.f64 -> simple_imputer

  (* `transformSimpleImputer model x` replaces `NaN` entries in `x` with fitted column statistics.

     Raises: `MlError.MlError` on feature mismatch, `Inf`, or invalid shapes. *)
  val transformSimpleImputer : simple_imputer -> Tensor.f64 -> Tensor.f64

  (* `simpleImputerStats model` returns per-feature fill `statistics` and `nFeatures`. *)
  val simpleImputerStats : simple_imputer -> {statistics : Tensor.f64, nFeatures : int}

  (* `fromSimpleImputerSpec {statistics}` reconstructs a `simple_imputer` from validated fill values.

     Raises: `MlError.MlError` on empty `statistics`, invalid shape, or non-finite values. *)
  val fromSimpleImputerSpec : {statistics : Tensor.f64} -> simple_imputer

  (* Default configuration for `fitKnnImputer` (`nNeighbors = 5`, `UniformWeights`). *)
  val defaultKnnImputerConfig : {nNeighbors : int, weights : MlNeighbors.weight_mode}

  (* `fitKnnImputer cfg x` stores training observations (allowing `NaN`) for nan-Euclidean k-NN imputation.

     Raises: `MlError.MlError` on invalid `nNeighbors`, all-`NaN` columns, `Inf`, or empty data. *)
  val fitKnnImputer : {nNeighbors : int, weights : MlNeighbors.weight_mode} -> Tensor.f64 -> knn_imputer

  (* `transformKnnImputer model x` imputes `NaN` entries in `x` from `nNeighbors` valid training neighbors.

     Raises: `MlError.MlError` on feature mismatch, `Inf`, or invalid shapes. *)
  val transformKnnImputer : knn_imputer -> Tensor.f64 -> Tensor.f64

  (* Default configuration for `fitIterativeImputer` (`maxIter = 10`, `tol = 1e~3`, `ImputeMean`, `alpha = 1e~3`). *)
  val defaultIterativeImputerConfig : {maxIter : int, tol : real, initialStrategy : impute_strategy, alpha : real}

  (* `fitIterativeImputer cfg x` fits chained Ridge regression rounds (MICE) over missing columns of `x`.

     Raises: `MlError.MlError` on invalid config, all-`NaN` columns, `Inf`, or empty data. *)
  val fitIterativeImputer : {maxIter : int, tol : real, initialStrategy : impute_strategy, alpha : real} -> Tensor.f64 -> iterative_imputer

  (* `transformIterativeImputer model x` applies the fitted chained Ridge sequence to impute `NaN` in `x`.

     Raises: `MlError.MlError` on feature mismatch, `Inf`, or invalid shapes. *)
  val transformIterativeImputer : iterative_imputer -> Tensor.f64 -> Tensor.f64

  (* ---- MlPipe Adapters ---- *)

  (* `asStandardScaler cfg` wraps `StandardScaler` as an `MlPipe.transformer_spec`. *)
  val asStandardScaler : {withMean : bool, withStd : bool} -> MlPipe.transformer_spec

  (* `asMinMaxScaler cfg` wraps `MinMaxScaler` as an `MlPipe.transformer_spec`. *)
  val asMinMaxScaler : {featureRange : real * real} -> MlPipe.transformer_spec

  (* `asRobustScaler cfg` wraps `RobustScaler` as an `MlPipe.transformer_spec`. *)
  val asRobustScaler : {withCentering : bool, withScaling : bool, quantileRange : real * real} -> MlPipe.transformer_spec

  (* `asMaxAbsScaler ()` wraps dense `MaxAbsScaler` as an `MlPipe.transformer_spec`. *)
  val asMaxAbsScaler : unit -> MlPipe.transformer_spec

  (* `asNormalizer norm` wraps dense `Normalizer` as an `MlPipe.transformer_spec`. *)
  val asNormalizer : norm_type -> MlPipe.transformer_spec

  (* `asQuantileTransformer cfg` wraps `QuantileTransformer` as an `MlPipe.transformer_spec`. *)
  val asQuantileTransformer : {nQuantiles : int, outputDistribution : string, seed : Word64.word} -> MlPipe.transformer_spec

  (* `asPowerTransformer cfg` wraps `PowerTransformer` as an `MlPipe.transformer_spec`. *)
  val asPowerTransformer : {method : power_method, standardize : bool} -> MlPipe.transformer_spec

  (* `asBinarizer cfg` wraps dense `Binarizer` as an `MlPipe.transformer_spec`. *)
  val asBinarizer : {threshold : real} -> MlPipe.transformer_spec

  (* `asPolynomialFeatures cfg` wraps `PolynomialFeatures` as an `MlPipe.transformer_spec`. *)
  val asPolynomialFeatures : {degree : int, interactionOnly : bool, includeBias : bool} -> MlPipe.transformer_spec

  (* `asSplineTransformer cfg` wraps `SplineTransformer` as an `MlPipe.transformer_spec`. *)
  val asSplineTransformer : {nKnots : int, degree : int, knots : string, extrapolation : string} -> MlPipe.transformer_spec

  (* `asOneHotEncoder cfg` wraps dense `OneHotEncoder` as an `MlPipe.transformer_spec`. *)
  val asOneHotEncoder : {handleUnknown : string} -> MlPipe.transformer_spec

  (* `asOrdinalEncoder cfg` wraps `OrdinalEncoder` as an `MlPipe.transformer_spec`. *)
  val asOrdinalEncoder : {handleUnknown : string, unknownValue : real option} -> MlPipe.transformer_spec

  (* `asTargetEncoderClass cfg` wraps classification `TargetEncoder` (using cross-fitted `fitTransform`) as an `MlPipe.transformer_spec`. *)
  val asTargetEncoderClass : {cv : int, smooth : real option, seed : Word64.word} -> MlPipe.transformer_spec

  (* `asTargetEncoderReg cfg` wraps regression `TargetEncoder` as an `MlPipe.transformer_spec`. *)
  val asTargetEncoderReg : {cv : int, smooth : real option, seed : Word64.word} -> MlPipe.transformer_spec

  (* `asKBinsDiscretizer cfg` wraps `KBinsDiscretizer` as an `MlPipe.transformer_spec`. *)
  val asKBinsDiscretizer : {nBins : int, strategy : string, encode : string} -> MlPipe.transformer_spec

  (* `asSimpleImputer cfg` wraps `SimpleImputer` as an `MlPipe.transformer_spec`. *)
  val asSimpleImputer : {strategy : impute_strategy} -> MlPipe.transformer_spec

  (* `asKnnImputer cfg` wraps `KnnImputer` as an `MlPipe.transformer_spec`. *)
  val asKnnImputer : {nNeighbors : int, weights : MlNeighbors.weight_mode} -> MlPipe.transformer_spec

  (* `asIterativeImputer cfg` wraps `IterativeImputer` as an `MlPipe.transformer_spec`. *)
  val asIterativeImputer : {maxIter : int, tol : real, initialStrategy : impute_strategy, alpha : real} -> MlPipe.transformer_spec
end
