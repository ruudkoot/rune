# structure MlGbdt

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlGbdt**

|  |  |
| --- | --- |
| Signature | [`ML_GBDT`](../sig/ML_GBDT.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/ml/ml\_gbdt.sml](../../../../lib/ml/ml_gbdt.sml) |

## Synopsis

```sml
structure MlGbdt :> ML_GBDT
```

Histogram and exact gradient-boosted decision trees (`HistGbdtClassifier`,
`HistGbdtRegressor`, `HistGbdtRanker`) with 2nd-order Newton leaf weights,
depth-wise and leaf-wise growth, native `NaN` and categorical splits,
monotonic and interaction constraints, and LambdaMART ranking.

## Members

What each means is on [`ML_GBDT`](../sig/ML_GBDT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`classifier_model`](../sig/ML_GBDT.md#type-classifier_model) | *a type of its own* |
| type | [`config`](../sig/ML_GBDT.md#type-config) | `{categoricalFeatures : int list, colsampleByLevel : real, colsampleByTree : real, earlyStoppingRounds : int option, growth : growth_policy, interactionConstraints : int list list option, learningRate : real, maxDepth : int, minChildWeight : real, minSamplesLeaf : int, minSplitGain : real, monotonicConstraints : int vector option, nEstimators : int, regAlpha : real, regLambda : real, seed : Word64.word, splitMethod : split_method, subsample : real, valFraction : real}` |
| type | [`gbdt_tree`](../sig/ML_GBDT.md#type-gbdt_tree) | `{nodes : tree_node vector}` |
| datatype | [`growth_policy`](../sig/ML_GBDT.md#type-growth_policy) | `DepthWise` &#124; `LeafWise` |
| datatype | [`loss_fn`](../sig/ML_GBDT.md#type-loss_fn) | `SquaredError` &#124; `AbsoluteError` &#124; `Huber` &#124; `Quantile` &#124; `Poisson` &#124; `LogLoss` &#124; `MultiSoftmax` &#124; `LambdaRank` |
| type | [`ranker_model`](../sig/ML_GBDT.md#type-ranker_model) | *a type of its own* |
| type | [`regressor_model`](../sig/ML_GBDT.md#type-regressor_model) | *a type of its own* |
| datatype | [`split_method`](../sig/ML_GBDT.md#type-split_method) | `Hist` &#124; `Exact` |
| type | [`tree_node`](../sig/ML_GBDT.md#type-tree_node) | `{catLeft : int list option, cover : real, defaultLeft : bool, feature : int, gain : real, leftChild : int, rightChild : int, threshold : real, value : real}` |
| val | [`asClassifier`](../sig/ML_GBDT.md#val-asclassifier) | `config -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asRegressor`](../sig/ML_GBDT.md#val-asregressor) | `{config : config, loss : loss_fn} -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`classifierImportances`](../sig/ML_GBDT.md#val-classifierimportances) | `{kind : string} -> classifier_model -> real Tensor.t` |
| val | [`classifierTrees`](../sig/ML_GBDT.md#val-classifiertrees) | `classifier_model -> {baseScores : real vector, classes : Int64.int Tensor.t, learningRate : real, nFeatures : int, trees : gbdt_tree vector}` |
| val | [`defaultConfig`](../sig/ML_GBDT.md#val-defaultconfig) | `config` |
| val | [`fitClassifier`](../sig/ML_GBDT.md#val-fitclassifier) | `config -> real Tensor.t * Int64.int Tensor.t -> classifier_model` |
| val | [`fitClassifierWeighted`](../sig/ML_GBDT.md#val-fitclassifierweighted) | `config -> {evalSet : (real Tensor.t * Int64.int Tensor.t) option, sampleWeight : real Tensor.t option, x : real Tensor.t, y : Int64.int Tensor.t} -> classifier_model` |
| val | [`fitRanker`](../sig/ML_GBDT.md#val-fitranker) | `config -> {groups : int vector, x : real Tensor.t, y : real Tensor.t} -> ranker_model` |
| val | [`fitRegressor`](../sig/ML_GBDT.md#val-fitregressor) | `{config : config, loss : loss_fn} -> real Tensor.t * real Tensor.t -> regressor_model` |
| val | [`fitRegressorWeighted`](../sig/ML_GBDT.md#val-fitregressorweighted) | `{config : config, loss : loss_fn} -> {evalSet : (real Tensor.t * real Tensor.t) option, sampleWeight : real Tensor.t option, x : real Tensor.t, y : real Tensor.t} -> regressor_model` |
| val | [`fromClassifierSpec`](../sig/ML_GBDT.md#val-fromclassifierspec) | `{baseScores : real vector, classes : Int64.int Tensor.t, learningRate : real, nFeatures : int, trees : gbdt_tree vector} -> classifier_model` |
| val | [`fromRegressorSpec`](../sig/ML_GBDT.md#val-fromregressorspec) | `{baseScore : real, learningRate : real, loss : loss_fn, nFeatures : int, trees : gbdt_tree vector} -> regressor_model` |
| val | [`predictClassifier`](../sig/ML_GBDT.md#val-predictclassifier) | `classifier_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictProba`](../sig/ML_GBDT.md#val-predictproba) | `classifier_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictRanker`](../sig/ML_GBDT.md#val-predictranker) | `ranker_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictRawClassifier`](../sig/ML_GBDT.md#val-predictrawclassifier) | `classifier_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictRegressor`](../sig/ML_GBDT.md#val-predictregressor) | `regressor_model -> real Tensor.t -> real Tensor.t` |
| val | [`regressorImportances`](../sig/ML_GBDT.md#val-regressorimportances) | `{kind : string} -> regressor_model -> real Tensor.t` |
| val | [`regressorTrees`](../sig/ML_GBDT.md#val-regressortrees) | `regressor_model -> {baseScore : real, learningRate : real, loss : loss_fn, nFeatures : int, trees : gbdt_tree vector}` |
| val | [`stagedPredictProba`](../sig/ML_GBDT.md#val-stagedpredictproba) | `classifier_model -> real Tensor.t -> real Tensor.t list` |
| val | [`stagedPredictRegressor`](../sig/ML_GBDT.md#val-stagedpredictregressor) | `regressor_model -> real Tensor.t -> real Tensor.t list` |

---

<sub>Generated by runedoc from lib/ml/ml\_gbdt.sml; do not edit.</sub>
