(* Zero-copy columnar DataFrame bridge between `lib/relation` (`Rel.t`) and
   `lib/ml`: feature extraction, mixed-type `RelColumnTransformer`, and
   attaching model outputs back onto `Rel.t`.

   External equivalents: Python `scikit-learn` (`ColumnTransformer` on
   pandas.DataFrame), R `recipes` / `yardstick`, Julia MLJ.jl +
   DataFrames.jl.

   Area: Machine learning, NLP, and vision *)
signature ML_REL =
sig
  (* ---- Feature & Supervised Dataset Extraction ---- *)

  (* `toFeatureMatrix cols rel` extracts numeric/boolean columns `cols` from `rel` as a `[nrows, length cols]` `Tensor.f64` matrix.

     Uses a zero-copy `RelCol.toRealVector` + `Tensor.fromRealVector` fast path for non-null `KReal` columns and maps `NONE` cells in nullable columns to `NaN`.

     Raises: `MlError.MlError` (`EmptyData`, `InvalidInput`, or `LimitExceeded`). *)
  val toFeatureMatrix : string list -> Rel.t -> Tensor.f64

  (* `extractSupervisedClass {features, target} rel` extracts `[nrows, length features]` `x`, `0..K-1` labels `y`, and `labelEncoder` from `rel`.

     Supports string, int, int64, and bool `target` columns without nulls.

     Raises: `MlError.MlError` (`EmptyData`, `InvalidInput`, `InvalidLabel`, or `LimitExceeded`). *)
  val extractSupervisedClass : {features : string list, target : string}
                               -> Rel.t
                               -> {x : Tensor.f64, y : Tensor.i64, labelEncoder : MlPreproc.label_encoder}

  (* `extractSupervisedReg {features, target} rel` extracts `[nrows, length features]` `x` and finite 1-D `Tensor.f64` targets `y` from `rel`.

     Raises: `MlError.MlError` (`EmptyData`, `InvalidInput`, `NonFiniteInput`, or `LimitExceeded`). *)
  val extractSupervisedReg : {features : string list, target : string}
                             -> Rel.t
                             -> {x : Tensor.f64, y : Tensor.f64}

  (* ---- Named Mixed-Type Column Transformer ---- *)

  (* Per-column transformation rule for `fitRelTransformer`. *)
  datatype col_transform =
      NumericScale                             (* Standardize numeric/boolean column to zero mean and unit variance. *)
    | NumericImpute of MlPreproc.impute_strategy (* Impute missing values in numeric/boolean column using `MlPreproc.impute_strategy`. *)
    | OneHotEncode                             (* One-hot encode numeric, boolean, or string column into named indicator columns. *)
    | OrdinalEncode                            (* Encode numeric, boolean, or string categories into `0..K-1` real codes. *)
    | TargetEncode of real option              (* Empirical-Bayes target encode column against `target` with optional smoothing. *)
    | Passthrough                              (* Pass numeric/boolean column through unchanged, mapping `NONE` to `NaN`. *)
    | Drop                                     (* Drop column from transformed output. *)

  (* Fitted mixed-type relational column transformer preserving output feature names. *)
  type rel_transformer

  (* `fitRelTransformer {columns, target, remainder} rel` fits per-column transforms on `rel`, handling unlisted columns via `remainder` (`"drop"` or `"passthrough"`).

     Raises: `MlError.MlError` (`InvalidConfig`, `EmptyData`, `InvalidInput`, `InvalidLabel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val fitRelTransformer : {columns : (string * col_transform) list,
                           target : string option,
                           remainder : string}
                          -> Rel.t
                          -> rel_transformer

  (* `transformRelTransformer tr rel` applies fitted transformer `tr` to `rel`, returning `[nrows, nOut]` `x` and aligned `featureNames`.

     Raises: `MlError.MlError` (`EmptyData`, `InvalidInput`, `InvalidLabel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val transformRelTransformer : rel_transformer -> Rel.t -> {x : Tensor.f64, featureNames : string vector}

  (* `relTransformerFeatureNames tr` returns the ordered output feature names emitted by `tr`. *)
  val relTransformerFeatureNames : rel_transformer -> string vector

  (* ---- Attaching ML Outputs Back onto `Rel.t` ---- *)

  (* `attachPredictions colName yPred rel` appends or replaces 1-D `Int64.int` predictions `yPred` as `colName` on `rel`.

     Raises: `MlError.MlError` (`ShapeMismatch`). *)
  val attachPredictions : string -> Tensor.i64 -> Rel.t -> Rel.t

  (* `attachRegPredictions colName yPred rel` appends or replaces 1-D `real` predictions `yPred` as `colName` on `rel`.

     Raises: `MlError.MlError` (`ShapeMismatch`). *)
  val attachRegPredictions : string -> Tensor.f64 -> Rel.t -> Rel.t

  (* `attachProbabilities colNames proba rel` appends or replaces `[nrows, k]` class probabilities `proba` as `colNames` on `rel`.

     Raises: `MlError.MlError` (`InvalidConfig` or `ShapeMismatch`). *)
  val attachProbabilities : string list -> Tensor.f64 -> Rel.t -> Rel.t

  (* `attachClusters colName labels rel` appends or replaces 1-D `Int64.int` cluster IDs `labels` as `colName` on `rel`.

     Raises: `MlError.MlError` (`ShapeMismatch`). *)
  val attachClusters : string -> Tensor.i64 -> Rel.t -> Rel.t

  (* `attachAnomalyScores {labelCol, scoreCol} {labels, scores} rel` appends or replaces anomaly labels and scores on `rel`.

     Raises: `MlError.MlError` (`InvalidConfig` or `ShapeMismatch`). *)
  val attachAnomalyScores : {labelCol : string, scoreCol : string}
                            -> {labels : Tensor.i64, scores : Tensor.f64}
                            -> Rel.t
                            -> Rel.t

  (* `attachConformalIntervals {predCol, lowerCol, upperCol} {pred, lower, upper} rel` appends or replaces conformal interval columns on `rel`.

     Raises: `MlError.MlError` (`InvalidConfig` or `ShapeMismatch`). *)
  val attachConformalIntervals : {predCol : string, lowerCol : string, upperCol : string}
                                 -> {pred : Tensor.f64, lower : Tensor.f64, upper : Tensor.f64}
                                 -> Rel.t
                                 -> Rel.t

  (* `attachEmbedding colNames emb rel` appends or replaces `[nrows, d]` embedding coordinates `emb` as `colNames` on `rel`.

     Raises: `MlError.MlError` (`InvalidConfig` or `ShapeMismatch`). *)
  val attachEmbedding : string list -> Tensor.f64 -> Rel.t -> Rel.t

  (* `attachShapValues {prefix, featureNames} expl rel` appends or replaces per-feature SHAP attribution columns on `rel`.

     For 2-D `[nrows, p]` SHAP values, emits columns `prefix ^ feat`; for 3-D `[nrows, p, k]` multiclass SHAP values, emits `prefix ^ feat ^ "_c" ^ Int.toString c`.

     Raises: `MlError.MlError` (`InvalidConfig` or `ShapeMismatch`). *)
  val attachShapValues : {prefix : string, featureNames : string list}
                         -> MlExplain.shap_explanation
                         -> Rel.t
                         -> Rel.t
end
