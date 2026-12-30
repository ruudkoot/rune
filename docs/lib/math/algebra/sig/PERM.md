# signature PERM

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; **PERM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/perm\_sig.sml](../../../../../lib/math/algebra/perm_sig.sml) |

## Synopsis

```sml
signature PERM
structure Perm :> PERM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Perm`](../str/Perm.md) |  | [lib/math/algebra/perm.sml](../../../../../lib/math/algebra/perm.sml) |

Finite permutations on `{1, ..., n}` following Rune's global Magma/GAP
right-action convention: `compose (p, q)` satisfies `i^(p * q) = (i^p)^q = q(p(i))`.

Includes disjoint cycle decomposition, cycle constructors, conjugation,
commutators, support, parity, Lehmer coding, and [`RingCtx.group_ctx`](../sig/RING_CTX.md#type-group_ctx)
adapters.

**Equivalents** Magma `GrpPermElt`, `CycleDecomposition`, `Order`, `Sign`,
`Support`; GAP `PermList`, `CycleStructurePerm`; PARI/GP `numtoperm`,
`permtonum`, `permcycles`, `permorder`, `permsign`; SymPy `Permutation`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Action and right-action group arithmetic](#action-and-right-action-group-arithmetic) &middot;
[Cycle structure, support, order, sign, and Lehmer rank](#cycle-structure-support-order-sign-and-lehmer-rank)

## Interface

<pre>
signature PERM =
sig
  eqtype <a href="#type-t">t</a>
  val <a href="#val-identity">identity</a> : int -&gt; t
  val <a href="#val-fromimages">fromImages</a> : int vector -&gt; t
  val <a href="#val-fromcycles">fromCycles</a> : int * int list list -&gt; t
  val <a href="#val-toimages">toImages</a> : t -&gt; int vector
  val <a href="#val-degree">degree</a> : t -&gt; int
  val <a href="#val-isidentity">isIdentity</a> : t -&gt; bool
  val <a href="#val-apply">apply</a> : t * int -&gt; int
  val <a href="#val-compose">compose</a> : t * t -&gt; t
  val <a href="#val-composeleft">composeLeft</a> : t * t -&gt; t
  val <a href="#val-inv">inv</a> : t -&gt; t
  val <a href="#val-pow">pow</a> : t * IntInf.int -&gt; t
  val <a href="#val-conjugate">conjugate</a> : t * t -&gt; t
  val <a href="#val-commutator">commutator</a> : t * t -&gt; t
  val <a href="#val-cycles">cycles</a> : t -&gt; int list list
  val <a href="#val-support">support</a> : t -&gt; int list
  val <a href="#val-order">order</a> : t -&gt; IntInf.int
  val <a href="#val-sign">sign</a> : t -&gt; int
  val <a href="#val-numtoperm">numToPerm</a> : int * IntInf.int -&gt; t
  val <a href="#val-permtonum">permToNum</a> : t -&gt; IntInf.int
  val <a href="#val-groupctx">groupCtx</a> : int -&gt; t RingCtx.group_ctx
end
</pre>

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Permutation of `{1, ..., n}` stored as a validated 1-based image vector.

## Construction and inspection

### <a name="val-identity"></a>`identity`

```sml
val identity : int -> t
```

`identity n` returns the identity permutation on `{1, ..., n}` (`n >= 0`).

### <a name="val-fromimages"></a>`fromImages`

```sml
val fromImages : int vector -> t
```

`fromImages v` validates a 1-based permutation image vector of `{1, ..., n}`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v` is not a bijection of `{1, ..., n}`.

### <a name="val-fromcycles"></a>`fromCycles`

```sml
val fromCycles : int * int list list -> t
```

`fromCycles (n, cycs)` constructs the permutation on `{1, ..., n}` given by the right-action product of cycle lists `cycs`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry lies outside `1..n` or a cycle repeats a point.

### <a name="val-toimages"></a>`toImages`

```sml
val toImages : t -> int vector
```

`toImages p` returns the 1-based image vector `[1^p, ..., n^p]`.

### <a name="val-degree"></a>`degree`

```sml
val degree : t -> int
```

`degree p` returns `n`.

### <a name="val-isidentity"></a>`isIdentity`

```sml
val isIdentity : t -> bool
```

`isIdentity p` returns `true` iff `i^p = i` for all `1 <= i <= degree p`.

## Action and right-action group arithmetic

### <a name="val-apply"></a>`apply`

```sml
val apply : t * int -> int
```

`apply (p, i)` returns `i^p` for `1 <= i <= degree p`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

### <a name="val-compose"></a>`compose`

```sml
val compose : t * t -> t
```

`compose (p, q)` returns the Magma/GAP right-action product `p * q` with `i^(p * q) = (i^p)^q = q(p(i))`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if degrees differ.

### <a name="val-composeleft"></a>`composeLeft`

```sml
val composeLeft : t * t -> t
```

`composeLeft (p, q)` returns the left-composition `(p o q)(i) = p(q(i))` (retained explicitly for PARI compatibility).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if degrees differ.

### <a name="val-inv"></a>`inv`

```sml
val inv : t -> t
```

`inv p` returns the inverse permutation `p^-1`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * IntInf.int -> t
```

`pow (p, k)` computes `p^k` for any signed integer `k` via cycle powers.

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : t * t -> t
```

`conjugate (p, g)` computes `g^-1 * p * g` under right-action multiplication.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if degrees differ.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : t * t -> t
```

`commutator (p, q)` computes `[p, q] = p^-1 * q^-1 * p * q` under right-action multiplication.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if degrees differ.

## Cycle structure, support, order, sign, and Lehmer rank

### <a name="val-cycles"></a>`cycles`

```sml
val cycles : t -> int list list
```

`cycles p` decomposes `p` into canonical disjoint cycles (including 1-cycles).

**Equivalents** Magma `CycleDecomposition`; PARI/GP `permcycles`; SymPy `Permutation.full_cyclic_form`.

### <a name="val-support"></a>`support`

```sml
val support : t -> int list
```

`support p` returns the sorted list of points `i in 1..n` with `i^p <> i`.

**Equivalents** Magma `Support`.

### <a name="val-order"></a>`order`

```sml
val order : t -> IntInf.int
```

`order p` computes the multiplicative order of `p` as the LCM of cycle lengths.

**Equivalents** Magma `Order`; PARI/GP `permorder`; SymPy `Permutation.order`.

### <a name="val-sign"></a>`sign`

```sml
val sign : t -> int
```

`sign p` returns `1` for even permutations and `~1` for odd permutations.

**Equivalents** Magma `Sign`; PARI/GP `permsign`; SymPy `Permutation.signature`.

### <a name="val-numtoperm"></a>`numToPerm`

```sml
val numToPerm : int * IntInf.int -> t
```

`numToPerm (n, k)` returns the `k`\-th permutation of `S_n` (`0 <= k < n!`) in PARI's Lehmer order.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or `k` is out of range.

**Equivalents** PARI/GP `numtoperm`.

### <a name="val-permtonum"></a>`permToNum`

```sml
val permToNum : t -> IntInf.int
```

`permToNum p` returns the PARI Lehmer rank `k in [0, n!)` of `p`.

**Equivalents** PARI/GP `permtonum`.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : int -> t RingCtx.group_ctx
```

`groupCtx n` exposes the symmetric group `S_n` as a first-class [`RingCtx.group_ctx`](../sig/RING_CTX.md#type-group_ctx).

---

<sub>Generated by runedoc from lib/math/algebra/perm\_sig.sml; do not edit.</sub>
