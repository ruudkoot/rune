# signature HADAMARD

[Algebraic Combinatorics](../README.md) &rsaquo; Mathematics &rsaquo; **HADAMARD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/math/comb/hadamard\_sig.sml](../../../../../lib/math/comb/hadamard_sig.sml) |

## Synopsis

```sml
signature HADAMARD
structure Hadamard :> HADAMARD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Hadamard`](../str/Hadamard.md) | Hadamard matrices over {-1, +1}: validation, Sylvester, Paley I/II, and Williamson constructions, normalization, 4-profiles, McKay graph-reduction canonical form, signed-permutation equivalence, and automorphism groups. | [lib/math/comb/hadamard.sml](../../../../../lib/math/comb/hadamard.sml) |

Hadamard matrices over `{-1, +1}`: validation, Sylvester, Paley I/II, and
Williamson constructions, normalization, 4-profiles, McKay graph-reduction
canonical form, signed-permutation equivalence, and automorphism groups.

**Equivalents** Magma V2.30 `IsHadamard`, `HadamardNormalize`,
`HadamardCanonicalForm`, `IsHadamardEquivalent`, `HadamardAutomorphismGroup`,
`HadamardInvariant`, `HadamardColumnDesign`, `HadamardRowDesign`.

## Contents

[Types](#types) &middot;
[Validation and conversions](#validation-and-conversions) &middot;
[Classical constructions](#classical-constructions) &middot;
[Normalization, invariants, equivalence, and automorphisms](#normalization-invariants-equivalence-and-automorphisms)

## Interface

<pre>
signature HADAMARD =
sig
  eqtype <a href="#type-t">t</a>
  type <a href="#type-aut_group">aut_group</a> = {
    <a href="#fld-aut_group.generators">generators</a> : Perm.t list,
    <a href="#fld-aut_group.order">order</a> : IntInf.int,
    <a href="#fld-aut_group.orbits">orbits</a> : int list list
  }
  type <a href="#type-profile4">profile4</a> = (int * int) list
  type <a href="#type-equiv_transform">equiv_transform</a> = {
    <a href="#fld-equiv_transform.rowperm">rowPerm</a> : Perm.t,
    <a href="#fld-equiv_transform.rowsigns">rowSigns</a> : int vector,
    <a href="#fld-equiv_transform.colperm">colPerm</a> : Perm.t,
    <a href="#fld-equiv_transform.colsigns">colSigns</a> : int vector
  }
  val <a href="#val-ishadamard">isHadamard</a> : IntMat.t -&gt; bool
  val <a href="#val-fromintmat">fromIntMat</a> : IntMat.t -&gt; t
  val <a href="#val-tointmat">toIntMat</a> : t -&gt; IntMat.t
  val <a href="#val-order">order</a> : t -&gt; int
  val <a href="#val-sylvester">sylvester</a> : int -&gt; t
  val <a href="#val-paley1">paley1</a> : IntInf.int -&gt; t
  val <a href="#val-paley2">paley2</a> : IntInf.int -&gt; t
  val <a href="#val-williamson">williamson</a> : IntMat.t * IntMat.t * IntMat.t * IntMat.t -&gt; t
  val <a href="#val-kronecker">kronecker</a> : t * t -&gt; t
  val <a href="#val-transpose">transpose</a> : t -&gt; t
  val <a href="#val-normalize">normalize</a> : t -&gt; t
  val <a href="#val-isnormalized">isNormalized</a> : t -&gt; bool
  val <a href="#val-profile4">profile4</a> : t -&gt; profile4
  val <a href="#val-canonicalform">canonicalForm</a> : t -&gt; t
  val <a href="#val-isequivalent">isEquivalent</a> : t * t -&gt; bool
  val <a href="#val-equivalencetransform">equivalenceTransform</a> : t * t -&gt; equiv_transform option
  val <a href="#val-automorphismgroup">automorphismGroup</a> : t -&gt; aut_group
  val <a href="#val-todesignincidence">toDesignIncidence</a> : t -&gt; IntMat.t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable validated `n`\-by-`n` Hadamard matrix with entries in `{-1, +1}` and `H * H^T = n * I`.

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = {
  generators : Perm.t list,
  order : IntInf.int,
  orbits : int list list
}
```

Signed-permutation automorphism group summary from McKay graph reduction and [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aut_group.generators"></a>`generators` | `Perm.t list` | Right-action generators on the `2n` signed row/column vertices. |
| <a name="fld-aut_group.order"></a>`order` | `IntInf.int` | Exact automorphism group order `\|Aut(H)\|`. |
| <a name="fld-aut_group.orbits"></a>`orbits` | `int list list` | Disjoint orbits of the signed-permutation action. |

### <a name="type-profile4"></a>`profile4`

```sml
type profile4 = (int * int) list
```

Sorted histogram `(val, count)` of 4-tuple column inner products (`4-profile`).

### <a name="type-equiv_transform"></a>`equiv_transform`

```sml
type equiv_transform = {
  rowPerm : Perm.t,
  rowSigns : int vector,
  colPerm : Perm.t,
  colSigns : int vector
}
```

Signed row and column monomial equivalence witness `(P_r, S_r, P_c, S_c)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-equiv_transform.rowperm"></a>`rowPerm` | `Perm.t` | 1-based permutation of rows. |
| <a name="fld-equiv_transform.rowsigns"></a>`rowSigns` | `int vector` | Per-row sign flips in `{-1, +1}`. |
| <a name="fld-equiv_transform.colperm"></a>`colPerm` | `Perm.t` | 1-based permutation of columns. |
| <a name="fld-equiv_transform.colsigns"></a>`colSigns` | `int vector` | Per-column sign flips in `{-1, +1}`. |

## Validation and conversions

### <a name="val-ishadamard"></a>`isHadamard`

```sml
val isHadamard : IntMat.t -> bool
```

`isHadamard m` tests whether `m` is square with entries in `{-1, +1}` satisfying `m * m^T = n * I`.

**Equivalents** Magma V2.30 `IsHadamard`.

### <a name="val-fromintmat"></a>`fromIntMat`

```sml
val fromIntMat : IntMat.t -> t
```

`fromIntMat m` validates and wraps an [`IntMat.t`](../../linalg/sig/INT_MAT.md#type-t) as a Hadamard matrix.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m` is not a Hadamard matrix.

### <a name="val-tointmat"></a>`toIntMat`

```sml
val toIntMat : t -> IntMat.t
```

`toIntMat h` extracts the underlying `n`\-by-`n` integer matrix over `{-1, +1}`.

### <a name="val-order"></a>`order`

```sml
val order : t -> int
```

`order h` returns the dimension `n` of `h`.

## Classical constructions

### <a name="val-sylvester"></a>`sylvester`

```sml
val sylvester : int -> t
```

`sylvester k` builds the `2^k`\-by-`2^k` Sylvester-Walsh Hadamard matrix (`k >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`, or `Budget` if `2^k` exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

### <a name="val-paley1"></a>`paley1`

```sml
val paley1 : IntInf.int -> t
```

`paley1 q` builds the `(q + 1)`\-by-`(q + 1)` Paley Type I Hadamard matrix for odd prime power `q = 3 (mod 4)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q` is not a prime power with `q mod 4 = 3`, or `Budget` if `q + 1` exceeds budget.

### <a name="val-paley2"></a>`paley2`

```sml
val paley2 : IntInf.int -> t
```

`paley2 q` builds the `2(q + 1)`\-by-`2(q + 1)` Paley Type II Hadamard matrix for odd prime power `q = 1 (mod 4)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q` is not a prime power with `q mod 4 = 1`, or `Budget` if `2(q + 1)` exceeds budget.

### <a name="val-williamson"></a>`williamson`

```sml
val williamson : IntMat.t * IntMat.t * IntMat.t * IntMat.t -> t
```

`williamson (a, b, c, d)` builds a `4m`\-by-`4m` Hadamard matrix from four symmetric commuting `{-1, +1}` Williamson matrices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if inputs do not satisfy the Williamson identities.

### <a name="val-kronecker"></a>`kronecker`

```sml
val kronecker : t * t -> t
```

`kronecker (h1, h2)` returns the Kronecker tensor product Hadamard matrix `h1 (x) h2`.

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : t -> t
```

`transpose h` returns the transposed Hadamard matrix `h^T`.

## Normalization, invariants, equivalence, and automorphisms

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : t -> t
```

`normalize h` multiplies rows and columns by `+-1` so the first row and first column are all `+1`.

**Equivalents** Magma V2.30 `HadamardNormalize`.

### <a name="val-isnormalized"></a>`isNormalized`

```sml
val isNormalized : t -> bool
```

`isNormalized h` returns `true` iff every entry in the first row and first column of `h` equals `+1`.

### <a name="val-profile4"></a>`profile4`

```sml
val profile4 : t -> profile4
```

`profile4 h` computes the 4-profile invariant of `h` (multiplicity table of `|sum_j h_{i1,j} h_{i2,j} h_{i3,j} h_{i4,j}|`).

**Equivalents** Magma V2.30 `HadamardInvariant`.

### <a name="val-canonicalform"></a>`canonicalForm`

```sml
val canonicalForm : t -> t
```

`canonicalForm h` computes the McKay graph-reduction canonical representative of `h`'s Hadamard equivalence class.

**Equivalents** Magma V2.30 `HadamardCanonicalForm`.

### <a name="val-isequivalent"></a>`isEquivalent`

```sml
val isEquivalent : t * t -> bool
```

`isEquivalent (h1, h2)` tests whether `h1` and `h2` are equivalent under row/column permutations and sign flips.

**Equivalents** Magma V2.30 `IsHadamardEquivalent`.

### <a name="val-equivalencetransform"></a>`equivalenceTransform`

```sml
val equivalenceTransform : t * t -> equiv_transform option
```

`equivalenceTransform (h1, h2)` finds signed row/column permutations transforming `h1` into `h2`, or `NONE`.

**Equivalents** Magma V2.30 `IsHadamardEquivalent`.

### <a name="val-automorphismgroup"></a>`automorphismGroup`

```sml
val automorphismGroup : t -> aut_group
```

`automorphismGroup h` computes the Hadamard automorphism group via McKay's `4n`\-vertex graph and [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty).

**Equivalents** Magma V2.30 `HadamardAutomorphismGroup`.

### <a name="val-todesignincidence"></a>`toDesignIncidence`

```sml
val toDesignIncidence : t -> IntMat.t
```

`toDesignIncidence h` extracts the `(n - 1)`\-by-`(n - 1)` 0-1 incidence matrix of the normalized Hadamard `2`\-design (`n >= 4`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `order h < 4`.

**Equivalents** Magma V2.30 `HadamardRowDesign`.

---

<sub>Generated by runedoc from lib/math/comb/hadamard\_sig.sml; do not edit.</sub>
