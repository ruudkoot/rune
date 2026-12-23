(* Official XGBoost JSON model interchange (`MlGbdt.regressor_model` and
   `MlGbdt.classifier_model`) with pre-allocation `MlError.limits`, nesting depth,
   and tree acyclicity verification.

   External equivalents: `XGBoost` (Booster.save_model / load_model JSON
   format).

   Area: Machine learning, NLP, and vision *)
signature ML_XGBOOST_JSON =
sig
  (* `encodeRegressor model` serializes `model` in official XGBoost JSON format.

     Raises: `MlError.MlError` if `model` uses an unsupported ranking objective or cannot be serialized. *)
  val encodeRegressor : MlGbdt.regressor_model -> string

  (* `decodeRegressor lim json` parses XGBoost JSON `json` under `lim` and reconstructs `MlGbdt.regressor_model`.

     Raises: `MlError.MlError` on malformed JSON, cyclic or oversized trees, exceeded limits, or unsupported objective. *)
  val decodeRegressor : MlError.limits -> string -> MlGbdt.regressor_model

  (* `encodeClassifier model` serializes binary or multiclass `model` in official XGBoost JSON format.

     Raises: `MlError.MlError` if `model` cannot be serialized. *)
  val encodeClassifier : MlGbdt.classifier_model -> string

  (* `decodeClassifier lim json` parses XGBoost JSON `json` under `lim` and reconstructs `MlGbdt.classifier_model`.

     Raises: `MlError.MlError` on malformed JSON, cyclic or oversized trees, exceeded limits, or unsupported objective. *)
  val decodeClassifier : MlError.limits -> string -> MlGbdt.classifier_model

  (* `readRegressorFile lim path` reads and decodes an XGBoost JSON regressor from `path` under `lim`.

     Raises: `MlError.MlError` on invalid or oversized input, or `IO.Io` if `path` cannot be opened. *)
  val readRegressorFile : MlError.limits -> string -> MlGbdt.regressor_model

  (* `writeRegressorFile (path, model)` atomically encodes and writes `model` as XGBoost JSON to `path`.

     Raises: `MlError.MlError` on serialization failure, or `IO.Io` if `path` cannot be written. *)
  val writeRegressorFile : string * MlGbdt.regressor_model -> unit

  (* `readClassifierFile lim path` reads and decodes an XGBoost JSON classifier from `path` under `lim`.

     Raises: `MlError.MlError` on invalid or oversized input, or `IO.Io` if `path` cannot be opened. *)
  val readClassifierFile : MlError.limits -> string -> MlGbdt.classifier_model

  (* `writeClassifierFile (path, model)` atomically encodes and writes `model` as XGBoost JSON to `path`.

     Raises: `MlError.MlError` on serialization failure, or `IO.Io` if `path` cannot be written. *)
  val writeClassifierFile : string * MlGbdt.classifier_model -> unit
end
