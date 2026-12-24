# structure MlLinear

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlLinear**

|  |  |
| --- | --- |
| Signature | [`ML_LINEAR`](../sig/ML_LINEAR.md) |
| Status | required |
| Members | 109 |
| Tests | not listed |
| Source | [lib/ml/ml\_linear.sml](../../../../lib/ml/ml_linear.sml) |

## Synopsis

```sml
structure MlLinear :> ML_LINEAR
```

Linear models for regression and classification, coordinate-descent sparse
regularization paths, discriminant analysis, online SGD learners, and Naive
Bayes classifiers with dense and sparse CSR support.

## Members

What each means is on [`ML_LINEAR`](../sig/ML_LINEAR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`huber_model`](../sig/ML_LINEAR.md#type-huber_model) | *a type of its own* |
| type | [`kernel_ridge_model`](../sig/ML_LINEAR.md#type-kernel_ridge_model) | *a type of its own* |
| type | [`lasso_model`](../sig/ML_LINEAR.md#type-lasso_model) | *a type of its own* |
| type | [`lda_model`](../sig/ML_LINEAR.md#type-lda_model) | *a type of its own* |
| datatype | [`lda_solver`](../sig/ML_LINEAR.md#type-lda_solver) | `LdaSvd` &#124; `LdaLsqr` |
| type | [`linear_reg_model`](../sig/ML_LINEAR.md#type-linear_reg_model) | *a type of its own* |
| type | [`logistic_config`](../sig/ML_LINEAR.md#type-logistic_config) | `{c : real, fitIntercept : bool, maxIter : int, penalty : penalty, tol : real}` |
| type | [`logistic_model`](../sig/ML_LINEAR.md#type-logistic_model) | *a type of its own* |
| type | [`nb_model`](../sig/ML_LINEAR.md#type-nb_model) | *a type of its own* |
| type | [`passive_aggressive_model`](../sig/ML_LINEAR.md#type-passive_aggressive_model) | *a type of its own* |
| datatype | [`penalty`](../sig/ML_LINEAR.md#type-penalty) | `PenaltyNone` &#124; `PenaltyL2` &#124; `PenaltyL1` &#124; `PenaltyElasticNet` |
| type | [`qda_model`](../sig/ML_LINEAR.md#type-qda_model) | *a type of its own* |
| type | [`quantile_model`](../sig/ML_LINEAR.md#type-quantile_model) | *a type of its own* |
| type | [`ransac_model`](../sig/ML_LINEAR.md#type-ransac_model) | *a type of its own* |
| type | [`ridge_classifier_model`](../sig/ML_LINEAR.md#type-ridge_classifier_model) | *a type of its own* |
| type | [`ridge_model`](../sig/ML_LINEAR.md#type-ridge_model) | *a type of its own* |
| type | [`sgd_classifier_model`](../sig/ML_LINEAR.md#type-sgd_classifier_model) | *a type of its own* |
| type | [`sgd_config`](../sig/ML_LINEAR.md#type-sgd_config) | `{alpha : real, eta0 : real, fitIntercept : bool, learningRate : string, loss : sgd_loss, maxIter : int, penalty : penalty, seed : Word64.word, tol : real}` |
| datatype | [`sgd_loss`](../sig/ML_LINEAR.md#type-sgd_loss) | `SgdHinge` &#124; `SgdLogLoss` &#124; `SgdModifiedHuber` &#124; `SgdSquaredError` &#124; `SgdHuber` |
| type | [`sgd_regressor_model`](../sig/ML_LINEAR.md#type-sgd_regressor_model) | *a type of its own* |
| val | [`asBernoulliNb`](../sig/ML_LINEAR.md#val-asbernoullinb) | `{alpha : real, binarize : real option, fitPrior : bool} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asComplementNb`](../sig/ML_LINEAR.md#val-ascomplementnb) | `{alpha : real, fitPrior : bool, norm : bool} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asElasticNet`](../sig/ML_LINEAR.md#val-aselasticnet) | `{alpha : real, fitIntercept : bool, l1Ratio : real, maxIter : int, positive : bool, tol : real} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asGaussianNb`](../sig/ML_LINEAR.md#val-asgaussiannb) | `{varSmoothing : real} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asHuber`](../sig/ML_LINEAR.md#val-ashuber) | `{alpha : real, epsilon : real, fitIntercept : bool, maxIter : int, tol : real} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asLasso`](../sig/ML_LINEAR.md#val-aslasso) | `{alpha : real, fitIntercept : bool, maxIter : int, positive : bool, tol : real} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asLda`](../sig/ML_LINEAR.md#val-aslda) | `{nComponents : int option, solver : lda_solver, tol : real} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asLinearRegression`](../sig/ML_LINEAR.md#val-aslinearregression) | `{fitIntercept : bool} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asLogistic`](../sig/ML_LINEAR.md#val-aslogistic) | `logistic_config -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asMultinomialNb`](../sig/ML_LINEAR.md#val-asmultinomialnb) | `{alpha : real, fitPrior : bool} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asQda`](../sig/ML_LINEAR.md#val-asqda) | `{regParam : real, tol : real} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asRidge`](../sig/ML_LINEAR.md#val-asridge) | `{alpha : real, fitIntercept : bool, maxIter : int, tol : real} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asRidgeClassifier`](../sig/ML_LINEAR.md#val-asridgeclassifier) | `{alpha : real, fitIntercept : bool} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asSgdClassifier`](../sig/ML_LINEAR.md#val-assgdclassifier) | `sgd_config -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asSgdRegressor`](../sig/ML_LINEAR.md#val-assgdregressor) | `sgd_config -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`decisionFunctionLogistic`](../sig/ML_LINEAR.md#val-decisionfunctionlogistic) | `logistic_model -> MlMatrix.design -> real Tensor.t` |
| val | [`decisionFunctionRidgeClassifier`](../sig/ML_LINEAR.md#val-decisionfunctionridgeclassifier) | `ridge_classifier_model -> MlMatrix.design -> real Tensor.t` |
| val | [`decisionFunctionSgdClassifier`](../sig/ML_LINEAR.md#val-decisionfunctionsgdclassifier) | `sgd_classifier_model -> MlMatrix.design -> real Tensor.t` |
| val | [`defaultLogisticConfig`](../sig/ML_LINEAR.md#val-defaultlogisticconfig) | `logistic_config` |
| val | [`defaultSgdConfig`](../sig/ML_LINEAR.md#val-defaultsgdconfig) | `sgd_config` |
| val | [`enetPath`](../sig/ML_LINEAR.md#val-enetpath) | `{alphas : real list option, eps : real, l1Ratio : real, maxIter : int, nAlphas : int, tol : real} -> real Tensor.t * real Tensor.t -> {alphas : real Tensor.t, coefs : real Tensor.t}` |
| val | [`fitBernoulliNb`](../sig/ML_LINEAR.md#val-fitbernoullinb) | `{alpha : real, binarize : real option, fitPrior : bool} -> MlMatrix.design * Int64.int Tensor.t -> nb_model` |
| val | [`fitComplementNb`](../sig/ML_LINEAR.md#val-fitcomplementnb) | `{alpha : real, fitPrior : bool, norm : bool} -> MlMatrix.design * Int64.int Tensor.t -> nb_model` |
| val | [`fitElasticNet`](../sig/ML_LINEAR.md#val-fitelasticnet) | `{alpha : real, fitIntercept : bool, l1Ratio : real, maxIter : int, positive : bool, tol : real} -> real Tensor.t * real Tensor.t -> lasso_model` |
| val | [`fitGaussianNb`](../sig/ML_LINEAR.md#val-fitgaussiannb) | `{varSmoothing : real} -> real Tensor.t * Int64.int Tensor.t -> nb_model` |
| val | [`fitHuber`](../sig/ML_LINEAR.md#val-fithuber) | `{alpha : real, epsilon : real, fitIntercept : bool, maxIter : int, tol : real} -> real Tensor.t * real Tensor.t -> huber_model` |
| val | [`fitKernelRidge`](../sig/ML_LINEAR.md#val-fitkernelridge) | `{alpha : real, coef0 : real, degree : int, gamma : real option, kernel : string} -> real Tensor.t * real Tensor.t -> kernel_ridge_model` |
| val | [`fitLars`](../sig/ML_LINEAR.md#val-fitlars) | `{fitIntercept : bool, nNonZeroCoefs : int option} -> real Tensor.t * real Tensor.t -> lasso_model` |
| val | [`fitLasso`](../sig/ML_LINEAR.md#val-fitlasso) | `{alpha : real, fitIntercept : bool, maxIter : int, positive : bool, tol : real} -> real Tensor.t * real Tensor.t -> lasso_model` |
| val | [`fitLda`](../sig/ML_LINEAR.md#val-fitlda) | `{nComponents : int option, solver : lda_solver, tol : real} -> real Tensor.t * Int64.int Tensor.t -> lda_model` |
| val | [`fitLinearRegression`](../sig/ML_LINEAR.md#val-fitlinearregression) | `{fitIntercept : bool} -> real Tensor.t * real Tensor.t -> linear_reg_model` |
| val | [`fitLogistic`](../sig/ML_LINEAR.md#val-fitlogistic) | `logistic_config -> MlMatrix.design * Int64.int Tensor.t -> logistic_model` |
| val | [`fitMultinomialNb`](../sig/ML_LINEAR.md#val-fitmultinomialnb) | `{alpha : real, fitPrior : bool} -> MlMatrix.design * Int64.int Tensor.t -> nb_model` |
| val | [`fitPassiveAggressiveClassifier`](../sig/ML_LINEAR.md#val-fitpassiveaggressiveclassifier) | `{c : real, fitIntercept : bool, loss : string, maxIter : int, seed : Word64.word, tol : real} -> MlMatrix.design * Int64.int Tensor.t -> passive_aggressive_model` |
| val | [`fitPerceptron`](../sig/ML_LINEAR.md#val-fitperceptron) | `{alpha : real, fitIntercept : bool, maxIter : int, seed : Word64.word, tol : real} -> MlMatrix.design * Int64.int Tensor.t -> sgd_classifier_model` |
| val | [`fitQda`](../sig/ML_LINEAR.md#val-fitqda) | `{regParam : real, tol : real} -> real Tensor.t * Int64.int Tensor.t -> qda_model` |
| val | [`fitQuantile`](../sig/ML_LINEAR.md#val-fitquantile) | `{alpha : real, fitIntercept : bool, maxIter : int, quantile : real, tol : real} -> real Tensor.t * real Tensor.t -> quantile_model` |
| val | [`fitRansac`](../sig/ML_LINEAR.md#val-fitransac) | `{maxTrials : int, minSamples : int option, residualThreshold : real option, seed : Word64.word} -> real Tensor.t * real Tensor.t -> ransac_model` |
| val | [`fitRidge`](../sig/ML_LINEAR.md#val-fitridge) | `{alpha : real, fitIntercept : bool, maxIter : int, tol : real} -> MlMatrix.design * real Tensor.t -> ridge_model` |
| val | [`fitRidgeClassifier`](../sig/ML_LINEAR.md#val-fitridgeclassifier) | `{alpha : real, fitIntercept : bool} -> MlMatrix.design * Int64.int Tensor.t -> ridge_classifier_model` |
| val | [`fitRidgeCv`](../sig/ML_LINEAR.md#val-fitridgecv) | `{alphas : real list, fitIntercept : bool} -> real Tensor.t * real Tensor.t -> {bestAlpha : real, cvScores : real list, model : ridge_model}` |
| val | [`fitSgdClassifier`](../sig/ML_LINEAR.md#val-fitsgdclassifier) | `sgd_config -> MlMatrix.design * Int64.int Tensor.t -> sgd_classifier_model` |
| val | [`fitSgdRegressor`](../sig/ML_LINEAR.md#val-fitsgdregressor) | `sgd_config -> MlMatrix.design * real Tensor.t -> sgd_regressor_model` |
| val | [`fromHuberSpec`](../sig/ML_LINEAR.md#val-fromhuberspec) | `{coef : real Tensor.t, intercept : real, scale : real} -> huber_model` |
| val | [`fromLassoSpec`](../sig/ML_LINEAR.md#val-fromlassospec) | `{coef : real Tensor.t, dualGap : real, intercept : real Tensor.t, nIter : int} -> lasso_model` |
| val | [`fromLinearRegSpec`](../sig/ML_LINEAR.md#val-fromlinearregspec) | `{coef : real Tensor.t, intercept : real Tensor.t} -> linear_reg_model` |
| val | [`fromLogisticSpec`](../sig/ML_LINEAR.md#val-fromlogisticspec) | `{classes : Int64.int Tensor.t, coef : real Tensor.t, intercept : real Tensor.t} -> logistic_model` |
| val | [`fromNbSpec`](../sig/ML_LINEAR.md#val-fromnbspec) | `{classes : Int64.int Tensor.t, extra : real Tensor.t option, featureStats : real Tensor.t, kind : string, logPriors : real Tensor.t} -> nb_model` |
| val | [`fromQuantileRegSpec`](../sig/ML_LINEAR.md#val-fromquantileregspec) | `{coef : real Tensor.t, intercept : real} -> quantile_model` |
| val | [`fromRidgeClassifierSpec`](../sig/ML_LINEAR.md#val-fromridgeclassifierspec) | `{alpha : real, classes : Int64.int Tensor.t, coef : real Tensor.t, intercept : real Tensor.t} -> ridge_classifier_model` |
| val | [`fromRidgeSpec`](../sig/ML_LINEAR.md#val-fromridgespec) | `{alpha : real, coef : real Tensor.t, intercept : real Tensor.t} -> ridge_model` |
| val | [`fromSgdClassifierSpec`](../sig/ML_LINEAR.md#val-fromsgdclassifierspec) | `{classes : Int64.int Tensor.t, coef : real Tensor.t, intercept : real Tensor.t} -> sgd_classifier_model` |
| val | [`fromSgdRegressorSpec`](../sig/ML_LINEAR.md#val-fromsgdregressorspec) | `{coef : real Tensor.t, intercept : real} -> sgd_regressor_model` |
| val | [`huberParams`](../sig/ML_LINEAR.md#val-huberparams) | `huber_model -> {coef : real Tensor.t, intercept : real, scale : real}` |
| val | [`lassoParams`](../sig/ML_LINEAR.md#val-lassoparams) | `lasso_model -> {coef : real Tensor.t, dualGap : real, intercept : real Tensor.t, nIter : int}` |
| val | [`lassoPath`](../sig/ML_LINEAR.md#val-lassopath) | `{alphas : real list option, eps : real, maxIter : int, nAlphas : int, tol : real} -> real Tensor.t * real Tensor.t -> {alphas : real Tensor.t, coefs : real Tensor.t}` |
| val | [`linearRegParams`](../sig/ML_LINEAR.md#val-linearregparams) | `linear_reg_model -> {coef : real Tensor.t, intercept : real Tensor.t}` |
| val | [`logisticParams`](../sig/ML_LINEAR.md#val-logisticparams) | `logistic_model -> {classes : Int64.int Tensor.t, coef : real Tensor.t, intercept : real Tensor.t, nIter : int}` |
| val | [`nbInfo`](../sig/ML_LINEAR.md#val-nbinfo) | `nb_model -> {classes : Int64.int Tensor.t, extra : real Tensor.t option, featureStats : real Tensor.t, kind : string, logPriors : real Tensor.t}` |
| val | [`partialFitGaussianNb`](../sig/ML_LINEAR.md#val-partialfitgaussiannb) | `{varSmoothing : real} -> nb_model option -> {classes : Int64.int Tensor.t option, x : real Tensor.t, y : Int64.int Tensor.t} -> nb_model` |
| val | [`partialFitSgdClassifier`](../sig/ML_LINEAR.md#val-partialfitsgdclassifier) | `sgd_config -> sgd_classifier_model option -> {classes : Int64.int Tensor.t option, x : MlMatrix.design, y : Int64.int Tensor.t} -> sgd_classifier_model` |
| val | [`partialFitSgdRegressor`](../sig/ML_LINEAR.md#val-partialfitsgdregressor) | `sgd_config -> sgd_regressor_model option -> MlMatrix.design * real Tensor.t -> sgd_regressor_model` |
| val | [`predictHuber`](../sig/ML_LINEAR.md#val-predicthuber) | `huber_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictKernelRidge`](../sig/ML_LINEAR.md#val-predictkernelridge) | `kernel_ridge_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictLasso`](../sig/ML_LINEAR.md#val-predictlasso) | `lasso_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictLda`](../sig/ML_LINEAR.md#val-predictlda) | `lda_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictLinearRegression`](../sig/ML_LINEAR.md#val-predictlinearregression) | `linear_reg_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictLogProbaNb`](../sig/ML_LINEAR.md#val-predictlogprobanb) | `nb_model -> MlMatrix.design -> real Tensor.t` |
| val | [`predictLogistic`](../sig/ML_LINEAR.md#val-predictlogistic) | `logistic_model -> MlMatrix.design -> Int64.int Tensor.t` |
| val | [`predictNb`](../sig/ML_LINEAR.md#val-predictnb) | `nb_model -> MlMatrix.design -> Int64.int Tensor.t` |
| val | [`predictPassiveAggressive`](../sig/ML_LINEAR.md#val-predictpassiveaggressive) | `passive_aggressive_model -> MlMatrix.design -> Int64.int Tensor.t` |
| val | [`predictProbaLda`](../sig/ML_LINEAR.md#val-predictprobalda) | `lda_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictProbaLogistic`](../sig/ML_LINEAR.md#val-predictprobalogistic) | `logistic_model -> MlMatrix.design -> real Tensor.t` |
| val | [`predictProbaNb`](../sig/ML_LINEAR.md#val-predictprobanb) | `nb_model -> MlMatrix.design -> real Tensor.t` |
| val | [`predictProbaQda`](../sig/ML_LINEAR.md#val-predictprobaqda) | `qda_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictQda`](../sig/ML_LINEAR.md#val-predictqda) | `qda_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictQuantile`](../sig/ML_LINEAR.md#val-predictquantile) | `quantile_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictRansac`](../sig/ML_LINEAR.md#val-predictransac) | `ransac_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictRidge`](../sig/ML_LINEAR.md#val-predictridge) | `ridge_model -> MlMatrix.design -> real Tensor.t` |
| val | [`predictRidgeClassifier`](../sig/ML_LINEAR.md#val-predictridgeclassifier) | `ridge_classifier_model -> MlMatrix.design -> Int64.int Tensor.t` |
| val | [`predictSgdClassifier`](../sig/ML_LINEAR.md#val-predictsgdclassifier) | `sgd_classifier_model -> MlMatrix.design -> Int64.int Tensor.t` |
| val | [`predictSgdRegressor`](../sig/ML_LINEAR.md#val-predictsgdregressor) | `sgd_regressor_model -> MlMatrix.design -> real Tensor.t` |
| val | [`quantileRegParams`](../sig/ML_LINEAR.md#val-quantileregparams) | `quantile_model -> {coef : real Tensor.t, intercept : real}` |
| val | [`ransacInliers`](../sig/ML_LINEAR.md#val-ransacinliers) | `ransac_model -> bool Tensor.t` |
| val | [`ridgeClassifierParams`](../sig/ML_LINEAR.md#val-ridgeclassifierparams) | `ridge_classifier_model -> {alpha : real, classes : Int64.int Tensor.t, coef : real Tensor.t, intercept : real Tensor.t}` |
| val | [`ridgeParams`](../sig/ML_LINEAR.md#val-ridgeparams) | `ridge_model -> {alpha : real, coef : real Tensor.t, intercept : real Tensor.t}` |
| val | [`sgdClassifierParams`](../sig/ML_LINEAR.md#val-sgdclassifierparams) | `sgd_classifier_model -> {classes : Int64.int Tensor.t, coef : real Tensor.t, intercept : real Tensor.t}` |
| val | [`sgdRegressorParams`](../sig/ML_LINEAR.md#val-sgdregressorparams) | `sgd_regressor_model -> {coef : real Tensor.t, intercept : real}` |
| val | [`transformLda`](../sig/ML_LINEAR.md#val-transformlda) | `lda_model -> real Tensor.t -> real Tensor.t` |

---

<sub>Generated by runedoc from lib/ml/ml\_linear.sml; do not edit.</sub>
