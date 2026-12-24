# signature PARAM_TREE

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **PARAM_TREE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/nn/param\_tree\_sig.sml](../../../../lib/nn/param_tree_sig.sml) |

## Synopsis

```sml
signature PARAM_TREE
structure ParamTree :> PARAM_TREE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ParamTree`](../str/ParamTree.md) | Immutable hierarchical parameter trees (`'a t`) and traced variable trees (`'a var_tree`) with dot-separated PyTorch/Safetensors keys, `Autograd` differentiation, and `.npy` directory checkpointing. | [lib/nn/param\_tree.sml](../../../../lib/nn/param_tree.sml) |

Immutable hierarchical parameter trees (`'a t`) and traced variable trees
(`'a var_tree`) with dot-separated PyTorch/Safetensors keys, [`Autograd`](../../autograd/str/Autograd.md)
differentiation, and `.npy` directory checkpointing.

External equivalents: JAX PyTree, Equinox Module trees, PyTorch `state_dict`.

## Contents

[Construction &amp; Basic Queries](#construction--basic-queries) &middot;
[Hierarchical Subtrees, Merging &amp; Traversals](#hierarchical-subtrees-merging--traversals) &middot;
[Statistics, Casting &amp; Dynamic Interop](#statistics-casting--dynamic-interop) &middot;
[Traced Variable Trees &amp; Autograd Differentiation](#traced-variable-trees--autograd-differentiation) &middot;
[Native \`.npy\` Directory Checkpointing](#native-npy-directory-checkpointing)

## Interface

<pre>
signature PARAM_TREE =
sig
  type 'a <a href="#type-t">t</a>
  type 'a <a href="#type-var_tree">var_tree</a>
  val <a href="#val-empty">empty</a> : 'a t
  val <a href="#val-isempty">isEmpty</a> : 'a t -&gt; bool
  val <a href="#val-singleton">singleton</a> : string * 'a Tensor.t -&gt; 'a t
  val <a href="#val-fromlist">fromList</a> : (string * 'a Tensor.t) list -&gt; 'a t
  val <a href="#val-tolist">toList</a> : 'a t -&gt; (string * 'a Tensor.t) list
  val <a href="#val-keys">keys</a> : 'a t -&gt; string list
  val <a href="#val-size">size</a> : 'a t -&gt; int
  val <a href="#val-mem">mem</a> : 'a t * string -&gt; bool
  val <a href="#val-find">find</a> : 'a t * string -&gt; 'a Tensor.t option
  val <a href="#val-lookup">lookup</a> : 'a t * string -&gt; 'a Tensor.t
  val <a href="#val-insert">insert</a> : 'a t * string * 'a Tensor.t -&gt; 'a t
  val <a href="#val-remove">remove</a> : 'a t * string -&gt; 'a t
  val <a href="#val-prefix">prefix</a> : string -&gt; 'a t -&gt; 'a t
  val <a href="#val-subtree">subTree</a> : string -&gt; 'a t -&gt; 'a t
  val <a href="#val-merge">merge</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-mergewith">mergeWith</a> : ('a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t) -&gt; 'a t * 'a t -&gt; 'a t
  val <a href="#val-map">map</a> : ('a Tensor.t -&gt; 'b Tensor.t) -&gt; 'a t -&gt; 'b t
  val <a href="#val-mapi">mapi</a> : (string * 'a Tensor.t -&gt; 'b Tensor.t) -&gt; 'a t -&gt; 'b t
  val <a href="#val-map2">map2</a> : ('a Tensor.t * 'b Tensor.t -&gt; 'c Tensor.t) -&gt; 'a t * 'b t -&gt; 'c t
  val <a href="#val-fold">fold</a> : (string * 'a Tensor.t * 'b -&gt; 'b) -&gt; 'b -&gt; 'a t -&gt; 'b
  val <a href="#val-filter">filter</a> : (string * 'a Tensor.t -&gt; bool) -&gt; 'a t -&gt; 'a t
  val <a href="#val-numparams">numParams</a> : 'a t -&gt; IntInf.int
  val <a href="#val-totalbytes">totalBytes</a> : 'a t -&gt; IntInf.int
  val <a href="#val-globalnorm">globalNorm</a> : 'a t -&gt; real
  val <a href="#val-cast">cast</a> : 'b TensorDtype.dtype -&gt; 'a t -&gt; 'b t
  val <a href="#val-todynlist">toDynList</a> : 'a t -&gt; (string * DynTensor.t) list
  val <a href="#val-fromdynlist">fromDynList</a> : 'a TensorDtype.dtype -&gt; (string * DynTensor.t) list -&gt; 'a t
  val <a href="#val-tovartree">toVarTree</a> : Autograd.tape -&gt; 'a t -&gt; 'a var_tree
  val <a href="#val-constvartree">constVarTree</a> : 'a t -&gt; 'a var_tree
  val <a href="#val-fromvartree">fromVarTree</a> : 'a var_tree -&gt; 'a t
  val <a href="#val-varkeys">varKeys</a> : 'a var_tree -&gt; string list
  val <a href="#val-findvar">findVar</a> : 'a var_tree * string -&gt; 'a Autograd.var option
  val <a href="#val-lookupvar">lookupVar</a> : 'a var_tree * string -&gt; 'a Autograd.var
  val <a href="#val-prefixvar">prefixVar</a> : string -&gt; 'a var_tree -&gt; 'a var_tree
  val <a href="#val-subvartree">subVarTree</a> : string -&gt; 'a var_tree -&gt; 'a var_tree
  val <a href="#val-mergevar">mergeVar</a> : 'a var_tree * 'a var_tree -&gt; 'a var_tree
  val <a href="#val-mapvar">mapVar</a> : ('a Autograd.var -&gt; 'b Autograd.var) -&gt; 'a var_tree -&gt; 'b var_tree
  val <a href="#val-valueandgradtree">valueAndGradTree</a> : ('a var_tree -&gt; 'a Autograd.var) -&gt; 'a t -&gt; 'a Tensor.t * 'a t
  val <a href="#val-gradtree">gradTree</a> : ('a var_tree -&gt; 'a Autograd.var) -&gt; 'a t -&gt; 'a t
  val <a href="#val-savenpydir">saveNpyDir</a> : string -&gt; 'a t -&gt; unit
  val <a href="#val-loadnpydir">loadNpyDir</a> : 'a TensorDtype.dtype -&gt; string -&gt; 'a t
end
</pre>

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Immutable ordered map from dot-separated parameter paths to `'a Tensor.t` leaves.

### <a name="type-var_tree"></a>`var_tree`

```sml
type 'a var_tree
```

Immutable ordered map from dot-separated parameter paths to `'a Autograd.var` leaves.

## Construction &amp; Basic Queries

### <a name="val-empty"></a>`empty`

```sml
val empty : 'a t
```

Empty parameter tree.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : 'a t -> bool
```

`isEmpty tree` returns `true` iff `tree` contains no parameters.

### <a name="val-singleton"></a>`singleton`

```sml
val singleton : string * 'a Tensor.t -> 'a t
```

`singleton (key, tensor)` builds a single-entry parameter tree.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `key` is invalid.

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : (string * 'a Tensor.t) list -> 'a t
```

`fromList kvs` constructs a parameter tree from `(key, tensor)` pairs.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if any key is invalid.

### <a name="val-tolist"></a>`toList`

```sml
val toList : 'a t -> (string * 'a Tensor.t) list
```

`toList tree` returns `(key, tensor)` pairs in ascending lexicographic key order.

### <a name="val-keys"></a>`keys`

```sml
val keys : 'a t -> string list
```

`keys tree` returns all parameter keys in ascending lexicographic order.

### <a name="val-size"></a>`size`

```sml
val size : 'a t -> int
```

`size tree` returns the number of parameter leaves in `tree`.

### <a name="val-mem"></a>`mem`

```sml
val mem : 'a t * string -> bool
```

`mem (tree, key)` returns `true` iff `key` is present in `tree`.

### <a name="val-find"></a>`find`

```sml
val find : 'a t * string -> 'a Tensor.t option
```

`find (tree, key)` returns `SOME tensor` if `key` is present, else `NONE`.

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : 'a t * string -> 'a Tensor.t
```

`lookup (tree, key)` returns the tensor bound to `key`.

**Raises** [`NnError`](../str/NnError.md) with `MissingParameter` if `key` is absent.

### <a name="val-insert"></a>`insert`

```sml
val insert : 'a t * string * 'a Tensor.t -> 'a t
```

`insert (tree, key, tensor)` binds `key` to `tensor`, replacing any prior entry.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `key` is invalid.

### <a name="val-remove"></a>`remove`

```sml
val remove : 'a t * string -> 'a t
```

`remove (tree, key)` returns `tree` with `key` removed (unchanged if absent).

## Hierarchical Subtrees, Merging &amp; Traversals

### <a name="val-prefix"></a>`prefix`

```sml
val prefix : string -> 'a t -> 'a t
```

`prefix p tree` prepends `"p."` to every key in `tree` (no-op when `p = ""`).

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `p` is non-empty and invalid.

### <a name="val-subtree"></a>`subTree`

```sml
val subTree : string -> 'a t -> 'a t
```

`subTree p tree` extracts keys under `"p."` with the prefix stripped (whole tree if `p = ""`).

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `p` is non-empty and invalid.

### <a name="val-merge"></a>`merge`

```sml
val merge : 'a t * 'a t -> 'a t
```

`merge (a, b)` combines two parameter trees with disjoint keys.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `a` and `b` share any key.

### <a name="val-mergewith"></a>`mergeWith`

```sml
val mergeWith : ('a Tensor.t * 'a Tensor.t -> 'a Tensor.t) -> 'a t * 'a t -> 'a t
```

`mergeWith f (a, b)` combines `a` and `b`, resolving colliding keys via `f (va, vb)`.

### <a name="val-map"></a>`map`

```sml
val map : ('a Tensor.t -> 'b Tensor.t) -> 'a t -> 'b t
```

`map f tree` applies `f` to every tensor leaf in ascending key order.

### <a name="val-mapi"></a>`mapi`

```sml
val mapi : (string * 'a Tensor.t -> 'b Tensor.t) -> 'a t -> 'b t
```

`mapi f tree` applies `f (key, tensor)` to every leaf in ascending key order.

### <a name="val-map2"></a>`map2`

```sml
val map2 : ('a Tensor.t * 'b Tensor.t -> 'c Tensor.t) -> 'a t * 'b t -> 'c t
```

`map2 f (a, b)` combines matching leaves of `a` and `b` using `f`.

**Raises** [`NnError`](../str/NnError.md) with `MissingParameter` if `a` and `b` have different key sets.

### <a name="val-fold"></a>`fold`

```sml
val fold : (string * 'a Tensor.t * 'b -> 'b) -> 'b -> 'a t -> 'b
```

`fold f init tree` folds `f (key, tensor, acc)` in ascending key order.

### <a name="val-filter"></a>`filter`

```sml
val filter : (string * 'a Tensor.t -> bool) -> 'a t -> 'a t
```

`filter p tree` retains entries for which `p (key, tensor)` is `true`.

## Statistics, Casting &amp; Dynamic Interop

### <a name="val-numparams"></a>`numParams`

```sml
val numParams : 'a t -> IntInf.int
```

`numParams tree` returns the total scalar element count across all leaves.

### <a name="val-totalbytes"></a>`totalBytes`

```sml
val totalBytes : 'a t -> IntInf.int
```

`totalBytes tree` returns the total unboxed storage byte size across all leaves.

### <a name="val-globalnorm"></a>`globalNorm`

```sml
val globalNorm : 'a t -> real
```

`globalNorm tree` computes the overflow-safe Euclidean 2-norm across all leaves.

### <a name="val-cast"></a>`cast`

```sml
val cast : 'b TensorDtype.dtype -> 'a t -> 'b t
```

`cast dt tree` casts every tensor leaf in `tree` to target dtype `dt`.

### <a name="val-todynlist"></a>`toDynList`

```sml
val toDynList : 'a t -> (string * DynTensor.t) list
```

`toDynList tree` packs all leaves into `(key, DynTensor.t)` pairs in key order.

### <a name="val-fromdynlist"></a>`fromDynList`

```sml
val fromDynList : 'a TensorDtype.dtype -> (string * DynTensor.t) list -> 'a t
```

`fromDynList dt kvs` unpacks dynamic tensors matching witness `dt` into a [`ParamTree`](../str/ParamTree.md).

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch` or `InvalidArgument` on mismatch or bad keys.

## Traced Variable Trees &amp; Autograd Differentiation

### <a name="val-tovartree"></a>`toVarTree`

```sml
val toVarTree : Autograd.tape -> 'a t -> 'a var_tree
```

`toVarTree tape tree` registers every leaf of `tree` as a tracked [`Autograd.var`](../../autograd/sig/AUTOGRAD.md#type-var) on `tape`.

**Raises** [`AutogradError`](../../autograd/str/AutogradError.md) if `tape` is closed or any leaf dtype is non-float.

### <a name="val-constvartree"></a>`constVarTree`

```sml
val constVarTree : 'a t -> 'a var_tree
```

`constVarTree tree` wraps every leaf of `tree` as an untracked [`Autograd.const`](../../autograd/sig/AUTOGRAD.md#val-const).

### <a name="val-fromvartree"></a>`fromVarTree`

```sml
val fromVarTree : 'a var_tree -> 'a t
```

`fromVarTree vt` extracts the primal `'a Tensor.t` from every variable in `vt`.

### <a name="val-varkeys"></a>`varKeys`

```sml
val varKeys : 'a var_tree -> string list
```

`varKeys vt` returns all keys in `vt` in ascending lexicographic order.

### <a name="val-findvar"></a>`findVar`

```sml
val findVar : 'a var_tree * string -> 'a Autograd.var option
```

`findVar (vt, key)` returns `SOME var` if `key` is in `vt`, else `NONE`.

### <a name="val-lookupvar"></a>`lookupVar`

```sml
val lookupVar : 'a var_tree * string -> 'a Autograd.var
```

`lookupVar (vt, key)` returns the [`Autograd.var`](../../autograd/sig/AUTOGRAD.md#type-var) bound to `key` in `vt`.

**Raises** [`NnError`](../str/NnError.md) with `MissingParameter` if `key` is absent.

### <a name="val-prefixvar"></a>`prefixVar`

```sml
val prefixVar : string -> 'a var_tree -> 'a var_tree
```

`prefixVar p vt` prepends `"p."` to every key in `vt` (no-op when `p = ""`).

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `p` is non-empty and invalid.

### <a name="val-subvartree"></a>`subVarTree`

```sml
val subVarTree : string -> 'a var_tree -> 'a var_tree
```

`subVarTree p vt` extracts variable leaves under `"p."` with the prefix stripped.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `p` is non-empty and invalid.

### <a name="val-mergevar"></a>`mergeVar`

```sml
val mergeVar : 'a var_tree * 'a var_tree -> 'a var_tree
```

`mergeVar (a, b)` combines two disjoint [`var_tree`](#type-var_tree) maps.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `a` and `b` share any key.

### <a name="val-mapvar"></a>`mapVar`

```sml
val mapVar : ('a Autograd.var -> 'b Autograd.var) -> 'a var_tree -> 'b var_tree
```

`mapVar f vt` applies `f` to every variable leaf in `vt`.

### <a name="val-valueandgradtree"></a>`valueAndGradTree`

```sml
val valueAndGradTree : ('a var_tree -> 'a Autograd.var) -> 'a t -> 'a Tensor.t * 'a t
```

`valueAndGradTree f params` computes `(loss, gradTree)` by differentiating `f` over `params`.

**Raises** [`AutogradError`](../../autograd/str/AutogradError.md) if `f` does not produce a scalar float loss or `params` is non-float.

### <a name="val-gradtree"></a>`gradTree`

```sml
val gradTree : ('a var_tree -> 'a Autograd.var) -> 'a t -> 'a t
```

`gradTree f params` computes the gradient [`ParamTree`](../str/ParamTree.md) of scalar-valued `f` at `params`.

**Raises** [`AutogradError`](../../autograd/str/AutogradError.md) if `f` does not produce a scalar float loss or `params` is non-float.

## Native \`.npy\` Directory Checkpointing

### <a name="val-savenpydir"></a>`saveNpyDir`

```sml
val saveNpyDir : string -> 'a t -> unit
```

`saveNpyDir dir tree` saves `tree` as `.npy` files plus "manifest.tsv" inside `dir`.

**Raises** [`NnError`](../str/NnError.md) with `IoError` or `UnsupportedOp` if writing fails or a dtype is boxed.

### <a name="val-loadnpydir"></a>`loadNpyDir`

```sml
val loadNpyDir : 'a TensorDtype.dtype -> string -> 'a t
```

`loadNpyDir dt dir` loads a `.npy` checkpoint directory matching witness `dt`.

**Raises** [`NnError`](../str/NnError.md) with `IoError`, `FormatError`, `DtypeMismatch`, or `LimitExceeded`.

---

<sub>Generated by runedoc from lib/nn/param\_tree\_sig.sml; do not edit.</sub>
