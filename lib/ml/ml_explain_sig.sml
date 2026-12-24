(* Model explainability: permutation feature importance, 1-D and 2-D partial
   dependence with individual conditional expectation (ICE), exact
   polynomial-time TreeSHAP and TreeSHAP pairwise interactions, analytical
   LinearSHAP, and model-agnostic KernelSHAP.

   External equivalents: scikit-learn sklearn.inspection, Python `shap`
   (`TreeExplainer`, `LinearExplainer`, `KernelExplainer`), R `treeshap`/`iml`,
   XGBoost `pred_contribs`/`pred_interactions`.

   Area: Machine learning, NLP, and vision *)
signature ML_EXPLAIN =
sig
  (* Feature perturbation model for TreeSHAP attribution. *)
  datatype shap_perturbation =
      TreePathDependent        (* Exact conditional expectation along training node covers (Lundberg et al. 2020). *)
    | Interventional of Tensor.f64 (* Marginal expectation over an explicit `[nBackground, nFeatures]` reference dataset. *)

  (* Shapley additive explanation values satisfying `baseValues + sum_j values = f(x)`. *)
  type shap_explanation = {
    baseValues : Tensor.f64,
    values : Tensor.f64
  }

  (* ---- Permutation Importance & Partial Dependence ---- *)

  (* `permutationImportance spec` measures score drops when permuting each feature column over `nRepeats` draws.

     Raises: `MlError.MlError` on invalid inputs, non-positive `nRepeats`, or non-finite scores. *)
  val permutationImportance : {
    predictScore : Tensor.f64 -> real,
    x : Tensor.f64,
    nRepeats : int,
    seed : Word64.word
  } -> {importancesMean : Tensor.f64, importancesStd : Tensor.f64, importances : Tensor.f64}

  (* `partialDependence1d spec` computes 1-D partial dependence and ICE curves for `feature` over `gridResolution` grid points.

     Raises: `MlError.MlError` on invalid `feature`, `gridResolution < 2`, invalid `percentiles`, or prediction mismatch. *)
  val partialDependence1d : {
    predictFn : Tensor.f64 -> Tensor.f64,
    x : Tensor.f64,
    feature : int,
    gridResolution : int,
    percentiles : real * real
  } -> {grid : Tensor.f64, average : Tensor.f64, individual : Tensor.f64}

  (* `partialDependence2d spec` computes 2-D partial dependence over the Cartesian grid of `features`.

     Raises: `MlError.MlError` on invalid `features`, grid resolution `< 2`, invalid `percentiles`, or prediction mismatch. *)
  val partialDependence2d : {
    predictFn : Tensor.f64 -> Tensor.f64,
    x : Tensor.f64,
    features : int * int,
    gridResolution : int * int,
    percentiles : real * real
  } -> {gridX : Tensor.f64, gridY : Tensor.f64, average : Tensor.f64}

  (* ---- Exact Polynomial-Time TreeSHAP ---- *)

  (* `treeShapGbdtRegressor perturb model x` computes exact TreeSHAP values in raw additive margin space for `model`.

     Raises: `MlError.MlError` on shape mismatch, invalid background matrix, or non-finite `+Inf`/`-Inf` inputs. *)
  val treeShapGbdtRegressor : shap_perturbation -> MlGbdt.regressor_model -> Tensor.f64 -> shap_explanation

  (* `treeShapGbdtClassifier perturb model x` computes exact TreeSHAP values matching `MlGbdt.predictRawClassifier`.

     Raises: `MlError.MlError` on shape mismatch, invalid background matrix, or non-finite `+Inf`/`-Inf` inputs. *)
  val treeShapGbdtClassifier : shap_perturbation -> MlGbdt.classifier_model -> Tensor.f64 -> shap_explanation

  (* `treeShapForestRegressor perturb model x` computes exact TreeSHAP values for a Random Forest regressor.

     Raises: `MlError.MlError` on shape mismatch, invalid background matrix, or non-finite inputs. *)
  val treeShapForestRegressor : shap_perturbation -> MlTree.rf_regressor -> Tensor.f64 -> shap_explanation

  (* `treeShapForestClassifier perturb model x` computes exact per-class TreeSHAP values matching `MlTree.predictProbaRf`.

     Raises: `MlError.MlError` on shape mismatch, invalid background matrix, or non-finite inputs. *)
  val treeShapForestClassifier : shap_perturbation -> MlTree.rf_classifier -> Tensor.f64 -> shap_explanation

  (* `treeShapTreeRegressor perturb model x` computes exact TreeSHAP values for a CART decision tree regressor.

     Raises: `MlError.MlError` on shape mismatch, invalid background matrix, or non-finite inputs. *)
  val treeShapTreeRegressor : shap_perturbation -> MlTree.dt_regressor -> Tensor.f64 -> shap_explanation

  (* `treeShapInteractionsGbdt model x` computes exact `[nSamples, nFeatures, nFeatures]` pairwise SHAP interaction tensors.

     Raises: `MlError.MlError` on shape mismatch or non-finite `+Inf`/`-Inf` inputs. *)
  val treeShapInteractionsGbdt : MlGbdt.regressor_model -> Tensor.f64 -> {baseValue : real, interactions : Tensor.f64}

  (* ---- Analytical LinearSHAP & Model-Agnostic KernelSHAP ---- *)

  (* `linearShap spec x` computes exact Shapley values for a linear model under independent or correlated Gaussian background.

     Raises: `MlError.MlError` on shape mismatch, non-finite inputs, or singular/invalid inputs. *)
  val linearShap : {coef : Tensor.f64, intercept : real, background : Tensor.f64, correlated : bool}
                   -> Tensor.f64
                   -> shap_explanation

  (* `kernelShap spec x` estimates Shapley values via weighted linear regression over coalition masks with exact efficiency.

     Raises: `MlError.MlError` on invalid `nSamples`, shape mismatch, or non-finite inputs. *)
  val kernelShap : {predictFn : Tensor.f64 -> Tensor.f64, background : Tensor.f64, nSamples : int, seed : Word64.word}
                   -> Tensor.f64
                   -> shap_explanation
end
