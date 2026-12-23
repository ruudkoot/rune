# signature NN_LOSS

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_LOSS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_loss\_sig.sml](../../../../lib/nn/nn_loss_sig.sml) |

## Synopsis

```sml
signature NN_LOSS
structure NnLoss :> NN_LOSS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnLoss`](../str/NnLoss.md) | Numerically stable neural-network loss functions (`MSE`, `L1`, `SmoothL1`, `Huber`, `BCE`, `BCEWithLogits`, `NLL`, `CrossEntropy`, `KLDiv`, `CosineEmbedding`, `TripletMargin`, `Focal`, and log-space `CTC`). | [lib/nn/nn\_loss.sml](../../../../lib/nn/nn_loss.sml) |

Numerically stable neural-network loss functions (`MSE`, `L1`, `SmoothL1`,
`Huber`, `BCE`, `BCEWithLogits`, `NLL`, `CrossEntropy`, `KLDiv`,
`CosineEmbedding`, `TripletMargin`, `Focal`, and log-space `CTC`).

External equivalents: PyTorch torch.nn.functional losses / CTCLoss,
Optax losses, JAX jax.nn.

## Contents

[Regression &amp; Binary Losses](#regression--binary-losses) &middot;
[Classification, Divergence, Metric &amp; Sequence Losses](#classification-divergence-metric--sequence-losses)

## Interface

<pre>
signature NN_LOSS =
sig
  datatype <a href="#type-reduction">reduction</a> =
      <a href="#con-mean">Mean</a>
    | <a href="#con-sum">Sum</a>
    | <a href="#con-noreduction">NoReduction</a>
  val <a href="#val-mse">mse</a> : reduction -&gt; 'a Autograd.var * 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-l1">l1</a> : reduction -&gt; 'a Autograd.var * 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-smoothl1">smoothL1</a> :
    {<a href="#fld-smoothl1.beta">beta</a> : real, <a href="#fld-smoothl1.reduction">reduction</a> : reduction}
    -&gt; 'a Autograd.var * 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-huber">huber</a> :
    {<a href="#fld-huber.delta">delta</a> : real, <a href="#fld-huber.reduction">reduction</a> : reduction}
    -&gt; 'a Autograd.var * 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-bce">bce</a> : reduction -&gt; 'a Autograd.var * 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-bcewithlogits">bceWithLogits</a> :
    {<a href="#fld-bcewithlogits.posweight">posWeight</a> : 'a Tensor.t option, <a href="#fld-bcewithlogits.reduction">reduction</a> : reduction}
    -&gt; 'a Autograd.var * 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-nll">nll</a> :
    {<a href="#fld-nll.ignoreindex">ignoreIndex</a> : int option, <a href="#fld-nll.weight">weight</a> : 'a Tensor.t option, <a href="#fld-nll.reduction">reduction</a> : reduction}
    -&gt; 'a Autograd.var * Tensor.i64 -&gt; 'a Autograd.var
  val <a href="#val-crossentropy">crossEntropy</a> :
    {<a href="#fld-crossentropy.labelsmoothing">labelSmoothing</a> : real, <a href="#fld-crossentropy.ignoreindex">ignoreIndex</a> : int option,
     <a href="#fld-crossentropy.classweights">classWeights</a> : 'a Tensor.t option, <a href="#fld-crossentropy.reduction">reduction</a> : reduction}
    -&gt; 'a Autograd.var * Tensor.i64 -&gt; 'a Autograd.var
  val <a href="#val-kldiv">klDiv</a> :
    {<a href="#fld-kldiv.logtarget">logTarget</a> : bool, <a href="#fld-kldiv.reduction">reduction</a> : reduction}
    -&gt; 'a Autograd.var * 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-cosineembedding">cosineEmbedding</a> :
    {<a href="#fld-cosineembedding.margin">margin</a> : real, <a href="#fld-cosineembedding.reduction">reduction</a> : reduction}
    -&gt; {x1 : 'a Autograd.var, x2 : 'a Autograd.var, target : 'a Tensor.t}
    -&gt; 'a Autograd.var
  val <a href="#val-tripletmargin">tripletMargin</a> :
    {<a href="#fld-tripletmargin.margin">margin</a> : real, <a href="#fld-tripletmargin.p">p</a> : real, <a href="#fld-tripletmargin.eps">eps</a> : real, <a href="#fld-tripletmargin.swap">swap</a> : bool, <a href="#fld-tripletmargin.reduction">reduction</a> : reduction}
    -&gt; {anchor : 'a Autograd.var, positive : 'a Autograd.var, negative : 'a Autograd.var}
    -&gt; 'a Autograd.var
  val <a href="#val-focal">focal</a> :
    {<a href="#fld-focal.alpha">alpha</a> : real option, <a href="#fld-focal.gamma">gamma</a> : real, <a href="#fld-focal.reduction">reduction</a> : reduction}
    -&gt; 'a Autograd.var * Tensor.i64 -&gt; 'a Autograd.var
  val <a href="#val-ctc">ctc</a> :
    {<a href="#fld-ctc.blank">blank</a> : int, <a href="#fld-ctc.zeroinfinity">zeroInfinity</a> : bool, <a href="#fld-ctc.reduction">reduction</a> : reduction}
    -&gt; {logProbs : 'a Autograd.var,
        targets : int vector list,
        inputLengths : int vector,
        targetLengths : int vector}
    -&gt; 'a Autograd.var
end
</pre>

### <a name="type-reduction"></a>`reduction`

```sml
datatype reduction =
    Mean
  | Sum
  | NoReduction
```

Reduction mode applied to per-element or per-sample losses.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mean"></a>`Mean` |  | Return the arithmetic mean of reduced elements. |
| <a name="con-sum"></a>`Sum` |  | Return the sum of reduced elements. |
| <a name="con-noreduction"></a>`NoReduction` |  | Return unreduced per-element or per-sample losses. |

## Regression &amp; Binary Losses

### <a name="val-mse"></a>`mse`

```sml
val mse : reduction -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var
```

`mse red (pred, target)` computes squared error `(pred - target)^2`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `DtypeMismatch`.

### <a name="val-l1"></a>`l1`

```sml
val l1 : reduction -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var
```

`l1 red (pred, target)` computes absolute error `|pred - target|`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `DtypeMismatch`.

### <a name="val-smoothl1"></a>`smoothL1`

```sml
val smoothL1 :
  {beta : real, reduction : reduction}
  -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var
```

`smoothL1 {beta, reduction} (pred, target)` computes quadratic-to-linear L1 loss.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument`, `ShapeMismatch`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothl1.beta"></a>`beta` | `real` |  |
| <a name="fld-smoothl1.reduction"></a>`reduction` | `reduction` |  |

### <a name="val-huber"></a>`huber`

```sml
val huber :
  {delta : real, reduction : reduction}
  -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var
```

`huber {delta, reduction} (pred, target)` computes Huber robust regression loss.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument`, `ShapeMismatch`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-huber.delta"></a>`delta` | `real` |  |
| <a name="fld-huber.reduction"></a>`reduction` | `reduction` |  |

### <a name="val-bce"></a>`bce`

```sml
val bce : reduction -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var
```

`bce red (probs, target)` computes binary cross-entropy on probabilities in `[0, 1]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `DtypeMismatch`.

### <a name="val-bcewithlogits"></a>`bceWithLogits`

```sml
val bceWithLogits :
  {posWeight : 'a Tensor.t option, reduction : reduction}
  -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var
```

`bceWithLogits {posWeight, reduction} (logits, target)` computes stable BCE from logits.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bcewithlogits.posweight"></a>`posWeight` | `'a Tensor.t option` |  |
| <a name="fld-bcewithlogits.reduction"></a>`reduction` | `reduction` |  |

## Classification, Divergence, Metric &amp; Sequence Losses

### <a name="val-nll"></a>`nll`

```sml
val nll :
  {ignoreIndex : int option, weight : 'a Tensor.t option, reduction : reduction}
  -> 'a Autograd.var * Tensor.i64 -> 'a Autograd.var
```

`nll opts (logProbs, targets)` computes negative log-likelihood over class axis `1` (or `0`).

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nll.ignoreindex"></a>`ignoreIndex` | `int option` |  |
| <a name="fld-nll.weight"></a>`weight` | `'a Tensor.t option` |  |
| <a name="fld-nll.reduction"></a>`reduction` | `reduction` |  |

### <a name="val-crossentropy"></a>`crossEntropy`

```sml
val crossEntropy :
  {labelSmoothing : real, ignoreIndex : int option,
   classWeights : 'a Tensor.t option, reduction : reduction}
  -> 'a Autograd.var * Tensor.i64 -> 'a Autograd.var
```

`crossEntropy opts (logits, targets)` computes softmax cross-entropy with label smoothing.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crossentropy.labelsmoothing"></a>`labelSmoothing` | `real` |  |
| <a name="fld-crossentropy.ignoreindex"></a>`ignoreIndex` | `int option` |  |
| <a name="fld-crossentropy.classweights"></a>`classWeights` | `'a Tensor.t option` |  |
| <a name="fld-crossentropy.reduction"></a>`reduction` | `reduction` |  |

### <a name="val-kldiv"></a>`klDiv`

```sml
val klDiv :
  {logTarget : bool, reduction : reduction}
  -> 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var
```

`klDiv {logTarget, reduction} (inputLogProbs, target)` computes KL divergence.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kldiv.logtarget"></a>`logTarget` | `bool` |  |
| <a name="fld-kldiv.reduction"></a>`reduction` | `reduction` |  |

### <a name="val-cosineembedding"></a>`cosineEmbedding`

```sml
val cosineEmbedding :
  {margin : real, reduction : reduction}
  -> {x1 : 'a Autograd.var, x2 : 'a Autograd.var, target : 'a Tensor.t}
  -> 'a Autograd.var
```

`cosineEmbedding {margin, reduction} args` computes cosine similarity embedding loss.

`target` entries must be `1.0` (similar) or `-1.0` (dissimilar).

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cosineembedding.margin"></a>`margin` | `real` |  |
| <a name="fld-cosineembedding.reduction"></a>`reduction` | `reduction` |  |

### <a name="val-tripletmargin"></a>`tripletMargin`

```sml
val tripletMargin :
  {margin : real, p : real, eps : real, swap : bool, reduction : reduction}
  -> {anchor : 'a Autograd.var, positive : 'a Autograd.var, negative : 'a Autograd.var}
  -> 'a Autograd.var
```

`tripletMargin opts args` computes `max(0, d(a, p) - d(a, n) + margin)`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tripletmargin.margin"></a>`margin` | `real` |  |
| <a name="fld-tripletmargin.p"></a>`p` | `real` |  |
| <a name="fld-tripletmargin.eps"></a>`eps` | `real` |  |
| <a name="fld-tripletmargin.swap"></a>`swap` | `bool` |  |
| <a name="fld-tripletmargin.reduction"></a>`reduction` | `reduction` |  |

### <a name="val-focal"></a>`focal`

```sml
val focal :
  {alpha : real option, gamma : real, reduction : reduction}
  -> 'a Autograd.var * Tensor.i64 -> 'a Autograd.var
```

`focal {alpha, gamma, reduction} (logits, targets)` computes Lin et al. focal loss.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-focal.alpha"></a>`alpha` | `real option` |  |
| <a name="fld-focal.gamma"></a>`gamma` | `real` |  |
| <a name="fld-focal.reduction"></a>`reduction` | `reduction` |  |

### <a name="val-ctc"></a>`ctc`

```sml
val ctc :
  {blank : int, zeroInfinity : bool, reduction : reduction}
  -> {logProbs : 'a Autograd.var,
      targets : int vector list,
      inputLengths : int vector,
      targetLengths : int vector}
  -> 'a Autograd.var
```

`ctc opts args` computes exact log-space Connectionist Temporal Classification loss.

`logProbs` has shape `[T, B, C]`. Runs forward-backward DP in log space
via [`Autograd.customVjp`](../../autograd/sig/AUTOGRAD.md#val-customvjp).

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctc.blank"></a>`blank` | `int` |  |
| <a name="fld-ctc.zeroinfinity"></a>`zeroInfinity` | `bool` |  |
| <a name="fld-ctc.reduction"></a>`reduction` | `reduction` |  |

---

<sub>Generated by runedoc from lib/nn/nn\_loss\_sig.sml; do not edit.</sub>
