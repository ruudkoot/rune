# structure MlHpo

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlHpo**

|  |  |
| --- | --- |
| Signature | [`ML_HPO`](../sig/ML_HPO.md) |
| Status | required |
| Members | 16 |
| Tests | not listed |
| Source | [lib/ml/ml\_hpo.sml](../../../../lib/ml/ml_hpo.sml) |

## Synopsis

```sml
structure MlHpo :> ML_HPO
```

Hyperparameter optimization over [`MlPipe`](../str/MlPipe.md) specs and [`MlSelect`](../str/MlSelect.md) CV splits:
grid search, random search, successive halving, and GP-surrogate Bayesian
optimization with [`Optimize.lbfgsBTensor`](../../math/float/sig/OPTIMIZE.md#val-lbfgsbtensor) acquisition maximization.

## Members

What each means is on [`ML_HPO`](../sig/ML_HPO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`acquisition`](../sig/ML_HPO.md#type-acquisition) | `AcqEi` &#124; `AcqUcb` &#124; `AcqPi` |
| type | [`cv_result_row`](../sig/ML_HPO.md#type-cv_result_row) | `{meanScore : real, params : param_row, rank : int, stdScore : real}` |
| type | [`hpo_result`](../sig/ML_HPO.md#type-hpo_result) | `{bestParams : param_row, bestScore : real, cvResults : cv_result_row list}` |
| datatype | [`param_dist`](../sig/ML_HPO.md#type-param_dist) | `Choice` &#124; `IntRange` &#124; `Uniform` &#124; `LogUniform` |
| type | [`param_row`](../sig/ML_HPO.md#type-param_row) | `(string * param_value) list` |
| datatype | [`param_value`](../sig/ML_HPO.md#type-param_value) | `ParamInt` &#124; `ParamReal` &#124; `ParamBool` &#124; `ParamStr` |
| val | [`bayesSearchClass`](../sig/ML_HPO.md#val-bayessearchclass) | `{acq : acquisition, buildEstimator : param_row -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, cv : {test : Int64.int Tensor.t, train : Int64.int Tensor.t} vector, nInitialPoints : int, nIter : int, paramDists : (string * param_dist) list, sampleWeight : real Tensor.t option, scorer : {name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}, seed : Word64.word, x : real Tensor.t, y : Int64.int Tensor.t} -> hpo_result` |
| val | [`bayesSearchReg`](../sig/ML_HPO.md#val-bayessearchreg) | `{acq : acquisition, buildEstimator : param_row -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, cv : {test : Int64.int Tensor.t, train : Int64.int Tensor.t} vector, nInitialPoints : int, nIter : int, paramDists : (string * param_dist) list, sampleWeight : real Tensor.t option, scorer : {name : string, score : {yPred : real Tensor.t, yTrue : real Tensor.t} -> real}, seed : Word64.word, x : real Tensor.t, y : real Tensor.t} -> hpo_result` |
| val | [`gridSearchClass`](../sig/ML_HPO.md#val-gridsearchclass) | `{buildEstimator : param_row -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, cv : {test : Int64.int Tensor.t, train : Int64.int Tensor.t} vector, paramGrid : (string * param_value list) list, sampleWeight : real Tensor.t option, scorer : {name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}, x : real Tensor.t, y : Int64.int Tensor.t} -> hpo_result` |
| val | [`gridSearchReg`](../sig/ML_HPO.md#val-gridsearchreg) | `{buildEstimator : param_row -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, cv : {test : Int64.int Tensor.t, train : Int64.int Tensor.t} vector, paramGrid : (string * param_value list) list, sampleWeight : real Tensor.t option, scorer : {name : string, score : {yPred : real Tensor.t, yTrue : real Tensor.t} -> real}, x : real Tensor.t, y : real Tensor.t} -> hpo_result` |
| val | [`halvingGridSearchClass`](../sig/ML_HPO.md#val-halvinggridsearchclass) | `{buildEstimator : param_row -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, cv : {test : Int64.int Tensor.t, train : Int64.int Tensor.t} vector, factor : real, minResources : int option, paramGrid : (string * param_value list) list, sampleWeight : real Tensor.t option, scorer : {name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}, seed : Word64.word, x : real Tensor.t, y : Int64.int Tensor.t} -> hpo_result` |
| val | [`halvingGridSearchReg`](../sig/ML_HPO.md#val-halvinggridsearchreg) | `{buildEstimator : param_row -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, cv : {test : Int64.int Tensor.t, train : Int64.int Tensor.t} vector, factor : real, minResources : int option, paramGrid : (string * param_value list) list, sampleWeight : real Tensor.t option, scorer : {name : string, score : {yPred : real Tensor.t, yTrue : real Tensor.t} -> real}, seed : Word64.word, x : real Tensor.t, y : real Tensor.t} -> hpo_result` |
| val | [`halvingRandomSearchClass`](../sig/ML_HPO.md#val-halvingrandomsearchclass) | `{buildEstimator : param_row -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, cv : {test : Int64.int Tensor.t, train : Int64.int Tensor.t} vector, factor : real, minResources : int option, nCandidates : int, paramDists : (string * param_dist) list, sampleWeight : real Tensor.t option, scorer : {name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}, seed : Word64.word, x : real Tensor.t, y : Int64.int Tensor.t} -> hpo_result` |
| val | [`halvingRandomSearchReg`](../sig/ML_HPO.md#val-halvingrandomsearchreg) | `{buildEstimator : param_row -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, cv : {test : Int64.int Tensor.t, train : Int64.int Tensor.t} vector, factor : real, minResources : int option, nCandidates : int, paramDists : (string * param_dist) list, sampleWeight : real Tensor.t option, scorer : {name : string, score : {yPred : real Tensor.t, yTrue : real Tensor.t} -> real}, seed : Word64.word, x : real Tensor.t, y : real Tensor.t} -> hpo_result` |
| val | [`randomSearchClass`](../sig/ML_HPO.md#val-randomsearchclass) | `{buildEstimator : param_row -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, cv : {test : Int64.int Tensor.t, train : Int64.int Tensor.t} vector, nIter : int, paramDists : (string * param_dist) list, sampleWeight : real Tensor.t option, scorer : {name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}, seed : Word64.word, x : real Tensor.t, y : Int64.int Tensor.t} -> hpo_result` |
| val | [`randomSearchReg`](../sig/ML_HPO.md#val-randomsearchreg) | `{buildEstimator : param_row -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, cv : {test : Int64.int Tensor.t, train : Int64.int Tensor.t} vector, nIter : int, paramDists : (string * param_dist) list, sampleWeight : real Tensor.t option, scorer : {name : string, score : {yPred : real Tensor.t, yTrue : real Tensor.t} -> real}, seed : Word64.word, x : real Tensor.t, y : real Tensor.t} -> hpo_result` |

---

<sub>Generated by runedoc from lib/ml/ml\_hpo.sml; do not edit.</sub>
