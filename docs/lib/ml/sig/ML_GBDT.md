# signature ML_GBDT

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_GBDT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_gbdt\_sig.sml](../../../../lib/ml/ml_gbdt_sig.sml) |

## Synopsis

```sml
signature ML_GBDT
structure MlGbdt :> ML_GBDT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlGbdt`](../str/MlGbdt.md) | Histogram and exact gradient-boosted decision trees (`HistGbdtClassifier`, `HistGbdtRegressor`, `HistGbdtRanker`) with 2nd-order Newton leaf weights, depth-wise and leaf-wise growth, native `NaN` and categorical splits, monotonic and interaction constraints, and LambdaMART ranking. | [lib/ml/ml\_gbdt.sml](../../../../lib/ml/ml_gbdt.sml) |

Histogram and exact gradient-boosted decision trees (`HistGbdtClassifier`,
`HistGbdtRegressor`, `HistGbdtRanker`) with 2nd-order Newton leaf weights,
depth-wise and leaf-wise growth, native `NaN` and categorical splits,
monotonic and interaction constraints, and LambdaMART ranking.

External equivalents: `XGBoost`, `LightGBM`, scikit-learn
`HistGradientBoostingClassifier` / `HistGradientBoostingRegressor`.

## Contents

[Classifier](#classifier) &middot;
[Regressor](#regressor) &middot;
[Ranker (LambdaMART)](#ranker-lambdamart) &middot;
[MlPipe Adapters](#mlpipe-adapters)

## Interface

<pre>
signature ML_GBDT =
sig
  datatype <a href="#type-split_method">split_method</a> =
      <a href="#con-hist">Hist</a> of {<a href="#fld-hist.maxbins">maxBins</a> : int}
    | <a href="#con-exact">Exact</a>
  datatype <a href="#type-growth_policy">growth_policy</a> =
      <a href="#con-depthwise">DepthWise</a>
    | <a href="#con-leafwise">LeafWise</a> of {<a href="#fld-leafwise.maxleaves">maxLeaves</a> : int}
  datatype <a href="#type-loss_fn">loss_fn</a> =
      <a href="#con-squarederror">SquaredError</a>
    | <a href="#con-absoluteerror">AbsoluteError</a>
    | <a href="#con-huber">Huber</a> of real
    | <a href="#con-quantile">Quantile</a> of real
    | <a href="#con-poisson">Poisson</a>
    | <a href="#con-logloss">LogLoss</a>
    | <a href="#con-multisoftmax">MultiSoftmax</a>
    | <a href="#con-lambdarank">LambdaRank</a>
  type <a href="#type-tree_node">tree_node</a> = {
    <a href="#fld-tree_node.feature">feature</a> : int,
    <a href="#fld-tree_node.threshold">threshold</a> : real,
    <a href="#fld-tree_node.catleft">catLeft</a> : int list option,
    <a href="#fld-tree_node.defaultleft">defaultLeft</a> : bool,
    <a href="#fld-tree_node.leftchild">leftChild</a> : int,
    <a href="#fld-tree_node.rightchild">rightChild</a> : int,
    <a href="#fld-tree_node.gain">gain</a> : real,
    <a href="#fld-tree_node.cover">cover</a> : real,
    <a href="#fld-tree_node.value">value</a> : real
  }
  type <a href="#type-gbdt_tree">gbdt_tree</a> = {<a href="#fld-gbdt_tree.nodes">nodes</a> : tree_node vector}
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.nestimators">nEstimators</a> : int,
    <a href="#fld-config.learningrate">learningRate</a> : real,
    <a href="#fld-config.maxdepth">maxDepth</a> : int,
    <a href="#fld-config.growth">growth</a> : growth_policy,
    <a href="#fld-config.splitmethod">splitMethod</a> : split_method,
    <a href="#fld-config.minchildweight">minChildWeight</a> : real,
    <a href="#fld-config.minsamplesleaf">minSamplesLeaf</a> : int,
    <a href="#fld-config.reglambda">regLambda</a> : real,
    <a href="#fld-config.regalpha">regAlpha</a> : real,
    <a href="#fld-config.minsplitgain">minSplitGain</a> : real,
    <a href="#fld-config.subsample">subsample</a> : real,
    <a href="#fld-config.colsamplebytree">colsampleByTree</a> : real,
    <a href="#fld-config.colsamplebylevel">colsampleByLevel</a> : real,
    <a href="#fld-config.categoricalfeatures">categoricalFeatures</a> : int list,
    <a href="#fld-config.monotonicconstraints">monotonicConstraints</a> : int vector option,
    <a href="#fld-config.interactionconstraints">interactionConstraints</a> : int list list option,
    <a href="#fld-config.earlystoppingrounds">earlyStoppingRounds</a> : int option,
    <a href="#fld-config.valfraction">valFraction</a> : real,
    <a href="#fld-config.seed">seed</a> : Word64.word
  }
  type <a href="#type-classifier_model">classifier_model</a>
  type <a href="#type-regressor_model">regressor_model</a>
  type <a href="#type-ranker_model">ranker_model</a>
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-fitclassifier">fitClassifier</a> : config -&gt; Tensor.f64 * Tensor.i64 -&gt; classifier_model
  val <a href="#val-fitclassifierweighted">fitClassifierWeighted</a> : config
                              -&gt; {<a href="#fld-fitclassifierweighted.x">x</a> : Tensor.f64, <a href="#fld-fitclassifierweighted.y">y</a> : Tensor.i64, <a href="#fld-fitclassifierweighted.sampleweight">sampleWeight</a> : Tensor.f64 option, <a href="#fld-fitclassifierweighted.evalset">evalSet</a> : (Tensor.f64 * Tensor.i64) option}
                              -&gt; classifier_model
  val <a href="#val-predictclassifier">predictClassifier</a> : classifier_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictproba">predictProba</a> : classifier_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-predictrawclassifier">predictRawClassifier</a> : classifier_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-stagedpredictproba">stagedPredictProba</a> : classifier_model -&gt; Tensor.f64 -&gt; Tensor.f64 list
  val <a href="#val-classifiertrees">classifierTrees</a> : classifier_model
                        -&gt; {<a href="#fld-classifiertrees.classes">classes</a> : Tensor.i64, <a href="#fld-classifiertrees.basescores">baseScores</a> : real vector, <a href="#fld-classifiertrees.trees">trees</a> : gbdt_tree vector, <a href="#fld-classifiertrees.nfeatures">nFeatures</a> : int, <a href="#fld-classifiertrees.learningrate">learningRate</a> : real}
  val <a href="#val-classifierimportances">classifierImportances</a> : {<a href="#fld-classifierimportances.kind">kind</a> : string} -&gt; classifier_model -&gt; Tensor.f64
  val <a href="#val-fromclassifierspec">fromClassifierSpec</a> : {<a href="#fld-fromclassifierspec.classes">classes</a> : Tensor.i64, <a href="#fld-fromclassifierspec.basescores">baseScores</a> : real vector, <a href="#fld-fromclassifierspec.trees">trees</a> : gbdt_tree vector, <a href="#fld-fromclassifierspec.nfeatures">nFeatures</a> : int, <a href="#fld-fromclassifierspec.learningrate">learningRate</a> : real}
                           -&gt; classifier_model
  val <a href="#val-fitregressor">fitRegressor</a> : {<a href="#fld-fitregressor.config">config</a> : config, <a href="#fld-fitregressor.loss">loss</a> : loss_fn} -&gt; Tensor.f64 * Tensor.f64 -&gt; regressor_model
  val <a href="#val-fitregressorweighted">fitRegressorWeighted</a> : {<a href="#fld-fitregressorweighted.config">config</a> : config, <a href="#fld-fitregressorweighted.loss">loss</a> : loss_fn}
                             -&gt; {x : Tensor.f64, y : Tensor.f64, sampleWeight : Tensor.f64 option, evalSet : (Tensor.f64 * Tensor.f64) option}
                             -&gt; regressor_model
  val <a href="#val-predictregressor">predictRegressor</a> : regressor_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-stagedpredictregressor">stagedPredictRegressor</a> : regressor_model -&gt; Tensor.f64 -&gt; Tensor.f64 list
  val <a href="#val-regressortrees">regressorTrees</a> : regressor_model
                       -&gt; {<a href="#fld-regressortrees.basescore">baseScore</a> : real, <a href="#fld-regressortrees.trees">trees</a> : gbdt_tree vector, <a href="#fld-regressortrees.nfeatures">nFeatures</a> : int, <a href="#fld-regressortrees.learningrate">learningRate</a> : real, <a href="#fld-regressortrees.loss">loss</a> : loss_fn}
  val <a href="#val-regressorimportances">regressorImportances</a> : {<a href="#fld-regressorimportances.kind">kind</a> : string} -&gt; regressor_model -&gt; Tensor.f64
  val <a href="#val-fromregressorspec">fromRegressorSpec</a> : {<a href="#fld-fromregressorspec.basescore">baseScore</a> : real, <a href="#fld-fromregressorspec.trees">trees</a> : gbdt_tree vector, <a href="#fld-fromregressorspec.nfeatures">nFeatures</a> : int, <a href="#fld-fromregressorspec.learningrate">learningRate</a> : real, <a href="#fld-fromregressorspec.loss">loss</a> : loss_fn}
                          -&gt; regressor_model
  val <a href="#val-fitranker">fitRanker</a> : config -&gt; {<a href="#fld-fitranker.x">x</a> : Tensor.f64, <a href="#fld-fitranker.y">y</a> : Tensor.f64, <a href="#fld-fitranker.groups">groups</a> : int vector} -&gt; ranker_model
  val <a href="#val-predictranker">predictRanker</a> : ranker_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-asclassifier">asClassifier</a> : config -&gt; MlPipe.classifier_spec
  val <a href="#val-asregressor">asRegressor</a> : {<a href="#fld-asregressor.config">config</a> : config, <a href="#fld-asregressor.loss">loss</a> : loss_fn} -&gt; MlPipe.regressor_spec
end
</pre>

### <a name="type-split_method"></a>`split_method`

```sml
datatype split_method =
    Hist of {maxBins : int}
  | Exact
```

Split-finding strategy for continuous numerical features.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hist"></a>`Hist` | `{maxBins : int}` | Quantile-sketch histogram binning up to `maxBins <= 256` (bin 255 reserved for `NaN`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hist.maxbins"></a>`maxBins` | `int` |  |
| <a name="con-exact"></a>`Exact` |  | Exact greedy split search over sorted feature values. |

### <a name="type-growth_policy"></a>`growth_policy`

```sml
datatype growth_policy =
    DepthWise
  | LeafWise of {maxLeaves : int}
```

Tree expansion policy controlling node split order and capacity.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-depthwise"></a>`DepthWise` |  | Level-by-level breadth-first expansion up to `maxDepth` (XGBoost style). |
| <a name="con-leafwise"></a>`LeafWise` | `{maxLeaves : int}` | Best-first max-gain expansion up to `maxLeaves` leaves (LightGBM style). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-leafwise.maxleaves"></a>`maxLeaves` | `int` |  |

### <a name="type-loss_fn"></a>`loss_fn`

```sml
datatype loss_fn =
    SquaredError
  | AbsoluteError
  | Huber of real
  | Quantile of real
  | Poisson
  | LogLoss
  | MultiSoftmax
  | LambdaRank
```

Objective loss function optimized during gradient boosting.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-squarederror"></a>`SquaredError` |  | L2 squared error regression loss `0.5 * (y - yhat)^2`. |
| <a name="con-absoluteerror"></a>`AbsoluteError` |  | L1 absolute error regression loss `\|y - yhat\|`. |
| <a name="con-huber"></a>`Huber` | `real` | Smooth Huber regression loss with transition threshold `delta > 0`. |
| <a name="con-quantile"></a>`Quantile` | `real` | Pinball quantile regression loss for quantile `alpha in [0, 1]`. |
| <a name="con-poisson"></a>`Poisson` |  | Poisson log-link deviance regression loss for non-negative targets. |
| <a name="con-logloss"></a>`LogLoss` |  | Binary logistic cross-entropy loss. |
| <a name="con-multisoftmax"></a>`MultiSoftmax` |  | Multiclass softmax cross-entropy loss. |
| <a name="con-lambdarank"></a>`LambdaRank` |  | Pairwise LambdaMART NDCG ranking objective over query groups. |

### <a name="type-tree_node"></a>`tree_node`

```sml
type tree_node = {
  feature : int,
  threshold : real,
  catLeft : int list option,
  defaultLeft : bool,
  leftChild : int,
  rightChild : int,
  gain : real,
  cover : real,
  value : real
}
```

Single node inside a GBDT decision tree (`feature = ~1` marks a leaf).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tree_node.feature"></a>`feature` | `int` |  |
| <a name="fld-tree_node.threshold"></a>`threshold` | `real` |  |
| <a name="fld-tree_node.catleft"></a>`catLeft` | `int list option` |  |
| <a name="fld-tree_node.defaultleft"></a>`defaultLeft` | `bool` |  |
| <a name="fld-tree_node.leftchild"></a>`leftChild` | `int` |  |
| <a name="fld-tree_node.rightchild"></a>`rightChild` | `int` |  |
| <a name="fld-tree_node.gain"></a>`gain` | `real` |  |
| <a name="fld-tree_node.cover"></a>`cover` | `real` |  |
| <a name="fld-tree_node.value"></a>`value` | `real` |  |

### <a name="type-gbdt_tree"></a>`gbdt_tree`

```sml
type gbdt_tree = {nodes : tree_node vector}
```

Flat node-vector representation of one GBDT decision tree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gbdt_tree.nodes"></a>`nodes` | `tree_node vector` |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  nEstimators : int,
  learningRate : real,
  maxDepth : int,
  growth : growth_policy,
  splitMethod : split_method,
  minChildWeight : real,
  minSamplesLeaf : int,
  regLambda : real,
  regAlpha : real,
  minSplitGain : real,
  subsample : real,
  colsampleByTree : real,
  colsampleByLevel : real,
  categoricalFeatures : int list,
  monotonicConstraints : int vector option,
  interactionConstraints : int list list option,
  earlyStoppingRounds : int option,
  valFraction : real,
  seed : Word64.word
}
```

Hyperparameters controlling GBDT boosting, regularization, subsampling, constraints, and early stopping.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.nestimators"></a>`nEstimators` | `int` |  |
| <a name="fld-config.learningrate"></a>`learningRate` | `real` |  |
| <a name="fld-config.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-config.growth"></a>`growth` | `growth_policy` |  |
| <a name="fld-config.splitmethod"></a>`splitMethod` | `split_method` |  |
| <a name="fld-config.minchildweight"></a>`minChildWeight` | `real` |  |
| <a name="fld-config.minsamplesleaf"></a>`minSamplesLeaf` | `int` |  |
| <a name="fld-config.reglambda"></a>`regLambda` | `real` |  |
| <a name="fld-config.regalpha"></a>`regAlpha` | `real` |  |
| <a name="fld-config.minsplitgain"></a>`minSplitGain` | `real` |  |
| <a name="fld-config.subsample"></a>`subsample` | `real` |  |
| <a name="fld-config.colsamplebytree"></a>`colsampleByTree` | `real` |  |
| <a name="fld-config.colsamplebylevel"></a>`colsampleByLevel` | `real` |  |
| <a name="fld-config.categoricalfeatures"></a>`categoricalFeatures` | `int list` |  |
| <a name="fld-config.monotonicconstraints"></a>`monotonicConstraints` | `int vector option` |  |
| <a name="fld-config.interactionconstraints"></a>`interactionConstraints` | `int list list option` |  |
| <a name="fld-config.earlystoppingrounds"></a>`earlyStoppingRounds` | `int option` |  |
| <a name="fld-config.valfraction"></a>`valFraction` | `real` |  |
| <a name="fld-config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-classifier_model"></a>`classifier_model`

```sml
type classifier_model
```

Fitted gradient-boosted binary or multiclass classifier.

### <a name="type-regressor_model"></a>`regressor_model`

```sml
type regressor_model
```

Fitted gradient-boosted regressor.

### <a name="type-ranker_model"></a>`ranker_model`

```sml
type ranker_model
```

Fitted LambdaMART gradient-boosted learning-to-rank model.

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default GBDT configuration (`nEstimators=100`, `learningRate=0.1`, `maxDepth=6`, [`DepthWise`](#con-depthwise), `Hist {maxBins=256}`).

## Classifier

### <a name="val-fitclassifier"></a>`fitClassifier`

```sml
val fitClassifier : config -> Tensor.f64 * Tensor.i64 -> classifier_model
```

`fitClassifier cfg (x, y)` fits a gradient-boosted classifier on dense features `x` (allowing `NaN`) and labels `y`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty/non-finite inputs, fewer than 2 classes, or limit exceeded.

### <a name="val-fitclassifierweighted"></a>`fitClassifierWeighted`

```sml
val fitClassifierWeighted : config
                            -> {x : Tensor.f64, y : Tensor.i64, sampleWeight : Tensor.f64 option, evalSet : (Tensor.f64 * Tensor.i64) option}
                            -> classifier_model
```

`fitClassifierWeighted cfg spec` fits a gradient-boosted classifier with optional sample weights and validation set.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, shape mismatch, invalid weights/labels, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitclassifierweighted.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitclassifierweighted.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-fitclassifierweighted.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-fitclassifierweighted.evalset"></a>`evalSet` | `(Tensor.f64 * Tensor.i64) option` |  |

### <a name="val-predictclassifier"></a>`predictClassifier`

```sml
val predictClassifier : classifier_model -> Tensor.f64 -> Tensor.i64
```

`predictClassifier model x` predicts class labels for rows of `x` (allowing `NaN`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch.

### <a name="val-predictproba"></a>`predictProba`

```sml
val predictProba : classifier_model -> Tensor.f64 -> Tensor.f64
```

`predictProba model x` predicts `[nSamples, nClasses]` class probabilities for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch.

### <a name="val-predictrawclassifier"></a>`predictRawClassifier`

```sml
val predictRawClassifier : classifier_model -> Tensor.f64 -> Tensor.f64
```

`predictRawClassifier model x` returns raw additive margins (`[nSamples]` binary or `[nSamples, nClasses]` multiclass).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch.

### <a name="val-stagedpredictproba"></a>`stagedPredictProba`

```sml
val stagedPredictProba : classifier_model -> Tensor.f64 -> Tensor.f64 list
```

`stagedPredictProba model x` returns per-round `[nSamples, nClasses]` probability matrices across boosting stages.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch.

### <a name="val-classifiertrees"></a>`classifierTrees`

```sml
val classifierTrees : classifier_model
                      -> {classes : Tensor.i64, baseScores : real vector, trees : gbdt_tree vector, nFeatures : int, learningRate : real}
```

`classifierTrees model` returns classes, base scores, trees, feature count, and learning rate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classifiertrees.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-classifiertrees.basescores"></a>`baseScores` | `real vector` |  |
| <a name="fld-classifiertrees.trees"></a>`trees` | `gbdt_tree vector` |  |
| <a name="fld-classifiertrees.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-classifiertrees.learningrate"></a>`learningRate` | `real` |  |

### <a name="val-classifierimportances"></a>`classifierImportances`

```sml
val classifierImportances : {kind : string} -> classifier_model -> Tensor.f64
```

`classifierImportances {kind} model` returns normalized `[nFeatures]` importances (`"gain"`, `"split"`, or `"cover"`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if `kind` is not `"gain"`, `"split"`, or `"cover"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classifierimportances.kind"></a>`kind` | `string` |  |

### <a name="val-fromclassifierspec"></a>`fromClassifierSpec`

```sml
val fromClassifierSpec : {classes : Tensor.i64, baseScores : real vector, trees : gbdt_tree vector, nFeatures : int, learningRate : real}
                         -> classifier_model
```

`fromClassifierSpec spec` reconstructs a [`classifier_model`](#type-classifier_model) after validating shapes, acyclicity, finiteness, and limits.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on cyclic indices, non-finite scalars, invalid shapes, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromclassifierspec.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-fromclassifierspec.basescores"></a>`baseScores` | `real vector` |  |
| <a name="fld-fromclassifierspec.trees"></a>`trees` | `gbdt_tree vector` |  |
| <a name="fld-fromclassifierspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-fromclassifierspec.learningrate"></a>`learningRate` | `real` |  |

## Regressor

### <a name="val-fitregressor"></a>`fitRegressor`

```sml
val fitRegressor : {config : config, loss : loss_fn} -> Tensor.f64 * Tensor.f64 -> regressor_model
```

`fitRegressor {config, loss} (x, y)` fits a gradient-boosted regressor under `loss` on `x` (allowing `NaN`) and `y`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config/loss, negative [`Poisson`](#con-poisson) targets, shape mismatch, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitregressor.config"></a>`config` | `config` |  |
| <a name="fld-fitregressor.loss"></a>`loss` | `loss_fn` |  |

### <a name="val-fitregressorweighted"></a>`fitRegressorWeighted`

```sml
val fitRegressorWeighted : {config : config, loss : loss_fn}
                           -> {x : Tensor.f64, y : Tensor.f64, sampleWeight : Tensor.f64 option, evalSet : (Tensor.f64 * Tensor.f64) option}
                           -> regressor_model
```

`fitRegressorWeighted {config, loss} spec` fits a regressor with optional sample weights and validation set.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config/loss, shape mismatch, invalid weights, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitregressorweighted.config"></a>`config` | `config` |  |
| <a name="fld-fitregressorweighted.loss"></a>`loss` | `loss_fn` |  |

### <a name="val-predictregressor"></a>`predictRegressor`

```sml
val predictRegressor : regressor_model -> Tensor.f64 -> Tensor.f64
```

`predictRegressor model x` predicts continuous 1-D targets for rows of `x` (allowing `NaN`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch.

### <a name="val-stagedpredictregressor"></a>`stagedPredictRegressor`

```sml
val stagedPredictRegressor : regressor_model -> Tensor.f64 -> Tensor.f64 list
```

`stagedPredictRegressor model x` returns per-round `[nSamples]` predictions across boosting stages.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch.

### <a name="val-regressortrees"></a>`regressorTrees`

```sml
val regressorTrees : regressor_model
                     -> {baseScore : real, trees : gbdt_tree vector, nFeatures : int, learningRate : real, loss : loss_fn}
```

`regressorTrees model` returns base score, trees, feature count, learning rate, and loss function.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-regressortrees.basescore"></a>`baseScore` | `real` |  |
| <a name="fld-regressortrees.trees"></a>`trees` | `gbdt_tree vector` |  |
| <a name="fld-regressortrees.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-regressortrees.learningrate"></a>`learningRate` | `real` |  |
| <a name="fld-regressortrees.loss"></a>`loss` | `loss_fn` |  |

### <a name="val-regressorimportances"></a>`regressorImportances`

```sml
val regressorImportances : {kind : string} -> regressor_model -> Tensor.f64
```

`regressorImportances {kind} model` returns normalized `[nFeatures]` importances (`"gain"`, `"split"`, or `"cover"`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if `kind` is not `"gain"`, `"split"`, or `"cover"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-regressorimportances.kind"></a>`kind` | `string` |  |

### <a name="val-fromregressorspec"></a>`fromRegressorSpec`

```sml
val fromRegressorSpec : {baseScore : real, trees : gbdt_tree vector, nFeatures : int, learningRate : real, loss : loss_fn}
                        -> regressor_model
```

`fromRegressorSpec spec` reconstructs a [`regressor_model`](#type-regressor_model) after validating shapes, acyclicity, finiteness, and limits.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on cyclic indices, non-finite scalars, invalid shapes, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromregressorspec.basescore"></a>`baseScore` | `real` |  |
| <a name="fld-fromregressorspec.trees"></a>`trees` | `gbdt_tree vector` |  |
| <a name="fld-fromregressorspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-fromregressorspec.learningrate"></a>`learningRate` | `real` |  |
| <a name="fld-fromregressorspec.loss"></a>`loss` | `loss_fn` |  |

## Ranker (LambdaMART)

### <a name="val-fitranker"></a>`fitRanker`

```sml
val fitRanker : config -> {x : Tensor.f64, y : Tensor.f64, groups : int vector} -> ranker_model
```

`fitRanker cfg {x, y, groups}` fits a LambdaMART ranking ensemble optimizing pairwise NDCG over query `groups`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, negative relevance `y`, invalid `groups`, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitranker.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitranker.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitranker.groups"></a>`groups` | `int vector` |  |

### <a name="val-predictranker"></a>`predictRanker`

```sml
val predictRanker : ranker_model -> Tensor.f64 -> Tensor.f64
```

`predictRanker model x` predicts continuous 1-D ranking scores for rows of `x` (allowing `NaN`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch.

## MlPipe Adapters

### <a name="val-asclassifier"></a>`asClassifier`

```sml
val asClassifier : config -> MlPipe.classifier_spec
```

`asClassifier cfg` wraps `fitClassifierWeighted cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

### <a name="val-asregressor"></a>`asRegressor`

```sml
val asRegressor : {config : config, loss : loss_fn} -> MlPipe.regressor_spec
```

`asRegressor spec` wraps `fitRegressorWeighted spec` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asregressor.config"></a>`config` | `config` |  |
| <a name="fld-asregressor.loss"></a>`loss` | `loss_fn` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_gbdt\_sig.sml; do not edit.</sub>
