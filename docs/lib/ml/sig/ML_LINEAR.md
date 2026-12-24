# signature ML_LINEAR

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_LINEAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 109 of 109 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_linear\_sig.sml](../../../../lib/ml/ml_linear_sig.sml) |

## Synopsis

```sml
signature ML_LINEAR
structure MlLinear :> ML_LINEAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlLinear`](../str/MlLinear.md) | Linear models for regression and classification, coordinate-descent sparse regularization paths, discriminant analysis, online SGD learners, and Naive Bayes classifiers with dense and sparse CSR support. | [lib/ml/ml\_linear.sml](../../../../lib/ml/ml_linear.sml) |

Linear models for regression and classification, coordinate-descent sparse
regularization paths, discriminant analysis, online SGD learners, and Naive
Bayes classifiers with dense and sparse CSR support.

External equivalents: scikit-learn sklearn.linear\_model,
sklearn.discriminant\_analysis, sklearn.naive\_bayes, sklearn.kernel\_ridge,
`LIBLINEAR`, R `glmnet`/`MASS::lda`, Julia MLJLinearModels.jl.

## Contents

[Configuration Types &amp; Abstract Models](#configuration-types--abstract-models) &middot;
[Ordinary Least Squares &amp; Ridge Regression](#ordinary-least-squares--ridge-regression) &middot;
[Sparse Regularization: Lasso, ElasticNet, Paths &amp; LARS](#sparse-regularization-lasso-elasticnet-paths--lars) &middot;
[Logistic Regression &amp; Ridge Classifier](#logistic-regression--ridge-classifier) &middot;
[Robust &amp; Kernel Linear Regression](#robust--kernel-linear-regression) &middot;
[Online Stochastic Gradient, Perceptron &amp; Passive-Aggressive](#online-stochastic-gradient-perceptron--passive-aggressive) &middot;
[Linear &amp; Quadratic Discriminant Analysis](#linear--quadratic-discriminant-analysis) &middot;
[Naive Bayes Classifiers](#naive-bayes-classifiers) &middot;
[MlPipe Adapters](#mlpipe-adapters)

## Interface

<pre>
signature ML_LINEAR =
sig
  datatype <a href="#type-penalty">penalty</a> =
      <a href="#con-penaltynone">PenaltyNone</a>
    | <a href="#con-penaltyl2">PenaltyL2</a>
    | <a href="#con-penaltyl1">PenaltyL1</a>
    | <a href="#con-penaltyelasticnet">PenaltyElasticNet</a> of real
  datatype <a href="#type-sgd_loss">sgd_loss</a> =
      <a href="#con-sgdhinge">SgdHinge</a>
    | <a href="#con-sgdlogloss">SgdLogLoss</a>
    | <a href="#con-sgdmodifiedhuber">SgdModifiedHuber</a>
    | <a href="#con-sgdsquarederror">SgdSquaredError</a>
    | <a href="#con-sgdhuber">SgdHuber</a> of real
  datatype <a href="#type-lda_solver">lda_solver</a> =
      <a href="#con-ldasvd">LdaSvd</a>
    | <a href="#con-ldalsqr">LdaLsqr</a> of real option
  type <a href="#type-linear_reg_model">linear_reg_model</a>
  type <a href="#type-ridge_model">ridge_model</a>
  type <a href="#type-lasso_model">lasso_model</a>
  type <a href="#type-logistic_model">logistic_model</a>
  type <a href="#type-ridge_classifier_model">ridge_classifier_model</a>
  type <a href="#type-huber_model">huber_model</a>
  type <a href="#type-quantile_model">quantile_model</a>
  type <a href="#type-ransac_model">ransac_model</a>
  type <a href="#type-kernel_ridge_model">kernel_ridge_model</a>
  type <a href="#type-sgd_classifier_model">sgd_classifier_model</a>
  type <a href="#type-sgd_regressor_model">sgd_regressor_model</a>
  type <a href="#type-passive_aggressive_model">passive_aggressive_model</a>
  type <a href="#type-lda_model">lda_model</a>
  type <a href="#type-qda_model">qda_model</a>
  type <a href="#type-nb_model">nb_model</a>
  type <a href="#type-logistic_config">logistic_config</a> = {
    <a href="#fld-logistic_config.penalty">penalty</a> : penalty,
    <a href="#fld-logistic_config.c">c</a> : real,
    <a href="#fld-logistic_config.fitintercept">fitIntercept</a> : bool,
    <a href="#fld-logistic_config.tol">tol</a> : real,
    <a href="#fld-logistic_config.maxiter">maxIter</a> : int
  }
  type <a href="#type-sgd_config">sgd_config</a> = {
    <a href="#fld-sgd_config.loss">loss</a> : sgd_loss,
    <a href="#fld-sgd_config.penalty">penalty</a> : penalty,
    <a href="#fld-sgd_config.alpha">alpha</a> : real,
    <a href="#fld-sgd_config.eta0">eta0</a> : real,
    <a href="#fld-sgd_config.learningrate">learningRate</a> : string,
    <a href="#fld-sgd_config.fitintercept">fitIntercept</a> : bool,
    <a href="#fld-sgd_config.maxiter">maxIter</a> : int,
    <a href="#fld-sgd_config.tol">tol</a> : real,
    <a href="#fld-sgd_config.seed">seed</a> : Word64.word
  }
  val <a href="#val-fitlinearregression">fitLinearRegression</a> : {<a href="#fld-fitlinearregression.fitintercept">fitIntercept</a> : bool} -&gt; Tensor.f64 * Tensor.f64 -&gt; linear_reg_model
  val <a href="#val-predictlinearregression">predictLinearRegression</a> : linear_reg_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-linearregparams">linearRegParams</a> : linear_reg_model -&gt; {<a href="#fld-linearregparams.coef">coef</a> : Tensor.f64, <a href="#fld-linearregparams.intercept">intercept</a> : Tensor.f64}
  val <a href="#val-fromlinearregspec">fromLinearRegSpec</a> : {<a href="#fld-fromlinearregspec.coef">coef</a> : Tensor.f64, <a href="#fld-fromlinearregspec.intercept">intercept</a> : Tensor.f64} -&gt; linear_reg_model
  val <a href="#val-fitridge">fitRidge</a> : {<a href="#fld-fitridge.alpha">alpha</a> : real, <a href="#fld-fitridge.fitintercept">fitIntercept</a> : bool, <a href="#fld-fitridge.tol">tol</a> : real, <a href="#fld-fitridge.maxiter">maxIter</a> : int} -&gt; MlMatrix.design * Tensor.f64 -&gt; ridge_model
  val <a href="#val-fitridgecv">fitRidgeCv</a> : {<a href="#fld-fitridgecv.alphas">alphas</a> : real list, <a href="#fld-fitridgecv.fitintercept">fitIntercept</a> : bool} -&gt; Tensor.f64 * Tensor.f64 -&gt; {model : ridge_model, bestAlpha : real, cvScores : real list}
  val <a href="#val-predictridge">predictRidge</a> : ridge_model -&gt; MlMatrix.design -&gt; Tensor.f64
  val <a href="#val-ridgeparams">ridgeParams</a> : ridge_model -&gt; {<a href="#fld-ridgeparams.coef">coef</a> : Tensor.f64, <a href="#fld-ridgeparams.intercept">intercept</a> : Tensor.f64, <a href="#fld-ridgeparams.alpha">alpha</a> : real}
  val <a href="#val-fromridgespec">fromRidgeSpec</a> : {<a href="#fld-fromridgespec.coef">coef</a> : Tensor.f64, <a href="#fld-fromridgespec.intercept">intercept</a> : Tensor.f64, <a href="#fld-fromridgespec.alpha">alpha</a> : real} -&gt; ridge_model
  val <a href="#val-fitlasso">fitLasso</a> : {<a href="#fld-fitlasso.alpha">alpha</a> : real, <a href="#fld-fitlasso.fitintercept">fitIntercept</a> : bool, <a href="#fld-fitlasso.tol">tol</a> : real, <a href="#fld-fitlasso.maxiter">maxIter</a> : int, <a href="#fld-fitlasso.positive">positive</a> : bool} -&gt; Tensor.f64 * Tensor.f64 -&gt; lasso_model
  val <a href="#val-fitelasticnet">fitElasticNet</a> : {<a href="#fld-fitelasticnet.alpha">alpha</a> : real, <a href="#fld-fitelasticnet.l1ratio">l1Ratio</a> : real, <a href="#fld-fitelasticnet.fitintercept">fitIntercept</a> : bool, <a href="#fld-fitelasticnet.tol">tol</a> : real, <a href="#fld-fitelasticnet.maxiter">maxIter</a> : int, <a href="#fld-fitelasticnet.positive">positive</a> : bool} -&gt; Tensor.f64 * Tensor.f64 -&gt; lasso_model
  val <a href="#val-predictlasso">predictLasso</a> : lasso_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-lassoparams">lassoParams</a> : lasso_model -&gt; {<a href="#fld-lassoparams.coef">coef</a> : Tensor.f64, <a href="#fld-lassoparams.intercept">intercept</a> : Tensor.f64, <a href="#fld-lassoparams.dualgap">dualGap</a> : real, <a href="#fld-lassoparams.niter">nIter</a> : int}
  val <a href="#val-fromlassospec">fromLassoSpec</a> : {<a href="#fld-fromlassospec.coef">coef</a> : Tensor.f64, <a href="#fld-fromlassospec.intercept">intercept</a> : Tensor.f64, <a href="#fld-fromlassospec.dualgap">dualGap</a> : real, <a href="#fld-fromlassospec.niter">nIter</a> : int} -&gt; lasso_model
  val <a href="#val-lassopath">lassoPath</a> : {<a href="#fld-lassopath.alphas">alphas</a> : real list option, <a href="#fld-lassopath.nalphas">nAlphas</a> : int, <a href="#fld-lassopath.eps">eps</a> : real, <a href="#fld-lassopath.tol">tol</a> : real, <a href="#fld-lassopath.maxiter">maxIter</a> : int} -&gt; Tensor.f64 * Tensor.f64 -&gt; {alphas : Tensor.f64, coefs : Tensor.f64}
  val <a href="#val-enetpath">enetPath</a> : {<a href="#fld-enetpath.alphas">alphas</a> : real list option, <a href="#fld-enetpath.nalphas">nAlphas</a> : int, <a href="#fld-enetpath.eps">eps</a> : real, <a href="#fld-enetpath.l1ratio">l1Ratio</a> : real, <a href="#fld-enetpath.tol">tol</a> : real, <a href="#fld-enetpath.maxiter">maxIter</a> : int} -&gt; Tensor.f64 * Tensor.f64 -&gt; {alphas : Tensor.f64, coefs : Tensor.f64}
  val <a href="#val-fitlars">fitLars</a> : {<a href="#fld-fitlars.nnonzerocoefs">nNonZeroCoefs</a> : int option, <a href="#fld-fitlars.fitintercept">fitIntercept</a> : bool} -&gt; Tensor.f64 * Tensor.f64 -&gt; lasso_model
  val <a href="#val-defaultlogisticconfig">defaultLogisticConfig</a> : logistic_config
  val <a href="#val-fitlogistic">fitLogistic</a> : logistic_config -&gt; MlMatrix.design * Tensor.i64 -&gt; logistic_model
  val <a href="#val-predictlogistic">predictLogistic</a> : logistic_model -&gt; MlMatrix.design -&gt; Tensor.i64
  val <a href="#val-predictprobalogistic">predictProbaLogistic</a> : logistic_model -&gt; MlMatrix.design -&gt; Tensor.f64
  val <a href="#val-decisionfunctionlogistic">decisionFunctionLogistic</a> : logistic_model -&gt; MlMatrix.design -&gt; Tensor.f64
  val <a href="#val-logisticparams">logisticParams</a> : logistic_model -&gt; {<a href="#fld-logisticparams.classes">classes</a> : Tensor.i64, <a href="#fld-logisticparams.coef">coef</a> : Tensor.f64, <a href="#fld-logisticparams.intercept">intercept</a> : Tensor.f64, <a href="#fld-logisticparams.niter">nIter</a> : int}
  val <a href="#val-fromlogisticspec">fromLogisticSpec</a> : {<a href="#fld-fromlogisticspec.classes">classes</a> : Tensor.i64, <a href="#fld-fromlogisticspec.coef">coef</a> : Tensor.f64, <a href="#fld-fromlogisticspec.intercept">intercept</a> : Tensor.f64} -&gt; logistic_model
  val <a href="#val-fitridgeclassifier">fitRidgeClassifier</a> : {<a href="#fld-fitridgeclassifier.alpha">alpha</a> : real, <a href="#fld-fitridgeclassifier.fitintercept">fitIntercept</a> : bool} -&gt; MlMatrix.design * Tensor.i64 -&gt; ridge_classifier_model
  val <a href="#val-predictridgeclassifier">predictRidgeClassifier</a> : ridge_classifier_model -&gt; MlMatrix.design -&gt; Tensor.i64
  val <a href="#val-decisionfunctionridgeclassifier">decisionFunctionRidgeClassifier</a> : ridge_classifier_model -&gt; MlMatrix.design -&gt; Tensor.f64
  val <a href="#val-ridgeclassifierparams">ridgeClassifierParams</a> : ridge_classifier_model -&gt; {<a href="#fld-ridgeclassifierparams.classes">classes</a> : Tensor.i64, <a href="#fld-ridgeclassifierparams.coef">coef</a> : Tensor.f64, <a href="#fld-ridgeclassifierparams.intercept">intercept</a> : Tensor.f64, <a href="#fld-ridgeclassifierparams.alpha">alpha</a> : real}
  val <a href="#val-fromridgeclassifierspec">fromRidgeClassifierSpec</a> : {<a href="#fld-fromridgeclassifierspec.classes">classes</a> : Tensor.i64, <a href="#fld-fromridgeclassifierspec.coef">coef</a> : Tensor.f64, <a href="#fld-fromridgeclassifierspec.intercept">intercept</a> : Tensor.f64, <a href="#fld-fromridgeclassifierspec.alpha">alpha</a> : real} -&gt; ridge_classifier_model
  val <a href="#val-fithuber">fitHuber</a> : {<a href="#fld-fithuber.epsilon">epsilon</a> : real, <a href="#fld-fithuber.alpha">alpha</a> : real, <a href="#fld-fithuber.fitintercept">fitIntercept</a> : bool, <a href="#fld-fithuber.maxiter">maxIter</a> : int, <a href="#fld-fithuber.tol">tol</a> : real} -&gt; Tensor.f64 * Tensor.f64 -&gt; huber_model
  val <a href="#val-predicthuber">predictHuber</a> : huber_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-huberparams">huberParams</a> : huber_model -&gt; {<a href="#fld-huberparams.coef">coef</a> : Tensor.f64, <a href="#fld-huberparams.intercept">intercept</a> : real, <a href="#fld-huberparams.scale">scale</a> : real}
  val <a href="#val-fromhuberspec">fromHuberSpec</a> : {<a href="#fld-fromhuberspec.coef">coef</a> : Tensor.f64, <a href="#fld-fromhuberspec.intercept">intercept</a> : real, <a href="#fld-fromhuberspec.scale">scale</a> : real} -&gt; huber_model
  val <a href="#val-fitquantile">fitQuantile</a> : {<a href="#fld-fitquantile.quantile">quantile</a> : real, <a href="#fld-fitquantile.alpha">alpha</a> : real, <a href="#fld-fitquantile.fitintercept">fitIntercept</a> : bool, <a href="#fld-fitquantile.maxiter">maxIter</a> : int, <a href="#fld-fitquantile.tol">tol</a> : real} -&gt; Tensor.f64 * Tensor.f64 -&gt; quantile_model
  val <a href="#val-predictquantile">predictQuantile</a> : quantile_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-quantileregparams">quantileRegParams</a> : quantile_model -&gt; {<a href="#fld-quantileregparams.coef">coef</a> : Tensor.f64, <a href="#fld-quantileregparams.intercept">intercept</a> : real}
  val <a href="#val-fromquantileregspec">fromQuantileRegSpec</a> : {<a href="#fld-fromquantileregspec.coef">coef</a> : Tensor.f64, <a href="#fld-fromquantileregspec.intercept">intercept</a> : real} -&gt; quantile_model
  val <a href="#val-fitransac">fitRansac</a> : {<a href="#fld-fitransac.minsamples">minSamples</a> : int option, <a href="#fld-fitransac.residualthreshold">residualThreshold</a> : real option, <a href="#fld-fitransac.maxtrials">maxTrials</a> : int, <a href="#fld-fitransac.seed">seed</a> : Word64.word} -&gt; Tensor.f64 * Tensor.f64 -&gt; ransac_model
  val <a href="#val-predictransac">predictRansac</a> : ransac_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-ransacinliers">ransacInliers</a> : ransac_model -&gt; Tensor.mask
  val <a href="#val-fitkernelridge">fitKernelRidge</a> : {<a href="#fld-fitkernelridge.alpha">alpha</a> : real, <a href="#fld-fitkernelridge.kernel">kernel</a> : string, <a href="#fld-fitkernelridge.gamma">gamma</a> : real option, <a href="#fld-fitkernelridge.degree">degree</a> : int, <a href="#fld-fitkernelridge.coef0">coef0</a> : real} -&gt; Tensor.f64 * Tensor.f64 -&gt; kernel_ridge_model
  val <a href="#val-predictkernelridge">predictKernelRidge</a> : kernel_ridge_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-defaultsgdconfig">defaultSgdConfig</a> : sgd_config
  val <a href="#val-fitsgdclassifier">fitSgdClassifier</a> : sgd_config -&gt; MlMatrix.design * Tensor.i64 -&gt; sgd_classifier_model
  val <a href="#val-partialfitsgdclassifier">partialFitSgdClassifier</a> : sgd_config -&gt; sgd_classifier_model option -&gt; {<a href="#fld-partialfitsgdclassifier.x">x</a> : MlMatrix.design, <a href="#fld-partialfitsgdclassifier.y">y</a> : Tensor.i64, <a href="#fld-partialfitsgdclassifier.classes">classes</a> : Tensor.i64 option} -&gt; sgd_classifier_model
  val <a href="#val-predictsgdclassifier">predictSgdClassifier</a> : sgd_classifier_model -&gt; MlMatrix.design -&gt; Tensor.i64
  val <a href="#val-decisionfunctionsgdclassifier">decisionFunctionSgdClassifier</a> : sgd_classifier_model -&gt; MlMatrix.design -&gt; Tensor.f64
  val <a href="#val-sgdclassifierparams">sgdClassifierParams</a> : sgd_classifier_model -&gt; {<a href="#fld-sgdclassifierparams.classes">classes</a> : Tensor.i64, <a href="#fld-sgdclassifierparams.coef">coef</a> : Tensor.f64, <a href="#fld-sgdclassifierparams.intercept">intercept</a> : Tensor.f64}
  val <a href="#val-fromsgdclassifierspec">fromSgdClassifierSpec</a> : {<a href="#fld-fromsgdclassifierspec.classes">classes</a> : Tensor.i64, <a href="#fld-fromsgdclassifierspec.coef">coef</a> : Tensor.f64, <a href="#fld-fromsgdclassifierspec.intercept">intercept</a> : Tensor.f64} -&gt; sgd_classifier_model
  val <a href="#val-fitsgdregressor">fitSgdRegressor</a> : sgd_config -&gt; MlMatrix.design * Tensor.f64 -&gt; sgd_regressor_model
  val <a href="#val-partialfitsgdregressor">partialFitSgdRegressor</a> : sgd_config -&gt; sgd_regressor_model option -&gt; MlMatrix.design * Tensor.f64 -&gt; sgd_regressor_model
  val <a href="#val-predictsgdregressor">predictSgdRegressor</a> : sgd_regressor_model -&gt; MlMatrix.design -&gt; Tensor.f64
  val <a href="#val-sgdregressorparams">sgdRegressorParams</a> : sgd_regressor_model -&gt; {<a href="#fld-sgdregressorparams.coef">coef</a> : Tensor.f64, <a href="#fld-sgdregressorparams.intercept">intercept</a> : real}
  val <a href="#val-fromsgdregressorspec">fromSgdRegressorSpec</a> : {<a href="#fld-fromsgdregressorspec.coef">coef</a> : Tensor.f64, <a href="#fld-fromsgdregressorspec.intercept">intercept</a> : real} -&gt; sgd_regressor_model
  val <a href="#val-fitperceptron">fitPerceptron</a> : {<a href="#fld-fitperceptron.alpha">alpha</a> : real, <a href="#fld-fitperceptron.fitintercept">fitIntercept</a> : bool, <a href="#fld-fitperceptron.maxiter">maxIter</a> : int, <a href="#fld-fitperceptron.tol">tol</a> : real, <a href="#fld-fitperceptron.seed">seed</a> : Word64.word} -&gt; MlMatrix.design * Tensor.i64 -&gt; sgd_classifier_model
  val <a href="#val-fitpassiveaggressiveclassifier">fitPassiveAggressiveClassifier</a> : {<a href="#fld-fitpassiveaggressiveclassifier.c">c</a> : real, <a href="#fld-fitpassiveaggressiveclassifier.fitintercept">fitIntercept</a> : bool, <a href="#fld-fitpassiveaggressiveclassifier.maxiter">maxIter</a> : int, <a href="#fld-fitpassiveaggressiveclassifier.tol">tol</a> : real, <a href="#fld-fitpassiveaggressiveclassifier.loss">loss</a> : string, <a href="#fld-fitpassiveaggressiveclassifier.seed">seed</a> : Word64.word} -&gt; MlMatrix.design * Tensor.i64 -&gt; passive_aggressive_model
  val <a href="#val-predictpassiveaggressive">predictPassiveAggressive</a> : passive_aggressive_model -&gt; MlMatrix.design -&gt; Tensor.i64
  val <a href="#val-fitlda">fitLda</a> : {<a href="#fld-fitlda.solver">solver</a> : lda_solver, <a href="#fld-fitlda.ncomponents">nComponents</a> : int option, <a href="#fld-fitlda.tol">tol</a> : real} -&gt; Tensor.f64 * Tensor.i64 -&gt; lda_model
  val <a href="#val-predictlda">predictLda</a> : lda_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobalda">predictProbaLda</a> : lda_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-transformlda">transformLda</a> : lda_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fitqda">fitQda</a> : {<a href="#fld-fitqda.regparam">regParam</a> : real, <a href="#fld-fitqda.tol">tol</a> : real} -&gt; Tensor.f64 * Tensor.i64 -&gt; qda_model
  val <a href="#val-predictqda">predictQda</a> : qda_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobaqda">predictProbaQda</a> : qda_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fitgaussiannb">fitGaussianNb</a> : {<a href="#fld-fitgaussiannb.varsmoothing">varSmoothing</a> : real} -&gt; Tensor.f64 * Tensor.i64 -&gt; nb_model
  val <a href="#val-partialfitgaussiannb">partialFitGaussianNb</a> : {<a href="#fld-partialfitgaussiannb.varsmoothing">varSmoothing</a> : real} -&gt; nb_model option -&gt; {x : Tensor.f64, y : Tensor.i64, classes : Tensor.i64 option} -&gt; nb_model
  val <a href="#val-fitmultinomialnb">fitMultinomialNb</a> : {<a href="#fld-fitmultinomialnb.alpha">alpha</a> : real, <a href="#fld-fitmultinomialnb.fitprior">fitPrior</a> : bool} -&gt; MlMatrix.design * Tensor.i64 -&gt; nb_model
  val <a href="#val-fitbernoullinb">fitBernoulliNb</a> : {<a href="#fld-fitbernoullinb.alpha">alpha</a> : real, <a href="#fld-fitbernoullinb.binarize">binarize</a> : real option, <a href="#fld-fitbernoullinb.fitprior">fitPrior</a> : bool} -&gt; MlMatrix.design * Tensor.i64 -&gt; nb_model
  val <a href="#val-fitcomplementnb">fitComplementNb</a> : {<a href="#fld-fitcomplementnb.alpha">alpha</a> : real, <a href="#fld-fitcomplementnb.fitprior">fitPrior</a> : bool, <a href="#fld-fitcomplementnb.norm">norm</a> : bool} -&gt; MlMatrix.design * Tensor.i64 -&gt; nb_model
  val <a href="#val-predictnb">predictNb</a> : nb_model -&gt; MlMatrix.design -&gt; Tensor.i64
  val <a href="#val-predictprobanb">predictProbaNb</a> : nb_model -&gt; MlMatrix.design -&gt; Tensor.f64
  val <a href="#val-predictlogprobanb">predictLogProbaNb</a> : nb_model -&gt; MlMatrix.design -&gt; Tensor.f64
  val <a href="#val-nbinfo">nbInfo</a> : nb_model -&gt; {<a href="#fld-nbinfo.kind">kind</a> : string, <a href="#fld-nbinfo.classes">classes</a> : Tensor.i64, <a href="#fld-nbinfo.logpriors">logPriors</a> : Tensor.f64, <a href="#fld-nbinfo.featurestats">featureStats</a> : Tensor.f64, <a href="#fld-nbinfo.extra">extra</a> : Tensor.f64 option}
  val <a href="#val-fromnbspec">fromNbSpec</a> : {<a href="#fld-fromnbspec.kind">kind</a> : string, <a href="#fld-fromnbspec.classes">classes</a> : Tensor.i64, <a href="#fld-fromnbspec.logpriors">logPriors</a> : Tensor.f64, <a href="#fld-fromnbspec.featurestats">featureStats</a> : Tensor.f64, <a href="#fld-fromnbspec.extra">extra</a> : Tensor.f64 option} -&gt; nb_model
  val <a href="#val-aslinearregression">asLinearRegression</a> : {<a href="#fld-aslinearregression.fitintercept">fitIntercept</a> : bool} -&gt; MlPipe.regressor_spec
  val <a href="#val-asridge">asRidge</a> : {<a href="#fld-asridge.alpha">alpha</a> : real, <a href="#fld-asridge.fitintercept">fitIntercept</a> : bool, <a href="#fld-asridge.tol">tol</a> : real, <a href="#fld-asridge.maxiter">maxIter</a> : int} -&gt; MlPipe.regressor_spec
  val <a href="#val-aslasso">asLasso</a> : {<a href="#fld-aslasso.alpha">alpha</a> : real, <a href="#fld-aslasso.fitintercept">fitIntercept</a> : bool, <a href="#fld-aslasso.tol">tol</a> : real, <a href="#fld-aslasso.maxiter">maxIter</a> : int, <a href="#fld-aslasso.positive">positive</a> : bool} -&gt; MlPipe.regressor_spec
  val <a href="#val-aselasticnet">asElasticNet</a> : {<a href="#fld-aselasticnet.alpha">alpha</a> : real, <a href="#fld-aselasticnet.l1ratio">l1Ratio</a> : real, <a href="#fld-aselasticnet.fitintercept">fitIntercept</a> : bool, <a href="#fld-aselasticnet.tol">tol</a> : real, <a href="#fld-aselasticnet.maxiter">maxIter</a> : int, <a href="#fld-aselasticnet.positive">positive</a> : bool} -&gt; MlPipe.regressor_spec
  val <a href="#val-aslogistic">asLogistic</a> : logistic_config -&gt; MlPipe.classifier_spec
  val <a href="#val-asridgeclassifier">asRidgeClassifier</a> : {<a href="#fld-asridgeclassifier.alpha">alpha</a> : real, <a href="#fld-asridgeclassifier.fitintercept">fitIntercept</a> : bool} -&gt; MlPipe.classifier_spec
  val <a href="#val-ashuber">asHuber</a> : {<a href="#fld-ashuber.epsilon">epsilon</a> : real, <a href="#fld-ashuber.alpha">alpha</a> : real, <a href="#fld-ashuber.fitintercept">fitIntercept</a> : bool, <a href="#fld-ashuber.maxiter">maxIter</a> : int, <a href="#fld-ashuber.tol">tol</a> : real} -&gt; MlPipe.regressor_spec
  val <a href="#val-assgdclassifier">asSgdClassifier</a> : sgd_config -&gt; MlPipe.classifier_spec
  val <a href="#val-assgdregressor">asSgdRegressor</a> : sgd_config -&gt; MlPipe.regressor_spec
  val <a href="#val-aslda">asLda</a> : {<a href="#fld-aslda.solver">solver</a> : lda_solver, <a href="#fld-aslda.ncomponents">nComponents</a> : int option, <a href="#fld-aslda.tol">tol</a> : real} -&gt; MlPipe.classifier_spec
  val <a href="#val-asqda">asQda</a> : {<a href="#fld-asqda.regparam">regParam</a> : real, <a href="#fld-asqda.tol">tol</a> : real} -&gt; MlPipe.classifier_spec
  val <a href="#val-asgaussiannb">asGaussianNb</a> : {<a href="#fld-asgaussiannb.varsmoothing">varSmoothing</a> : real} -&gt; MlPipe.classifier_spec
  val <a href="#val-asmultinomialnb">asMultinomialNb</a> : {<a href="#fld-asmultinomialnb.alpha">alpha</a> : real, <a href="#fld-asmultinomialnb.fitprior">fitPrior</a> : bool} -&gt; MlPipe.classifier_spec
  val <a href="#val-asbernoullinb">asBernoulliNb</a> : {<a href="#fld-asbernoullinb.alpha">alpha</a> : real, <a href="#fld-asbernoullinb.binarize">binarize</a> : real option, <a href="#fld-asbernoullinb.fitprior">fitPrior</a> : bool} -&gt; MlPipe.classifier_spec
  val <a href="#val-ascomplementnb">asComplementNb</a> : {<a href="#fld-ascomplementnb.alpha">alpha</a> : real, <a href="#fld-ascomplementnb.fitprior">fitPrior</a> : bool, <a href="#fld-ascomplementnb.norm">norm</a> : bool} -&gt; MlPipe.classifier_spec
end
</pre>

## Configuration Types &amp; Abstract Models

### <a name="type-penalty"></a>`penalty`

```sml
datatype penalty =
    PenaltyNone
  | PenaltyL2
  | PenaltyL1
  | PenaltyElasticNet of real
```

Regularization penalty selector for logistic regression and SGD models.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-penaltynone"></a>`PenaltyNone` |  | Unregularized empirical risk minimization. |
| <a name="con-penaltyl2"></a>`PenaltyL2` |  | Ridge L2 regularization `0.5 * \|\|w\|\|_2^2`. |
| <a name="con-penaltyl1"></a>`PenaltyL1` |  | Lasso L1 sparsity-inducing regularization `\|\|w\|\|_1`. |
| <a name="con-penaltyelasticnet"></a>`PenaltyElasticNet` | `real` | Combined L1/L2 ElasticNet with `l1Ratio` in `[0, 1]`. |

### <a name="type-sgd_loss"></a>`sgd_loss`

```sml
datatype sgd_loss =
    SgdHinge
  | SgdLogLoss
  | SgdModifiedHuber
  | SgdSquaredError
  | SgdHuber of real
```

Loss function selector for stochastic gradient descent estimators.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sgdhinge"></a>`SgdHinge` |  | Linear SVM hinge loss `max(0, 1 - y * z)`. |
| <a name="con-sgdlogloss"></a>`SgdLogLoss` |  | Binary or OvR logistic log-loss `ln(1 + exp(-y * z))`. |
| <a name="con-sgdmodifiedhuber"></a>`SgdModifiedHuber` |  | Smooth quadratically regularized hinge loss. |
| <a name="con-sgdsquarederror"></a>`SgdSquaredError` |  | Ordinary squared error `0.5 * (y - z)^2`. |
| <a name="con-sgdhuber"></a>`SgdHuber` | `real` | Linear-tail Huber regression loss with threshold `epsilon > 0`. |

### <a name="type-lda_solver"></a>`lda_solver`

```sml
datatype lda_solver =
    LdaSvd
  | LdaLsqr of real option
```

Covariance solver selector for Linear Discriminant Analysis ([`fitLda`](#val-fitlda)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ldasvd"></a>`LdaSvd` |  | Economy SVD without forming the full covariance matrix. |
| <a name="con-ldalsqr"></a>`LdaLsqr` | `real option` | Covariance solver with optional shrinkage (`NONE` \= Ledoit-Wolf). |

### <a name="type-linear_reg_model"></a>`linear_reg_model`

```sml
type linear_reg_model
```

Fitted ordinary least squares linear regression model.

### <a name="type-ridge_model"></a>`ridge_model`

```sml
type ridge_model
```

Fitted L2-regularized Ridge regression model.

### <a name="type-lasso_model"></a>`lasso_model`

```sml
type lasso_model
```

Fitted L1/ElasticNet/LARS sparse linear regression model.

### <a name="type-logistic_model"></a>`logistic_model`

```sml
type logistic_model
```

Fitted binary or multinomial logistic regression classifier.

### <a name="type-ridge_classifier_model"></a>`ridge_classifier_model`

```sml
type ridge_classifier_model
```

Fitted Ridge classification model using `+/-1` target encoding.

### <a name="type-huber_model"></a>`huber_model`

```sml
type huber_model
```

Fitted outlier-robust Huber regression model with joint scale estimation.

### <a name="type-quantile_model"></a>`quantile_model`

```sml
type quantile_model
```

Fitted pinball-loss quantile regression model.

### <a name="type-ransac_model"></a>`ransac_model`

```sml
type ransac_model
```

Fitted RANSAC robust linear regression model.

### <a name="type-kernel_ridge_model"></a>`kernel_ridge_model`

```sml
type kernel_ridge_model
```

Fitted dual kernel Ridge regression model.

### <a name="type-sgd_classifier_model"></a>`sgd_classifier_model`

```sml
type sgd_classifier_model
```

Fitted online/stochastic gradient descent linear classifier.

### <a name="type-sgd_regressor_model"></a>`sgd_regressor_model`

```sml
type sgd_regressor_model
```

Fitted online/stochastic gradient descent linear regressor.

### <a name="type-passive_aggressive_model"></a>`passive_aggressive_model`

```sml
type passive_aggressive_model
```

Fitted Passive-Aggressive online linear classifier.

### <a name="type-lda_model"></a>`lda_model`

```sml
type lda_model
```

Fitted Linear Discriminant Analysis (LDA) classifier and projector.

### <a name="type-qda_model"></a>`qda_model`

```sml
type qda_model
```

Fitted Quadratic Discriminant Analysis (QDA) classifier.

### <a name="type-nb_model"></a>`nb_model`

```sml
type nb_model
```

Fitted Naive Bayes classifier (Gaussian, Multinomial, Bernoulli, or Complement).

### <a name="type-logistic_config"></a>`logistic_config`

```sml
type logistic_config = {
  penalty : penalty,
  c : real,
  fitIntercept : bool,
  tol : real,
  maxIter : int
}
```

Configuration for [`fitLogistic`](#val-fitlogistic) and [`asLogistic`](#val-aslogistic).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logistic_config.penalty"></a>`penalty` | `penalty` | Regularization penalty type. |
| <a name="fld-logistic_config.c"></a>`c` | `real` | Inverse regularization strength (`c > 0`). |
| <a name="fld-logistic_config.fitintercept"></a>`fitIntercept` | `bool` | Whether to fit an unpenalized intercept term. |
| <a name="fld-logistic_config.tol"></a>`tol` | `real` | Stopping tolerance on gradient norm (`tol > 0`). |
| <a name="fld-logistic_config.maxiter"></a>`maxIter` | `int` | Maximum outer optimizer iterations (`maxIter >= 1`). |

### <a name="type-sgd_config"></a>`sgd_config`

```sml
type sgd_config = {
  loss : sgd_loss,
  penalty : penalty,
  alpha : real,
  eta0 : real,
  learningRate : string,
  fitIntercept : bool,
  maxIter : int,
  tol : real,
  seed : Word64.word
}
```

Configuration for [`fitSgdClassifier`](#val-fitsgdclassifier), [`fitSgdRegressor`](#val-fitsgdregressor), and partial fits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sgd_config.loss"></a>`loss` | `sgd_loss` | Surrogate loss function minimized per sample. |
| <a name="fld-sgd_config.penalty"></a>`penalty` | `penalty` | Regularization penalty ([`PenaltyNone`](#con-penaltynone), `L2`, `L1`, or `ElasticNet`). |
| <a name="fld-sgd_config.alpha"></a>`alpha` | `real` | Regularization multiplier (`alpha >= 0`). |
| <a name="fld-sgd_config.eta0"></a>`eta0` | `real` | Initial step size (`eta0 > 0`). |
| <a name="fld-sgd_config.learningrate"></a>`learningRate` | `string` | Schedule: `"constant"`, `"optimal"`, `"invscaling"`, or `"adaptive"`. |
| <a name="fld-sgd_config.fitintercept"></a>`fitIntercept` | `bool` | Whether to include a learnable intercept bias. |
| <a name="fld-sgd_config.maxiter"></a>`maxIter` | `int` | Maximum passes over the training set (`maxIter >= 1`). |
| <a name="fld-sgd_config.tol"></a>`tol` | `real` | Early-stopping epoch loss improvement threshold (`tol >= 0`). |
| <a name="fld-sgd_config.seed"></a>`seed` | `Word64.word` | Deterministic PRNG seed for per-epoch sample shuffling. |

## Ordinary Least Squares &amp; Ridge Regression

### <a name="val-fitlinearregression"></a>`fitLinearRegression`

```sml
val fitLinearRegression : {fitIntercept : bool} -> Tensor.f64 * Tensor.f64 -> linear_reg_model
```

`fitLinearRegression {fitIntercept} (x, y)` fits OLS regression via [`Lapack.lstsq`](../../tensor/sig/LAPACK.md#val-lstsq) on 1-D or 2-D targets `y`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes, empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitlinearregression.fitintercept"></a>`fitIntercept` | `bool` |  |

### <a name="val-predictlinearregression"></a>`predictLinearRegression`

```sml
val predictLinearRegression : linear_reg_model -> Tensor.f64 -> Tensor.f64
```

`predictLinearRegression model x` predicts 1-D or 2-D targets for dense matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shapes, or non-finite inputs.

### <a name="val-linearregparams"></a>`linearRegParams`

```sml
val linearRegParams : linear_reg_model -> {coef : Tensor.f64, intercept : Tensor.f64}
```

`linearRegParams model` returns the fitted weight tensor `coef` and `intercept` vector.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linearregparams.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-linearregparams.intercept"></a>`intercept` | `Tensor.f64` |  |

### <a name="val-fromlinearregspec"></a>`fromLinearRegSpec`

```sml
val fromLinearRegSpec : {coef : Tensor.f64, intercept : Tensor.f64} -> linear_reg_model
```

`fromLinearRegSpec {coef, intercept}` reconstructs a [`linear_reg_model`](#type-linear_reg_model) from validated weights.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes, non-finite values, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromlinearregspec.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-fromlinearregspec.intercept"></a>`intercept` | `Tensor.f64` |  |

### <a name="val-fitridge"></a>`fitRidge`

```sml
val fitRidge : {alpha : real, fitIntercept : bool, tol : real, maxIter : int} -> MlMatrix.design * Tensor.f64 -> ridge_model
```

`fitRidge {alpha, fitIntercept, tol, maxIter} (x, y)` fits Ridge regression on dense or sparse design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative `alpha`, invalid shapes, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitridge.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitridge.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-fitridge.tol"></a>`tol` | `real` |  |
| <a name="fld-fitridge.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-fitridgecv"></a>`fitRidgeCv`

```sml
val fitRidgeCv : {alphas : real list, fitIntercept : bool} -> Tensor.f64 * Tensor.f64 -> {model : ridge_model, bestAlpha : real, cvScores : real list}
```

`fitRidgeCv {alphas, fitIntercept} (x, y)` selects the best `alpha` by exact Golub-Heath-Wahba LOO GCV.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty or negative `alphas`, invalid shapes, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitridgecv.alphas"></a>`alphas` | `real list` |  |
| <a name="fld-fitridgecv.fitintercept"></a>`fitIntercept` | `bool` |  |

### <a name="val-predictridge"></a>`predictRidge`

```sml
val predictRidge : ridge_model -> MlMatrix.design -> Tensor.f64
```

`predictRidge model x` predicts targets for dense or sparse design matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shapes, or non-finite inputs.

### <a name="val-ridgeparams"></a>`ridgeParams`

```sml
val ridgeParams : ridge_model -> {coef : Tensor.f64, intercept : Tensor.f64, alpha : real}
```

`ridgeParams model` returns fitted `coef`, `intercept`, and regularization `alpha`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ridgeparams.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-ridgeparams.intercept"></a>`intercept` | `Tensor.f64` |  |
| <a name="fld-ridgeparams.alpha"></a>`alpha` | `real` |  |

### <a name="val-fromridgespec"></a>`fromRidgeSpec`

```sml
val fromRidgeSpec : {coef : Tensor.f64, intercept : Tensor.f64, alpha : real} -> ridge_model
```

`fromRidgeSpec {coef, intercept, alpha}` reconstructs a [`ridge_model`](#type-ridge_model) from validated parameters.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative `alpha`, invalid shapes, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromridgespec.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-fromridgespec.intercept"></a>`intercept` | `Tensor.f64` |  |
| <a name="fld-fromridgespec.alpha"></a>`alpha` | `real` |  |

## Sparse Regularization: Lasso, ElasticNet, Paths &amp; LARS

### <a name="val-fitlasso"></a>`fitLasso`

```sml
val fitLasso : {alpha : real, fitIntercept : bool, tol : real, maxIter : int, positive : bool} -> Tensor.f64 * Tensor.f64 -> lasso_model
```

`fitLasso {alpha, fitIntercept, tol, maxIter, positive} (x, y)` fits L1 Lasso regression via active-set coordinate descent.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitlasso.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitlasso.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-fitlasso.tol"></a>`tol` | `real` |  |
| <a name="fld-fitlasso.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitlasso.positive"></a>`positive` | `bool` |  |

### <a name="val-fitelasticnet"></a>`fitElasticNet`

```sml
val fitElasticNet : {alpha : real, l1Ratio : real, fitIntercept : bool, tol : real, maxIter : int, positive : bool} -> Tensor.f64 * Tensor.f64 -> lasso_model
```

`fitElasticNet {alpha, l1Ratio, fitIntercept, tol, maxIter, positive} (x, y)` fits ElasticNet via coordinate descent.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `alpha`/`l1Ratio`, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitelasticnet.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitelasticnet.l1ratio"></a>`l1Ratio` | `real` |  |
| <a name="fld-fitelasticnet.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-fitelasticnet.tol"></a>`tol` | `real` |  |
| <a name="fld-fitelasticnet.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitelasticnet.positive"></a>`positive` | `bool` |  |

### <a name="val-predictlasso"></a>`predictLasso`

```sml
val predictLasso : lasso_model -> Tensor.f64 -> Tensor.f64
```

`predictLasso model x` predicts 1-D targets for dense feature matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-lassoparams"></a>`lassoParams`

```sml
val lassoParams : lasso_model -> {coef : Tensor.f64, intercept : Tensor.f64, dualGap : real, nIter : int}
```

`lassoParams model` returns fitted `coef`, `intercept`, certified `dualGap`, and `nIter`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lassoparams.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-lassoparams.intercept"></a>`intercept` | `Tensor.f64` |  |
| <a name="fld-lassoparams.dualgap"></a>`dualGap` | `real` |  |
| <a name="fld-lassoparams.niter"></a>`nIter` | `int` |  |

### <a name="val-fromlassospec"></a>`fromLassoSpec`

```sml
val fromLassoSpec : {coef : Tensor.f64, intercept : Tensor.f64, dualGap : real, nIter : int} -> lasso_model
```

`fromLassoSpec {coef, intercept, dualGap, nIter}` reconstructs a [`lasso_model`](#type-lasso_model) from validated weights.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes, negative `dualGap`/`nIter`, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromlassospec.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-fromlassospec.intercept"></a>`intercept` | `Tensor.f64` |  |
| <a name="fld-fromlassospec.dualgap"></a>`dualGap` | `real` |  |
| <a name="fld-fromlassospec.niter"></a>`nIter` | `int` |  |

### <a name="val-lassopath"></a>`lassoPath`

```sml
val lassoPath : {alphas : real list option, nAlphas : int, eps : real, tol : real, maxIter : int} -> Tensor.f64 * Tensor.f64 -> {alphas : Tensor.f64, coefs : Tensor.f64}
```

`lassoPath {alphas, nAlphas, eps, tol, maxIter} (x, y)` computes the Lasso regularization path with warm starts.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid path parameters, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lassopath.alphas"></a>`alphas` | `real list option` |  |
| <a name="fld-lassopath.nalphas"></a>`nAlphas` | `int` |  |
| <a name="fld-lassopath.eps"></a>`eps` | `real` |  |
| <a name="fld-lassopath.tol"></a>`tol` | `real` |  |
| <a name="fld-lassopath.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-enetpath"></a>`enetPath`

```sml
val enetPath : {alphas : real list option, nAlphas : int, eps : real, l1Ratio : real, tol : real, maxIter : int} -> Tensor.f64 * Tensor.f64 -> {alphas : Tensor.f64, coefs : Tensor.f64}
```

`enetPath {alphas, nAlphas, eps, l1Ratio, tol, maxIter} (x, y)` computes the ElasticNet regularization path.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `l1Ratio` or path parameters, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-enetpath.alphas"></a>`alphas` | `real list option` |  |
| <a name="fld-enetpath.nalphas"></a>`nAlphas` | `int` |  |
| <a name="fld-enetpath.eps"></a>`eps` | `real` |  |
| <a name="fld-enetpath.l1ratio"></a>`l1Ratio` | `real` |  |
| <a name="fld-enetpath.tol"></a>`tol` | `real` |  |
| <a name="fld-enetpath.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-fitlars"></a>`fitLars`

```sml
val fitLars : {nNonZeroCoefs : int option, fitIntercept : bool} -> Tensor.f64 * Tensor.f64 -> lasso_model
```

`fitLars {nNonZeroCoefs, fitIntercept} (x, y)` computes a Least Angle Regression (LARS) linear model.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nNonZeroCoefs`, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitlars.nnonzerocoefs"></a>`nNonZeroCoefs` | `int option` |  |
| <a name="fld-fitlars.fitintercept"></a>`fitIntercept` | `bool` |  |

## Logistic Regression &amp; Ridge Classifier

### <a name="val-defaultlogisticconfig"></a>`defaultLogisticConfig`

```sml
val defaultLogisticConfig : logistic_config
```

Default configuration for [`fitLogistic`](#val-fitlogistic) (L2 penalty, `c = 1.0`, `fitIntercept = true`).

### <a name="val-fitlogistic"></a>`fitLogistic`

```sml
val fitLogistic : logistic_config -> MlMatrix.design * Tensor.i64 -> logistic_model
```

`fitLogistic cfg (x, y)` fits binary or multinomial logistic regression on dense or sparse design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, fewer than 2 classes, shape mismatch, or non-finite inputs.

### <a name="val-predictlogistic"></a>`predictLogistic`

```sml
val predictLogistic : logistic_model -> MlMatrix.design -> Tensor.i64
```

`predictLogistic model x` predicts class labels for dense or sparse design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-predictprobalogistic"></a>`predictProbaLogistic`

```sml
val predictProbaLogistic : logistic_model -> MlMatrix.design -> Tensor.f64
```

`predictProbaLogistic model x` predicts calibrated `[n, K]` class probabilities for design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-decisionfunctionlogistic"></a>`decisionFunctionLogistic`

```sml
val decisionFunctionLogistic : logistic_model -> MlMatrix.design -> Tensor.f64
```

`decisionFunctionLogistic model x` computes raw linear logits (`[n]` binary or `[n, K]` multiclass).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-logisticparams"></a>`logisticParams`

```sml
val logisticParams : logistic_model -> {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64, nIter : int}
```

`logisticParams model` returns fitted `classes`, `coef`, `intercept`, and iteration count `nIter`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logisticparams.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-logisticparams.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-logisticparams.intercept"></a>`intercept` | `Tensor.f64` |  |
| <a name="fld-logisticparams.niter"></a>`nIter` | `int` |  |

### <a name="val-fromlogisticspec"></a>`fromLogisticSpec`

```sml
val fromLogisticSpec : {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64} -> logistic_model
```

`fromLogisticSpec {classes, coef, intercept}` reconstructs a [`logistic_model`](#type-logistic_model) from validated parameters.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid class/weight shapes, duplicate classes, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromlogisticspec.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-fromlogisticspec.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-fromlogisticspec.intercept"></a>`intercept` | `Tensor.f64` |  |

### <a name="val-fitridgeclassifier"></a>`fitRidgeClassifier`

```sml
val fitRidgeClassifier : {alpha : real, fitIntercept : bool} -> MlMatrix.design * Tensor.i64 -> ridge_classifier_model
```

`fitRidgeClassifier {alpha, fitIntercept} (x, y)` fits a Ridge linear classifier over `+/-1` encoded labels.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative `alpha`, fewer than 2 classes, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitridgeclassifier.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitridgeclassifier.fitintercept"></a>`fitIntercept` | `bool` |  |

### <a name="val-predictridgeclassifier"></a>`predictRidgeClassifier`

```sml
val predictRidgeClassifier : ridge_classifier_model -> MlMatrix.design -> Tensor.i64
```

`predictRidgeClassifier model x` predicts class labels for dense or sparse design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-decisionfunctionridgeclassifier"></a>`decisionFunctionRidgeClassifier`

```sml
val decisionFunctionRidgeClassifier : ridge_classifier_model -> MlMatrix.design -> Tensor.f64
```

`decisionFunctionRidgeClassifier model x` computes signed margins (`[n]` binary or `[n, K]` multiclass).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-ridgeclassifierparams"></a>`ridgeClassifierParams`

```sml
val ridgeClassifierParams : ridge_classifier_model -> {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64, alpha : real}
```

`ridgeClassifierParams model` returns fitted `classes`, `coef`, `intercept`, and `alpha`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ridgeclassifierparams.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-ridgeclassifierparams.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-ridgeclassifierparams.intercept"></a>`intercept` | `Tensor.f64` |  |
| <a name="fld-ridgeclassifierparams.alpha"></a>`alpha` | `real` |  |

### <a name="val-fromridgeclassifierspec"></a>`fromRidgeClassifierSpec`

```sml
val fromRidgeClassifierSpec : {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64, alpha : real} -> ridge_classifier_model
```

`fromRidgeClassifierSpec {classes, coef, intercept, alpha}` reconstructs a [`ridge_classifier_model`](#type-ridge_classifier_model).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative `alpha`, invalid shapes, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromridgeclassifierspec.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-fromridgeclassifierspec.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-fromridgeclassifierspec.intercept"></a>`intercept` | `Tensor.f64` |  |
| <a name="fld-fromridgeclassifierspec.alpha"></a>`alpha` | `real` |  |

## Robust &amp; Kernel Linear Regression

### <a name="val-fithuber"></a>`fitHuber`

```sml
val fitHuber : {epsilon : real, alpha : real, fitIntercept : bool, maxIter : int, tol : real} -> Tensor.f64 * Tensor.f64 -> huber_model
```

`fitHuber {epsilon, alpha, fitIntercept, maxIter, tol} (x, y)` fits outlier-robust Huber regression.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `epsilon <= 1`, negative `alpha`, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fithuber.epsilon"></a>`epsilon` | `real` |  |
| <a name="fld-fithuber.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fithuber.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-fithuber.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fithuber.tol"></a>`tol` | `real` |  |

### <a name="val-predicthuber"></a>`predictHuber`

```sml
val predictHuber : huber_model -> Tensor.f64 -> Tensor.f64
```

`predictHuber model x` predicts 1-D targets for dense matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-huberparams"></a>`huberParams`

```sml
val huberParams : huber_model -> {coef : Tensor.f64, intercept : real, scale : real}
```

`huberParams model` returns fitted `coef`, `intercept`, and estimated residual `scale`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-huberparams.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-huberparams.intercept"></a>`intercept` | `real` |  |
| <a name="fld-huberparams.scale"></a>`scale` | `real` |  |

### <a name="val-fromhuberspec"></a>`fromHuberSpec`

```sml
val fromHuberSpec : {coef : Tensor.f64, intercept : real, scale : real} -> huber_model
```

`fromHuberSpec {coef, intercept, scale}` reconstructs a [`huber_model`](#type-huber_model) from validated parameters.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-positive `scale`, invalid shapes, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromhuberspec.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-fromhuberspec.intercept"></a>`intercept` | `real` |  |
| <a name="fld-fromhuberspec.scale"></a>`scale` | `real` |  |

### <a name="val-fitquantile"></a>`fitQuantile`

```sml
val fitQuantile : {quantile : real, alpha : real, fitIntercept : bool, maxIter : int, tol : real} -> Tensor.f64 * Tensor.f64 -> quantile_model
```

`fitQuantile {quantile, alpha, fitIntercept, maxIter, tol} (x, y)` fits L1-regularized pinball quantile regression.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `quantile` outside `(0, 1)`, negative `alpha`, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitquantile.quantile"></a>`quantile` | `real` |  |
| <a name="fld-fitquantile.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitquantile.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-fitquantile.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitquantile.tol"></a>`tol` | `real` |  |

### <a name="val-predictquantile"></a>`predictQuantile`

```sml
val predictQuantile : quantile_model -> Tensor.f64 -> Tensor.f64
```

`predictQuantile model x` predicts conditional quantile targets for dense matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-quantileregparams"></a>`quantileRegParams`

```sml
val quantileRegParams : quantile_model -> {coef : Tensor.f64, intercept : real}
```

`quantileRegParams model` returns fitted `coef` and `intercept`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quantileregparams.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-quantileregparams.intercept"></a>`intercept` | `real` |  |

### <a name="val-fromquantileregspec"></a>`fromQuantileRegSpec`

```sml
val fromQuantileRegSpec : {coef : Tensor.f64, intercept : real} -> quantile_model
```

`fromQuantileRegSpec {coef, intercept}` reconstructs a [`quantile_model`](#type-quantile_model) from validated parameters.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromquantileregspec.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-fromquantileregspec.intercept"></a>`intercept` | `real` |  |

### <a name="val-fitransac"></a>`fitRansac`

```sml
val fitRansac : {minSamples : int option, residualThreshold : real option, maxTrials : int, seed : Word64.word} -> Tensor.f64 * Tensor.f64 -> ransac_model
```

`fitRansac {minSamples, residualThreshold, maxTrials, seed} (x, y)` fits a consensus OLS model rejecting outliers.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `minSamples`/`residualThreshold`/`maxTrials` or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitransac.minsamples"></a>`minSamples` | `int option` |  |
| <a name="fld-fitransac.residualthreshold"></a>`residualThreshold` | `real option` |  |
| <a name="fld-fitransac.maxtrials"></a>`maxTrials` | `int` |  |
| <a name="fld-fitransac.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-predictransac"></a>`predictRansac`

```sml
val predictRansac : ransac_model -> Tensor.f64 -> Tensor.f64
```

`predictRansac model x` predicts 1-D targets using the final inlier refit.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-ransacinliers"></a>`ransacInliers`

```sml
val ransacInliers : ransac_model -> Tensor.mask
```

`ransacInliers model` returns the 1-D training inlier boolean mask.

### <a name="val-fitkernelridge"></a>`fitKernelRidge`

```sml
val fitKernelRidge : {alpha : real, kernel : string, gamma : real option, degree : int, coef0 : real} -> Tensor.f64 * Tensor.f64 -> kernel_ridge_model
```

`fitKernelRidge {alpha, kernel, gamma, degree, coef0} (x, y)` fits dual kernel Ridge regression.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on unknown `kernel`, negative `alpha`, invalid parameters, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitkernelridge.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitkernelridge.kernel"></a>`kernel` | `string` |  |
| <a name="fld-fitkernelridge.gamma"></a>`gamma` | `real option` |  |
| <a name="fld-fitkernelridge.degree"></a>`degree` | `int` |  |
| <a name="fld-fitkernelridge.coef0"></a>`coef0` | `real` |  |

### <a name="val-predictkernelridge"></a>`predictKernelRidge`

```sml
val predictKernelRidge : kernel_ridge_model -> Tensor.f64 -> Tensor.f64
```

`predictKernelRidge model x` predicts 1-D or 2-D targets for dense matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

## Online Stochastic Gradient, Perceptron &amp; Passive-Aggressive

### <a name="val-defaultsgdconfig"></a>`defaultSgdConfig`

```sml
val defaultSgdConfig : sgd_config
```

Default configuration for [`fitSgdClassifier`](#val-fitsgdclassifier) and [`fitSgdRegressor`](#val-fitsgdregressor).

### <a name="val-fitsgdclassifier"></a>`fitSgdClassifier`

```sml
val fitSgdClassifier : sgd_config -> MlMatrix.design * Tensor.i64 -> sgd_classifier_model
```

`fitSgdClassifier cfg (x, y)` fits a linear classifier via stochastic gradient descent on dense or sparse `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, fewer than 2 classes, shape mismatch, or non-finite inputs.

### <a name="val-partialfitsgdclassifier"></a>`partialFitSgdClassifier`

```sml
val partialFitSgdClassifier : sgd_config -> sgd_classifier_model option -> {x : MlMatrix.design, y : Tensor.i64, classes : Tensor.i64 option} -> sgd_classifier_model
```

`partialFitSgdClassifier cfg modelOpt {x, y, classes}` performs one online epoch updating or initializing a classifier.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, unseen labels, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partialfitsgdclassifier.x"></a>`x` | `MlMatrix.design` |  |
| <a name="fld-partialfitsgdclassifier.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-partialfitsgdclassifier.classes"></a>`classes` | `Tensor.i64 option` |  |

### <a name="val-predictsgdclassifier"></a>`predictSgdClassifier`

```sml
val predictSgdClassifier : sgd_classifier_model -> MlMatrix.design -> Tensor.i64
```

`predictSgdClassifier model x` predicts class labels for dense or sparse design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-decisionfunctionsgdclassifier"></a>`decisionFunctionSgdClassifier`

```sml
val decisionFunctionSgdClassifier : sgd_classifier_model -> MlMatrix.design -> Tensor.f64
```

`decisionFunctionSgdClassifier model x` computes raw margins (`[n]` binary or `[n, K]` multiclass).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-sgdclassifierparams"></a>`sgdClassifierParams`

```sml
val sgdClassifierParams : sgd_classifier_model -> {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64}
```

`sgdClassifierParams model` returns fitted `classes`, `coef`, and `intercept`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sgdclassifierparams.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-sgdclassifierparams.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-sgdclassifierparams.intercept"></a>`intercept` | `Tensor.f64` |  |

### <a name="val-fromsgdclassifierspec"></a>`fromSgdClassifierSpec`

```sml
val fromSgdClassifierSpec : {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64} -> sgd_classifier_model
```

`fromSgdClassifierSpec {classes, coef, intercept}` reconstructs an [`sgd_classifier_model`](#type-sgd_classifier_model).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes, duplicate classes, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsgdclassifierspec.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-fromsgdclassifierspec.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-fromsgdclassifierspec.intercept"></a>`intercept` | `Tensor.f64` |  |

### <a name="val-fitsgdregressor"></a>`fitSgdRegressor`

```sml
val fitSgdRegressor : sgd_config -> MlMatrix.design * Tensor.f64 -> sgd_regressor_model
```

`fitSgdRegressor cfg (x, y)` fits a linear regressor via stochastic gradient descent on dense or sparse `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, shape mismatch, or non-finite inputs.

### <a name="val-partialfitsgdregressor"></a>`partialFitSgdRegressor`

```sml
val partialFitSgdRegressor : sgd_config -> sgd_regressor_model option -> MlMatrix.design * Tensor.f64 -> sgd_regressor_model
```

`partialFitSgdRegressor cfg modelOpt (x, y)` performs one online epoch updating or initializing a regressor.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, shape mismatch, or non-finite inputs.

### <a name="val-predictsgdregressor"></a>`predictSgdRegressor`

```sml
val predictSgdRegressor : sgd_regressor_model -> MlMatrix.design -> Tensor.f64
```

`predictSgdRegressor model x` predicts 1-D targets for dense or sparse design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-sgdregressorparams"></a>`sgdRegressorParams`

```sml
val sgdRegressorParams : sgd_regressor_model -> {coef : Tensor.f64, intercept : real}
```

`sgdRegressorParams model` returns fitted `coef` and `intercept`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sgdregressorparams.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-sgdregressorparams.intercept"></a>`intercept` | `real` |  |

### <a name="val-fromsgdregressorspec"></a>`fromSgdRegressorSpec`

```sml
val fromSgdRegressorSpec : {coef : Tensor.f64, intercept : real} -> sgd_regressor_model
```

`fromSgdRegressorSpec {coef, intercept}` reconstructs an [`sgd_regressor_model`](#type-sgd_regressor_model).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsgdregressorspec.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-fromsgdregressorspec.intercept"></a>`intercept` | `real` |  |

### <a name="val-fitperceptron"></a>`fitPerceptron`

```sml
val fitPerceptron : {alpha : real, fitIntercept : bool, maxIter : int, tol : real, seed : Word64.word} -> MlMatrix.design * Tensor.i64 -> sgd_classifier_model
```

`fitPerceptron {alpha, fitIntercept, maxIter, tol, seed} (x, y)` fits a Rosenblatt Perceptron classifier.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, fewer than 2 classes, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitperceptron.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitperceptron.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-fitperceptron.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitperceptron.tol"></a>`tol` | `real` |  |
| <a name="fld-fitperceptron.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-fitpassiveaggressiveclassifier"></a>`fitPassiveAggressiveClassifier`

```sml
val fitPassiveAggressiveClassifier : {c : real, fitIntercept : bool, maxIter : int, tol : real, loss : string, seed : Word64.word} -> MlMatrix.design * Tensor.i64 -> passive_aggressive_model
```

`fitPassiveAggressiveClassifier {c, fitIntercept, maxIter, tol, loss, seed} (x, y)` fits a Passive-Aggressive classifier.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `c` or `loss`, fewer than 2 classes, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitpassiveaggressiveclassifier.c"></a>`c` | `real` |  |
| <a name="fld-fitpassiveaggressiveclassifier.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-fitpassiveaggressiveclassifier.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitpassiveaggressiveclassifier.tol"></a>`tol` | `real` |  |
| <a name="fld-fitpassiveaggressiveclassifier.loss"></a>`loss` | `string` |  |
| <a name="fld-fitpassiveaggressiveclassifier.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-predictpassiveaggressive"></a>`predictPassiveAggressive`

```sml
val predictPassiveAggressive : passive_aggressive_model -> MlMatrix.design -> Tensor.i64
```

`predictPassiveAggressive model x` predicts class labels for dense or sparse design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

## Linear &amp; Quadratic Discriminant Analysis

### <a name="val-fitlda"></a>`fitLda`

```sml
val fitLda : {solver : lda_solver, nComponents : int option, tol : real} -> Tensor.f64 * Tensor.i64 -> lda_model
```

`fitLda {solver, nComponents, tol} (x, y)` fits Linear Discriminant Analysis with SVD or Ledoit-Wolf shrinkage.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, fewer than 2 classes, singular covariance, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitlda.solver"></a>`solver` | `lda_solver` |  |
| <a name="fld-fitlda.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-fitlda.tol"></a>`tol` | `real` |  |

### <a name="val-predictlda"></a>`predictLda`

```sml
val predictLda : lda_model -> Tensor.f64 -> Tensor.i64
```

`predictLda model x` predicts class labels for dense feature matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-predictprobalda"></a>`predictProbaLda`

```sml
val predictProbaLda : lda_model -> Tensor.f64 -> Tensor.f64
```

`predictProbaLda model x` predicts posterior class probabilities `[n, K]` for dense matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-transformlda"></a>`transformLda`

```sml
val transformLda : lda_model -> Tensor.f64 -> Tensor.f64
```

`transformLda model x` projects `x` onto the `nComponents` discriminant axes.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-fitqda"></a>`fitQda`

```sml
val fitQda : {regParam : real, tol : real} -> Tensor.f64 * Tensor.i64 -> qda_model
```

`fitQda {regParam, tol} (x, y)` fits Quadratic Discriminant Analysis with per-class covariance regularization.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `regParam`, fewer than 2 classes, singular covariance, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitqda.regparam"></a>`regParam` | `real` |  |
| <a name="fld-fitqda.tol"></a>`tol` | `real` |  |

### <a name="val-predictqda"></a>`predictQda`

```sml
val predictQda : qda_model -> Tensor.f64 -> Tensor.i64
```

`predictQda model x` predicts class labels for dense feature matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-predictprobaqda"></a>`predictProbaQda`

```sml
val predictProbaQda : qda_model -> Tensor.f64 -> Tensor.f64
```

`predictProbaQda model x` predicts posterior class probabilities `[n, K]` for dense matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

## Naive Bayes Classifiers

### <a name="val-fitgaussiannb"></a>`fitGaussianNb`

```sml
val fitGaussianNb : {varSmoothing : real} -> Tensor.f64 * Tensor.i64 -> nb_model
```

`fitGaussianNb {varSmoothing} (x, y)` fits a Gaussian Naive Bayes classifier on dense features `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative `varSmoothing`, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitgaussiannb.varsmoothing"></a>`varSmoothing` | `real` |  |

### <a name="val-partialfitgaussiannb"></a>`partialFitGaussianNb`

```sml
val partialFitGaussianNb : {varSmoothing : real} -> nb_model option -> {x : Tensor.f64, y : Tensor.i64, classes : Tensor.i64 option} -> nb_model
```

`partialFitGaussianNb {varSmoothing} modelOpt {x, y, classes}` updates or initializes a Gaussian Naive Bayes model.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, unseen labels, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partialfitgaussiannb.varsmoothing"></a>`varSmoothing` | `real` |  |

### <a name="val-fitmultinomialnb"></a>`fitMultinomialNb`

```sml
val fitMultinomialNb : {alpha : real, fitPrior : bool} -> MlMatrix.design * Tensor.i64 -> nb_model
```

`fitMultinomialNb {alpha, fitPrior} (x, y)` fits Multinomial Naive Bayes on non-negative count/frequency design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative `alpha`, negative feature values, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitmultinomialnb.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitmultinomialnb.fitprior"></a>`fitPrior` | `bool` |  |

### <a name="val-fitbernoullinb"></a>`fitBernoulliNb`

```sml
val fitBernoulliNb : {alpha : real, binarize : real option, fitPrior : bool} -> MlMatrix.design * Tensor.i64 -> nb_model
```

`fitBernoulliNb {alpha, binarize, fitPrior} (x, y)` fits multivariate Bernoulli Naive Bayes on design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative `alpha`, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitbernoullinb.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitbernoullinb.binarize"></a>`binarize` | `real option` |  |
| <a name="fld-fitbernoullinb.fitprior"></a>`fitPrior` | `bool` |  |

### <a name="val-fitcomplementnb"></a>`fitComplementNb`

```sml
val fitComplementNb : {alpha : real, fitPrior : bool, norm : bool} -> MlMatrix.design * Tensor.i64 -> nb_model
```

`fitComplementNb {alpha, fitPrior, norm} (x, y)` fits Complement Naive Bayes on non-negative design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative `alpha`, negative feature values, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitcomplementnb.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitcomplementnb.fitprior"></a>`fitPrior` | `bool` |  |
| <a name="fld-fitcomplementnb.norm"></a>`norm` | `bool` |  |

### <a name="val-predictnb"></a>`predictNb`

```sml
val predictNb : nb_model -> MlMatrix.design -> Tensor.i64
```

`predictNb model x` predicts class labels for dense or sparse design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-predictprobanb"></a>`predictProbaNb`

```sml
val predictProbaNb : nb_model -> MlMatrix.design -> Tensor.f64
```

`predictProbaNb model x` predicts `[n, K]` posterior probabilities for design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-predictlogprobanb"></a>`predictLogProbaNb`

```sml
val predictLogProbaNb : nb_model -> MlMatrix.design -> Tensor.f64
```

`predictLogProbaNb model x` predicts `[n, K]` normalized log-probabilities for design `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite inputs.

### <a name="val-nbinfo"></a>`nbInfo`

```sml
val nbInfo : nb_model -> {kind : string, classes : Tensor.i64, logPriors : Tensor.f64, featureStats : Tensor.f64, extra : Tensor.f64 option}
```

`nbInfo model` returns the Naive Bayes variant `kind`, `classes`, `logPriors`, `featureStats`, and `extra`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nbinfo.kind"></a>`kind` | `string` |  |
| <a name="fld-nbinfo.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-nbinfo.logpriors"></a>`logPriors` | `Tensor.f64` |  |
| <a name="fld-nbinfo.featurestats"></a>`featureStats` | `Tensor.f64` |  |
| <a name="fld-nbinfo.extra"></a>`extra` | `Tensor.f64 option` |  |

### <a name="val-fromnbspec"></a>`fromNbSpec`

```sml
val fromNbSpec : {kind : string, classes : Tensor.i64, logPriors : Tensor.f64, featureStats : Tensor.f64, extra : Tensor.f64 option} -> nb_model
```

`fromNbSpec {kind, classes, logPriors, featureStats, extra}` reconstructs an [`nb_model`](#type-nb_model) from validated stats.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on unsupported `kind`, shape mismatch, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromnbspec.kind"></a>`kind` | `string` |  |
| <a name="fld-fromnbspec.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-fromnbspec.logpriors"></a>`logPriors` | `Tensor.f64` |  |
| <a name="fld-fromnbspec.featurestats"></a>`featureStats` | `Tensor.f64` |  |
| <a name="fld-fromnbspec.extra"></a>`extra` | `Tensor.f64 option` |  |

## MlPipe Adapters

### <a name="val-aslinearregression"></a>`asLinearRegression`

```sml
val asLinearRegression : {fitIntercept : bool} -> MlPipe.regressor_spec
```

`asLinearRegression cfg` wraps `fitLinearRegression cfg` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aslinearregression.fitintercept"></a>`fitIntercept` | `bool` |  |

### <a name="val-asridge"></a>`asRidge`

```sml
val asRidge : {alpha : real, fitIntercept : bool, tol : real, maxIter : int} -> MlPipe.regressor_spec
```

`asRidge cfg` wraps `fitRidge cfg` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asridge.alpha"></a>`alpha` | `real` |  |
| <a name="fld-asridge.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-asridge.tol"></a>`tol` | `real` |  |
| <a name="fld-asridge.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-aslasso"></a>`asLasso`

```sml
val asLasso : {alpha : real, fitIntercept : bool, tol : real, maxIter : int, positive : bool} -> MlPipe.regressor_spec
```

`asLasso cfg` wraps `fitLasso cfg` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aslasso.alpha"></a>`alpha` | `real` |  |
| <a name="fld-aslasso.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-aslasso.tol"></a>`tol` | `real` |  |
| <a name="fld-aslasso.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-aslasso.positive"></a>`positive` | `bool` |  |

### <a name="val-aselasticnet"></a>`asElasticNet`

```sml
val asElasticNet : {alpha : real, l1Ratio : real, fitIntercept : bool, tol : real, maxIter : int, positive : bool} -> MlPipe.regressor_spec
```

`asElasticNet cfg` wraps `fitElasticNet cfg` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aselasticnet.alpha"></a>`alpha` | `real` |  |
| <a name="fld-aselasticnet.l1ratio"></a>`l1Ratio` | `real` |  |
| <a name="fld-aselasticnet.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-aselasticnet.tol"></a>`tol` | `real` |  |
| <a name="fld-aselasticnet.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-aselasticnet.positive"></a>`positive` | `bool` |  |

### <a name="val-aslogistic"></a>`asLogistic`

```sml
val asLogistic : logistic_config -> MlPipe.classifier_spec
```

`asLogistic cfg` wraps `fitLogistic cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

### <a name="val-asridgeclassifier"></a>`asRidgeClassifier`

```sml
val asRidgeClassifier : {alpha : real, fitIntercept : bool} -> MlPipe.classifier_spec
```

`asRidgeClassifier cfg` wraps `fitRidgeClassifier cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asridgeclassifier.alpha"></a>`alpha` | `real` |  |
| <a name="fld-asridgeclassifier.fitintercept"></a>`fitIntercept` | `bool` |  |

### <a name="val-ashuber"></a>`asHuber`

```sml
val asHuber : {epsilon : real, alpha : real, fitIntercept : bool, maxIter : int, tol : real} -> MlPipe.regressor_spec
```

`asHuber cfg` wraps `fitHuber cfg` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ashuber.epsilon"></a>`epsilon` | `real` |  |
| <a name="fld-ashuber.alpha"></a>`alpha` | `real` |  |
| <a name="fld-ashuber.fitintercept"></a>`fitIntercept` | `bool` |  |
| <a name="fld-ashuber.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-ashuber.tol"></a>`tol` | `real` |  |

### <a name="val-assgdclassifier"></a>`asSgdClassifier`

```sml
val asSgdClassifier : sgd_config -> MlPipe.classifier_spec
```

`asSgdClassifier cfg` wraps `fitSgdClassifier cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

### <a name="val-assgdregressor"></a>`asSgdRegressor`

```sml
val asSgdRegressor : sgd_config -> MlPipe.regressor_spec
```

`asSgdRegressor cfg` wraps `fitSgdRegressor cfg` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

### <a name="val-aslda"></a>`asLda`

```sml
val asLda : {solver : lda_solver, nComponents : int option, tol : real} -> MlPipe.classifier_spec
```

`asLda cfg` wraps `fitLda cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aslda.solver"></a>`solver` | `lda_solver` |  |
| <a name="fld-aslda.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-aslda.tol"></a>`tol` | `real` |  |

### <a name="val-asqda"></a>`asQda`

```sml
val asQda : {regParam : real, tol : real} -> MlPipe.classifier_spec
```

`asQda cfg` wraps `fitQda cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asqda.regparam"></a>`regParam` | `real` |  |
| <a name="fld-asqda.tol"></a>`tol` | `real` |  |

### <a name="val-asgaussiannb"></a>`asGaussianNb`

```sml
val asGaussianNb : {varSmoothing : real} -> MlPipe.classifier_spec
```

`asGaussianNb cfg` wraps `fitGaussianNb cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asgaussiannb.varsmoothing"></a>`varSmoothing` | `real` |  |

### <a name="val-asmultinomialnb"></a>`asMultinomialNb`

```sml
val asMultinomialNb : {alpha : real, fitPrior : bool} -> MlPipe.classifier_spec
```

`asMultinomialNb cfg` wraps `fitMultinomialNb cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asmultinomialnb.alpha"></a>`alpha` | `real` |  |
| <a name="fld-asmultinomialnb.fitprior"></a>`fitPrior` | `bool` |  |

### <a name="val-asbernoullinb"></a>`asBernoulliNb`

```sml
val asBernoulliNb : {alpha : real, binarize : real option, fitPrior : bool} -> MlPipe.classifier_spec
```

`asBernoulliNb cfg` wraps `fitBernoulliNb cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asbernoullinb.alpha"></a>`alpha` | `real` |  |
| <a name="fld-asbernoullinb.binarize"></a>`binarize` | `real option` |  |
| <a name="fld-asbernoullinb.fitprior"></a>`fitPrior` | `bool` |  |

### <a name="val-ascomplementnb"></a>`asComplementNb`

```sml
val asComplementNb : {alpha : real, fitPrior : bool, norm : bool} -> MlPipe.classifier_spec
```

`asComplementNb cfg` wraps `fitComplementNb cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ascomplementnb.alpha"></a>`alpha` | `real` |  |
| <a name="fld-ascomplementnb.fitprior"></a>`fitPrior` | `bool` |  |
| <a name="fld-ascomplementnb.norm"></a>`norm` | `bool` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_linear\_sig.sml; do not edit.</sub>
