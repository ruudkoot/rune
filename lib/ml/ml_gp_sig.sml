(* Gaussian process regression and Laplace-approximated classification over a
   composable kernel algebra with ARD length scales and analytical marginal
   likelihood gradients.

   External equivalents: scikit-learn `GaussianProcessRegressor` /
   `GaussianProcessClassifier` / `kernels`, GPflow, GPyTorch, Julia
   GaussianProcesses.jl.

   Area: Machine learning, NLP, and vision *)
signature ML_GP =
sig
  (* Composable positive-semidefinite covariance kernel expression tree. *)
  datatype gp_kernel =
      Rbf of {lengthScale : Tensor.f64, bounds : (real * real) option} (* Squared-exponential RBF kernel with scalar or ARD length scales. *)
    | Matern of {nu : real, lengthScale : Tensor.f64, bounds : (real * real) option} (* Matern covariance kernel supporting `nu` in `{0.5, 1.5, 2.5}`. *)
    | RationalQuadratic of {lengthScale : Tensor.f64, alpha : real, bounds : ((real * real) * (real * real)) option} (* Scale-mixture rational quadratic kernel with length scale and `alpha`. *)
    | ExpSineSquared of {lengthScale : real, periodicity : real} (* Periodic exponential sine-squared kernel with `lengthScale` and `periodicity`. *)
    | DotProduct of {sigma0 : real} (* Non-stationary dot-product kernel `sigma0^2 + x . y`. *)
    | White of {noiseLevel : real, bounds : (real * real) option} (* Independent i.i.d. observation noise kernel adding `noiseLevel` on self-diagonal. *)
    | Constant of {constantValue : real, bounds : (real * real) option} (* Constant variance-scaling kernel returning `constantValue`. *)
    | Sum of gp_kernel * gp_kernel (* Pointwise sum `k1 + k2` of two covariance kernels. *)
    | Product of gp_kernel * gp_kernel (* Pointwise Hadamard product `k1 * k2` of two covariance kernels. *)

  (* Configuration for Gaussian process regression (`fitGpr`). *)
  type gpr_config = {
    kernel : gp_kernel,
    alpha : real,
    nRestartsOptimizer : int,
    normalizeY : bool,
    seed : Word64.word
  }

  (* Configuration for Laplace-approximated Gaussian process classification (`fitGpc`). *)
  type gpc_config = {
    kernel : gp_kernel,
    maxIterPredict : int,
    nRestartsOptimizer : int,
    seed : Word64.word
  }

  (* Fitted Gaussian process regression model. *)
  type gpr_model

  (* Fitted Gaussian process classification model (binary or OvR multiclass). *)
  type gpc_model

  (* Default configuration for Gaussian process regression (`Constant * Rbf`, `alpha = 1e~10`). *)
  val defaultGprConfig : gpr_config

  (* Default configuration for Gaussian process classification (`Constant * Rbf`, `maxIterPredict = 100`). *)
  val defaultGpcConfig : gpc_config

  (* `evalKernel k (x, y)` evaluates cross-covariance matrix `K(x, y)` of shape `[m, n]`.

     Note that `White` kernels contribute `0.0` to cross-covariance `K(x, y)`, while contributing `noiseLevel * I` to training self-covariance `K(x, x)`.

     Raises: `MlError.MlError` on invalid inputs, mismatched feature dimensions, or invalid kernel parameters. *)
  val evalKernel : gp_kernel -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `fitGpr cfg (x, y)` fits a Gaussian process regressor by maximizing log marginal likelihood via L-BFGS-B.

     Uses Cholesky factorization with adaptive diagonal jitter fallback and multi-restart optimization over log-hyperparameter bounds.

     Raises: `MlError.MlError` on invalid config, non-finite inputs, shape mismatch, or singular covariance. *)
  val fitGpr : gpr_config -> Tensor.f64 * Tensor.f64 -> gpr_model

  (* `predictGpr {returnStd, returnCov} model x` computes posterior mean and optional standard deviation or covariance at `x`.

     Raises: `MlError.MlError` on non-finite `x` or feature dimension mismatch. *)
  val predictGpr : {returnStd : bool, returnCov : bool}
                   -> gpr_model -> Tensor.f64
                   -> {mean : Tensor.f64, std : Tensor.f64 option, cov : Tensor.f64 option}

  (* `sampleGpr model {x, nSamples, seed}` draws `nSamples` posterior function realizations of shape `[m, nSamples]` at `x`.

     Raises: `MlError.MlError` on non-positive `nSamples`, non-finite `x`, or feature mismatch. *)
  val sampleGpr : gpr_model -> {x : Tensor.f64, nSamples : int, seed : Word64.word} -> Tensor.f64

  (* `gprLogMarginalLikelihood model` returns the log marginal likelihood of the fitted hyperparameters. *)
  val gprLogMarginalLikelihood : gpr_model -> real

  (* `gprKernel model` returns the fitted kernel with optimized hyperparameters. *)
  val gprKernel : gpr_model -> gp_kernel

  (* `gprInfo model` exposes fitted training state `{xTrain, alpha, choleskyL, kernel, yMean, yStd}` for persistence. *)
  val gprInfo : gpr_model -> {
    xTrain : Tensor.f64,
    alpha : Tensor.f64,
    choleskyL : Tensor.f64,
    kernel : gp_kernel,
    yMean : real,
    yStd : real
  }

  (* `fromGprSpec {xTrain, alpha, choleskyL, kernel, yMean, yStd}` reconstructs a validated `gpr_model` from serialized state.

     Raises: `MlError.MlError` on invalid shapes, non-finite entries, non-positive Cholesky diagonal, or invalid kernel/scale. *)
  val fromGprSpec : {
    xTrain : Tensor.f64,
    alpha : Tensor.f64,
    choleskyL : Tensor.f64,
    kernel : gp_kernel,
    yMean : real,
    yStd : real
  } -> gpr_model

  (* `fitGpc cfg (x, y)` fits a binary or OvR multiclass Gaussian process classifier via Laplace approximation.

     Raises: `MlError.MlError` on invalid config, non-finite inputs, fewer than 2 classes, or singular matrix. *)
  val fitGpc : gpc_config -> Tensor.f64 * Tensor.i64 -> gpc_model

  (* `predictGpc model x` predicts discrete class labels of shape `[m]` for rows of `x`.

     Raises: `MlError.MlError` on non-finite `x` or feature dimension mismatch. *)
  val predictGpc : gpc_model -> Tensor.f64 -> Tensor.i64

  (* `predictProbaGpc model x` predicts calibrated class probabilities of shape `[m, nClasses]` for rows of `x`.

     Raises: `MlError.MlError` on non-finite `x` or feature dimension mismatch. *)
  val predictProbaGpc : gpc_model -> Tensor.f64 -> Tensor.f64

  (* `asGpr cfg` adapts `fitGpr cfg` as an `MlPipe.regressor_spec`. *)
  val asGpr : gpr_config -> MlPipe.regressor_spec

  (* `asGpc cfg` adapts `fitGpc cfg` as an `MlPipe.classifier_spec`. *)
  val asGpc : gpc_config -> MlPipe.classifier_spec
end
