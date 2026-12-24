# structure MlTree

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlTree**

|  |  |
| --- | --- |
| Signature | [`ML_TREE`](../sig/ML_TREE.md) |
| Status | required |
| Members | 72 |
| Tests | not listed |
| Source | [lib/ml/ml\_tree.sml](../../../../lib/ml/ml_tree.sml) |

## Synopsis

```sml
structure MlTree :> ML_TREE
```

Classification and regression decision trees (CART) with cost-complexity
pruning, Random Forests, Extra-Trees, and AdaBoost ensembles.

## Members

What each means is on [`ML_TREE`](../sig/ML_TREE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`adaboost_classifier`](../sig/ML_TREE.md#type-adaboost_classifier) | *a type of its own* |
| type | [`adaboost_config`](../sig/ML_TREE.md#type-adaboost_config) | `{learningRate : real, maxDepth : int, nEstimators : int, seed : Word64.word}` |
| type | [`adaboost_regressor`](../sig/ML_TREE.md#type-adaboost_regressor) | *a type of its own* |
| type | [`cart_tree`](../sig/ML_TREE.md#type-cart_tree) | `{feature : int vector, impurity : RealVector.vector, leftChild : int vector, nNodeSamples : int vector, rightChild : int vector, threshold : RealVector.vector, value : real Tensor.t, weightedSamples : RealVector.vector}` |
| datatype | [`class_criterion`](../sig/ML_TREE.md#type-class_criterion) | `Gini` &#124; `Entropy` &#124; `LogLossCrit` |
| type | [`dt_classifier`](../sig/ML_TREE.md#type-dt_classifier) | *a type of its own* |
| type | [`dt_regressor`](../sig/ML_TREE.md#type-dt_regressor) | *a type of its own* |
| type | [`et_classifier`](../sig/ML_TREE.md#type-et_classifier) | *a type of its own* |
| type | [`et_regressor`](../sig/ML_TREE.md#type-et_regressor) | *a type of its own* |
| type | [`forest_config`](../sig/ML_TREE.md#type-forest_config) | `{bootstrap : bool, maxSamples : real option, nEstimators : int, oobScore : bool, tree : tree_config}` |
| datatype | [`max_features`](../sig/ML_TREE.md#type-max_features) | `AllFeatures` &#124; `SqrtFeatures` &#124; `Log2Features` &#124; `FractionFeatures` &#124; `CountFeatures` |
| datatype | [`reg_criterion`](../sig/ML_TREE.md#type-reg_criterion) | `SquaredError` &#124; `FriedmanMse` &#124; `AbsoluteError` &#124; `PoissonCrit` |
| type | [`rf_classifier`](../sig/ML_TREE.md#type-rf_classifier) | *a type of its own* |
| type | [`rf_regressor`](../sig/ML_TREE.md#type-rf_regressor) | *a type of its own* |
| type | [`tree_config`](../sig/ML_TREE.md#type-tree_config) | `{ccpAlpha : real, maxDepth : int option, maxFeatures : max_features, minImpurityDecrease : real, minSamplesLeaf : int, minSamplesSplit : int, minWeightFractionLeaf : real, seed : Word64.word}` |
| val | [`adaBoostClassifierInfo`](../sig/ML_TREE.md#val-adaboostclassifierinfo) | `adaboost_classifier -> {classes : Int64.int Tensor.t, estimatorWeights : RealVector.vector, nFeatures : int, trees : cart_tree vector}` |
| val | [`adaBoostRegressorInfo`](../sig/ML_TREE.md#val-adaboostregressorinfo) | `adaboost_regressor -> {estimatorWeights : RealVector.vector, nFeatures : int, trees : cart_tree vector}` |
| val | [`asAdaBoostClassifier`](../sig/ML_TREE.md#val-asadaboostclassifier) | `adaboost_config -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asAdaBoostRegressor`](../sig/ML_TREE.md#val-asadaboostregressor) | `{learningRate : real, loss : string, maxDepth : int, nEstimators : int, seed : Word64.word} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asDtClassifier`](../sig/ML_TREE.md#val-asdtclassifier) | `{config : tree_config, criterion : class_criterion} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asDtRegressor`](../sig/ML_TREE.md#val-asdtregressor) | `{config : tree_config, criterion : reg_criterion} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asEtClassifier`](../sig/ML_TREE.md#val-asetclassifier) | `{config : forest_config, criterion : class_criterion} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asEtRegressor`](../sig/ML_TREE.md#val-asetregressor) | `{config : forest_config, criterion : reg_criterion} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asRfClassifier`](../sig/ML_TREE.md#val-asrfclassifier) | `{config : forest_config, criterion : class_criterion} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asRfRegressor`](../sig/ML_TREE.md#val-asrfregressor) | `{config : forest_config, criterion : reg_criterion} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`ccpPruningPathClassifier`](../sig/ML_TREE.md#val-ccppruningpathclassifier) | `{config : tree_config, criterion : class_criterion} -> real Tensor.t * Int64.int Tensor.t -> {ccpAlphas : real Tensor.t, impurities : real Tensor.t}` |
| val | [`ccpPruningPathRegressor`](../sig/ML_TREE.md#val-ccppruningpathregressor) | `{config : tree_config, criterion : reg_criterion} -> real Tensor.t * real Tensor.t -> {ccpAlphas : real Tensor.t, impurities : real Tensor.t}` |
| val | [`defaultAdaBoostConfig`](../sig/ML_TREE.md#val-defaultadaboostconfig) | `adaboost_config` |
| val | [`defaultForestConfig`](../sig/ML_TREE.md#val-defaultforestconfig) | `forest_config` |
| val | [`defaultTreeConfig`](../sig/ML_TREE.md#val-defaulttreeconfig) | `tree_config` |
| val | [`dtClassifierImportances`](../sig/ML_TREE.md#val-dtclassifierimportances) | `dt_classifier -> real Tensor.t` |
| val | [`dtClassifierTree`](../sig/ML_TREE.md#val-dtclassifiertree) | `dt_classifier -> {classes : Int64.int Tensor.t, nFeatures : int, tree : cart_tree}` |
| val | [`dtRegressorImportances`](../sig/ML_TREE.md#val-dtregressorimportances) | `dt_regressor -> real Tensor.t` |
| val | [`dtRegressorTree`](../sig/ML_TREE.md#val-dtregressortree) | `dt_regressor -> {nFeatures : int, tree : cart_tree}` |
| val | [`etClassifierImportances`](../sig/ML_TREE.md#val-etclassifierimportances) | `et_classifier -> real Tensor.t` |
| val | [`etClassifierTrees`](../sig/ML_TREE.md#val-etclassifiertrees) | `et_classifier -> {classes : Int64.int Tensor.t, nFeatures : int, trees : cart_tree vector}` |
| val | [`etRegressorImportances`](../sig/ML_TREE.md#val-etregressorimportances) | `et_regressor -> real Tensor.t` |
| val | [`etRegressorTrees`](../sig/ML_TREE.md#val-etregressortrees) | `et_regressor -> {nFeatures : int, trees : cart_tree vector}` |
| val | [`fitAdaBoostClassifier`](../sig/ML_TREE.md#val-fitadaboostclassifier) | `adaboost_config -> real Tensor.t * Int64.int Tensor.t -> adaboost_classifier` |
| val | [`fitAdaBoostRegressor`](../sig/ML_TREE.md#val-fitadaboostregressor) | `{learningRate : real, loss : string, maxDepth : int, nEstimators : int, seed : Word64.word} -> real Tensor.t * real Tensor.t -> adaboost_regressor` |
| val | [`fitDtClassifier`](../sig/ML_TREE.md#val-fitdtclassifier) | `{config : tree_config, criterion : class_criterion} -> {sampleWeight : real Tensor.t option, x : real Tensor.t, y : Int64.int Tensor.t} -> dt_classifier` |
| val | [`fitDtRegressor`](../sig/ML_TREE.md#val-fitdtregressor) | `{config : tree_config, criterion : reg_criterion} -> {sampleWeight : real Tensor.t option, x : real Tensor.t, y : real Tensor.t} -> dt_regressor` |
| val | [`fitEtClassifier`](../sig/ML_TREE.md#val-fitetclassifier) | `{config : forest_config, criterion : class_criterion} -> real Tensor.t * Int64.int Tensor.t -> et_classifier` |
| val | [`fitEtRegressor`](../sig/ML_TREE.md#val-fitetregressor) | `{config : forest_config, criterion : reg_criterion} -> real Tensor.t * real Tensor.t -> et_regressor` |
| val | [`fitRfClassifier`](../sig/ML_TREE.md#val-fitrfclassifier) | `{config : forest_config, criterion : class_criterion} -> real Tensor.t * Int64.int Tensor.t -> rf_classifier` |
| val | [`fitRfRegressor`](../sig/ML_TREE.md#val-fitrfregressor) | `{config : forest_config, criterion : reg_criterion} -> real Tensor.t * real Tensor.t -> rf_regressor` |
| val | [`fromAdaBoostClassifierSpec`](../sig/ML_TREE.md#val-fromadaboostclassifierspec) | `{classes : Int64.int Tensor.t, estimatorWeights : RealVector.vector, nFeatures : int, trees : cart_tree vector} -> adaboost_classifier` |
| val | [`fromAdaBoostRegressorSpec`](../sig/ML_TREE.md#val-fromadaboostregressorspec) | `{estimatorWeights : RealVector.vector, nFeatures : int, trees : cart_tree vector} -> adaboost_regressor` |
| val | [`fromDtClassifierSpec`](../sig/ML_TREE.md#val-fromdtclassifierspec) | `{classes : Int64.int Tensor.t, nFeatures : int, tree : cart_tree} -> dt_classifier` |
| val | [`fromDtRegressorSpec`](../sig/ML_TREE.md#val-fromdtregressorspec) | `{nFeatures : int, tree : cart_tree} -> dt_regressor` |
| val | [`fromEtClassifierSpec`](../sig/ML_TREE.md#val-frometclassifierspec) | `{classes : Int64.int Tensor.t, nFeatures : int, trees : cart_tree vector} -> et_classifier` |
| val | [`fromEtRegressorSpec`](../sig/ML_TREE.md#val-frometregressorspec) | `{nFeatures : int, trees : cart_tree vector} -> et_regressor` |
| val | [`fromRfClassifierSpec`](../sig/ML_TREE.md#val-fromrfclassifierspec) | `{classes : Int64.int Tensor.t, nFeatures : int, oobScore : real option, trees : cart_tree vector} -> rf_classifier` |
| val | [`fromRfRegressorSpec`](../sig/ML_TREE.md#val-fromrfregressorspec) | `{nFeatures : int, oobScore : real option, trees : cart_tree vector} -> rf_regressor` |
| val | [`predictAdaBoostClassifier`](../sig/ML_TREE.md#val-predictadaboostclassifier) | `adaboost_classifier -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictAdaBoostRegressor`](../sig/ML_TREE.md#val-predictadaboostregressor) | `adaboost_regressor -> real Tensor.t -> real Tensor.t` |
| val | [`predictDtClassifier`](../sig/ML_TREE.md#val-predictdtclassifier) | `dt_classifier -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictDtRegressor`](../sig/ML_TREE.md#val-predictdtregressor) | `dt_regressor -> real Tensor.t -> real Tensor.t` |
| val | [`predictEtClassifier`](../sig/ML_TREE.md#val-predictetclassifier) | `et_classifier -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictEtRegressor`](../sig/ML_TREE.md#val-predictetregressor) | `et_regressor -> real Tensor.t -> real Tensor.t` |
| val | [`predictProbaAdaBoost`](../sig/ML_TREE.md#val-predictprobaadaboost) | `adaboost_classifier -> real Tensor.t -> real Tensor.t` |
| val | [`predictProbaDt`](../sig/ML_TREE.md#val-predictprobadt) | `dt_classifier -> real Tensor.t -> real Tensor.t` |
| val | [`predictProbaEt`](../sig/ML_TREE.md#val-predictprobaet) | `et_classifier -> real Tensor.t -> real Tensor.t` |
| val | [`predictProbaRf`](../sig/ML_TREE.md#val-predictprobarf) | `rf_classifier -> real Tensor.t -> real Tensor.t` |
| val | [`predictRfClassifier`](../sig/ML_TREE.md#val-predictrfclassifier) | `rf_classifier -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictRfRegressor`](../sig/ML_TREE.md#val-predictrfregressor) | `rf_regressor -> real Tensor.t -> real Tensor.t` |
| val | [`rfClassifierImportances`](../sig/ML_TREE.md#val-rfclassifierimportances) | `rf_classifier -> real Tensor.t` |
| val | [`rfClassifierOobScore`](../sig/ML_TREE.md#val-rfclassifieroobscore) | `rf_classifier -> real option` |
| val | [`rfClassifierTrees`](../sig/ML_TREE.md#val-rfclassifiertrees) | `rf_classifier -> {classes : Int64.int Tensor.t, nFeatures : int, trees : cart_tree vector}` |
| val | [`rfRegressorImportances`](../sig/ML_TREE.md#val-rfregressorimportances) | `rf_regressor -> real Tensor.t` |
| val | [`rfRegressorOobScore`](../sig/ML_TREE.md#val-rfregressoroobscore) | `rf_regressor -> real option` |
| val | [`rfRegressorTrees`](../sig/ML_TREE.md#val-rfregressortrees) | `rf_regressor -> {nFeatures : int, trees : cart_tree vector}` |

---

<sub>Generated by runedoc from lib/ml/ml\_tree.sml; do not edit.</sub>
