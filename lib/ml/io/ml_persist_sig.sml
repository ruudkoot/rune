(* Bomb-bounded versioned `.rml` model persistence combining RFC 8785 canonical
   JSON metadata with `.safetensors` binary tensor weights.

   External equivalents: Python `skops`, `joblib`/`safetensors`, Julia
   MLJ.save.

   Area: Machine learning, NLP, and vision *)
signature ML_PERSIST =
sig
  (* Persistable `lib/ml` fitted model, transformer, or calibrator values. *)
  datatype model =
      LinearRegression of MlLinear.linear_reg_model           (* Ordinary least squares linear regressor. *)
    | Ridge of MlLinear.ridge_model                         (* L2-regularized Ridge regressor. *)
    | Lasso of MlLinear.lasso_model                         (* L1/ElasticNet/LARS sparse regressor. *)
    | LogisticRegression of MlLinear.logistic_model         (* Binary or multinomial logistic classifier. *)
    | RidgeClassifier of MlLinear.ridge_classifier_model    (* Ridge linear classifier. *)
    | Huber of MlLinear.huber_model                         (* Outlier-robust Huber regressor. *)
    | Quantile of MlLinear.quantile_model                   (* Pinball quantile linear regressor. *)
    | SgdClassifier of MlLinear.sgd_classifier_model        (* Online SGD linear classifier. *)
    | SgdRegressor of MlLinear.sgd_regressor_model          (* Online SGD linear regressor. *)
    | Nb of MlLinear.nb_model                               (* Gaussian/Multinomial/Bernoulli/Complement Naive Bayes. *)
    | StandardScaler of MlPreproc.standard_scaler           (* Zero-mean / unit-variance scaler. *)
    | MinMaxScaler of MlPreproc.min_max_scaler              (* Affine min-max range scaler. *)
    | RobustScaler of MlPreproc.robust_scaler               (* Median and IQR robust scaler. *)
    | MaxAbsScaler of MlPreproc.max_abs_scaler              (* Maximum-absolute-value scaler. *)
    | QuantileTransformer of MlPreproc.quantile_transformer (* Monotonic quantile marginal transformer. *)
    | PowerTransformer of MlPreproc.power_transformer       (* Yeo-Johnson or Box-Cox power transformer. *)
    | LabelEncoder of MlPreproc.label_encoder               (* Bijective string class label encoder. *)
    | OneHotEncoder of MlPreproc.one_hot_encoder            (* Categorical one-hot indicator encoder. *)
    | OrdinalEncoder of MlPreproc.ordinal_encoder           (* Integer-indexed categorical ordinal encoder. *)
    | SimpleImputer of MlPreproc.simple_imputer             (* Univariate missing-value imputer. *)
    | DtClassifier of MlTree.dt_classifier                  (* CART decision tree classifier. *)
    | DtRegressor of MlTree.dt_regressor                    (* CART decision tree regressor. *)
    | RfClassifier of MlTree.rf_classifier                  (* Random Forest classifier. *)
    | RfRegressor of MlTree.rf_regressor                    (* Random Forest regressor. *)
    | EtClassifier of MlTree.et_classifier                  (* Extremely Randomized Trees classifier. *)
    | EtRegressor of MlTree.et_regressor                    (* Extremely Randomized Trees regressor. *)
    | AdaBoostClassifier of MlTree.adaboost_classifier      (* AdaBoost SAMME classifier. *)
    | AdaBoostRegressor of MlTree.adaboost_regressor        (* AdaBoost.R2 regressor. *)
    | HistGbdtClassifier of MlGbdt.classifier_model         (* Histogram/exact GBDT classifier. *)
    | HistGbdtRegressor of MlGbdt.regressor_model           (* Histogram/exact GBDT regressor. *)
    | Svc of MlSvm.svc_model                                (* Kernel C-SVC support vector classifier. *)
    | Svr of MlSvm.svr_model                                (* Kernel epsilon-SVR regressor. *)
    | LinearSvc of MlSvm.linear_svc_model                   (* Linear coordinate-descent SVC. *)
    | LinearSvr of MlSvm.linear_svr_model                   (* Linear coordinate-descent SVR. *)
    | Gpr of MlGp.gpr_model                                 (* Gaussian process regressor. *)
    | KMeans of MlCluster.kmeans_model                      (* K-Means clustering model. *)
    | Gmm of MlCluster.gmm_model                            (* Gaussian Mixture Model. *)
    | IForest of MlAnomaly.iforest_model                    (* Isolation Forest anomaly detector. *)
    | EllipticEnvelope of MlAnomaly.elliptic_envelope_model (* FastMCD Elliptic Envelope detector. *)
    | Pca of MlDimReduce.pca_model                          (* Principal Component Analysis model. *)
    | TruncatedSvd of MlDimReduce.truncated_svd_model       (* Truncated SVD / LSA model. *)
    | Nmf of MlDimReduce.nmf_model                          (* Nonnegative Matrix Factorization model. *)
    | Isotonic of MlCalibrate.isotonic_model                (* Isotonic regression calibrator. *)
    | Platt of MlCalibrate.platt_model                      (* Binary Platt sigmoid calibrator. *)
    | Temperature of MlCalibrate.temperature_model          (* Temperature scaling calibrator. *)

  (* Parsed `.rml` container header metadata and tensor directory without payload decoding. *)
  type rml_header = {
    version : int,
    modelType : string,
    metadata : (string * string) list,
    tensors : TensorSafetensors.entry_info list
  }

  (* Current `.rml` binary container format version (`1`). *)
  val formatVersion : int

  (* `modelTypeName m` returns the canonical string identifier for the model variant of `m`. *)
  val modelTypeName : model -> string

  (* `inspectHeader lim bytes` parses and validates the `.rml` header and tensor directory of `bytes` without decoding payloads.

     Raises: `MlError.MlError` on invalid container header, malformed JSON, or exceeded limits. *)
  val inspectHeader : MlError.limits -> Word8Vector.vector -> rml_header

  (* `inspectSource lim src` reads and validates only the `.rml` header and `.safetensors` directory from `src`.

     Raises: `MlError.MlError` on invalid format or exceeded limits, or `IO.Io` on read error. *)
  val inspectSource : MlError.limits -> ByteSource.source -> rml_header

  (* `inspectFile lim path` inspects the `.rml` file header at `path` in bounded memory.

     Raises: `MlError.MlError` on invalid format or exceeded limits, or `IO.Io` if `path` cannot be read. *)
  val inspectFile : MlError.limits -> string -> rml_header

  (* `encode m` serializes `m` as a versioned `.rml` byte vector combining canonical JSON and `.safetensors` weights.

     Raises: `MlError.MlError` if `m` cannot be serialized. *)
  val encode : model -> Word8Vector.vector

  (* `decode lim bytes` validates limits and reconstructs a `model` from `.rml` bytes via `from*Spec`.

     Raises: `MlError.MlError` on invalid format, exceeded limits, non-finite weights, or shape mismatch. *)
  val decode : MlError.limits -> Word8Vector.vector -> model

  (* `readSource lim src` validates limits and reconstructs a `model` from random-access `src`.

     Raises: `MlError.MlError` on invalid or oversized payload, or `IO.Io` on truncated input. *)
  val readSource : MlError.limits -> ByteSource.source -> model

  (* `readFile lim path` reads and reconstructs a `model` from `.rml` file `path` under `lim`.

     Raises: `MlError.MlError` on invalid or oversized payload, or `IO.Io` if `path` cannot be opened. *)
  val readFile : MlError.limits -> string -> model

  (* `writeFile (path, m)` atomically encodes and writes `m` as `.rml` to `path`.

     Raises: `MlError.MlError` on serialization failure, or `IO.Io` if `path` cannot be written. *)
  val writeFile : string * model -> unit
end
