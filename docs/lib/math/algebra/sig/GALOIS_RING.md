# signature GALOIS_RING

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; **GALOIS_RING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/galois\_ring\_sig.sml](../../../../../lib/math/algebra/galois_ring_sig.sml) |

## Synopsis

```sml
signature GALOIS_RING
structure GaloisRing :> GALOIS_RING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GaloisRing`](../str/GaloisRing.md) |  | [lib/math/algebra/galois\_ring.sml](../../../../../lib/math/algebra/galois_ring.sml) |

Finite Galois rings `GR(p^k, r) = (Z/p^k Z)[t]/(f(t))` where `f` is monic
of degree `r` and irreducible modulo `p`, including Teichmuller lifts,
Frobenius automorphisms, trace/norm, and residue-field reduction.

**Equivalents** Magma [`GaloisRing`](../str/GaloisRing.md), `TeichmullerSystem`, `FrobeniusImage`,
`ResidueField`; SageMath [`GaloisRing`](../str/GaloisRing.md).

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Element arithmetic and structure](#element-arithmetic-and-structure)

## Interface

<pre>
signature GALOIS_RING =
sig
  type <a href="#type-ring">ring</a>
  eqtype <a href="#type-elt">elt</a>
  val <a href="#val-init">init</a> : IntInf.int * int * int -&gt; ring
  val <a href="#val-frompoly">fromPoly</a> : IntInf.int * int * IntInf.int vector -&gt; ring
  val <a href="#val-prime">prime</a> : ring -&gt; IntInf.int
  val <a href="#val-precision">precision</a> : ring -&gt; int
  val <a href="#val-degree">degree</a> : ring -&gt; int
  val <a href="#val-order">order</a> : ring -&gt; IntInf.int
  val <a href="#val-moduluspoly">modulusPoly</a> : ring -&gt; IntInf.int vector
  val <a href="#val-residuefield">residueField</a> : ring -&gt; FiniteField.field
  val <a href="#val-zero">zero</a> : ring -&gt; elt
  val <a href="#val-one">one</a> : ring -&gt; elt
  val <a href="#val-gen">gen</a> : ring -&gt; elt
  val <a href="#val-ofint">ofInt</a> : ring * IntInf.int -&gt; elt
  val <a href="#val-fromcoeffs">fromCoeffs</a> : ring * IntInf.int vector -&gt; elt
  val <a href="#val-tocoeffs">toCoeffs</a> : ring * elt -&gt; IntInf.int vector
  val <a href="#val-iszero">isZero</a> : elt -&gt; bool
  val <a href="#val-isunit">isUnit</a> : ring * elt -&gt; bool
  val <a href="#val-valuation">valuation</a> : ring * elt -&gt; int option
  val <a href="#val-add">add</a> : ring * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : ring * elt * elt -&gt; elt
  val <a href="#val-neg">neg</a> : ring * elt -&gt; elt
  val <a href="#val-mul">mul</a> : ring * elt * elt -&gt; elt
  val <a href="#val-invopt">invOpt</a> : ring * elt -&gt; elt option
  val <a href="#val-pow">pow</a> : ring * elt * IntInf.int -&gt; elt
  val <a href="#val-reducetoresidue">reduceToResidue</a> : ring * elt -&gt; FiniteField.elt
  val <a href="#val-teichmullerlift">teichmullerLift</a> : ring * FiniteField.elt -&gt; elt
  val <a href="#val-frobenius">frobenius</a> : ring * elt * int -&gt; elt
  val <a href="#val-trace">trace</a> : ring * elt -&gt; IntInf.int
  val <a href="#val-norm">norm</a> : ring * elt -&gt; IntInf.int
  val <a href="#val-tostring">toString</a> : ring * string * elt -&gt; string
  val <a href="#val-ringctx">ringCtx</a> : ring -&gt; elt RingCtx.ring_ctx
end
</pre>

## Types

### <a name="type-ring"></a>`ring`

```sml
type ring
```

Handle for Galois ring `GR(p^k, r)`.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Element of `GR(p^k, r)`.

## Construction and inspection

### <a name="val-init"></a>`init`

```sml
val init : IntInf.int * int * int -> ring
```

`init (p, k, r)` constructs `GR(p^k, r)` using a canonical lift of the Conway/irreducible polynomial of degree `r` over `F_p`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 1` or `r < 1`.

**Equivalents** Magma `GaloisRing(p, k, r)`.

### <a name="val-frompoly"></a>`fromPoly`

```sml
val fromPoly : IntInf.int * int * IntInf.int vector -> ring
```

`fromPoly (p, k, coeffs)` constructs `(Z/p^k Z)[t]/(f)` from monic ascending `coeffs` irreducible modulo `p`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `NotPrime`, `NotIrreducible`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain).

### <a name="val-prime"></a>`prime`

```sml
val prime : ring -> IntInf.int
```

`prime r` returns the prime `p`.

### <a name="val-precision"></a>`precision`

```sml
val precision : ring -> int
```

`precision r` returns the exponent `k` (`characteristic = p^k`).

### <a name="val-degree"></a>`degree`

```sml
val degree : ring -> int
```

`degree r` returns the extension degree `r`.

### <a name="val-order"></a>`order`

```sml
val order : ring -> IntInf.int
```

`order r` returns the cardinality `p^(k*r)`.

### <a name="val-moduluspoly"></a>`modulusPoly`

```sml
val modulusPoly : ring -> IntInf.int vector
```

`modulusPoly r` returns the defining monic polynomial coefficients modulo `p^k` (ascending).

### <a name="val-residuefield"></a>`residueField`

```sml
val residueField : ring -> FiniteField.field
```

`residueField r` returns the residue finite field `GR(p^k, r) / (p) = F_{p^r}`.

## Element arithmetic and structure

### <a name="val-zero"></a>`zero`

```sml
val zero : ring -> elt
```

`zero r` returns `0` in `r`.

### <a name="val-one"></a>`one`

```sml
val one : ring -> elt
```

`one r` returns `1` in `r`.

### <a name="val-gen"></a>`gen`

```sml
val gen : ring -> elt
```

`gen r` returns the canonical generator `t mod f(t)`.

### <a name="val-ofint"></a>`ofInt`

```sml
val ofInt : ring * IntInf.int -> elt
```

`ofInt (r, n)` embeds integer `n` into `r`.

### <a name="val-fromcoeffs"></a>`fromCoeffs`

```sml
val fromCoeffs : ring * IntInf.int vector -> elt
```

`fromCoeffs (r, cs)` creates an element from ascending integer coefficients reduced modulo `(p^k, f)`.

### <a name="val-tocoeffs"></a>`toCoeffs`

```sml
val toCoeffs : ring * elt -> IntInf.int vector
```

`toCoeffs (r, x)` extracts canonical ascending coefficients in `[0, p^k)`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : elt -> bool
```

`isZero x` tests whether `x = 0`.

### <a name="val-isunit"></a>`isUnit`

```sml
val isUnit : ring * elt -> bool
```

`isUnit (r, x)` tests whether `x` is invertible in `r` (nonzero modulo `p`).

### <a name="val-valuation"></a>`valuation`

```sml
val valuation : ring * elt -> int option
```

`valuation (r, x)` returns `SOME v` (`0 <= v < k`) with `p^v || x`, or `NONE` if `isZero x`.

### <a name="val-add"></a>`add`

```sml
val add : ring * elt * elt -> elt
```

`add (r, a, b)` computes `a + b` in `r`.

### <a name="val-sub"></a>`sub`

```sml
val sub : ring * elt * elt -> elt
```

`sub (r, a, b)` computes `a - b` in `r`.

### <a name="val-neg"></a>`neg`

```sml
val neg : ring * elt -> elt
```

`neg (r, a)` computes `-a` in `r`.

### <a name="val-mul"></a>`mul`

```sml
val mul : ring * elt * elt -> elt
```

`mul (r, a, b)` computes `a * b` in `r`.

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : ring * elt -> elt option
```

`invOpt (r, a)` returns `SOME (a^-1)` if `a` is a unit, else `NONE`.

### <a name="val-pow"></a>`pow`

```sml
val pow : ring * elt * IntInf.int -> elt
```

`pow (r, a, n)` computes `a^n` (`n < 0` requires unit `a`).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DivByZero` if `n < 0` and `a` is not a unit.

### <a name="val-reducetoresidue"></a>`reduceToResidue`

```sml
val reduceToResidue : ring * elt -> FiniteField.elt
```

`reduceToResidue (r, x)` projects `x` to `residueField r`.

### <a name="val-teichmullerlift"></a>`teichmullerLift`

```sml
val teichmullerLift : ring * FiniteField.elt -> elt
```

`teichmullerLift (r, y)` lifts `y in F_{p^r}` to the unique `(p^r - 1)`\-th root of unity (or `0`) in `r`.

**Equivalents** Magma `TeichmullerSystem`.

### <a name="val-frobenius"></a>`frobenius`

```sml
val frobenius : ring * elt * int -> elt
```

`frobenius (r, x, e)` applies the `e`\-th power of the Frobenius automorphism of `GR(p^k, r)` over `Z/p^k Z`.

**Equivalents** Magma `FrobeniusImage`.

### <a name="val-trace"></a>`trace`

```sml
val trace : ring * elt -> IntInf.int
```

`trace (r, x)` returns `Tr_{GR(p^k,r)/(Z/p^k Z)}(x)` as an integer in `[0, p^k)`.

### <a name="val-norm"></a>`norm`

```sml
val norm : ring * elt -> IntInf.int
```

`norm (r, x)` returns `N_{GR(p^k,r)/(Z/p^k Z)}(x)` as an integer in `[0, p^k)`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : ring * string * elt -> string
```

`toString (r, varName, x)` renders `x` as a canonical polynomial string in `varName`.

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : ring -> elt RingCtx.ring_ctx
```

`ringCtx r` exposes `r` as a first-class commutative [`RingCtx.ring_ctx`](../sig/RING_CTX.md#type-ring_ctx).

---

<sub>Generated by runedoc from lib/math/algebra/galois\_ring\_sig.sml; do not edit.</sub>
