# signature ML_HPO

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_HPO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_hpo\_sig.sml](../../../../lib/ml/ml_hpo_sig.sml) |

## Synopsis

```sml
signature ML_HPO
structure MlHpo :> ML_HPO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlHpo`](../str/MlHpo.md) | Hyperparameter optimization over [`MlPipe`](../str/MlPipe.md) specs and [`MlSelect`](../str/MlSelect.md) CV splits: grid search, random search, successive halving, and GP-surrogate Bayesian optimization with `Optimize.lbfgsBTensor` acquisition maximization. | [lib/ml/ml\_hpo.sml](../../../../lib/ml/ml_hpo.sml) |

Hyperparameter optimization over [`MlPipe`](../str/MlPipe.md) specs and [`MlSelect`](../str/MlSelect.md) CV splits:
grid search, random search, successive halving, and GP-surrogate Bayesian
optimization with [`Optimize.lbfgsBTensor`](../../math/float/sig/OPTIMIZE.md#val-lbfgsbtensor) acquisition maximization.

External equivalents: scikit-learn `GridSearchCV` / `RandomizedSearchCV` /
`HalvingGridSearchCV` / `HalvingRandomSearchCV`, scikit-optimize
`BayesSearchCV`, Optuna, Julia MLJTuning.jl.

## Contents

[Hyperparameter &amp; Search Space Types](#hyperparameter--search-space-types) &middot;
[Exhaustive Grid &amp; Random Search](#exhaustive-grid--random-search) &middot;
[Successive Halving Search](#successive-halving-search) &middot;
[Gaussian-Process Surrogate Bayesian Optimization](#gaussian-process-surrogate-bayesian-optimization)

## Interface

<pre>
signature ML_HPO =
sig
  datatype <a href="#type-param_value">param_value</a> =
      <a href="#con-paramint">ParamInt</a> of int
    | <a href="#con-paramreal">ParamReal</a> of real
    | <a href="#con-parambool">ParamBool</a> of bool
    | <a href="#con-paramstr">ParamStr</a> of string
  datatype <a href="#type-param_dist">param_dist</a> =
      <a href="#con-choice">Choice</a> of param_value list
    | <a href="#con-intrange">IntRange</a> of int * int
    | <a href="#con-uniform">Uniform</a> of real * real
    | <a href="#con-loguniform">LogUniform</a> of real * real
  type <a href="#type-param_row">param_row</a> = (string * param_value) list
  datatype <a href="#type-acquisition">acquisition</a> =
      <a href="#con-acqei">AcqEi</a>
    | <a href="#con-acqucb">AcqUcb</a> of real
    | <a href="#con-acqpi">AcqPi</a>
  type <a href="#type-cv_result_row">cv_result_row</a> = {
    <a href="#fld-cv_result_row.params">params</a> : param_row,
    <a href="#fld-cv_result_row.meanscore">meanScore</a> : real,
    <a href="#fld-cv_result_row.stdscore">stdScore</a> : real,
    <a href="#fld-cv_result_row.rank">rank</a> : int
  }
  type <a href="#type-hpo_result">hpo_result</a> = {
    <a href="#fld-hpo_result.bestparams">bestParams</a> : param_row,
    <a href="#fld-hpo_result.bestscore">bestScore</a> : real,
    <a href="#fld-hpo_result.cvresults">cvResults</a> : cv_result_row list
  }
  val <a href="#val-gridsearchclass">gridSearchClass</a> : {
    <a href="#fld-gridsearchclass.buildestimator">buildEstimator</a> : param_row -&gt; MlPipe.classifier_spec,
    <a href="#fld-gridsearchclass.paramgrid">paramGrid</a> : (string * param_value list) list,
    <a href="#fld-gridsearchclass.x">x</a> : Tensor.f64,
    <a href="#fld-gridsearchclass.y">y</a> : Tensor.i64,
    <a href="#fld-gridsearchclass.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-gridsearchclass.cv">cv</a> : MlSelect.split_indices vector,
    <a href="#fld-gridsearchclass.scorer">scorer</a> : MlMetrics.class_scorer
  } -&gt; hpo_result
  val <a href="#val-gridsearchreg">gridSearchReg</a> : {
    <a href="#fld-gridsearchreg.buildestimator">buildEstimator</a> : param_row -&gt; MlPipe.regressor_spec,
    <a href="#fld-gridsearchreg.paramgrid">paramGrid</a> : (string * param_value list) list,
    <a href="#fld-gridsearchreg.x">x</a> : Tensor.f64,
    <a href="#fld-gridsearchreg.y">y</a> : Tensor.f64,
    <a href="#fld-gridsearchreg.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-gridsearchreg.cv">cv</a> : MlSelect.split_indices vector,
    <a href="#fld-gridsearchreg.scorer">scorer</a> : MlMetrics.reg_scorer
  } -&gt; hpo_result
  val <a href="#val-randomsearchclass">randomSearchClass</a> : {
    <a href="#fld-randomsearchclass.buildestimator">buildEstimator</a> : param_row -&gt; MlPipe.classifier_spec,
    <a href="#fld-randomsearchclass.paramdists">paramDists</a> : (string * param_dist) list,
    <a href="#fld-randomsearchclass.niter">nIter</a> : int,
    <a href="#fld-randomsearchclass.x">x</a> : Tensor.f64,
    <a href="#fld-randomsearchclass.y">y</a> : Tensor.i64,
    <a href="#fld-randomsearchclass.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-randomsearchclass.cv">cv</a> : MlSelect.split_indices vector,
    <a href="#fld-randomsearchclass.scorer">scorer</a> : MlMetrics.class_scorer,
    <a href="#fld-randomsearchclass.seed">seed</a> : Word64.word
  } -&gt; hpo_result
  val <a href="#val-randomsearchreg">randomSearchReg</a> : {
    <a href="#fld-randomsearchreg.buildestimator">buildEstimator</a> : param_row -&gt; MlPipe.regressor_spec,
    <a href="#fld-randomsearchreg.paramdists">paramDists</a> : (string * param_dist) list,
    <a href="#fld-randomsearchreg.niter">nIter</a> : int,
    <a href="#fld-randomsearchreg.x">x</a> : Tensor.f64,
    <a href="#fld-randomsearchreg.y">y</a> : Tensor.f64,
    <a href="#fld-randomsearchreg.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-randomsearchreg.cv">cv</a> : MlSelect.split_indices vector,
    <a href="#fld-randomsearchreg.scorer">scorer</a> : MlMetrics.reg_scorer,
    <a href="#fld-randomsearchreg.seed">seed</a> : Word64.word
  } -&gt; hpo_result
  val <a href="#val-halvinggridsearchclass">halvingGridSearchClass</a> : {
    <a href="#fld-halvinggridsearchclass.buildestimator">buildEstimator</a> : param_row -&gt; MlPipe.classifier_spec,
    <a href="#fld-halvinggridsearchclass.paramgrid">paramGrid</a> : (string * param_value list) list,
    <a href="#fld-halvinggridsearchclass.x">x</a> : Tensor.f64,
    <a href="#fld-halvinggridsearchclass.y">y</a> : Tensor.i64,
    <a href="#fld-halvinggridsearchclass.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-halvinggridsearchclass.cv">cv</a> : MlSelect.split_indices vector,
    <a href="#fld-halvinggridsearchclass.scorer">scorer</a> : MlMetrics.class_scorer,
    <a href="#fld-halvinggridsearchclass.factor">factor</a> : real,
    <a href="#fld-halvinggridsearchclass.minresources">minResources</a> : int option,
    <a href="#fld-halvinggridsearchclass.seed">seed</a> : Word64.word
  } -&gt; hpo_result
  val <a href="#val-halvingrandomsearchclass">halvingRandomSearchClass</a> : {
    <a href="#fld-halvingrandomsearchclass.buildestimator">buildEstimator</a> : param_row -&gt; MlPipe.classifier_spec,
    <a href="#fld-halvingrandomsearchclass.paramdists">paramDists</a> : (string * param_dist) list,
    <a href="#fld-halvingrandomsearchclass.ncandidates">nCandidates</a> : int,
    <a href="#fld-halvingrandomsearchclass.x">x</a> : Tensor.f64,
    <a href="#fld-halvingrandomsearchclass.y">y</a> : Tensor.i64,
    <a href="#fld-halvingrandomsearchclass.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-halvingrandomsearchclass.cv">cv</a> : MlSelect.split_indices vector,
    <a href="#fld-halvingrandomsearchclass.scorer">scorer</a> : MlMetrics.class_scorer,
    <a href="#fld-halvingrandomsearchclass.factor">factor</a> : real,
    <a href="#fld-halvingrandomsearchclass.minresources">minResources</a> : int option,
    <a href="#fld-halvingrandomsearchclass.seed">seed</a> : Word64.word
  } -&gt; hpo_result
  val <a href="#val-halvinggridsearchreg">halvingGridSearchReg</a> : {
    <a href="#fld-halvinggridsearchreg.buildestimator">buildEstimator</a> : param_row -&gt; MlPipe.regressor_spec,
    <a href="#fld-halvinggridsearchreg.paramgrid">paramGrid</a> : (string * param_value list) list,
    <a href="#fld-halvinggridsearchreg.x">x</a> : Tensor.f64,
    <a href="#fld-halvinggridsearchreg.y">y</a> : Tensor.f64,
    <a href="#fld-halvinggridsearchreg.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-halvinggridsearchreg.cv">cv</a> : MlSelect.split_indices vector,
    <a href="#fld-halvinggridsearchreg.scorer">scorer</a> : MlMetrics.reg_scorer,
    <a href="#fld-halvinggridsearchreg.factor">factor</a> : real,
    <a href="#fld-halvinggridsearchreg.minresources">minResources</a> : int option,
    <a href="#fld-halvinggridsearchreg.seed">seed</a> : Word64.word
  } -&gt; hpo_result
  val <a href="#val-halvingrandomsearchreg">halvingRandomSearchReg</a> : {
    <a href="#fld-halvingrandomsearchreg.buildestimator">buildEstimator</a> : param_row -&gt; MlPipe.regressor_spec,
    <a href="#fld-halvingrandomsearchreg.paramdists">paramDists</a> : (string * param_dist) list,
    <a href="#fld-halvingrandomsearchreg.ncandidates">nCandidates</a> : int,
    <a href="#fld-halvingrandomsearchreg.x">x</a> : Tensor.f64,
    <a href="#fld-halvingrandomsearchreg.y">y</a> : Tensor.f64,
    <a href="#fld-halvingrandomsearchreg.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-halvingrandomsearchreg.cv">cv</a> : MlSelect.split_indices vector,
    <a href="#fld-halvingrandomsearchreg.scorer">scorer</a> : MlMetrics.reg_scorer,
    <a href="#fld-halvingrandomsearchreg.factor">factor</a> : real,
    <a href="#fld-halvingrandomsearchreg.minresources">minResources</a> : int option,
    <a href="#fld-halvingrandomsearchreg.seed">seed</a> : Word64.word
  } -&gt; hpo_result
  val <a href="#val-bayessearchclass">bayesSearchClass</a> : {
    <a href="#fld-bayessearchclass.buildestimator">buildEstimator</a> : param_row -&gt; MlPipe.classifier_spec,
    <a href="#fld-bayessearchclass.paramdists">paramDists</a> : (string * param_dist) list,
    <a href="#fld-bayessearchclass.niter">nIter</a> : int,
    <a href="#fld-bayessearchclass.ninitialpoints">nInitialPoints</a> : int,
    <a href="#fld-bayessearchclass.acq">acq</a> : acquisition,
    <a href="#fld-bayessearchclass.x">x</a> : Tensor.f64,
    <a href="#fld-bayessearchclass.y">y</a> : Tensor.i64,
    <a href="#fld-bayessearchclass.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-bayessearchclass.cv">cv</a> : MlSelect.split_indices vector,
    <a href="#fld-bayessearchclass.scorer">scorer</a> : MlMetrics.class_scorer,
    <a href="#fld-bayessearchclass.seed">seed</a> : Word64.word
  } -&gt; hpo_result
  val <a href="#val-bayessearchreg">bayesSearchReg</a> : {
    <a href="#fld-bayessearchreg.buildestimator">buildEstimator</a> : param_row -&gt; MlPipe.regressor_spec,
    <a href="#fld-bayessearchreg.paramdists">paramDists</a> : (string * param_dist) list,
    <a href="#fld-bayessearchreg.niter">nIter</a> : int,
    <a href="#fld-bayessearchreg.ninitialpoints">nInitialPoints</a> : int,
    <a href="#fld-bayessearchreg.acq">acq</a> : acquisition,
    <a href="#fld-bayessearchreg.x">x</a> : Tensor.f64,
    <a href="#fld-bayessearchreg.y">y</a> : Tensor.f64,
    <a href="#fld-bayessearchreg.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-bayessearchreg.cv">cv</a> : MlSelect.split_indices vector,
    <a href="#fld-bayessearchreg.scorer">scorer</a> : MlMetrics.reg_scorer,
    <a href="#fld-bayessearchreg.seed">seed</a> : Word64.word
  } -&gt; hpo_result
end
</pre>

## Hyperparameter &amp; Search Space Types

### <a name="type-param_value"></a>`param_value`

```sml
datatype param_value =
    ParamInt of int
  | ParamReal of real
  | ParamBool of bool
  | ParamStr of string
```

Typed scalar hyperparameter value passed to estimator builders.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-paramint"></a>`ParamInt` | `int` | Integer-valued hyperparameter. |
| <a name="con-paramreal"></a>`ParamReal` | `real` | Floating-point hyperparameter. |
| <a name="con-parambool"></a>`ParamBool` | `bool` | Boolean hyperparameter flag. |
| <a name="con-paramstr"></a>`ParamStr` | `string` | String-valued hyperparameter option. |

### <a name="type-param_dist"></a>`param_dist`

```sml
datatype param_dist =
    Choice of param_value list
  | IntRange of int * int
  | Uniform of real * real
  | LogUniform of real * real
```

Prior distribution or discrete set for a single hyperparameter.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-choice"></a>`Choice` | `param_value list` | Uniform selection from a non-empty list of values. |
| <a name="con-intrange"></a>`IntRange` | `int * int` | Uniform integer interval `[lo, hi]` inclusive. |
| <a name="con-uniform"></a>`Uniform` | `real * real` | Uniform continuous interval `[lo, hi]`. |
| <a name="con-loguniform"></a>`LogUniform` | `real * real` | Log-uniform continuous interval `[lo, hi]` with `lo > 0`. |

### <a name="type-param_row"></a>`param_row`

```sml
type param_row = (string * param_value) list
```

Concrete hyperparameter assignment associating parameter names with values.

### <a name="type-acquisition"></a>`acquisition`

```sml
datatype acquisition =
    AcqEi
  | AcqUcb of real
  | AcqPi
```

Acquisition function for GP-surrogate Bayesian hyperparameter optimization.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-acqei"></a>`AcqEi` |  | Expected Improvement over the best observed CV score. |
| <a name="con-acqucb"></a>`AcqUcb` | `real` | Upper Confidence Bound `mean + kappa * std` with `kappa >= 0`. |
| <a name="con-acqpi"></a>`AcqPi` |  | Probability of Improvement over the best observed CV score. |

### <a name="type-cv_result_row"></a>`cv_result_row`

```sml
type cv_result_row = {
  params : param_row,
  meanScore : real,
  stdScore : real,
  rank : int
}
```

Per-candidate cross-validation summary row ordered or ranked by mean score.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cv_result_row.params"></a>`params` | `param_row` |  |
| <a name="fld-cv_result_row.meanscore"></a>`meanScore` | `real` |  |
| <a name="fld-cv_result_row.stdscore"></a>`stdScore` | `real` |  |
| <a name="fld-cv_result_row.rank"></a>`rank` | `int` |  |

### <a name="type-hpo_result"></a>`hpo_result`

```sml
type hpo_result = {
  bestParams : param_row,
  bestScore : real,
  cvResults : cv_result_row list
}
```

Aggregated result of a hyperparameter search run.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hpo_result.bestparams"></a>`bestParams` | `param_row` |  |
| <a name="fld-hpo_result.bestscore"></a>`bestScore` | `real` |  |
| <a name="fld-hpo_result.cvresults"></a>`cvResults` | `cv_result_row list` |  |

## Exhaustive Grid &amp; Random Search

### <a name="val-gridsearchclass"></a>`gridSearchClass`

```sml
val gridSearchClass : {
  buildEstimator : param_row -> MlPipe.classifier_spec,
  paramGrid : (string * param_value list) list,
  x : Tensor.f64,
  y : Tensor.i64,
  sampleWeight : Tensor.f64 option,
  cv : MlSelect.split_indices vector,
  scorer : MlMetrics.class_scorer
} -> hpo_result
```

`gridSearchClass spec` exhaustively evaluates every Cartesian combination in `paramGrid` via CV.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `paramGrid`, invalid inputs, invalid `cv`, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gridsearchclass.buildestimator"></a>`buildEstimator` | `param_row -> MlPipe.classifier_spec` |  |
| <a name="fld-gridsearchclass.paramgrid"></a>`paramGrid` | `(string * param_value list) list` |  |
| <a name="fld-gridsearchclass.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-gridsearchclass.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-gridsearchclass.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-gridsearchclass.cv"></a>`cv` | `MlSelect.split_indices vector` |  |
| <a name="fld-gridsearchclass.scorer"></a>`scorer` | `MlMetrics.class_scorer` |  |

### <a name="val-gridsearchreg"></a>`gridSearchReg`

```sml
val gridSearchReg : {
  buildEstimator : param_row -> MlPipe.regressor_spec,
  paramGrid : (string * param_value list) list,
  x : Tensor.f64,
  y : Tensor.f64,
  sampleWeight : Tensor.f64 option,
  cv : MlSelect.split_indices vector,
  scorer : MlMetrics.reg_scorer
} -> hpo_result
```

`gridSearchReg spec` exhaustively evaluates every Cartesian combination in `paramGrid` for regression.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `paramGrid`, invalid inputs, invalid `cv`, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gridsearchreg.buildestimator"></a>`buildEstimator` | `param_row -> MlPipe.regressor_spec` |  |
| <a name="fld-gridsearchreg.paramgrid"></a>`paramGrid` | `(string * param_value list) list` |  |
| <a name="fld-gridsearchreg.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-gridsearchreg.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-gridsearchreg.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-gridsearchreg.cv"></a>`cv` | `MlSelect.split_indices vector` |  |
| <a name="fld-gridsearchreg.scorer"></a>`scorer` | `MlMetrics.reg_scorer` |  |

### <a name="val-randomsearchclass"></a>`randomSearchClass`

```sml
val randomSearchClass : {
  buildEstimator : param_row -> MlPipe.classifier_spec,
  paramDists : (string * param_dist) list,
  nIter : int,
  x : Tensor.f64,
  y : Tensor.i64,
  sampleWeight : Tensor.f64 option,
  cv : MlSelect.split_indices vector,
  scorer : MlMetrics.class_scorer,
  seed : Word64.word
} -> hpo_result
```

`randomSearchClass spec` samples `nIter` hyperparameter configurations from `paramDists` and scores via CV.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `paramDists`, `nIter < 1`, invalid inputs, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-randomsearchclass.buildestimator"></a>`buildEstimator` | `param_row -> MlPipe.classifier_spec` |  |
| <a name="fld-randomsearchclass.paramdists"></a>`paramDists` | `(string * param_dist) list` |  |
| <a name="fld-randomsearchclass.niter"></a>`nIter` | `int` |  |
| <a name="fld-randomsearchclass.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-randomsearchclass.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-randomsearchclass.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-randomsearchclass.cv"></a>`cv` | `MlSelect.split_indices vector` |  |
| <a name="fld-randomsearchclass.scorer"></a>`scorer` | `MlMetrics.class_scorer` |  |
| <a name="fld-randomsearchclass.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-randomsearchreg"></a>`randomSearchReg`

```sml
val randomSearchReg : {
  buildEstimator : param_row -> MlPipe.regressor_spec,
  paramDists : (string * param_dist) list,
  nIter : int,
  x : Tensor.f64,
  y : Tensor.f64,
  sampleWeight : Tensor.f64 option,
  cv : MlSelect.split_indices vector,
  scorer : MlMetrics.reg_scorer,
  seed : Word64.word
} -> hpo_result
```

`randomSearchReg spec` samples `nIter` hyperparameter configurations from `paramDists` for regression CV.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `paramDists`, `nIter < 1`, invalid inputs, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-randomsearchreg.buildestimator"></a>`buildEstimator` | `param_row -> MlPipe.regressor_spec` |  |
| <a name="fld-randomsearchreg.paramdists"></a>`paramDists` | `(string * param_dist) list` |  |
| <a name="fld-randomsearchreg.niter"></a>`nIter` | `int` |  |
| <a name="fld-randomsearchreg.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-randomsearchreg.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-randomsearchreg.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-randomsearchreg.cv"></a>`cv` | `MlSelect.split_indices vector` |  |
| <a name="fld-randomsearchreg.scorer"></a>`scorer` | `MlMetrics.reg_scorer` |  |
| <a name="fld-randomsearchreg.seed"></a>`seed` | `Word64.word` |  |

## Successive Halving Search

### <a name="val-halvinggridsearchclass"></a>`halvingGridSearchClass`

```sml
val halvingGridSearchClass : {
  buildEstimator : param_row -> MlPipe.classifier_spec,
  paramGrid : (string * param_value list) list,
  x : Tensor.f64,
  y : Tensor.i64,
  sampleWeight : Tensor.f64 option,
  cv : MlSelect.split_indices vector,
  scorer : MlMetrics.class_scorer,
  factor : real,
  minResources : int option,
  seed : Word64.word
} -> hpo_result
```

`halvingGridSearchClass spec` runs multi-fidelity successive halving over `paramGrid` for classification.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `paramGrid`, `factor <= 1.0`, `minResources`, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halvinggridsearchclass.buildestimator"></a>`buildEstimator` | `param_row -> MlPipe.classifier_spec` |  |
| <a name="fld-halvinggridsearchclass.paramgrid"></a>`paramGrid` | `(string * param_value list) list` |  |
| <a name="fld-halvinggridsearchclass.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-halvinggridsearchclass.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-halvinggridsearchclass.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-halvinggridsearchclass.cv"></a>`cv` | `MlSelect.split_indices vector` |  |
| <a name="fld-halvinggridsearchclass.scorer"></a>`scorer` | `MlMetrics.class_scorer` |  |
| <a name="fld-halvinggridsearchclass.factor"></a>`factor` | `real` |  |
| <a name="fld-halvinggridsearchclass.minresources"></a>`minResources` | `int option` |  |
| <a name="fld-halvinggridsearchclass.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-halvingrandomsearchclass"></a>`halvingRandomSearchClass`

```sml
val halvingRandomSearchClass : {
  buildEstimator : param_row -> MlPipe.classifier_spec,
  paramDists : (string * param_dist) list,
  nCandidates : int,
  x : Tensor.f64,
  y : Tensor.i64,
  sampleWeight : Tensor.f64 option,
  cv : MlSelect.split_indices vector,
  scorer : MlMetrics.class_scorer,
  factor : real,
  minResources : int option,
  seed : Word64.word
} -> hpo_result
```

`halvingRandomSearchClass spec` runs successive halving over `nCandidates` sampled from `paramDists`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `paramDists`, `nCandidates < 1`, `factor <= 1.0`, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halvingrandomsearchclass.buildestimator"></a>`buildEstimator` | `param_row -> MlPipe.classifier_spec` |  |
| <a name="fld-halvingrandomsearchclass.paramdists"></a>`paramDists` | `(string * param_dist) list` |  |
| <a name="fld-halvingrandomsearchclass.ncandidates"></a>`nCandidates` | `int` |  |
| <a name="fld-halvingrandomsearchclass.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-halvingrandomsearchclass.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-halvingrandomsearchclass.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-halvingrandomsearchclass.cv"></a>`cv` | `MlSelect.split_indices vector` |  |
| <a name="fld-halvingrandomsearchclass.scorer"></a>`scorer` | `MlMetrics.class_scorer` |  |
| <a name="fld-halvingrandomsearchclass.factor"></a>`factor` | `real` |  |
| <a name="fld-halvingrandomsearchclass.minresources"></a>`minResources` | `int option` |  |
| <a name="fld-halvingrandomsearchclass.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-halvinggridsearchreg"></a>`halvingGridSearchReg`

```sml
val halvingGridSearchReg : {
  buildEstimator : param_row -> MlPipe.regressor_spec,
  paramGrid : (string * param_value list) list,
  x : Tensor.f64,
  y : Tensor.f64,
  sampleWeight : Tensor.f64 option,
  cv : MlSelect.split_indices vector,
  scorer : MlMetrics.reg_scorer,
  factor : real,
  minResources : int option,
  seed : Word64.word
} -> hpo_result
```

`halvingGridSearchReg spec` runs multi-fidelity successive halving over `paramGrid` for regression.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `paramGrid`, `factor <= 1.0`, `minResources`, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halvinggridsearchreg.buildestimator"></a>`buildEstimator` | `param_row -> MlPipe.regressor_spec` |  |
| <a name="fld-halvinggridsearchreg.paramgrid"></a>`paramGrid` | `(string * param_value list) list` |  |
| <a name="fld-halvinggridsearchreg.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-halvinggridsearchreg.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-halvinggridsearchreg.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-halvinggridsearchreg.cv"></a>`cv` | `MlSelect.split_indices vector` |  |
| <a name="fld-halvinggridsearchreg.scorer"></a>`scorer` | `MlMetrics.reg_scorer` |  |
| <a name="fld-halvinggridsearchreg.factor"></a>`factor` | `real` |  |
| <a name="fld-halvinggridsearchreg.minresources"></a>`minResources` | `int option` |  |
| <a name="fld-halvinggridsearchreg.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-halvingrandomsearchreg"></a>`halvingRandomSearchReg`

```sml
val halvingRandomSearchReg : {
  buildEstimator : param_row -> MlPipe.regressor_spec,
  paramDists : (string * param_dist) list,
  nCandidates : int,
  x : Tensor.f64,
  y : Tensor.f64,
  sampleWeight : Tensor.f64 option,
  cv : MlSelect.split_indices vector,
  scorer : MlMetrics.reg_scorer,
  factor : real,
  minResources : int option,
  seed : Word64.word
} -> hpo_result
```

`halvingRandomSearchReg spec` runs successive halving over `nCandidates` sampled from `paramDists` for regression.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `paramDists`, `nCandidates < 1`, `factor <= 1.0`, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halvingrandomsearchreg.buildestimator"></a>`buildEstimator` | `param_row -> MlPipe.regressor_spec` |  |
| <a name="fld-halvingrandomsearchreg.paramdists"></a>`paramDists` | `(string * param_dist) list` |  |
| <a name="fld-halvingrandomsearchreg.ncandidates"></a>`nCandidates` | `int` |  |
| <a name="fld-halvingrandomsearchreg.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-halvingrandomsearchreg.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-halvingrandomsearchreg.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-halvingrandomsearchreg.cv"></a>`cv` | `MlSelect.split_indices vector` |  |
| <a name="fld-halvingrandomsearchreg.scorer"></a>`scorer` | `MlMetrics.reg_scorer` |  |
| <a name="fld-halvingrandomsearchreg.factor"></a>`factor` | `real` |  |
| <a name="fld-halvingrandomsearchreg.minresources"></a>`minResources` | `int option` |  |
| <a name="fld-halvingrandomsearchreg.seed"></a>`seed` | `Word64.word` |  |

## Gaussian-Process Surrogate Bayesian Optimization

### <a name="val-bayessearchclass"></a>`bayesSearchClass`

```sml
val bayesSearchClass : {
  buildEstimator : param_row -> MlPipe.classifier_spec,
  paramDists : (string * param_dist) list,
  nIter : int,
  nInitialPoints : int,
  acq : acquisition,
  x : Tensor.f64,
  y : Tensor.i64,
  sampleWeight : Tensor.f64 option,
  cv : MlSelect.split_indices vector,
  scorer : MlMetrics.class_scorer,
  seed : Word64.word
} -> hpo_result
```

`bayesSearchClass spec` optimizes classification hyperparameters using a Matern-5/2 ARD GP surrogate.

Encodes parameters in `[0, 1]^d` and maximizes `acq` via Sobol/random candidates and [`Optimize.lbfgsBTensor`](../../math/float/sig/OPTIMIZE.md#val-lbfgsbtensor).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `paramDists`, `nIter < 1`, `nInitialPoints < 1`, negative UCB `kappa`, or fit failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bayessearchclass.buildestimator"></a>`buildEstimator` | `param_row -> MlPipe.classifier_spec` |  |
| <a name="fld-bayessearchclass.paramdists"></a>`paramDists` | `(string * param_dist) list` |  |
| <a name="fld-bayessearchclass.niter"></a>`nIter` | `int` |  |
| <a name="fld-bayessearchclass.ninitialpoints"></a>`nInitialPoints` | `int` |  |
| <a name="fld-bayessearchclass.acq"></a>`acq` | `acquisition` |  |
| <a name="fld-bayessearchclass.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-bayessearchclass.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-bayessearchclass.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-bayessearchclass.cv"></a>`cv` | `MlSelect.split_indices vector` |  |
| <a name="fld-bayessearchclass.scorer"></a>`scorer` | `MlMetrics.class_scorer` |  |
| <a name="fld-bayessearchclass.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-bayessearchreg"></a>`bayesSearchReg`

```sml
val bayesSearchReg : {
  buildEstimator : param_row -> MlPipe.regressor_spec,
  paramDists : (string * param_dist) list,
  nIter : int,
  nInitialPoints : int,
  acq : acquisition,
  x : Tensor.f64,
  y : Tensor.f64,
  sampleWeight : Tensor.f64 option,
  cv : MlSelect.split_indices vector,
  scorer : MlMetrics.reg_scorer,
  seed : Word64.word
} -> hpo_result
```

`bayesSearchReg spec` optimizes regression hyperparameters using a Matern-5/2 ARD GP surrogate.

Encodes parameters in `[0, 1]^d` and maximizes `acq` via Sobol/random candidates and [`Optimize.lbfgsBTensor`](../../math/float/sig/OPTIMIZE.md#val-lbfgsbtensor).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `paramDists`, `nIter < 1`, `nInitialPoints < 1`, negative UCB `kappa`, or fit failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bayessearchreg.buildestimator"></a>`buildEstimator` | `param_row -> MlPipe.regressor_spec` |  |
| <a name="fld-bayessearchreg.paramdists"></a>`paramDists` | `(string * param_dist) list` |  |
| <a name="fld-bayessearchreg.niter"></a>`nIter` | `int` |  |
| <a name="fld-bayessearchreg.ninitialpoints"></a>`nInitialPoints` | `int` |  |
| <a name="fld-bayessearchreg.acq"></a>`acq` | `acquisition` |  |
| <a name="fld-bayessearchreg.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-bayessearchreg.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-bayessearchreg.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-bayessearchreg.cv"></a>`cv` | `MlSelect.split_indices vector` |  |
| <a name="fld-bayessearchreg.scorer"></a>`scorer` | `MlMetrics.reg_scorer` |  |
| <a name="fld-bayessearchreg.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_hpo\_sig.sml; do not edit.</sub>
