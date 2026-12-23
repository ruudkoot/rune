# signature ML_TREE

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_TREE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 72 of 72 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_tree\_sig.sml](../../../../lib/ml/ml_tree_sig.sml) |

## Synopsis

```sml
signature ML_TREE
structure MlTree :> ML_TREE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlTree`](../str/MlTree.md) | Classification and regression decision trees (CART) with cost-complexity pruning, Random Forests, Extra-Trees, and AdaBoost ensembles. | [lib/ml/ml\_tree.sml](../../../../lib/ml/ml_tree.sml) |

Classification and regression decision trees (CART) with cost-complexity
pruning, Random Forests, Extra-Trees, and AdaBoost ensembles.

External equivalents: scikit-learn sklearn.tree and sklearn.ensemble,
R `rpart`/`ranger`/`randomForest`/`adabag`, Julia DecisionTree.jl.

## Contents

[Decision Tree Classifier](#decision-tree-classifier) &middot;
[Decision Tree Regressor](#decision-tree-regressor) &middot;
[Random Forest Classifier &amp; Regressor](#random-forest-classifier--regressor) &middot;
[Extra-Trees Classifier &amp; Regressor](#extra-trees-classifier--regressor) &middot;
[AdaBoost Classifier (SAMME) &amp; Regressor (AdaBoost.R2)](#adaboost-classifier-samme--regressor-adaboostr2) &middot;
[MlPipe Adapters](#mlpipe-adapters)

## Interface

<pre>
signature ML_TREE =
sig
  datatype <a href="#type-class_criterion">class_criterion</a> =
      <a href="#con-gini">Gini</a>
    | <a href="#con-entropy">Entropy</a>
    | <a href="#con-loglosscrit">LogLossCrit</a>
  datatype <a href="#type-reg_criterion">reg_criterion</a> =
      <a href="#con-squarederror">SquaredError</a>
    | <a href="#con-friedmanmse">FriedmanMse</a>
    | <a href="#con-absoluteerror">AbsoluteError</a>
    | <a href="#con-poissoncrit">PoissonCrit</a>
  datatype <a href="#type-max_features">max_features</a> =
      <a href="#con-allfeatures">AllFeatures</a>
    | <a href="#con-sqrtfeatures">SqrtFeatures</a>
    | <a href="#con-log2features">Log2Features</a>
    | <a href="#con-fractionfeatures">FractionFeatures</a> of real
    | <a href="#con-countfeatures">CountFeatures</a> of int
  type <a href="#type-cart_tree">cart_tree</a> = {
    <a href="#fld-cart_tree.feature">feature</a> : int vector,
    <a href="#fld-cart_tree.threshold">threshold</a> : RealVector.vector,
    <a href="#fld-cart_tree.leftchild">leftChild</a> : int vector,
    <a href="#fld-cart_tree.rightchild">rightChild</a> : int vector,
    <a href="#fld-cart_tree.impurity">impurity</a> : RealVector.vector,
    <a href="#fld-cart_tree.nnodesamples">nNodeSamples</a> : int vector,
    <a href="#fld-cart_tree.weightedsamples">weightedSamples</a> : RealVector.vector,
    <a href="#fld-cart_tree.value">value</a> : Tensor.f64
  }
  type <a href="#type-tree_config">tree_config</a> = {
    <a href="#fld-tree_config.maxdepth">maxDepth</a> : int option,
    <a href="#fld-tree_config.minsamplessplit">minSamplesSplit</a> : int,
    <a href="#fld-tree_config.minsamplesleaf">minSamplesLeaf</a> : int,
    <a href="#fld-tree_config.minweightfractionleaf">minWeightFractionLeaf</a> : real,
    <a href="#fld-tree_config.maxfeatures">maxFeatures</a> : max_features,
    <a href="#fld-tree_config.minimpuritydecrease">minImpurityDecrease</a> : real,
    <a href="#fld-tree_config.ccpalpha">ccpAlpha</a> : real,
    <a href="#fld-tree_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-forest_config">forest_config</a> = {
    <a href="#fld-forest_config.nestimators">nEstimators</a> : int,
    <a href="#fld-forest_config.tree">tree</a> : tree_config,
    <a href="#fld-forest_config.bootstrap">bootstrap</a> : bool,
    <a href="#fld-forest_config.oobscore">oobScore</a> : bool,
    <a href="#fld-forest_config.maxsamples">maxSamples</a> : real option
  }
  type <a href="#type-adaboost_config">adaboost_config</a> = {<a href="#fld-adaboost_config.nestimators">nEstimators</a> : int, <a href="#fld-adaboost_config.learningrate">learningRate</a> : real, <a href="#fld-adaboost_config.maxdepth">maxDepth</a> : int, <a href="#fld-adaboost_config.seed">seed</a> : Word64.word}
  type <a href="#type-dt_classifier">dt_classifier</a>
  type <a href="#type-dt_regressor">dt_regressor</a>
  type <a href="#type-rf_classifier">rf_classifier</a>
  type <a href="#type-rf_regressor">rf_regressor</a>
  type <a href="#type-et_classifier">et_classifier</a>
  type <a href="#type-et_regressor">et_regressor</a>
  type <a href="#type-adaboost_classifier">adaboost_classifier</a>
  type <a href="#type-adaboost_regressor">adaboost_regressor</a>
  val <a href="#val-defaulttreeconfig">defaultTreeConfig</a> : tree_config
  val <a href="#val-defaultforestconfig">defaultForestConfig</a> : forest_config
  val <a href="#val-defaultadaboostconfig">defaultAdaBoostConfig</a> : adaboost_config
  val <a href="#val-fitdtclassifier">fitDtClassifier</a> : {<a href="#fld-fitdtclassifier.criterion">criterion</a> : class_criterion, <a href="#fld-fitdtclassifier.config">config</a> : tree_config}
                        -&gt; {x : Tensor.f64, y : Tensor.i64, sampleWeight : Tensor.f64 option}
                        -&gt; dt_classifier
  val <a href="#val-predictdtclassifier">predictDtClassifier</a> : dt_classifier -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobadt">predictProbaDt</a> : dt_classifier -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dtclassifiertree">dtClassifierTree</a> : dt_classifier -&gt; {<a href="#fld-dtclassifiertree.classes">classes</a> : Tensor.i64, <a href="#fld-dtclassifiertree.nfeatures">nFeatures</a> : int, <a href="#fld-dtclassifiertree.tree">tree</a> : cart_tree}
  val <a href="#val-dtclassifierimportances">dtClassifierImportances</a> : dt_classifier -&gt; Tensor.f64
  val <a href="#val-ccppruningpathclassifier">ccpPruningPathClassifier</a> : {<a href="#fld-ccppruningpathclassifier.criterion">criterion</a> : class_criterion, <a href="#fld-ccppruningpathclassifier.config">config</a> : tree_config}
                                 -&gt; Tensor.f64 * Tensor.i64
                                 -&gt; {ccpAlphas : Tensor.f64, impurities : Tensor.f64}
  val <a href="#val-fromdtclassifierspec">fromDtClassifierSpec</a> : {<a href="#fld-fromdtclassifierspec.classes">classes</a> : Tensor.i64, <a href="#fld-fromdtclassifierspec.nfeatures">nFeatures</a> : int, <a href="#fld-fromdtclassifierspec.tree">tree</a> : cart_tree} -&gt; dt_classifier
  val <a href="#val-fitdtregressor">fitDtRegressor</a> : {<a href="#fld-fitdtregressor.criterion">criterion</a> : reg_criterion, <a href="#fld-fitdtregressor.config">config</a> : tree_config}
                       -&gt; {x : Tensor.f64, y : Tensor.f64, sampleWeight : Tensor.f64 option}
                       -&gt; dt_regressor
  val <a href="#val-predictdtregressor">predictDtRegressor</a> : dt_regressor -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dtregressortree">dtRegressorTree</a> : dt_regressor -&gt; {<a href="#fld-dtregressortree.nfeatures">nFeatures</a> : int, <a href="#fld-dtregressortree.tree">tree</a> : cart_tree}
  val <a href="#val-dtregressorimportances">dtRegressorImportances</a> : dt_regressor -&gt; Tensor.f64
  val <a href="#val-ccppruningpathregressor">ccpPruningPathRegressor</a> : {<a href="#fld-ccppruningpathregressor.criterion">criterion</a> : reg_criterion, <a href="#fld-ccppruningpathregressor.config">config</a> : tree_config}
                                -&gt; Tensor.f64 * Tensor.f64
                                -&gt; {ccpAlphas : Tensor.f64, impurities : Tensor.f64}
  val <a href="#val-fromdtregressorspec">fromDtRegressorSpec</a> : {<a href="#fld-fromdtregressorspec.nfeatures">nFeatures</a> : int, <a href="#fld-fromdtregressorspec.tree">tree</a> : cart_tree} -&gt; dt_regressor
  val <a href="#val-fitrfclassifier">fitRfClassifier</a> : {<a href="#fld-fitrfclassifier.criterion">criterion</a> : class_criterion, <a href="#fld-fitrfclassifier.config">config</a> : forest_config}
                        -&gt; Tensor.f64 * Tensor.i64
                        -&gt; rf_classifier
  val <a href="#val-predictrfclassifier">predictRfClassifier</a> : rf_classifier -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobarf">predictProbaRf</a> : rf_classifier -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-rfclassifieroobscore">rfClassifierOobScore</a> : rf_classifier -&gt; real option
  val <a href="#val-rfclassifierimportances">rfClassifierImportances</a> : rf_classifier -&gt; Tensor.f64
  val <a href="#val-rfclassifiertrees">rfClassifierTrees</a> : rf_classifier -&gt; {<a href="#fld-rfclassifiertrees.classes">classes</a> : Tensor.i64, <a href="#fld-rfclassifiertrees.nfeatures">nFeatures</a> : int, <a href="#fld-rfclassifiertrees.trees">trees</a> : cart_tree vector}
  val <a href="#val-fromrfclassifierspec">fromRfClassifierSpec</a> : {<a href="#fld-fromrfclassifierspec.classes">classes</a> : Tensor.i64, <a href="#fld-fromrfclassifierspec.nfeatures">nFeatures</a> : int, <a href="#fld-fromrfclassifierspec.trees">trees</a> : cart_tree vector, <a href="#fld-fromrfclassifierspec.oobscore">oobScore</a> : real option}
                             -&gt; rf_classifier
  val <a href="#val-fitrfregressor">fitRfRegressor</a> : {<a href="#fld-fitrfregressor.criterion">criterion</a> : reg_criterion, <a href="#fld-fitrfregressor.config">config</a> : forest_config}
                       -&gt; Tensor.f64 * Tensor.f64
                       -&gt; rf_regressor
  val <a href="#val-predictrfregressor">predictRfRegressor</a> : rf_regressor -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-rfregressoroobscore">rfRegressorOobScore</a> : rf_regressor -&gt; real option
  val <a href="#val-rfregressorimportances">rfRegressorImportances</a> : rf_regressor -&gt; Tensor.f64
  val <a href="#val-rfregressortrees">rfRegressorTrees</a> : rf_regressor -&gt; {<a href="#fld-rfregressortrees.nfeatures">nFeatures</a> : int, <a href="#fld-rfregressortrees.trees">trees</a> : cart_tree vector}
  val <a href="#val-fromrfregressorspec">fromRfRegressorSpec</a> : {<a href="#fld-fromrfregressorspec.nfeatures">nFeatures</a> : int, <a href="#fld-fromrfregressorspec.trees">trees</a> : cart_tree vector, <a href="#fld-fromrfregressorspec.oobscore">oobScore</a> : real option} -&gt; rf_regressor
  val <a href="#val-fitetclassifier">fitEtClassifier</a> : {<a href="#fld-fitetclassifier.criterion">criterion</a> : class_criterion, <a href="#fld-fitetclassifier.config">config</a> : forest_config}
                        -&gt; Tensor.f64 * Tensor.i64
                        -&gt; et_classifier
  val <a href="#val-predictetclassifier">predictEtClassifier</a> : et_classifier -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobaet">predictProbaEt</a> : et_classifier -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-etclassifierimportances">etClassifierImportances</a> : et_classifier -&gt; Tensor.f64
  val <a href="#val-etclassifiertrees">etClassifierTrees</a> : et_classifier -&gt; {<a href="#fld-etclassifiertrees.classes">classes</a> : Tensor.i64, <a href="#fld-etclassifiertrees.nfeatures">nFeatures</a> : int, <a href="#fld-etclassifiertrees.trees">trees</a> : cart_tree vector}
  val <a href="#val-frometclassifierspec">fromEtClassifierSpec</a> : {<a href="#fld-frometclassifierspec.classes">classes</a> : Tensor.i64, <a href="#fld-frometclassifierspec.nfeatures">nFeatures</a> : int, <a href="#fld-frometclassifierspec.trees">trees</a> : cart_tree vector} -&gt; et_classifier
  val <a href="#val-fitetregressor">fitEtRegressor</a> : {<a href="#fld-fitetregressor.criterion">criterion</a> : reg_criterion, <a href="#fld-fitetregressor.config">config</a> : forest_config}
                       -&gt; Tensor.f64 * Tensor.f64
                       -&gt; et_regressor
  val <a href="#val-predictetregressor">predictEtRegressor</a> : et_regressor -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-etregressorimportances">etRegressorImportances</a> : et_regressor -&gt; Tensor.f64
  val <a href="#val-etregressortrees">etRegressorTrees</a> : et_regressor -&gt; {<a href="#fld-etregressortrees.nfeatures">nFeatures</a> : int, <a href="#fld-etregressortrees.trees">trees</a> : cart_tree vector}
  val <a href="#val-frometregressorspec">fromEtRegressorSpec</a> : {<a href="#fld-frometregressorspec.nfeatures">nFeatures</a> : int, <a href="#fld-frometregressorspec.trees">trees</a> : cart_tree vector} -&gt; et_regressor
  val <a href="#val-fitadaboostclassifier">fitAdaBoostClassifier</a> : adaboost_config -&gt; Tensor.f64 * Tensor.i64 -&gt; adaboost_classifier
  val <a href="#val-predictadaboostclassifier">predictAdaBoostClassifier</a> : adaboost_classifier -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobaadaboost">predictProbaAdaBoost</a> : adaboost_classifier -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-adaboostclassifierinfo">adaBoostClassifierInfo</a> : adaboost_classifier
                               -&gt; {<a href="#fld-adaboostclassifierinfo.classes">classes</a> : Tensor.i64, <a href="#fld-adaboostclassifierinfo.nfeatures">nFeatures</a> : int, <a href="#fld-adaboostclassifierinfo.trees">trees</a> : cart_tree vector, <a href="#fld-adaboostclassifierinfo.estimatorweights">estimatorWeights</a> : RealVector.vector}
  val <a href="#val-fromadaboostclassifierspec">fromAdaBoostClassifierSpec</a> : {<a href="#fld-fromadaboostclassifierspec.classes">classes</a> : Tensor.i64, <a href="#fld-fromadaboostclassifierspec.nfeatures">nFeatures</a> : int, <a href="#fld-fromadaboostclassifierspec.trees">trees</a> : cart_tree vector, <a href="#fld-fromadaboostclassifierspec.estimatorweights">estimatorWeights</a> : RealVector.vector}
                                   -&gt; adaboost_classifier
  val <a href="#val-fitadaboostregressor">fitAdaBoostRegressor</a> : {<a href="#fld-fitadaboostregressor.nestimators">nEstimators</a> : int, <a href="#fld-fitadaboostregressor.learningrate">learningRate</a> : real, <a href="#fld-fitadaboostregressor.maxdepth">maxDepth</a> : int, <a href="#fld-fitadaboostregressor.loss">loss</a> : string, <a href="#fld-fitadaboostregressor.seed">seed</a> : Word64.word}
                             -&gt; Tensor.f64 * Tensor.f64
                             -&gt; adaboost_regressor
  val <a href="#val-predictadaboostregressor">predictAdaBoostRegressor</a> : adaboost_regressor -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-adaboostregressorinfo">adaBoostRegressorInfo</a> : adaboost_regressor
                              -&gt; {<a href="#fld-adaboostregressorinfo.nfeatures">nFeatures</a> : int, <a href="#fld-adaboostregressorinfo.trees">trees</a> : cart_tree vector, <a href="#fld-adaboostregressorinfo.estimatorweights">estimatorWeights</a> : RealVector.vector}
  val <a href="#val-fromadaboostregressorspec">fromAdaBoostRegressorSpec</a> : {<a href="#fld-fromadaboostregressorspec.nfeatures">nFeatures</a> : int, <a href="#fld-fromadaboostregressorspec.trees">trees</a> : cart_tree vector, <a href="#fld-fromadaboostregressorspec.estimatorweights">estimatorWeights</a> : RealVector.vector}
                                  -&gt; adaboost_regressor
  val <a href="#val-asdtclassifier">asDtClassifier</a> : {<a href="#fld-asdtclassifier.criterion">criterion</a> : class_criterion, <a href="#fld-asdtclassifier.config">config</a> : tree_config} -&gt; MlPipe.classifier_spec
  val <a href="#val-asdtregressor">asDtRegressor</a> : {<a href="#fld-asdtregressor.criterion">criterion</a> : reg_criterion, <a href="#fld-asdtregressor.config">config</a> : tree_config} -&gt; MlPipe.regressor_spec
  val <a href="#val-asrfclassifier">asRfClassifier</a> : {<a href="#fld-asrfclassifier.criterion">criterion</a> : class_criterion, <a href="#fld-asrfclassifier.config">config</a> : forest_config} -&gt; MlPipe.classifier_spec
  val <a href="#val-asrfregressor">asRfRegressor</a> : {<a href="#fld-asrfregressor.criterion">criterion</a> : reg_criterion, <a href="#fld-asrfregressor.config">config</a> : forest_config} -&gt; MlPipe.regressor_spec
  val <a href="#val-asetclassifier">asEtClassifier</a> : {<a href="#fld-asetclassifier.criterion">criterion</a> : class_criterion, <a href="#fld-asetclassifier.config">config</a> : forest_config} -&gt; MlPipe.classifier_spec
  val <a href="#val-asetregressor">asEtRegressor</a> : {<a href="#fld-asetregressor.criterion">criterion</a> : reg_criterion, <a href="#fld-asetregressor.config">config</a> : forest_config} -&gt; MlPipe.regressor_spec
  val <a href="#val-asadaboostclassifier">asAdaBoostClassifier</a> : adaboost_config -&gt; MlPipe.classifier_spec
  val <a href="#val-asadaboostregressor">asAdaBoostRegressor</a> : {<a href="#fld-asadaboostregressor.nestimators">nEstimators</a> : int, <a href="#fld-asadaboostregressor.learningrate">learningRate</a> : real, <a href="#fld-asadaboostregressor.maxdepth">maxDepth</a> : int, <a href="#fld-asadaboostregressor.loss">loss</a> : string, <a href="#fld-asadaboostregressor.seed">seed</a> : Word64.word}
                            -&gt; MlPipe.regressor_spec
end
</pre>

### <a name="type-class_criterion"></a>`class_criterion`

```sml
datatype class_criterion =
    Gini
  | Entropy
  | LogLossCrit
```

Impurity criterion for classification trees and tree ensembles.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gini"></a>`Gini` |  | Gini impurity `1 - sum_c p_c^2`. |
| <a name="con-entropy"></a>`Entropy` |  | Shannon information entropy `-sum_c p_c log2(p_c)`. |
| <a name="con-loglosscrit"></a>`LogLossCrit` |  | Log-loss (cross-entropy) impurity matching [`Entropy`](#con-entropy). |

### <a name="type-reg_criterion"></a>`reg_criterion`

```sml
datatype reg_criterion =
    SquaredError
  | FriedmanMse
  | AbsoluteError
  | PoissonCrit
```

Impurity criterion for regression trees and tree ensembles.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-squarederror"></a>`SquaredError` |  | Mean squared error (variance reduction, L2 loss). |
| <a name="con-friedmanmse"></a>`FriedmanMse` |  | Friedman mean squared error improvement criterion. |
| <a name="con-absoluteerror"></a>`AbsoluteError` |  | Mean absolute error (weighted median, L1 loss). |
| <a name="con-poissoncrit"></a>`PoissonCrit` |  | Half Poisson deviance impurity for non-negative targets. |

### <a name="type-max_features"></a>`max_features`

```sml
datatype max_features =
    AllFeatures
  | SqrtFeatures
  | Log2Features
  | FractionFeatures of real
  | CountFeatures of int
```

Feature subsampling strategy evaluated at each split node.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-allfeatures"></a>`AllFeatures` |  | Consider all `nFeatures` features at each split. |
| <a name="con-sqrtfeatures"></a>`SqrtFeatures` |  | Consider `max(1, floor(sqrt(nFeatures)))` features. |
| <a name="con-log2features"></a>`Log2Features` |  | Consider `max(1, floor(log2(nFeatures)))` features. |
| <a name="con-fractionfeatures"></a>`FractionFeatures` | `real` | Consider `max(1, floor(frac * nFeatures))` features. |
| <a name="con-countfeatures"></a>`CountFeatures` | `int` | Consider `min(nFeatures, k)` features per split. |

### <a name="type-cart_tree"></a>`cart_tree`

```sml
type cart_tree = {
  feature : int vector,
  threshold : RealVector.vector,
  leftChild : int vector,
  rightChild : int vector,
  impurity : RealVector.vector,
  nNodeSamples : int vector,
  weightedSamples : RealVector.vector,
  value : Tensor.f64
}
```

Flat struct-of-arrays CART tree representation with leaf sentinel `leftChild = ~1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cart_tree.feature"></a>`feature` | `int vector` |  |
| <a name="fld-cart_tree.threshold"></a>`threshold` | `RealVector.vector` |  |
| <a name="fld-cart_tree.leftchild"></a>`leftChild` | `int vector` |  |
| <a name="fld-cart_tree.rightchild"></a>`rightChild` | `int vector` |  |
| <a name="fld-cart_tree.impurity"></a>`impurity` | `RealVector.vector` |  |
| <a name="fld-cart_tree.nnodesamples"></a>`nNodeSamples` | `int vector` |  |
| <a name="fld-cart_tree.weightedsamples"></a>`weightedSamples` | `RealVector.vector` |  |
| <a name="fld-cart_tree.value"></a>`value` | `Tensor.f64` |  |

### <a name="type-tree_config"></a>`tree_config`

```sml
type tree_config = {
  maxDepth : int option,
  minSamplesSplit : int,
  minSamplesLeaf : int,
  minWeightFractionLeaf : real,
  maxFeatures : max_features,
  minImpurityDecrease : real,
  ccpAlpha : real,
  seed : Word64.word
}
```

Hyperparameters controlling single-tree CART growth and pruning.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tree_config.maxdepth"></a>`maxDepth` | `int option` |  |
| <a name="fld-tree_config.minsamplessplit"></a>`minSamplesSplit` | `int` |  |
| <a name="fld-tree_config.minsamplesleaf"></a>`minSamplesLeaf` | `int` |  |
| <a name="fld-tree_config.minweightfractionleaf"></a>`minWeightFractionLeaf` | `real` |  |
| <a name="fld-tree_config.maxfeatures"></a>`maxFeatures` | `max_features` |  |
| <a name="fld-tree_config.minimpuritydecrease"></a>`minImpurityDecrease` | `real` |  |
| <a name="fld-tree_config.ccpalpha"></a>`ccpAlpha` | `real` |  |
| <a name="fld-tree_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-forest_config"></a>`forest_config`

```sml
type forest_config = {
  nEstimators : int,
  tree : tree_config,
  bootstrap : bool,
  oobScore : bool,
  maxSamples : real option
}
```

Hyperparameters for Random Forest and Extra-Trees ensembles.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forest_config.nestimators"></a>`nEstimators` | `int` |  |
| <a name="fld-forest_config.tree"></a>`tree` | `tree_config` |  |
| <a name="fld-forest_config.bootstrap"></a>`bootstrap` | `bool` |  |
| <a name="fld-forest_config.oobscore"></a>`oobScore` | `bool` |  |
| <a name="fld-forest_config.maxsamples"></a>`maxSamples` | `real option` |  |

### <a name="type-adaboost_config"></a>`adaboost_config`

```sml
type adaboost_config = {nEstimators : int, learningRate : real, maxDepth : int, seed : Word64.word}
```

Hyperparameters for SAMME AdaBoost classification ensembles.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adaboost_config.nestimators"></a>`nEstimators` | `int` |  |
| <a name="fld-adaboost_config.learningrate"></a>`learningRate` | `real` |  |
| <a name="fld-adaboost_config.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-adaboost_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-dt_classifier"></a>`dt_classifier`

```sml
type dt_classifier
```

Fitted CART decision tree classifier.

### <a name="type-dt_regressor"></a>`dt_regressor`

```sml
type dt_regressor
```

Fitted CART decision tree regressor.

### <a name="type-rf_classifier"></a>`rf_classifier`

```sml
type rf_classifier
```

Fitted Random Forest classifier.

### <a name="type-rf_regressor"></a>`rf_regressor`

```sml
type rf_regressor
```

Fitted Random Forest regressor.

### <a name="type-et_classifier"></a>`et_classifier`

```sml
type et_classifier
```

Fitted Extremely Randomized Trees classifier.

### <a name="type-et_regressor"></a>`et_regressor`

```sml
type et_regressor
```

Fitted Extremely Randomized Trees regressor.

### <a name="type-adaboost_classifier"></a>`adaboost_classifier`

```sml
type adaboost_classifier
```

Fitted AdaBoost SAMME classifier.

### <a name="type-adaboost_regressor"></a>`adaboost_regressor`

```sml
type adaboost_regressor
```

Fitted AdaBoost.R2 regressor.

### <a name="val-defaulttreeconfig"></a>`defaultTreeConfig`

```sml
val defaultTreeConfig : tree_config
```

Default single-tree configuration (`minSamplesSplit=2`, `minSamplesLeaf=1`, [`AllFeatures`](#con-allfeatures)).

### <a name="val-defaultforestconfig"></a>`defaultForestConfig`

```sml
val defaultForestConfig : forest_config
```

Default ensemble forest configuration (`nEstimators=100`, `bootstrap=true`).

### <a name="val-defaultadaboostconfig"></a>`defaultAdaBoostConfig`

```sml
val defaultAdaBoostConfig : adaboost_config
```

Default AdaBoost classifier configuration (`nEstimators=50`, `learningRate=1.0`, `maxDepth=1`).

## Decision Tree Classifier

### <a name="val-fitdtclassifier"></a>`fitDtClassifier`

```sml
val fitDtClassifier : {criterion : class_criterion, config : tree_config}
                      -> {x : Tensor.f64, y : Tensor.i64, sampleWeight : Tensor.f64 option}
                      -> dt_classifier
```

`fitDtClassifier {criterion, config} {x, y, sampleWeight}` fits a CART decision tree classifier.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty data, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitdtclassifier.criterion"></a>`criterion` | `class_criterion` |  |
| <a name="fld-fitdtclassifier.config"></a>`config` | `tree_config` |  |

### <a name="val-predictdtclassifier"></a>`predictDtClassifier`

```sml
val predictDtClassifier : dt_classifier -> Tensor.f64 -> Tensor.i64
```

`predictDtClassifier model x` predicts class labels for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-predictprobadt"></a>`predictProbaDt`

```sml
val predictProbaDt : dt_classifier -> Tensor.f64 -> Tensor.f64
```

`predictProbaDt model x` predicts `[nSamples, nClasses]` class probabilities for `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-dtclassifiertree"></a>`dtClassifierTree`

```sml
val dtClassifierTree : dt_classifier -> {classes : Tensor.i64, nFeatures : int, tree : cart_tree}
```

`dtClassifierTree model` returns the fitted class labels, feature count, and [`cart_tree`](#type-cart_tree).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dtclassifiertree.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-dtclassifiertree.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-dtclassifiertree.tree"></a>`tree` | `cart_tree` |  |

### <a name="val-dtclassifierimportances"></a>`dtClassifierImportances`

```sml
val dtClassifierImportances : dt_classifier -> Tensor.f64
```

`dtClassifierImportances model` returns normalized MDI feature importances of shape `[nFeatures]`.

### <a name="val-ccppruningpathclassifier"></a>`ccpPruningPathClassifier`

```sml
val ccpPruningPathClassifier : {criterion : class_criterion, config : tree_config}
                               -> Tensor.f64 * Tensor.i64
                               -> {ccpAlphas : Tensor.f64, impurities : Tensor.f64}
```

`ccpPruningPathClassifier {criterion, config} (x, y)` computes Breiman's minimal cost-complexity pruning path.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty data, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ccppruningpathclassifier.criterion"></a>`criterion` | `class_criterion` |  |
| <a name="fld-ccppruningpathclassifier.config"></a>`config` | `tree_config` |  |

### <a name="val-fromdtclassifierspec"></a>`fromDtClassifierSpec`

```sml
val fromDtClassifierSpec : {classes : Tensor.i64, nFeatures : int, tree : cart_tree} -> dt_classifier
```

`fromDtClassifierSpec {classes, nFeatures, tree}` reconstructs a [`dt_classifier`](#type-dt_classifier) after validating invariants.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on cyclic indices, invalid shapes, non-finite entries, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromdtclassifierspec.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-fromdtclassifierspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-fromdtclassifierspec.tree"></a>`tree` | `cart_tree` |  |

## Decision Tree Regressor

### <a name="val-fitdtregressor"></a>`fitDtRegressor`

```sml
val fitDtRegressor : {criterion : reg_criterion, config : tree_config}
                     -> {x : Tensor.f64, y : Tensor.f64, sampleWeight : Tensor.f64 option}
                     -> dt_regressor
```

`fitDtRegressor {criterion, config} {x, y, sampleWeight}` fits a CART decision tree regressor.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, negative [`PoissonCrit`](#con-poissoncrit) targets, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitdtregressor.criterion"></a>`criterion` | `reg_criterion` |  |
| <a name="fld-fitdtregressor.config"></a>`config` | `tree_config` |  |

### <a name="val-predictdtregressor"></a>`predictDtRegressor`

```sml
val predictDtRegressor : dt_regressor -> Tensor.f64 -> Tensor.f64
```

`predictDtRegressor model x` predicts continuous 1-D targets for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-dtregressortree"></a>`dtRegressorTree`

```sml
val dtRegressorTree : dt_regressor -> {nFeatures : int, tree : cart_tree}
```

`dtRegressorTree model` returns the feature count and underlying [`cart_tree`](#type-cart_tree).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dtregressortree.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-dtregressortree.tree"></a>`tree` | `cart_tree` |  |

### <a name="val-dtregressorimportances"></a>`dtRegressorImportances`

```sml
val dtRegressorImportances : dt_regressor -> Tensor.f64
```

`dtRegressorImportances model` returns normalized MDI feature importances of shape `[nFeatures]`.

### <a name="val-ccppruningpathregressor"></a>`ccpPruningPathRegressor`

```sml
val ccpPruningPathRegressor : {criterion : reg_criterion, config : tree_config}
                              -> Tensor.f64 * Tensor.f64
                              -> {ccpAlphas : Tensor.f64, impurities : Tensor.f64}
```

`ccpPruningPathRegressor {criterion, config} (x, y)` computes Breiman's minimal cost-complexity pruning path.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty data, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ccppruningpathregressor.criterion"></a>`criterion` | `reg_criterion` |  |
| <a name="fld-ccppruningpathregressor.config"></a>`config` | `tree_config` |  |

### <a name="val-fromdtregressorspec"></a>`fromDtRegressorSpec`

```sml
val fromDtRegressorSpec : {nFeatures : int, tree : cart_tree} -> dt_regressor
```

`fromDtRegressorSpec {nFeatures, tree}` reconstructs a [`dt_regressor`](#type-dt_regressor) after validating invariants.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on cyclic indices, invalid shapes, non-finite entries, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromdtregressorspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-fromdtregressorspec.tree"></a>`tree` | `cart_tree` |  |

## Random Forest Classifier &amp; Regressor

### <a name="val-fitrfclassifier"></a>`fitRfClassifier`

```sml
val fitRfClassifier : {criterion : class_criterion, config : forest_config}
                      -> Tensor.f64 * Tensor.i64
                      -> rf_classifier
```

`fitRfClassifier {criterion, config} (x, y)` fits a Random Forest classifier with optional OOB scoring.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty data, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitrfclassifier.criterion"></a>`criterion` | `class_criterion` |  |
| <a name="fld-fitrfclassifier.config"></a>`config` | `forest_config` |  |

### <a name="val-predictrfclassifier"></a>`predictRfClassifier`

```sml
val predictRfClassifier : rf_classifier -> Tensor.f64 -> Tensor.i64
```

`predictRfClassifier model x` predicts class labels for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-predictprobarf"></a>`predictProbaRf`

```sml
val predictProbaRf : rf_classifier -> Tensor.f64 -> Tensor.f64
```

`predictProbaRf model x` predicts mean class probabilities across trees for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-rfclassifieroobscore"></a>`rfClassifierOobScore`

```sml
val rfClassifierOobScore : rf_classifier -> real option
```

`rfClassifierOobScore model` returns the out-of-bag accuracy if `oobScore` was enabled and evaluable.

### <a name="val-rfclassifierimportances"></a>`rfClassifierImportances`

```sml
val rfClassifierImportances : rf_classifier -> Tensor.f64
```

`rfClassifierImportances model` returns mean normalized MDI feature importances of shape `[nFeatures]`.

### <a name="val-rfclassifiertrees"></a>`rfClassifierTrees`

```sml
val rfClassifierTrees : rf_classifier -> {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector}
```

`rfClassifierTrees model` returns the fitted class labels, feature count, and forest trees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rfclassifiertrees.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-rfclassifiertrees.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-rfclassifiertrees.trees"></a>`trees` | `cart_tree vector` |  |

### <a name="val-fromrfclassifierspec"></a>`fromRfClassifierSpec`

```sml
val fromRfClassifierSpec : {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector, oobScore : real option}
                           -> rf_classifier
```

`fromRfClassifierSpec {classes, nFeatures, trees, oobScore}` reconstructs a validated [`rf_classifier`](#type-rf_classifier).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid trees, shapes, non-finite values, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrfclassifierspec.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-fromrfclassifierspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-fromrfclassifierspec.trees"></a>`trees` | `cart_tree vector` |  |
| <a name="fld-fromrfclassifierspec.oobscore"></a>`oobScore` | `real option` |  |

### <a name="val-fitrfregressor"></a>`fitRfRegressor`

```sml
val fitRfRegressor : {criterion : reg_criterion, config : forest_config}
                     -> Tensor.f64 * Tensor.f64
                     -> rf_regressor
```

`fitRfRegressor {criterion, config} (x, y)` fits a Random Forest regressor with optional OOB R^2 scoring.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty data, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitrfregressor.criterion"></a>`criterion` | `reg_criterion` |  |
| <a name="fld-fitrfregressor.config"></a>`config` | `forest_config` |  |

### <a name="val-predictrfregressor"></a>`predictRfRegressor`

```sml
val predictRfRegressor : rf_regressor -> Tensor.f64 -> Tensor.f64
```

`predictRfRegressor model x` predicts mean regression targets across trees for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-rfregressoroobscore"></a>`rfRegressorOobScore`

```sml
val rfRegressorOobScore : rf_regressor -> real option
```

`rfRegressorOobScore model` returns the out-of-bag R^2 score if `oobScore` was enabled and evaluable.

### <a name="val-rfregressorimportances"></a>`rfRegressorImportances`

```sml
val rfRegressorImportances : rf_regressor -> Tensor.f64
```

`rfRegressorImportances model` returns mean normalized MDI feature importances of shape `[nFeatures]`.

### <a name="val-rfregressortrees"></a>`rfRegressorTrees`

```sml
val rfRegressorTrees : rf_regressor -> {nFeatures : int, trees : cart_tree vector}
```

`rfRegressorTrees model` returns the feature count and forest trees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rfregressortrees.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-rfregressortrees.trees"></a>`trees` | `cart_tree vector` |  |

### <a name="val-fromrfregressorspec"></a>`fromRfRegressorSpec`

```sml
val fromRfRegressorSpec : {nFeatures : int, trees : cart_tree vector, oobScore : real option} -> rf_regressor
```

`fromRfRegressorSpec {nFeatures, trees, oobScore}` reconstructs a validated [`rf_regressor`](#type-rf_regressor).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid trees, shapes, non-finite values, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrfregressorspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-fromrfregressorspec.trees"></a>`trees` | `cart_tree vector` |  |
| <a name="fld-fromrfregressorspec.oobscore"></a>`oobScore` | `real option` |  |

## Extra-Trees Classifier &amp; Regressor

### <a name="val-fitetclassifier"></a>`fitEtClassifier`

```sml
val fitEtClassifier : {criterion : class_criterion, config : forest_config}
                      -> Tensor.f64 * Tensor.i64
                      -> et_classifier
```

`fitEtClassifier {criterion, config} (x, y)` fits an Extremely Randomized Trees classifier.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty data, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitetclassifier.criterion"></a>`criterion` | `class_criterion` |  |
| <a name="fld-fitetclassifier.config"></a>`config` | `forest_config` |  |

### <a name="val-predictetclassifier"></a>`predictEtClassifier`

```sml
val predictEtClassifier : et_classifier -> Tensor.f64 -> Tensor.i64
```

`predictEtClassifier model x` predicts class labels for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-predictprobaet"></a>`predictProbaEt`

```sml
val predictProbaEt : et_classifier -> Tensor.f64 -> Tensor.f64
```

`predictProbaEt model x` predicts mean class probabilities across trees for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-etclassifierimportances"></a>`etClassifierImportances`

```sml
val etClassifierImportances : et_classifier -> Tensor.f64
```

`etClassifierImportances model` returns mean normalized MDI feature importances of shape `[nFeatures]`.

### <a name="val-etclassifiertrees"></a>`etClassifierTrees`

```sml
val etClassifierTrees : et_classifier -> {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector}
```

`etClassifierTrees model` returns the fitted class labels, feature count, and forest trees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-etclassifiertrees.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-etclassifiertrees.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-etclassifiertrees.trees"></a>`trees` | `cart_tree vector` |  |

### <a name="val-frometclassifierspec"></a>`fromEtClassifierSpec`

```sml
val fromEtClassifierSpec : {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector} -> et_classifier
```

`fromEtClassifierSpec {classes, nFeatures, trees}` reconstructs a validated [`et_classifier`](#type-et_classifier).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid trees, shapes, non-finite values, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frometclassifierspec.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-frometclassifierspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-frometclassifierspec.trees"></a>`trees` | `cart_tree vector` |  |

### <a name="val-fitetregressor"></a>`fitEtRegressor`

```sml
val fitEtRegressor : {criterion : reg_criterion, config : forest_config}
                     -> Tensor.f64 * Tensor.f64
                     -> et_regressor
```

`fitEtRegressor {criterion, config} (x, y)` fits an Extremely Randomized Trees regressor.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty data, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitetregressor.criterion"></a>`criterion` | `reg_criterion` |  |
| <a name="fld-fitetregressor.config"></a>`config` | `forest_config` |  |

### <a name="val-predictetregressor"></a>`predictEtRegressor`

```sml
val predictEtRegressor : et_regressor -> Tensor.f64 -> Tensor.f64
```

`predictEtRegressor model x` predicts mean regression targets across trees for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-etregressorimportances"></a>`etRegressorImportances`

```sml
val etRegressorImportances : et_regressor -> Tensor.f64
```

`etRegressorImportances model` returns mean normalized MDI feature importances of shape `[nFeatures]`.

### <a name="val-etregressortrees"></a>`etRegressorTrees`

```sml
val etRegressorTrees : et_regressor -> {nFeatures : int, trees : cart_tree vector}
```

`etRegressorTrees model` returns the feature count and forest trees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-etregressortrees.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-etregressortrees.trees"></a>`trees` | `cart_tree vector` |  |

### <a name="val-frometregressorspec"></a>`fromEtRegressorSpec`

```sml
val fromEtRegressorSpec : {nFeatures : int, trees : cart_tree vector} -> et_regressor
```

`fromEtRegressorSpec {nFeatures, trees}` reconstructs a validated [`et_regressor`](#type-et_regressor).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid trees, shapes, non-finite values, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frometregressorspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-frometregressorspec.trees"></a>`trees` | `cart_tree vector` |  |

## AdaBoost Classifier (SAMME) &amp; Regressor (AdaBoost.R2)

### <a name="val-fitadaboostclassifier"></a>`fitAdaBoostClassifier`

```sml
val fitAdaBoostClassifier : adaboost_config -> Tensor.f64 * Tensor.i64 -> adaboost_classifier
```

`fitAdaBoostClassifier cfg (x, y)` fits a SAMME AdaBoost classifier over decision tree base learners.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty data, non-finite inputs, or shape mismatch.

### <a name="val-predictadaboostclassifier"></a>`predictAdaBoostClassifier`

```sml
val predictAdaBoostClassifier : adaboost_classifier -> Tensor.f64 -> Tensor.i64
```

`predictAdaBoostClassifier model x` predicts class labels for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-predictprobaadaboost"></a>`predictProbaAdaBoost`

```sml
val predictProbaAdaBoost : adaboost_classifier -> Tensor.f64 -> Tensor.f64
```

`predictProbaAdaBoost model x` predicts normalized SAMME class probabilities for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-adaboostclassifierinfo"></a>`adaBoostClassifierInfo`

```sml
val adaBoostClassifierInfo : adaboost_classifier
                             -> {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector, estimatorWeights : RealVector.vector}
```

`adaBoostClassifierInfo model` returns classes, feature count, weak trees, and estimator weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adaboostclassifierinfo.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-adaboostclassifierinfo.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-adaboostclassifierinfo.trees"></a>`trees` | `cart_tree vector` |  |
| <a name="fld-adaboostclassifierinfo.estimatorweights"></a>`estimatorWeights` | `RealVector.vector` |  |

### <a name="val-fromadaboostclassifierspec"></a>`fromAdaBoostClassifierSpec`

```sml
val fromAdaBoostClassifierSpec : {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector, estimatorWeights : RealVector.vector}
                                 -> adaboost_classifier
```

`fromAdaBoostClassifierSpec {classes, nFeatures, trees, estimatorWeights}` reconstructs a validated [`adaboost_classifier`](#type-adaboost_classifier).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid trees, mismatched weights, non-finite values, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromadaboostclassifierspec.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-fromadaboostclassifierspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-fromadaboostclassifierspec.trees"></a>`trees` | `cart_tree vector` |  |
| <a name="fld-fromadaboostclassifierspec.estimatorweights"></a>`estimatorWeights` | `RealVector.vector` |  |

### <a name="val-fitadaboostregressor"></a>`fitAdaBoostRegressor`

```sml
val fitAdaBoostRegressor : {nEstimators : int, learningRate : real, maxDepth : int, loss : string, seed : Word64.word}
                           -> Tensor.f64 * Tensor.f64
                           -> adaboost_regressor
```

`fitAdaBoostRegressor spec (x, y)` fits an AdaBoost.R2 regressor (`loss` in `"linear"`, `"square"`, `"exponential"`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty data, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitadaboostregressor.nestimators"></a>`nEstimators` | `int` |  |
| <a name="fld-fitadaboostregressor.learningrate"></a>`learningRate` | `real` |  |
| <a name="fld-fitadaboostregressor.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-fitadaboostregressor.loss"></a>`loss` | `string` |  |
| <a name="fld-fitadaboostregressor.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-predictadaboostregressor"></a>`predictAdaBoostRegressor`

```sml
val predictAdaBoostRegressor : adaboost_regressor -> Tensor.f64 -> Tensor.f64
```

`predictAdaBoostRegressor model x` predicts weighted-median regression targets for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-adaboostregressorinfo"></a>`adaBoostRegressorInfo`

```sml
val adaBoostRegressorInfo : adaboost_regressor
                            -> {nFeatures : int, trees : cart_tree vector, estimatorWeights : RealVector.vector}
```

`adaBoostRegressorInfo model` returns feature count, weak trees, and estimator weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adaboostregressorinfo.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-adaboostregressorinfo.trees"></a>`trees` | `cart_tree vector` |  |
| <a name="fld-adaboostregressorinfo.estimatorweights"></a>`estimatorWeights` | `RealVector.vector` |  |

### <a name="val-fromadaboostregressorspec"></a>`fromAdaBoostRegressorSpec`

```sml
val fromAdaBoostRegressorSpec : {nFeatures : int, trees : cart_tree vector, estimatorWeights : RealVector.vector}
                                -> adaboost_regressor
```

`fromAdaBoostRegressorSpec {nFeatures, trees, estimatorWeights}` reconstructs a validated [`adaboost_regressor`](#type-adaboost_regressor).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid trees, mismatched weights, non-finite values, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromadaboostregressorspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-fromadaboostregressorspec.trees"></a>`trees` | `cart_tree vector` |  |
| <a name="fld-fromadaboostregressorspec.estimatorweights"></a>`estimatorWeights` | `RealVector.vector` |  |

## MlPipe Adapters

### <a name="val-asdtclassifier"></a>`asDtClassifier`

```sml
val asDtClassifier : {criterion : class_criterion, config : tree_config} -> MlPipe.classifier_spec
```

`asDtClassifier spec` wraps `fitDtClassifier spec` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asdtclassifier.criterion"></a>`criterion` | `class_criterion` |  |
| <a name="fld-asdtclassifier.config"></a>`config` | `tree_config` |  |

### <a name="val-asdtregressor"></a>`asDtRegressor`

```sml
val asDtRegressor : {criterion : reg_criterion, config : tree_config} -> MlPipe.regressor_spec
```

`asDtRegressor spec` wraps `fitDtRegressor spec` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asdtregressor.criterion"></a>`criterion` | `reg_criterion` |  |
| <a name="fld-asdtregressor.config"></a>`config` | `tree_config` |  |

### <a name="val-asrfclassifier"></a>`asRfClassifier`

```sml
val asRfClassifier : {criterion : class_criterion, config : forest_config} -> MlPipe.classifier_spec
```

`asRfClassifier spec` wraps `fitRfClassifier spec` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asrfclassifier.criterion"></a>`criterion` | `class_criterion` |  |
| <a name="fld-asrfclassifier.config"></a>`config` | `forest_config` |  |

### <a name="val-asrfregressor"></a>`asRfRegressor`

```sml
val asRfRegressor : {criterion : reg_criterion, config : forest_config} -> MlPipe.regressor_spec
```

`asRfRegressor spec` wraps `fitRfRegressor spec` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asrfregressor.criterion"></a>`criterion` | `reg_criterion` |  |
| <a name="fld-asrfregressor.config"></a>`config` | `forest_config` |  |

### <a name="val-asetclassifier"></a>`asEtClassifier`

```sml
val asEtClassifier : {criterion : class_criterion, config : forest_config} -> MlPipe.classifier_spec
```

`asEtClassifier spec` wraps `fitEtClassifier spec` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asetclassifier.criterion"></a>`criterion` | `class_criterion` |  |
| <a name="fld-asetclassifier.config"></a>`config` | `forest_config` |  |

### <a name="val-asetregressor"></a>`asEtRegressor`

```sml
val asEtRegressor : {criterion : reg_criterion, config : forest_config} -> MlPipe.regressor_spec
```

`asEtRegressor spec` wraps `fitEtRegressor spec` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asetregressor.criterion"></a>`criterion` | `reg_criterion` |  |
| <a name="fld-asetregressor.config"></a>`config` | `forest_config` |  |

### <a name="val-asadaboostclassifier"></a>`asAdaBoostClassifier`

```sml
val asAdaBoostClassifier : adaboost_config -> MlPipe.classifier_spec
```

`asAdaBoostClassifier cfg` wraps `fitAdaBoostClassifier cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

### <a name="val-asadaboostregressor"></a>`asAdaBoostRegressor`

```sml
val asAdaBoostRegressor : {nEstimators : int, learningRate : real, maxDepth : int, loss : string, seed : Word64.word}
                          -> MlPipe.regressor_spec
```

`asAdaBoostRegressor spec` wraps `fitAdaBoostRegressor spec` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asadaboostregressor.nestimators"></a>`nEstimators` | `int` |  |
| <a name="fld-asadaboostregressor.learningrate"></a>`learningRate` | `real` |  |
| <a name="fld-asadaboostregressor.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-asadaboostregressor.loss"></a>`loss` | `string` |  |
| <a name="fld-asadaboostregressor.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_tree\_sig.sml; do not edit.</sub>
