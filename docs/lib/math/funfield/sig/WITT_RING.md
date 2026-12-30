# signature WITT_RING

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; **WITT_RING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/math/funfield/witt\_ring\_sig.sml](../../../../../lib/math/funfield/witt_ring_sig.sml) |

## Synopsis

```sml
signature WITT_RING
structure WittRing :> WITT_RING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`WittRing`](../str/WittRing.md) |  | [lib/math/funfield/witt\_ring.sml](../../../../../lib/math/funfield/witt_ring.sml) |

Finite-length `p`\-typical Witt rings `W_n(R)` over any commutative
[`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx), Witt addition and multiplication polynomials,
Verschiebung `V`, Frobenius `F`, Teichmuller lifts, ghost components,
[`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx) adapters, and Artin-Schreier-Witt cyclic `p^n`\-extensions
of function fields in characteristic `p`.

**Equivalents** Magma V2.30 H47 [`WittRing`](../str/WittRing.md), `WittVector`, `Frobenius`,
`Verschiebung`, `TeichmullerLift`, `ArtinSchreierExtension`, `RngWitt`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Witt arithmetic, Verschiebung, Frobenius, and polynomials](#witt-arithmetic-verschiebung-frobenius-and-polynomials) &middot;
[Artin-Schreier-Witt cyclic \`p^n\`-extensions](#artin-schreier-witt-cyclic-pn-extensions)

## Interface

<pre>
signature WITT_RING =
sig
  type 'a <a href="#type-ring">ring</a>
  type 'a <a href="#type-vec">vec</a>
  val <a href="#val-create">create</a> : FunFieldBudget.t * 'a RingCtx.ring_ctx * IntInf.int * int -&gt; 'a ring
  val <a href="#val-prime">prime</a> : 'a ring -&gt; IntInf.int
  val <a href="#val-length">length</a> : 'a ring -&gt; int
  val <a href="#val-basectx">baseCtx</a> : 'a ring -&gt; 'a RingCtx.ring_ctx
  val <a href="#val-zero">zero</a> : 'a ring -&gt; 'a vec
  val <a href="#val-one">one</a> : 'a ring -&gt; 'a vec
  val <a href="#val-fromvector">fromVector</a> : 'a ring * 'a vector -&gt; 'a vec
  val <a href="#val-tovector">toVector</a> : 'a vec -&gt; 'a vector
  val <a href="#val-teichmuller">teichmuller</a> : 'a ring * 'a -&gt; 'a vec
  val <a href="#val-ghostcomponents">ghostComponents</a> : 'a ring * 'a vec -&gt; 'a vector
  val <a href="#val-iszero">isZero</a> : 'a ring * 'a vec -&gt; bool
  val <a href="#val-equal">equal</a> : 'a ring * 'a vec * 'a vec -&gt; bool
  val <a href="#val-compare">compare</a> : 'a ring * 'a vec * 'a vec -&gt; order
  val <a href="#val-tostring">toString</a> : 'a ring * 'a vec -&gt; string
  val <a href="#val-add">add</a> : 'a ring * 'a vec * 'a vec -&gt; 'a vec
  val <a href="#val-sub">sub</a> : 'a ring * 'a vec * 'a vec -&gt; 'a vec
  val <a href="#val-neg">neg</a> : 'a ring * 'a vec -&gt; 'a vec
  val <a href="#val-mul">mul</a> : 'a ring * 'a vec * 'a vec -&gt; 'a vec
  val <a href="#val-invopt">invOpt</a> : 'a ring * 'a vec -&gt; 'a vec option
  val <a href="#val-verschiebung">verschiebung</a> : 'a ring * 'a vec -&gt; 'a vec
  val <a href="#val-frobenius">frobenius</a> : 'a ring * 'a vec -&gt; 'a vec
  val <a href="#val-artinschreierop">artinSchreierOp</a> : 'a ring * 'a vec -&gt; 'a vec
  val <a href="#val-wittsumpoly">wittSumPoly</a> : IntInf.int * int -&gt; IntInf.int MPoly.mpoly
  val <a href="#val-wittprodpoly">wittProdPoly</a> : IntInf.int * int -&gt; IntInf.int MPoly.mpoly
  val <a href="#val-ringctx">ringCtx</a> : 'a ring -&gt; 'a vec RingCtx.ring_ctx
  val <a href="#val-artinschreierwittextension">artinSchreierWittExtension</a> : 'a AlgFunField.field * 'a AlgFunField.elt vec * string -&gt; 'a AlgFunField.tower_ext
end
</pre>

## Types

### <a name="type-ring"></a>`ring`

```sml
type 'a ring
```

Handle for the length-`n` `p`\-typical Witt ring `W_n(R)`.

### <a name="type-vec"></a>`vec`

```sml
type 'a vec
```

Length-`n` Witt vector `(a_0, ..., a_{n-1}) in W_n(R)`.

## Construction and inspection

### <a name="val-create"></a>`create`

```sml
val create : FunFieldBudget.t * 'a RingCtx.ring_ctx * IntInf.int * int -> 'a ring
```

`create (bdg, baseCtx, p, len)` constructs the length-`len` `p`\-typical Witt ring `W_len(R)` over commutative `baseCtx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Budget` if `p` is not prime, `baseCtx` is non-commutative, or `len` exceeds `bdg`.

**Equivalents** Magma V2.30 H47 `WittRing(R, len)`.

### <a name="val-prime"></a>`prime`

```sml
val prime : 'a ring -> IntInf.int
```

`prime w` returns the Witt prime `p`.

### <a name="val-length"></a>`length`

```sml
val length : 'a ring -> int
```

`length w` returns the Witt truncation length `n`.

### <a name="val-basectx"></a>`baseCtx`

```sml
val baseCtx : 'a ring -> 'a RingCtx.ring_ctx
```

`baseCtx w` returns the underlying commutative ring context `R`.

### <a name="val-zero"></a>`zero`

```sml
val zero : 'a ring -> 'a vec
```

`zero w` returns `(0, ..., 0)` in `W_n(R)`.

### <a name="val-one"></a>`one`

```sml
val one : 'a ring -> 'a vec
```

`one w` returns `(1, 0, ..., 0)` in `W_n(R)`.

### <a name="val-fromvector"></a>`fromVector`

```sml
val fromVector : 'a ring * 'a vector -> 'a vec
```

`fromVector (w, cs)` constructs a Witt vector from length-`n` component vector `cs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length cs <> length w`.

### <a name="val-tovector"></a>`toVector`

```sml
val toVector : 'a vec -> 'a vector
```

`toVector v` returns the component vector `(a_0, ..., a_{n-1})` of `v`.

### <a name="val-teichmuller"></a>`teichmuller`

```sml
val teichmuller : 'a ring * 'a -> 'a vec
```

`teichmuller (w, a)` returns the Teichmuller lift `[a] = (a, 0, ..., 0)` in `W_n(R)`.

**Equivalents** Magma V2.30 H47 `TeichmullerLift`.

### <a name="val-ghostcomponents"></a>`ghostComponents`

```sml
val ghostComponents : 'a ring * 'a vec -> 'a vector
```

`ghostComponents (w, v)` computes the ghost vector `(w_0, ..., w_{n-1})` where `w_k = sum_{i=0}^k p^i * a_i^(p^(k-i))`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'a ring * 'a vec -> bool
```

`isZero (w, v)` returns `true` iff every component of `v` is zero.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a ring * 'a vec * 'a vec -> bool
```

`equal (w, a, b)` tests componentwise equality `a = b` in `W_n(R)`.

### <a name="val-compare"></a>`compare`

```sml
val compare : 'a ring * 'a vec * 'a vec -> order
```

`compare (w, a, b)` returns a canonical lexicographic ordering on `W_n(R)`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'a ring * 'a vec -> string
```

`toString (w, v)` formats `v` in ASCII tuple notation.

## Witt arithmetic, Verschiebung, Frobenius, and polynomials

### <a name="val-add"></a>`add`

```sml
val add : 'a ring * 'a vec * 'a vec -> 'a vec
```

`add (w, a, b)` computes Witt vector addition `a + b` using exact `p`\-typical Witt sum polynomials `S_k`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a ring * 'a vec * 'a vec -> 'a vec
```

`sub (w, a, b)` computes Witt vector subtraction `a - b` in `W_n(R)`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a ring * 'a vec -> 'a vec
```

`neg (w, a)` computes the additive inverse `-a` in `W_n(R)`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a ring * 'a vec * 'a vec -> 'a vec
```

`mul (w, a, b)` computes Witt vector multiplication `a * b` using exact `p`\-typical Witt product polynomials `P_k`.

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : 'a ring * 'a vec -> 'a vec option
```

`invOpt (w, a)` computes `a^-1` in `W_n(R)` iff the leading component `a_0` is a unit in `R`.

### <a name="val-verschiebung"></a>`verschiebung`

```sml
val verschiebung : 'a ring * 'a vec -> 'a vec
```

`verschiebung (w, a)` applies the Verschiebung shift `V(a_0, ..., a_{n-1}) = (0, a_0, ..., a_{n-2})`.

**Equivalents** Magma V2.30 H47 `Verschiebung`.

### <a name="val-frobenius"></a>`frobenius`

```sml
val frobenius : 'a ring * 'a vec -> 'a vec
```

`frobenius (w, a)` applies the Witt Frobenius `F` (componentwise `p`\-th power when `char R = p`, or universal `F_k` in general).

**Equivalents** Magma V2.30 H47 `Frobenius`.

### <a name="val-artinschreierop"></a>`artinSchreierOp`

```sml
val artinSchreierOp : 'a ring * 'a vec -> 'a vec
```

`artinSchreierOp (w, a)` computes the Artin-Schreier-Witt operator `F(a) - a` in `W_n(R)`.

### <a name="val-wittsumpoly"></a>`wittSumPoly`

```sml
val wittSumPoly : IntInf.int * int -> IntInf.int MPoly.mpoly
```

`wittSumPoly (p, k)` returns the universal integer Witt addition polynomial `S_k(X_0, ..., X_k, Y_0, ..., Y_k)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not prime or `k < 0`.

### <a name="val-wittprodpoly"></a>`wittProdPoly`

```sml
val wittProdPoly : IntInf.int * int -> IntInf.int MPoly.mpoly
```

`wittProdPoly (p, k)` returns the universal integer Witt product polynomial `P_k(X_0, ..., X_k, Y_0, ..., Y_k)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not prime or `k < 0`.

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : 'a ring -> 'a vec RingCtx.ring_ctx
```

`ringCtx w` exposes `W_n(R)` as a first-class commutative [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

## Artin-Schreier-Witt cyclic \`p^n\`-extensions

### <a name="val-artinschreierwittextension"></a>`artinSchreierWittExtension`

```sml
val artinSchreierWittExtension : 'a AlgFunField.field * 'a AlgFunField.elt vec * string -> 'a AlgFunField.tower_ext
```

`artinSchreierWittExtension (f, a, genName)` builds the cyclic `p^n`\-extension `F(y_0, ..., y_{n-1})` defined by `F(y) - y = a` in `W_n(F)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, `Unsupported`, or `Budget` on char `0`, reducible `a`, or budget overflow.

**Equivalents** Magma V2.30 H47 `FunctionField(a)` on Witt vectors.

---

<sub>Generated by runedoc from lib/math/funfield/witt\_ring\_sig.sml; do not edit.</sub>
