(* Shared pure-SML Linear and Quadratic Discriminant Analysis (`LDA` and `QDA`)
   with optional Ledoit-Wolf / constant covariance shrinkage, prior class
   probabilities, posterior classification, and Fisher canonical variates.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `G03` (`g03da`, `g03db`, `g03dc`); R `MASS::lda`,
   `MASS::qda`; scikit-learn `LinearDiscriminantAnalysis`,
   `QuadraticDiscriminantAnalysis`. *)
signature STATS_DISCRIM =
sig
  (* Immutable fitted Linear Discriminant Analysis model. *)
  type lda_fit

  (* Immutable fitted Quadratic Discriminant Analysis model. *)
  type qda_fit

  (* `fitLda spec` fits a Linear Discriminant Analysis model over `[n, p]` features `x` and `[n]` class labels `y`.

     Optional `priors` must sum to `1.0` with one positive probability per sorted distinct class; optional `shrinkage` in `[0, 1]` blends the pooled covariance toward its scaled diagonal.

     Raises: `StatsError.Error` on shape mismatch, fewer than 2 classes, invalid priors/shrinkage, singular covariance, or limit violation.

     Equivalents: NAG `g03da`, `g03dc`; R `MASS::lda`; scikit-learn `LinearDiscriminantAnalysis`. *)
  val fitLda : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.i64,
    priors : RealVector.vector option,
    shrinkage : real option
  } -> lda_fit

  (* `predictLda fit xNew` assigns each row of `xNew` to the maximum-posterior class label.

     Raises: `StatsError.Error` on feature dimension mismatch or non-finite input. *)
  val predictLda : lda_fit -> Tensor.f64 -> Tensor.i64

  (* `predictProbaLda fit xNew` returns `[m, nClasses]` posterior class probabilities for rows of `xNew`.

     Raises: `StatsError.Error` on feature dimension mismatch or non-finite input. *)
  val predictProbaLda : lda_fit -> Tensor.f64 -> Tensor.f64

  (* `transformLda fit {xNew, nComponents}` projects `xNew` onto up to `min(nClasses - 1, p)` Fisher linear discriminant axes.

     Raises: `StatsError.Error` on invalid `nComponents`, feature mismatch, or non-finite input. *)
  val transformLda : lda_fit -> {xNew : Tensor.f64, nComponents : int option} -> Tensor.f64

  (* `ldaSummary fit` returns sorted class labels, priors, class means `[k, p]`, pooled covariance `[p, p]`, discriminant scalings `[p, r]`, and explained variance ratios. *)
  val ldaSummary : lda_fit -> {
    classes : Tensor.i64,
    priors : Tensor.f64,
    means : Tensor.f64,
    pooledCov : Tensor.f64,
    scalings : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    nSamples : int,
    nFeatures : int
  }

  (* `fitQda spec` fits a Quadratic Discriminant Analysis model with per-class covariances regularized by `regParam in [0, 1]`.

     Raises: `StatsError.Error` on shape mismatch, fewer than 2 classes, any class with `< 2` points, invalid priors/`regParam`, singular class covariance, or limit violation.

     Equivalents: NAG `g03da`, `g03dc`; R `MASS::qda`; scikit-learn `QuadraticDiscriminantAnalysis`. *)
  val fitQda : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.i64,
    priors : RealVector.vector option,
    regParam : real
  } -> qda_fit

  (* `predictQda fit xNew` assigns each row of `xNew` to the maximum-posterior QDA class label.

     Raises: `StatsError.Error` on feature dimension mismatch or non-finite input. *)
  val predictQda : qda_fit -> Tensor.f64 -> Tensor.i64

  (* `predictProbaQda fit xNew` returns `[m, nClasses]` QDA posterior class probabilities for rows of `xNew`.

     Raises: `StatsError.Error` on feature dimension mismatch or non-finite input. *)
  val predictProbaQda : qda_fit -> Tensor.f64 -> Tensor.f64

  (* `qdaSummary fit` returns sorted class labels, priors, class means `[k, p]`, and class covariances `[k, p, p]`. *)
  val qdaSummary : qda_fit -> {
    classes : Tensor.i64,
    priors : Tensor.f64,
    means : Tensor.f64,
    covariances : Tensor.f64,
    nSamples : int,
    nFeatures : int
  }
end
