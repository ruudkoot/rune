(* Linear models for regression and classification, coordinate-descent sparse
   regularization paths, discriminant analysis, online SGD learners, and Naive
   Bayes classifiers with dense and sparse CSR support.

   External equivalents: scikit-learn sklearn.linear_model,
   sklearn.discriminant_analysis, sklearn.naive_bayes, sklearn.kernel_ridge,
   `LIBLINEAR`, R `glmnet`/`MASS::lda`, Julia MLJLinearModels.jl.

   Area: Machine learning, NLP, and vision *)
signature ML_LINEAR =
sig
  (* ---- Configuration Types & Abstract Models ---- *)

  (* Regularization penalty selector for logistic regression and SGD models. *)
  datatype penalty =
      PenaltyNone              (* Unregularized empirical risk minimization. *)
    | PenaltyL2                (* Ridge L2 regularization `0.5 * ||w||_2^2`. *)
    | PenaltyL1                (* Lasso L1 sparsity-inducing regularization `||w||_1`. *)
    | PenaltyElasticNet of real (* Combined L1/L2 ElasticNet with `l1Ratio` in `[0, 1]`. *)

  (* Loss function selector for stochastic gradient descent estimators. *)
  datatype sgd_loss =
      SgdHinge         (* Linear SVM hinge loss `max(0, 1 - y * z)`. *)
    | SgdLogLoss       (* Binary or OvR logistic log-loss `ln(1 + exp(-y * z))`. *)
    | SgdModifiedHuber (* Smooth quadratically regularized hinge loss. *)
    | SgdSquaredError  (* Ordinary squared error `0.5 * (y - z)^2`. *)
    | SgdHuber of real (* Linear-tail Huber regression loss with threshold `epsilon > 0`. *)

  (* Covariance solver selector for Linear Discriminant Analysis (`fitLda`). *)
  datatype lda_solver =
      LdaSvd                (* Economy SVD without forming the full covariance matrix. *)
    | LdaLsqr of real option (* Covariance solver with optional shrinkage (`NONE` = Ledoit-Wolf). *)

  (* Fitted ordinary least squares linear regression model. *)
  type linear_reg_model

  (* Fitted L2-regularized Ridge regression model. *)
  type ridge_model

  (* Fitted L1/ElasticNet/LARS sparse linear regression model. *)
  type lasso_model

  (* Fitted binary or multinomial logistic regression classifier. *)
  type logistic_model

  (* Fitted Ridge classification model using `+/-1` target encoding. *)
  type ridge_classifier_model

  (* Fitted outlier-robust Huber regression model with joint scale estimation. *)
  type huber_model

  (* Fitted pinball-loss quantile regression model. *)
  type quantile_model

  (* Fitted RANSAC robust linear regression model. *)
  type ransac_model

  (* Fitted dual kernel Ridge regression model. *)
  type kernel_ridge_model

  (* Fitted online/stochastic gradient descent linear classifier. *)
  type sgd_classifier_model

  (* Fitted online/stochastic gradient descent linear regressor. *)
  type sgd_regressor_model

  (* Fitted Passive-Aggressive online linear classifier. *)
  type passive_aggressive_model

  (* Fitted Linear Discriminant Analysis (LDA) classifier and projector. *)
  type lda_model

  (* Fitted Quadratic Discriminant Analysis (QDA) classifier. *)
  type qda_model

  (* Fitted Naive Bayes classifier (Gaussian, Multinomial, Bernoulli, or Complement). *)
  type nb_model

  (* Configuration for `fitLogistic` and `asLogistic`. *)
  type logistic_config = {
    penalty : penalty,     (* Regularization penalty type. *)
    c : real,              (* Inverse regularization strength (`c > 0`). *)
    fitIntercept : bool,   (* Whether to fit an unpenalized intercept term. *)
    tol : real,            (* Stopping tolerance on gradient norm (`tol > 0`). *)
    maxIter : int          (* Maximum outer optimizer iterations (`maxIter >= 1`). *)
  }

  (* Configuration for `fitSgdClassifier`, `fitSgdRegressor`, and partial fits. *)
  type sgd_config = {
    loss : sgd_loss,       (* Surrogate loss function minimized per sample. *)
    penalty : penalty,     (* Regularization penalty (`PenaltyNone`, `L2`, `L1`, or `ElasticNet`). *)
    alpha : real,          (* Regularization multiplier (`alpha >= 0`). *)
    eta0 : real,           (* Initial step size (`eta0 > 0`). *)
    learningRate : string, (* Schedule: `"constant"`, `"optimal"`, `"invscaling"`, or `"adaptive"`. *)
    fitIntercept : bool,   (* Whether to include a learnable intercept bias. *)
    maxIter : int,         (* Maximum passes over the training set (`maxIter >= 1`). *)
    tol : real,            (* Early-stopping epoch loss improvement threshold (`tol >= 0`). *)
    seed : Word64.word     (* Deterministic PRNG seed for per-epoch sample shuffling. *)
  }

  (* ---- Ordinary Least Squares & Ridge Regression ---- *)

  (* `fitLinearRegression {fitIntercept} (x, y)` fits OLS regression via `Lapack.lstsq` on 1-D or 2-D targets `y`.

     Raises: `MlError.MlError` on invalid shapes, empty data, or non-finite inputs. *)
  val fitLinearRegression : {fitIntercept : bool} -> Tensor.f64 * Tensor.f64 -> linear_reg_model

  (* `predictLinearRegression model x` predicts 1-D or 2-D targets for dense matrix `x`.

     Raises: `MlError.MlError` on feature mismatch, invalid shapes, or non-finite inputs. *)
  val predictLinearRegression : linear_reg_model -> Tensor.f64 -> Tensor.f64

  (* `linearRegParams model` returns the fitted weight tensor `coef` and `intercept` vector. *)
  val linearRegParams : linear_reg_model -> {coef : Tensor.f64, intercept : Tensor.f64}

  (* `fromLinearRegSpec {coef, intercept}` reconstructs a `linear_reg_model` from validated weights.

     Raises: `MlError.MlError` on invalid shapes, non-finite values, or exceeded limits. *)
  val fromLinearRegSpec : {coef : Tensor.f64, intercept : Tensor.f64} -> linear_reg_model

  (* `fitRidge {alpha, fitIntercept, tol, maxIter} (x, y)` fits Ridge regression on dense or sparse design `x`.

     Raises: `MlError.MlError` on negative `alpha`, invalid shapes, or non-finite inputs. *)
  val fitRidge : {alpha : real, fitIntercept : bool, tol : real, maxIter : int} -> MlMatrix.design * Tensor.f64 -> ridge_model

  (* `fitRidgeCv {alphas, fitIntercept} (x, y)` selects the best `alpha` by exact Golub-Heath-Wahba LOO GCV.

     Raises: `MlError.MlError` on empty or negative `alphas`, invalid shapes, or non-finite inputs. *)
  val fitRidgeCv : {alphas : real list, fitIntercept : bool} -> Tensor.f64 * Tensor.f64 -> {model : ridge_model, bestAlpha : real, cvScores : real list}

  (* `predictRidge model x` predicts targets for dense or sparse design matrix `x`.

     Raises: `MlError.MlError` on feature mismatch, invalid shapes, or non-finite inputs. *)
  val predictRidge : ridge_model -> MlMatrix.design -> Tensor.f64

  (* `ridgeParams model` returns fitted `coef`, `intercept`, and regularization `alpha`. *)
  val ridgeParams : ridge_model -> {coef : Tensor.f64, intercept : Tensor.f64, alpha : real}

  (* `fromRidgeSpec {coef, intercept, alpha}` reconstructs a `ridge_model` from validated parameters.

     Raises: `MlError.MlError` on negative `alpha`, invalid shapes, or non-finite values. *)
  val fromRidgeSpec : {coef : Tensor.f64, intercept : Tensor.f64, alpha : real} -> ridge_model

  (* ---- Sparse Regularization: Lasso, ElasticNet, Paths & LARS ---- *)

  (* `fitLasso {alpha, fitIntercept, tol, maxIter, positive} (x, y)` fits L1 Lasso regression via active-set coordinate descent.

     Raises: `MlError.MlError` on invalid configuration, shape mismatch, or non-finite inputs. *)
  val fitLasso : {alpha : real, fitIntercept : bool, tol : real, maxIter : int, positive : bool} -> Tensor.f64 * Tensor.f64 -> lasso_model

  (* `fitElasticNet {alpha, l1Ratio, fitIntercept, tol, maxIter, positive} (x, y)` fits ElasticNet via coordinate descent.

     Raises: `MlError.MlError` on invalid `alpha`/`l1Ratio`, shape mismatch, or non-finite inputs. *)
  val fitElasticNet : {alpha : real, l1Ratio : real, fitIntercept : bool, tol : real, maxIter : int, positive : bool} -> Tensor.f64 * Tensor.f64 -> lasso_model

  (* `predictLasso model x` predicts 1-D targets for dense feature matrix `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictLasso : lasso_model -> Tensor.f64 -> Tensor.f64

  (* `lassoParams model` returns fitted `coef`, `intercept`, certified `dualGap`, and `nIter`. *)
  val lassoParams : lasso_model -> {coef : Tensor.f64, intercept : Tensor.f64, dualGap : real, nIter : int}

  (* `fromLassoSpec {coef, intercept, dualGap, nIter}` reconstructs a `lasso_model` from validated weights.

     Raises: `MlError.MlError` on invalid shapes, negative `dualGap`/`nIter`, or non-finite values. *)
  val fromLassoSpec : {coef : Tensor.f64, intercept : Tensor.f64, dualGap : real, nIter : int} -> lasso_model

  (* `lassoPath {alphas, nAlphas, eps, tol, maxIter} (x, y)` computes the Lasso regularization path with warm starts.

     Raises: `MlError.MlError` on invalid path parameters, shape mismatch, or non-finite inputs. *)
  val lassoPath : {alphas : real list option, nAlphas : int, eps : real, tol : real, maxIter : int} -> Tensor.f64 * Tensor.f64 -> {alphas : Tensor.f64, coefs : Tensor.f64}

  (* `enetPath {alphas, nAlphas, eps, l1Ratio, tol, maxIter} (x, y)` computes the ElasticNet regularization path.

     Raises: `MlError.MlError` on invalid `l1Ratio` or path parameters, shape mismatch, or non-finite inputs. *)
  val enetPath : {alphas : real list option, nAlphas : int, eps : real, l1Ratio : real, tol : real, maxIter : int} -> Tensor.f64 * Tensor.f64 -> {alphas : Tensor.f64, coefs : Tensor.f64}

  (* `fitLars {nNonZeroCoefs, fitIntercept} (x, y)` computes a Least Angle Regression (LARS) linear model.

     Raises: `MlError.MlError` on invalid `nNonZeroCoefs`, shape mismatch, or non-finite inputs. *)
  val fitLars : {nNonZeroCoefs : int option, fitIntercept : bool} -> Tensor.f64 * Tensor.f64 -> lasso_model

  (* ---- Logistic Regression & Ridge Classifier ---- *)

  (* Default configuration for `fitLogistic` (L2 penalty, `c = 1.0`, `fitIntercept = true`). *)
  val defaultLogisticConfig : logistic_config

  (* `fitLogistic cfg (x, y)` fits binary or multinomial logistic regression on dense or sparse design `x`.

     Raises: `MlError.MlError` on invalid config, fewer than 2 classes, shape mismatch, or non-finite inputs. *)
  val fitLogistic : logistic_config -> MlMatrix.design * Tensor.i64 -> logistic_model

  (* `predictLogistic model x` predicts class labels for dense or sparse design `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictLogistic : logistic_model -> MlMatrix.design -> Tensor.i64

  (* `predictProbaLogistic model x` predicts calibrated `[n, K]` class probabilities for design `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictProbaLogistic : logistic_model -> MlMatrix.design -> Tensor.f64

  (* `decisionFunctionLogistic model x` computes raw linear logits (`[n]` binary or `[n, K]` multiclass).

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val decisionFunctionLogistic : logistic_model -> MlMatrix.design -> Tensor.f64

  (* `logisticParams model` returns fitted `classes`, `coef`, `intercept`, and iteration count `nIter`. *)
  val logisticParams : logistic_model -> {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64, nIter : int}

  (* `fromLogisticSpec {classes, coef, intercept}` reconstructs a `logistic_model` from validated parameters.

     Raises: `MlError.MlError` on invalid class/weight shapes, duplicate classes, or non-finite values. *)
  val fromLogisticSpec : {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64} -> logistic_model

  (* `fitRidgeClassifier {alpha, fitIntercept} (x, y)` fits a Ridge linear classifier over `+/-1` encoded labels.

     Raises: `MlError.MlError` on negative `alpha`, fewer than 2 classes, or non-finite inputs. *)
  val fitRidgeClassifier : {alpha : real, fitIntercept : bool} -> MlMatrix.design * Tensor.i64 -> ridge_classifier_model

  (* `predictRidgeClassifier model x` predicts class labels for dense or sparse design `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictRidgeClassifier : ridge_classifier_model -> MlMatrix.design -> Tensor.i64

  (* `decisionFunctionRidgeClassifier model x` computes signed margins (`[n]` binary or `[n, K]` multiclass).

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val decisionFunctionRidgeClassifier : ridge_classifier_model -> MlMatrix.design -> Tensor.f64

  (* `ridgeClassifierParams model` returns fitted `classes`, `coef`, `intercept`, and `alpha`. *)
  val ridgeClassifierParams : ridge_classifier_model -> {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64, alpha : real}

  (* `fromRidgeClassifierSpec {classes, coef, intercept, alpha}` reconstructs a `ridge_classifier_model`.

     Raises: `MlError.MlError` on negative `alpha`, invalid shapes, or non-finite values. *)
  val fromRidgeClassifierSpec : {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64, alpha : real} -> ridge_classifier_model

  (* ---- Robust & Kernel Linear Regression ---- *)

  (* `fitHuber {epsilon, alpha, fitIntercept, maxIter, tol} (x, y)` fits outlier-robust Huber regression.

     Raises: `MlError.MlError` on `epsilon <= 1`, negative `alpha`, shape mismatch, or non-finite inputs. *)
  val fitHuber : {epsilon : real, alpha : real, fitIntercept : bool, maxIter : int, tol : real} -> Tensor.f64 * Tensor.f64 -> huber_model

  (* `predictHuber model x` predicts 1-D targets for dense matrix `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictHuber : huber_model -> Tensor.f64 -> Tensor.f64

  (* `huberParams model` returns fitted `coef`, `intercept`, and estimated residual `scale`. *)
  val huberParams : huber_model -> {coef : Tensor.f64, intercept : real, scale : real}

  (* `fromHuberSpec {coef, intercept, scale}` reconstructs a `huber_model` from validated parameters.

     Raises: `MlError.MlError` on non-positive `scale`, invalid shapes, or non-finite values. *)
  val fromHuberSpec : {coef : Tensor.f64, intercept : real, scale : real} -> huber_model

  (* `fitQuantile {quantile, alpha, fitIntercept, maxIter, tol} (x, y)` fits L1-regularized pinball quantile regression.

     Raises: `MlError.MlError` on `quantile` outside `(0, 1)`, negative `alpha`, or non-finite inputs. *)
  val fitQuantile : {quantile : real, alpha : real, fitIntercept : bool, maxIter : int, tol : real} -> Tensor.f64 * Tensor.f64 -> quantile_model

  (* `predictQuantile model x` predicts conditional quantile targets for dense matrix `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictQuantile : quantile_model -> Tensor.f64 -> Tensor.f64

  (* `quantileRegParams model` returns fitted `coef` and `intercept`. *)
  val quantileRegParams : quantile_model -> {coef : Tensor.f64, intercept : real}

  (* `fromQuantileRegSpec {coef, intercept}` reconstructs a `quantile_model` from validated parameters.

     Raises: `MlError.MlError` on invalid shapes or non-finite values. *)
  val fromQuantileRegSpec : {coef : Tensor.f64, intercept : real} -> quantile_model

  (* `fitRansac {minSamples, residualThreshold, maxTrials, seed} (x, y)` fits a consensus OLS model rejecting outliers.

     Raises: `MlError.MlError` on invalid `minSamples`/`residualThreshold`/`maxTrials` or non-finite inputs. *)
  val fitRansac : {minSamples : int option, residualThreshold : real option, maxTrials : int, seed : Word64.word} -> Tensor.f64 * Tensor.f64 -> ransac_model

  (* `predictRansac model x` predicts 1-D targets using the final inlier refit.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictRansac : ransac_model -> Tensor.f64 -> Tensor.f64

  (* `ransacInliers model` returns the 1-D training inlier boolean mask. *)
  val ransacInliers : ransac_model -> Tensor.mask

  (* `fitKernelRidge {alpha, kernel, gamma, degree, coef0} (x, y)` fits dual kernel Ridge regression.

     Raises: `MlError.MlError` on unknown `kernel`, negative `alpha`, invalid parameters, or non-finite inputs. *)
  val fitKernelRidge : {alpha : real, kernel : string, gamma : real option, degree : int, coef0 : real} -> Tensor.f64 * Tensor.f64 -> kernel_ridge_model

  (* `predictKernelRidge model x` predicts 1-D or 2-D targets for dense matrix `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictKernelRidge : kernel_ridge_model -> Tensor.f64 -> Tensor.f64

  (* ---- Online Stochastic Gradient, Perceptron & Passive-Aggressive ---- *)

  (* Default configuration for `fitSgdClassifier` and `fitSgdRegressor`. *)
  val defaultSgdConfig : sgd_config

  (* `fitSgdClassifier cfg (x, y)` fits a linear classifier via stochastic gradient descent on dense or sparse `x`.

     Raises: `MlError.MlError` on invalid config, fewer than 2 classes, shape mismatch, or non-finite inputs. *)
  val fitSgdClassifier : sgd_config -> MlMatrix.design * Tensor.i64 -> sgd_classifier_model

  (* `partialFitSgdClassifier cfg modelOpt {x, y, classes}` performs one online epoch updating or initializing a classifier.

     Raises: `MlError.MlError` on invalid config, unseen labels, shape mismatch, or non-finite inputs. *)
  val partialFitSgdClassifier : sgd_config -> sgd_classifier_model option -> {x : MlMatrix.design, y : Tensor.i64, classes : Tensor.i64 option} -> sgd_classifier_model

  (* `predictSgdClassifier model x` predicts class labels for dense or sparse design `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictSgdClassifier : sgd_classifier_model -> MlMatrix.design -> Tensor.i64

  (* `decisionFunctionSgdClassifier model x` computes raw margins (`[n]` binary or `[n, K]` multiclass).

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val decisionFunctionSgdClassifier : sgd_classifier_model -> MlMatrix.design -> Tensor.f64

  (* `sgdClassifierParams model` returns fitted `classes`, `coef`, and `intercept`. *)
  val sgdClassifierParams : sgd_classifier_model -> {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64}

  (* `fromSgdClassifierSpec {classes, coef, intercept}` reconstructs an `sgd_classifier_model`.

     Raises: `MlError.MlError` on invalid shapes, duplicate classes, or non-finite values. *)
  val fromSgdClassifierSpec : {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64} -> sgd_classifier_model

  (* `fitSgdRegressor cfg (x, y)` fits a linear regressor via stochastic gradient descent on dense or sparse `x`.

     Raises: `MlError.MlError` on invalid config, shape mismatch, or non-finite inputs. *)
  val fitSgdRegressor : sgd_config -> MlMatrix.design * Tensor.f64 -> sgd_regressor_model

  (* `partialFitSgdRegressor cfg modelOpt (x, y)` performs one online epoch updating or initializing a regressor.

     Raises: `MlError.MlError` on invalid config, shape mismatch, or non-finite inputs. *)
  val partialFitSgdRegressor : sgd_config -> sgd_regressor_model option -> MlMatrix.design * Tensor.f64 -> sgd_regressor_model

  (* `predictSgdRegressor model x` predicts 1-D targets for dense or sparse design `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictSgdRegressor : sgd_regressor_model -> MlMatrix.design -> Tensor.f64

  (* `sgdRegressorParams model` returns fitted `coef` and `intercept`. *)
  val sgdRegressorParams : sgd_regressor_model -> {coef : Tensor.f64, intercept : real}

  (* `fromSgdRegressorSpec {coef, intercept}` reconstructs an `sgd_regressor_model`.

     Raises: `MlError.MlError` on invalid shapes or non-finite values. *)
  val fromSgdRegressorSpec : {coef : Tensor.f64, intercept : real} -> sgd_regressor_model

  (* `fitPerceptron {alpha, fitIntercept, maxIter, tol, seed} (x, y)` fits a Rosenblatt Perceptron classifier.

     Raises: `MlError.MlError` on invalid config, fewer than 2 classes, or non-finite inputs. *)
  val fitPerceptron : {alpha : real, fitIntercept : bool, maxIter : int, tol : real, seed : Word64.word} -> MlMatrix.design * Tensor.i64 -> sgd_classifier_model

  (* `fitPassiveAggressiveClassifier {c, fitIntercept, maxIter, tol, loss, seed} (x, y)` fits a Passive-Aggressive classifier.

     Raises: `MlError.MlError` on invalid `c` or `loss`, fewer than 2 classes, or non-finite inputs. *)
  val fitPassiveAggressiveClassifier : {c : real, fitIntercept : bool, maxIter : int, tol : real, loss : string, seed : Word64.word} -> MlMatrix.design * Tensor.i64 -> passive_aggressive_model

  (* `predictPassiveAggressive model x` predicts class labels for dense or sparse design `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictPassiveAggressive : passive_aggressive_model -> MlMatrix.design -> Tensor.i64

  (* ---- Linear & Quadratic Discriminant Analysis ---- *)

  (* `fitLda {solver, nComponents, tol} (x, y)` fits Linear Discriminant Analysis with SVD or Ledoit-Wolf shrinkage.

     Raises: `MlError.MlError` on invalid config, fewer than 2 classes, singular covariance, or non-finite inputs. *)
  val fitLda : {solver : lda_solver, nComponents : int option, tol : real} -> Tensor.f64 * Tensor.i64 -> lda_model

  (* `predictLda model x` predicts class labels for dense feature matrix `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictLda : lda_model -> Tensor.f64 -> Tensor.i64

  (* `predictProbaLda model x` predicts posterior class probabilities `[n, K]` for dense matrix `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictProbaLda : lda_model -> Tensor.f64 -> Tensor.f64

  (* `transformLda model x` projects `x` onto the `nComponents` discriminant axes.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val transformLda : lda_model -> Tensor.f64 -> Tensor.f64

  (* `fitQda {regParam, tol} (x, y)` fits Quadratic Discriminant Analysis with per-class covariance regularization.

     Raises: `MlError.MlError` on invalid `regParam`, fewer than 2 classes, singular covariance, or non-finite inputs. *)
  val fitQda : {regParam : real, tol : real} -> Tensor.f64 * Tensor.i64 -> qda_model

  (* `predictQda model x` predicts class labels for dense feature matrix `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictQda : qda_model -> Tensor.f64 -> Tensor.i64

  (* `predictProbaQda model x` predicts posterior class probabilities `[n, K]` for dense matrix `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictProbaQda : qda_model -> Tensor.f64 -> Tensor.f64

  (* ---- Naive Bayes Classifiers ---- *)

  (* `fitGaussianNb {varSmoothing} (x, y)` fits a Gaussian Naive Bayes classifier on dense features `x`.

     Raises: `MlError.MlError` on negative `varSmoothing`, shape mismatch, or non-finite inputs. *)
  val fitGaussianNb : {varSmoothing : real} -> Tensor.f64 * Tensor.i64 -> nb_model

  (* `partialFitGaussianNb {varSmoothing} modelOpt {x, y, classes}` updates or initializes a Gaussian Naive Bayes model.

     Raises: `MlError.MlError` on invalid config, unseen labels, shape mismatch, or non-finite inputs. *)
  val partialFitGaussianNb : {varSmoothing : real} -> nb_model option -> {x : Tensor.f64, y : Tensor.i64, classes : Tensor.i64 option} -> nb_model

  (* `fitMultinomialNb {alpha, fitPrior} (x, y)` fits Multinomial Naive Bayes on non-negative count/frequency design `x`.

     Raises: `MlError.MlError` on negative `alpha`, negative feature values, or non-finite inputs. *)
  val fitMultinomialNb : {alpha : real, fitPrior : bool} -> MlMatrix.design * Tensor.i64 -> nb_model

  (* `fitBernoulliNb {alpha, binarize, fitPrior} (x, y)` fits multivariate Bernoulli Naive Bayes on design `x`.

     Raises: `MlError.MlError` on negative `alpha`, shape mismatch, or non-finite inputs. *)
  val fitBernoulliNb : {alpha : real, binarize : real option, fitPrior : bool} -> MlMatrix.design * Tensor.i64 -> nb_model

  (* `fitComplementNb {alpha, fitPrior, norm} (x, y)` fits Complement Naive Bayes on non-negative design `x`.

     Raises: `MlError.MlError` on negative `alpha`, negative feature values, or non-finite inputs. *)
  val fitComplementNb : {alpha : real, fitPrior : bool, norm : bool} -> MlMatrix.design * Tensor.i64 -> nb_model

  (* `predictNb model x` predicts class labels for dense or sparse design `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictNb : nb_model -> MlMatrix.design -> Tensor.i64

  (* `predictProbaNb model x` predicts `[n, K]` posterior probabilities for design `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictProbaNb : nb_model -> MlMatrix.design -> Tensor.f64

  (* `predictLogProbaNb model x` predicts `[n, K]` normalized log-probabilities for design `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite inputs. *)
  val predictLogProbaNb : nb_model -> MlMatrix.design -> Tensor.f64

  (* `nbInfo model` returns the Naive Bayes variant `kind`, `classes`, `logPriors`, `featureStats`, and `extra`. *)
  val nbInfo : nb_model -> {kind : string, classes : Tensor.i64, logPriors : Tensor.f64, featureStats : Tensor.f64, extra : Tensor.f64 option}

  (* `fromNbSpec {kind, classes, logPriors, featureStats, extra}` reconstructs an `nb_model` from validated stats.

     Raises: `MlError.MlError` on unsupported `kind`, shape mismatch, or non-finite values. *)
  val fromNbSpec : {kind : string, classes : Tensor.i64, logPriors : Tensor.f64, featureStats : Tensor.f64, extra : Tensor.f64 option} -> nb_model

  (* ---- MlPipe Adapters ---- *)

  (* `asLinearRegression cfg` wraps `fitLinearRegression cfg` as an `MlPipe.regressor_spec`. *)
  val asLinearRegression : {fitIntercept : bool} -> MlPipe.regressor_spec

  (* `asRidge cfg` wraps `fitRidge cfg` as an `MlPipe.regressor_spec`. *)
  val asRidge : {alpha : real, fitIntercept : bool, tol : real, maxIter : int} -> MlPipe.regressor_spec

  (* `asLasso cfg` wraps `fitLasso cfg` as an `MlPipe.regressor_spec`. *)
  val asLasso : {alpha : real, fitIntercept : bool, tol : real, maxIter : int, positive : bool} -> MlPipe.regressor_spec

  (* `asElasticNet cfg` wraps `fitElasticNet cfg` as an `MlPipe.regressor_spec`. *)
  val asElasticNet : {alpha : real, l1Ratio : real, fitIntercept : bool, tol : real, maxIter : int, positive : bool} -> MlPipe.regressor_spec

  (* `asLogistic cfg` wraps `fitLogistic cfg` as an `MlPipe.classifier_spec`. *)
  val asLogistic : logistic_config -> MlPipe.classifier_spec

  (* `asRidgeClassifier cfg` wraps `fitRidgeClassifier cfg` as an `MlPipe.classifier_spec`. *)
  val asRidgeClassifier : {alpha : real, fitIntercept : bool} -> MlPipe.classifier_spec

  (* `asHuber cfg` wraps `fitHuber cfg` as an `MlPipe.regressor_spec`. *)
  val asHuber : {epsilon : real, alpha : real, fitIntercept : bool, maxIter : int, tol : real} -> MlPipe.regressor_spec

  (* `asSgdClassifier cfg` wraps `fitSgdClassifier cfg` as an `MlPipe.classifier_spec`. *)
  val asSgdClassifier : sgd_config -> MlPipe.classifier_spec

  (* `asSgdRegressor cfg` wraps `fitSgdRegressor cfg` as an `MlPipe.regressor_spec`. *)
  val asSgdRegressor : sgd_config -> MlPipe.regressor_spec

  (* `asLda cfg` wraps `fitLda cfg` as an `MlPipe.classifier_spec`. *)
  val asLda : {solver : lda_solver, nComponents : int option, tol : real} -> MlPipe.classifier_spec

  (* `asQda cfg` wraps `fitQda cfg` as an `MlPipe.classifier_spec`. *)
  val asQda : {regParam : real, tol : real} -> MlPipe.classifier_spec

  (* `asGaussianNb cfg` wraps `fitGaussianNb cfg` as an `MlPipe.classifier_spec`. *)
  val asGaussianNb : {varSmoothing : real} -> MlPipe.classifier_spec

  (* `asMultinomialNb cfg` wraps `fitMultinomialNb cfg` as an `MlPipe.classifier_spec`. *)
  val asMultinomialNb : {alpha : real, fitPrior : bool} -> MlPipe.classifier_spec

  (* `asBernoulliNb cfg` wraps `fitBernoulliNb cfg` as an `MlPipe.classifier_spec`. *)
  val asBernoulliNb : {alpha : real, binarize : real option, fitPrior : bool} -> MlPipe.classifier_spec

  (* `asComplementNb cfg` wraps `fitComplementNb cfg` as an `MlPipe.classifier_spec`. *)
  val asComplementNb : {alpha : real, fitPrior : bool, norm : bool} -> MlPipe.classifier_spec
end
