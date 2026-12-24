(* Bomb-bounded versioned `.rstat` persistence combining RFC 8785 canonical JSON
   metadata with `.safetensors` tensor payloads across `lib/stats` models and
   `Mcmc.inference_data`.

   External equivalents: Python `skops`, `safetensors`, `arviz` persistence.

   Area: Mathematics, time, and finance *)
signature STATS_PERSIST =
sig
  (* Snapshot of a fitted OLS, WLS, or GLS linear regression model (`Regression.ols_fit`). *)
  type ols_snapshot = {
    coefTable : Regression.coef_row vector,
    params : Tensor.f64,
    covParams : Tensor.f64,
    fittedValues : Tensor.f64,
    residuals : Tensor.f64,
    summary : {
      n : int,
      rank : int,
      dfModel : int,
      dfResid : int,
      rSquared : real,
      adjRSquared : real,
      fStat : real,
      fPValue : real,
      logLik : real,
      aic : real,
      aicc : real,
      bic : real,
      sigma : real
    }
  }

  (* Snapshot of a fitted generalized linear model (`Glm.glm_fit`). *)
  type glm_snapshot = {
    coefTable : Regression.coef_row vector,
    residuals : Tensor.f64,
    summary : {
      n : int,
      dfNull : int,
      dfResid : int,
      deviance : real,
      nullDeviance : real,
      pearsonChi2 : real,
      dispersion : real,
      theta : real option,
      logLik : real,
      aic : real,
      aicc : real,
      bic : real,
      pseudoR2McFadden : real,
      pseudoR2Nagelkerke : real,
      iterations : int,
      converged : bool
    }
  }

  (* Snapshot of a fitted penalized spline generalized additive model (`Gam.gam_fit`). *)
  type gam_snapshot = {
    coefTable : Regression.coef_row vector,
    smoothTable : Gam.smooth_row vector,
    effectiveDf : real,
    summary : {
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
  }

  (* Snapshot of a fitted linear mixed-effects model (`MixedEffects.lmer_fit`). *)
  type lmer_snapshot = {
    fixedEffects : MixedEffects.fixed_effect_row vector,
    randomEffects : MixedEffects.random_effect_block vector,
    varianceComponents : MixedEffects.var_comp_row vector,
    icc : {adjusted : real, unadjusted : real},
    params : Tensor.f64,
    covParams : Tensor.f64,
    fitted : Tensor.f64,
    residuals : Tensor.f64,
    summary : {
      n : int,
      p : int,
      q : int,
      nGroups : int vector,
      reml : bool,
      sigma : real,
      logLik : real,
      deviance : real,
      aic : real,
      bic : real,
      remlGradientNorm : real,
      iterations : int,
      converged : bool
    }
  }

  (* Snapshot of a fitted generalized linear mixed-effects model (`MixedEffects.glmer_fit`). *)
  type glmer_snapshot = {
    fixedEffects : MixedEffects.fixed_effect_row vector,
    randomEffects : MixedEffects.random_effect_block vector,
    varianceComponents : MixedEffects.var_comp_row vector,
    summary : {
      n : int,
      p : int,
      q : int,
      nGroups : int vector,
      nAgq : int,
      dispersion : real,
      logLik : real,
      deviance : real,
      aic : real,
      bic : real,
      iterations : int,
      converged : bool
    }
  }

  (* Snapshot of a fitted Cox proportional hazards model (`Survival.cox_fit`). *)
  type cox_snapshot = {
    coefTable : Regression.coef_row vector,
    params : Tensor.f64,
    covParams : Tensor.f64,
    linearPredictors : Tensor.f64,
    summary : {
      n : int,
      nEvents : int,
      rank : int,
      logLik : real,
      nullLogLik : real,
      lrtStat : real,
      lrtPValue : real,
      scoreStat : real,
      scorePValue : real,
      waldStat : real,
      waldPValue : real,
      concordance : real,
      concordanceSe : real,
      scoreNorm : real,
      iterations : int,
      converged : bool
    }
  }

  (* Snapshot of a fitted parametric AFT survival model (`Survival.aft_fit`). *)
  type aft_snapshot = {
    coefTable : Regression.coef_row vector,
    params : Tensor.f64,
    scale : real,
    shape : real option,
    covParams : Tensor.f64,
    summary : {
      dist : Survival.aft_dist,
      n : int,
      nEvents : int,
      scale : real,
      scaleSe : real,
      shape : real option,
      logLik : real,
      nullLogLik : real,
      lrtStat : real,
      lrtPValue : real,
      aic : real,
      bic : real,
      scoreNorm : real,
      iterations : int,
      converged : bool
    }
  }

  (* Snapshot of a fitted ARIMA or SARIMAX model (`TimeSeries.arima_fit`). *)
  type arima_snapshot = {
    coefTable : Regression.coef_row vector,
    params : {
      ar : Tensor.f64,
      ma : Tensor.f64,
      sar : Tensor.f64,
      sma : Tensor.f64,
      trend : real option,
      exog : Tensor.f64 option
    },
    residuals : Tensor.f64,
    fitted : Tensor.f64,
    summary : {
      order : TimeSeries.arima_order,
      seasonal : TimeSeries.seasonal_order,
      n : int,
      nEff : int,
      sigma2 : real,
      logLik : real,
      aic : real,
      aicc : real,
      bic : real,
      converged : bool
    }
  }

  (* Snapshot of a fitted VAR or VARX model (`TimeSeries.var_fit`). *)
  type var_snapshot = {
    coefs : {
      coefs : Tensor.f64,
      intercept : Tensor.f64 option,
      cov : Tensor.f64
    },
    residuals : Tensor.f64,
    summary : {
      lags : int,
      k : int,
      nObs : int,
      logLik : real,
      aic : real,
      bic : real,
      hqic : real,
      fpe : real,
      isStable : bool
    }
  }

  (* Snapshot of a fitted univariate GARCH-family model (`TimeSeries.garch_fit`). *)
  type garch_snapshot = {
    coefTable : Regression.coef_row vector,
    qmlCoefTable : Regression.coef_row vector,
    volatility : Tensor.f64,
    residuals : Tensor.f64,
    stdResiduals : Tensor.f64,
    summary : {
      model : TimeSeries.garch_model,
      dist : TimeSeries.garch_dist,
      p : int,
      q : int,
      n : int,
      logLik : real,
      aic : real,
      bic : real,
      persistence : real,
      converged : bool
    }
  }

  (* Persistable statistical model snapshots and Bayesian `Mcmc.inference_data` values. *)
  datatype model =
      Ols of ols_snapshot              (* OLS, WLS, or GLS linear regression snapshot. *)
    | Glm of glm_snapshot              (* Generalized linear model snapshot. *)
    | Gam of gam_snapshot              (* Penalized spline GAM snapshot. *)
    | Lmer of lmer_snapshot            (* Linear mixed-effects model snapshot. *)
    | Glmer of glmer_snapshot          (* Generalized linear mixed-effects model snapshot. *)
    | Cox of cox_snapshot              (* Cox proportional hazards model snapshot. *)
    | Aft of aft_snapshot              (* Parametric accelerated failure time model snapshot. *)
    | Arima of arima_snapshot          (* ARIMA / SARIMAX model snapshot. *)
    | Var of var_snapshot              (* Vector autoregression model snapshot. *)
    | Garch of garch_snapshot          (* GARCH volatility model snapshot. *)
    | InferenceData of Mcmc.inference_data (* Full Bayesian MCMC `inference_data`. *)

  (* Parsed `.rstat` container header metadata and tensor directory without payload decoding. *)
  type rstat_header = {
    version : int,
    modelType : string,
    metadata : (string * string) list,
    tensors : TensorSafetensors.entry_info list
  }

  (* Current `.rstat` binary container format version (`1`). *)
  val formatVersion : int

  (* `modelTypeName m` returns the canonical string identifier for `m`.

     Example: `let val idata = {nChains = 1, nDraws = 1, posterior = [("mu", Tensor.ones TensorDtype.f64 [1, 1])], logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE} in modelTypeName (InferenceData idata) = "InferenceData" end` *)
  val modelTypeName : model -> string

  (* ---- Container Inspection & Generic Serialization ---- *)

  (* `inspectHeader lim bytes` parses and validates the `.rstat` header and tensor directory without decoding payloads.

     Raises: `StatsError.Error` on invalid container header, malformed JSON, or exceeded limits. *)
  val inspectHeader : StatsError.limits -> Word8Vector.vector -> rstat_header

  (* `inspectSource lim src` reads and validates only the `.rstat` header and `.safetensors` directory from `src`.

     Raises: `StatsError.Error` on invalid format or exceeded limits, or `IO.Io` on read error. *)
  val inspectSource : StatsError.limits -> ByteSource.source -> rstat_header

  (* `inspectFile lim path` inspects the `.rstat` header at `path` in bounded memory.

     Raises: `StatsError.Error` on invalid format or exceeded limits, or `IO.Io` if `path` cannot be opened. *)
  val inspectFile : StatsError.limits -> string -> rstat_header

  (* `encode m` serializes `m` as a versioned `.rstat` byte vector combining canonical JSON and `.safetensors` weights.

     Raises: `StatsError.Error` if `m` contains non-finite values or cannot be serialized.

     Example: `let val idata = {nChains = 1, nDraws = 2, posterior = [("mu", Tensor.fromList TensorDtype.f64 ([1, 2], [1.0, 2.0]))], logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE} val bytes = encode (InferenceData idata) val hdr = inspectHeader StatsError.defaultLimits bytes in #version hdr = 1 andalso #modelType hdr = "InferenceData" end` *)
  val encode : model -> Word8Vector.vector

  (* `decode lim bytes` validates limits and reconstructs a `model` from `.rstat` `bytes`.

     Raises: `StatsError.Error` on invalid format, exceeded limits, non-finite weights, or shape mismatch. *)
  val decode : StatsError.limits -> Word8Vector.vector -> model

  (* `readSource lim src` validates limits and reconstructs a `model` from random-access `src`.

     Raises: `StatsError.Error` on invalid or oversized payload, or `IO.Io` on truncated input. *)
  val readSource : StatsError.limits -> ByteSource.source -> model

  (* `readFile lim path` reads and reconstructs a `model` from `.rstat` file `path` under `lim`.

     Raises: `StatsError.Error` on invalid or oversized payload, or `IO.Io` if `path` cannot be opened. *)
  val readFile : StatsError.limits -> string -> model

  (* `writeFile (path, m)` atomically encodes and writes `m` as `.rstat` to `path`.

     Raises: `StatsError.Error` on serialization failure, or `IO.Io` if `path` cannot be written. *)
  val writeFile : string * model -> unit

  (* ---- Snapshot Extractors & Per-Model Conveniences ---- *)

  (* `snapshotOls fit` extracts a serializable `ols_snapshot` from `fit`. *)
  val snapshotOls : Regression.ols_fit -> ols_snapshot

  (* `snapshotGlm fit` extracts a serializable `glm_snapshot` from `fit`. *)
  val snapshotGlm : Glm.glm_fit -> glm_snapshot

  (* `snapshotGam fit` extracts a serializable `gam_snapshot` from `fit`. *)
  val snapshotGam : Gam.gam_fit -> gam_snapshot

  (* `snapshotLmer fit` extracts a serializable `lmer_snapshot` from `fit`. *)
  val snapshotLmer : MixedEffects.lmer_fit -> lmer_snapshot

  (* `snapshotGlmer fit` extracts a serializable `glmer_snapshot` from `fit`. *)
  val snapshotGlmer : MixedEffects.glmer_fit -> glmer_snapshot

  (* `snapshotCox fit` extracts a serializable `cox_snapshot` from `fit`. *)
  val snapshotCox : Survival.cox_fit -> cox_snapshot

  (* `snapshotAft fit` extracts a serializable `aft_snapshot` from `fit`. *)
  val snapshotAft : Survival.aft_fit -> aft_snapshot

  (* `snapshotArima fit` extracts a serializable `arima_snapshot` from `fit`. *)
  val snapshotArima : TimeSeries.arima_fit -> arima_snapshot

  (* `snapshotVar fit` extracts a serializable `var_snapshot` from `fit`. *)
  val snapshotVar : TimeSeries.var_fit -> var_snapshot

  (* `snapshotGarch fit` extracts a serializable `garch_snapshot` from `fit`. *)
  val snapshotGarch : TimeSeries.garch_fit -> garch_snapshot

  (* `encodeOls fit` encodes `fit` directly into `.rstat` bytes.

     Raises: `StatsError.Error` on non-finite values or serialization failure. *)
  val encodeOls : Regression.ols_fit -> Word8Vector.vector

  (* `decodeOls lim bytes` decodes an OLS `.rstat` payload into `ols_snapshot`.

     Raises: `StatsError.Error` on invalid format, wrong model type, exceeded limits, or non-finite values. *)
  val decodeOls : StatsError.limits -> Word8Vector.vector -> ols_snapshot

  (* `encodeGlm fit` encodes `fit` directly into `.rstat` bytes.

     Raises: `StatsError.Error` on non-finite values or serialization failure. *)
  val encodeGlm : Glm.glm_fit -> Word8Vector.vector

  (* `decodeGlm lim bytes` decodes a GLM `.rstat` payload into `glm_snapshot`.

     Raises: `StatsError.Error` on invalid format, wrong model type, exceeded limits, or non-finite values. *)
  val decodeGlm : StatsError.limits -> Word8Vector.vector -> glm_snapshot

  (* `encodeGam fit` encodes `fit` directly into `.rstat` bytes.

     Raises: `StatsError.Error` on non-finite values or serialization failure. *)
  val encodeGam : Gam.gam_fit -> Word8Vector.vector

  (* `decodeGam lim bytes` decodes a GAM `.rstat` payload into `gam_snapshot`.

     Raises: `StatsError.Error` on invalid format, wrong model type, exceeded limits, or non-finite values. *)
  val decodeGam : StatsError.limits -> Word8Vector.vector -> gam_snapshot

  (* `encodeLmer fit` encodes `fit` directly into `.rstat` bytes.

     Raises: `StatsError.Error` on non-finite values or serialization failure. *)
  val encodeLmer : MixedEffects.lmer_fit -> Word8Vector.vector

  (* `decodeLmer lim bytes` decodes an `lmer` `.rstat` payload into `lmer_snapshot`.

     Raises: `StatsError.Error` on invalid format, wrong model type, exceeded limits, or non-finite values. *)
  val decodeLmer : StatsError.limits -> Word8Vector.vector -> lmer_snapshot

  (* `encodeGlmer fit` encodes `fit` directly into `.rstat` bytes.

     Raises: `StatsError.Error` on non-finite values or serialization failure. *)
  val encodeGlmer : MixedEffects.glmer_fit -> Word8Vector.vector

  (* `decodeGlmer lim bytes` decodes a `glmer` `.rstat` payload into `glmer_snapshot`.

     Raises: `StatsError.Error` on invalid format, wrong model type, exceeded limits, or non-finite values. *)
  val decodeGlmer : StatsError.limits -> Word8Vector.vector -> glmer_snapshot

  (* `encodeCox fit` encodes `fit` directly into `.rstat` bytes.

     Raises: `StatsError.Error` on non-finite values or serialization failure. *)
  val encodeCox : Survival.cox_fit -> Word8Vector.vector

  (* `decodeCox lim bytes` decodes a Cox PH `.rstat` payload into `cox_snapshot`.

     Raises: `StatsError.Error` on invalid format, wrong model type, exceeded limits, or non-finite values. *)
  val decodeCox : StatsError.limits -> Word8Vector.vector -> cox_snapshot

  (* `encodeAft fit` encodes `fit` directly into `.rstat` bytes.

     Raises: `StatsError.Error` on non-finite values or serialization failure. *)
  val encodeAft : Survival.aft_fit -> Word8Vector.vector

  (* `decodeAft lim bytes` decodes an AFT `.rstat` payload into `aft_snapshot`.

     Raises: `StatsError.Error` on invalid format, wrong model type, exceeded limits, or non-finite values. *)
  val decodeAft : StatsError.limits -> Word8Vector.vector -> aft_snapshot

  (* `encodeArima fit` encodes `fit` directly into `.rstat` bytes.

     Raises: `StatsError.Error` on non-finite values or serialization failure. *)
  val encodeArima : TimeSeries.arima_fit -> Word8Vector.vector

  (* `decodeArima lim bytes` decodes an ARIMA/SARIMAX `.rstat` payload into `arima_snapshot`.

     Raises: `StatsError.Error` on invalid format, wrong model type, exceeded limits, or non-finite values. *)
  val decodeArima : StatsError.limits -> Word8Vector.vector -> arima_snapshot

  (* `encodeVar fit` encodes `fit` directly into `.rstat` bytes.

     Raises: `StatsError.Error` on non-finite values or serialization failure. *)
  val encodeVar : TimeSeries.var_fit -> Word8Vector.vector

  (* `decodeVar lim bytes` decodes a VAR/VARX `.rstat` payload into `var_snapshot`.

     Raises: `StatsError.Error` on invalid format, wrong model type, exceeded limits, or non-finite values. *)
  val decodeVar : StatsError.limits -> Word8Vector.vector -> var_snapshot

  (* `encodeGarch fit` encodes `fit` directly into `.rstat` bytes.

     Raises: `StatsError.Error` on non-finite values or serialization failure. *)
  val encodeGarch : TimeSeries.garch_fit -> Word8Vector.vector

  (* `decodeGarch lim bytes` decodes a GARCH `.rstat` payload into `garch_snapshot`.

     Raises: `StatsError.Error` on invalid format, wrong model type, exceeded limits, or non-finite values. *)
  val decodeGarch : StatsError.limits -> Word8Vector.vector -> garch_snapshot

  (* `encodeInferenceData idata` encodes `idata` directly into `.rstat` bytes.

     Raises: `StatsError.Error` on non-finite values, shape mismatch, or serialization failure. *)
  val encodeInferenceData : Mcmc.inference_data -> Word8Vector.vector

  (* `decodeInferenceData lim bytes` decodes an `InferenceData` `.rstat` payload into `Mcmc.inference_data`.

     Raises: `StatsError.Error` on invalid format, wrong model type, exceeded limits, or non-finite values. *)
  val decodeInferenceData : StatsError.limits -> Word8Vector.vector -> Mcmc.inference_data

  (* `readInferenceDataFile lim path` reads and decodes `Mcmc.inference_data` from `.rstat` file `path`.

     Raises: `StatsError.Error` on invalid or oversized payload, or `IO.Io` if `path` cannot be opened. *)
  val readInferenceDataFile : StatsError.limits -> string -> Mcmc.inference_data

  (* `writeInferenceDataFile (path, idata)` atomically writes `idata` as `.rstat` to `path`.

     Raises: `StatsError.Error` on serialization failure, or `IO.Io` if `path` cannot be written. *)
  val writeInferenceDataFile : string * Mcmc.inference_data -> unit
end
