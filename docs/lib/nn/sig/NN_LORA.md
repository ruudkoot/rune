# signature NN_LORA

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_LORA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_lora\_sig.sml](../../../../lib/nn/nn_lora_sig.sml) |

## Synopsis

```sml
signature NN_LORA
structure NnLora :> NN_LORA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnLora`](../str/NnLora.md) | Parameter-efficient fine-tuning via Low-Rank Adaptation (`LoRA`): [`loraLinear`](#val-loralinear), adapter freezing/extraction, and lossless weight merge/unmerge. | [lib/nn/nn\_lora.sml](../../../../lib/nn/nn_lora.sml) |

Parameter-efficient fine-tuning via Low-Rank Adaptation (`LoRA`):
[`loraLinear`](#val-loralinear), adapter freezing/extraction, and lossless weight merge/unmerge.

External equivalents: HuggingFace PEFT `LoraLinear` / `merge_and_unload`,
Hu et al. (2021) LoRA.

## Interface

<pre>
signature NN_LORA =
sig
  val <a href="#val-loraapply">loraApply</a> :
    {<a href="#fld-loraapply.rank">rank</a> : int, <a href="#fld-loraapply.alpha">alpha</a> : real, <a href="#fld-loraapply.dropout">dropout</a> : real}
    -&gt; 'a ParamTree.var_tree * NnContext.t * 'a Autograd.var
    -&gt; 'a Autograd.var * NnContext.t
  val <a href="#val-loralinear">loraLinear</a> :
    {<a href="#fld-loralinear.infeatures">inFeatures</a> : int, <a href="#fld-loralinear.outfeatures">outFeatures</a> : int, <a href="#fld-loralinear.rank">rank</a> : int, <a href="#fld-loralinear.alpha">alpha</a> : real,
     <a href="#fld-loralinear.dropout">dropout</a> : real, <a href="#fld-loralinear.bias">bias</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-islorakey">isLoraKey</a> : string -&gt; bool
  val <a href="#val-trainablemask">trainableMask</a> : 'a ParamTree.t -&gt; 'a ParamTree.t
  val <a href="#val-freezebase">freezeBase</a> : 'a ParamTree.t -&gt; 'a ParamTree.t
  val <a href="#val-extractadapter">extractAdapter</a> : 'a ParamTree.t -&gt; 'a ParamTree.t
  val <a href="#val-mergeweights">mergeWeights</a> : {<a href="#fld-mergeweights.rank">rank</a> : int, <a href="#fld-mergeweights.alpha">alpha</a> : real} -&gt; 'a ParamTree.t -&gt; 'a ParamTree.t
  val <a href="#val-unmergeweights">unmergeWeights</a> : {<a href="#fld-unmergeweights.rank">rank</a> : int, <a href="#fld-unmergeweights.alpha">alpha</a> : real} -&gt; 'a ParamTree.t -&gt; 'a ParamTree.t
end
</pre>

### <a name="val-loraapply"></a>`loraApply`

```sml
val loraApply :
  {rank : int, alpha : real, dropout : real}
  -> 'a ParamTree.var_tree * NnContext.t * 'a Autograd.var
  -> 'a Autograd.var * NnContext.t
```

`loraApply opts (vt, ctx, x)` evaluates `x W^T + b + (alpha/r) * drop(x) A^T B^T`.

**Raises** [`NnError`](../str/NnError.md) with `MissingParameter`, `ShapeMismatch`, or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loraapply.rank"></a>`rank` | `int` |  |
| <a name="fld-loraapply.alpha"></a>`alpha` | `real` |  |
| <a name="fld-loraapply.dropout"></a>`dropout` | `real` |  |

### <a name="val-loralinear"></a>`loraLinear`

```sml
val loraLinear :
  {inFeatures : int, outFeatures : int, rank : int, alpha : real,
   dropout : real, bias : bool}
  -> ('a, unit) NnLayer.module
```

`loraLinear cfg` constructs a LoRA-adapted linear `('a, unit) NnLayer.module`.

Initializes `"weight"`, optional `"bias"`, `"lora_A"`, and zero `"lora_B"`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid dimensions, rank, alpha, or dropout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loralinear.infeatures"></a>`inFeatures` | `int` |  |
| <a name="fld-loralinear.outfeatures"></a>`outFeatures` | `int` |  |
| <a name="fld-loralinear.rank"></a>`rank` | `int` |  |
| <a name="fld-loralinear.alpha"></a>`alpha` | `real` |  |
| <a name="fld-loralinear.dropout"></a>`dropout` | `real` |  |
| <a name="fld-loralinear.bias"></a>`bias` | `bool` |  |

### <a name="val-islorakey"></a>`isLoraKey`

```sml
val isLoraKey : string -> bool
```

`isLoraKey key` returns `true` iff `key` names a LoRA adapter parameter (`lora_A`/`lora_B`).

### <a name="val-trainablemask"></a>`trainableMask`

```sml
val trainableMask : 'a ParamTree.t -> 'a ParamTree.t
```

`trainableMask tree` filters `tree` to retain only LoRA adapter parameters.

### <a name="val-freezebase"></a>`freezeBase`

```sml
val freezeBase : 'a ParamTree.t -> 'a ParamTree.t
```

`freezeBase grads` zeros all non-LoRA leaves in `grads`, keeping LoRA gradients intact.

### <a name="val-extractadapter"></a>`extractAdapter`

```sml
val extractAdapter : 'a ParamTree.t -> 'a ParamTree.t
```

`extractAdapter tree` returns a [`ParamTree`](../str/ParamTree.md) containing only LoRA adapter weights.

### <a name="val-mergeweights"></a>`mergeWeights`

```sml
val mergeWeights : {rank : int, alpha : real} -> 'a ParamTree.t -> 'a ParamTree.t
```

`mergeWeights {rank, alpha} tree` folds `(alpha / rank) * B @ A` into each base `"weight"`.

**Raises** [`NnError`](../str/NnError.md) with `MissingParameter`, `ShapeMismatch`, or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mergeweights.rank"></a>`rank` | `int` |  |
| <a name="fld-mergeweights.alpha"></a>`alpha` | `real` |  |

### <a name="val-unmergeweights"></a>`unmergeWeights`

```sml
val unmergeWeights : {rank : int, alpha : real} -> 'a ParamTree.t -> 'a ParamTree.t
```

`unmergeWeights {rank, alpha} tree` subtracts `(alpha / rank) * B @ A` from each `"weight"`.

**Raises** [`NnError`](../str/NnError.md) with `MissingParameter`, `ShapeMismatch`, or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unmergeweights.rank"></a>`rank` | `int` |  |
| <a name="fld-unmergeweights.alpha"></a>`alpha` | `real` |  |

---

<sub>Generated by runedoc from lib/nn/nn\_lora\_sig.sml; do not edit.</sub>
