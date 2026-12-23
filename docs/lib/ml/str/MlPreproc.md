# structure MlPreproc

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlPreproc**

|  |  |
| --- | --- |
| Signature | [`ML_PREPROC`](../sig/ML_PREPROC.md) |
| Status | required |
| Members | 131 |
| Tests | not listed |
| Source | [lib/ml/ml\_preproc.sml](../../../../lib/ml/ml_preproc.sml) |

## Synopsis

```sml
structure MlPreproc :> ML_PREPROC
```

Preprocessing transformers for scaling, non-linear power/quantile maps,
polynomial/spline basis expansion, categorical/ordinal/target encoding,
discretization, and univariate/k-NN/iterative MICE imputation.

## Members

What each means is on [`ML_PREPROC`](../sig/ML_PREPROC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`binarizer`](../sig/ML_PREPROC.md#type-binarizer) | *a type of its own* |
| datatype | [`impute_strategy`](../sig/ML_PREPROC.md#type-impute_strategy) | `ImputeMean` &#124; `ImputeMedian` &#124; `ImputeMostFrequent` &#124; `ImputeConstant` |
| type | [`iterative_imputer`](../sig/ML_PREPROC.md#type-iterative_imputer) | *a type of its own* |
| type | [`kbins_discretizer`](../sig/ML_PREPROC.md#type-kbins_discretizer) | *a type of its own* |
| type | [`knn_imputer`](../sig/ML_PREPROC.md#type-knn_imputer) | *a type of its own* |
| type | [`label_encoder`](../sig/ML_PREPROC.md#type-label_encoder) | *a type of its own* |
| type | [`max_abs_scaler`](../sig/ML_PREPROC.md#type-max_abs_scaler) | *a type of its own* |
| type | [`min_max_scaler`](../sig/ML_PREPROC.md#type-min_max_scaler) | *a type of its own* |
| datatype | [`norm_type`](../sig/ML_PREPROC.md#type-norm_type) | `NormL1` &#124; `NormL2` &#124; `NormMax` |
| type | [`normalizer`](../sig/ML_PREPROC.md#type-normalizer) | *a type of its own* |
| type | [`one_hot_encoder`](../sig/ML_PREPROC.md#type-one_hot_encoder) | *a type of its own* |
| type | [`ordinal_encoder`](../sig/ML_PREPROC.md#type-ordinal_encoder) | *a type of its own* |
| type | [`polynomial_features`](../sig/ML_PREPROC.md#type-polynomial_features) | *a type of its own* |
| datatype | [`power_method`](../sig/ML_PREPROC.md#type-power_method) | `YeoJohnson` &#124; `BoxCox` |
| type | [`power_transformer`](../sig/ML_PREPROC.md#type-power_transformer) | *a type of its own* |
| type | [`quantile_transformer`](../sig/ML_PREPROC.md#type-quantile_transformer) | *a type of its own* |
| type | [`robust_scaler`](../sig/ML_PREPROC.md#type-robust_scaler) | *a type of its own* |
| type | [`simple_imputer`](../sig/ML_PREPROC.md#type-simple_imputer) | *a type of its own* |
| type | [`spline_transformer`](../sig/ML_PREPROC.md#type-spline_transformer) | *a type of its own* |
| type | [`standard_scaler`](../sig/ML_PREPROC.md#type-standard_scaler) | *a type of its own* |
| type | [`target_encoder`](../sig/ML_PREPROC.md#type-target_encoder) | *a type of its own* |
| val | [`asBinarizer`](../sig/ML_PREPROC.md#val-asbinarizer) | `{threshold : real} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asIterativeImputer`](../sig/ML_PREPROC.md#val-asiterativeimputer) | `{alpha : real, initialStrategy : impute_strategy, maxIter : int, tol : real} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asKBinsDiscretizer`](../sig/ML_PREPROC.md#val-askbinsdiscretizer) | `{encode : string, nBins : int, strategy : string} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asKnnImputer`](../sig/ML_PREPROC.md#val-asknnimputer) | `{nNeighbors : int, weights : MlNeighbors.weight_mode} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asMaxAbsScaler`](../sig/ML_PREPROC.md#val-asmaxabsscaler) | `unit -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asMinMaxScaler`](../sig/ML_PREPROC.md#val-asminmaxscaler) | `{featureRange : real * real} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asNormalizer`](../sig/ML_PREPROC.md#val-asnormalizer) | `norm_type -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asOneHotEncoder`](../sig/ML_PREPROC.md#val-asonehotencoder) | `{handleUnknown : string} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asOrdinalEncoder`](../sig/ML_PREPROC.md#val-asordinalencoder) | `{handleUnknown : string, unknownValue : real option} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asPolynomialFeatures`](../sig/ML_PREPROC.md#val-aspolynomialfeatures) | `{degree : int, includeBias : bool, interactionOnly : bool} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asPowerTransformer`](../sig/ML_PREPROC.md#val-aspowertransformer) | `{method : power_method, standardize : bool} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asQuantileTransformer`](../sig/ML_PREPROC.md#val-asquantiletransformer) | `{nQuantiles : int, outputDistribution : string, seed : Word64.word} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asRobustScaler`](../sig/ML_PREPROC.md#val-asrobustscaler) | `{quantileRange : real * real, withCentering : bool, withScaling : bool} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asSimpleImputer`](../sig/ML_PREPROC.md#val-assimpleimputer) | `{strategy : impute_strategy} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asSplineTransformer`](../sig/ML_PREPROC.md#val-assplinetransformer) | `{degree : int, extrapolation : string, knots : string, nKnots : int} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asStandardScaler`](../sig/ML_PREPROC.md#val-asstandardscaler) | `{withMean : bool, withStd : bool} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asTargetEncoderClass`](../sig/ML_PREPROC.md#val-astargetencoderclass) | `{cv : int, seed : Word64.word, smooth : real option} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asTargetEncoderReg`](../sig/ML_PREPROC.md#val-astargetencoderreg) | `{cv : int, seed : Word64.word, smooth : real option} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`binarize`](../sig/ML_PREPROC.md#val-binarize) | `{threshold : real} -> MlMatrix.design -> MlMatrix.design` |
| val | [`decodeLabels`](../sig/ML_PREPROC.md#val-decodelabels) | `label_encoder -> Int64.int Tensor.t -> string vector` |
| val | [`defaultIterativeImputerConfig`](../sig/ML_PREPROC.md#val-defaultiterativeimputerconfig) | `{alpha : real, initialStrategy : impute_strategy, maxIter : int, tol : real}` |
| val | [`defaultKBinsConfig`](../sig/ML_PREPROC.md#val-defaultkbinsconfig) | `{encode : string, nBins : int, strategy : string}` |
| val | [`defaultKnnImputerConfig`](../sig/ML_PREPROC.md#val-defaultknnimputerconfig) | `{nNeighbors : int, weights : MlNeighbors.weight_mode}` |
| val | [`defaultMinMaxScalerConfig`](../sig/ML_PREPROC.md#val-defaultminmaxscalerconfig) | `{featureRange : real * real}` |
| val | [`defaultPolynomialConfig`](../sig/ML_PREPROC.md#val-defaultpolynomialconfig) | `{degree : int, includeBias : bool, interactionOnly : bool}` |
| val | [`defaultPowerConfig`](../sig/ML_PREPROC.md#val-defaultpowerconfig) | `{method : power_method, standardize : bool}` |
| val | [`defaultQuantileConfig`](../sig/ML_PREPROC.md#val-defaultquantileconfig) | `{nQuantiles : int, outputDistribution : string, seed : Word64.word}` |
| val | [`defaultRobustScalerConfig`](../sig/ML_PREPROC.md#val-defaultrobustscalerconfig) | `{quantileRange : real * real, withCentering : bool, withScaling : bool}` |
| val | [`defaultSplineConfig`](../sig/ML_PREPROC.md#val-defaultsplineconfig) | `{degree : int, extrapolation : string, knots : string, nKnots : int}` |
| val | [`defaultStandardScalerConfig`](../sig/ML_PREPROC.md#val-defaultstandardscalerconfig) | `{withMean : bool, withStd : bool}` |
| val | [`defaultTargetEncoderConfig`](../sig/ML_PREPROC.md#val-defaulttargetencoderconfig) | `{cv : int, seed : Word64.word, smooth : real option}` |
| val | [`encodeLabels`](../sig/ML_PREPROC.md#val-encodelabels) | `label_encoder -> string vector -> Int64.int Tensor.t` |
| val | [`fitBinarizer`](../sig/ML_PREPROC.md#val-fitbinarizer) | `{threshold : real} -> real Tensor.t -> binarizer` |
| val | [`fitIterativeImputer`](../sig/ML_PREPROC.md#val-fititerativeimputer) | `{alpha : real, initialStrategy : impute_strategy, maxIter : int, tol : real} -> real Tensor.t -> iterative_imputer` |
| val | [`fitKBinsDiscretizer`](../sig/ML_PREPROC.md#val-fitkbinsdiscretizer) | `{encode : string, nBins : int, strategy : string} -> real Tensor.t -> kbins_discretizer` |
| val | [`fitKnnImputer`](../sig/ML_PREPROC.md#val-fitknnimputer) | `{nNeighbors : int, weights : MlNeighbors.weight_mode} -> real Tensor.t -> knn_imputer` |
| val | [`fitLabelEncoder`](../sig/ML_PREPROC.md#val-fitlabelencoder) | `string vector -> label_encoder` |
| val | [`fitMaxAbsScaler`](../sig/ML_PREPROC.md#val-fitmaxabsscaler) | `MlMatrix.design -> max_abs_scaler` |
| val | [`fitMinMaxScaler`](../sig/ML_PREPROC.md#val-fitminmaxscaler) | `{featureRange : real * real} -> real Tensor.t -> min_max_scaler` |
| val | [`fitNormalizer`](../sig/ML_PREPROC.md#val-fitnormalizer) | `norm_type -> MlMatrix.design -> normalizer` |
| val | [`fitOneHot`](../sig/ML_PREPROC.md#val-fitonehot) | `{handleUnknown : string} -> real Tensor.t -> one_hot_encoder` |
| val | [`fitOrdinalEncoder`](../sig/ML_PREPROC.md#val-fitordinalencoder) | `{handleUnknown : string, unknownValue : real option} -> real Tensor.t -> ordinal_encoder` |
| val | [`fitPolynomialFeatures`](../sig/ML_PREPROC.md#val-fitpolynomialfeatures) | `{degree : int, includeBias : bool, interactionOnly : bool} -> real Tensor.t -> polynomial_features` |
| val | [`fitPowerTransformer`](../sig/ML_PREPROC.md#val-fitpowertransformer) | `{method : power_method, standardize : bool} -> real Tensor.t -> power_transformer` |
| val | [`fitQuantileTransformer`](../sig/ML_PREPROC.md#val-fitquantiletransformer) | `{nQuantiles : int, outputDistribution : string, seed : Word64.word} -> real Tensor.t -> quantile_transformer` |
| val | [`fitRobustScaler`](../sig/ML_PREPROC.md#val-fitrobustscaler) | `{quantileRange : real * real, withCentering : bool, withScaling : bool} -> real Tensor.t -> robust_scaler` |
| val | [`fitSimpleImputer`](../sig/ML_PREPROC.md#val-fitsimpleimputer) | `{strategy : impute_strategy} -> real Tensor.t -> simple_imputer` |
| val | [`fitSplineTransformer`](../sig/ML_PREPROC.md#val-fitsplinetransformer) | `{degree : int, extrapolation : string, knots : string, nKnots : int} -> real Tensor.t -> spline_transformer` |
| val | [`fitStandardScaler`](../sig/ML_PREPROC.md#val-fitstandardscaler) | `{withMean : bool, withStd : bool} -> real Tensor.t -> standard_scaler` |
| val | [`fitTargetEncoderClass`](../sig/ML_PREPROC.md#val-fittargetencoderclass) | `{cv : int, seed : Word64.word, smooth : real option} -> real Tensor.t * Int64.int Tensor.t -> target_encoder` |
| val | [`fitTargetEncoderReg`](../sig/ML_PREPROC.md#val-fittargetencoderreg) | `{cv : int, seed : Word64.word, smooth : real option} -> real Tensor.t * real Tensor.t -> target_encoder` |
| val | [`fitTransformTargetEncoderClass`](../sig/ML_PREPROC.md#val-fittransformtargetencoderclass) | `{cv : int, seed : Word64.word, smooth : real option} -> real Tensor.t * Int64.int Tensor.t -> target_encoder * real Tensor.t` |
| val | [`fitTransformTargetEncoderReg`](../sig/ML_PREPROC.md#val-fittransformtargetencoderreg) | `{cv : int, seed : Word64.word, smooth : real option} -> real Tensor.t * real Tensor.t -> target_encoder * real Tensor.t` |
| val | [`fromKBinsSpec`](../sig/ML_PREPROC.md#val-fromkbinsspec) | `{binEdges : real Tensor.t vector, encode : string} -> kbins_discretizer` |
| val | [`fromLabelEncoderSpec`](../sig/ML_PREPROC.md#val-fromlabelencoderspec) | `string vector -> label_encoder` |
| val | [`fromMaxAbsScalerSpec`](../sig/ML_PREPROC.md#val-frommaxabsscalerspec) | `{maxAbs : real Tensor.t, scale : real Tensor.t} -> max_abs_scaler` |
| val | [`fromMinMaxScalerSpec`](../sig/ML_PREPROC.md#val-fromminmaxscalerspec) | `{dataMax : real Tensor.t, dataMin : real Tensor.t, minOffset : real Tensor.t, scale : real Tensor.t} -> min_max_scaler` |
| val | [`fromOneHotSpec`](../sig/ML_PREPROC.md#val-fromonehotspec) | `{categories : real Tensor.t vector, handleUnknown : string} -> one_hot_encoder` |
| val | [`fromOrdinalSpec`](../sig/ML_PREPROC.md#val-fromordinalspec) | `{categories : real Tensor.t vector, handleUnknown : string, unknownValue : real option} -> ordinal_encoder` |
| val | [`fromPolynomialSpec`](../sig/ML_PREPROC.md#val-frompolynomialspec) | `{degree : int, includeBias : bool, interactionOnly : bool, nInputFeatures : int, powers : Int64.int Tensor.t} -> polynomial_features` |
| val | [`fromPowerSpec`](../sig/ML_PREPROC.md#val-frompowerspec) | `{lambdas : real Tensor.t, mean : real Tensor.t, method : power_method, scale : real Tensor.t, standardize : bool} -> power_transformer` |
| val | [`fromQuantileSpec`](../sig/ML_PREPROC.md#val-fromquantilespec) | `{outputDistribution : string, quantiles : real Tensor.t, references : real Tensor.t} -> quantile_transformer` |
| val | [`fromRobustScalerSpec`](../sig/ML_PREPROC.md#val-fromrobustscalerspec) | `{center : real Tensor.t, scale : real Tensor.t} -> robust_scaler` |
| val | [`fromSimpleImputerSpec`](../sig/ML_PREPROC.md#val-fromsimpleimputerspec) | `{statistics : real Tensor.t} -> simple_imputer` |
| val | [`fromSplineSpec`](../sig/ML_PREPROC.md#val-fromsplinespec) | `{degree : int, extrapolation : string, knots : real Tensor.t} -> spline_transformer` |
| val | [`fromStandardScalerSpec`](../sig/ML_PREPROC.md#val-fromstandardscalerspec) | `{mean : real Tensor.t, scale : real Tensor.t} -> standard_scaler` |
| val | [`fromTargetEncoderSpec`](../sig/ML_PREPROC.md#val-fromtargetencoderspec) | `{categories : real Tensor.t vector, encodings : real Tensor.t vector, nFeatures : int, nTargets : int, targetMeans : real Tensor.t} -> target_encoder` |
| val | [`inverseTransformKBinsDiscretizer`](../sig/ML_PREPROC.md#val-inversetransformkbinsdiscretizer) | `kbins_discretizer -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformMaxAbsScaler`](../sig/ML_PREPROC.md#val-inversetransformmaxabsscaler) | `max_abs_scaler -> MlMatrix.design -> MlMatrix.design` |
| val | [`inverseTransformMinMaxScaler`](../sig/ML_PREPROC.md#val-inversetransformminmaxscaler) | `min_max_scaler -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformOneHot`](../sig/ML_PREPROC.md#val-inversetransformonehot) | `one_hot_encoder -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformOrdinalEncoder`](../sig/ML_PREPROC.md#val-inversetransformordinalencoder) | `ordinal_encoder -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformPowerTransformer`](../sig/ML_PREPROC.md#val-inversetransformpowertransformer) | `power_transformer -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformQuantileTransformer`](../sig/ML_PREPROC.md#val-inversetransformquantiletransformer) | `quantile_transformer -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformRobustScaler`](../sig/ML_PREPROC.md#val-inversetransformrobustscaler) | `robust_scaler -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformStandardScaler`](../sig/ML_PREPROC.md#val-inversetransformstandardscaler) | `standard_scaler -> real Tensor.t -> real Tensor.t` |
| val | [`kbinsParams`](../sig/ML_PREPROC.md#val-kbinsparams) | `kbins_discretizer -> {binEdges : real Tensor.t vector, encode : string, nFeatures : int}` |
| val | [`labelClasses`](../sig/ML_PREPROC.md#val-labelclasses) | `label_encoder -> string vector` |
| val | [`maxAbsScalerParams`](../sig/ML_PREPROC.md#val-maxabsscalerparams) | `max_abs_scaler -> {maxAbs : real Tensor.t, nFeatures : int, scale : real Tensor.t}` |
| val | [`minMaxScalerParams`](../sig/ML_PREPROC.md#val-minmaxscalerparams) | `min_max_scaler -> {dataMax : real Tensor.t, dataMin : real Tensor.t, minOffset : real Tensor.t, scale : real Tensor.t}` |
| val | [`normalize`](../sig/ML_PREPROC.md#val-normalize) | `norm_type -> MlMatrix.design -> MlMatrix.design` |
| val | [`oneHotCategories`](../sig/ML_PREPROC.md#val-onehotcategories) | `one_hot_encoder -> real Tensor.t vector` |
| val | [`ordinalCategories`](../sig/ML_PREPROC.md#val-ordinalcategories) | `ordinal_encoder -> real Tensor.t vector` |
| val | [`polynomialParams`](../sig/ML_PREPROC.md#val-polynomialparams) | `polynomial_features -> {degree : int, includeBias : bool, interactionOnly : bool, nInputFeatures : int, powers : Int64.int Tensor.t}` |
| val | [`polynomialPowers`](../sig/ML_PREPROC.md#val-polynomialpowers) | `polynomial_features -> Int64.int Tensor.t` |
| val | [`powerParams`](../sig/ML_PREPROC.md#val-powerparams) | `power_transformer -> {lambdas : real Tensor.t, mean : real Tensor.t, method : power_method, scale : real Tensor.t, standardize : bool}` |
| val | [`quantileParams`](../sig/ML_PREPROC.md#val-quantileparams) | `quantile_transformer -> {outputDistribution : string, quantiles : real Tensor.t, references : real Tensor.t}` |
| val | [`robustScalerParams`](../sig/ML_PREPROC.md#val-robustscalerparams) | `robust_scaler -> {center : real Tensor.t, nFeatures : int, scale : real Tensor.t}` |
| val | [`simpleImputerStats`](../sig/ML_PREPROC.md#val-simpleimputerstats) | `simple_imputer -> {nFeatures : int, statistics : real Tensor.t}` |
| val | [`splineParams`](../sig/ML_PREPROC.md#val-splineparams) | `spline_transformer -> {degree : int, extrapolation : string, knots : real Tensor.t, nFeaturesOut : int}` |
| val | [`standardScalerParams`](../sig/ML_PREPROC.md#val-standardscalerparams) | `standard_scaler -> {mean : real Tensor.t, nFeatures : int, scale : real Tensor.t}` |
| val | [`targetEncoderParams`](../sig/ML_PREPROC.md#val-targetencoderparams) | `target_encoder -> {categories : real Tensor.t vector, encodings : real Tensor.t vector, nFeatures : int, nTargets : int, targetMeans : real Tensor.t}` |
| val | [`transformBinarizer`](../sig/ML_PREPROC.md#val-transformbinarizer) | `binarizer -> MlMatrix.design -> MlMatrix.design` |
| val | [`transformIterativeImputer`](../sig/ML_PREPROC.md#val-transformiterativeimputer) | `iterative_imputer -> real Tensor.t -> real Tensor.t` |
| val | [`transformKBinsDiscretizer`](../sig/ML_PREPROC.md#val-transformkbinsdiscretizer) | `kbins_discretizer -> real Tensor.t -> real Tensor.t` |
| val | [`transformKnnImputer`](../sig/ML_PREPROC.md#val-transformknnimputer) | `knn_imputer -> real Tensor.t -> real Tensor.t` |
| val | [`transformMaxAbsScaler`](../sig/ML_PREPROC.md#val-transformmaxabsscaler) | `max_abs_scaler -> MlMatrix.design -> MlMatrix.design` |
| val | [`transformMinMaxScaler`](../sig/ML_PREPROC.md#val-transformminmaxscaler) | `min_max_scaler -> real Tensor.t -> real Tensor.t` |
| val | [`transformNormalizer`](../sig/ML_PREPROC.md#val-transformnormalizer) | `normalizer -> MlMatrix.design -> MlMatrix.design` |
| val | [`transformOneHotDense`](../sig/ML_PREPROC.md#val-transformonehotdense) | `one_hot_encoder -> real Tensor.t -> real Tensor.t` |
| val | [`transformOneHotSparse`](../sig/ML_PREPROC.md#val-transformonehotsparse) | `one_hot_encoder -> real Tensor.t -> SparseLinAlg.csr_mat` |
| val | [`transformOrdinalEncoder`](../sig/ML_PREPROC.md#val-transformordinalencoder) | `ordinal_encoder -> real Tensor.t -> real Tensor.t` |
| val | [`transformPolynomialFeatures`](../sig/ML_PREPROC.md#val-transformpolynomialfeatures) | `polynomial_features -> real Tensor.t -> real Tensor.t` |
| val | [`transformPowerTransformer`](../sig/ML_PREPROC.md#val-transformpowertransformer) | `power_transformer -> real Tensor.t -> real Tensor.t` |
| val | [`transformQuantileTransformer`](../sig/ML_PREPROC.md#val-transformquantiletransformer) | `quantile_transformer -> real Tensor.t -> real Tensor.t` |
| val | [`transformRobustScaler`](../sig/ML_PREPROC.md#val-transformrobustscaler) | `robust_scaler -> real Tensor.t -> real Tensor.t` |
| val | [`transformSimpleImputer`](../sig/ML_PREPROC.md#val-transformsimpleimputer) | `simple_imputer -> real Tensor.t -> real Tensor.t` |
| val | [`transformSplineTransformer`](../sig/ML_PREPROC.md#val-transformsplinetransformer) | `spline_transformer -> real Tensor.t -> real Tensor.t` |
| val | [`transformStandardScaler`](../sig/ML_PREPROC.md#val-transformstandardscaler) | `standard_scaler -> real Tensor.t -> real Tensor.t` |
| val | [`transformTargetEncoder`](../sig/ML_PREPROC.md#val-transformtargetencoder) | `target_encoder -> real Tensor.t -> real Tensor.t` |

---

<sub>Generated by runedoc from lib/ml/ml\_preproc.sml; do not edit.</sub>
