(* Pretty-printing documents and publication tables (`ASCII`, `Markdown`, `LaTeX`,
   and `HTML`) for hypothesis tests, regression, GLMs, GAMs, mixed models,
   econometrics, survival, time series, and Bayesian MCMC diagnostics.

   Area: Numerical computing and statistics

   Equivalents: R `summary()` / `stargazer`; Python `statsmodels` summary tables. *)
signature STATS_PRETTY =
sig
  (* Formatting options controlling numeric precision, width, stars, and intervals. *)
  type print_options = {
    precision : int,
    maxWidth : int,
    showStars : bool,
    showCi : bool
  }

  (* Output markup format selector for `stargazer` multi-model comparison tables. *)
  datatype table_format =
      FormatAscii    (* Aligned plain-text ASCII table with horizontal rules. *)
    | FormatMarkdown (* GitHub-flavored Markdown pipe table. *)
    | FormatLatex    (* LaTeX `tabular` environment with booktabs-style rules. *)
    | FormatHtml     (* HTML `<table>` element with `<thead>`, `<tbody>`, and `<tfoot>`. *)

  (* Tagged fitted model union accepted by `stargazer` side-by-side comparisons. *)
  datatype stargazer_model =
      StargazerOls of Regression.ols_fit       (* OLS, WLS, or GLS linear regression fit. *)
    | StargazerGlm of Glm.glm_fit              (* Generalized linear model fit. *)
    | StargazerGam of Gam.gam_fit              (* Penalized spline generalized additive model fit. *)
    | StargazerLmer of MixedEffects.lmer_fit   (* Linear mixed-effects model fit. *)
    | StargazerIv of Econometrics.iv_fit       (* Instrumental-variables (`2SLS`/`LIML`/`GMM`) fit. *)
    | StargazerPanel of Econometrics.panel_fit (* Static panel regression (`FE`/`RE`/`FD`/`Between`) fit. *)
    | StargazerCox of Survival.cox_fit         (* Cox proportional hazards survival model fit. *)

  (* Default print options (`precision = 4`, `maxWidth = 100`, `showStars = true`, `showCi = true`). *)
  val defaultOptions : print_options

  (* ---- Document Formatters ---- *)

  (* `docTest opts res` formats a `HypothesisTest.test_result` summary document. *)
  val docTest : print_options -> HypothesisTest.test_result -> unit Pretty.doc

  (* `docOls opts fit` formats an OLS/WLS/GLS regression summary and coefficient table. *)
  val docOls : print_options -> Regression.ols_fit -> unit Pretty.doc

  (* `docRobust opts fit` formats a robust M/MM regression coefficient table. *)
  val docRobust : print_options -> Regression.robust_fit -> unit Pretty.doc

  (* `docQuantile opts fit` formats a quantile regression summary, duality gap, and coefficient table. *)
  val docQuantile : print_options -> Regression.quantile_fit -> unit Pretty.doc

  (* `docGlm opts fit` formats a generalized linear model summary, deviance metrics, and coefficient table. *)
  val docGlm : print_options -> Glm.glm_fit -> unit Pretty.doc

  (* `docMnlogit opts fit` formats a multinomial logistic regression summary and coefficient table. *)
  val docMnlogit : print_options -> Glm.mnlogit_fit -> unit Pretty.doc

  (* `docOrdinal opts fit` formats a cumulative-link ordinal regression summary and coefficient table. *)
  val docOrdinal : print_options -> Glm.ordinal_fit -> unit Pretty.doc

  (* `docTobit opts fit` formats a censored Tobit regression summary and coefficient table. *)
  val docTobit : print_options -> Glm.tobit_fit -> unit Pretty.doc

  (* `docHeckman opts fit` formats a Heckman sample-selection summary and coefficient table. *)
  val docHeckman : print_options -> Glm.heckman_fit -> unit Pretty.doc

  (* `docGam opts fit` formats a GAM summary, smooth-term edf table, and parametric coefficients. *)
  val docGam : print_options -> Gam.gam_fit -> unit Pretty.doc

  (* `docLmer opts fit` formats a linear mixed-effects summary, variance components, and fixed effects. *)
  val docLmer : print_options -> MixedEffects.lmer_fit -> unit Pretty.doc

  (* `docGlmer opts fit` formats a generalized linear mixed-effects summary, variance components, and fixed effects. *)
  val docGlmer : print_options -> MixedEffects.glmer_fit -> unit Pretty.doc

  (* `docGee opts fit` formats a GEE summary, QIC metrics, and Liang-Zeger sandwich coefficient table. *)
  val docGee : print_options -> MixedEffects.gee_fit -> unit Pretty.doc

  (* `docIv opts fit` formats an instrumental-variables summary and coefficient table. *)
  val docIv : print_options -> Econometrics.iv_fit -> unit Pretty.doc

  (* `docSystem opts fit` formats a SUR or 3SLS multi-equation system summary and coefficient table. *)
  val docSystem : print_options -> Econometrics.system_fit -> unit Pretty.doc

  (* `docPanel opts fit` formats a static panel regression summary and coefficient table. *)
  val docPanel : print_options -> Econometrics.panel_fit -> unit Pretty.doc

  (* `docAb opts fit` formats an Arellano-Bond dynamic panel GMM summary and coefficient table. *)
  val docAb : print_options -> Econometrics.ab_fit -> unit Pretty.doc

  (* `docDiD opts res` formats a 2x2 difference-in-differences summary document.

     Example: `let val r : Causal.did2x2_result = {att = 3.0, se = 0.5, stat = 6.0, pValue = 0.0, ciLo = 2.02, ciHi = 3.98, n = 40, nTreatedPre = 10, nTreatedPost = 10, nControlPre = 10, nControlPost = 10} in String.isSubstring "3.0000" (render 80 (docDiD defaultOptions r)) end` *)
  val docDiD : print_options -> Causal.did2x2_result -> unit Pretty.doc

  (* `docEventStudy opts res` formats a two-way fixed-effects dynamic event-study summary document. *)
  val docEventStudy : print_options -> Causal.event_study_result -> unit Pretty.doc

  (* `docCallawaySantAnna opts res` formats a Callaway-Sant'Anna staggered DiD summary document. *)
  val docCallawaySantAnna : print_options -> Causal.cs_result -> unit Pretty.doc

  (* `docTreatmentEffect opts res` formats an IPW or AIPW treatment-effect summary document. *)
  val docTreatmentEffect : print_options -> Causal.treatment_effect -> unit Pretty.doc

  (* `docMatch opts res` formats a propensity-score matching summary document. *)
  val docMatch : print_options -> Causal.match_result -> unit Pretty.doc

  (* `docRdd opts res` formats a sharp or fuzzy local-linear RDD summary document.

     Example: `let val r : Causal.rdd_result = {estimate = 3.0, se = 0.5, stat = 6.0, pValue = 0.0, ciLo = 2.02, ciHi = 3.98, bcEstimate = 3.0, robustSe = 0.6, robustStat = 5.0, robustPValue = 0.0, robustCiLo = 1.82, robustCiHi = 4.18, bandwidth = 0.5, biasBandwidth = 0.8, nLeft = 50, nRight = 50, nEffLeft = 20, nEffRight = 20} in String.isSubstring "Conventional" (render 100 (docRdd defaultOptions r)) end` *)
  val docRdd : print_options -> Causal.rdd_result -> unit Pretty.doc

  (* `docMccrary opts res` formats a McCrary running-variable density continuity test summary. *)
  val docMccrary : print_options -> Causal.mccrary_result -> unit Pretty.doc

  (* `docSynth opts res` formats a synthetic control summary, donor weights, and post-treatment effects.

     Example: `let val w = Tensor.fromList TensorDtype.f64 ([2], [0.4, 0.6]) val v = Tensor.fromList TensorDtype.f64 ([1], [1.0]) val r : Causal.synth_result = {weights = w, vWeights = v, preTreated = v, preSynth = v, postTreated = v, postSynth = v, effects = v, avgPostEffect = 4.0, preRmspe = 0.01, postRmspe = 4.0, rmspeRatio = 400.0, placeboPValue = NONE, periodPValues = NONE, converged = true} in String.isSubstring "4.0000" (render 100 (docSynth defaultOptions r)) end` *)
  val docSynth : print_options -> Causal.synth_result -> unit Pretty.doc

  (* `docKm opts fit` formats a Kaplan-Meier survival curve summary, median survival, and step table. *)
  val docKm : print_options -> Survival.km_fit -> unit Pretty.doc

  (* `docCox opts fit` formats a Cox proportional hazards summary, hazard ratios, and coefficient table. *)
  val docCox : print_options -> Survival.cox_fit -> unit Pretty.doc

  (* `docFineGray opts fit` formats a Fine-Gray competing-risks subdistribution hazard summary and table. *)
  val docFineGray : print_options -> Survival.fine_gray_fit -> unit Pretty.doc

  (* `docAft opts fit` formats a parametric AFT survival model summary and coefficient table. *)
  val docAft : print_options -> Survival.aft_fit -> unit Pretty.doc

  (* `docFrailty opts fit` formats a shared Gamma frailty Cox model summary and coefficient table. *)
  val docFrailty : print_options -> Survival.frailty_fit -> unit Pretty.doc

  (* `docArima opts fit` formats an ARIMA/SARIMAX model summary and coefficient table. *)
  val docArima : print_options -> TimeSeries.arima_fit -> unit Pretty.doc

  (* `docEts opts fit` formats an exponential smoothing (`ETS`) state-space summary and parameters. *)
  val docEts : print_options -> TimeSeries.ets_fit -> unit Pretty.doc

  (* `docVar opts fit` formats a vector autoregression (`VAR`) summary and residual covariance matrix. *)
  val docVar : print_options -> TimeSeries.var_fit -> unit Pretty.doc

  (* `docSvar opts fit` formats a structural VAR (`SVAR`) log-likelihood and impact matrix summary. *)
  val docSvar : print_options -> TimeSeries.svar_fit -> unit Pretty.doc

  (* `docVecm opts fit` formats a vector error-correction (`VECM`) rank, adjustment, and cointegration summary. *)
  val docVecm : print_options -> TimeSeries.vecm_fit -> unit Pretty.doc

  (* `docGarch opts fit` formats a univariate GARCH volatility summary and parameter table. *)
  val docGarch : print_options -> TimeSeries.garch_fit -> unit Pretty.doc

  (* `docDccGarch opts fit` formats a multivariate DCC-GARCH volatility summary and parameters. *)
  val docDccGarch : print_options -> TimeSeries.dcc_garch_fit -> unit Pretty.doc

  (* `docInferenceData opts idata` formats MCMC `inference_data` chain dimensions and posterior summaries. *)
  val docInferenceData : print_options -> Mcmc.inference_data -> unit Pretty.doc

  (* `docMcmcSummary opts rows` formats ArviZ/Stan posterior parameter summary diagnostics. *)
  val docMcmcSummary : print_options -> McmcDiag.param_summary vector -> unit Pretty.doc

  (* `docLoo opts loo` formats PSIS-LOO-CV predictive accuracy and Pareto-k tail diagnostics. *)
  val docLoo : print_options -> McmcDiag.loo_result -> unit Pretty.doc

  (* ---- String Renderers & Stargazer Tables ---- *)

  (* `render width doc` renders `doc` to a string wrapped at `width` columns (minimum 20).

     Example: `render 80 (Pretty.text "stats") = "stats"` *)
  val render : int -> unit Pretty.doc -> string

  (* `renderTest opts res` renders `docTest opts res` as a formatted string. *)
  val renderTest : print_options -> HypothesisTest.test_result -> string

  (* `renderOls opts fit` renders `docOls opts fit` as a formatted string. *)
  val renderOls : print_options -> Regression.ols_fit -> string

  (* `renderRobust opts fit` renders `docRobust opts fit` as a formatted string. *)
  val renderRobust : print_options -> Regression.robust_fit -> string

  (* `renderQuantile opts fit` renders `docQuantile opts fit` as a formatted string. *)
  val renderQuantile : print_options -> Regression.quantile_fit -> string

  (* `renderGlm opts fit` renders `docGlm opts fit` as a formatted string. *)
  val renderGlm : print_options -> Glm.glm_fit -> string

  (* `renderGam opts fit` renders `docGam opts fit` as a formatted string. *)
  val renderGam : print_options -> Gam.gam_fit -> string

  (* `renderLmer opts fit` renders `docLmer opts fit` as a formatted string. *)
  val renderLmer : print_options -> MixedEffects.lmer_fit -> string

  (* `renderGlmer opts fit` renders `docGlmer opts fit` as a formatted string. *)
  val renderGlmer : print_options -> MixedEffects.glmer_fit -> string

  (* `renderGee opts fit` renders `docGee opts fit` as a formatted string. *)
  val renderGee : print_options -> MixedEffects.gee_fit -> string

  (* `renderIv opts fit` renders `docIv opts fit` as a formatted string. *)
  val renderIv : print_options -> Econometrics.iv_fit -> string

  (* `renderPanel opts fit` renders `docPanel opts fit` as a formatted string. *)
  val renderPanel : print_options -> Econometrics.panel_fit -> string

  (* `renderDiD opts res` renders `docDiD opts res` as a formatted string. *)
  val renderDiD : print_options -> Causal.did2x2_result -> string

  (* `renderEventStudy opts res` renders `docEventStudy opts res` as a formatted string. *)
  val renderEventStudy : print_options -> Causal.event_study_result -> string

  (* `renderCallawaySantAnna opts res` renders `docCallawaySantAnna opts res` as a formatted string. *)
  val renderCallawaySantAnna : print_options -> Causal.cs_result -> string

  (* `renderTreatmentEffect opts res` renders `docTreatmentEffect opts res` as a formatted string. *)
  val renderTreatmentEffect : print_options -> Causal.treatment_effect -> string

  (* `renderMatch opts res` renders `docMatch opts res` as a formatted string. *)
  val renderMatch : print_options -> Causal.match_result -> string

  (* `renderRdd opts res` renders `docRdd opts res` as a formatted string. *)
  val renderRdd : print_options -> Causal.rdd_result -> string

  (* `renderMccrary opts res` renders `docMccrary opts res` as a formatted string. *)
  val renderMccrary : print_options -> Causal.mccrary_result -> string

  (* `renderSynth opts res` renders `docSynth opts res` as a formatted string. *)
  val renderSynth : print_options -> Causal.synth_result -> string

  (* `renderKm opts fit` renders `docKm opts fit` as a formatted string. *)
  val renderKm : print_options -> Survival.km_fit -> string

  (* `renderCox opts fit` renders `docCox opts fit` as a formatted string. *)
  val renderCox : print_options -> Survival.cox_fit -> string

  (* `renderAft opts fit` renders `docAft opts fit` as a formatted string. *)
  val renderAft : print_options -> Survival.aft_fit -> string

  (* `renderArima opts fit` renders `docArima opts fit` as a formatted string. *)
  val renderArima : print_options -> TimeSeries.arima_fit -> string

  (* `renderVar opts fit` renders `docVar opts fit` as a formatted string. *)
  val renderVar : print_options -> TimeSeries.var_fit -> string

  (* `renderGarch opts fit` renders `docGarch opts fit` as a formatted string. *)
  val renderGarch : print_options -> TimeSeries.garch_fit -> string

  (* `renderInferenceData opts idata` renders `docInferenceData opts idata` as a formatted string. *)
  val renderInferenceData : print_options -> Mcmc.inference_data -> string

  (* `renderMcmcSummary opts rows` renders `docMcmcSummary opts rows` as a formatted string. *)
  val renderMcmcSummary : print_options -> McmcDiag.param_summary vector -> string

  (* `renderLoo opts loo` renders `docLoo opts loo` as a formatted string. *)
  val renderLoo : print_options -> McmcDiag.loo_result -> string

  (* `stargazer format models` formats a side-by-side multi-model regression table under `defaultOptions`.

     Raises: `StatsError.Error` if `models` is empty or contains empty model names. *)
  val stargazer : table_format -> (string * stargazer_model) list -> string

  (* `stargazerWith opts format models` formats a side-by-side multi-model regression table using `opts`.

     Raises: `StatsError.Error` if `models` is empty or contains empty model names. *)
  val stargazerWith : print_options -> table_format -> (string * stargazer_model) list -> string
end
