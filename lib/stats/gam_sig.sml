(* Penalized spline Generalized Additive Models (`GAM`): P-splines, cubic
   regression splines, natural cubic splines, thin-plate regression splines,
   2D tensor-product smooths, PIRLS, and GCV/UBRE/REML smoothing selection.

   Area: Numerical computing and statistics *)
signature GAM =
sig
  (* Outer smoothing-parameter selection criterion. *)
  datatype criterion =
      CritGcv  (* Generalized cross-validation criterion. *)
    | CritUbre (* Un-Biased Risk Estimator (Mallows' Cp / AIC) criterion. *)
    | CritReml (* Wood (2011) restricted maximum likelihood (REML) criterion. *)

  (* Smooth term specification for a univariate or bivariate predictor. *)
  datatype smooth_spec =
      Bspline of {
        name : string,        (* Smooth term label for reporting. *)
        x : Tensor.f64,       (* 1-D `[n]` predictor tensor. *)
        k : int,              (* Basis dimension before centering (`k >= degree + 1` and `k > penaltyOrder`). *)
        degree : int,         (* B-spline polynomial degree (`degree >= 1`, typically `3`). *)
        penaltyOrder : int    (* Difference penalty order (`penaltyOrder >= 1`, typically `2`). *)
      }
    | Cubic of {
        name : string,        (* Smooth term label for reporting. *)
        x : Tensor.f64,       (* 1-D `[n]` predictor tensor. *)
        k : int               (* Number of quantile knots / basis dimension (`k >= 3`). *)
      }
    | Natural of {
        name : string,        (* Smooth term label for reporting. *)
        x : Tensor.f64,       (* 1-D `[n]` predictor tensor. *)
        k : int               (* Number of quantile knots / basis dimension (`k >= 3`). *)
      }
    | ThinPlate of {
        name : string,        (* Smooth term label for reporting. *)
        x : Tensor.f64,       (* 1-D `[n]` or 2-D `[n, d]` predictor tensor. *)
        k : int,              (* Truncated basis dimension (`k > nullspaceDim`). *)
        m : int option        (* Optional penalty derivative order `m` satisfying `2 * m > d`. *)
      }
    | TensorProd of {
        name : string,        (* Smooth term label for reporting. *)
        x1 : Tensor.f64,      (* First 1-D `[n]` predictor tensor. *)
        x2 : Tensor.f64,      (* Second 1-D `[n]` predictor tensor. *)
        k1 : int,             (* Marginal basis dimension along `x1` (`k1 >= 3`). *)
        k2 : int              (* Marginal basis dimension along `x2` (`k2 >= 3`). *)
      }

  (* New predictor values for evaluating a fitted smooth term in `predictGam`. *)
  datatype predict_smooth =
      PredVec of Tensor.f64               (* Predictor values `[m]` or `[m, d]` matching a 1-D or TPRS smooth. *)
    | PredPair of Tensor.f64 * Tensor.f64 (* Predictor pair `(x1New, x2New)` matching `TensorProd` or 2-D `ThinPlate`. *)

  (* Significance test and effective degrees of freedom row for one smooth term. *)
  type smooth_row = {
    name : string,
    edf : real,
    refDf : real,
    stat : real,
    pValue : real,
    lambda : real vector
  }

  (* Fitted penalized spline generalized additive model. *)
  type gam_fit

  (* `fitGam spec` fits a penalized spline GAM by inner PIRLS and outer GCV/UBRE/REML optimization.

     Supports all exponential-dispersion `Glm.family` distributions and `Glm.link`
     functions with optional prior weights, offsets, parametric covariates, and
     fixed or optimized smoothing parameters (`TensorOptimize.lbfgsB`).

     Raises: `StatsError.Error` on non-finite/empty inputs, shape mismatch, invalid config, unsupported family, or convergence failure.

     Example: `let val x = Tensor.fromList TensorDtype.f64 ([5], [0.0, 0.25, 0.5, 0.75, 1.0]) val y = Tensor.fromList TensorDtype.f64 ([5], [0.0, 0.5, 1.0, 0.5, 0.0]) val fit = fitGam {family = Glm.FamGaussian, link = Glm.LinkCanonical, y = y, xParametric = NONE, parametricNames = NONE, smooths = [Cubic {name = "s(x)", x = x, k = 4}], weights = NONE, offset = NONE, criterion = CritReml, fixedLambda = NONE, maxIter = 50, tol = 1.0e~8, alpha = 0.05} in #converged (summary fit) end` *)
  val fitGam : {
    family : Glm.family,
    link : Glm.link,
    y : Tensor.f64,
    xParametric : Tensor.f64 option,
    parametricNames : string vector option,
    smooths : smooth_spec list,
    weights : Tensor.f64 option,
    offset : Tensor.f64 option,
    criterion : criterion,
    fixedLambda : real list option,
    maxIter : int,
    tol : real,
    alpha : real
  } -> gam_fit

  (* `predictGam fit spec` evaluates `"response"` or `"link"` predictions and Bayesian posterior SEs.

     Raises: `StatsError.Error` on invalid `kind`, shape mismatch, mismatched smooth predictors, or non-finite inputs. *)
  val predictGam : gam_fit -> {
    xParametricNew : Tensor.f64 option,
    smoothNew : predict_smooth list,
    offsetNew : Tensor.f64 option,
    kind : string
  } -> {value : Tensor.f64, se : Tensor.f64}

  (* `smoothTable fit` returns Wood (2013) smooth significance tests and edf for each smooth term. *)
  val smoothTable : gam_fit -> smooth_row vector

  (* `coefTable fit` returns parameter estimates, Bayesian SEs, test statistics, p-values, and CIs for parametric terms. *)
  val coefTable : gam_fit -> Regression.coef_row vector

  (* `effectiveDf fit` returns total effective degrees of freedom `tr(F)` across parametric and smooth terms. *)
  val effectiveDf : gam_fit -> real

  (* `summary fit` returns sample size, edf, deviance, scale, GCV/UBRE/REML scores, log-likelihood, and convergence info. *)
  val summary : gam_fit -> {
    n : int,
    edf : real,
    dfResid : real,
    deviance : real,
    nullDeviance : real,
    devianceExplained : real,
    scale : real,
    gcv : real,
    ubre : real,
    reml : real,
    logLik : real,
    aic : real,
    bic : real,
    iterations : int,
    converged : bool
  }
end
