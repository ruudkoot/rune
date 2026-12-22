# signature ABELIAN_GROUP

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **ABELIAN_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/abelian\_group\_sig.sml](../../../../../lib/math/algebra/abelian_group_sig.sml) |

## Synopsis

```sml
signature ABELIAN_GROUP
structure AbelianGroup :> ABELIAN_GROUP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AbelianGroup`](../str/AbelianGroup.md) |  | [lib/math/algebra/abelian\_group.sml](../../../../../lib/math/algebra/abelian_group.sml) |

Finite abelian groups (elementary divisors, subgroup lattice enumeration,
character duality) and finite permutations ([`Perm`](../str/Perm.md)).

**Equivalents** PARI/GP `subgrouplist`, `charconj`, `chardiv`, `chareval`,
`chargalois`, `charker`, `charmul`, `charorder`, `charpow`, `numtoperm`,
`permtonum`, `permcycles`, `permorder`, `permsign`; SageMath
`AdditiveAbelianGroup`, `Permutation`.

## Contents

[Types](#types) &middot;
[Group structure and subgroup enumeration](#group-structure-and-subgroup-enumeration) &middot;
[Character group operations](#character-group-operations)

## Interface

<pre>
signature ABELIAN_GROUP =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.order">order</a> : IntInf.int,
    <a href="#fld-t.cyc">cyc</a> : IntInf.int list
  }
  type <a href="#type-char_elem">char_elem</a> = IntInf.int list
  type <a href="#type-subgroup">subgroup</a> = {
    <a href="#fld-subgroup.index">index</a> : IntInf.int,
    <a href="#fld-subgroup.hnfcols">hnfCols</a> : IntInf.int vector vector
  }
  val <a href="#val-fromcyc">fromCyc</a> : IntInf.int list -&gt; t
  val <a href="#val-order">order</a> : t -&gt; IntInf.int
  val <a href="#val-cyc">cyc</a> : t -&gt; IntInf.int list
  val <a href="#val-subgrouplist">subgroupList</a> : {<a href="#fld-subgrouplist.bound">bound</a> : IntInf.int option, <a href="#fld-subgrouplist.exactindex">exactIndex</a> : bool} -&gt; t -&gt; subgroup list
  val <a href="#val-charmul">charMul</a> : t * char_elem * char_elem -&gt; char_elem
  val <a href="#val-chardiv">charDiv</a> : t * char_elem * char_elem -&gt; char_elem
  val <a href="#val-charconj">charConj</a> : t * char_elem -&gt; char_elem
  val <a href="#val-charpow">charPow</a> : t * char_elem * IntInf.int -&gt; char_elem
  val <a href="#val-charorder">charOrder</a> : t * char_elem -&gt; IntInf.int
  val <a href="#val-charker">charKer</a> : t * char_elem -&gt; subgroup
  val <a href="#val-charevalrational">charEvalRational</a> : t * char_elem * IntInf.int list -&gt; Rational.t
  val <a href="#val-chargalois">charGalois</a> : t * char_elem -&gt; char_elem list
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t = {
  order : IntInf.int,
  cyc : IntInf.int list
}
```

Finite abelian group given by elementary divisors `d_1 | ... | d_r` ([`cyc`](#val-cyc) in descending divisibility order matching PARI: `d_k | d_{k-1}`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-t.cyc"></a>`cyc` | `IntInf.int list` |  |

### <a name="type-char_elem"></a>`char_elem`

```sml
type char_elem = IntInf.int list
```

Finite abelian group character represented by exponents modulo [`cyc`](#val-cyc).

### <a name="type-subgroup"></a>`subgroup`

```sml
type subgroup = {
  index : IntInf.int,
  hnfCols : IntInf.int vector vector
}
```

HNF subgroup descriptor (columns generating a subgroup of `Z^r / diag(cyc)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroup.index"></a>`index` | `IntInf.int` |  |
| <a name="fld-subgroup.hnfcols"></a>`hnfCols` | `IntInf.int vector vector` |  |

## Group structure and subgroup enumeration

### <a name="val-fromcyc"></a>`fromCyc`

```sml
val fromCyc : IntInf.int list -> t
```

`fromCyc cyc` normalizes positive cyclic invariants into descending divisibility chain `d_r | ... | d_1`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry is `<= 0`.

### <a name="val-order"></a>`order`

```sml
val order : t -> IntInf.int
```

`order g` returns the cardinality `|g|`.

### <a name="val-cyc"></a>`cyc`

```sml
val cyc : t -> IntInf.int list
```

`cyc g` returns the elementary divisors `[d_1, ..., d_r]` with `d_{i+1} | d_i`.

### <a name="val-subgrouplist"></a>`subgroupList`

```sml
val subgroupList : {bound : IntInf.int option, exactIndex : bool} -> t -> subgroup list
```

`subgroupList {bound, exactIndex} g` enumerates all subgroups of `g` of index `<= bound` (or exact index when `exactIndex = true`).

**Equivalents** PARI/GP `subgrouplist`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgrouplist.bound"></a>`bound` | `IntInf.int option` |  |
| <a name="fld-subgrouplist.exactindex"></a>`exactIndex` | `bool` |  |

## Character group operations

### <a name="val-charmul"></a>`charMul`

```sml
val charMul : t * char_elem * char_elem -> char_elem
```

`charMul (g, c1, c2)` multiplies characters `c1` and `c2` in the dual group `g^`.

**Equivalents** PARI/GP `charmul`.

### <a name="val-chardiv"></a>`charDiv`

```sml
val charDiv : t * char_elem * char_elem -> char_elem
```

`charDiv (g, c1, c2)` computes `c1 * c2^-1` in `g^`.

**Equivalents** PARI/GP `chardiv`.

### <a name="val-charconj"></a>`charConj`

```sml
val charConj : t * char_elem -> char_elem
```

`charConj (g, c)` returns the complex-conjugate (inverse) character `c^-1`.

**Equivalents** PARI/GP `charconj`.

### <a name="val-charpow"></a>`charPow`

```sml
val charPow : t * char_elem * IntInf.int -> char_elem
```

`charPow (g, c, k)` raises character `c` to signed integer power `k`.

**Equivalents** PARI/GP `charpow`.

### <a name="val-charorder"></a>`charOrder`

```sml
val charOrder : t * char_elem -> IntInf.int
```

`charOrder (g, c)` returns the exact multiplicative order of character `c`.

**Equivalents** PARI/GP `charorder`.

### <a name="val-charker"></a>`charKer`

```sml
val charKer : t * char_elem -> subgroup
```

`charKer (g, c)` returns the HNF subgroup `ker(c) <= g`.

**Equivalents** PARI/GP `charker`.

### <a name="val-charevalrational"></a>`charEvalRational`

```sml
val charEvalRational : t * char_elem * IntInf.int list -> Rational.t
```

`charEvalRational (g, c, x)` returns `r in Q/Z` such that `c(x) = exp(2*pi*i*r)`.

**Equivalents** PARI/GP `chareval`.

### <a name="val-chargalois"></a>`charGalois`

```sml
val charGalois : t * char_elem -> char_elem list
```

`charGalois (g, c)` returns the Galois-conjugacy orbit of character `c`.

**Equivalents** PARI/GP `chargalois`.

---

<sub>Generated by runedoc from lib/math/algebra/abelian\_group\_sig.sml; do not edit.</sub>
