# signature NN_DATA

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_DATA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_data\_sig.sml](../../../../lib/nn/nn_data_sig.sml) |

## Synopsis

```sml
signature NN_DATA
structure NnData :> NN_DATA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnData`](../str/NnData.md) | Immutable dataset abstractions ([`Dataset`](#str-dataset)) and deterministic batched iteration ([`DataLoader`](#str-dataloader)) using `Random.gen`. | [lib/nn/nn\_data.sml](../../../../lib/nn/nn_data.sml) |

Immutable dataset abstractions ([`Dataset`](#str-dataset)) and deterministic batched
iteration ([`DataLoader`](#str-dataloader)) using [`Random.gen`](../../random/sig/RANDOM.md#type-gen).

**Equivalents** PyTorch `torch.utils.data.Dataset` / [`DataLoader`](#str-dataloader),
TensorFlow `tf.data.Dataset`.

## Interface

<pre>
signature NN_DATA =
sig
  structure <a href="#str-dataset">Dataset</a> :
  sig
    type 'a <a href="#type-dataset.t">t</a>
    val <a href="#val-dataset.fromlist">fromList</a> : 'a list -&gt; 'a t
    val <a href="#val-dataset.fromvector">fromVector</a> : 'a vector -&gt; 'a t
    val <a href="#val-dataset.fromfn">fromFn</a> : int * (int -&gt; 'a) -&gt; 'a t
    val <a href="#val-dataset.length">length</a> : 'a t -&gt; int
    val <a href="#val-dataset.get">get</a> : 'a t * int -&gt; 'a
    val <a href="#val-dataset.map">map</a> : ('a -&gt; 'b) -&gt; 'a t -&gt; 'b t
    val <a href="#val-dataset.take">take</a> : int * 'a t -&gt; 'a t
    val <a href="#val-dataset.slice">slice</a> : {<a href="#fld-dataset.slice.start">start</a> : int, <a href="#fld-dataset.slice.stop">stop</a> : int} -&gt; 'a t -&gt; 'a t
  end
  structure <a href="#str-dataloader">DataLoader</a> :
  sig
    type ('a, 'b) <a href="#type-dataloader.t">t</a>
    val <a href="#val-dataloader.make">make</a> : {
      <a href="#fld-dataloader.make.dataset">dataset</a> : 'a Dataset.t,
      <a href="#fld-dataloader.make.batchsize">batchSize</a> : int,
      <a href="#fld-dataloader.make.shuffle">shuffle</a> : bool,
      <a href="#fld-dataloader.make.droplast">dropLast</a> : bool,
      <a href="#fld-dataloader.make.collate">collate</a> : 'a list -&gt; 'b
    } -&gt; ('a, 'b) t
    val <a href="#val-dataloader.numbatches">numBatches</a> : ('a, 'b) t -&gt; int
    val <a href="#val-dataloader.foldbatches">foldBatches</a> : ('b * 'acc -&gt; 'acc) -&gt; 'acc -&gt; Random.gen -&gt; ('a, 'b) t -&gt; 'acc * Random.gen
    val <a href="#val-dataloader.tolist">toList</a> : Random.gen -&gt; ('a, 'b) t -&gt; 'b list * Random.gen
    val <a href="#val-dataloader.collatetensors">collateTensors</a> : 'a Tensor.t list -&gt; 'a Tensor.t
    val <a href="#val-dataloader.collatetensorpairs">collateTensorPairs</a> : ('a Tensor.t * 'b Tensor.t) list -&gt; 'a Tensor.t * 'b Tensor.t
  end
end
</pre>

### <a name="str-dataset"></a>`Dataset`

Indexed immutable sequence of training or evaluation examples.

#### <a name="type-dataset.t"></a>`t`

```sml
type 'a t
```

Immutable dataset holding items of type `'a`.

#### <a name="val-dataset.fromlist"></a>`fromList`

```sml
val fromList : 'a list -> 'a t
```

`fromList xs` constructs a dataset from list `xs`.

#### <a name="val-dataset.fromvector"></a>`fromVector`

```sml
val fromVector : 'a vector -> 'a t
```

`fromVector v` constructs a dataset backed by vector `v`.

#### <a name="val-dataset.fromfn"></a>`fromFn`

```sml
val fromFn : int * (int -> 'a) -> 'a t
```

`fromFn (len, f)` constructs a lazy/tabulated dataset of length `len`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `len < 0`.

#### <a name="val-dataset.length"></a>`length`

```sml
val length : 'a t -> int
```

`length ds` returns the number of items in `ds`.

#### <a name="val-dataset.get"></a>`get`

```sml
val get : 'a t * int -> 'a
```

`get (ds, idx)` returns item `idx` of `ds`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `idx` is out of bounds.

#### <a name="val-dataset.map"></a>`map`

```sml
val map : ('a -> 'b) -> 'a t -> 'b t
```

`map f ds` lazily transforms every element of `ds` with `f`.

#### <a name="val-dataset.take"></a>`take`

```sml
val take : int * 'a t -> 'a t
```

`take (n, ds)` returns a dataset of the first `min(n, length ds)` items.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `n < 0`.

#### <a name="val-dataset.slice"></a>`slice`

```sml
val slice : {start : int, stop : int} -> 'a t -> 'a t
```

`slice {start, stop} ds` extracts items `[start, stop)` from `ds`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if bounds are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dataset.slice.start"></a>`start` | `int` |  |
| <a name="fld-dataset.slice.stop"></a>`stop` | `int` |  |

### <a name="str-dataloader"></a>`DataLoader`

Deterministic mini-batch loader supporting shuffling and custom collation.

#### <a name="type-dataloader.t"></a>`t`

```sml
type ('a, 'b) t
```

Configured data loader yielding batches of type `'b` from `'a Dataset.t`.

#### <a name="val-dataloader.make"></a>`make`

```sml
val make : {
  dataset : 'a Dataset.t,
  batchSize : int,
  shuffle : bool,
  dropLast : bool,
  collate : 'a list -> 'b
} -> ('a, 'b) t
```

`make cfg` creates a loader over `dataset` with `batchSize`, `shuffle`, `dropLast`, and `collate`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `batchSize <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dataloader.make.dataset"></a>`dataset` | `'a Dataset.t` |  |
| <a name="fld-dataloader.make.batchsize"></a>`batchSize` | `int` |  |
| <a name="fld-dataloader.make.shuffle"></a>`shuffle` | `bool` |  |
| <a name="fld-dataloader.make.droplast"></a>`dropLast` | `bool` |  |
| <a name="fld-dataloader.make.collate"></a>`collate` | `'a list -> 'b` |  |

#### <a name="val-dataloader.numbatches"></a>`numBatches`

```sml
val numBatches : ('a, 'b) t -> int
```

`numBatches loader` returns the number of batches yielded per epoch.

#### <a name="val-dataloader.foldbatches"></a>`foldBatches`

```sml
val foldBatches : ('b * 'acc -> 'acc) -> 'acc -> Random.gen -> ('a, 'b) t -> 'acc * Random.gen
```

`foldBatches f init rng loader` folds `f` over one epoch's batches deterministically.

#### <a name="val-dataloader.tolist"></a>`toList`

```sml
val toList : Random.gen -> ('a, 'b) t -> 'b list * Random.gen
```

`toList rng loader` materializes one epoch's batches as a list and updated [`Random.gen`](../../random/sig/RANDOM.md#type-gen).

#### <a name="val-dataloader.collatetensors"></a>`collateTensors`

```sml
val collateTensors : 'a Tensor.t list -> 'a Tensor.t
```

`collateTensors xs` stacks equal-shape tensors `xs` along leading batch axis `0`.

#### <a name="val-dataloader.collatetensorpairs"></a>`collateTensorPairs`

```sml
val collateTensorPairs : ('a Tensor.t * 'b Tensor.t) list -> 'a Tensor.t * 'b Tensor.t
```

`collateTensorPairs pairs` stacks input and target tensors separately along axis `0`.

---

<sub>Generated by runedoc from lib/nn/nn\_data\_sig.sml; do not edit.</sub>
