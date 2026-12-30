# signature MAGMA_HADAMARD

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_HADAMARD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph_sig.sml) |

## Synopsis

```sml
signature MAGMA_HADAMARD
structure MagmaHadamard :> MAGMA_HADAMARD where type hadamard = Hadamard.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaHadamard`](../str/MagmaHadamard.md) | Magma V2.30 typed Hadamard Matrices compatibility facade (`H161`). | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |

Magma V2.30 Hadamard Matrices compatibility facade (`H161`).

**Equivalents** Magma V2.30 `H161` ([`IsHadamard`](#val-ishadamard), [`HadamardMatrix`](#val-hadamardmatrix),
[`HadamardNormalize`](#val-hadamardnormalize), [`HadamardInvariant`](#val-hadamardinvariant), [`HadamardCanonicalForm`](#val-hadamardcanonicalform),
[`IsHadamardEquivalent`](#val-ishadamardequivalent), [`HadamardAutomorphismGroup`](#val-hadamardautomorphismgroup), [`HadamardRowDesign`](#val-hadamardrowdesign)).

## Interface

<pre>
signature MAGMA_HADAMARD =
sig
  eqtype <a href="#type-hadamard">hadamard</a>
  type <a href="#type-aut_group">aut_group</a> = Hadamard.aut_group
  type <a href="#type-profile4">profile4</a> = Hadamard.profile4
  type <a href="#type-equiv_transform">equiv_transform</a> = Hadamard.equiv_transform
  val <a href="#val-ishadamard">IsHadamard</a> : IntMat.t -&gt; bool
  val <a href="#val-hadamardmatrix">HadamardMatrix</a> : IntMat.t -&gt; hadamard
  val <a href="#val-tointmatrix">ToIntMatrix</a> : hadamard -&gt; IntMat.t
  val <a href="#val-order">Order</a> : hadamard -&gt; int
  val <a href="#val-sylvester">Sylvester</a> : int -&gt; hadamard
  val <a href="#val-paleyi">PaleyI</a> : IntInf.int -&gt; hadamard
  val <a href="#val-paleyii">PaleyII</a> : IntInf.int -&gt; hadamard
  val <a href="#val-williamson">Williamson</a> : IntMat.t * IntMat.t * IntMat.t * IntMat.t -&gt; hadamard
  val <a href="#val-kroneckerproduct">KroneckerProduct</a> : hadamard * hadamard -&gt; hadamard
  val <a href="#val-transpose">Transpose</a> : hadamard -&gt; hadamard
  val <a href="#val-hadamardnormalize">HadamardNormalize</a> : hadamard -&gt; hadamard
  val <a href="#val-isnormalized">IsNormalized</a> : hadamard -&gt; bool
  val <a href="#val-hadamardinvariant">HadamardInvariant</a> : hadamard -&gt; profile4
  val <a href="#val-hadamardcanonicalform">HadamardCanonicalForm</a> : hadamard -&gt; hadamard
  val <a href="#val-ishadamardequivalent">IsHadamardEquivalent</a> : hadamard * hadamard -&gt; bool
  val <a href="#val-equivalencetransform">EquivalenceTransform</a> : hadamard * hadamard -&gt; equiv_transform option
  val <a href="#val-hadamardautomorphismgroup">HadamardAutomorphismGroup</a> : hadamard -&gt; aut_group
  val <a href="#val-hadamardrowdesign">HadamardRowDesign</a> : hadamard -&gt; IntMat.t
end
</pre>

### <a name="type-hadamard"></a>`hadamard`

```sml
eqtype hadamard
```

Validated Hadamard matrix ([`Hadamard.t`](../../../math/comb/sig/HADAMARD.md#type-t), refined via `where type`).

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = Hadamard.aut_group
```

Hadamard automorphism group ([`Hadamard.aut_group`](../../../math/comb/sig/HADAMARD.md#type-aut_group)).

### <a name="type-profile4"></a>`profile4`

```sml
type profile4 = Hadamard.profile4
```

4-profile invariant ([`Hadamard.profile4`](../../../math/comb/sig/HADAMARD.md#val-profile4)).

### <a name="type-equiv_transform"></a>`equiv_transform`

```sml
type equiv_transform = Hadamard.equiv_transform
```

Signed monomial equivalence witness ([`Hadamard.equiv_transform`](../../../math/comb/sig/HADAMARD.md#type-equiv_transform)).

### <a name="val-ishadamard"></a>`IsHadamard`

```sml
val IsHadamard : IntMat.t -> bool
```

`IsHadamard m` checks whether `m` is a `{-1, +1}` Hadamard matrix.

### <a name="val-hadamardmatrix"></a>`HadamardMatrix`

```sml
val HadamardMatrix : IntMat.t -> hadamard
```

`HadamardMatrix m` validates and wraps [`IntMat.t`](../../../math/linalg/sig/INT_MAT.md#type-t) as a Hadamard matrix.

### <a name="val-tointmatrix"></a>`ToIntMatrix`

```sml
val ToIntMatrix : hadamard -> IntMat.t
```

`ToIntMatrix h` extracts the underlying [`IntMat.t`](../../../math/linalg/sig/INT_MAT.md#type-t) of `h`.

### <a name="val-order"></a>`Order`

```sml
val Order : hadamard -> int
```

`Order h` returns the dimension `n` of `h`.

### <a name="val-sylvester"></a>`Sylvester`

```sml
val Sylvester : int -> hadamard
```

`Sylvester k` constructs the `2^k`\-by-`2^k` Sylvester Hadamard matrix.

### <a name="val-paleyi"></a>`PaleyI`

```sml
val PaleyI : IntInf.int -> hadamard
```

`PaleyI q` constructs the Paley Type I Hadamard matrix for `q == 3 (mod 4)`.

### <a name="val-paleyii"></a>`PaleyII`

```sml
val PaleyII : IntInf.int -> hadamard
```

`PaleyII q` constructs the Paley Type II Hadamard matrix for `q == 1 (mod 4)`.

### <a name="val-williamson"></a>`Williamson`

```sml
val Williamson : IntMat.t * IntMat.t * IntMat.t * IntMat.t -> hadamard
```

`Williamson (a, b, c, d)` constructs a `4m`\-by-`4m` Williamson Hadamard matrix.

### <a name="val-kroneckerproduct"></a>`KroneckerProduct`

```sml
val KroneckerProduct : hadamard * hadamard -> hadamard
```

`KroneckerProduct (h1, h2)` returns `h1 (x) h2`.

### <a name="val-transpose"></a>`Transpose`

```sml
val Transpose : hadamard -> hadamard
```

`Transpose h` returns `h^T`.

### <a name="val-hadamardnormalize"></a>`HadamardNormalize`

```sml
val HadamardNormalize : hadamard -> hadamard
```

`HadamardNormalize h` normalizes first row and first column of `h` to `+1`.

### <a name="val-isnormalized"></a>`IsNormalized`

```sml
val IsNormalized : hadamard -> bool
```

`IsNormalized h` tests whether first row and first column of `h` are all `+1`.

### <a name="val-hadamardinvariant"></a>`HadamardInvariant`

```sml
val HadamardInvariant : hadamard -> profile4
```

`HadamardInvariant h` computes the 4-profile invariant of `h`.

### <a name="val-hadamardcanonicalform"></a>`HadamardCanonicalForm`

```sml
val HadamardCanonicalForm : hadamard -> hadamard
```

`HadamardCanonicalForm h` computes the McKay canonical Hadamard representative of `h`.

### <a name="val-ishadamardequivalent"></a>`IsHadamardEquivalent`

```sml
val IsHadamardEquivalent : hadamard * hadamard -> bool
```

`IsHadamardEquivalent (h1, h2)` tests Hadamard signed-permutation equivalence.

### <a name="val-equivalencetransform"></a>`EquivalenceTransform`

```sml
val EquivalenceTransform : hadamard * hadamard -> equiv_transform option
```

`EquivalenceTransform (h1, h2)` returns a signed-permutation equivalence witness, or `NONE`.

### <a name="val-hadamardautomorphismgroup"></a>`HadamardAutomorphismGroup`

```sml
val HadamardAutomorphismGroup : hadamard -> aut_group
```

`HadamardAutomorphismGroup h` computes `Aut(h)` via McKay graph reduction and nauty.

### <a name="val-hadamardrowdesign"></a>`HadamardRowDesign`

```sml
val HadamardRowDesign : hadamard -> IntMat.t
```

`HadamardRowDesign h` extracts the `(n - 1)`\-by-`(n - 1)` Hadamard `2`\-design incidence matrix.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml; do not edit.</sub>
