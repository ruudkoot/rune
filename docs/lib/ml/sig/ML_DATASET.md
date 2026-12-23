# signature ML_DATASET

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_DATASET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_dataset\_sig.sml](../../../../lib/ml/ml_dataset_sig.sml) |

## Synopsis

```sml
signature ML_DATASET
structure MlDataset :> ML_DATASET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlDataset`](../str/MlDataset.md) | Embedded public-domain benchmark datasets ([`loadIris`](#val-loadiris), [`loadWine`](#val-loadwine)) and deterministic synthetic generators for classification, regression, manifold learning, and low-rank decomposition. | [lib/ml/ml\_dataset.sml](../../../../lib/ml/ml_dataset.sml) |

Embedded public-domain benchmark datasets ([`loadIris`](#val-loadiris), [`loadWine`](#val-loadwine)) and
deterministic synthetic generators for classification, regression, manifold
learning, and low-rank decomposition.

## Interface

<pre>
signature ML_DATASET =
sig
  type <a href="#type-class_dataset">class_dataset</a> = {
    <a href="#fld-class_dataset.x">x</a> : Tensor.f64,
    <a href="#fld-class_dataset.y">y</a> : Tensor.i64,
    <a href="#fld-class_dataset.featurenames">featureNames</a> : string vector,
    <a href="#fld-class_dataset.targetnames">targetNames</a> : string vector
  }
  type <a href="#type-reg_dataset">reg_dataset</a> = {
    <a href="#fld-reg_dataset.x">x</a> : Tensor.f64,
    <a href="#fld-reg_dataset.y">y</a> : Tensor.f64,
    <a href="#fld-reg_dataset.featurenames">featureNames</a> : string vector
  }
  val <a href="#val-loadiris">loadIris</a> : unit -&gt; class_dataset
  val <a href="#val-loadwine">loadWine</a> : unit -&gt; class_dataset
  val <a href="#val-makeblobs">makeBlobs</a> : {<a href="#fld-makeblobs.nsamples">nSamples</a> : int, <a href="#fld-makeblobs.nfeatures">nFeatures</a> : int, <a href="#fld-makeblobs.centers">centers</a> : int, <a href="#fld-makeblobs.clusterstd">clusterStd</a> : real, <a href="#fld-makeblobs.seed">seed</a> : Word64.word}
                  -&gt; {x : Tensor.f64, y : Tensor.i64, centers : Tensor.f64}
  val <a href="#val-makemoons">makeMoons</a> : {<a href="#fld-makemoons.nsamples">nSamples</a> : int, <a href="#fld-makemoons.noise">noise</a> : real, <a href="#fld-makemoons.shuffle">shuffle</a> : bool, <a href="#fld-makemoons.seed">seed</a> : Word64.word}
                  -&gt; {x : Tensor.f64, y : Tensor.i64}
  val <a href="#val-makecircles">makeCircles</a> : {<a href="#fld-makecircles.nsamples">nSamples</a> : int, <a href="#fld-makecircles.noise">noise</a> : real, <a href="#fld-makecircles.factor">factor</a> : real, <a href="#fld-makecircles.shuffle">shuffle</a> : bool, <a href="#fld-makecircles.seed">seed</a> : Word64.word}
                    -&gt; {x : Tensor.f64, y : Tensor.i64}
  val <a href="#val-makeclassification">makeClassification</a> : {
    <a href="#fld-makeclassification.nsamples">nSamples</a> : int, <a href="#fld-makeclassification.nfeatures">nFeatures</a> : int, <a href="#fld-makeclassification.ninformative">nInformative</a> : int, <a href="#fld-makeclassification.nredundant">nRedundant</a> : int,
    <a href="#fld-makeclassification.nclasses">nClasses</a> : int, <a href="#fld-makeclassification.classsep">classSep</a> : real, <a href="#fld-makeclassification.flipy">flipY</a> : real, <a href="#fld-makeclassification.seed">seed</a> : Word64.word
  } -&gt; {x : Tensor.f64, y : Tensor.i64}
  val <a href="#val-makeregression">makeRegression</a> : {
    <a href="#fld-makeregression.nsamples">nSamples</a> : int, <a href="#fld-makeregression.nfeatures">nFeatures</a> : int, <a href="#fld-makeregression.ninformative">nInformative</a> : int, <a href="#fld-makeregression.ntargets">nTargets</a> : int,
    <a href="#fld-makeregression.bias">bias</a> : real, <a href="#fld-makeregression.noise">noise</a> : real, <a href="#fld-makeregression.seed">seed</a> : Word64.word
  } -&gt; {x : Tensor.f64, y : Tensor.f64, coef : Tensor.f64}
  val <a href="#val-makefriedman1">makeFriedman1</a> : {<a href="#fld-makefriedman1.nsamples">nSamples</a> : int, <a href="#fld-makefriedman1.nfeatures">nFeatures</a> : int, <a href="#fld-makefriedman1.noise">noise</a> : real, <a href="#fld-makefriedman1.seed">seed</a> : Word64.word} -&gt; {x : Tensor.f64, y : Tensor.f64}
  val <a href="#val-makefriedman2">makeFriedman2</a> : {<a href="#fld-makefriedman2.nsamples">nSamples</a> : int, <a href="#fld-makefriedman2.noise">noise</a> : real, <a href="#fld-makefriedman2.seed">seed</a> : Word64.word} -&gt; {x : Tensor.f64, y : Tensor.f64}
  val <a href="#val-makefriedman3">makeFriedman3</a> : {<a href="#fld-makefriedman3.nsamples">nSamples</a> : int, <a href="#fld-makefriedman3.noise">noise</a> : real, <a href="#fld-makefriedman3.seed">seed</a> : Word64.word} -&gt; {x : Tensor.f64, y : Tensor.f64}
  val <a href="#val-makeswissroll">makeSwissRoll</a> : {<a href="#fld-makeswissroll.nsamples">nSamples</a> : int, <a href="#fld-makeswissroll.noise">noise</a> : real, <a href="#fld-makeswissroll.seed">seed</a> : Word64.word} -&gt; {x : Tensor.f64, t : Tensor.f64}
  val <a href="#val-makescurve">makeSCurve</a> : {<a href="#fld-makescurve.nsamples">nSamples</a> : int, <a href="#fld-makescurve.noise">noise</a> : real, <a href="#fld-makescurve.seed">seed</a> : Word64.word} -&gt; {x : Tensor.f64, t : Tensor.f64}
  val <a href="#val-makesparseuncorrelated">makeSparseUncorrelated</a> : {<a href="#fld-makesparseuncorrelated.nsamples">nSamples</a> : int, <a href="#fld-makesparseuncorrelated.nfeatures">nFeatures</a> : int, <a href="#fld-makesparseuncorrelated.seed">seed</a> : Word64.word} -&gt; {x : Tensor.f64, y : Tensor.f64}
  val <a href="#val-makelowrankmatrix">makeLowRankMatrix</a> : {<a href="#fld-makelowrankmatrix.nsamples">nSamples</a> : int, <a href="#fld-makelowrankmatrix.nfeatures">nFeatures</a> : int, <a href="#fld-makelowrankmatrix.effectiverank">effectiveRank</a> : int, <a href="#fld-makelowrankmatrix.tailstrength">tailStrength</a> : real, <a href="#fld-makelowrankmatrix.seed">seed</a> : Word64.word} -&gt; Tensor.f64
end
</pre>

### <a name="type-class_dataset"></a>`class_dataset`

```sml
type class_dataset = {
  x : Tensor.f64,
  y : Tensor.i64,
  featureNames : string vector,
  targetNames : string vector
}
```

Loaded classification dataset with features, class labels, and metadata names.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class_dataset.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-class_dataset.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-class_dataset.featurenames"></a>`featureNames` | `string vector` |  |
| <a name="fld-class_dataset.targetnames"></a>`targetNames` | `string vector` |  |

### <a name="type-reg_dataset"></a>`reg_dataset`

```sml
type reg_dataset = {
  x : Tensor.f64,
  y : Tensor.f64,
  featureNames : string vector
}
```

Loaded regression dataset with features, targets, and feature names.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reg_dataset.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-reg_dataset.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-reg_dataset.featurenames"></a>`featureNames` | `string vector` |  |

### <a name="val-loadiris"></a>`loadIris`

```sml
val loadIris : unit -> class_dataset
```

`loadIris ()` returns the 150x4 3-class UCI Iris benchmark dataset.

### <a name="val-loadwine"></a>`loadWine`

```sml
val loadWine : unit -> class_dataset
```

`loadWine ()` returns the 178x13 3-class UCI Wine benchmark dataset.

### <a name="val-makeblobs"></a>`makeBlobs`

```sml
val makeBlobs : {nSamples : int, nFeatures : int, centers : int, clusterStd : real, seed : Word64.word}
                -> {x : Tensor.f64, y : Tensor.i64, centers : Tensor.f64}
```

`makeBlobs {nSamples, nFeatures, centers, clusterStd, seed}` generates isotropic Gaussian blobs and true centroids.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid sample/feature/center counts, negative std, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeblobs.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makeblobs.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-makeblobs.centers"></a>`centers` | `int` |  |
| <a name="fld-makeblobs.clusterstd"></a>`clusterStd` | `real` |  |
| <a name="fld-makeblobs.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makemoons"></a>`makeMoons`

```sml
val makeMoons : {nSamples : int, noise : real, shuffle : bool, seed : Word64.word}
                -> {x : Tensor.f64, y : Tensor.i64}
```

`makeMoons {nSamples, noise, shuffle, seed}` generates two interleaving half-circle moons for binary classification.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-positive sample count, negative/non-finite noise, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makemoons.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makemoons.noise"></a>`noise` | `real` |  |
| <a name="fld-makemoons.shuffle"></a>`shuffle` | `bool` |  |
| <a name="fld-makemoons.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makecircles"></a>`makeCircles`

```sml
val makeCircles : {nSamples : int, noise : real, factor : real, shuffle : bool, seed : Word64.word}
                  -> {x : Tensor.f64, y : Tensor.i64}
```

`makeCircles {nSamples, noise, factor, shuffle, seed}` generates concentric inner and outer circles for binary classification.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid sample count, noise, or `factor` outside `[0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makecircles.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makecircles.noise"></a>`noise` | `real` |  |
| <a name="fld-makecircles.factor"></a>`factor` | `real` |  |
| <a name="fld-makecircles.shuffle"></a>`shuffle` | `bool` |  |
| <a name="fld-makecircles.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makeclassification"></a>`makeClassification`

```sml
val makeClassification : {
  nSamples : int, nFeatures : int, nInformative : int, nRedundant : int,
  nClasses : int, classSep : real, flipY : real, seed : Word64.word
} -> {x : Tensor.f64, y : Tensor.i64}
```

`makeClassification spec` generates a multi-class classification dataset with informative, redundant, and noise features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid feature/class/noise/flip counts or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeclassification.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makeclassification.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-makeclassification.ninformative"></a>`nInformative` | `int` |  |
| <a name="fld-makeclassification.nredundant"></a>`nRedundant` | `int` |  |
| <a name="fld-makeclassification.nclasses"></a>`nClasses` | `int` |  |
| <a name="fld-makeclassification.classsep"></a>`classSep` | `real` |  |
| <a name="fld-makeclassification.flipy"></a>`flipY` | `real` |  |
| <a name="fld-makeclassification.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makeregression"></a>`makeRegression`

```sml
val makeRegression : {
  nSamples : int, nFeatures : int, nInformative : int, nTargets : int,
  bias : real, noise : real, seed : Word64.word
} -> {x : Tensor.f64, y : Tensor.f64, coef : Tensor.f64}
```

`makeRegression spec` generates a linear regression dataset and its ground-truth coefficient matrix or vector.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid dimensions, negative noise, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeregression.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makeregression.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-makeregression.ninformative"></a>`nInformative` | `int` |  |
| <a name="fld-makeregression.ntargets"></a>`nTargets` | `int` |  |
| <a name="fld-makeregression.bias"></a>`bias` | `real` |  |
| <a name="fld-makeregression.noise"></a>`noise` | `real` |  |
| <a name="fld-makeregression.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makefriedman1"></a>`makeFriedman1`

```sml
val makeFriedman1 : {nSamples : int, nFeatures : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}
```

`makeFriedman1 {nSamples, nFeatures, noise, seed}` generates the Friedman \#1 nonlinear regression benchmark (`nFeatures >= 5`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid sample count, `nFeatures < 5`, negative noise, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makefriedman1.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makefriedman1.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-makefriedman1.noise"></a>`noise` | `real` |  |
| <a name="fld-makefriedman1.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makefriedman2"></a>`makeFriedman2`

```sml
val makeFriedman2 : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}
```

`makeFriedman2 {nSamples, noise, seed}` generates the 4-feature Friedman \#2 nonlinear regression benchmark.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-positive sample count, negative noise, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makefriedman2.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makefriedman2.noise"></a>`noise` | `real` |  |
| <a name="fld-makefriedman2.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makefriedman3"></a>`makeFriedman3`

```sml
val makeFriedman3 : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}
```

`makeFriedman3 {nSamples, noise, seed}` generates the 4-feature Friedman \#3 arctangent regression benchmark.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-positive sample count, negative noise, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makefriedman3.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makefriedman3.noise"></a>`noise` | `real` |  |
| <a name="fld-makefriedman3.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makeswissroll"></a>`makeSwissRoll`

```sml
val makeSwissRoll : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, t : Tensor.f64}
```

`makeSwissRoll {nSamples, noise, seed}` generates a 3-D Swiss roll manifold dataset and latent position `t`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-positive sample count, negative noise, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeswissroll.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makeswissroll.noise"></a>`noise` | `real` |  |
| <a name="fld-makeswissroll.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makescurve"></a>`makeSCurve`

```sml
val makeSCurve : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, t : Tensor.f64}
```

`makeSCurve {nSamples, noise, seed}` generates a 3-D S-curve manifold dataset and latent position `t`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-positive sample count, negative noise, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makescurve.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makescurve.noise"></a>`noise` | `real` |  |
| <a name="fld-makescurve.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makesparseuncorrelated"></a>`makeSparseUncorrelated`

```sml
val makeSparseUncorrelated : {nSamples : int, nFeatures : int, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}
```

`makeSparseUncorrelated {nSamples, nFeatures, seed}` generates sparse uncorrelated regression data (`nFeatures >= 4`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid sample count, `nFeatures < 4`, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makesparseuncorrelated.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makesparseuncorrelated.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-makesparseuncorrelated.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makelowrankmatrix"></a>`makeLowRankMatrix`

```sml
val makeLowRankMatrix : {nSamples : int, nFeatures : int, effectiveRank : int, tailStrength : real, seed : Word64.word} -> Tensor.f64
```

`makeLowRankMatrix {nSamples, nFeatures, effectiveRank, tailStrength, seed}` generates a matrix with decaying singular value spectrum.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid dimensions, rank, tail strength outside `[0, 1]`, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makelowrankmatrix.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makelowrankmatrix.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-makelowrankmatrix.effectiverank"></a>`effectiveRank` | `int` |  |
| <a name="fld-makelowrankmatrix.tailstrength"></a>`tailStrength` | `real` |  |
| <a name="fld-makelowrankmatrix.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_dataset\_sig.sml; do not edit.</sub>
