# signature MAGMA_RNG_GAL

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_GAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_alg\_ext\_sig.sml](../../../../../lib/compat/magma/fields/magma_alg_ext_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_GAL
structure MagmaRngGal :> MAGMA_RNG_GAL where type ring = GaloisRing.ring and type elt = GaloisRing.elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngGal`](../str/MagmaRngGal.md) | Magma V2.30 typed Galois Rings compatibility facade (`H55`). | [lib/compat/magma/fields/magma\_alg\_ext.sml](../../../../../lib/compat/magma/fields/magma_alg_ext.sml) |

Magma V2.30 Galois Rings compatibility facade (`H55`).

**Equivalents** Magma V2.30 H55 [`GaloisRing`](#val-galoisring), `TeichmullerSystem`,
[`FrobeniusImage`](#val-frobeniusimage), [`ResidueField`](#val-residuefield), [`Trace`](#val-trace), [`Norm`](#val-norm).

## Interface

<pre>
signature MAGMA_RNG_GAL =
sig
  type <a href="#type-ring">ring</a>
  eqtype <a href="#type-elt">elt</a>
  val <a href="#val-galoisring">GaloisRing</a> : IntInf.int * int * int -&gt; ring
  val <a href="#val-galoisringfrompoly">GaloisRingFromPoly</a> : IntInf.int * int * IntInf.int vector -&gt; ring
  val <a href="#val-prime">Prime</a> : ring -&gt; IntInf.int
  val <a href="#val-precision">Precision</a> : ring -&gt; int
  val <a href="#val-degree">Degree</a> : ring -&gt; int
  val <a href="#val-order">Order</a> : ring -&gt; IntInf.int
  val <a href="#val-definingpolynomial">DefiningPolynomial</a> : ring -&gt; IntInf.int vector
  val <a href="#val-residuefield">ResidueField</a> : ring -&gt; FiniteField.field
  val <a href="#val-zero">Zero</a> : ring -&gt; elt
  val <a href="#val-one">One</a> : ring -&gt; elt
  val <a href="#val-generator">Generator</a> : ring -&gt; elt
  val <a href="#val-fromint">FromInt</a> : ring * IntInf.int -&gt; elt
  val <a href="#val-isunit">IsUnit</a> : ring * elt -&gt; bool
  val <a href="#val-valuation">Valuation</a> : ring * elt -&gt; int option
  val <a href="#val-add">Add</a> : ring * elt * elt -&gt; elt
  val <a href="#val-sub">Sub</a> : ring * elt * elt -&gt; elt
  val <a href="#val-neg">Neg</a> : ring * elt -&gt; elt
  val <a href="#val-mul">Mul</a> : ring * elt * elt -&gt; elt
  val <a href="#val-invopt">InvOpt</a> : ring * elt -&gt; elt option
  val <a href="#val-pow">Pow</a> : ring * elt * IntInf.int -&gt; elt
  val <a href="#val-reducetoresidue">ReduceToResidue</a> : ring * elt -&gt; FiniteField.elt
  val <a href="#val-teichmullerlift">TeichmullerLift</a> : ring * FiniteField.elt -&gt; elt
  val <a href="#val-frobeniusimage">FrobeniusImage</a> : ring * elt * int -&gt; elt
  val <a href="#val-trace">Trace</a> : ring * elt -&gt; IntInf.int
  val <a href="#val-norm">Norm</a> : ring * elt -&gt; IntInf.int
  val <a href="#val-tostring">ToString</a> : ring * string * elt -&gt; string
  val <a href="#val-ringcontext">RingContext</a> : ring -&gt; elt RingCtx.ring_ctx
end
</pre>

### <a name="type-ring"></a>`ring`

```sml
type ring
```

Galois ring handle `GR(p^k, r)` ([`GaloisRing.ring`](../../../math/algebra/sig/GALOIS_RING.md#type-ring)).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Galois ring element ([`GaloisRing.elt`](../../../math/algebra/sig/GALOIS_RING.md#type-elt)).

### <a name="val-galoisring"></a>`GaloisRing`

```sml
val GaloisRing : IntInf.int * int * int -> ring
```

`GaloisRing (p, k, r)` constructs `GR(p^k, r)`.

### <a name="val-galoisringfrompoly"></a>`GaloisRingFromPoly`

```sml
val GaloisRingFromPoly : IntInf.int * int * IntInf.int vector -> ring
```

`GaloisRingFromPoly (p, k, coeffs)` constructs `(Z/p^k Z)[t]/(f)`.

### <a name="val-prime"></a>`Prime`

```sml
val Prime : ring -> IntInf.int
```

`Prime r` returns `p`.

### <a name="val-precision"></a>`Precision`

```sml
val Precision : ring -> int
```

`Precision r` returns `k`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : ring -> int
```

`Degree r` returns `r`.

### <a name="val-order"></a>`Order`

```sml
val Order : ring -> IntInf.int
```

`Order r` returns `p^(k*r)`.

### <a name="val-definingpolynomial"></a>`DefiningPolynomial`

```sml
val DefiningPolynomial : ring -> IntInf.int vector
```

`DefiningPolynomial r` returns the defining polynomial coefficients mod `p^k`.

### <a name="val-residuefield"></a>`ResidueField`

```sml
val ResidueField : ring -> FiniteField.field
```

`ResidueField r` returns `F_{p^r}`.

### <a name="val-zero"></a>`Zero`

```sml
val Zero : ring -> elt
```

`Zero r` returns `0`.

### <a name="val-one"></a>`One`

```sml
val One : ring -> elt
```

`One r` returns `1`.

### <a name="val-generator"></a>`Generator`

```sml
val Generator : ring -> elt
```

`Generator r` returns `t mod f(t)`.

### <a name="val-fromint"></a>`FromInt`

```sml
val FromInt : ring * IntInf.int -> elt
```

`FromInt (r, n)` embeds integer `n` into `r`.

### <a name="val-isunit"></a>`IsUnit`

```sml
val IsUnit : ring * elt -> bool
```

`IsUnit (r, x)` tests whether `x` is invertible in `r`.

### <a name="val-valuation"></a>`Valuation`

```sml
val Valuation : ring * elt -> int option
```

`Valuation (r, x)` returns `SOME v` or `NONE` if `x = 0`.

### <a name="val-add"></a>`Add`

```sml
val Add : ring * elt * elt -> elt
```

`Add (r, a, b)` returns `a + b`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : ring * elt * elt -> elt
```

`Sub (r, a, b)` returns `a - b`.

### <a name="val-neg"></a>`Neg`

```sml
val Neg : ring * elt -> elt
```

`Neg (r, a)` returns `-a`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : ring * elt * elt -> elt
```

`Mul (r, a, b)` returns `a * b`.

### <a name="val-invopt"></a>`InvOpt`

```sml
val InvOpt : ring * elt -> elt option
```

`InvOpt (r, a)` returns `SOME (a^-1)` if unit, else `NONE`.

### <a name="val-pow"></a>`Pow`

```sml
val Pow : ring * elt * IntInf.int -> elt
```

`Pow (r, a, n)` computes `a^n`.

### <a name="val-reducetoresidue"></a>`ReduceToResidue`

```sml
val ReduceToResidue : ring * elt -> FiniteField.elt
```

`ReduceToResidue (r, x)` projects `x` to `F_{p^r}`.

### <a name="val-teichmullerlift"></a>`TeichmullerLift`

```sml
val TeichmullerLift : ring * FiniteField.elt -> elt
```

`TeichmullerLift (r, y)` lifts `y in F_{p^r}` to the Teichmuller representative in `r`.

### <a name="val-frobeniusimage"></a>`FrobeniusImage`

```sml
val FrobeniusImage : ring * elt * int -> elt
```

`FrobeniusImage (r, x, e)` applies the `e`\-th Frobenius power in `r`.

### <a name="val-trace"></a>`Trace`

```sml
val Trace : ring * elt -> IntInf.int
```

`Trace (r, x)` returns `Tr(x) mod p^k`.

### <a name="val-norm"></a>`Norm`

```sml
val Norm : ring * elt -> IntInf.int
```

`Norm (r, x)` returns `N(x) mod p^k`.

### <a name="val-tostring"></a>`ToString`

```sml
val ToString : ring * string * elt -> string
```

`ToString (r, varName, x)` formats `x` in ASCII notation.

### <a name="val-ringcontext"></a>`RingContext`

```sml
val RingContext : ring -> elt RingCtx.ring_ctx
```

`RingContext r` exposes `r` as a [`RingCtx.ring_ctx`](../../../math/algebra/sig/RING_CTX.md#type-ring_ctx).

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_alg\_ext\_sig.sml; do not edit.</sub>
