(* Support vector machines: LIBSVM SMO (`Svc`, `NuSvc`, `Svr`, `NuSvr`,
   `OneClassSvm`) and LIBLINEAR coordinate descent (`LinearSvc`, `LinearSvr`).

   External equivalents: `scikit-learn` (sklearn.svm), `LIBSVM`, `LIBLINEAR`,
   R `e1071::svm`, Julia LIBSVM.jl, Rust `linfa-svm`.

   Area: Machine learning, NLP, and vision *)
signature ML_SVM =
sig
  (* Kernel function family for nonlinear support vector machines. *)
  datatype kernel =
      LinearKernel                                                       (* Linear inner product `x . z`. *)
    | RbfKernel of real option                                           (* Gaussian RBF `exp(-gamma * ||x - z||^2)`; `NONE` resolves `1 / (nFeatures * var(X))`. *)
    | PolyKernel of {degree : int, gamma : real option, coef0 : real}    (* Polynomial `(gamma * (x . z) + coef0)^degree`. *)
    | SigmoidKernel of {gamma : real option, coef0 : real}               (* Hyperbolic tangent `tanh(gamma * (x . z) + coef0)`. *)
    | PrecomputedKernel                                                  (* Precomputed Gram matrix passed directly as `x`. *)

  (* Loss function for linear support vector classification (`LinearSvc`). *)
  datatype linear_loss =
      L1Hinge        (* Standard L1 hinge loss `max(0, 1 - y * f(x))`. *)
    | L2SquaredHinge (* Squared L2 hinge loss `max(0, 1 - y * f(x))^2`. *)

  (* Regularization penalty norm for `LinearSvc`. *)
  datatype linear_penalty =
      PenaltyL2 (* Squared L2 regularization `0.5 * ||w||_2^2`. *)
    | PenaltyL1 (* Sparse L1 regularization `||w||_1`. *)

  (* Configuration for C-Support Vector Classification (`fitSvc`). *)
  type svc_config = {
    c : real,
    kernel : kernel,
    tol : real,
    maxIter : int,
    shrinking : bool,
    cacheSizeMb : real,
    probability : bool,
    seed : Word64.word
  }

  (* Configuration for epsilon-Support Vector Regression (`fitSvr`). *)
  type svr_config = {
    c : real,
    epsilon : real,
    kernel : kernel,
    tol : real,
    maxIter : int,
    shrinking : bool,
    cacheSizeMb : real
  }

  (* Configuration for linear coordinate-descent SVM (`fitLinearSvc`). *)
  type linear_config = {
    c : real,
    loss : linear_loss,
    penalty : linear_penalty,
    fitIntercept : bool,
    tol : real,
    maxIter : int,
    seed : Word64.word
  }

  (* Fitted C-Support Vector Classifier (`Svc`). *)
  type svc_model

  (* Fitted nu-Support Vector Classifier (`NuSvc`). *)
  type nu_svc_model

  (* Fitted epsilon-Support Vector Regressor (`Svr`). *)
  type svr_model

  (* Fitted nu-Support Vector Regressor (`NuSvr`). *)
  type nu_svr_model

  (* Fitted One-Class Support Vector novelty detector (`OneClassSvm`). *)
  type one_class_model

  (* Fitted linear support vector classifier (`LinearSvc`). *)
  type linear_svc_model

  (* Fitted linear support vector regressor (`LinearSvr`). *)
  type linear_svr_model

  (* Default configuration for `fitSvc`: `c = 1.0`, `RbfKernel NONE`, `tol = 1e-3`, `shrinking = true`, `cacheSizeMb = 200.0`, `probability = false`. *)
  val defaultSvcConfig : svc_config

  (* Default configuration for `fitSvr`: `c = 1.0`, `epsilon = 0.1`, `RbfKernel NONE`, `tol = 1e-3`, `shrinking = true`, `cacheSizeMb = 200.0`. *)
  val defaultSvrConfig : svr_config

  (* Default configuration for `fitLinearSvc`: `c = 1.0`, `L2SquaredHinge`, `PenaltyL2`, `fitIntercept = true`, `tol = 1e-4`, `maxIter = 1000`. *)
  val defaultLinearConfig : linear_config

  (* ---- Kernel Classification (`Svc`, `NuSvc`) ---- *)

  (* `fitSvc cfg (x, y)` fits a C-SVC classifier (OvO for > 2 classes) via Fan-Chen-Lin 2nd-order SMO.

     Raises: `MlError.MlError` on invalid configuration, empty/non-finite input, or fewer than 2 classes. *)
  val fitSvc : svc_config -> Tensor.f64 * Tensor.i64 -> svc_model

  (* `predictSvc m x` predicts discrete class labels for rows of `x`.

     Raises: `MlError.MlError` on shape mismatch or non-finite input. *)
  val predictSvc : svc_model -> Tensor.f64 -> Tensor.i64

  (* `decisionFunctionSvc m x` computes raw decision scores (`[n]` for binary, `[n, K]` OvR-reduced for multiclass).

     Raises: `MlError.MlError` on shape mismatch or non-finite input. *)
  val decisionFunctionSvc : svc_model -> Tensor.f64 -> Tensor.f64

  (* `predictProbaSvc m x` predicts calibrated `[n, K]` class probabilities when `probability = true`.

     Raises: `MlError.MlError` if fitted with `probability = false`, on shape mismatch, or non-finite input. *)
  val predictProbaSvc : svc_model -> Tensor.f64 -> Tensor.f64

  (* `svcSupportVectors m` returns support vectors, dual coefficients, intercepts, classes, per-class counts, resolved kernel, and Platt parameters. *)
  val svcSupportVectors : svc_model -> {
    supportIdx : Tensor.i64,
    supportVectors : Tensor.f64,
    dualCoef : Tensor.f64,
    intercept : Tensor.f64,
    classes : Tensor.i64,
    nSupport : Tensor.i64,
    kernel : kernel,
    probA : Tensor.f64 option,
    probB : Tensor.f64 option
  }

  (* `fromSvcSpec spec` validates and reconstructs an opaque `svc_model` from explicit support vectors and coefficients.

     Raises: `MlError.MlError` on inconsistent shapes, non-finite weights, invalid `nSupport`, or limit exceeded. *)
  val fromSvcSpec : {
    supportIdx : Tensor.i64,
    supportVectors : Tensor.f64,
    dualCoef : Tensor.f64,
    intercept : Tensor.f64,
    classes : Tensor.i64,
    nSupport : Tensor.i64,
    kernel : kernel,
    probA : Tensor.f64 option,
    probB : Tensor.f64 option
  } -> svc_model

  (* `svcKktViolation m` returns the maximum dual KKT violation across all fitted OvO binary subproblems. *)
  val svcKktViolation : svc_model -> real

  (* `fitNuSvc cfg (x, y)` fits a nu-SVC classifier (OvO for > 2 classes) via LIBSVM `Solver_NU`.

     Raises: `MlError.MlError` on infeasible `nu`, invalid config, non-finite input, or fewer than 2 classes. *)
  val fitNuSvc : {nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
                 -> Tensor.f64 * Tensor.i64 -> nu_svc_model

  (* `predictNuSvc m x` predicts discrete class labels for rows of `x`.

     Raises: `MlError.MlError` on shape mismatch or non-finite input. *)
  val predictNuSvc : nu_svc_model -> Tensor.f64 -> Tensor.i64

  (* ---- Kernel Regression (`Svr`, `NuSvr`) ---- *)

  (* `fitSvr cfg (x, y)` fits an epsilon-SVR regressor via 2n-variable Fan-Chen-Lin 2nd-order SMO.

     Raises: `MlError.MlError` on invalid configuration, shape mismatch, or non-finite input. *)
  val fitSvr : svr_config -> Tensor.f64 * Tensor.f64 -> svr_model

  (* `predictSvr m x` predicts continuous target values for rows of `x`.

     Raises: `MlError.MlError` on shape mismatch or non-finite input. *)
  val predictSvr : svr_model -> Tensor.f64 -> Tensor.f64

  (* `svrSupportVectors m` returns support vector indices, vectors, dual coefficients, intercept, and resolved kernel. *)
  val svrSupportVectors : svr_model -> {
    supportIdx : Tensor.i64,
    supportVectors : Tensor.f64,
    dualCoef : Tensor.f64,
    intercept : real,
    kernel : kernel
  }

  (* `fromSvrSpec spec` validates and reconstructs an opaque `svr_model` from explicit support vectors and dual coefficients.

     Raises: `MlError.MlError` on inconsistent shapes, non-finite weights, or limit exceeded. *)
  val fromSvrSpec : {
    supportIdx : Tensor.i64,
    supportVectors : Tensor.f64,
    dualCoef : Tensor.f64,
    intercept : real,
    kernel : kernel
  } -> svr_model

  (* `svrKktViolation m` returns the dual KKT optimality violation of fitted SVR model `m`. *)
  val svrKktViolation : svr_model -> real

  (* `fitNuSvr cfg (x, y)` fits a nu-SVR regressor via 2n-variable LIBSVM `Solver_NU`.

     Raises: `MlError.MlError` on invalid `c`/`nu`, shape mismatch, or non-finite input. *)
  val fitNuSvr : {c : real, nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
                 -> Tensor.f64 * Tensor.f64 -> nu_svr_model

  (* `predictNuSvr m x` predicts continuous target values for rows of `x`.

     Raises: `MlError.MlError` on shape mismatch or non-finite input. *)
  val predictNuSvr : nu_svr_model -> Tensor.f64 -> Tensor.f64

  (* ---- One-Class Novelty Detection (`OneClassSvm`) ---- *)

  (* `fitOneClassSvm cfg x` fits a Scholkopf One-Class SVM novelty detector on training samples `x`.

     Raises: `MlError.MlError` on invalid `nu`/config, empty data, or non-finite input. *)
  val fitOneClassSvm : {nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
                       -> Tensor.f64 -> one_class_model

  (* `decisionFunctionOneClass m x` returns signed distance from the learned separating hyperplane (`>= 0` inlier).

     Raises: `MlError.MlError` on shape mismatch or non-finite input. *)
  val decisionFunctionOneClass : one_class_model -> Tensor.f64 -> Tensor.f64

  (* `predictOneClass m x` predicts `+1` for inliers and `~1` for outliers.

     Raises: `MlError.MlError` on shape mismatch or non-finite input. *)
  val predictOneClass : one_class_model -> Tensor.f64 -> Tensor.i64

  (* ---- LIBLINEAR Coordinate Descent (`LinearSvc`, `LinearSvr`) ---- *)

  (* `fitLinearSvc cfg (x, y)` fits a linear SVM classifier (OvR for > 2 classes) over dense or sparse CSR features.

     Raises: `MlError.MlError` on invalid config, empty/non-finite data, or fewer than 2 classes. *)
  val fitLinearSvc : linear_config -> MlMatrix.design * Tensor.i64 -> linear_svc_model

  (* `predictLinearSvc m x` predicts class labels for dense or sparse design matrix `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictLinearSvc : linear_svc_model -> MlMatrix.design -> Tensor.i64

  (* `decisionFunctionLinearSvc m x` computes raw linear decision scores (`[n]` binary, `[n, K]` multiclass).

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val decisionFunctionLinearSvc : linear_svc_model -> MlMatrix.design -> Tensor.f64

  (* `linearSvcParams m` returns the sorted class labels, `[nModels, nFeatures]` weight matrix, and `[nModels]` intercept vector. *)
  val linearSvcParams : linear_svc_model -> {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64}

  (* `fromLinearSvcSpec spec` validates and reconstructs an opaque `linear_svc_model` from classes, weights, and intercepts.

     Raises: `MlError.MlError` on inconsistent shapes, non-finite weights, or fewer than 2 classes. *)
  val fromLinearSvcSpec : {classes : Tensor.i64, coef : Tensor.f64, intercept : Tensor.f64} -> linear_svc_model

  (* `fitLinearSvr cfg (x, y)` fits a linear epsilon-SVR regressor via dual coordinate descent over dense or sparse features.

     Raises: `MlError.MlError` on invalid config, shape mismatch, or non-finite input. *)
  val fitLinearSvr : {c : real, epsilon : real, fitIntercept : bool, tol : real, maxIter : int, seed : Word64.word}
                     -> MlMatrix.design * Tensor.f64 -> linear_svr_model

  (* `predictLinearSvr m x` predicts continuous target values for dense or sparse design matrix `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictLinearSvr : linear_svr_model -> MlMatrix.design -> Tensor.f64

  (* `linearSvrParams m` returns the 1-D `[nFeatures]` weight vector and scalar intercept of `m`. *)
  val linearSvrParams : linear_svr_model -> {coef : Tensor.f64, intercept : real}

  (* `fromLinearSvrSpec spec` validates and reconstructs an opaque `linear_svr_model` from weights and intercept.

     Raises: `MlError.MlError` on empty/non-finite weights or non-1-D coefficient shape. *)
  val fromLinearSvrSpec : {coef : Tensor.f64, intercept : real} -> linear_svr_model

  (* ---- First-Class `MlPipe` Adapters ---- *)

  (* `asSvc cfg` wraps `fitSvc cfg` as a first-class `MlPipe.classifier_spec`. *)
  val asSvc : svc_config -> MlPipe.classifier_spec

  (* `asNuSvc cfg` wraps `fitNuSvc cfg` as a first-class `MlPipe.classifier_spec`. *)
  val asNuSvc : {nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
                -> MlPipe.classifier_spec

  (* `asSvr cfg` wraps `fitSvr cfg` as a first-class `MlPipe.regressor_spec`. *)
  val asSvr : svr_config -> MlPipe.regressor_spec

  (* `asNuSvr cfg` wraps `fitNuSvr cfg` as a first-class `MlPipe.regressor_spec`. *)
  val asNuSvr : {c : real, nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
                -> MlPipe.regressor_spec

  (* `asLinearSvc cfg` wraps `fitLinearSvc cfg` (dense input) as a first-class `MlPipe.classifier_spec`. *)
  val asLinearSvc : linear_config -> MlPipe.classifier_spec

  (* `asLinearSvr cfg` wraps `fitLinearSvr cfg` (dense input) as a first-class `MlPipe.regressor_spec`. *)
  val asLinearSvr : {c : real, epsilon : real, fitIntercept : bool, tol : real, maxIter : int, seed : Word64.word}
                    -> MlPipe.regressor_spec

  (* `asOneClassSvm cfg` wraps `fitOneClassSvm cfg` as a first-class `MlPipe.anomaly_spec`. *)
  val asOneClassSvm : {nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
                      -> MlPipe.anomaly_spec
end
