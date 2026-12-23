# signature LLM_KV_CACHE

[Quantized GGUF &amp; LLM Inference](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **LLM_KV_CACHE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/nn/llm/llm\_kv\_cache\_sig.sml](../../../../lib/nn/llm/llm_kv_cache_sig.sml) |

## Synopsis

```sml
signature LLM_KV_CACHE
structure LlmKvCache :> LLM_KV_CACHE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LlmKvCache`](../str/LlmKvCache.md) | Per-layer key/value attention cache supporting FP32, FP16, and Q8\_0 storage with copy-on-write prefix rollback and sliding-window eviction. | [lib/nn/llm/llm\_kv\_cache.sml](../../../../lib/nn/llm/llm_kv_cache.sml) |

Per-layer key/value attention cache supporting FP32, FP16, and Q8\_0
storage with copy-on-write prefix rollback and sliding-window eviction.

External equivalents: llama.cpp `llama_kv_cache`, HuggingFace `DynamicCache` /
`QuantizedCache`.

## Interface

<pre>
signature LLM_KV_CACHE =
sig
  datatype <a href="#type-kv_dtype">kv_dtype</a> =
      <a href="#con-kvf32">KvF32</a>
    | <a href="#con-kvf16">KvF16</a>
    | <a href="#con-kvq8_0">KvQ8_0</a>
  type <a href="#type-t">t</a>
  val <a href="#val-create">create</a> : {
    <a href="#fld-create.numlayers">numLayers</a> : int,
    <a href="#fld-create.numkvheads">numKvHeads</a> : int,
    <a href="#fld-create.headdim">headDim</a> : int,
    <a href="#fld-create.maxseqlen">maxSeqLen</a> : int,
    <a href="#fld-create.kvdtype">kvDtype</a> : kv_dtype
  } -&gt; t
  val <a href="#val-seqlen">seqLen</a> : t -&gt; int
  val <a href="#val-maxseqlen">maxSeqLen</a> : t -&gt; int
  val <a href="#val-kvdtype">kvDtype</a> : t -&gt; kv_dtype
  val <a href="#val-numlayers">numLayers</a> : t -&gt; int
  val <a href="#val-numkvheads">numKvHeads</a> : t -&gt; int
  val <a href="#val-headdim">headDim</a> : t -&gt; int
  val <a href="#val-append">append</a> : int -&gt; Tensor.f32 * Tensor.f32 -&gt; t -&gt; t
  val <a href="#val-getlayer">getLayer</a> : int -&gt; t -&gt; Tensor.f32 * Tensor.f32
  val <a href="#val-truncateto">truncateTo</a> : int -&gt; t -&gt; t
  val <a href="#val-slidewindow">slideWindow</a> : int -&gt; t -&gt; t
  val <a href="#val-reset">reset</a> : t -&gt; t
end
</pre>

### <a name="type-kv_dtype"></a>`kv_dtype`

```sml
datatype kv_dtype =
    KvF32
  | KvF16
  | KvQ8_0
```

Storage precision for cached key and value tensors.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kvf32"></a>`KvF32` |  | 32-bit IEEE binary32 storage. |
| <a name="con-kvf16"></a>`KvF16` |  | 16-bit IEEE binary16 storage (2x memory reduction). |
| <a name="con-kvq8_0"></a>`KvQ8_0` |  | 8-bit block-quantized storage (up to 4x memory reduction). |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable per-layer KV cache handle with copy-on-write prefix branching.

### <a name="val-create"></a>`create`

```sml
val create : {
  numLayers : int,
  numKvHeads : int,
  headDim : int,
  maxSeqLen : int,
  kvDtype : kv_dtype
} -> t
```

`create opts` allocates an empty KV cache for [`numLayers`](#val-numlayers) layers up to [`maxSeqLen`](#val-maxseqlen).

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument` on non-positive dimensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-create.numlayers"></a>`numLayers` | `int` |  |
| <a name="fld-create.numkvheads"></a>`numKvHeads` | `int` |  |
| <a name="fld-create.headdim"></a>`headDim` | `int` |  |
| <a name="fld-create.maxseqlen"></a>`maxSeqLen` | `int` |  |
| <a name="fld-create.kvdtype"></a>`kvDtype` | `kv_dtype` |  |

### <a name="val-seqlen"></a>`seqLen`

```sml
val seqLen : t -> int
```

`seqLen cache` returns the current number of cached token positions.

### <a name="val-maxseqlen"></a>`maxSeqLen`

```sml
val maxSeqLen : t -> int
```

`maxSeqLen cache` returns the maximum capacity in tokens of `cache`.

### <a name="val-kvdtype"></a>`kvDtype`

```sml
val kvDtype : t -> kv_dtype
```

`kvDtype cache` returns the storage dtype of `cache`.

### <a name="val-numlayers"></a>`numLayers`

```sml
val numLayers : t -> int
```

`numLayers cache` returns the number of transformer layers in `cache`.

### <a name="val-numkvheads"></a>`numKvHeads`

```sml
val numKvHeads : t -> int
```

`numKvHeads cache` returns the number of cached KV heads per layer.

### <a name="val-headdim"></a>`headDim`

```sml
val headDim : t -> int
```

`headDim cache` returns the head dimension of `cache`.

### <a name="val-append"></a>`append`

```sml
val append : int -> Tensor.f32 * Tensor.f32 -> t -> t
```

`append layerIdx (k, v) cache` appends `[numKvHeads, newTokens, headDim]` tensors to `layerIdx`.

Note: [`seqLen`](#val-seqlen) advances once `layerIdx = numLayers cache - 1` is appended,
or call `advance newTokens cache` explicitly after updating layers.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument`, `ShapeMismatch`, or `LimitExceeded`.

### <a name="val-getlayer"></a>`getLayer`

```sml
val getLayer : int -> t -> Tensor.f32 * Tensor.f32
```

`getLayer layerIdx cache` returns `[numKvHeads, seqLen, headDim]` `(k, v)` tensors for `layerIdx`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument` if `layerIdx` is out of range.

### <a name="val-truncateto"></a>`truncateTo`

```sml
val truncateTo : int -> t -> t
```

`truncateTo newLen cache` rewinds `cache` length to `newLen` for prefix rollback.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument` if `newLen < 0` or `newLen > seqLen cache`.

### <a name="val-slidewindow"></a>`slideWindow`

```sml
val slideWindow : int -> t -> t
```

`slideWindow keepLen cache` retains only the most recent `keepLen` token positions.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument` if `keepLen < 0`.

### <a name="val-reset"></a>`reset`

```sml
val reset : t -> t
```

`reset cache` clears all cached positions back to length `0`.

---

<sub>Generated by runedoc from lib/nn/llm/llm\_kv\_cache\_sig.sml; do not edit.</sub>
