# signature ML_PREPROC

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_PREPROC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 131 of 131 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_preproc\_sig.sml](../../../../lib/ml/ml_preproc_sig.sml) |

## Synopsis

```sml
signature ML_PREPROC
structure MlPreproc :> ML_PREPROC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlPreproc`](../str/MlPreproc.md) | Preprocessing transformers for scaling, non-linear power/quantile maps, polynomial/spline basis expansion, categorical/ordinal/target encoding, discretization, and univariate/k-NN/iterative MICE imputation. | [lib/ml/ml\_preproc.sml](../../../../lib/ml/ml_preproc.sml) |

Preprocessing transformers for scaling, non-linear power/quantile maps,
polynomial/spline basis expansion, categorical/ordinal/target encoding,
discretization, and univariate/k-NN/iterative MICE imputation.

External equivalents: scikit-learn sklearn.preprocessing and
sklearn.impute, R `recipes`/`mice`, Julia `MLJModels`/`FeatureTransforms`.

## Contents

[Configuration Datatypes &amp; Opaque Transformer Types](#configuration-datatypes--opaque-transformer-types) &middot;
[Scalers &amp; Row Normalization](#scalers--row-normalization) &middot;
[Non-Linear Transformations &amp; Basis Expansions](#non-linear-transformations--basis-expansions) &middot;
[Encoders &amp; Discretizers](#encoders--discretizers) &middot;
[Missing-Value Imputers](#missing-value-imputers) &middot;
[MlPipe Adapters](#mlpipe-adapters)

## Interface

<pre>
signature ML_PREPROC =
sig
  datatype <a href="#type-norm_type">norm_type</a> =
      <a href="#con-norml1">NormL1</a>
    | <a href="#con-norml2">NormL2</a>
    | <a href="#con-normmax">NormMax</a>
  datatype <a href="#type-power_method">power_method</a> =
      <a href="#con-yeojohnson">YeoJohnson</a>
    | <a href="#con-boxcox">BoxCox</a>
  datatype <a href="#type-impute_strategy">impute_strategy</a> =
      <a href="#con-imputemean">ImputeMean</a>
    | <a href="#con-imputemedian">ImputeMedian</a>
    | <a href="#con-imputemostfrequent">ImputeMostFrequent</a>
    | <a href="#con-imputeconstant">ImputeConstant</a> of real
  type <a href="#type-standard_scaler">standard_scaler</a>
  type <a href="#type-min_max_scaler">min_max_scaler</a>
  type <a href="#type-robust_scaler">robust_scaler</a>
  type <a href="#type-max_abs_scaler">max_abs_scaler</a>
  type <a href="#type-normalizer">normalizer</a>
  type <a href="#type-quantile_transformer">quantile_transformer</a>
  type <a href="#type-power_transformer">power_transformer</a>
  type <a href="#type-binarizer">binarizer</a>
  type <a href="#type-polynomial_features">polynomial_features</a>
  type <a href="#type-spline_transformer">spline_transformer</a>
  type <a href="#type-label_encoder">label_encoder</a>
  type <a href="#type-one_hot_encoder">one_hot_encoder</a>
  type <a href="#type-ordinal_encoder">ordinal_encoder</a>
  type <a href="#type-target_encoder">target_encoder</a>
  type <a href="#type-kbins_discretizer">kbins_discretizer</a>
  type <a href="#type-simple_imputer">simple_imputer</a>
  type <a href="#type-knn_imputer">knn_imputer</a>
  type <a href="#type-iterative_imputer">iterative_imputer</a>
  val <a href="#val-defaultstandardscalerconfig">defaultStandardScalerConfig</a> : {<a href="#fld-defaultstandardscalerconfig.withmean">withMean</a> : bool, <a href="#fld-defaultstandardscalerconfig.withstd">withStd</a> : bool}
  val <a href="#val-fitstandardscaler">fitStandardScaler</a> : {<a href="#fld-fitstandardscaler.withmean">withMean</a> : bool, <a href="#fld-fitstandardscaler.withstd">withStd</a> : bool} -&gt; Tensor.f64 -&gt; standard_scaler
  val <a href="#val-transformstandardscaler">transformStandardScaler</a> : standard_scaler -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformstandardscaler">inverseTransformStandardScaler</a> : standard_scaler -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-standardscalerparams">standardScalerParams</a> : standard_scaler -&gt; {<a href="#fld-standardscalerparams.mean">mean</a> : Tensor.f64, <a href="#fld-standardscalerparams.scale">scale</a> : Tensor.f64, <a href="#fld-standardscalerparams.nfeatures">nFeatures</a> : int}
  val <a href="#val-fromstandardscalerspec">fromStandardScalerSpec</a> : {<a href="#fld-fromstandardscalerspec.mean">mean</a> : Tensor.f64, <a href="#fld-fromstandardscalerspec.scale">scale</a> : Tensor.f64} -&gt; standard_scaler
  val <a href="#val-defaultminmaxscalerconfig">defaultMinMaxScalerConfig</a> : {<a href="#fld-defaultminmaxscalerconfig.featurerange">featureRange</a> : real * real}
  val <a href="#val-fitminmaxscaler">fitMinMaxScaler</a> : {<a href="#fld-fitminmaxscaler.featurerange">featureRange</a> : real * real} -&gt; Tensor.f64 -&gt; min_max_scaler
  val <a href="#val-transformminmaxscaler">transformMinMaxScaler</a> : min_max_scaler -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformminmaxscaler">inverseTransformMinMaxScaler</a> : min_max_scaler -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-minmaxscalerparams">minMaxScalerParams</a> : min_max_scaler -&gt; {<a href="#fld-minmaxscalerparams.scale">scale</a> : Tensor.f64, <a href="#fld-minmaxscalerparams.minoffset">minOffset</a> : Tensor.f64, <a href="#fld-minmaxscalerparams.datamin">dataMin</a> : Tensor.f64, <a href="#fld-minmaxscalerparams.datamax">dataMax</a> : Tensor.f64}
  val <a href="#val-fromminmaxscalerspec">fromMinMaxScalerSpec</a> : {<a href="#fld-fromminmaxscalerspec.scale">scale</a> : Tensor.f64, <a href="#fld-fromminmaxscalerspec.minoffset">minOffset</a> : Tensor.f64, <a href="#fld-fromminmaxscalerspec.datamin">dataMin</a> : Tensor.f64, <a href="#fld-fromminmaxscalerspec.datamax">dataMax</a> : Tensor.f64} -&gt; min_max_scaler
  val <a href="#val-defaultrobustscalerconfig">defaultRobustScalerConfig</a> : {<a href="#fld-defaultrobustscalerconfig.withcentering">withCentering</a> : bool, <a href="#fld-defaultrobustscalerconfig.withscaling">withScaling</a> : bool, <a href="#fld-defaultrobustscalerconfig.quantilerange">quantileRange</a> : real * real}
  val <a href="#val-fitrobustscaler">fitRobustScaler</a> : {<a href="#fld-fitrobustscaler.withcentering">withCentering</a> : bool, <a href="#fld-fitrobustscaler.withscaling">withScaling</a> : bool, <a href="#fld-fitrobustscaler.quantilerange">quantileRange</a> : real * real} -&gt; Tensor.f64 -&gt; robust_scaler
  val <a href="#val-transformrobustscaler">transformRobustScaler</a> : robust_scaler -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformrobustscaler">inverseTransformRobustScaler</a> : robust_scaler -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-robustscalerparams">robustScalerParams</a> : robust_scaler -&gt; {<a href="#fld-robustscalerparams.center">center</a> : Tensor.f64, <a href="#fld-robustscalerparams.scale">scale</a> : Tensor.f64, <a href="#fld-robustscalerparams.nfeatures">nFeatures</a> : int}
  val <a href="#val-fromrobustscalerspec">fromRobustScalerSpec</a> : {<a href="#fld-fromrobustscalerspec.center">center</a> : Tensor.f64, <a href="#fld-fromrobustscalerspec.scale">scale</a> : Tensor.f64} -&gt; robust_scaler
  val <a href="#val-fitmaxabsscaler">fitMaxAbsScaler</a> : MlMatrix.design -&gt; max_abs_scaler
  val <a href="#val-transformmaxabsscaler">transformMaxAbsScaler</a> : max_abs_scaler -&gt; MlMatrix.design -&gt; MlMatrix.design
  val <a href="#val-inversetransformmaxabsscaler">inverseTransformMaxAbsScaler</a> : max_abs_scaler -&gt; MlMatrix.design -&gt; MlMatrix.design
  val <a href="#val-maxabsscalerparams">maxAbsScalerParams</a> : max_abs_scaler -&gt; {<a href="#fld-maxabsscalerparams.scale">scale</a> : Tensor.f64, <a href="#fld-maxabsscalerparams.maxabs">maxAbs</a> : Tensor.f64, <a href="#fld-maxabsscalerparams.nfeatures">nFeatures</a> : int}
  val <a href="#val-frommaxabsscalerspec">fromMaxAbsScalerSpec</a> : {<a href="#fld-frommaxabsscalerspec.scale">scale</a> : Tensor.f64, <a href="#fld-frommaxabsscalerspec.maxabs">maxAbs</a> : Tensor.f64} -&gt; max_abs_scaler
  val <a href="#val-fitnormalizer">fitNormalizer</a> : norm_type -&gt; MlMatrix.design -&gt; normalizer
  val <a href="#val-transformnormalizer">transformNormalizer</a> : normalizer -&gt; MlMatrix.design -&gt; MlMatrix.design
  val <a href="#val-normalize">normalize</a> : norm_type -&gt; MlMatrix.design -&gt; MlMatrix.design
  val <a href="#val-defaultquantileconfig">defaultQuantileConfig</a> : {<a href="#fld-defaultquantileconfig.nquantiles">nQuantiles</a> : int, <a href="#fld-defaultquantileconfig.outputdistribution">outputDistribution</a> : string, <a href="#fld-defaultquantileconfig.seed">seed</a> : Word64.word}
  val <a href="#val-fitquantiletransformer">fitQuantileTransformer</a> : {<a href="#fld-fitquantiletransformer.nquantiles">nQuantiles</a> : int, <a href="#fld-fitquantiletransformer.outputdistribution">outputDistribution</a> : string, <a href="#fld-fitquantiletransformer.seed">seed</a> : Word64.word} -&gt; Tensor.f64 -&gt; quantile_transformer
  val <a href="#val-transformquantiletransformer">transformQuantileTransformer</a> : quantile_transformer -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformquantiletransformer">inverseTransformQuantileTransformer</a> : quantile_transformer -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-quantileparams">quantileParams</a> : quantile_transformer -&gt; {<a href="#fld-quantileparams.quantiles">quantiles</a> : Tensor.f64, <a href="#fld-quantileparams.references">references</a> : Tensor.f64, <a href="#fld-quantileparams.outputdistribution">outputDistribution</a> : string}
  val <a href="#val-fromquantilespec">fromQuantileSpec</a> : {<a href="#fld-fromquantilespec.quantiles">quantiles</a> : Tensor.f64, <a href="#fld-fromquantilespec.references">references</a> : Tensor.f64, <a href="#fld-fromquantilespec.outputdistribution">outputDistribution</a> : string} -&gt; quantile_transformer
  val <a href="#val-defaultpowerconfig">defaultPowerConfig</a> : {<a href="#fld-defaultpowerconfig.method">method</a> : power_method, <a href="#fld-defaultpowerconfig.standardize">standardize</a> : bool}
  val <a href="#val-fitpowertransformer">fitPowerTransformer</a> : {<a href="#fld-fitpowertransformer.method">method</a> : power_method, <a href="#fld-fitpowertransformer.standardize">standardize</a> : bool} -&gt; Tensor.f64 -&gt; power_transformer
  val <a href="#val-transformpowertransformer">transformPowerTransformer</a> : power_transformer -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformpowertransformer">inverseTransformPowerTransformer</a> : power_transformer -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-powerparams">powerParams</a> : power_transformer -&gt; {<a href="#fld-powerparams.lambdas">lambdas</a> : Tensor.f64, <a href="#fld-powerparams.mean">mean</a> : Tensor.f64, <a href="#fld-powerparams.scale">scale</a> : Tensor.f64, <a href="#fld-powerparams.method">method</a> : power_method, <a href="#fld-powerparams.standardize">standardize</a> : bool}
  val <a href="#val-frompowerspec">fromPowerSpec</a> : {<a href="#fld-frompowerspec.lambdas">lambdas</a> : Tensor.f64, <a href="#fld-frompowerspec.mean">mean</a> : Tensor.f64, <a href="#fld-frompowerspec.scale">scale</a> : Tensor.f64, <a href="#fld-frompowerspec.method">method</a> : power_method, <a href="#fld-frompowerspec.standardize">standardize</a> : bool} -&gt; power_transformer
  val <a href="#val-fitbinarizer">fitBinarizer</a> : {<a href="#fld-fitbinarizer.threshold">threshold</a> : real} -&gt; Tensor.f64 -&gt; binarizer
  val <a href="#val-transformbinarizer">transformBinarizer</a> : binarizer -&gt; MlMatrix.design -&gt; MlMatrix.design
  val <a href="#val-binarize">binarize</a> : {<a href="#fld-binarize.threshold">threshold</a> : real} -&gt; MlMatrix.design -&gt; MlMatrix.design
  val <a href="#val-defaultpolynomialconfig">defaultPolynomialConfig</a> : {<a href="#fld-defaultpolynomialconfig.degree">degree</a> : int, <a href="#fld-defaultpolynomialconfig.interactiononly">interactionOnly</a> : bool, <a href="#fld-defaultpolynomialconfig.includebias">includeBias</a> : bool}
  val <a href="#val-fitpolynomialfeatures">fitPolynomialFeatures</a> : {<a href="#fld-fitpolynomialfeatures.degree">degree</a> : int, <a href="#fld-fitpolynomialfeatures.interactiononly">interactionOnly</a> : bool, <a href="#fld-fitpolynomialfeatures.includebias">includeBias</a> : bool} -&gt; Tensor.f64 -&gt; polynomial_features
  val <a href="#val-transformpolynomialfeatures">transformPolynomialFeatures</a> : polynomial_features -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-polynomialpowers">polynomialPowers</a> : polynomial_features -&gt; Tensor.i64
  val <a href="#val-polynomialparams">polynomialParams</a> : polynomial_features -&gt; {<a href="#fld-polynomialparams.powers">powers</a> : Tensor.i64, <a href="#fld-polynomialparams.ninputfeatures">nInputFeatures</a> : int, <a href="#fld-polynomialparams.degree">degree</a> : int, <a href="#fld-polynomialparams.interactiononly">interactionOnly</a> : bool, <a href="#fld-polynomialparams.includebias">includeBias</a> : bool}
  val <a href="#val-frompolynomialspec">fromPolynomialSpec</a> : {<a href="#fld-frompolynomialspec.powers">powers</a> : Tensor.i64, <a href="#fld-frompolynomialspec.ninputfeatures">nInputFeatures</a> : int, <a href="#fld-frompolynomialspec.degree">degree</a> : int, <a href="#fld-frompolynomialspec.interactiononly">interactionOnly</a> : bool, <a href="#fld-frompolynomialspec.includebias">includeBias</a> : bool} -&gt; polynomial_features
  val <a href="#val-defaultsplineconfig">defaultSplineConfig</a> : {<a href="#fld-defaultsplineconfig.nknots">nKnots</a> : int, <a href="#fld-defaultsplineconfig.degree">degree</a> : int, <a href="#fld-defaultsplineconfig.knots">knots</a> : string, <a href="#fld-defaultsplineconfig.extrapolation">extrapolation</a> : string}
  val <a href="#val-fitsplinetransformer">fitSplineTransformer</a> : {<a href="#fld-fitsplinetransformer.nknots">nKnots</a> : int, <a href="#fld-fitsplinetransformer.degree">degree</a> : int, <a href="#fld-fitsplinetransformer.knots">knots</a> : string, <a href="#fld-fitsplinetransformer.extrapolation">extrapolation</a> : string} -&gt; Tensor.f64 -&gt; spline_transformer
  val <a href="#val-transformsplinetransformer">transformSplineTransformer</a> : spline_transformer -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-splineparams">splineParams</a> : spline_transformer -&gt; {<a href="#fld-splineparams.knots">knots</a> : Tensor.f64, <a href="#fld-splineparams.degree">degree</a> : int, <a href="#fld-splineparams.extrapolation">extrapolation</a> : string, <a href="#fld-splineparams.nfeaturesout">nFeaturesOut</a> : int}
  val <a href="#val-fromsplinespec">fromSplineSpec</a> : {<a href="#fld-fromsplinespec.knots">knots</a> : Tensor.f64, <a href="#fld-fromsplinespec.degree">degree</a> : int, <a href="#fld-fromsplinespec.extrapolation">extrapolation</a> : string} -&gt; spline_transformer
  val <a href="#val-fitlabelencoder">fitLabelEncoder</a> : string vector -&gt; label_encoder
  val <a href="#val-encodelabels">encodeLabels</a> : label_encoder -&gt; string vector -&gt; Tensor.i64
  val <a href="#val-decodelabels">decodeLabels</a> : label_encoder -&gt; Tensor.i64 -&gt; string vector
  val <a href="#val-labelclasses">labelClasses</a> : label_encoder -&gt; string vector
  val <a href="#val-fromlabelencoderspec">fromLabelEncoderSpec</a> : string vector -&gt; label_encoder
  val <a href="#val-fitonehot">fitOneHot</a> : {<a href="#fld-fitonehot.handleunknown">handleUnknown</a> : string} -&gt; Tensor.f64 -&gt; one_hot_encoder
  val <a href="#val-transformonehotdense">transformOneHotDense</a> : one_hot_encoder -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-transformonehotsparse">transformOneHotSparse</a> : one_hot_encoder -&gt; Tensor.f64 -&gt; SparseLinAlg.csr_mat
  val <a href="#val-inversetransformonehot">inverseTransformOneHot</a> : one_hot_encoder -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-onehotcategories">oneHotCategories</a> : one_hot_encoder -&gt; Tensor.f64 vector
  val <a href="#val-fromonehotspec">fromOneHotSpec</a> : {<a href="#fld-fromonehotspec.categories">categories</a> : Tensor.f64 vector, <a href="#fld-fromonehotspec.handleunknown">handleUnknown</a> : string} -&gt; one_hot_encoder
  val <a href="#val-fitordinalencoder">fitOrdinalEncoder</a> : {<a href="#fld-fitordinalencoder.handleunknown">handleUnknown</a> : string, <a href="#fld-fitordinalencoder.unknownvalue">unknownValue</a> : real option} -&gt; Tensor.f64 -&gt; ordinal_encoder
  val <a href="#val-transformordinalencoder">transformOrdinalEncoder</a> : ordinal_encoder -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformordinalencoder">inverseTransformOrdinalEncoder</a> : ordinal_encoder -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-ordinalcategories">ordinalCategories</a> : ordinal_encoder -&gt; Tensor.f64 vector
  val <a href="#val-fromordinalspec">fromOrdinalSpec</a> : {<a href="#fld-fromordinalspec.categories">categories</a> : Tensor.f64 vector, <a href="#fld-fromordinalspec.handleunknown">handleUnknown</a> : string, <a href="#fld-fromordinalspec.unknownvalue">unknownValue</a> : real option} -&gt; ordinal_encoder
  val <a href="#val-defaulttargetencoderconfig">defaultTargetEncoderConfig</a> : {<a href="#fld-defaulttargetencoderconfig.cv">cv</a> : int, <a href="#fld-defaulttargetencoderconfig.smooth">smooth</a> : real option, <a href="#fld-defaulttargetencoderconfig.seed">seed</a> : Word64.word}
  val <a href="#val-fittargetencoderclass">fitTargetEncoderClass</a> : {<a href="#fld-fittargetencoderclass.cv">cv</a> : int, <a href="#fld-fittargetencoderclass.smooth">smooth</a> : real option, <a href="#fld-fittargetencoderclass.seed">seed</a> : Word64.word} -&gt; Tensor.f64 * Tensor.i64 -&gt; target_encoder
  val <a href="#val-fittransformtargetencoderclass">fitTransformTargetEncoderClass</a> : {<a href="#fld-fittransformtargetencoderclass.cv">cv</a> : int, <a href="#fld-fittransformtargetencoderclass.smooth">smooth</a> : real option, <a href="#fld-fittransformtargetencoderclass.seed">seed</a> : Word64.word} -&gt; Tensor.f64 * Tensor.i64 -&gt; target_encoder * Tensor.f64
  val <a href="#val-fittargetencoderreg">fitTargetEncoderReg</a> : {<a href="#fld-fittargetencoderreg.cv">cv</a> : int, <a href="#fld-fittargetencoderreg.smooth">smooth</a> : real option, <a href="#fld-fittargetencoderreg.seed">seed</a> : Word64.word} -&gt; Tensor.f64 * Tensor.f64 -&gt; target_encoder
  val <a href="#val-fittransformtargetencoderreg">fitTransformTargetEncoderReg</a> : {<a href="#fld-fittransformtargetencoderreg.cv">cv</a> : int, <a href="#fld-fittransformtargetencoderreg.smooth">smooth</a> : real option, <a href="#fld-fittransformtargetencoderreg.seed">seed</a> : Word64.word} -&gt; Tensor.f64 * Tensor.f64 -&gt; target_encoder * Tensor.f64
  val <a href="#val-transformtargetencoder">transformTargetEncoder</a> : target_encoder -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-targetencoderparams">targetEncoderParams</a> : target_encoder -&gt; {<a href="#fld-targetencoderparams.categories">categories</a> : Tensor.f64 vector, <a href="#fld-targetencoderparams.encodings">encodings</a> : Tensor.f64 vector, <a href="#fld-targetencoderparams.targetmeans">targetMeans</a> : Tensor.f64, <a href="#fld-targetencoderparams.nfeatures">nFeatures</a> : int, <a href="#fld-targetencoderparams.ntargets">nTargets</a> : int}
  val <a href="#val-fromtargetencoderspec">fromTargetEncoderSpec</a> : {<a href="#fld-fromtargetencoderspec.categories">categories</a> : Tensor.f64 vector, <a href="#fld-fromtargetencoderspec.encodings">encodings</a> : Tensor.f64 vector, <a href="#fld-fromtargetencoderspec.targetmeans">targetMeans</a> : Tensor.f64, <a href="#fld-fromtargetencoderspec.nfeatures">nFeatures</a> : int, <a href="#fld-fromtargetencoderspec.ntargets">nTargets</a> : int} -&gt; target_encoder
  val <a href="#val-defaultkbinsconfig">defaultKBinsConfig</a> : {<a href="#fld-defaultkbinsconfig.nbins">nBins</a> : int, <a href="#fld-defaultkbinsconfig.strategy">strategy</a> : string, <a href="#fld-defaultkbinsconfig.encode">encode</a> : string}
  val <a href="#val-fitkbinsdiscretizer">fitKBinsDiscretizer</a> : {<a href="#fld-fitkbinsdiscretizer.nbins">nBins</a> : int, <a href="#fld-fitkbinsdiscretizer.strategy">strategy</a> : string, <a href="#fld-fitkbinsdiscretizer.encode">encode</a> : string} -&gt; Tensor.f64 -&gt; kbins_discretizer
  val <a href="#val-transformkbinsdiscretizer">transformKBinsDiscretizer</a> : kbins_discretizer -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformkbinsdiscretizer">inverseTransformKBinsDiscretizer</a> : kbins_discretizer -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-kbinsparams">kbinsParams</a> : kbins_discretizer -&gt; {<a href="#fld-kbinsparams.binedges">binEdges</a> : Tensor.f64 vector, <a href="#fld-kbinsparams.encode">encode</a> : string, <a href="#fld-kbinsparams.nfeatures">nFeatures</a> : int}
  val <a href="#val-fromkbinsspec">fromKBinsSpec</a> : {<a href="#fld-fromkbinsspec.binedges">binEdges</a> : Tensor.f64 vector, <a href="#fld-fromkbinsspec.encode">encode</a> : string} -&gt; kbins_discretizer
  val <a href="#val-fitsimpleimputer">fitSimpleImputer</a> : {<a href="#fld-fitsimpleimputer.strategy">strategy</a> : impute_strategy} -&gt; Tensor.f64 -&gt; simple_imputer
  val <a href="#val-transformsimpleimputer">transformSimpleImputer</a> : simple_imputer -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-simpleimputerstats">simpleImputerStats</a> : simple_imputer -&gt; {<a href="#fld-simpleimputerstats.statistics">statistics</a> : Tensor.f64, <a href="#fld-simpleimputerstats.nfeatures">nFeatures</a> : int}
  val <a href="#val-fromsimpleimputerspec">fromSimpleImputerSpec</a> : {<a href="#fld-fromsimpleimputerspec.statistics">statistics</a> : Tensor.f64} -&gt; simple_imputer
  val <a href="#val-defaultknnimputerconfig">defaultKnnImputerConfig</a> : {<a href="#fld-defaultknnimputerconfig.nneighbors">nNeighbors</a> : int, <a href="#fld-defaultknnimputerconfig.weights">weights</a> : MlNeighbors.weight_mode}
  val <a href="#val-fitknnimputer">fitKnnImputer</a> : {<a href="#fld-fitknnimputer.nneighbors">nNeighbors</a> : int, <a href="#fld-fitknnimputer.weights">weights</a> : MlNeighbors.weight_mode} -&gt; Tensor.f64 -&gt; knn_imputer
  val <a href="#val-transformknnimputer">transformKnnImputer</a> : knn_imputer -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-defaultiterativeimputerconfig">defaultIterativeImputerConfig</a> : {<a href="#fld-defaultiterativeimputerconfig.maxiter">maxIter</a> : int, <a href="#fld-defaultiterativeimputerconfig.tol">tol</a> : real, <a href="#fld-defaultiterativeimputerconfig.initialstrategy">initialStrategy</a> : impute_strategy, <a href="#fld-defaultiterativeimputerconfig.alpha">alpha</a> : real}
  val <a href="#val-fititerativeimputer">fitIterativeImputer</a> : {<a href="#fld-fititerativeimputer.maxiter">maxIter</a> : int, <a href="#fld-fititerativeimputer.tol">tol</a> : real, <a href="#fld-fititerativeimputer.initialstrategy">initialStrategy</a> : impute_strategy, <a href="#fld-fititerativeimputer.alpha">alpha</a> : real} -&gt; Tensor.f64 -&gt; iterative_imputer
  val <a href="#val-transformiterativeimputer">transformIterativeImputer</a> : iterative_imputer -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-asstandardscaler">asStandardScaler</a> : {<a href="#fld-asstandardscaler.withmean">withMean</a> : bool, <a href="#fld-asstandardscaler.withstd">withStd</a> : bool} -&gt; MlPipe.transformer_spec
  val <a href="#val-asminmaxscaler">asMinMaxScaler</a> : {<a href="#fld-asminmaxscaler.featurerange">featureRange</a> : real * real} -&gt; MlPipe.transformer_spec
  val <a href="#val-asrobustscaler">asRobustScaler</a> : {<a href="#fld-asrobustscaler.withcentering">withCentering</a> : bool, <a href="#fld-asrobustscaler.withscaling">withScaling</a> : bool, <a href="#fld-asrobustscaler.quantilerange">quantileRange</a> : real * real} -&gt; MlPipe.transformer_spec
  val <a href="#val-asmaxabsscaler">asMaxAbsScaler</a> : unit -&gt; MlPipe.transformer_spec
  val <a href="#val-asnormalizer">asNormalizer</a> : norm_type -&gt; MlPipe.transformer_spec
  val <a href="#val-asquantiletransformer">asQuantileTransformer</a> : {<a href="#fld-asquantiletransformer.nquantiles">nQuantiles</a> : int, <a href="#fld-asquantiletransformer.outputdistribution">outputDistribution</a> : string, <a href="#fld-asquantiletransformer.seed">seed</a> : Word64.word} -&gt; MlPipe.transformer_spec
  val <a href="#val-aspowertransformer">asPowerTransformer</a> : {<a href="#fld-aspowertransformer.method">method</a> : power_method, <a href="#fld-aspowertransformer.standardize">standardize</a> : bool} -&gt; MlPipe.transformer_spec
  val <a href="#val-asbinarizer">asBinarizer</a> : {<a href="#fld-asbinarizer.threshold">threshold</a> : real} -&gt; MlPipe.transformer_spec
  val <a href="#val-aspolynomialfeatures">asPolynomialFeatures</a> : {<a href="#fld-aspolynomialfeatures.degree">degree</a> : int, <a href="#fld-aspolynomialfeatures.interactiononly">interactionOnly</a> : bool, <a href="#fld-aspolynomialfeatures.includebias">includeBias</a> : bool} -&gt; MlPipe.transformer_spec
  val <a href="#val-assplinetransformer">asSplineTransformer</a> : {<a href="#fld-assplinetransformer.nknots">nKnots</a> : int, <a href="#fld-assplinetransformer.degree">degree</a> : int, <a href="#fld-assplinetransformer.knots">knots</a> : string, <a href="#fld-assplinetransformer.extrapolation">extrapolation</a> : string} -&gt; MlPipe.transformer_spec
  val <a href="#val-asonehotencoder">asOneHotEncoder</a> : {<a href="#fld-asonehotencoder.handleunknown">handleUnknown</a> : string} -&gt; MlPipe.transformer_spec
  val <a href="#val-asordinalencoder">asOrdinalEncoder</a> : {<a href="#fld-asordinalencoder.handleunknown">handleUnknown</a> : string, <a href="#fld-asordinalencoder.unknownvalue">unknownValue</a> : real option} -&gt; MlPipe.transformer_spec
  val <a href="#val-astargetencoderclass">asTargetEncoderClass</a> : {<a href="#fld-astargetencoderclass.cv">cv</a> : int, <a href="#fld-astargetencoderclass.smooth">smooth</a> : real option, <a href="#fld-astargetencoderclass.seed">seed</a> : Word64.word} -&gt; MlPipe.transformer_spec
  val <a href="#val-astargetencoderreg">asTargetEncoderReg</a> : {<a href="#fld-astargetencoderreg.cv">cv</a> : int, <a href="#fld-astargetencoderreg.smooth">smooth</a> : real option, <a href="#fld-astargetencoderreg.seed">seed</a> : Word64.word} -&gt; MlPipe.transformer_spec
  val <a href="#val-askbinsdiscretizer">asKBinsDiscretizer</a> : {<a href="#fld-askbinsdiscretizer.nbins">nBins</a> : int, <a href="#fld-askbinsdiscretizer.strategy">strategy</a> : string, <a href="#fld-askbinsdiscretizer.encode">encode</a> : string} -&gt; MlPipe.transformer_spec
  val <a href="#val-assimpleimputer">asSimpleImputer</a> : {<a href="#fld-assimpleimputer.strategy">strategy</a> : impute_strategy} -&gt; MlPipe.transformer_spec
  val <a href="#val-asknnimputer">asKnnImputer</a> : {<a href="#fld-asknnimputer.nneighbors">nNeighbors</a> : int, <a href="#fld-asknnimputer.weights">weights</a> : MlNeighbors.weight_mode} -&gt; MlPipe.transformer_spec
  val <a href="#val-asiterativeimputer">asIterativeImputer</a> : {<a href="#fld-asiterativeimputer.maxiter">maxIter</a> : int, <a href="#fld-asiterativeimputer.tol">tol</a> : real, <a href="#fld-asiterativeimputer.initialstrategy">initialStrategy</a> : impute_strategy, <a href="#fld-asiterativeimputer.alpha">alpha</a> : real} -&gt; MlPipe.transformer_spec
end
</pre>

## Configuration Datatypes &amp; Opaque Transformer Types

### <a name="type-norm_type"></a>`norm_type`

```sml
datatype norm_type =
    NormL1
  | NormL2
  | NormMax
```

Row-wise vector normalization norm for [`fitNormalizer`](#val-fitnormalizer) and [`normalize`](#val-normalize).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-norml1"></a>`NormL1` |  | Scale each row to unit L1 norm `sum \|x_j\| = 1`. |
| <a name="con-norml2"></a>`NormL2` |  | Scale each row to unit Euclidean L2 norm `sqrt(sum x_j^2) = 1`. |
| <a name="con-normmax"></a>`NormMax` |  | Scale each row to unit L-infinity norm `max \|x_j\| = 1`. |

### <a name="type-power_method"></a>`power_method`

```sml
datatype power_method =
    YeoJohnson
  | BoxCox
```

Parametric power family for [`fitPowerTransformer`](#val-fitpowertransformer).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-yeojohnson"></a>`YeoJohnson` |  | Yeo-Johnson transform supporting positive, zero, and negative values. |
| <a name="con-boxcox"></a>`BoxCox` |  | Box-Cox transform requiring strictly positive inputs (`x > 0`). |

### <a name="type-impute_strategy"></a>`impute_strategy`

```sml
datatype impute_strategy =
    ImputeMean
  | ImputeMedian
  | ImputeMostFrequent
  | ImputeConstant of real
```

Imputation fill strategy for [`fitSimpleImputer`](#val-fitsimpleimputer) and [`fitIterativeImputer`](#val-fititerativeimputer).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-imputemean"></a>`ImputeMean` |  | Replace missing `NaN` entries with the column arithmetic mean. |
| <a name="con-imputemedian"></a>`ImputeMedian` |  | Replace missing `NaN` entries with the column median. |
| <a name="con-imputemostfrequent"></a>`ImputeMostFrequent` |  | Replace missing `NaN` entries with the column mode. |
| <a name="con-imputeconstant"></a>`ImputeConstant` | `real` | Replace missing `NaN` entries with a fixed finite constant. |

### <a name="type-standard_scaler"></a>`standard_scaler`

```sml
type standard_scaler
```

Fitted per-feature zero-mean and/or unit-variance scaler.

### <a name="type-min_max_scaler"></a>`min_max_scaler`

```sml
type min_max_scaler
```

Fitted per-feature affine min-max range scaler.

### <a name="type-robust_scaler"></a>`robust_scaler`

```sml
type robust_scaler
```

Fitted median/IQR outlier-robust scaler.

### <a name="type-max_abs_scaler"></a>`max_abs_scaler`

```sml
type max_abs_scaler
```

Fitted maximum-absolute-value scaler preserving sparse zero entries.

### <a name="type-normalizer"></a>`normalizer`

```sml
type normalizer
```

Fitted row-wise sample normalizer.

### <a name="type-quantile_transformer"></a>`quantile_transformer`

```sml
type quantile_transformer
```

Fitted monotonic quantile mapping to uniform or Gaussian marginals.

### <a name="type-power_transformer"></a>`power_transformer`

```sml
type power_transformer
```

Fitted MLE Yeo-Johnson or Box-Cox power transformer.

### <a name="type-binarizer"></a>`binarizer`

```sml
type binarizer
```

Fitted threshold indicator binarizer.

### <a name="type-polynomial_features"></a>`polynomial_features`

```sml
type polynomial_features
```

Fitted polynomial and interaction feature generator.

### <a name="type-spline_transformer"></a>`spline_transformer`

```sml
type spline_transformer
```

Fitted B-spline basis expansion transformer.

### <a name="type-label_encoder"></a>`label_encoder`

```sml
type label_encoder
```

Fitted bijective string-to-integer class label encoder.

### <a name="type-one_hot_encoder"></a>`one_hot_encoder`

```sml
type one_hot_encoder
```

Fitted categorical one-hot indicator encoder supporting dense and sparse CSR output.

### <a name="type-ordinal_encoder"></a>`ordinal_encoder`

```sml
type ordinal_encoder
```

Fitted integer-indexed categorical ordinal encoder.

### <a name="type-target_encoder"></a>`target_encoder`

```sml
type target_encoder
```

Fitted cross-fitted empirical-Bayes target encoder.

### <a name="type-kbins_discretizer"></a>`kbins_discretizer`

```sml
type kbins_discretizer
```

Fitted continuous feature binner (`"uniform"`, `"quantile"`, or `"kmeans"`).

### <a name="type-simple_imputer"></a>`simple_imputer`

```sml
type simple_imputer
```

Fitted univariate missing-value (`NaN`) imputer.

### <a name="type-knn_imputer"></a>`knn_imputer`

```sml
type knn_imputer
```

Fitted k-nearest-neighbors missing-value imputer.

### <a name="type-iterative_imputer"></a>`iterative_imputer`

```sml
type iterative_imputer
```

Fitted multivariate chained-equations (MICE) Ridge imputer.

## Scalers &amp; Row Normalization

### <a name="val-defaultstandardscalerconfig"></a>`defaultStandardScalerConfig`

```sml
val defaultStandardScalerConfig : {withMean : bool, withStd : bool}
```

Default configuration for [`fitStandardScaler`](#val-fitstandardscaler) (`withMean = true`, `withStd = true`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultstandardscalerconfig.withmean"></a>`withMean` | `bool` |  |
| <a name="fld-defaultstandardscalerconfig.withstd"></a>`withStd` | `bool` |  |

### <a name="val-fitstandardscaler"></a>`fitStandardScaler`

```sml
val fitStandardScaler : {withMean : bool, withStd : bool} -> Tensor.f64 -> standard_scaler
```

`fitStandardScaler cfg x` computes per-feature means and population standard deviations of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shape, empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitstandardscaler.withmean"></a>`withMean` | `bool` |  |
| <a name="fld-fitstandardscaler.withstd"></a>`withStd` | `bool` |  |

### <a name="val-transformstandardscaler"></a>`transformStandardScaler`

```sml
val transformStandardScaler : standard_scaler -> Tensor.f64 -> Tensor.f64
```

`transformStandardScaler model x` centers and scales rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformstandardscaler"></a>`inverseTransformStandardScaler`

```sml
val inverseTransformStandardScaler : standard_scaler -> Tensor.f64 -> Tensor.f64
```

`inverseTransformStandardScaler model x` maps scaled features back to the original feature space.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-standardscalerparams"></a>`standardScalerParams`

```sml
val standardScalerParams : standard_scaler -> {mean : Tensor.f64, scale : Tensor.f64, nFeatures : int}
```

`standardScalerParams model` returns fitted `mean`, `scale`, and `nFeatures`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-standardscalerparams.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-standardscalerparams.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-standardscalerparams.nfeatures"></a>`nFeatures` | `int` |  |

### <a name="val-fromstandardscalerspec"></a>`fromStandardScalerSpec`

```sml
val fromStandardScalerSpec : {mean : Tensor.f64, scale : Tensor.f64} -> standard_scaler
```

`fromStandardScalerSpec {mean, scale}` reconstructs a [`standard_scaler`](#type-standard_scaler) from validated vectors.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-positive `scale`, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromstandardscalerspec.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-fromstandardscalerspec.scale"></a>`scale` | `Tensor.f64` |  |

### <a name="val-defaultminmaxscalerconfig"></a>`defaultMinMaxScalerConfig`

```sml
val defaultMinMaxScalerConfig : {featureRange : real * real}
```

Default configuration for [`fitMinMaxScaler`](#val-fitminmaxscaler) (`featureRange = (0.0, 1.0)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultminmaxscalerconfig.featurerange"></a>`featureRange` | `real * real` |  |

### <a name="val-fitminmaxscaler"></a>`fitMinMaxScaler`

```sml
val fitMinMaxScaler : {featureRange : real * real} -> Tensor.f64 -> min_max_scaler
```

`fitMinMaxScaler cfg x` fits affine scaling mapping each feature into `featureRange`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `featureRange`, empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitminmaxscaler.featurerange"></a>`featureRange` | `real * real` |  |

### <a name="val-transformminmaxscaler"></a>`transformMinMaxScaler`

```sml
val transformMinMaxScaler : min_max_scaler -> Tensor.f64 -> Tensor.f64
```

`transformMinMaxScaler model x` applies the fitted min-max affine scaling to `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformminmaxscaler"></a>`inverseTransformMinMaxScaler`

```sml
val inverseTransformMinMaxScaler : min_max_scaler -> Tensor.f64 -> Tensor.f64
```

`inverseTransformMinMaxScaler model x` inverts the fitted min-max affine scaling.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-minmaxscalerparams"></a>`minMaxScalerParams`

```sml
val minMaxScalerParams : min_max_scaler -> {scale : Tensor.f64, minOffset : Tensor.f64, dataMin : Tensor.f64, dataMax : Tensor.f64}
```

`minMaxScalerParams model` returns fitted `scale`, `minOffset`, `dataMin`, and `dataMax`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minmaxscalerparams.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-minmaxscalerparams.minoffset"></a>`minOffset` | `Tensor.f64` |  |
| <a name="fld-minmaxscalerparams.datamin"></a>`dataMin` | `Tensor.f64` |  |
| <a name="fld-minmaxscalerparams.datamax"></a>`dataMax` | `Tensor.f64` |  |

### <a name="val-fromminmaxscalerspec"></a>`fromMinMaxScalerSpec`

```sml
val fromMinMaxScalerSpec : {scale : Tensor.f64, minOffset : Tensor.f64, dataMin : Tensor.f64, dataMax : Tensor.f64} -> min_max_scaler
```

`fromMinMaxScalerSpec {scale, minOffset, dataMin, dataMax}` reconstructs a [`min_max_scaler`](#type-min_max_scaler).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-positive `scale`, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromminmaxscalerspec.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-fromminmaxscalerspec.minoffset"></a>`minOffset` | `Tensor.f64` |  |
| <a name="fld-fromminmaxscalerspec.datamin"></a>`dataMin` | `Tensor.f64` |  |
| <a name="fld-fromminmaxscalerspec.datamax"></a>`dataMax` | `Tensor.f64` |  |

### <a name="val-defaultrobustscalerconfig"></a>`defaultRobustScalerConfig`

```sml
val defaultRobustScalerConfig : {withCentering : bool, withScaling : bool, quantileRange : real * real}
```

Default configuration for [`fitRobustScaler`](#val-fitrobustscaler) (`withCentering = true`, `withScaling = true`, `quantileRange = (25.0, 75.0)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultrobustscalerconfig.withcentering"></a>`withCentering` | `bool` |  |
| <a name="fld-defaultrobustscalerconfig.withscaling"></a>`withScaling` | `bool` |  |
| <a name="fld-defaultrobustscalerconfig.quantilerange"></a>`quantileRange` | `real * real` |  |

### <a name="val-fitrobustscaler"></a>`fitRobustScaler`

```sml
val fitRobustScaler : {withCentering : bool, withScaling : bool, quantileRange : real * real} -> Tensor.f64 -> robust_scaler
```

`fitRobustScaler cfg x` fits median centering and quantile-range scaling over `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `quantileRange`, empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitrobustscaler.withcentering"></a>`withCentering` | `bool` |  |
| <a name="fld-fitrobustscaler.withscaling"></a>`withScaling` | `bool` |  |
| <a name="fld-fitrobustscaler.quantilerange"></a>`quantileRange` | `real * real` |  |

### <a name="val-transformrobustscaler"></a>`transformRobustScaler`

```sml
val transformRobustScaler : robust_scaler -> Tensor.f64 -> Tensor.f64
```

`transformRobustScaler model x` centers and scales `x` using median and IQR estimates.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformrobustscaler"></a>`inverseTransformRobustScaler`

```sml
val inverseTransformRobustScaler : robust_scaler -> Tensor.f64 -> Tensor.f64
```

`inverseTransformRobustScaler model x` inverts the robust scaling transformation.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-robustscalerparams"></a>`robustScalerParams`

```sml
val robustScalerParams : robust_scaler -> {center : Tensor.f64, scale : Tensor.f64, nFeatures : int}
```

`robustScalerParams model` returns fitted `center`, `scale`, and `nFeatures`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-robustscalerparams.center"></a>`center` | `Tensor.f64` |  |
| <a name="fld-robustscalerparams.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-robustscalerparams.nfeatures"></a>`nFeatures` | `int` |  |

### <a name="val-fromrobustscalerspec"></a>`fromRobustScalerSpec`

```sml
val fromRobustScalerSpec : {center : Tensor.f64, scale : Tensor.f64} -> robust_scaler
```

`fromRobustScalerSpec {center, scale}` reconstructs a [`robust_scaler`](#type-robust_scaler) from validated vectors.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-positive `scale`, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrobustscalerspec.center"></a>`center` | `Tensor.f64` |  |
| <a name="fld-fromrobustscalerspec.scale"></a>`scale` | `Tensor.f64` |  |

### <a name="val-fitmaxabsscaler"></a>`fitMaxAbsScaler`

```sml
val fitMaxAbsScaler : MlMatrix.design -> max_abs_scaler
```

`fitMaxAbsScaler d` scales each feature by its maximum absolute value on dense or sparse `d`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty data, invalid shape, or non-finite inputs.

### <a name="val-transformmaxabsscaler"></a>`transformMaxAbsScaler`

```sml
val transformMaxAbsScaler : max_abs_scaler -> MlMatrix.design -> MlMatrix.design
```

`transformMaxAbsScaler model d` scales dense or sparse `d` into `[-1, 1]` per feature.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformmaxabsscaler"></a>`inverseTransformMaxAbsScaler`

```sml
val inverseTransformMaxAbsScaler : max_abs_scaler -> MlMatrix.design -> MlMatrix.design
```

`inverseTransformMaxAbsScaler model d` multiplies dense or sparse `d` by `scale`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-maxabsscalerparams"></a>`maxAbsScalerParams`

```sml
val maxAbsScalerParams : max_abs_scaler -> {scale : Tensor.f64, maxAbs : Tensor.f64, nFeatures : int}
```

`maxAbsScalerParams model` returns fitted `scale`, `maxAbs`, and `nFeatures`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maxabsscalerparams.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-maxabsscalerparams.maxabs"></a>`maxAbs` | `Tensor.f64` |  |
| <a name="fld-maxabsscalerparams.nfeatures"></a>`nFeatures` | `int` |  |

### <a name="val-frommaxabsscalerspec"></a>`fromMaxAbsScalerSpec`

```sml
val fromMaxAbsScalerSpec : {scale : Tensor.f64, maxAbs : Tensor.f64} -> max_abs_scaler
```

`fromMaxAbsScalerSpec {scale, maxAbs}` reconstructs a [`max_abs_scaler`](#type-max_abs_scaler) from validated vectors.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-positive `scale`, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frommaxabsscalerspec.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-frommaxabsscalerspec.maxabs"></a>`maxAbs` | `Tensor.f64` |  |

### <a name="val-fitnormalizer"></a>`fitNormalizer`

```sml
val fitNormalizer : norm_type -> MlMatrix.design -> normalizer
```

`fitNormalizer norm d` creates a stateless row-wise normalizer validated against `d`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty data, invalid shape, or non-finite inputs.

### <a name="val-transformnormalizer"></a>`transformNormalizer`

```sml
val transformNormalizer : normalizer -> MlMatrix.design -> MlMatrix.design
```

`transformNormalizer model d` normalizes each row of dense or sparse `d` to unit norm.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty data, invalid shape, or non-finite inputs.

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : norm_type -> MlMatrix.design -> MlMatrix.design
```

`normalize norm d` normalizes each row of dense or sparse `d` to unit `norm`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty data, invalid shape, or non-finite inputs.

## Non-Linear Transformations &amp; Basis Expansions

### <a name="val-defaultquantileconfig"></a>`defaultQuantileConfig`

```sml
val defaultQuantileConfig : {nQuantiles : int, outputDistribution : string, seed : Word64.word}
```

Default configuration for [`fitQuantileTransformer`](#val-fitquantiletransformer) (`nQuantiles = 1000`, `"uniform"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultquantileconfig.nquantiles"></a>`nQuantiles` | `int` |  |
| <a name="fld-defaultquantileconfig.outputdistribution"></a>`outputDistribution` | `string` |  |
| <a name="fld-defaultquantileconfig.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-fitquantiletransformer"></a>`fitQuantileTransformer`

```sml
val fitQuantileTransformer : {nQuantiles : int, outputDistribution : string, seed : Word64.word} -> Tensor.f64 -> quantile_transformer
```

`fitQuantileTransformer cfg x` estimates empirical quantile landmarks for monotonic marginal mapping.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nQuantiles` or `outputDistribution`, empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitquantiletransformer.nquantiles"></a>`nQuantiles` | `int` |  |
| <a name="fld-fitquantiletransformer.outputdistribution"></a>`outputDistribution` | `string` |  |
| <a name="fld-fitquantiletransformer.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-transformquantiletransformer"></a>`transformQuantileTransformer`

```sml
val transformQuantileTransformer : quantile_transformer -> Tensor.f64 -> Tensor.f64
```

`transformQuantileTransformer model x` maps features onto uniform `[0, 1]` or standard normal marginals.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformquantiletransformer"></a>`inverseTransformQuantileTransformer`

```sml
val inverseTransformQuantileTransformer : quantile_transformer -> Tensor.f64 -> Tensor.f64
```

`inverseTransformQuantileTransformer model x` maps transformed marginals back to original quantiles.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-quantileparams"></a>`quantileParams`

```sml
val quantileParams : quantile_transformer -> {quantiles : Tensor.f64, references : Tensor.f64, outputDistribution : string}
```

`quantileParams model` returns fitted `[nLandmarks, nFeatures]` `quantiles`, `references`, and `outputDistribution`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quantileparams.quantiles"></a>`quantiles` | `Tensor.f64` |  |
| <a name="fld-quantileparams.references"></a>`references` | `Tensor.f64` |  |
| <a name="fld-quantileparams.outputdistribution"></a>`outputDistribution` | `string` |  |

### <a name="val-fromquantilespec"></a>`fromQuantileSpec`

```sml
val fromQuantileSpec : {quantiles : Tensor.f64, references : Tensor.f64, outputDistribution : string} -> quantile_transformer
```

`fromQuantileSpec {quantiles, references, outputDistribution}` reconstructs a [`quantile_transformer`](#type-quantile_transformer).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-monotonic landmarks, or unsupported distribution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromquantilespec.quantiles"></a>`quantiles` | `Tensor.f64` |  |
| <a name="fld-fromquantilespec.references"></a>`references` | `Tensor.f64` |  |
| <a name="fld-fromquantilespec.outputdistribution"></a>`outputDistribution` | `string` |  |

### <a name="val-defaultpowerconfig"></a>`defaultPowerConfig`

```sml
val defaultPowerConfig : {method : power_method, standardize : bool}
```

Default configuration for [`fitPowerTransformer`](#val-fitpowertransformer) ([`YeoJohnson`](#con-yeojohnson), `standardize = true`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultpowerconfig.method"></a>`method` | `power_method` |  |
| <a name="fld-defaultpowerconfig.standardize"></a>`standardize` | `bool` |  |

### <a name="val-fitpowertransformer"></a>`fitPowerTransformer`

```sml
val fitPowerTransformer : {method : power_method, standardize : bool} -> Tensor.f64 -> power_transformer
```

`fitPowerTransformer cfg x` fits per-feature Box-Cox or Yeo-Johnson MLE parameters via [`Optimize.brent`](../../math/float/sig/OPTIMIZE.md#val-brent).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-positive inputs for [`BoxCox`](#con-boxcox), empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitpowertransformer.method"></a>`method` | `power_method` |  |
| <a name="fld-fitpowertransformer.standardize"></a>`standardize` | `bool` |  |

### <a name="val-transformpowertransformer"></a>`transformPowerTransformer`

```sml
val transformPowerTransformer : power_transformer -> Tensor.f64 -> Tensor.f64
```

`transformPowerTransformer model x` applies the fitted power transform and optional standardization.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, non-positive inputs for [`BoxCox`](#con-boxcox), or non-finite inputs.

### <a name="val-inversetransformpowertransformer"></a>`inverseTransformPowerTransformer`

```sml
val inverseTransformPowerTransformer : power_transformer -> Tensor.f64 -> Tensor.f64
```

`inverseTransformPowerTransformer model x` inverts standardization and the power transformation.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, out-of-domain values, or non-finite inputs.

### <a name="val-powerparams"></a>`powerParams`

```sml
val powerParams : power_transformer -> {lambdas : Tensor.f64, mean : Tensor.f64, scale : Tensor.f64, method : power_method, standardize : bool}
```

`powerParams model` returns fitted `lambdas`, `mean`, `scale`, `method`, and `standardize`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-powerparams.lambdas"></a>`lambdas` | `Tensor.f64` |  |
| <a name="fld-powerparams.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-powerparams.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-powerparams.method"></a>`method` | `power_method` |  |
| <a name="fld-powerparams.standardize"></a>`standardize` | `bool` |  |

### <a name="val-frompowerspec"></a>`fromPowerSpec`

```sml
val fromPowerSpec : {lambdas : Tensor.f64, mean : Tensor.f64, scale : Tensor.f64, method : power_method, standardize : bool} -> power_transformer
```

`fromPowerSpec {lambdas, mean, scale, method, standardize}` reconstructs a [`power_transformer`](#type-power_transformer).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-positive `scale`, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frompowerspec.lambdas"></a>`lambdas` | `Tensor.f64` |  |
| <a name="fld-frompowerspec.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-frompowerspec.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-frompowerspec.method"></a>`method` | `power_method` |  |
| <a name="fld-frompowerspec.standardize"></a>`standardize` | `bool` |  |

### <a name="val-fitbinarizer"></a>`fitBinarizer`

```sml
val fitBinarizer : {threshold : real} -> Tensor.f64 -> binarizer
```

`fitBinarizer {threshold} x` validates `threshold` and `x` to build a feature binarizer.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-finite `threshold`, empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitbinarizer.threshold"></a>`threshold` | `real` |  |

### <a name="val-transformbinarizer"></a>`transformBinarizer`

```sml
val transformBinarizer : binarizer -> MlMatrix.design -> MlMatrix.design
```

`transformBinarizer model d` thresholds dense or sparse `d` to `0.0` (`<= threshold`) or `1.0`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative threshold with sparse input or non-finite inputs.

### <a name="val-binarize"></a>`binarize`

```sml
val binarize : {threshold : real} -> MlMatrix.design -> MlMatrix.design
```

`binarize {threshold} d` thresholds dense or sparse `d` directly into `0.0` and `1.0`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-finite `threshold`, negative threshold on sparse `d`, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-binarize.threshold"></a>`threshold` | `real` |  |

### <a name="val-defaultpolynomialconfig"></a>`defaultPolynomialConfig`

```sml
val defaultPolynomialConfig : {degree : int, interactionOnly : bool, includeBias : bool}
```

Default configuration for [`fitPolynomialFeatures`](#val-fitpolynomialfeatures) (`degree = 2`, `interactionOnly = false`, `includeBias = true`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultpolynomialconfig.degree"></a>`degree` | `int` |  |
| <a name="fld-defaultpolynomialconfig.interactiononly"></a>`interactionOnly` | `bool` |  |
| <a name="fld-defaultpolynomialconfig.includebias"></a>`includeBias` | `bool` |  |

### <a name="val-fitpolynomialfeatures"></a>`fitPolynomialFeatures`

```sml
val fitPolynomialFeatures : {degree : int, interactionOnly : bool, includeBias : bool} -> Tensor.f64 -> polynomial_features
```

`fitPolynomialFeatures cfg x` generates monomial exponent combinations up to `degree`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`LimitExceeded`) when binomial feature count exceeds `maxFeatures`, or on invalid config.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitpolynomialfeatures.degree"></a>`degree` | `int` |  |
| <a name="fld-fitpolynomialfeatures.interactiononly"></a>`interactionOnly` | `bool` |  |
| <a name="fld-fitpolynomialfeatures.includebias"></a>`includeBias` | `bool` |  |

### <a name="val-transformpolynomialfeatures"></a>`transformPolynomialFeatures`

```sml
val transformPolynomialFeatures : polynomial_features -> Tensor.f64 -> Tensor.f64
```

`transformPolynomialFeatures model x` evaluates polynomial feature products for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, `LimitExceeded`, or non-finite inputs.

### <a name="val-polynomialpowers"></a>`polynomialPowers`

```sml
val polynomialPowers : polynomial_features -> Tensor.i64
```

`polynomialPowers model` returns the `[nOutputFeatures, nInputFeatures]` integer exponent matrix.

### <a name="val-polynomialparams"></a>`polynomialParams`

```sml
val polynomialParams : polynomial_features -> {powers : Tensor.i64, nInputFeatures : int, degree : int, interactionOnly : bool, includeBias : bool}
```

`polynomialParams model` returns fitted `powers`, `nInputFeatures`, `degree`, `interactionOnly`, and `includeBias`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polynomialparams.powers"></a>`powers` | `Tensor.i64` |  |
| <a name="fld-polynomialparams.ninputfeatures"></a>`nInputFeatures` | `int` |  |
| <a name="fld-polynomialparams.degree"></a>`degree` | `int` |  |
| <a name="fld-polynomialparams.interactiononly"></a>`interactionOnly` | `bool` |  |
| <a name="fld-polynomialparams.includebias"></a>`includeBias` | `bool` |  |

### <a name="val-frompolynomialspec"></a>`fromPolynomialSpec`

```sml
val fromPolynomialSpec : {powers : Tensor.i64, nInputFeatures : int, degree : int, interactionOnly : bool, includeBias : bool} -> polynomial_features
```

`fromPolynomialSpec spec` reconstructs a [`polynomial_features`](#type-polynomial_features) transformer after validation.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes, negative exponents, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frompolynomialspec.powers"></a>`powers` | `Tensor.i64` |  |
| <a name="fld-frompolynomialspec.ninputfeatures"></a>`nInputFeatures` | `int` |  |
| <a name="fld-frompolynomialspec.degree"></a>`degree` | `int` |  |
| <a name="fld-frompolynomialspec.interactiononly"></a>`interactionOnly` | `bool` |  |
| <a name="fld-frompolynomialspec.includebias"></a>`includeBias` | `bool` |  |

### <a name="val-defaultsplineconfig"></a>`defaultSplineConfig`

```sml
val defaultSplineConfig : {nKnots : int, degree : int, knots : string, extrapolation : string}
```

Default configuration for [`fitSplineTransformer`](#val-fitsplinetransformer) (`nKnots = 5`, `degree = 3`, `"uniform"`, `"constant"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultsplineconfig.nknots"></a>`nKnots` | `int` |  |
| <a name="fld-defaultsplineconfig.degree"></a>`degree` | `int` |  |
| <a name="fld-defaultsplineconfig.knots"></a>`knots` | `string` |  |
| <a name="fld-defaultsplineconfig.extrapolation"></a>`extrapolation` | `string` |  |

### <a name="val-fitsplinetransformer"></a>`fitSplineTransformer`

```sml
val fitSplineTransformer : {nKnots : int, degree : int, knots : string, extrapolation : string} -> Tensor.f64 -> spline_transformer
```

`fitSplineTransformer cfg x` computes per-feature B-spline knots from `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, `LimitExceeded`, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitsplinetransformer.nknots"></a>`nKnots` | `int` |  |
| <a name="fld-fitsplinetransformer.degree"></a>`degree` | `int` |  |
| <a name="fld-fitsplinetransformer.knots"></a>`knots` | `string` |  |
| <a name="fld-fitsplinetransformer.extrapolation"></a>`extrapolation` | `string` |  |

### <a name="val-transformsplinetransformer"></a>`transformSplineTransformer`

```sml
val transformSplineTransformer : spline_transformer -> Tensor.f64 -> Tensor.f64
```

`transformSplineTransformer model x` evaluates Cox-de Boor B-spline basis functions on `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, out-of-range inputs when `extrapolation = "error"`, or non-finite inputs.

### <a name="val-splineparams"></a>`splineParams`

```sml
val splineParams : spline_transformer -> {knots : Tensor.f64, degree : int, extrapolation : string, nFeaturesOut : int}
```

`splineParams model` returns `[nFeatures, nKnots]` `knots`, `degree`, `extrapolation`, and `nFeaturesOut`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splineparams.knots"></a>`knots` | `Tensor.f64` |  |
| <a name="fld-splineparams.degree"></a>`degree` | `int` |  |
| <a name="fld-splineparams.extrapolation"></a>`extrapolation` | `string` |  |
| <a name="fld-splineparams.nfeaturesout"></a>`nFeaturesOut` | `int` |  |

### <a name="val-fromsplinespec"></a>`fromSplineSpec`

```sml
val fromSplineSpec : {knots : Tensor.f64, degree : int, extrapolation : string} -> spline_transformer
```

`fromSplineSpec {knots, degree, extrapolation}` reconstructs a [`spline_transformer`](#type-spline_transformer) from validated knots.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-monotonic knots, invalid `degree` or `extrapolation`, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsplinespec.knots"></a>`knots` | `Tensor.f64` |  |
| <a name="fld-fromsplinespec.degree"></a>`degree` | `int` |  |
| <a name="fld-fromsplinespec.extrapolation"></a>`extrapolation` | `string` |  |

## Encoders &amp; Discretizers

### <a name="val-fitlabelencoder"></a>`fitLabelEncoder`

```sml
val fitLabelEncoder : string vector -> label_encoder
```

`fitLabelEncoder labels` sorts unique strings in `labels` into a canonical `0..K-1` mapping.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty `labels` or exceeded `maxClasses`.

### <a name="val-encodelabels"></a>`encodeLabels`

```sml
val encodeLabels : label_encoder -> string vector -> Tensor.i64
```

`encodeLabels enc labels` maps string labels to `0..K-1` [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64) class indices.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`InvalidLabel`) if any label is unseen.

### <a name="val-decodelabels"></a>`decodeLabels`

```sml
val decodeLabels : label_encoder -> Tensor.i64 -> string vector
```

`decodeLabels enc y` maps `0..K-1` [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64) indices back to string labels.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`InvalidLabel` or `ShapeMismatch`) on invalid rank or out-of-range index.

### <a name="val-labelclasses"></a>`labelClasses`

```sml
val labelClasses : label_encoder -> string vector
```

`labelClasses enc` returns the sorted vector of known class names.

### <a name="val-fromlabelencoderspec"></a>`fromLabelEncoderSpec`

```sml
val fromLabelEncoderSpec : string vector -> label_encoder
```

`fromLabelEncoderSpec classes` reconstructs a [`label_encoder`](#type-label_encoder) from sorted unique class names.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty, unsorted, or duplicate `classes`.

### <a name="val-fitonehot"></a>`fitOneHot`

```sml
val fitOneHot : {handleUnknown : string} -> Tensor.f64 -> one_hot_encoder
```

`fitOneHot {handleUnknown} x` extracts sorted unique category values per column of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `handleUnknown` (`"error"` or `"ignore"`), empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitonehot.handleunknown"></a>`handleUnknown` | `string` |  |

### <a name="val-transformonehotdense"></a>`transformOneHotDense`

```sml
val transformOneHotDense : one_hot_encoder -> Tensor.f64 -> Tensor.f64
```

`transformOneHotDense enc x` encodes rows of `x` into a dense binary indicator matrix.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, unseen categories with `"error"`, or non-finite inputs.

### <a name="val-transformonehotsparse"></a>`transformOneHotSparse`

```sml
val transformOneHotSparse : one_hot_encoder -> Tensor.f64 -> SparseLinAlg.csr_mat
```

`transformOneHotSparse enc x` encodes rows of `x` into a sparse CSR binary indicator matrix.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, unseen categories with `"error"`, or non-finite inputs.

### <a name="val-inversetransformonehot"></a>`inverseTransformOneHot`

```sml
val inverseTransformOneHot : one_hot_encoder -> Tensor.f64 -> Tensor.f64
```

`inverseTransformOneHot enc x` decodes one-hot indicator rows back into original category values.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on column mismatch, non-finite inputs, or ambiguous rows.

### <a name="val-onehotcategories"></a>`oneHotCategories`

```sml
val oneHotCategories : one_hot_encoder -> Tensor.f64 vector
```

`oneHotCategories enc` returns the per-feature sorted category vectors.

### <a name="val-fromonehotspec"></a>`fromOneHotSpec`

```sml
val fromOneHotSpec : {categories : Tensor.f64 vector, handleUnknown : string} -> one_hot_encoder
```

`fromOneHotSpec {categories, handleUnknown}` reconstructs a [`one_hot_encoder`](#type-one_hot_encoder).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `handleUnknown`, empty or unsorted categories, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromonehotspec.categories"></a>`categories` | `Tensor.f64 vector` |  |
| <a name="fld-fromonehotspec.handleunknown"></a>`handleUnknown` | `string` |  |

### <a name="val-fitordinalencoder"></a>`fitOrdinalEncoder`

```sml
val fitOrdinalEncoder : {handleUnknown : string, unknownValue : real option} -> Tensor.f64 -> ordinal_encoder
```

`fitOrdinalEncoder {handleUnknown, unknownValue} x` fits sorted `0..K_j-1` category indices per column.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config (`"error"` or `"use_encoded_value"`), empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitordinalencoder.handleunknown"></a>`handleUnknown` | `string` |  |
| <a name="fld-fitordinalencoder.unknownvalue"></a>`unknownValue` | `real option` |  |

### <a name="val-transformordinalencoder"></a>`transformOrdinalEncoder`

```sml
val transformOrdinalEncoder : ordinal_encoder -> Tensor.f64 -> Tensor.f64
```

`transformOrdinalEncoder enc x` maps categorical values in `x` to integer-valued `f64` codes.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, unseen categories with `"error"`, or non-finite inputs.

### <a name="val-inversetransformordinalencoder"></a>`inverseTransformOrdinalEncoder`

```sml
val inverseTransformOrdinalEncoder : ordinal_encoder -> Tensor.f64 -> Tensor.f64
```

`inverseTransformOrdinalEncoder enc x` maps integer-valued ordinal codes back to category values.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, out-of-range codes, or non-finite inputs.

### <a name="val-ordinalcategories"></a>`ordinalCategories`

```sml
val ordinalCategories : ordinal_encoder -> Tensor.f64 vector
```

`ordinalCategories enc` returns the per-feature sorted category vectors.

### <a name="val-fromordinalspec"></a>`fromOrdinalSpec`

```sml
val fromOrdinalSpec : {categories : Tensor.f64 vector, handleUnknown : string, unknownValue : real option} -> ordinal_encoder
```

`fromOrdinalSpec {categories, handleUnknown, unknownValue}` reconstructs an [`ordinal_encoder`](#type-ordinal_encoder).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty or unsorted categories, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromordinalspec.categories"></a>`categories` | `Tensor.f64 vector` |  |
| <a name="fld-fromordinalspec.handleunknown"></a>`handleUnknown` | `string` |  |
| <a name="fld-fromordinalspec.unknownvalue"></a>`unknownValue` | `real option` |  |

### <a name="val-defaulttargetencoderconfig"></a>`defaultTargetEncoderConfig`

```sml
val defaultTargetEncoderConfig : {cv : int, smooth : real option, seed : Word64.word}
```

Default configuration for target encoding (`cv = 5`, `smooth = NONE`, `seed = 0w42`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaulttargetencoderconfig.cv"></a>`cv` | `int` |  |
| <a name="fld-defaulttargetencoderconfig.smooth"></a>`smooth` | `real option` |  |
| <a name="fld-defaulttargetencoderconfig.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-fittargetencoderclass"></a>`fitTargetEncoderClass`

```sml
val fitTargetEncoderClass : {cv : int, smooth : real option, seed : Word64.word} -> Tensor.f64 * Tensor.i64 -> target_encoder
```

`fitTargetEncoderClass cfg (x, y)` fits full-data empirical-Bayes target encodings for classification.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, fewer than 2 classes, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fittargetencoderclass.cv"></a>`cv` | `int` |  |
| <a name="fld-fittargetencoderclass.smooth"></a>`smooth` | `real option` |  |
| <a name="fld-fittargetencoderclass.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-fittransformtargetencoderclass"></a>`fitTransformTargetEncoderClass`

```sml
val fitTransformTargetEncoderClass : {cv : int, smooth : real option, seed : Word64.word} -> Tensor.f64 * Tensor.i64 -> target_encoder * Tensor.f64
```

`fitTransformTargetEncoderClass cfg (x, y)` returns full-fit [`target_encoder`](#type-target_encoder) and cross-fitted training features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, fewer than 2 classes, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fittransformtargetencoderclass.cv"></a>`cv` | `int` |  |
| <a name="fld-fittransformtargetencoderclass.smooth"></a>`smooth` | `real option` |  |
| <a name="fld-fittransformtargetencoderclass.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-fittargetencoderreg"></a>`fitTargetEncoderReg`

```sml
val fitTargetEncoderReg : {cv : int, smooth : real option, seed : Word64.word} -> Tensor.f64 * Tensor.f64 -> target_encoder
```

`fitTargetEncoderReg cfg (x, y)` fits full-data empirical-Bayes target encodings for regression.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fittargetencoderreg.cv"></a>`cv` | `int` |  |
| <a name="fld-fittargetencoderreg.smooth"></a>`smooth` | `real option` |  |
| <a name="fld-fittargetencoderreg.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-fittransformtargetencoderreg"></a>`fitTransformTargetEncoderReg`

```sml
val fitTransformTargetEncoderReg : {cv : int, smooth : real option, seed : Word64.word} -> Tensor.f64 * Tensor.f64 -> target_encoder * Tensor.f64
```

`fitTransformTargetEncoderReg cfg (x, y)` returns full-fit [`target_encoder`](#type-target_encoder) and cross-fitted training features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fittransformtargetencoderreg.cv"></a>`cv` | `int` |  |
| <a name="fld-fittransformtargetencoderreg.smooth"></a>`smooth` | `real option` |  |
| <a name="fld-fittransformtargetencoderreg.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-transformtargetencoder"></a>`transformTargetEncoder`

```sml
val transformTargetEncoder : target_encoder -> Tensor.f64 -> Tensor.f64
```

`transformTargetEncoder enc x` maps categorical values in `x` using fitted empirical-Bayes encodings.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-targetencoderparams"></a>`targetEncoderParams`

```sml
val targetEncoderParams : target_encoder -> {categories : Tensor.f64 vector, encodings : Tensor.f64 vector, targetMeans : Tensor.f64, nFeatures : int, nTargets : int}
```

`targetEncoderParams enc` returns fitted `categories`, `encodings`, `targetMeans`, `nFeatures`, and `nTargets`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-targetencoderparams.categories"></a>`categories` | `Tensor.f64 vector` |  |
| <a name="fld-targetencoderparams.encodings"></a>`encodings` | `Tensor.f64 vector` |  |
| <a name="fld-targetencoderparams.targetmeans"></a>`targetMeans` | `Tensor.f64` |  |
| <a name="fld-targetencoderparams.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-targetencoderparams.ntargets"></a>`nTargets` | `int` |  |

### <a name="val-fromtargetencoderspec"></a>`fromTargetEncoderSpec`

```sml
val fromTargetEncoderSpec : {categories : Tensor.f64 vector, encodings : Tensor.f64 vector, targetMeans : Tensor.f64, nFeatures : int, nTargets : int} -> target_encoder
```

`fromTargetEncoderSpec spec` reconstructs a [`target_encoder`](#type-target_encoder) from validated encoding tables.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on inconsistent shapes, unsorted categories, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtargetencoderspec.categories"></a>`categories` | `Tensor.f64 vector` |  |
| <a name="fld-fromtargetencoderspec.encodings"></a>`encodings` | `Tensor.f64 vector` |  |
| <a name="fld-fromtargetencoderspec.targetmeans"></a>`targetMeans` | `Tensor.f64` |  |
| <a name="fld-fromtargetencoderspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-fromtargetencoderspec.ntargets"></a>`nTargets` | `int` |  |

### <a name="val-defaultkbinsconfig"></a>`defaultKBinsConfig`

```sml
val defaultKBinsConfig : {nBins : int, strategy : string, encode : string}
```

Default configuration for [`fitKBinsDiscretizer`](#val-fitkbinsdiscretizer) (`nBins = 5`, `strategy = "quantile"`, `encode = "onehot-dense"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultkbinsconfig.nbins"></a>`nBins` | `int` |  |
| <a name="fld-defaultkbinsconfig.strategy"></a>`strategy` | `string` |  |
| <a name="fld-defaultkbinsconfig.encode"></a>`encode` | `string` |  |

### <a name="val-fitkbinsdiscretizer"></a>`fitKBinsDiscretizer`

```sml
val fitKBinsDiscretizer : {nBins : int, strategy : string, encode : string} -> Tensor.f64 -> kbins_discretizer
```

`fitKBinsDiscretizer cfg x` computes per-feature bin edges via `"uniform"`, `"quantile"`, or `"kmeans"`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitkbinsdiscretizer.nbins"></a>`nBins` | `int` |  |
| <a name="fld-fitkbinsdiscretizer.strategy"></a>`strategy` | `string` |  |
| <a name="fld-fitkbinsdiscretizer.encode"></a>`encode` | `string` |  |

### <a name="val-transformkbinsdiscretizer"></a>`transformKBinsDiscretizer`

```sml
val transformKBinsDiscretizer : kbins_discretizer -> Tensor.f64 -> Tensor.f64
```

`transformKBinsDiscretizer model x` bins `x` into ordinal indices or one-hot dense indicators.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformkbinsdiscretizer"></a>`inverseTransformKBinsDiscretizer`

```sml
val inverseTransformKBinsDiscretizer : kbins_discretizer -> Tensor.f64 -> Tensor.f64
```

`inverseTransformKBinsDiscretizer model x` maps binned representations back to bin-center values.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid bin indices, or non-finite inputs.

### <a name="val-kbinsparams"></a>`kbinsParams`

```sml
val kbinsParams : kbins_discretizer -> {binEdges : Tensor.f64 vector, encode : string, nFeatures : int}
```

`kbinsParams model` returns per-feature `binEdges`, `encode` mode, and `nFeatures`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kbinsparams.binedges"></a>`binEdges` | `Tensor.f64 vector` |  |
| <a name="fld-kbinsparams.encode"></a>`encode` | `string` |  |
| <a name="fld-kbinsparams.nfeatures"></a>`nFeatures` | `int` |  |

### <a name="val-fromkbinsspec"></a>`fromKBinsSpec`

```sml
val fromKBinsSpec : {binEdges : Tensor.f64 vector, encode : string} -> kbins_discretizer
```

`fromKBinsSpec {binEdges, encode}` reconstructs a [`kbins_discretizer`](#type-kbins_discretizer) from validated bin edges.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `encode`, non-increasing edges, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromkbinsspec.binedges"></a>`binEdges` | `Tensor.f64 vector` |  |
| <a name="fld-fromkbinsspec.encode"></a>`encode` | `string` |  |

## Missing-Value Imputers

### <a name="val-fitsimpleimputer"></a>`fitSimpleImputer`

```sml
val fitSimpleImputer : {strategy : impute_strategy} -> Tensor.f64 -> simple_imputer
```

`fitSimpleImputer {strategy} x` computes per-column fill statistics ignoring `NaN` entries.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on all-`NaN` columns (unless [`ImputeConstant`](#con-imputeconstant)), `Inf`, or invalid shapes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitsimpleimputer.strategy"></a>`strategy` | `impute_strategy` |  |

### <a name="val-transformsimpleimputer"></a>`transformSimpleImputer`

```sml
val transformSimpleImputer : simple_imputer -> Tensor.f64 -> Tensor.f64
```

`transformSimpleImputer model x` replaces `NaN` entries in `x` with fitted column statistics.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, `Inf`, or invalid shapes.

### <a name="val-simpleimputerstats"></a>`simpleImputerStats`

```sml
val simpleImputerStats : simple_imputer -> {statistics : Tensor.f64, nFeatures : int}
```

`simpleImputerStats model` returns per-feature fill `statistics` and `nFeatures`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simpleimputerstats.statistics"></a>`statistics` | `Tensor.f64` |  |
| <a name="fld-simpleimputerstats.nfeatures"></a>`nFeatures` | `int` |  |

### <a name="val-fromsimpleimputerspec"></a>`fromSimpleImputerSpec`

```sml
val fromSimpleImputerSpec : {statistics : Tensor.f64} -> simple_imputer
```

`fromSimpleImputerSpec {statistics}` reconstructs a [`simple_imputer`](#type-simple_imputer) from validated fill values.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty `statistics`, invalid shape, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsimpleimputerspec.statistics"></a>`statistics` | `Tensor.f64` |  |

### <a name="val-defaultknnimputerconfig"></a>`defaultKnnImputerConfig`

```sml
val defaultKnnImputerConfig : {nNeighbors : int, weights : MlNeighbors.weight_mode}
```

Default configuration for [`fitKnnImputer`](#val-fitknnimputer) (`nNeighbors = 5`, `UniformWeights`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultknnimputerconfig.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-defaultknnimputerconfig.weights"></a>`weights` | `MlNeighbors.weight_mode` |  |

### <a name="val-fitknnimputer"></a>`fitKnnImputer`

```sml
val fitKnnImputer : {nNeighbors : int, weights : MlNeighbors.weight_mode} -> Tensor.f64 -> knn_imputer
```

`fitKnnImputer cfg x` stores training observations (allowing `NaN`) for nan-Euclidean k-NN imputation.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nNeighbors`, all-`NaN` columns, `Inf`, or empty data.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitknnimputer.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-fitknnimputer.weights"></a>`weights` | `MlNeighbors.weight_mode` |  |

### <a name="val-transformknnimputer"></a>`transformKnnImputer`

```sml
val transformKnnImputer : knn_imputer -> Tensor.f64 -> Tensor.f64
```

`transformKnnImputer model x` imputes `NaN` entries in `x` from `nNeighbors` valid training neighbors.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, `Inf`, or invalid shapes.

### <a name="val-defaultiterativeimputerconfig"></a>`defaultIterativeImputerConfig`

```sml
val defaultIterativeImputerConfig : {maxIter : int, tol : real, initialStrategy : impute_strategy, alpha : real}
```

Default configuration for [`fitIterativeImputer`](#val-fititerativeimputer) (`maxIter = 10`, `tol = 1e~3`, [`ImputeMean`](#con-imputemean), `alpha = 1e~3`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultiterativeimputerconfig.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-defaultiterativeimputerconfig.tol"></a>`tol` | `real` |  |
| <a name="fld-defaultiterativeimputerconfig.initialstrategy"></a>`initialStrategy` | `impute_strategy` |  |
| <a name="fld-defaultiterativeimputerconfig.alpha"></a>`alpha` | `real` |  |

### <a name="val-fititerativeimputer"></a>`fitIterativeImputer`

```sml
val fitIterativeImputer : {maxIter : int, tol : real, initialStrategy : impute_strategy, alpha : real} -> Tensor.f64 -> iterative_imputer
```

`fitIterativeImputer cfg x` fits chained Ridge regression rounds (MICE) over missing columns of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, all-`NaN` columns, `Inf`, or empty data.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fititerativeimputer.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fititerativeimputer.tol"></a>`tol` | `real` |  |
| <a name="fld-fititerativeimputer.initialstrategy"></a>`initialStrategy` | `impute_strategy` |  |
| <a name="fld-fititerativeimputer.alpha"></a>`alpha` | `real` |  |

### <a name="val-transformiterativeimputer"></a>`transformIterativeImputer`

```sml
val transformIterativeImputer : iterative_imputer -> Tensor.f64 -> Tensor.f64
```

`transformIterativeImputer model x` applies the fitted chained Ridge sequence to impute `NaN` in `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, `Inf`, or invalid shapes.

## MlPipe Adapters

### <a name="val-asstandardscaler"></a>`asStandardScaler`

```sml
val asStandardScaler : {withMean : bool, withStd : bool} -> MlPipe.transformer_spec
```

`asStandardScaler cfg` wraps `StandardScaler` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asstandardscaler.withmean"></a>`withMean` | `bool` |  |
| <a name="fld-asstandardscaler.withstd"></a>`withStd` | `bool` |  |

### <a name="val-asminmaxscaler"></a>`asMinMaxScaler`

```sml
val asMinMaxScaler : {featureRange : real * real} -> MlPipe.transformer_spec
```

`asMinMaxScaler cfg` wraps `MinMaxScaler` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asminmaxscaler.featurerange"></a>`featureRange` | `real * real` |  |

### <a name="val-asrobustscaler"></a>`asRobustScaler`

```sml
val asRobustScaler : {withCentering : bool, withScaling : bool, quantileRange : real * real} -> MlPipe.transformer_spec
```

`asRobustScaler cfg` wraps `RobustScaler` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asrobustscaler.withcentering"></a>`withCentering` | `bool` |  |
| <a name="fld-asrobustscaler.withscaling"></a>`withScaling` | `bool` |  |
| <a name="fld-asrobustscaler.quantilerange"></a>`quantileRange` | `real * real` |  |

### <a name="val-asmaxabsscaler"></a>`asMaxAbsScaler`

```sml
val asMaxAbsScaler : unit -> MlPipe.transformer_spec
```

`asMaxAbsScaler ()` wraps dense `MaxAbsScaler` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-asnormalizer"></a>`asNormalizer`

```sml
val asNormalizer : norm_type -> MlPipe.transformer_spec
```

`asNormalizer norm` wraps dense `Normalizer` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-asquantiletransformer"></a>`asQuantileTransformer`

```sml
val asQuantileTransformer : {nQuantiles : int, outputDistribution : string, seed : Word64.word} -> MlPipe.transformer_spec
```

`asQuantileTransformer cfg` wraps `QuantileTransformer` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asquantiletransformer.nquantiles"></a>`nQuantiles` | `int` |  |
| <a name="fld-asquantiletransformer.outputdistribution"></a>`outputDistribution` | `string` |  |
| <a name="fld-asquantiletransformer.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-aspowertransformer"></a>`asPowerTransformer`

```sml
val asPowerTransformer : {method : power_method, standardize : bool} -> MlPipe.transformer_spec
```

`asPowerTransformer cfg` wraps `PowerTransformer` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aspowertransformer.method"></a>`method` | `power_method` |  |
| <a name="fld-aspowertransformer.standardize"></a>`standardize` | `bool` |  |

### <a name="val-asbinarizer"></a>`asBinarizer`

```sml
val asBinarizer : {threshold : real} -> MlPipe.transformer_spec
```

`asBinarizer cfg` wraps dense `Binarizer` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asbinarizer.threshold"></a>`threshold` | `real` |  |

### <a name="val-aspolynomialfeatures"></a>`asPolynomialFeatures`

```sml
val asPolynomialFeatures : {degree : int, interactionOnly : bool, includeBias : bool} -> MlPipe.transformer_spec
```

`asPolynomialFeatures cfg` wraps `PolynomialFeatures` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aspolynomialfeatures.degree"></a>`degree` | `int` |  |
| <a name="fld-aspolynomialfeatures.interactiononly"></a>`interactionOnly` | `bool` |  |
| <a name="fld-aspolynomialfeatures.includebias"></a>`includeBias` | `bool` |  |

### <a name="val-assplinetransformer"></a>`asSplineTransformer`

```sml
val asSplineTransformer : {nKnots : int, degree : int, knots : string, extrapolation : string} -> MlPipe.transformer_spec
```

`asSplineTransformer cfg` wraps `SplineTransformer` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assplinetransformer.nknots"></a>`nKnots` | `int` |  |
| <a name="fld-assplinetransformer.degree"></a>`degree` | `int` |  |
| <a name="fld-assplinetransformer.knots"></a>`knots` | `string` |  |
| <a name="fld-assplinetransformer.extrapolation"></a>`extrapolation` | `string` |  |

### <a name="val-asonehotencoder"></a>`asOneHotEncoder`

```sml
val asOneHotEncoder : {handleUnknown : string} -> MlPipe.transformer_spec
```

`asOneHotEncoder cfg` wraps dense `OneHotEncoder` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asonehotencoder.handleunknown"></a>`handleUnknown` | `string` |  |

### <a name="val-asordinalencoder"></a>`asOrdinalEncoder`

```sml
val asOrdinalEncoder : {handleUnknown : string, unknownValue : real option} -> MlPipe.transformer_spec
```

`asOrdinalEncoder cfg` wraps `OrdinalEncoder` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asordinalencoder.handleunknown"></a>`handleUnknown` | `string` |  |
| <a name="fld-asordinalencoder.unknownvalue"></a>`unknownValue` | `real option` |  |

### <a name="val-astargetencoderclass"></a>`asTargetEncoderClass`

```sml
val asTargetEncoderClass : {cv : int, smooth : real option, seed : Word64.word} -> MlPipe.transformer_spec
```

`asTargetEncoderClass cfg` wraps classification `TargetEncoder` (using cross-fitted `fitTransform`) as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-astargetencoderclass.cv"></a>`cv` | `int` |  |
| <a name="fld-astargetencoderclass.smooth"></a>`smooth` | `real option` |  |
| <a name="fld-astargetencoderclass.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-astargetencoderreg"></a>`asTargetEncoderReg`

```sml
val asTargetEncoderReg : {cv : int, smooth : real option, seed : Word64.word} -> MlPipe.transformer_spec
```

`asTargetEncoderReg cfg` wraps regression `TargetEncoder` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-astargetencoderreg.cv"></a>`cv` | `int` |  |
| <a name="fld-astargetencoderreg.smooth"></a>`smooth` | `real option` |  |
| <a name="fld-astargetencoderreg.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-askbinsdiscretizer"></a>`asKBinsDiscretizer`

```sml
val asKBinsDiscretizer : {nBins : int, strategy : string, encode : string} -> MlPipe.transformer_spec
```

`asKBinsDiscretizer cfg` wraps `KBinsDiscretizer` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-askbinsdiscretizer.nbins"></a>`nBins` | `int` |  |
| <a name="fld-askbinsdiscretizer.strategy"></a>`strategy` | `string` |  |
| <a name="fld-askbinsdiscretizer.encode"></a>`encode` | `string` |  |

### <a name="val-assimpleimputer"></a>`asSimpleImputer`

```sml
val asSimpleImputer : {strategy : impute_strategy} -> MlPipe.transformer_spec
```

`asSimpleImputer cfg` wraps `SimpleImputer` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assimpleimputer.strategy"></a>`strategy` | `impute_strategy` |  |

### <a name="val-asknnimputer"></a>`asKnnImputer`

```sml
val asKnnImputer : {nNeighbors : int, weights : MlNeighbors.weight_mode} -> MlPipe.transformer_spec
```

`asKnnImputer cfg` wraps `KnnImputer` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asknnimputer.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-asknnimputer.weights"></a>`weights` | `MlNeighbors.weight_mode` |  |

### <a name="val-asiterativeimputer"></a>`asIterativeImputer`

```sml
val asIterativeImputer : {maxIter : int, tol : real, initialStrategy : impute_strategy, alpha : real} -> MlPipe.transformer_spec
```

`asIterativeImputer cfg` wraps `IterativeImputer` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asiterativeimputer.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-asiterativeimputer.tol"></a>`tol` | `real` |  |
| <a name="fld-asiterativeimputer.initialstrategy"></a>`initialStrategy` | `impute_strategy` |  |
| <a name="fld-asiterativeimputer.alpha"></a>`alpha` | `real` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_preproc\_sig.sml; do not edit.</sub>
