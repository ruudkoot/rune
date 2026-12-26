# signature NN_LIMITS

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_limits\_sig.sml](../../../../lib/nn/nn_limits_sig.sml) |

## Synopsis

```sml
signature NN_LIMITS
structure NnLimits :> NN_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnLimits`](../str/NnLimits.md) | Pre-allocation resource limits and tensor size validation for `lib/nn`. | [lib/nn/nn\_limits.sml](../../../../lib/nn/nn_limits.sml) |

Pre-allocation resource limits and tensor size validation for `lib/nn`
and downstream ONNX, GGUF, tokenizer, and LLM runtimes.

**Equivalents** [`TensorLimits`](../../tensor/str/TensorLimits.md), ONNX Runtime / `llama.cpp`
deserialization bounds.

## Interface

<pre>
signature NN_LIMITS =
sig
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxprotodepth">maxProtoDepth</a> : int,
    <a href="#fld-limits.maxmetadatadepth">maxMetadataDepth</a> : int,
    <a href="#fld-limits.maxnodes">maxNodes</a> : int,
    <a href="#fld-limits.maxtensorbytes">maxTensorBytes</a> : IntInf.int,
    <a href="#fld-limits.maxheaderbytes">maxHeaderBytes</a> : int,
    <a href="#fld-limits.maxstringbytes">maxStringBytes</a> : int,
    <a href="#fld-limits.maxelements">maxElements</a> : IntInf.int,
    <a href="#fld-limits.maxentries">maxEntries</a> : int,
    <a href="#fld-limits.maxrank">maxRank</a> : int,
    <a href="#fld-limits.maxarraylen">maxArrayLen</a> : int,
    <a href="#fld-limits.maxtokens">maxTokens</a> : int,
    <a href="#fld-limits.maxmerges">maxMerges</a> : int,
    <a href="#fld-limits.maxkvseqlen">maxKvSeqLen</a> : int
  }
  type <a href="#type-t">t</a> = limits
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-default">default</a> : t
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-strict">strict</a> : t
  val <a href="#val-unlimited">unlimited</a> : t
  val <a href="#val-validate">validate</a> : t -&gt; unit
  val <a href="#val-totensorlimits">toTensorLimits</a> : limits -&gt; TensorError.limits
  val <a href="#val-validatetensorsize">validateTensorSize</a> : limits -&gt; int list -&gt; int -&gt; unit
end
</pre>

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxProtoDepth : int,
  maxMetadataDepth : int,
  maxNodes : int,
  maxTensorBytes : IntInf.int,
  maxHeaderBytes : int,
  maxStringBytes : int,
  maxElements : IntInf.int,
  maxEntries : int,
  maxRank : int,
  maxArrayLen : int,
  maxTokens : int,
  maxMerges : int,
  maxKvSeqLen : int
}
```

Resource bounds enforced before decoding graphs, weights, or vocabularies.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxprotodepth"></a>`maxProtoDepth` | `int` | Maximum protobuf message nesting depth. |
| <a name="fld-limits.maxmetadatadepth"></a>`maxMetadataDepth` | `int` | Maximum nested metadata array or JSON depth. |
| <a name="fld-limits.maxnodes"></a>`maxNodes` | `int` | Maximum graph nodes or layers. |
| <a name="fld-limits.maxtensorbytes"></a>`maxTensorBytes` | `IntInf.int` | Maximum single or total tensor byte size. |
| <a name="fld-limits.maxheaderbytes"></a>`maxHeaderBytes` | `int` | Maximum checkpoint or model header byte size. |
| <a name="fld-limits.maxstringbytes"></a>`maxStringBytes` | `int` | Maximum single string or key byte length. |
| <a name="fld-limits.maxelements"></a>`maxElements` | `IntInf.int` | Maximum element count for any single tensor. |
| <a name="fld-limits.maxentries"></a>`maxEntries` | `int` | Maximum tensor or metadata entry count. |
| <a name="fld-limits.maxrank"></a>`maxRank` | `int` | Maximum tensor rank (number of dimensions). |
| <a name="fld-limits.maxarraylen"></a>`maxArrayLen` | `int` | Maximum metadata array length. |
| <a name="fld-limits.maxtokens"></a>`maxTokens` | `int` | Maximum vocabulary token count. |
| <a name="fld-limits.maxmerges"></a>`maxMerges` | `int` | Maximum BPE merge rule count. |
| <a name="fld-limits.maxkvseqlen"></a>`maxKvSeqLen` | `int` | Maximum KV-cache sequence length. |

### <a name="type-t"></a>`t`

```sml
type t = limits
```

Canonical D12 alias for [`limits`](#type-limits).

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource bounds permitting large models while blocking bomb payloads.

### <a name="val-default"></a>`default`

```sml
val default : t
```

Canonical D12 alias for [`defaultLimits`](#val-defaultlimits).

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Conservative resource bounds suitable for untrusted inputs and capped heaps.

### <a name="val-strict"></a>`strict`

```sml
val strict : t
```

Canonical D12 alias for [`strictLimits`](#val-strictlimits).

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : t
```

Generous positive resource bounds for trusted large-scale neural-network workloads.

### <a name="val-validate"></a>`validate`

```sml
val validate : t -> unit
```

`validate lim` checks that every resource cap in `lim` is strictly positive (`> 0`).

**Raises** [`NnError.Error`](../sig/NN_ERROR.md#exn-error) with `InvalidArgument` if any cap is `<= 0`.

### <a name="val-totensorlimits"></a>`toTensorLimits`

```sml
val toTensorLimits : limits -> TensorError.limits
```

`toTensorLimits lim` converts `lim` into a [`TensorError.limits`](../../tensor/sig/TENSOR_ERROR.md#type-limits) record.

### <a name="val-validatetensorsize"></a>`validateTensorSize`

```sml
val validateTensorSize : limits -> int list -> int -> unit
```

`validateTensorSize lim shape elemBytes` checks rank, overflow, elements, and bytes.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` or `ShapeMismatch` on bad inputs,
or `LimitExceeded` when any bound in `lim` is violated.

---

<sub>Generated by runedoc from lib/nn/nn\_limits\_sig.sml; do not edit.</sub>
