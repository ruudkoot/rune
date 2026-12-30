(* Bomb-bounded versioned `.rml` model persistence combining RFC 8785 canonical
   JSON metadata with `.safetensors` binary tensor weights.

   Implements: ML_PERSIST *)
structure MlPersist :> ML_PERSIST =
struct
  datatype model =
      LinearRegression of MlLinear.linear_reg_model
    | Ridge of MlLinear.ridge_model
    | Lasso of MlLinear.lasso_model
    | LogisticRegression of MlLinear.logistic_model
    | RidgeClassifier of MlLinear.ridge_classifier_model
    | Huber of MlLinear.huber_model
    | Quantile of MlLinear.quantile_model
    | SgdClassifier of MlLinear.sgd_classifier_model
    | SgdRegressor of MlLinear.sgd_regressor_model
    | Nb of MlLinear.nb_model
    | StandardScaler of MlPreproc.standard_scaler
    | MinMaxScaler of MlPreproc.min_max_scaler
    | RobustScaler of MlPreproc.robust_scaler
    | MaxAbsScaler of MlPreproc.max_abs_scaler
    | QuantileTransformer of MlPreproc.quantile_transformer
    | PowerTransformer of MlPreproc.power_transformer
    | LabelEncoder of MlPreproc.label_encoder
    | OneHotEncoder of MlPreproc.one_hot_encoder
    | OrdinalEncoder of MlPreproc.ordinal_encoder
    | SimpleImputer of MlPreproc.simple_imputer
    | DtClassifier of MlTree.dt_classifier
    | DtRegressor of MlTree.dt_regressor
    | RfClassifier of MlTree.rf_classifier
    | RfRegressor of MlTree.rf_regressor
    | EtClassifier of MlTree.et_classifier
    | EtRegressor of MlTree.et_regressor
    | AdaBoostClassifier of MlTree.adaboost_classifier
    | AdaBoostRegressor of MlTree.adaboost_regressor
    | HistGbdtClassifier of MlGbdt.classifier_model
    | HistGbdtRegressor of MlGbdt.regressor_model
    | Svc of MlSvm.svc_model
    | Svr of MlSvm.svr_model
    | LinearSvc of MlSvm.linear_svc_model
    | LinearSvr of MlSvm.linear_svr_model
    | Gpr of MlGp.gpr_model
    | KMeans of MlCluster.kmeans_model
    | Gmm of MlCluster.gmm_model
    | IForest of MlAnomaly.iforest_model
    | EllipticEnvelope of MlAnomaly.elliptic_envelope_model
    | Pca of MlDimReduce.pca_model
    | TruncatedSvd of MlDimReduce.truncated_svd_model
    | Nmf of MlDimReduce.nmf_model
    | Isotonic of MlCalibrate.isotonic_model
    | Platt of MlCalibrate.platt_model
    | Temperature of MlCalibrate.temperature_model

  type rml_header = {
    version : int,
    modelType : string,
    metadata : (string * string) list,
    tensors : TensorSafetensors.entry_info list
  }

  val formatVersion : int = 1
  val magicTag : string = "RML1"
  val headerFixedBytes : int = 24

  fun modelTypeName (m : model) : string =
    case m of
      LinearRegression _ => "LinearRegression"
    | Ridge _ => "Ridge"
    | Lasso _ => "Lasso"
    | LogisticRegression _ => "LogisticRegression"
    | RidgeClassifier _ => "RidgeClassifier"
    | Huber _ => "Huber"
    | Quantile _ => "Quantile"
    | SgdClassifier _ => "SgdClassifier"
    | SgdRegressor _ => "SgdRegressor"
    | Nb _ => "Nb"
    | StandardScaler _ => "StandardScaler"
    | MinMaxScaler _ => "MinMaxScaler"
    | RobustScaler _ => "RobustScaler"
    | MaxAbsScaler _ => "MaxAbsScaler"
    | QuantileTransformer _ => "QuantileTransformer"
    | PowerTransformer _ => "PowerTransformer"
    | LabelEncoder _ => "LabelEncoder"
    | OneHotEncoder _ => "OneHotEncoder"
    | OrdinalEncoder _ => "OrdinalEncoder"
    | SimpleImputer _ => "SimpleImputer"
    | DtClassifier _ => "DtClassifier"
    | DtRegressor _ => "DtRegressor"
    | RfClassifier _ => "RfClassifier"
    | RfRegressor _ => "RfRegressor"
    | EtClassifier _ => "EtClassifier"
    | EtRegressor _ => "EtRegressor"
    | AdaBoostClassifier _ => "AdaBoostClassifier"
    | AdaBoostRegressor _ => "AdaBoostRegressor"
    | HistGbdtClassifier _ => "HistGbdtClassifier"
    | HistGbdtRegressor _ => "HistGbdtRegressor"
    | Svc _ => "Svc"
    | Svr _ => "Svr"
    | LinearSvc _ => "LinearSvc"
    | LinearSvr _ => "LinearSvr"
    | Gpr _ => "Gpr"
    | KMeans _ => "KMeans"
    | Gmm _ => "Gmm"
    | IForest _ => "IForest"
    | EllipticEnvelope _ => "EllipticEnvelope"
    | Pca _ => "Pca"
    | TruncatedSvd _ => "TruncatedSvd"
    | Nmf _ => "Nmf"
    | Isotonic _ => "Isotonic"
    | Platt _ => "Platt"
    | Temperature _ => "Temperature"

  (* ---- Numeric / Tensor Conversion Helpers ---- *)

  fun scalarF64 (v : real) : DynTensor.t =
    DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([1], [v]))

  fun optScalarF64 (vOpt : real option) : DynTensor.t =
    case vOpt of
      NONE => DynTensor.F64 (Tensor.zeros TensorDtype.f64 [0])
    | SOME v => scalarF64 v

  fun realVecToTensor (rv : RealVector.vector) : DynTensor.t =
    DynTensor.F64 (Tensor.fromRealVector ([RealVector.length rv], rv))

  fun intVecToTensor (iv : int vector) : DynTensor.t =
    DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([Vector.length iv], Vector.map Int64.fromInt iv))

  fun tensorToIntVec (t : Tensor.i64) : int vector =
    Vector.map (fn x =>
      Int64.toInt x
      handle Overflow => MlError.fail (MlError.LimitExceeded, "integer entry overflows int"))
      (Tensor.toVector (Tensor.contiguous t))

  type tensor_table = DynTensor.t StringMap.map

  fun buildTensorTable (tbl : (string * DynTensor.t) list) : tensor_table =
    List.foldl (fn ((k, v), acc) =>
      if StringMap.member (acc, k) then
        MlError.fail (MlError.InvalidFormat, "duplicate tensor '" ^ k ^ "' in .rml payload")
      else
        StringMap.insert (acc, k, v)) StringMap.empty tbl

  fun findTensor (tbl : tensor_table, name : string) : DynTensor.t =
    case StringMap.find (tbl, name) of
      SOME t => t
    | NONE => MlError.fail (MlError.InvalidFormat, "missing tensor '" ^ name ^ "' in .rml payload")

  fun findOptTensor (tbl : tensor_table, name : string) : DynTensor.t option =
    StringMap.find (tbl, name)

  fun getF64 (tbl, name) : Tensor.f64 =
    DynTensor.unpackExn TensorDtype.f64 (findTensor (tbl, name))
    handle TensorError.TensorError {message, ...} =>
      MlError.fail (MlError.InvalidFormat, "tensor '" ^ name ^ "': " ^ message)

  fun getOptF64 (tbl, name) : Tensor.f64 option =
    case findOptTensor (tbl, name) of
      NONE => NONE
    | SOME dyn =>
        SOME (DynTensor.unpackExn TensorDtype.f64 dyn
              handle TensorError.TensorError {message, ...} =>
                MlError.fail (MlError.InvalidFormat, "tensor '" ^ name ^ "': " ^ message))

  fun getI64 (tbl, name) : Tensor.i64 =
    DynTensor.unpackExn TensorDtype.i64 (findTensor (tbl, name))
    handle TensorError.TensorError {message, ...} =>
      MlError.fail (MlError.InvalidFormat, "tensor '" ^ name ^ "': " ^ message)

  fun getU8 (tbl, name) : Tensor.u8 =
    DynTensor.unpackExn TensorDtype.u8 (findTensor (tbl, name))
    handle TensorError.TensorError {message, ...} =>
      MlError.fail (MlError.InvalidFormat, "tensor '" ^ name ^ "': " ^ message)

  fun getMask (tbl, name) : Tensor.mask =
    DynTensor.unpackExn TensorDtype.bool (findTensor (tbl, name))
    handle TensorError.TensorError {message, ...} =>
      MlError.fail (MlError.InvalidFormat, "tensor '" ^ name ^ "': " ^ message)

  fun getScalarF64 (tbl, name) : real =
    let
      val t = getF64 (tbl, name)
    in
      if Tensor.shape t <> [1] then
        MlError.fail (MlError.ShapeMismatch, "scalar tensor '" ^ name ^ "' must have shape [1]")
      else Tensor.get (t, [0])
    end

  fun getOptScalarF64 (tbl, name) : real option =
    case findOptTensor (tbl, name) of
      NONE => NONE
    | SOME dyn =>
        let
          val t =
            DynTensor.unpackExn TensorDtype.f64 dyn
            handle TensorError.TensorError {message, ...} =>
              MlError.fail (MlError.InvalidFormat, "tensor '" ^ name ^ "': " ^ message)
        in
          case Tensor.shape t of
            [0] => NONE
          | [1] => SOME (Tensor.get (t, [0]))
          | _ => MlError.fail (MlError.ShapeMismatch, "optional scalar tensor '" ^ name ^ "' has invalid shape")
        end

  (* ---- JSON Accessor Helpers ---- *)

  fun reqField (obj : Json.value, key : string) : Json.value =
    case Json.getField (key, obj) of
      SOME v => v
    | NONE => MlError.fail (MlError.InvalidFormat, "missing JSON field '" ^ key ^ "'")

  fun reqString (obj : Json.value, key : string) : string =
    case Json.toStringVal (reqField (obj, key)) of
      SOME s => s
    | NONE => MlError.fail (MlError.InvalidFormat, "JSON field '" ^ key ^ "' must be a string")

  fun reqInt (obj : Json.value, key : string) : int =
    case Json.toInt (reqField (obj, key)) of
      SOME n => n
    | NONE => MlError.fail (MlError.InvalidFormat, "JSON field '" ^ key ^ "' must fit in int")

  fun optInt (obj : Json.value, key : string) : int option =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME v =>
        (case Json.toInt v of
           SOME n => SOME n
         | NONE => MlError.fail (MlError.InvalidFormat, "JSON field '" ^ key ^ "' must fit in int"))

  fun reqBool (obj : Json.value, key : string) : bool =
    case Json.toBool (reqField (obj, key)) of
      SOME b => b
    | NONE => MlError.fail (MlError.InvalidFormat, "JSON field '" ^ key ^ "' must be a bool")

  fun reqStringList (obj : Json.value, key : string) : string list =
    case Json.toArray (reqField (obj, key)) of
      NONE => MlError.fail (MlError.InvalidFormat, "JSON field '" ^ key ^ "' must be an array")
    | SOME xs =>
        List.map (fn v =>
          case Json.toStringVal v of
            SOME s => s
          | NONE => MlError.fail (MlError.InvalidFormat, "JSON array '" ^ key ^ "' must contain strings")) xs

  (* ---- Limit Checks Pre-Allocation ---- *)

  fun validateLimits (lim : MlError.limits) : unit =
    let
      fun chkNonNeg (name : string, v : int) : unit =
        if v < 0 then
          MlError.fail (MlError.InvalidConfig, "MlLimits." ^ name ^ " cannot be negative")
        else ()
    in
      chkNonNeg ("maxSamples", #maxSamples lim);
      chkNonNeg ("maxFeatures", #maxFeatures lim);
      chkNonNeg ("maxClasses", #maxClasses lim);
      chkNonNeg ("maxTrees", #maxTrees lim);
      chkNonNeg ("maxTreeDepth", #maxTreeDepth lim);
      chkNonNeg ("maxNodes", #maxNodes lim);
      chkNonNeg ("maxSupportVectors", #maxSupportVectors lim);
      chkNonNeg ("maxBins", #maxBins lim);
      chkNonNeg ("maxClusters", #maxClusters lim);
      chkNonNeg ("maxComponents", #maxComponents lim);
      chkNonNeg ("maxIter", #maxIter lim);
      chkNonNeg ("maxJsonDepth", #maxJsonDepth lim);
      chkNonNeg ("maxPmmlDepth", #maxPmmlDepth lim);
      if IntInf.< (#maxBytes lim, IntInf.fromInt 0) then
        MlError.fail (MlError.InvalidConfig, "MlLimits.maxBytes cannot be negative")
      else ()
    end

  fun checkIntLimit (label : string, v : int, maxV : int) : unit =
    if v < 0 then
      MlError.fail (MlError.InvalidFormat, label ^ " must be non-negative")
    else if v > maxV then
      MlError.fail (MlError.LimitExceeded,
        label ^ " (" ^ Int.toString v ^ ") exceeds limit " ^ Int.toString maxV)
    else ()

  fun checkParamsLimits (lim : MlError.limits, params : Json.value) : unit =
    let
      val () = case optInt (params, "n_samples") of SOME n => checkIntLimit ("n_samples", n, #maxSamples lim) | NONE => ()
      val () = case optInt (params, "n_features") of SOME n => checkIntLimit ("n_features", n, #maxFeatures lim) | NONE => ()
      val () = case optInt (params, "n_classes") of SOME n => checkIntLimit ("n_classes", n, #maxClasses lim) | NONE => ()
      val () = case optInt (params, "n_trees") of SOME n => checkIntLimit ("n_trees", n, #maxTrees lim) | NONE => ()
      val () = case optInt (params, "n_nodes") of SOME n => checkIntLimit ("n_nodes", n, #maxNodes lim) | NONE => ()
      val () = case optInt (params, "n_support_vectors") of SOME n => checkIntLimit ("n_support_vectors", n, #maxSupportVectors lim) | NONE => ()
      val () = case optInt (params, "n_clusters") of SOME n => checkIntLimit ("n_clusters", n, #maxClusters lim) | NONE => ()
      val () = case optInt (params, "n_components") of SOME n => checkIntLimit ("n_components", n, #maxComponents lim) | NONE => ()
    in
      ()
    end

  fun makeTensorLimits (lim : MlError.limits) : TensorError.limits =
    let
      val maxBytesPos = IntInf.max (IntInf.fromInt 1, #maxBytes lim)
      val maxHdr = IntInf.toInt (IntInf.max (IntInf.fromInt 1, IntInf.min (IntInf.fromInt 67108864, maxBytesPos)))
      val maxLap = Int.max (1, #maxIter lim)
    in
      {
        maxRank = 8,
        maxElements = maxBytesPos,
        maxBytes = maxBytesPos,
        maxHeaderBytes = maxHdr,
        maxEntries = 1024,
        maxEinsumOperands = 8,
        maxLapackIter = maxLap
      }
    end

  fun checkEntryLimits (lim : MlError.limits, modelType : string, params : Json.value,
                        entries : TensorSafetensors.entry_info list) : unit =
    let
      val maxDim = Int.max (#maxSamples lim,
                    Int.max (#maxFeatures lim,
                      Int.max (#maxClasses lim,
                        Int.max (#maxTrees lim,
                          Int.max (#maxNodes lim,
                            Int.max (#maxSupportVectors lim,
                              Int.max (#maxClusters lim, #maxComponents lim)))))))
      val isClassifier =
        modelType = "LogisticRegression" orelse modelType = "RidgeClassifier"
        orelse modelType = "SgdClassifier" orelse modelType = "LinearSvc"
      val gmmCovTypeOpt =
        if modelType = "Gmm" then
          Option.mapPartial Json.toStringVal (Json.getField ("cov_type", params))
        else NONE
      fun checkSpecific (name : string, shape : int list) : unit =
        case (name, shape) of
          ("tree_node_counts", [nt]) => checkIntLimit ("n_trees", nt, #maxTrees lim)
        | ("gbdt_node_counts", [nt]) => checkIntLimit ("n_trees", nt, #maxTrees lim)
        | ("itree_node_counts", [nt]) => checkIntLimit ("n_trees", nt, #maxTrees lim)
        | ("itree_max_samples", [nt]) => checkIntLimit ("n_trees", nt, #maxTrees lim)
        | ("estimator_weights", [nt]) => checkIntLimit ("n_trees", nt, #maxTrees lim)
        | ("tree_feature", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("tree_threshold", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("tree_left_child", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("tree_right_child", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("tree_impurity", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("tree_n_samples", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("tree_w_samples", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("tree_value", [nn, c]) =>
            (checkIntLimit ("n_nodes", nn, #maxNodes lim);
             checkIntLimit ("tree_value cols", c, Int.max (1, #maxClasses lim)))
        | ("gbdt_feature", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("gbdt_threshold", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("gbdt_default_left", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("gbdt_left_child", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("gbdt_right_child", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("gbdt_gain", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("gbdt_cover", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("gbdt_value", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("gbdt_has_cat", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("gbdt_cat_offsets", [nn1]) =>
            if nn1 < 1 then MlError.fail (MlError.InvalidFormat, "gbdt_cat_offsets cannot be empty")
            else checkIntLimit ("n_nodes", nn1 - 1, #maxNodes lim)
        | ("itree_feature", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("itree_split_val", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("itree_left_child", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("itree_right_child", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("itree_size", [nn]) => checkIntLimit ("n_nodes", nn, #maxNodes lim)
        | ("support_vectors", [sv, p]) =>
            (checkIntLimit ("n_support_vectors", sv, #maxSupportVectors lim);
             checkIntLimit ("n_features", p, #maxFeatures lim))
        | ("support_idx", [sv]) => checkIntLimit ("n_support_vectors", sv, #maxSupportVectors lim)
        | ("dual_coef", [r, sv]) =>
            (checkIntLimit ("n_classes", r, #maxClasses lim);
             checkIntLimit ("n_support_vectors", sv, #maxSupportVectors lim))
        | ("dual_coef", [sv]) => checkIntLimit ("n_support_vectors", sv, #maxSupportVectors lim)
        | ("classes", [k]) => checkIntLimit ("n_classes", k, #maxClasses lim)
        | ("n_support", [k]) => checkIntLimit ("n_classes", k, #maxClasses lim)
        | ("log_priors", [k]) => checkIntLimit ("n_classes", k, #maxClasses lim)
        | ("base_scores", [k]) => checkIntLimit ("n_classes", k, #maxClasses lim)
        | ("feature_stats", [k, p]) =>
            (checkIntLimit ("n_classes", k, #maxClasses lim);
             checkIntLimit ("n_features", p, #maxFeatures lim))
        | ("extra", [k, p]) =>
            (checkIntLimit ("n_classes", k, #maxClasses lim);
             checkIntLimit ("n_features", p, #maxFeatures lim))
        | ("coef", [p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("coef", [r, p]) =>
            (checkIntLimit ("n_features", p, #maxFeatures lim);
             if isClassifier then checkIntLimit ("n_classes", r, #maxClasses lim) else ())
        | ("mean", [p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("scale", [p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("min_offset", [p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("data_min", [p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("data_max", [p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("center", [p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("max_abs", [p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("quantiles", [_, p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("lambdas", [p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("statistics", [p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("cat_offsets", [p1]) =>
            if p1 < 1 then MlError.fail (MlError.InvalidFormat, "cat_offsets cannot be empty")
            else checkIntLimit ("n_features", p1 - 1, #maxFeatures lim)
        | ("x_train", [n, p]) =>
            (checkIntLimit ("n_samples", n, #maxSamples lim);
             checkIntLimit ("n_features", p, #maxFeatures lim))
        | ("cholesky_l", [n1, n2]) =>
            (checkIntLimit ("n_samples", n1, #maxSamples lim);
             checkIntLimit ("n_samples", n2, #maxSamples lim))
        | ("alpha", [n]) =>
            if modelType = "Gpr" then checkIntLimit ("n_samples", n, #maxSamples lim) else ()
        | ("labels", [n]) => checkIntLimit ("n_samples", n, #maxSamples lim)
        | ("support", [n]) => checkIntLimit ("n_samples", n, #maxSamples lim)
        | ("x_thresholds", [n]) => checkIntLimit ("n_samples", n, #maxSamples lim)
        | ("y_thresholds", [n]) => checkIntLimit ("n_samples", n, #maxSamples lim)
        | ("location", [p]) => checkIntLimit ("n_features", p, #maxFeatures lim)
        | ("covariance", [p1, p2]) =>
            (checkIntLimit ("n_features", p1, #maxFeatures lim);
             checkIntLimit ("n_features", p2, #maxFeatures lim))
        | ("precision", [p1, p2]) =>
            (checkIntLimit ("n_features", p1, #maxFeatures lim);
             checkIntLimit ("n_features", p2, #maxFeatures lim))
        | ("centers", [k, p]) =>
            (checkIntLimit ("n_clusters", k, #maxClusters lim);
             checkIntLimit ("n_features", p, #maxFeatures lim))
        | ("weights", [k]) =>
            if modelType = "Gmm" then checkIntLimit ("n_components", k, #maxComponents lim) else ()
        | ("means", [k, p]) =>
            (checkIntLimit ("n_components", k, #maxComponents lim);
             checkIntLimit ("n_features", p, #maxFeatures lim))
        | ("covariances", [k, p1, p2]) =>
            (checkIntLimit ("n_components", k, #maxComponents lim);
             checkIntLimit ("n_features", p1, #maxFeatures lim);
             checkIntLimit ("n_features", p2, #maxFeatures lim))
        | ("covariances", [a, b]) =>
            if modelType = "Gmm" then
              if gmmCovTypeOpt = SOME "tied" then
                (checkIntLimit ("n_features", a, #maxFeatures lim);
                 checkIntLimit ("n_features", b, #maxFeatures lim))
              else
                (checkIntLimit ("n_components", a, #maxComponents lim);
                 checkIntLimit ("n_features", b, #maxFeatures lim))
            else ()
        | ("covariances", [k]) =>
            if modelType = "Gmm" then checkIntLimit ("n_components", k, #maxComponents lim) else ()
        | ("components", [k, p]) =>
            (checkIntLimit ("n_components", k, #maxComponents lim);
             checkIntLimit ("n_features", p, #maxFeatures lim))
        | ("explained_variance", [k]) => checkIntLimit ("n_components", k, #maxComponents lim)
        | ("explained_variance_ratio", [k]) => checkIntLimit ("n_components", k, #maxComponents lim)
        | ("singular_values", [k]) => checkIntLimit ("n_components", k, #maxComponents lim)
        | _ => ()
    in
      List.app (fn e =>
        (List.app (fn d =>
           if d < 0 then
             MlError.fail (MlError.InvalidFormat, "negative tensor dimension in .rml")
           else if d > maxDim then
             MlError.fail (MlError.LimitExceeded,
               "tensor '" ^ #name e ^ "' dimension " ^ Int.toString d ^ " exceeds resource limits")
           else ()) (#shape e);
         checkSpecific (#name e, #shape e))) entries
    end

  (* ---- Packed Tensor Encoders/Decoders for Complex Structures ---- *)

  fun packCartTrees (trees : MlTree.cart_tree vector) : (string * DynTensor.t) list =
    let
      val nTrees = Vector.length trees
      val counts = Vector.map (fn t => Vector.length (#feature t)) trees
      val totalNodes = Vector.foldl (op +) 0 counts
      val valCols =
        if nTrees = 0 then 1
        else
          case Tensor.shape (#value (Vector.sub (trees, 0))) of
            [_, c] =>
              if c <= 0 then MlError.fail (MlError.InvalidFormat, "invalid cart_tree value columns")
              else c
          | _ => MlError.fail (MlError.InvalidFormat, "invalid cart_tree value rank")
      val () = Vector.app (fn t =>
        case Tensor.shape (#value t) of
          [r, c] =>
            if r <> Vector.length (#feature t) orelse c <> valCols then
              MlError.fail (MlError.ShapeMismatch, "inconsistent cart_tree value shape across forest")
            else ()
        | _ => MlError.fail (MlError.InvalidFormat, "invalid cart_tree value rank")) trees
      val featArr = Array.array (totalNodes, Int64.fromInt 0)
      val thrArr = RealArray.array (totalNodes, 0.0)
      val lcArr = Array.array (totalNodes, Int64.fromInt 0)
      val rcArr = Array.array (totalNodes, Int64.fromInt 0)
      val impArr = RealArray.array (totalNodes, 0.0)
      val nSampArr = Array.array (totalNodes, Int64.fromInt 0)
      val wSampArr = RealArray.array (totalNodes, 0.0)
      val valArr = RealArray.array (totalNodes * valCols, 0.0)
      val offRef = ref 0
      val () = Vector.app (fn t =>
        let
          val nn = Vector.length (#feature t)
          val base = !offRef
          val vRv = Tensor.toRealVector (Tensor.contiguous (#value t))
          fun lp i =
            if i >= nn then ()
            else
              let
                val dst = base + i
                val vSrc = i * valCols
                val vDst = dst * valCols
                fun cpV c =
                  if c >= valCols then ()
                  else (RealArray.update (valArr, vDst + c, RealVector.sub (vRv, vSrc + c)); cpV (c + 1))
              in
                Array.update (featArr, dst, Int64.fromInt (Vector.sub (#feature t, i)));
                RealArray.update (thrArr, dst, RealVector.sub (#threshold t, i));
                Array.update (lcArr, dst, Int64.fromInt (Vector.sub (#leftChild t, i)));
                Array.update (rcArr, dst, Int64.fromInt (Vector.sub (#rightChild t, i)));
                RealArray.update (impArr, dst, RealVector.sub (#impurity t, i));
                Array.update (nSampArr, dst, Int64.fromInt (Vector.sub (#nNodeSamples t, i)));
                RealArray.update (wSampArr, dst, RealVector.sub (#weightedSamples t, i));
                cpV 0;
                lp (i + 1)
              end
        in
          lp 0;
          offRef := base + nn
        end) trees
    in
      [
        ("tree_node_counts", intVecToTensor counts),
        ("tree_feature", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes], Array.vector featArr))),
        ("tree_threshold", DynTensor.F64 (Tensor.fromRealVector ([totalNodes], RealArray.vector thrArr))),
        ("tree_left_child", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes], Array.vector lcArr))),
        ("tree_right_child", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes], Array.vector rcArr))),
        ("tree_impurity", DynTensor.F64 (Tensor.fromRealVector ([totalNodes], RealArray.vector impArr))),
        ("tree_n_samples", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes], Array.vector nSampArr))),
        ("tree_w_samples", DynTensor.F64 (Tensor.fromRealVector ([totalNodes], RealArray.vector wSampArr))),
        ("tree_value", DynTensor.F64 (Tensor.fromRealVector ([totalNodes, valCols], RealArray.vector valArr)))
      ]
    end

  fun validateCartTreeDepthAndAcyclic (lim : MlError.limits, t : MlTree.cart_tree) : unit =
    let
      val nn = Vector.length (#feature t)
      val () = checkIntLimit ("tree nodes", nn, #maxNodes lim)
      val () = if nn = 0 then MlError.fail (MlError.InvalidFormat, "empty cart_tree") else ()
      val state = Array.array (nn, 0)
      val visited = ref 0
      fun dfs (u : int, depth : int) : unit =
        if u < 0 orelse u >= nn then
          MlError.fail (MlError.InvalidFormat, "cart_tree node index out of bounds")
        else if depth > #maxTreeDepth lim then
          MlError.fail (MlError.LimitExceeded, "cart_tree depth exceeds maxTreeDepth")
        else
          case Array.sub (state, u) of
            1 => MlError.fail (MlError.InvalidFormat, "cycle detected in cart_tree")
          | 2 => MlError.fail (MlError.InvalidFormat, "shared DAG node in cart_tree")
          | _ =>
              let
                val lc = Vector.sub (#leftChild t, u)
                val rc = Vector.sub (#rightChild t, u)
                val feat = Vector.sub (#feature t, u)
              in
                Array.update (state, u, 1);
                if lc = ~1 andalso rc = ~1 then
                  ()
                else if lc = ~1 orelse rc = ~1 then
                  MlError.fail (MlError.InvalidFormat, "cart_tree internal node has missing child")
                else if feat < 0 then
                  MlError.fail (MlError.InvalidFormat, "cart_tree internal node has negative feature")
                else
                  (dfs (lc, depth + 1); dfs (rc, depth + 1));
                Array.update (state, u, 2);
                visited := !visited + 1
              end
      val () = dfs (0, 0)
    in
      if !visited <> nn then
        MlError.fail (MlError.InvalidFormat, "unreachable node in cart_tree")
      else ()
    end

  fun unpackCartTrees (lim : MlError.limits, tbl : tensor_table) : MlTree.cart_tree vector =
    let
      val counts = tensorToIntVec (getI64 (tbl, "tree_node_counts"))
      val nTrees = Vector.length counts
      val () = checkIntLimit ("n_trees", nTrees, #maxTrees lim)
      val featV = tensorToIntVec (getI64 (tbl, "tree_feature"))
      val thrV = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, "tree_threshold")))
      val lcV = tensorToIntVec (getI64 (tbl, "tree_left_child"))
      val rcV = tensorToIntVec (getI64 (tbl, "tree_right_child"))
      val impV = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, "tree_impurity")))
      val nSampV = tensorToIntVec (getI64 (tbl, "tree_n_samples"))
      val wSampV = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, "tree_w_samples")))
      val valT = Tensor.contiguous (getF64 (tbl, "tree_value"))
      val (valRows, valCols) =
        case Tensor.shape valT of
          [r, c] =>
            if c <= 0 then MlError.fail (MlError.ShapeMismatch, "tree_value columns must be > 0")
            else (r, c)
        | _ => MlError.fail (MlError.ShapeMismatch, "tree_value must be 2-D")
      val valRv = Tensor.toRealVector valT
      val totalNodes = Vector.foldl (fn (c, acc) =>
        if c <= 0 then MlError.fail (MlError.InvalidFormat, "tree node count must be > 0")
        else if c > #maxNodes lim - acc then
          MlError.fail (MlError.LimitExceeded, "total tree nodes exceed maxNodes")
        else acc + c) 0 counts
      val () =
        if Vector.length featV <> totalNodes orelse RealVector.length thrV <> totalNodes
           orelse Vector.length lcV <> totalNodes orelse Vector.length rcV <> totalNodes
           orelse RealVector.length impV <> totalNodes orelse Vector.length nSampV <> totalNodes
           orelse RealVector.length wSampV <> totalNodes orelse valRows <> totalNodes then
          MlError.fail (MlError.ShapeMismatch, "packed cart_tree array lengths mismatch")
        else ()
      val offRef = ref 0
      val trees = Vector.tabulate (nTrees, fn tIdx =>
        let
          val nn = Vector.sub (counts, tIdx)
          val base = !offRef
          val () = offRef := base + nn
          val treeValRv = RealVector.tabulate (nn * valCols, fn k => RealVector.sub (valRv, base * valCols + k))
          val t : MlTree.cart_tree = {
            feature = Vector.tabulate (nn, fn i => Vector.sub (featV, base + i)),
            threshold = RealVector.tabulate (nn, fn i => RealVector.sub (thrV, base + i)),
            leftChild = Vector.tabulate (nn, fn i => Vector.sub (lcV, base + i)),
            rightChild = Vector.tabulate (nn, fn i => Vector.sub (rcV, base + i)),
            impurity = RealVector.tabulate (nn, fn i => RealVector.sub (impV, base + i)),
            nNodeSamples = Vector.tabulate (nn, fn i => Vector.sub (nSampV, base + i)),
            weightedSamples = RealVector.tabulate (nn, fn i => RealVector.sub (wSampV, base + i)),
            value = Tensor.fromRealVector ([nn, valCols], treeValRv)
          }
          val () = validateCartTreeDepthAndAcyclic (lim, t)
        in
          t
        end)
    in
      trees
    end

  fun packGbdtTrees (trees : MlGbdt.gbdt_tree vector) : (string * DynTensor.t) list =
    let
      val counts = Vector.map (fn t => Vector.length (#nodes t)) trees
      val totalNodes = Vector.foldl (op +) 0 counts
      val featArr = Array.array (totalNodes, Int64.fromInt 0)
      val thrArr = RealArray.array (totalNodes, 0.0)
      val defArr = Word8Array.array (totalNodes, 0w0)
      val lcArr = Array.array (totalNodes, Int64.fromInt 0)
      val rcArr = Array.array (totalNodes, Int64.fromInt 0)
      val gainArr = RealArray.array (totalNodes, 0.0)
      val covArr = RealArray.array (totalNodes, 0.0)
      val valArr = RealArray.array (totalNodes, 0.0)
      val hasCatArr = Word8Array.array (totalNodes, 0w0)
      val catOffArr = Array.array (totalNodes + 1, Int64.fromInt 0)
      val catValsRev = ref ([] : Int64.int list)
      val catCur = ref 0
      val offRef = ref 0
      val () = Vector.app (fn t =>
        let
          val nodes = #nodes t
          val nn = Vector.length nodes
          val base = !offRef
          fun lp i =
            if i >= nn then ()
            else
              let
                val dst = base + i
                val nd = Vector.sub (nodes, i)
              in
                Array.update (featArr, dst, Int64.fromInt (#feature nd));
                RealArray.update (thrArr, dst, #threshold nd);
                Word8Array.update (defArr, dst, if #defaultLeft nd then 0w1 else 0w0);
                Array.update (lcArr, dst, Int64.fromInt (#leftChild nd));
                Array.update (rcArr, dst, Int64.fromInt (#rightChild nd));
                RealArray.update (gainArr, dst, #gain nd);
                RealArray.update (covArr, dst, #cover nd);
                RealArray.update (valArr, dst, #value nd);
                Array.update (catOffArr, dst, Int64.fromInt (!catCur));
                (case #catLeft nd of
                   NONE => Word8Array.update (hasCatArr, dst, 0w0)
                 | SOME cs =>
                     (Word8Array.update (hasCatArr, dst, 0w1);
                      List.app (fn c =>
                        (catValsRev := Int64.fromInt c :: !catValsRev;
                         catCur := !catCur + 1)) cs));
                lp (i + 1)
              end
        in
          lp 0;
          offRef := base + nn
        end) trees
      val () = Array.update (catOffArr, totalNodes, Int64.fromInt (!catCur))
      val catVals = Vector.fromList (List.rev (!catValsRev))
    in
      [
        ("gbdt_node_counts", intVecToTensor counts),
        ("gbdt_feature", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes], Array.vector featArr))),
        ("gbdt_threshold", DynTensor.F64 (Tensor.fromRealVector ([totalNodes], RealArray.vector thrArr))),
        ("gbdt_default_left", DynTensor.U8 (Tensor.fromVector TensorDtype.u8 ([totalNodes],
           Vector.tabulate (totalNodes, fn i => Word8Array.sub (defArr, i))))),
        ("gbdt_left_child", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes], Array.vector lcArr))),
        ("gbdt_right_child", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes], Array.vector rcArr))),
        ("gbdt_gain", DynTensor.F64 (Tensor.fromRealVector ([totalNodes], RealArray.vector gainArr))),
        ("gbdt_cover", DynTensor.F64 (Tensor.fromRealVector ([totalNodes], RealArray.vector covArr))),
        ("gbdt_value", DynTensor.F64 (Tensor.fromRealVector ([totalNodes], RealArray.vector valArr))),
        ("gbdt_has_cat", DynTensor.U8 (Tensor.fromVector TensorDtype.u8 ([totalNodes],
           Vector.tabulate (totalNodes, fn i => Word8Array.sub (hasCatArr, i))))),
        ("gbdt_cat_offsets", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes + 1], Array.vector catOffArr))),
        ("gbdt_cat_values", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([Vector.length catVals], catVals)))
      ]
    end

  fun validateGbdtDepthAndAcyclic (lim : MlError.limits, t : MlGbdt.gbdt_tree) : unit =
    let
      val nodes = #nodes t
      val nn = Vector.length nodes
      val () = checkIntLimit ("gbdt nodes", nn, #maxNodes lim)
      val () = if nn = 0 then MlError.fail (MlError.InvalidFormat, "empty gbdt_tree") else ()
      val state = Array.array (nn, 0)
      val visited = ref 0
      fun dfs (u : int, depth : int) : unit =
        if u < 0 orelse u >= nn then
          MlError.fail (MlError.InvalidFormat, "gbdt_tree node index out of bounds")
        else if depth > #maxTreeDepth lim then
          MlError.fail (MlError.LimitExceeded, "gbdt_tree depth exceeds maxTreeDepth")
        else
          case Array.sub (state, u) of
            1 => MlError.fail (MlError.InvalidFormat, "cycle detected in gbdt_tree")
          | 2 => MlError.fail (MlError.InvalidFormat, "shared DAG node in gbdt_tree")
          | _ =>
              let
                val nd = Vector.sub (nodes, u)
                val f = #feature nd
                val lc = #leftChild nd
                val rc = #rightChild nd
              in
                Array.update (state, u, 1);
                if f = ~1 then
                  if lc <> ~1 orelse rc <> ~1 orelse Option.isSome (#catLeft nd) then
                    MlError.fail (MlError.InvalidFormat, "gbdt_tree leaf node has child or category split")
                  else ()
                else if f < 0 orelse lc = ~1 orelse rc = ~1 then
                  MlError.fail (MlError.InvalidFormat, "gbdt_tree internal node has invalid feature or child")
                else
                  (dfs (lc, depth + 1); dfs (rc, depth + 1));
                Array.update (state, u, 2);
                visited := !visited + 1
              end
      val () = dfs (0, 0)
    in
      if !visited <> nn then
        MlError.fail (MlError.InvalidFormat, "unreachable node in gbdt_tree")
      else ()
    end

  fun unpackGbdtTrees (lim : MlError.limits, tbl : tensor_table) : MlGbdt.gbdt_tree vector =
    let
      val counts = tensorToIntVec (getI64 (tbl, "gbdt_node_counts"))
      val nTrees = Vector.length counts
      val () = checkIntLimit ("n_trees", nTrees, #maxTrees lim)
      val featV = tensorToIntVec (getI64 (tbl, "gbdt_feature"))
      val thrV = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, "gbdt_threshold")))
      val defV = Tensor.toVector (Tensor.contiguous (getU8 (tbl, "gbdt_default_left")))
      val lcV = tensorToIntVec (getI64 (tbl, "gbdt_left_child"))
      val rcV = tensorToIntVec (getI64 (tbl, "gbdt_right_child"))
      val gainV = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, "gbdt_gain")))
      val covV = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, "gbdt_cover")))
      val valV = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, "gbdt_value")))
      val hasCatV = Tensor.toVector (Tensor.contiguous (getU8 (tbl, "gbdt_has_cat")))
      val catOffV = tensorToIntVec (getI64 (tbl, "gbdt_cat_offsets"))
      val catValsV = tensorToIntVec (getI64 (tbl, "gbdt_cat_values"))
      val totalNodes = Vector.foldl (fn (c, acc) =>
        if c <= 0 then MlError.fail (MlError.InvalidFormat, "gbdt node count must be > 0")
        else if c > #maxNodes lim - acc then
          MlError.fail (MlError.LimitExceeded, "total gbdt nodes exceed maxNodes")
        else acc + c) 0 counts
      val () =
        if Vector.length featV <> totalNodes orelse RealVector.length thrV <> totalNodes
           orelse Vector.length defV <> totalNodes orelse Vector.length lcV <> totalNodes
           orelse Vector.length rcV <> totalNodes orelse RealVector.length gainV <> totalNodes
           orelse RealVector.length covV <> totalNodes orelse RealVector.length valV <> totalNodes
           orelse Vector.length hasCatV <> totalNodes orelse Vector.length catOffV <> totalNodes + 1 then
          MlError.fail (MlError.ShapeMismatch, "packed gbdt_tree array lengths mismatch")
        else ()
      val totalCats = Vector.length catValsV
      val () =
        if Vector.sub (catOffV, 0) <> 0 orelse Vector.sub (catOffV, totalNodes) <> totalCats then
          MlError.fail (MlError.InvalidFormat, "gbdt_cat_offsets must span [0, totalCats]")
        else
          let
            fun chkOff i =
              if i >= totalNodes then ()
              else
                let
                  val s = Vector.sub (catOffV, i)
                  val e = Vector.sub (catOffV, i + 1)
                  val hasC = Vector.sub (hasCatV, i) <> 0w0
                in
                  if s < 0 orelse e < s orelse e > totalCats then
                    MlError.fail (MlError.InvalidFormat, "non-monotonic gbdt_cat_offsets")
                  else if not hasC andalso s <> e then
                    MlError.fail (MlError.InvalidFormat, "gbdt_cat_offsets non-empty span for non-categorical node")
                  else chkOff (i + 1)
                end
          in
            chkOff 0
          end
      val offRef = ref 0
      val trees = Vector.tabulate (nTrees, fn tIdx =>
        let
          val nn = Vector.sub (counts, tIdx)
          val base = !offRef
          val () = offRef := base + nn
          val nodes = Vector.tabulate (nn, fn i =>
            let
              val src = base + i
              val hasC = Vector.sub (hasCatV, src) <> 0w0
              val catOpt =
                if not hasC then NONE
                else
                  let
                    val s = Vector.sub (catOffV, src)
                    val e = Vector.sub (catOffV, src + 1)
                  in
                    if s < 0 orelse e < s orelse e > totalCats then
                      MlError.fail (MlError.InvalidFormat, "invalid gbdt_cat_offsets range")
                    else
                      SOME (List.tabulate (e - s, fn k => Vector.sub (catValsV, s + k)))
                  end
            in
              {
                feature = Vector.sub (featV, src),
                threshold = RealVector.sub (thrV, src),
                catLeft = catOpt,
                defaultLeft = Vector.sub (defV, src) <> 0w0,
                leftChild = Vector.sub (lcV, src),
                rightChild = Vector.sub (rcV, src),
                gain = RealVector.sub (gainV, src),
                cover = RealVector.sub (covV, src),
                value = RealVector.sub (valV, src)
              }
            end)
          val tree : MlGbdt.gbdt_tree = {nodes = nodes}
          val () = validateGbdtDepthAndAcyclic (lim, tree)
        in
          tree
        end)
    in
      trees
    end

  fun packITrees (trees : MlAnomaly.itree vector) : (string * DynTensor.t) list =
    let
      val counts = Vector.map (fn t => Vector.length (#nodes t)) trees
      val maxSamps = Vector.map (fn t => #maxSamples t) trees
      val totalNodes = Vector.foldl (op +) 0 counts
      val featArr = Array.array (totalNodes, Int64.fromInt 0)
      val splitArr = RealArray.array (totalNodes, 0.0)
      val lcArr = Array.array (totalNodes, Int64.fromInt 0)
      val rcArr = Array.array (totalNodes, Int64.fromInt 0)
      val szArr = Array.array (totalNodes, Int64.fromInt 0)
      val offRef = ref 0
      val () = Vector.app (fn t =>
        let
          val nodes = #nodes t
          val nn = Vector.length nodes
          val base = !offRef
          fun lp i =
            if i >= nn then ()
            else
              let
                val dst = base + i
                val nd = Vector.sub (nodes, i)
              in
                Array.update (featArr, dst, Int64.fromInt (#feature nd));
                RealArray.update (splitArr, dst, #splitVal nd);
                Array.update (lcArr, dst, Int64.fromInt (#leftChild nd));
                Array.update (rcArr, dst, Int64.fromInt (#rightChild nd));
                Array.update (szArr, dst, Int64.fromInt (#size nd));
                lp (i + 1)
              end
        in
          lp 0;
          offRef := base + nn
        end) trees
    in
      [
        ("itree_node_counts", intVecToTensor counts),
        ("itree_max_samples", intVecToTensor maxSamps),
        ("itree_feature", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes], Array.vector featArr))),
        ("itree_split_val", DynTensor.F64 (Tensor.fromRealVector ([totalNodes], RealArray.vector splitArr))),
        ("itree_left_child", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes], Array.vector lcArr))),
        ("itree_right_child", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes], Array.vector rcArr))),
        ("itree_size", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([totalNodes], Array.vector szArr)))
      ]
    end

  fun unpackITrees (lim : MlError.limits, tbl : tensor_table) : MlAnomaly.itree vector =
    let
      val counts = tensorToIntVec (getI64 (tbl, "itree_node_counts"))
      val maxSamps = tensorToIntVec (getI64 (tbl, "itree_max_samples"))
      val nTrees = Vector.length counts
      val () = checkIntLimit ("n_trees", nTrees, #maxTrees lim)
      val () =
        if Vector.length maxSamps <> nTrees then
          MlError.fail (MlError.ShapeMismatch, "itree_max_samples length mismatch")
        else ()
      val featV = tensorToIntVec (getI64 (tbl, "itree_feature"))
      val splitV = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, "itree_split_val")))
      val lcV = tensorToIntVec (getI64 (tbl, "itree_left_child"))
      val rcV = tensorToIntVec (getI64 (tbl, "itree_right_child"))
      val szV = tensorToIntVec (getI64 (tbl, "itree_size"))
      val totalNodes = Vector.foldl (fn (c, acc) =>
        if c <= 0 then MlError.fail (MlError.InvalidFormat, "itree node count must be > 0")
        else if c > #maxNodes lim - acc then
          MlError.fail (MlError.LimitExceeded, "total itree nodes exceed maxNodes")
        else acc + c) 0 counts
      val () =
        if Vector.length featV <> totalNodes orelse RealVector.length splitV <> totalNodes
           orelse Vector.length lcV <> totalNodes orelse Vector.length rcV <> totalNodes
           orelse Vector.length szV <> totalNodes then
          MlError.fail (MlError.ShapeMismatch, "packed itree array lengths mismatch")
        else ()
      val offRef = ref 0
      val trees = Vector.tabulate (nTrees, fn tIdx =>
        let
          val nn = Vector.sub (counts, tIdx)
          val base = !offRef
          val () = offRef := base + nn
          val nodes = Vector.tabulate (nn, fn i =>
            let val src = base + i
            in
              {
                feature = Vector.sub (featV, src),
                splitVal = RealVector.sub (splitV, src),
                leftChild = Vector.sub (lcV, src),
                rightChild = Vector.sub (rcV, src),
                size = Vector.sub (szV, src)
              }
            end)
          val state = Array.array (nn, 0)
          val visited = ref 0
          fun dfs (u, d) =
            if u < 0 orelse u >= nn then
              MlError.fail (MlError.InvalidFormat, "itree node index out of bounds")
            else if d > #maxTreeDepth lim then
              MlError.fail (MlError.LimitExceeded, "itree depth exceeds maxTreeDepth")
            else
              case Array.sub (state, u) of
                1 => MlError.fail (MlError.InvalidFormat, "cycle in itree")
              | 2 => MlError.fail (MlError.InvalidFormat, "shared DAG node in itree")
              | _ =>
                  let
                    val nd = Vector.sub (nodes, u)
                    val f = #feature nd
                    val lc = #leftChild nd
                    val rc = #rightChild nd
                  in
                    Array.update (state, u, 1);
                    if f = ~1 then
                      if lc <> ~1 orelse rc <> ~1 then
                        MlError.fail (MlError.InvalidFormat, "itree leaf node has child")
                      else ()
                    else if f < 0 orelse lc = ~1 orelse rc = ~1 then
                      MlError.fail (MlError.InvalidFormat, "itree internal node has invalid feature or child")
                    else
                      (dfs (lc, d + 1); dfs (rc, d + 1));
                    Array.update (state, u, 2);
                    visited := !visited + 1
                  end
          val () = dfs (0, 0)
          val () =
            if !visited <> nn then
              MlError.fail (MlError.InvalidFormat, "unreachable node in itree")
            else ()
        in
          {maxSamples = Vector.sub (maxSamps, tIdx), nodes = nodes}
        end)
    in
      trees
    end

  fun packTensorVec (prefix : string, vec : Tensor.f64 vector) : (string * DynTensor.t) list =
    let
      val k = Vector.length vec
      val offs = Array.array (k + 1, Int64.fromInt 0)
      val totRef = ref 0
      val parts = Vector.tabulate (k, fn j =>
        let
          val tj = Tensor.contiguous (Vector.sub (vec, j))
          val rv = Tensor.toRealVector tj
          val n = RealVector.length rv
        in
          Array.update (offs, j, Int64.fromInt (!totRef));
          totRef := !totRef + n;
          rv
        end)
      val () = Array.update (offs, k, Int64.fromInt (!totRef))
      val flat = RealVector.concat (Vector.foldr (op ::) [] parts)
    in
      [
        (prefix ^ "_offsets", DynTensor.I64 (Tensor.fromVector TensorDtype.i64 ([k + 1], Array.vector offs))),
        (prefix ^ "_values", realVecToTensor flat)
      ]
    end

  fun unpackTensorVec (lim : MlError.limits, prefix : string, tbl : tensor_table) : Tensor.f64 vector =
    let
      val offs = tensorToIntVec (getI64 (tbl, prefix ^ "_offsets"))
      val vals = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, prefix ^ "_values")))
      val k = Vector.length offs - 1
      val () =
        if k <= 0 then MlError.fail (MlError.InvalidFormat, prefix ^ "_offsets empty")
        else checkIntLimit ("feature count", k, #maxFeatures lim)
      val total = RealVector.length vals
      val () =
        if Vector.sub (offs, 0) <> 0 orelse Vector.sub (offs, k) <> total then
          MlError.fail (MlError.InvalidFormat, prefix ^ "_offsets must span [0, total]")
        else ()
    in
      Vector.tabulate (k, fn j =>
        let
          val s = Vector.sub (offs, j)
          val e = Vector.sub (offs, j + 1)
        in
          if s < 0 orelse e < s orelse e > total then
            MlError.fail (MlError.InvalidFormat, "invalid " ^ prefix ^ "_offsets")
          else
            Tensor.fromRealVector ([e - s], RealVector.tabulate (e - s, fn i => RealVector.sub (vals, s + i)))
        end)
    end

  (* ---- SVM Kernel & GP Kernel Codecs ---- *)

  fun encodeSvmKernel (k : MlSvm.kernel) : Json.value * (string * DynTensor.t) list =
    case k of
      MlSvm.LinearKernel =>
        (Json.Object [("kind", Json.String "linear")], [])
    | MlSvm.PrecomputedKernel =>
        (Json.Object [("kind", Json.String "precomputed")], [])
    | MlSvm.RbfKernel gOpt =>
        (Json.Object [("kind", Json.String "rbf"), ("has_gamma", Json.Bool (Option.isSome gOpt))],
         [("kernel_gamma", optScalarF64 gOpt)])
    | MlSvm.PolyKernel {degree, gamma, coef0} =>
        (Json.Object [
           ("kind", Json.String "poly"),
           ("degree", Json.int degree),
           ("has_gamma", Json.Bool (Option.isSome gamma))
         ],
         [("kernel_gamma", optScalarF64 gamma), ("kernel_coef0", scalarF64 coef0)])
    | MlSvm.SigmoidKernel {gamma, coef0} =>
        (Json.Object [
           ("kind", Json.String "sigmoid"),
           ("has_gamma", Json.Bool (Option.isSome gamma))
         ],
         [("kernel_gamma", optScalarF64 gamma), ("kernel_coef0", scalarF64 coef0)])

  fun decodeSvmKernel (j : Json.value, tbl : tensor_table) : MlSvm.kernel =
    case reqString (j, "kind") of
      "linear" => MlSvm.LinearKernel
    | "precomputed" => MlSvm.PrecomputedKernel
    | "rbf" => MlSvm.RbfKernel (getOptScalarF64 (tbl, "kernel_gamma"))
    | "poly" =>
        MlSvm.PolyKernel {
          degree = reqInt (j, "degree"),
          gamma = getOptScalarF64 (tbl, "kernel_gamma"),
          coef0 = getScalarF64 (tbl, "kernel_coef0")
        }
    | "sigmoid" =>
        MlSvm.SigmoidKernel {
          gamma = getOptScalarF64 (tbl, "kernel_gamma"),
          coef0 = getScalarF64 (tbl, "kernel_coef0")
        }
    | s => MlError.fail (MlError.InvalidFormat, "unknown SVM kernel '" ^ s ^ "'")

  fun encodeBoundsOpt (bOpt : (real * real) option, tag : string)
      : Json.value * (string * DynTensor.t) list =
    case bOpt of
      NONE => (Json.Null, [])
    | SOME (lo, hi) =>
        (Json.String tag, [(tag, DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([2], [lo, hi])))])

  fun decodeBoundsOpt (j : Json.value, key : string, tbl : tensor_table)
      : (real * real) option =
    case reqField (j, key) of
      Json.Null => NONE
    | Json.String tag =>
        let
          val t = getF64 (tbl, tag)
        in
          if Tensor.shape t <> [2] then
            MlError.fail (MlError.ShapeMismatch, "kernel bounds tensor must have shape [2]")
          else SOME (Tensor.get (t, [0]), Tensor.get (t, [1]))
        end
    | _ => MlError.fail (MlError.InvalidFormat, "invalid bounds entry in kernel JSON")

  fun encodeGpKernel (k : MlGp.gp_kernel) : Json.value * (string * DynTensor.t) list =
    let
      val cnt = ref 0
      val tensorsRev = ref ([] : (string * DynTensor.t) list)
      fun pushT (entry : string * DynTensor.t) : unit =
        tensorsRev := entry :: !tensorsRev
      fun pushTs (entries : (string * DynTensor.t) list) : unit =
        List.app pushT entries
      fun nextTag pfx =
        let val n = !cnt in cnt := n + 1; pfx ^ "_" ^ Int.toString n end
      fun go (kern : MlGp.gp_kernel) : Json.value =
        case kern of
          MlGp.Rbf {lengthScale, bounds} =>
            let
              val lsTag = nextTag "gp_ls"
              val bTag = nextTag "gp_b"
              val (bJson, bT) = encodeBoundsOpt (bounds, bTag)
            in
              pushT (lsTag, DynTensor.F64 (Tensor.contiguous lengthScale));
              pushTs bT;
              Json.Object [("kind", Json.String "rbf"), ("ls", Json.String lsTag), ("bounds", bJson)]
            end
        | MlGp.Matern {nu, lengthScale, bounds} =>
            let
              val nuTag = nextTag "gp_nu"
              val lsTag = nextTag "gp_ls"
              val bTag = nextTag "gp_b"
              val (bJson, bT) = encodeBoundsOpt (bounds, bTag)
            in
              pushT (nuTag, scalarF64 nu);
              pushT (lsTag, DynTensor.F64 (Tensor.contiguous lengthScale));
              pushTs bT;
              Json.Object [
                ("kind", Json.String "matern"),
                ("nu", Json.String nuTag),
                ("ls", Json.String lsTag),
                ("bounds", bJson)
              ]
            end
        | MlGp.RationalQuadratic {lengthScale, alpha, bounds} =>
            let
              val lsTag = nextTag "gp_ls"
              val aTag = nextTag "gp_alpha"
              val bJson =
                case bounds of
                  NONE => Json.Null
                | SOME (b1, b2) =>
                    let
                      val t1 = nextTag "gp_b1"
                      val t2 = nextTag "gp_b2"
                      val (j1, ts1) = encodeBoundsOpt (SOME b1, t1)
                      val (j2, ts2) = encodeBoundsOpt (SOME b2, t2)
                    in
                      pushTs ts1;
                      pushTs ts2;
                      Json.Array [j1, j2]
                    end
            in
              pushT (lsTag, DynTensor.F64 (Tensor.contiguous lengthScale));
              pushT (aTag, scalarF64 alpha);
              Json.Object [
                ("kind", Json.String "rq"),
                ("ls", Json.String lsTag),
                ("alpha", Json.String aTag),
                ("bounds", bJson)
              ]
            end
        | MlGp.ExpSineSquared {lengthScale, periodicity} =>
            let
              val lsTag = nextTag "gp_ls"
              val pTag = nextTag "gp_per"
            in
              pushT (lsTag, scalarF64 lengthScale);
              pushT (pTag, scalarF64 periodicity);
              Json.Object [("kind", Json.String "exp_sine_sq"), ("ls", Json.String lsTag), ("per", Json.String pTag)]
            end
        | MlGp.DotProduct {sigma0} =>
            let val sTag = nextTag "gp_sig0"
            in
              pushT (sTag, scalarF64 sigma0);
              Json.Object [("kind", Json.String "dot"), ("sigma0", Json.String sTag)]
            end
        | MlGp.White {noiseLevel, bounds} =>
            let
              val nTag = nextTag "gp_noise"
              val bTag = nextTag "gp_b"
              val (bJson, bT) = encodeBoundsOpt (bounds, bTag)
            in
              pushT (nTag, scalarF64 noiseLevel);
              pushTs bT;
              Json.Object [("kind", Json.String "white"), ("noise", Json.String nTag), ("bounds", bJson)]
            end
        | MlGp.Constant {constantValue, bounds} =>
            let
              val cTag = nextTag "gp_const"
              val bTag = nextTag "gp_b"
              val (bJson, bT) = encodeBoundsOpt (bounds, bTag)
            in
              pushT (cTag, scalarF64 constantValue);
              pushTs bT;
              Json.Object [("kind", Json.String "const"), ("val", Json.String cTag), ("bounds", bJson)]
            end
        | MlGp.Sum (a, b) =>
            let
              val ja = go a
              val jb = go b
            in
              Json.Object [("kind", Json.String "sum"), ("left", ja), ("right", jb)]
            end
        | MlGp.Product (a, b) =>
            let
              val ja = go a
              val jb = go b
            in
              Json.Object [("kind", Json.String "prod"), ("left", ja), ("right", jb)]
            end
      val j = go k
    in
      (j, List.rev (!tensorsRev))
    end

  fun decodeGpKernel (lim : MlError.limits, j : Json.value, tbl : tensor_table) : MlGp.gp_kernel =
    let
      fun go (v : Json.value, depth : int) : MlGp.gp_kernel =
        if depth > #maxJsonDepth lim then
          MlError.fail (MlError.LimitExceeded, "GP kernel nesting exceeds maxJsonDepth")
        else
          case reqString (v, "kind") of
            "rbf" =>
              MlGp.Rbf {
                lengthScale = getF64 (tbl, reqString (v, "ls")),
                bounds = decodeBoundsOpt (v, "bounds", tbl)
              }
          | "matern" =>
              MlGp.Matern {
                nu = getScalarF64 (tbl, reqString (v, "nu")),
                lengthScale = getF64 (tbl, reqString (v, "ls")),
                bounds = decodeBoundsOpt (v, "bounds", tbl)
              }
          | "rq" =>
              let
                val bOpt =
                  case reqField (v, "bounds") of
                    Json.Null => NONE
                  | Json.Array [Json.String t1, Json.String t2] =>
                      let
                        val a1 = getF64 (tbl, t1)
                        val a2 = getF64 (tbl, t2)
                      in
                        if Tensor.shape a1 <> [2] orelse Tensor.shape a2 <> [2] then
                          MlError.fail (MlError.ShapeMismatch, "RQ bounds shape mismatch")
                        else
                          SOME ((Tensor.get (a1, [0]), Tensor.get (a1, [1])),
                                (Tensor.get (a2, [0]), Tensor.get (a2, [1])))
                      end
                  | _ => MlError.fail (MlError.InvalidFormat, "invalid RQ kernel bounds")
              in
                MlGp.RationalQuadratic {
                  lengthScale = getF64 (tbl, reqString (v, "ls")),
                  alpha = getScalarF64 (tbl, reqString (v, "alpha")),
                  bounds = bOpt
                }
              end
          | "exp_sine_sq" =>
              MlGp.ExpSineSquared {
                lengthScale = getScalarF64 (tbl, reqString (v, "ls")),
                periodicity = getScalarF64 (tbl, reqString (v, "per"))
              }
          | "dot" =>
              MlGp.DotProduct {sigma0 = getScalarF64 (tbl, reqString (v, "sigma0"))}
          | "white" =>
              MlGp.White {
                noiseLevel = getScalarF64 (tbl, reqString (v, "noise")),
                bounds = decodeBoundsOpt (v, "bounds", tbl)
              }
          | "const" =>
              MlGp.Constant {
                constantValue = getScalarF64 (tbl, reqString (v, "val")),
                bounds = decodeBoundsOpt (v, "bounds", tbl)
              }
          | "sum" => MlGp.Sum (go (reqField (v, "left"), depth + 1), go (reqField (v, "right"), depth + 1))
          | "prod" => MlGp.Product (go (reqField (v, "left"), depth + 1), go (reqField (v, "right"), depth + 1))
          | s => MlError.fail (MlError.InvalidFormat, "unknown GP kernel '" ^ s ^ "'")
    in
      go (j, 0)
    end

  fun gbdtLossToJson (loss : MlGbdt.loss_fn) : Json.value * (string * DynTensor.t) list =
    case loss of
      MlGbdt.SquaredError => (Json.Object [("kind", Json.String "squared_error")], [])
    | MlGbdt.AbsoluteError => (Json.Object [("kind", Json.String "absolute_error")], [])
    | MlGbdt.Huber d => (Json.Object [("kind", Json.String "huber")], [("loss_param", scalarF64 d)])
    | MlGbdt.Quantile a => (Json.Object [("kind", Json.String "quantile")], [("loss_param", scalarF64 a)])
    | MlGbdt.Poisson => (Json.Object [("kind", Json.String "poisson")], [])
    | MlGbdt.LogLoss => (Json.Object [("kind", Json.String "log_loss")], [])
    | MlGbdt.MultiSoftmax => (Json.Object [("kind", Json.String "multi_softmax")], [])
    | MlGbdt.LambdaRank => (Json.Object [("kind", Json.String "lambda_rank")], [])

  fun jsonToGbdtLoss (j : Json.value, tbl : tensor_table) : MlGbdt.loss_fn =
    case reqString (j, "kind") of
      "squared_error" => MlGbdt.SquaredError
    | "absolute_error" => MlGbdt.AbsoluteError
    | "huber" => MlGbdt.Huber (getScalarF64 (tbl, "loss_param"))
    | "quantile" => MlGbdt.Quantile (getScalarF64 (tbl, "loss_param"))
    | "poisson" => MlGbdt.Poisson
    | "log_loss" => MlGbdt.LogLoss
    | "multi_softmax" => MlGbdt.MultiSoftmax
    | "lambda_rank" => MlGbdt.LambdaRank
    | s => MlError.fail (MlError.InvalidFormat, "unknown GBDT loss '" ^ s ^ "'")

  fun covTypeToString (c : MlCluster.cov_type) : string =
    case c of
      MlCluster.FullCov => "full"
    | MlCluster.TiedCov => "tied"
    | MlCluster.DiagCov => "diag"
    | MlCluster.SphericalCov => "spherical"

  fun stringToCovType (s : string) : MlCluster.cov_type =
    case s of
      "full" => MlCluster.FullCov
    | "tied" => MlCluster.TiedCov
    | "diag" => MlCluster.DiagCov
    | "spherical" => MlCluster.SphericalCov
    | _ => MlError.fail (MlError.InvalidFormat, "unknown GMM cov_type '" ^ s ^ "'")

  fun findUnseenCategory (cat : Tensor.f64) : real =
    let
      val rv = Tensor.toRealVector (Tensor.contiguous cat)
      val n = RealVector.length rv
      fun contains (x : real) : bool =
        let
          fun lp i =
            if i >= n then false
            else if Real.== (RealVector.sub (rv, i), x) then true
            else lp (i + 1)
        in
          lp 0
        end
    in
      if n = 0 then 0.0
      else
        let
          val lo = RealVector.sub (rv, 0)
          val hi = RealVector.sub (rv, n - 1)
          val cands = [hi + 1.0, hi * 2.0 + 1.0, lo - 1.0, lo * 2.0 - 1.0, 0.0, 1.0, ~1.0, 0.5]
          fun tryList [] =
                let
                  fun tryGap i =
                    if i >= n - 1 then 0.0
                    else
                      let
                        val a = RealVector.sub (rv, i)
                        val b = RealVector.sub (rv, i + 1)
                        val mid = a * 0.5 + b * 0.5
                      in
                        if Real.isFinite mid andalso mid > a andalso mid < b then mid
                        else tryGap (i + 1)
                      end
                in
                  tryGap 0
                end
            | tryList (c :: cs) =
                if Real.isFinite c andalso not (contains c) then c
                else tryList cs
        in
          tryList cands
        end
    end

  fun makeUnseenProbeRow (cats : Tensor.f64 vector) : Tensor.f64 =
    let
      val p = Vector.length cats
      val rv = RealVector.tabulate (p, fn j =>
        let val cj = Vector.sub (cats, j)
        in
          if j = 0 then findUnseenCategory cj
          else Tensor.get (cj, [0])
        end)
    in
      Tensor.fromRealVector ([1, p], rv)
    end

  fun detectOneHotHandleUnknown (mod0 : MlPreproc.one_hot_encoder, cats : Tensor.f64 vector) : string =
    if Vector.length cats = 0 then "error"
    else
      ((ignore (MlPreproc.transformOneHotDense mod0 (makeUnseenProbeRow cats)); "ignore")
       handle MlError.MlError _ => "error")

  fun detectOrdinalUnknownPolicy (mod0 : MlPreproc.ordinal_encoder, cats : Tensor.f64 vector)
      : string * real option =
    if Vector.length cats = 0 then ("error", NONE)
    else
      ((let
          val out = MlPreproc.transformOrdinalEncoder mod0 (makeUnseenProbeRow cats)
        in
          ("use_encoded_value", SOME (Tensor.get (out, [0, 0])))
        end)
       handle MlError.MlError _ => ("error", NONE))

  (* ---- Model -> (JSON params, SafeTensors entries) ---- *)

  fun serializeModel (m : model) : string * (string * Json.value) list * (string * DynTensor.t) list =
    case m of
      LinearRegression mod0 =>
        let
          val {coef, intercept} = MlLinear.linearRegParams mod0
          val nFeat =
            case Tensor.shape coef of
              [p] => p
            | [_, p] => p
            | _ => 0
        in
          ("LinearRegression",
           [("n_features", Json.int nFeat)],
           [("coef", DynTensor.F64 (Tensor.contiguous coef)),
            ("intercept", DynTensor.F64 (Tensor.contiguous intercept))])
        end
    | Ridge mod0 =>
        let
          val {coef, intercept, alpha} = MlLinear.ridgeParams mod0
          val nFeat =
            case Tensor.shape coef of
              [p] => p
            | [_, p] => p
            | _ => 0
        in
          ("Ridge",
           [("n_features", Json.int nFeat)],
           [("coef", DynTensor.F64 (Tensor.contiguous coef)),
            ("intercept", DynTensor.F64 (Tensor.contiguous intercept)),
            ("alpha", scalarF64 alpha)])
        end
    | Lasso mod0 =>
        let
          val {coef, intercept, dualGap, nIter} = MlLinear.lassoParams mod0
        in
          ("Lasso",
           [("n_features", Json.int (Tensor.size coef)),
            ("n_iter", Json.int nIter)],
           [("coef", DynTensor.F64 (Tensor.contiguous coef)),
            ("intercept", DynTensor.F64 (Tensor.contiguous intercept)),
            ("dual_gap", scalarF64 dualGap)])
        end
    | LogisticRegression mod0 =>
        let
          val {classes, coef, intercept, ...} = MlLinear.logisticParams mod0
          val nFeat = case Tensor.shape coef of [_, p] => p | _ => 0
        in
          ("LogisticRegression",
           [("n_classes", Json.int (Tensor.size classes)),
            ("n_features", Json.int nFeat)],
           [("classes", DynTensor.I64 (Tensor.contiguous classes)),
            ("coef", DynTensor.F64 (Tensor.contiguous coef)),
            ("intercept", DynTensor.F64 (Tensor.contiguous intercept))])
        end
    | RidgeClassifier mod0 =>
        let
          val {classes, coef, intercept, alpha} = MlLinear.ridgeClassifierParams mod0
          val nFeat = case Tensor.shape coef of [_, p] => p | _ => 0
        in
          ("RidgeClassifier",
           [("n_classes", Json.int (Tensor.size classes)),
            ("n_features", Json.int nFeat)],
           [("classes", DynTensor.I64 (Tensor.contiguous classes)),
            ("coef", DynTensor.F64 (Tensor.contiguous coef)),
            ("intercept", DynTensor.F64 (Tensor.contiguous intercept)),
            ("alpha", scalarF64 alpha)])
        end
    | Huber mod0 =>
        let
          val {coef, intercept, scale} = MlLinear.huberParams mod0
        in
          ("Huber",
           [("n_features", Json.int (Tensor.size coef))],
           [("coef", DynTensor.F64 (Tensor.contiguous coef)),
            ("intercept", scalarF64 intercept),
            ("scale", scalarF64 scale)])
        end
    | Quantile mod0 =>
        let
          val {coef, intercept} = MlLinear.quantileRegParams mod0
        in
          ("Quantile",
           [("n_features", Json.int (Tensor.size coef))],
           [("coef", DynTensor.F64 (Tensor.contiguous coef)),
            ("intercept", scalarF64 intercept)])
        end
    | SgdClassifier mod0 =>
        let
          val {classes, coef, intercept} = MlLinear.sgdClassifierParams mod0
          val nFeat = case Tensor.shape coef of [_, p] => p | _ => 0
        in
          ("SgdClassifier",
           [("n_classes", Json.int (Tensor.size classes)),
            ("n_features", Json.int nFeat)],
           [("classes", DynTensor.I64 (Tensor.contiguous classes)),
            ("coef", DynTensor.F64 (Tensor.contiguous coef)),
            ("intercept", DynTensor.F64 (Tensor.contiguous intercept))])
        end
    | SgdRegressor mod0 =>
        let
          val {coef, intercept} = MlLinear.sgdRegressorParams mod0
        in
          ("SgdRegressor",
           [("n_features", Json.int (Tensor.size coef))],
           [("coef", DynTensor.F64 (Tensor.contiguous coef)),
            ("intercept", scalarF64 intercept)])
        end
    | Nb mod0 =>
        let
          val {kind, classes, logPriors, featureStats, extra} = MlLinear.nbInfo mod0
          val nFeat = case Tensor.shape featureStats of [_, p] => p | _ => 0
          val baseTs = [
            ("classes", DynTensor.I64 (Tensor.contiguous classes)),
            ("log_priors", DynTensor.F64 (Tensor.contiguous logPriors)),
            ("feature_stats", DynTensor.F64 (Tensor.contiguous featureStats))
          ]
          val ts =
            case extra of
              NONE => baseTs
            | SOME ex => ("extra", DynTensor.F64 (Tensor.contiguous ex)) :: baseTs
        in
          ("Nb",
           [("kind", Json.String kind),
            ("n_classes", Json.int (Tensor.size classes)),
            ("n_features", Json.int nFeat)],
           ts)
        end
    | StandardScaler mod0 =>
        let val {mean, scale, nFeatures} = MlPreproc.standardScalerParams mod0
        in
          ("StandardScaler",
           [("n_features", Json.int nFeatures)],
           [("mean", DynTensor.F64 (Tensor.contiguous mean)),
            ("scale", DynTensor.F64 (Tensor.contiguous scale))])
        end
    | MinMaxScaler mod0 =>
        let val {scale, minOffset, dataMin, dataMax} = MlPreproc.minMaxScalerParams mod0
        in
          ("MinMaxScaler",
           [("n_features", Json.int (Tensor.size scale))],
           [("scale", DynTensor.F64 (Tensor.contiguous scale)),
            ("min_offset", DynTensor.F64 (Tensor.contiguous minOffset)),
            ("data_min", DynTensor.F64 (Tensor.contiguous dataMin)),
            ("data_max", DynTensor.F64 (Tensor.contiguous dataMax))])
        end
    | RobustScaler mod0 =>
        let val {center, scale, nFeatures} = MlPreproc.robustScalerParams mod0
        in
          ("RobustScaler",
           [("n_features", Json.int nFeatures)],
           [("center", DynTensor.F64 (Tensor.contiguous center)),
            ("scale", DynTensor.F64 (Tensor.contiguous scale))])
        end
    | MaxAbsScaler mod0 =>
        let val {scale, maxAbs, nFeatures} = MlPreproc.maxAbsScalerParams mod0
        in
          ("MaxAbsScaler",
           [("n_features", Json.int nFeatures)],
           [("scale", DynTensor.F64 (Tensor.contiguous scale)),
            ("max_abs", DynTensor.F64 (Tensor.contiguous maxAbs))])
        end
    | QuantileTransformer mod0 =>
        let
          val {quantiles, references, outputDistribution} = MlPreproc.quantileParams mod0
          val nFeat = case Tensor.shape quantiles of [_, p] => p | _ => 0
        in
          ("QuantileTransformer",
           [("output_distribution", Json.String outputDistribution),
            ("n_features", Json.int nFeat)],
           [("quantiles", DynTensor.F64 (Tensor.contiguous quantiles)),
            ("references", DynTensor.F64 (Tensor.contiguous references))])
        end
    | PowerTransformer mod0 =>
        let
          val {lambdas, mean, scale, method, standardize} = MlPreproc.powerParams mod0
          val mStr =
            case method of
              MlPreproc.YeoJohnson => "yeo-johnson"
            | MlPreproc.BoxCox => "box-cox"
        in
          ("PowerTransformer",
           [("method", Json.String mStr),
            ("standardize", Json.Bool standardize),
            ("n_features", Json.int (Tensor.size lambdas))],
           [("lambdas", DynTensor.F64 (Tensor.contiguous lambdas)),
            ("mean", DynTensor.F64 (Tensor.contiguous mean)),
            ("scale", DynTensor.F64 (Tensor.contiguous scale))])
        end
    | LabelEncoder mod0 =>
        let
          val cls = MlPreproc.labelClasses mod0
          val clsList = Vector.foldr (fn (s, acc) => Json.String s :: acc) [] cls
        in
          ("LabelEncoder",
           [("n_classes", Json.int (Vector.length cls)),
            ("classes", Json.Array clsList)],
           [])
        end
    | OneHotEncoder mod0 =>
        let
          val cats = MlPreproc.oneHotCategories mod0
          val handleUnk = detectOneHotHandleUnknown (mod0, cats)
        in
          ("OneHotEncoder",
           [("n_features", Json.int (Vector.length cats)),
            ("handle_unknown", Json.String handleUnk)],
           packTensorVec ("cat", cats))
        end
    | OrdinalEncoder mod0 =>
        let
          val cats = MlPreproc.ordinalCategories mod0
          val (handleUnk, unkValOpt) = detectOrdinalUnknownPolicy (mod0, cats)
          val baseTs = packTensorVec ("cat", cats)
          val ts =
            case unkValOpt of
              NONE => baseTs
            | SOME _ => ("unknown_value", optScalarF64 unkValOpt) :: baseTs
        in
          ("OrdinalEncoder",
           [("n_features", Json.int (Vector.length cats)),
            ("handle_unknown", Json.String handleUnk)],
           ts)
        end
    | SimpleImputer mod0 =>
        let
          val {statistics, nFeatures} = MlPreproc.simpleImputerStats mod0
        in
          ("SimpleImputer",
           [("n_features", Json.int nFeatures)],
           [("statistics", DynTensor.F64 (Tensor.contiguous statistics))])
        end
    | DtClassifier mod0 =>
        let
          val {classes, nFeatures, tree} = MlTree.dtClassifierTree mod0
          val trees = Vector.fromList [tree]
          val nNodes = Vector.length (#feature tree)
        in
          ("DtClassifier",
           [("n_classes", Json.int (Tensor.size classes)),
            ("n_features", Json.int nFeatures),
            ("n_trees", Json.int 1),
            ("n_nodes", Json.int nNodes)],
           ("classes", DynTensor.I64 (Tensor.contiguous classes)) :: packCartTrees trees)
        end
    | DtRegressor mod0 =>
        let
          val {nFeatures, tree} = MlTree.dtRegressorTree mod0
          val trees = Vector.fromList [tree]
          val nNodes = Vector.length (#feature tree)
        in
          ("DtRegressor",
           [("n_features", Json.int nFeatures),
            ("n_trees", Json.int 1),
            ("n_nodes", Json.int nNodes)],
           packCartTrees trees)
        end
    | RfClassifier mod0 =>
        let
          val {classes, nFeatures, trees} = MlTree.rfClassifierTrees mod0
          val oobOpt = MlTree.rfClassifierOobScore mod0
          val nNodes = Vector.foldl (fn (t, a) => a + Vector.length (#feature t)) 0 trees
        in
          ("RfClassifier",
           [("n_classes", Json.int (Tensor.size classes)),
            ("n_features", Json.int nFeatures),
            ("n_trees", Json.int (Vector.length trees)),
            ("n_nodes", Json.int nNodes)],
           ("classes", DynTensor.I64 (Tensor.contiguous classes)) ::
           ("oob_score", optScalarF64 oobOpt) ::
           packCartTrees trees)
        end
    | RfRegressor mod0 =>
        let
          val {nFeatures, trees} = MlTree.rfRegressorTrees mod0
          val oobOpt = MlTree.rfRegressorOobScore mod0
          val nNodes = Vector.foldl (fn (t, a) => a + Vector.length (#feature t)) 0 trees
        in
          ("RfRegressor",
           [("n_features", Json.int nFeatures),
            ("n_trees", Json.int (Vector.length trees)),
            ("n_nodes", Json.int nNodes)],
           ("oob_score", optScalarF64 oobOpt) :: packCartTrees trees)
        end
    | EtClassifier mod0 =>
        let
          val {classes, nFeatures, trees} = MlTree.etClassifierTrees mod0
          val nNodes = Vector.foldl (fn (t, a) => a + Vector.length (#feature t)) 0 trees
        in
          ("EtClassifier",
           [("n_classes", Json.int (Tensor.size classes)),
            ("n_features", Json.int nFeatures),
            ("n_trees", Json.int (Vector.length trees)),
            ("n_nodes", Json.int nNodes)],
           ("classes", DynTensor.I64 (Tensor.contiguous classes)) :: packCartTrees trees)
        end
    | EtRegressor mod0 =>
        let
          val {nFeatures, trees} = MlTree.etRegressorTrees mod0
          val nNodes = Vector.foldl (fn (t, a) => a + Vector.length (#feature t)) 0 trees
        in
          ("EtRegressor",
           [("n_features", Json.int nFeatures),
            ("n_trees", Json.int (Vector.length trees)),
            ("n_nodes", Json.int nNodes)],
           packCartTrees trees)
        end
    | AdaBoostClassifier mod0 =>
        let
          val {classes, nFeatures, trees, estimatorWeights} = MlTree.adaBoostClassifierInfo mod0
          val nNodes = Vector.foldl (fn (t, a) => a + Vector.length (#feature t)) 0 trees
        in
          ("AdaBoostClassifier",
           [("n_classes", Json.int (Tensor.size classes)),
            ("n_features", Json.int nFeatures),
            ("n_trees", Json.int (Vector.length trees)),
            ("n_nodes", Json.int nNodes)],
           ("classes", DynTensor.I64 (Tensor.contiguous classes)) ::
           ("estimator_weights", realVecToTensor estimatorWeights) ::
           packCartTrees trees)
        end
    | AdaBoostRegressor mod0 =>
        let
          val {nFeatures, trees, estimatorWeights} = MlTree.adaBoostRegressorInfo mod0
          val nNodes = Vector.foldl (fn (t, a) => a + Vector.length (#feature t)) 0 trees
        in
          ("AdaBoostRegressor",
           [("n_features", Json.int nFeatures),
            ("n_trees", Json.int (Vector.length trees)),
            ("n_nodes", Json.int nNodes)],
           ("estimator_weights", realVecToTensor estimatorWeights) ::
           packCartTrees trees)
        end
    | HistGbdtClassifier mod0 =>
        let
          val {classes, baseScores, trees, nFeatures, learningRate} = MlGbdt.classifierTrees mod0
          val nNodes = Vector.foldl (fn (t, a) => a + Vector.length (#nodes t)) 0 trees
          val bsRv = RealVector.tabulate (Vector.length baseScores, fn i => Vector.sub (baseScores, i))
        in
          ("HistGbdtClassifier",
           [("n_classes", Json.int (Tensor.size classes)),
            ("n_features", Json.int nFeatures),
            ("n_trees", Json.int (Vector.length trees)),
            ("n_nodes", Json.int nNodes)],
           ("classes", DynTensor.I64 (Tensor.contiguous classes)) ::
           ("base_scores", realVecToTensor bsRv) ::
           ("learning_rate", scalarF64 learningRate) ::
           packGbdtTrees trees)
        end
    | HistGbdtRegressor mod0 =>
        let
          val {baseScore, trees, nFeatures, learningRate, loss} = MlGbdt.regressorTrees mod0
          val nNodes = Vector.foldl (fn (t, a) => a + Vector.length (#nodes t)) 0 trees
          val (lossJ, lossTs) = gbdtLossToJson loss
        in
          ("HistGbdtRegressor",
           [("n_features", Json.int nFeatures),
            ("n_trees", Json.int (Vector.length trees)),
            ("n_nodes", Json.int nNodes),
            ("loss", lossJ)],
           ("base_score", scalarF64 baseScore) ::
           ("learning_rate", scalarF64 learningRate) ::
           (lossTs @ packGbdtTrees trees))
        end
    | Svc mod0 =>
        let
          val {supportIdx, supportVectors, dualCoef, intercept, classes, nSupport, kernel, probA, probB} =
            MlSvm.svcSupportVectors mod0
          val (kernJ, kernTs) = encodeSvmKernel kernel
          val nFeat = case Tensor.shape supportVectors of [_, p] => p | _ => 0
          val baseTs = [
            ("support_idx", DynTensor.I64 (Tensor.contiguous supportIdx)),
            ("support_vectors", DynTensor.F64 (Tensor.contiguous supportVectors)),
            ("dual_coef", DynTensor.F64 (Tensor.contiguous dualCoef)),
            ("intercept", DynTensor.F64 (Tensor.contiguous intercept)),
            ("classes", DynTensor.I64 (Tensor.contiguous classes)),
            ("n_support", DynTensor.I64 (Tensor.contiguous nSupport))
          ] @ kernTs
          val ts =
            case (probA, probB) of
              (SOME pa, SOME pb) =>
                ("prob_a", DynTensor.F64 (Tensor.contiguous pa)) ::
                ("prob_b", DynTensor.F64 (Tensor.contiguous pb)) :: baseTs
            | _ => baseTs
        in
          ("Svc",
           [("n_classes", Json.int (Tensor.size classes)),
            ("n_features", Json.int nFeat),
            ("n_support_vectors", Json.int (Tensor.size supportIdx)),
            ("kernel", kernJ)],
           ts)
        end
    | Svr mod0 =>
        let
          val {supportIdx, supportVectors, dualCoef, intercept, kernel} = MlSvm.svrSupportVectors mod0
          val (kernJ, kernTs) = encodeSvmKernel kernel
          val nFeat = case Tensor.shape supportVectors of [_, p] => p | _ => 0
        in
          ("Svr",
           [("n_features", Json.int nFeat),
            ("n_support_vectors", Json.int (Tensor.size supportIdx)),
            ("kernel", kernJ)],
           [("support_idx", DynTensor.I64 (Tensor.contiguous supportIdx)),
            ("support_vectors", DynTensor.F64 (Tensor.contiguous supportVectors)),
            ("dual_coef", DynTensor.F64 (Tensor.contiguous dualCoef)),
            ("intercept", scalarF64 intercept)] @ kernTs)
        end
    | LinearSvc mod0 =>
        let
          val {classes, coef, intercept} = MlSvm.linearSvcParams mod0
          val nFeat = case Tensor.shape coef of [_, p] => p | _ => 0
        in
          ("LinearSvc",
           [("n_classes", Json.int (Tensor.size classes)),
            ("n_features", Json.int nFeat)],
           [("classes", DynTensor.I64 (Tensor.contiguous classes)),
            ("coef", DynTensor.F64 (Tensor.contiguous coef)),
            ("intercept", DynTensor.F64 (Tensor.contiguous intercept))])
        end
    | LinearSvr mod0 =>
        let
          val {coef, intercept} = MlSvm.linearSvrParams mod0
        in
          ("LinearSvr",
           [("n_features", Json.int (Tensor.size coef))],
           [("coef", DynTensor.F64 (Tensor.contiguous coef)),
            ("intercept", scalarF64 intercept)])
        end
    | Gpr mod0 =>
        let
          val {xTrain, alpha, choleskyL, kernel, yMean, yStd} = MlGp.gprInfo mod0
          val (nSamp, nFeat) = case Tensor.shape xTrain of [n, p] => (n, p) | _ => (0, 0)
          val (kernJ, kernTs) = encodeGpKernel kernel
        in
          ("Gpr",
           [("n_samples", Json.int nSamp),
            ("n_features", Json.int nFeat),
            ("kernel", kernJ)],
           [("x_train", DynTensor.F64 (Tensor.contiguous xTrain)),
            ("alpha", DynTensor.F64 (Tensor.contiguous alpha)),
            ("cholesky_l", DynTensor.F64 (Tensor.contiguous choleskyL)),
            ("y_mean", scalarF64 yMean),
            ("y_std", scalarF64 yStd)] @ kernTs)
        end
    | KMeans mod0 =>
        let
          val {centers, labels, inertia, nIter} = MlCluster.kmeansInfo mod0
          val (nClust, nFeat) = case Tensor.shape centers of [k, p] => (k, p) | _ => (0, 0)
        in
          ("KMeans",
           [("n_clusters", Json.int nClust),
            ("n_features", Json.int nFeat),
            ("n_samples", Json.int (Tensor.size labels)),
            ("n_iter", Json.int nIter)],
           [("centers", DynTensor.F64 (Tensor.contiguous centers)),
            ("labels", DynTensor.I64 (Tensor.contiguous labels)),
            ("inertia", scalarF64 inertia)])
        end
    | Gmm mod0 =>
        let
          val {weights, means, covariances, covType, ...} = MlCluster.gmmParams mod0
          val (nComp, nFeat) = case Tensor.shape means of [k, p] => (k, p) | _ => (0, 0)
        in
          ("Gmm",
           [("n_components", Json.int nComp),
            ("n_features", Json.int nFeat),
            ("cov_type", Json.String (covTypeToString covType))],
           [("weights", DynTensor.F64 (Tensor.contiguous weights)),
            ("means", DynTensor.F64 (Tensor.contiguous means)),
            ("covariances", DynTensor.F64 (Tensor.contiguous covariances))])
        end
    | IForest mod0 =>
        let
          val {trees, maxSamples, nFeatures, offset} = MlAnomaly.iforestTrees mod0
          val nNodes = Vector.foldl (fn (t, a) => a + Vector.length (#nodes t)) 0 trees
        in
          ("IForest",
           [("n_features", Json.int nFeatures),
            ("n_samples", Json.int maxSamples),
            ("n_trees", Json.int (Vector.length trees)),
            ("n_nodes", Json.int nNodes)],
           ("offset", scalarF64 offset) :: packITrees trees)
        end
    | EllipticEnvelope mod0 =>
        let
          val {location, covariance, precision, offset, support} = MlAnomaly.ellipticEnvelopeParams mod0
        in
          ("EllipticEnvelope",
           [("n_features", Json.int (Tensor.size location)),
            ("n_samples", Json.int (Tensor.size support))],
           [("location", DynTensor.F64 (Tensor.contiguous location)),
            ("covariance", DynTensor.F64 (Tensor.contiguous covariance)),
            ("precision", DynTensor.F64 (Tensor.contiguous precision)),
            ("offset", scalarF64 offset),
            ("support", DynTensor.Bool (Tensor.contiguous support))])
        end
    | Pca mod0 =>
        let
          val {components, explainedVariance, explainedVarianceRatio, singularValues, mean, nComponents} =
            MlDimReduce.pcaInfo mod0
          val whiten = MlDimReduce.pcaWhiten mod0
          val nFeat = case Tensor.shape components of [_, p] => p | _ => 0
        in
          ("Pca",
           [("n_components", Json.int nComponents),
            ("n_features", Json.int nFeat),
            ("whiten", Json.Bool whiten)],
           [("components", DynTensor.F64 (Tensor.contiguous components)),
            ("explained_variance", DynTensor.F64 (Tensor.contiguous explainedVariance)),
            ("explained_variance_ratio", DynTensor.F64 (Tensor.contiguous explainedVarianceRatio)),
            ("singular_values", DynTensor.F64 (Tensor.contiguous singularValues)),
            ("mean", DynTensor.F64 (Tensor.contiguous mean))])
        end
    | TruncatedSvd mod0 =>
        let
          val {components, explainedVariance, explainedVarianceRatio, singularValues, nComponents} =
            MlDimReduce.truncatedSvdInfo mod0
          val nFeat = case Tensor.shape components of [_, p] => p | _ => 0
        in
          ("TruncatedSvd",
           [("n_components", Json.int nComponents),
            ("n_features", Json.int nFeat)],
           [("components", DynTensor.F64 (Tensor.contiguous components)),
            ("explained_variance", DynTensor.F64 (Tensor.contiguous explainedVariance)),
            ("explained_variance_ratio", DynTensor.F64 (Tensor.contiguous explainedVarianceRatio)),
            ("singular_values", DynTensor.F64 (Tensor.contiguous singularValues))])
        end
    | Nmf mod0 =>
        let
          val {components, nComponents, ...} = MlDimReduce.nmfInfo mod0
          val nFeat = case Tensor.shape components of [_, p] => p | _ => 0
        in
          ("Nmf",
           [("n_components", Json.int nComponents),
            ("n_features", Json.int nFeat)],
           [("components", DynTensor.F64 (Tensor.contiguous components))])
        end
    | Isotonic mod0 =>
        let
          val {xThresholds, yThresholds, increasing, yMin, yMax, outOfBounds} =
            MlCalibrate.isotonicThresholds mod0
        in
          ("Isotonic",
           [("increasing", Json.Bool increasing),
            ("out_of_bounds", Json.String outOfBounds),
            ("n_samples", Json.int (Tensor.size xThresholds))],
           [("x_thresholds", DynTensor.F64 (Tensor.contiguous xThresholds)),
            ("y_thresholds", DynTensor.F64 (Tensor.contiguous yThresholds)),
            ("y_min", optScalarF64 yMin),
            ("y_max", optScalarF64 yMax)])
        end
    | Platt mod0 =>
        let
          val {a, b, classes} = MlCalibrate.plattParams mod0
        in
          ("Platt",
           [("n_classes", Json.int (Tensor.size classes))],
           [("a", scalarF64 a),
            ("b", scalarF64 b),
            ("classes", DynTensor.I64 (Tensor.contiguous classes))])
        end
    | Temperature mod0 =>
        let
          val {temperature, classes} = MlCalibrate.temperatureParam mod0
        in
          ("Temperature",
           [("n_classes", Json.int (Tensor.size classes))],
           [("temperature", scalarF64 temperature),
            ("classes", DynTensor.I64 (Tensor.contiguous classes))])
        end

  (* ---- Deserialization via from*Spec ---- *)

  fun reconstructModel (lim : MlError.limits, modelType : string, params : Json.value,
                        tbl : tensor_table) : model =
    case modelType of
      "LinearRegression" =>
        LinearRegression (MlLinear.fromLinearRegSpec {
          coef = getF64 (tbl, "coef"),
          intercept = getF64 (tbl, "intercept")
        })
    | "Ridge" =>
        Ridge (MlLinear.fromRidgeSpec {
          coef = getF64 (tbl, "coef"),
          intercept = getF64 (tbl, "intercept"),
          alpha = getScalarF64 (tbl, "alpha")
        })
    | "Lasso" =>
        Lasso (MlLinear.fromLassoSpec {
          coef = getF64 (tbl, "coef"),
          intercept = getF64 (tbl, "intercept"),
          dualGap = getScalarF64 (tbl, "dual_gap"),
          nIter = reqInt (params, "n_iter")
        })
    | "LogisticRegression" =>
        LogisticRegression (MlLinear.fromLogisticSpec {
          classes = getI64 (tbl, "classes"),
          coef = getF64 (tbl, "coef"),
          intercept = getF64 (tbl, "intercept")
        })
    | "RidgeClassifier" =>
        RidgeClassifier (MlLinear.fromRidgeClassifierSpec {
          classes = getI64 (tbl, "classes"),
          coef = getF64 (tbl, "coef"),
          intercept = getF64 (tbl, "intercept"),
          alpha = getScalarF64 (tbl, "alpha")
        })
    | "Huber" =>
        Huber (MlLinear.fromHuberSpec {
          coef = getF64 (tbl, "coef"),
          intercept = getScalarF64 (tbl, "intercept"),
          scale = getScalarF64 (tbl, "scale")
        })
    | "Quantile" =>
        Quantile (MlLinear.fromQuantileRegSpec {
          coef = getF64 (tbl, "coef"),
          intercept = getScalarF64 (tbl, "intercept")
        })
    | "SgdClassifier" =>
        SgdClassifier (MlLinear.fromSgdClassifierSpec {
          classes = getI64 (tbl, "classes"),
          coef = getF64 (tbl, "coef"),
          intercept = getF64 (tbl, "intercept")
        })
    | "SgdRegressor" =>
        SgdRegressor (MlLinear.fromSgdRegressorSpec {
          coef = getF64 (tbl, "coef"),
          intercept = getScalarF64 (tbl, "intercept")
        })
    | "Nb" =>
        Nb (MlLinear.fromNbSpec {
          kind = reqString (params, "kind"),
          classes = getI64 (tbl, "classes"),
          logPriors = getF64 (tbl, "log_priors"),
          featureStats = getF64 (tbl, "feature_stats"),
          extra = getOptF64 (tbl, "extra")
        })
    | "StandardScaler" =>
        StandardScaler (MlPreproc.fromStandardScalerSpec {
          mean = getF64 (tbl, "mean"),
          scale = getF64 (tbl, "scale")
        })
    | "MinMaxScaler" =>
        MinMaxScaler (MlPreproc.fromMinMaxScalerSpec {
          scale = getF64 (tbl, "scale"),
          minOffset = getF64 (tbl, "min_offset"),
          dataMin = getF64 (tbl, "data_min"),
          dataMax = getF64 (tbl, "data_max")
        })
    | "RobustScaler" =>
        RobustScaler (MlPreproc.fromRobustScalerSpec {
          center = getF64 (tbl, "center"),
          scale = getF64 (tbl, "scale")
        })
    | "MaxAbsScaler" =>
        MaxAbsScaler (MlPreproc.fromMaxAbsScalerSpec {
          scale = getF64 (tbl, "scale"),
          maxAbs = getF64 (tbl, "max_abs")
        })
    | "QuantileTransformer" =>
        QuantileTransformer (MlPreproc.fromQuantileSpec {
          quantiles = getF64 (tbl, "quantiles"),
          references = getF64 (tbl, "references"),
          outputDistribution = reqString (params, "output_distribution")
        })
    | "PowerTransformer" =>
        let
          val method =
            case reqString (params, "method") of
              "yeo-johnson" => MlPreproc.YeoJohnson
            | "box-cox" => MlPreproc.BoxCox
            | s => MlError.fail (MlError.InvalidFormat, "unknown PowerTransformer method '" ^ s ^ "'")
        in
          PowerTransformer (MlPreproc.fromPowerSpec {
            lambdas = getF64 (tbl, "lambdas"),
            mean = getF64 (tbl, "mean"),
            scale = getF64 (tbl, "scale"),
            method = method,
            standardize = reqBool (params, "standardize")
          })
        end
    | "LabelEncoder" =>
        let
          val cls = Vector.fromList (reqStringList (params, "classes"))
          val () = checkIntLimit ("n_classes", Vector.length cls, #maxClasses lim)
        in
          LabelEncoder (MlPreproc.fromLabelEncoderSpec cls)
        end
    | "OneHotEncoder" =>
        OneHotEncoder (MlPreproc.fromOneHotSpec {
          categories = unpackTensorVec (lim, "cat", tbl),
          handleUnknown = reqString (params, "handle_unknown")
        })
    | "OrdinalEncoder" =>
        OrdinalEncoder (MlPreproc.fromOrdinalSpec {
          categories = unpackTensorVec (lim, "cat", tbl),
          handleUnknown = reqString (params, "handle_unknown"),
          unknownValue = getOptScalarF64 (tbl, "unknown_value")
        })
    | "SimpleImputer" =>
        SimpleImputer (MlPreproc.fromSimpleImputerSpec {
          statistics = getF64 (tbl, "statistics")
        })
    | "DtClassifier" =>
        let
          val trees = unpackCartTrees (lim, tbl)
          val () =
            if Vector.length trees <> 1 then
              MlError.fail (MlError.InvalidFormat, "DtClassifier must contain exactly 1 tree")
            else ()
        in
          DtClassifier (MlTree.fromDtClassifierSpec {
            classes = getI64 (tbl, "classes"),
            nFeatures = reqInt (params, "n_features"),
            tree = Vector.sub (trees, 0)
          })
        end
    | "DtRegressor" =>
        let
          val trees = unpackCartTrees (lim, tbl)
          val () =
            if Vector.length trees <> 1 then
              MlError.fail (MlError.InvalidFormat, "DtRegressor must contain exactly 1 tree")
            else ()
        in
          DtRegressor (MlTree.fromDtRegressorSpec {
            nFeatures = reqInt (params, "n_features"),
            tree = Vector.sub (trees, 0)
          })
        end
    | "RfClassifier" =>
        RfClassifier (MlTree.fromRfClassifierSpec {
          classes = getI64 (tbl, "classes"),
          nFeatures = reqInt (params, "n_features"),
          trees = unpackCartTrees (lim, tbl),
          oobScore = getOptScalarF64 (tbl, "oob_score")
        })
    | "RfRegressor" =>
        RfRegressor (MlTree.fromRfRegressorSpec {
          nFeatures = reqInt (params, "n_features"),
          trees = unpackCartTrees (lim, tbl),
          oobScore = getOptScalarF64 (tbl, "oob_score")
        })
    | "EtClassifier" =>
        EtClassifier (MlTree.fromEtClassifierSpec {
          classes = getI64 (tbl, "classes"),
          nFeatures = reqInt (params, "n_features"),
          trees = unpackCartTrees (lim, tbl)
        })
    | "EtRegressor" =>
        EtRegressor (MlTree.fromEtRegressorSpec {
          nFeatures = reqInt (params, "n_features"),
          trees = unpackCartTrees (lim, tbl)
        })
    | "AdaBoostClassifier" =>
        AdaBoostClassifier (MlTree.fromAdaBoostClassifierSpec {
          classes = getI64 (tbl, "classes"),
          nFeatures = reqInt (params, "n_features"),
          trees = unpackCartTrees (lim, tbl),
          estimatorWeights = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, "estimator_weights")))
        })
    | "AdaBoostRegressor" =>
        AdaBoostRegressor (MlTree.fromAdaBoostRegressorSpec {
          nFeatures = reqInt (params, "n_features"),
          trees = unpackCartTrees (lim, tbl),
          estimatorWeights = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, "estimator_weights")))
        })
    | "HistGbdtClassifier" =>
        let
          val bsRv = Tensor.toRealVector (Tensor.contiguous (getF64 (tbl, "base_scores")))
          val bsVec = Vector.tabulate (RealVector.length bsRv, fn i => RealVector.sub (bsRv, i))
        in
          HistGbdtClassifier (MlGbdt.fromClassifierSpec {
            classes = getI64 (tbl, "classes"),
            baseScores = bsVec,
            trees = unpackGbdtTrees (lim, tbl),
            nFeatures = reqInt (params, "n_features"),
            learningRate = getScalarF64 (tbl, "learning_rate")
          })
        end
    | "HistGbdtRegressor" =>
        HistGbdtRegressor (MlGbdt.fromRegressorSpec {
          baseScore = getScalarF64 (tbl, "base_score"),
          trees = unpackGbdtTrees (lim, tbl),
          nFeatures = reqInt (params, "n_features"),
          learningRate = getScalarF64 (tbl, "learning_rate"),
          loss = jsonToGbdtLoss (reqField (params, "loss"), tbl)
        })
    | "Svc" =>
        Svc (MlSvm.fromSvcSpec {
          supportIdx = getI64 (tbl, "support_idx"),
          supportVectors = getF64 (tbl, "support_vectors"),
          dualCoef = getF64 (tbl, "dual_coef"),
          intercept = getF64 (tbl, "intercept"),
          classes = getI64 (tbl, "classes"),
          nSupport = getI64 (tbl, "n_support"),
          kernel = decodeSvmKernel (reqField (params, "kernel"), tbl),
          probA = getOptF64 (tbl, "prob_a"),
          probB = getOptF64 (tbl, "prob_b")
        })
    | "Svr" =>
        Svr (MlSvm.fromSvrSpec {
          supportIdx = getI64 (tbl, "support_idx"),
          supportVectors = getF64 (tbl, "support_vectors"),
          dualCoef = getF64 (tbl, "dual_coef"),
          intercept = getScalarF64 (tbl, "intercept"),
          kernel = decodeSvmKernel (reqField (params, "kernel"), tbl)
        })
    | "LinearSvc" =>
        LinearSvc (MlSvm.fromLinearSvcSpec {
          classes = getI64 (tbl, "classes"),
          coef = getF64 (tbl, "coef"),
          intercept = getF64 (tbl, "intercept")
        })
    | "LinearSvr" =>
        LinearSvr (MlSvm.fromLinearSvrSpec {
          coef = getF64 (tbl, "coef"),
          intercept = getScalarF64 (tbl, "intercept")
        })
    | "Gpr" =>
        Gpr (MlGp.fromGprSpec {
          xTrain = getF64 (tbl, "x_train"),
          alpha = getF64 (tbl, "alpha"),
          choleskyL = getF64 (tbl, "cholesky_l"),
          kernel = decodeGpKernel (lim, reqField (params, "kernel"), tbl),
          yMean = getScalarF64 (tbl, "y_mean"),
          yStd = getScalarF64 (tbl, "y_std")
        })
    | "KMeans" =>
        KMeans (MlCluster.fromKMeansSpec {
          centers = getF64 (tbl, "centers"),
          labels = getI64 (tbl, "labels"),
          inertia = getScalarF64 (tbl, "inertia"),
          nIter = reqInt (params, "n_iter")
        })
    | "Gmm" =>
        Gmm (MlCluster.fromGmmSpec {
          weights = getF64 (tbl, "weights"),
          means = getF64 (tbl, "means"),
          covariances = getF64 (tbl, "covariances"),
          covType = stringToCovType (reqString (params, "cov_type"))
        })
    | "IForest" =>
        IForest (MlAnomaly.fromIForestSpec {
          trees = unpackITrees (lim, tbl),
          maxSamples = reqInt (params, "n_samples"),
          nFeatures = reqInt (params, "n_features"),
          offset = getScalarF64 (tbl, "offset")
        })
    | "EllipticEnvelope" =>
        EllipticEnvelope (MlAnomaly.fromEllipticEnvelopeSpec {
          location = getF64 (tbl, "location"),
          covariance = getF64 (tbl, "covariance"),
          precision = getF64 (tbl, "precision"),
          offset = getScalarF64 (tbl, "offset"),
          support = getMask (tbl, "support")
        })
    | "Pca" =>
        let
          val nComp = reqInt (params, "n_components")
          val () = checkIntLimit ("n_components", nComp, #maxComponents lim)
        in
          Pca (MlDimReduce.fromPcaSpec {
            components = getF64 (tbl, "components"),
            explainedVariance = getF64 (tbl, "explained_variance"),
            explainedVarianceRatio = getF64 (tbl, "explained_variance_ratio"),
            singularValues = getF64 (tbl, "singular_values"),
            mean = getF64 (tbl, "mean"),
            whiten = reqBool (params, "whiten")
          })
        end
    | "TruncatedSvd" =>
        let
          val nComp = reqInt (params, "n_components")
          val () = checkIntLimit ("n_components", nComp, #maxComponents lim)
        in
          TruncatedSvd (MlDimReduce.fromTruncatedSvdSpec {
            components = getF64 (tbl, "components"),
            explainedVariance = getF64 (tbl, "explained_variance"),
            explainedVarianceRatio = getF64 (tbl, "explained_variance_ratio"),
            singularValues = getF64 (tbl, "singular_values")
          })
        end
    | "Nmf" =>
        let
          val nComp = reqInt (params, "n_components")
          val () = checkIntLimit ("n_components", nComp, #maxComponents lim)
        in
          Nmf (MlDimReduce.fromNmfSpec {
            components = getF64 (tbl, "components"),
            betaLoss = MlDimReduce.FrobeniusLoss,
            solver = MlDimReduce.NmfCd
          })
        end
    | "Isotonic" =>
        Isotonic (MlCalibrate.fromIsotonicSpec {
          xThresholds = getF64 (tbl, "x_thresholds"),
          yThresholds = getF64 (tbl, "y_thresholds"),
          increasing = reqBool (params, "increasing"),
          yMin = getOptScalarF64 (tbl, "y_min"),
          yMax = getOptScalarF64 (tbl, "y_max"),
          outOfBounds = reqString (params, "out_of_bounds")
        })
    | "Platt" =>
        Platt (MlCalibrate.fromPlattSpec {
          a = getScalarF64 (tbl, "a"),
          b = getScalarF64 (tbl, "b"),
          classes = getI64 (tbl, "classes")
        })
    | "Temperature" =>
        Temperature (MlCalibrate.fromTemperatureSpec {
          temperature = getScalarF64 (tbl, "temperature"),
          classes = getI64 (tbl, "classes")
        })
    | _ => MlError.fail (MlError.InvalidFormat, "unsupported .rml model_type '" ^ modelType ^ "'")

  (* ---- Container Header Parsing & Validation ---- *)

  fun jsonLimitsFor (lim : MlError.limits, maxInBytes : int) : JsonConfig.config =
    let
      val jlim : JsonConfig.limits = {
        maxDepth = SOME (#maxJsonDepth lim),
        maxStringBytes = NONE,
        maxNumberBytes = NONE,
        maxArrayItems = NONE,
        maxObjectMembers = NONE,
        maxInputBytes = SOME maxInBytes,
        maxPatchCopyNodes = NONE
      }
    in
      JsonConfig.withDuplicateKeys JsonConfig.RejectDuplicate
        (JsonConfig.withLimits jlim JsonConfig.default)
    end

  val bundleSpec : TensorBundle.format_spec = {
    magic = magicTag,
    version = formatVersion,
    formatName = ".rml"
  }

  fun mapTensorErr (ex : exn) : 'a =
    case ex of
      TensorError.TensorError {code = TensorError.LimitExceeded, message} =>
        MlError.fail (MlError.LimitExceeded, message)
    | TensorError.TensorError {message, ...} =>
        MlError.fail (MlError.InvalidFormat, message)
    | _ => raise ex

  fun parseRmlHeaderAndMeta (lim : MlError.limits, src : ByteSource.source)
      : {version : int, modelType : string, params : Json.value, metaLen : int, weightsLen : IntInf.int,
         stHdrOpt : TensorSafetensors.file_header option} =
    let
      val () = validateLimits lim
      val totalSize = ByteSource.size src
      val () =
        if IntInf.> (totalSize, #maxBytes lim) then
          MlError.fail (MlError.LimitExceeded,
            ".rml payload size " ^ IntInf.toString totalSize ^ " exceeds maxBytes")
        else ()
      val tLim = makeTensorLimits lim
      val hdr =
        TensorBundle.inspectSource bundleSpec tLim src
        handle ex as TensorError.TensorError _ => mapTensorErr ex
      val metaLenInf = #jsonBytes hdr
      val weightsLenInf = #safetensorsBytes hdr
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
      val () =
        if IntInf.> (metaLenInf, maxIntInf) then
          MlError.fail (MlError.LimitExceeded, ".rml metadata length exceeds int range")
        else ()
      val metaLen = IntInf.toInt metaLenInf
      val metaBytes =
        ByteSource.readExact (src, IntInf.fromInt headerFixedBytes, metaLen)
        handle IO.Io _ => MlError.fail (MlError.InvalidFormat, "truncated .rml JSON metadata")
      val jsonCfg = jsonLimitsFor (lim, Int.max (1, metaLen))
      val metaJson =
        Json.parseBytes jsonCfg metaBytes
        handle JsonPos.JsonError err =>
          if #category err = JsonPos.Limit then
            MlError.fail (MlError.LimitExceeded, ".rml JSON limit exceeded: " ^ #message err)
          else
            MlError.fail (MlError.InvalidFormat, "malformed .rml JSON metadata: " ^ #message err)
      val fmtStr = reqString (metaJson, "format")
      val jVer = reqInt (metaJson, "version")
      val modelType = reqString (metaJson, "model_type")
      val params = reqField (metaJson, "params")
      val () =
        if fmtStr <> "rml" orelse jVer <> formatVersion then
          MlError.fail (MlError.InvalidFormat, "invalid .rml JSON header metadata")
        else ()
      val () = checkParamsLimits (lim, params)
      val stHdrOpt =
        if weightsLenInf = IntInf.fromInt 0 then NONE
        else
          let
            val baseOff = IntInf.+ (IntInf.fromInt headerFixedBytes, metaLenInf)
            val subSrc = ByteSource.fromReader {
              size = weightsLenInf,
              readAt = fn (off, n) =>
                if IntInf.< (off, IntInf.fromInt 0) orelse n < 0 then raise Subscript
                else if IntInf.>= (off, weightsLenInf) then Word8Vector.fromList []
                else
                  let
                    val avail = IntInf.- (weightsLenInf, off)
                    val takeN = if IntInf.< (IntInf.fromInt n, avail) then n else IntInf.toInt avail
                  in
                    ByteSource.readAt (src, IntInf.+ (baseOff, off), takeN)
                  end,
              close = fn () => ()
            }
            val stHdr =
              TensorSafetensors.inspectSource tLim subSrc
              handle ex as TensorError.TensorError _ => mapTensorErr ex
            val () = checkEntryLimits (lim, modelType, params, #entries stHdr)
          in
            SOME stHdr
          end
    in
      {
        version = #version hdr,
        modelType = modelType,
        params = params,
        metaLen = metaLen,
        weightsLen = weightsLenInf,
        stHdrOpt = stHdrOpt
      }
    end

  fun toBundlePayload (m : model) : TensorBundle.payload =
    let
      val (modelType, paramFields, tensors) = serializeModel m
      val metaJson = Json.Object [
        ("format", Json.String "rml"),
        ("version", Json.int formatVersion),
        ("model_type", Json.String modelType),
        ("params", Json.Object paramFields)
      ]
    in
      {meta = metaJson, tensors = tensors}
    end

  (* ---- Public API ---- *)

  fun inspectSource (lim : MlError.limits) (src : ByteSource.source) : rml_header =
    let
      val parsed = parseRmlHeaderAndMeta (lim, src)
      val (metaList, tensors) =
        case #stHdrOpt parsed of
          NONE => ([], [])
        | SOME h => (#metadata h, #entries h)
    in
      {
        version = #version parsed,
        modelType = #modelType parsed,
        metadata = metaList,
        tensors = tensors
      }
    end

  fun inspectHeader (lim : MlError.limits) (bytes : Word8Vector.vector) : rml_header =
    let
      val src = ByteSource.fromBytes bytes
      val res = inspectSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  fun inspectFile (lim : MlError.limits) (path : string) : rml_header =
    let
      val src = ByteSource.fromFile path
      val res = inspectSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  fun encode (m : model) : Word8Vector.vector =
    TensorBundle.encode bundleSpec (toBundlePayload m)
    handle ex as TensorError.TensorError _ => mapTensorErr ex

  fun readSource (lim : MlError.limits) (src : ByteSource.source) : model =
    let
      val parsed = parseRmlHeaderAndMeta (lim, src)
      val wLenInf = #weightsLen parsed
      val tbl =
        if wLenInf = IntInf.fromInt 0 then StringMap.empty
        else
          let
            val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
            val () =
              if IntInf.> (wLenInf, maxIntInf) then
                MlError.fail (MlError.LimitExceeded, ".rml weights section exceeds int range")
              else ()
            val wLen = IntInf.toInt wLenInf
            val wOff = IntInf.+ (IntInf.fromInt headerFixedBytes, IntInf.fromInt (#metaLen parsed))
            val wBytes =
              ByteSource.readExact (src, wOff, wLen)
              handle IO.Io _ => MlError.fail (MlError.InvalidFormat, "truncated .rml tensor payload")
            val tLim = makeTensorLimits lim
            val decoded =
              TensorSafetensors.decode tLim wBytes
              handle ex as TensorError.TensorError _ => mapTensorErr ex
          in
            buildTensorTable (#tensors decoded)
          end
    in
      reconstructModel (lim, #modelType parsed, #params parsed, tbl)
    end

  fun decode (lim : MlError.limits) (bytes : Word8Vector.vector) : model =
    let
      val src = ByteSource.fromBytes bytes
      val res = readSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  fun readFile (lim : MlError.limits) (path : string) : model =
    let
      val src = ByteSource.fromFile path
      val res = readSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  fun writeFile (path : string, m : model) : unit =
    TensorBundle.writeAtomic bundleSpec (path, toBundlePayload m)
    handle ex as TensorError.TensorError _ => mapTensorErr ex
end
