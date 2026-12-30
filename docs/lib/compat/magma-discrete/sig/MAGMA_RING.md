# signature MAGMA_RING

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 57 of 57 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_ring\_mat\_sig.sml](../../../../../lib/compat/magma/discrete/magma_ring_mat_sig.sml) |

## Synopsis

```sml
signature MAGMA_RING
structure MagmaRing :> MAGMA_RING where type ff = FiniteField.field and type ff_elt = FiniteField.elt and type ff_morphism = FiniteField.morphism and type zn_ring = Zn.ring and type zn_elt = Zn.elem
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRing`](../str/MagmaRing.md) | Magma V2.30 typed compatibility facades for Basic Rings (`H18`\-`H22`, `H26`), Dense Matrices (`H27`), and Sparse Matrices (`H28`). | [lib/compat/magma/discrete/magma\_ring\_mat.sml](../../../../../lib/compat/magma/discrete/magma_ring_mat.sml) |

Magma V2.30 Basic Rings compatibility facade (`H18`\-`H22`, `H26`).

**Equivalents** Magma V2.30 `H18`\-`H22`, `H26` ([`Integers`](#val-integers), [`IntegerRing`](#val-integerring),
[`Rationals`](#val-rationals), [`RealField`](#val-realfield), [`ComplexField`](#val-complexfield), [`FiniteField`](#val-finitefield), [`GF`](#val-gf), [`PrimeRing`](#val-primering),
[`Characteristic`](#val-characteristic), [`IsPrime`](#val-isprime), [`Factorization`](#val-factorization), [`GCD`](#val-gcd), [`LCM`](#val-lcm),
[`ExactQuotient`](#val-exactquotient), [`Modexp`](#val-modexp), [`PrimitiveElement`](#val-primitiveelement), [`ConwayPolynomial`](#val-conwaypolynomial)).

## Interface

<pre>
signature MAGMA_RING =
sig
  type <a href="#type-real_field">real_field</a> = {
    <a href="#fld-real_field.prec">prec</a> : int,
    <a href="#fld-real_field.zero">zero</a> : RealBall.t,
    <a href="#fld-real_field.one">one</a> : RealBall.t,
    <a href="#fld-real_field.fromint">fromInt</a> : IntInf.int -&gt; RealBall.t,
    <a href="#fld-real_field.fromrat">fromRat</a> : Rational.t -&gt; RealBall.t,
    <a href="#fld-real_field.add">add</a> : RealBall.t * RealBall.t -&gt; RealBall.t,
    <a href="#fld-real_field.sub">sub</a> : RealBall.t * RealBall.t -&gt; RealBall.t,
    <a href="#fld-real_field.mul">mul</a> : RealBall.t * RealBall.t -&gt; RealBall.t,
    <a href="#fld-real_field.divide">divide</a> : RealBall.t * RealBall.t -&gt; RealBall.t,
    <a href="#fld-real_field.sqrt">sqrt</a> : RealBall.t -&gt; RealBall.t
  }
  type <a href="#type-complex_field">complex_field</a> = {
    <a href="#fld-complex_field.prec">prec</a> : int,
    <a href="#fld-complex_field.zero">zero</a> : ComplexBall.t,
    <a href="#fld-complex_field.one">one</a> : ComplexBall.t,
    <a href="#fld-complex_field.i">i</a> : ComplexBall.t,
    <a href="#fld-complex_field.fromint">fromInt</a> : IntInf.int -&gt; ComplexBall.t,
    <a href="#fld-complex_field.fromrat">fromRat</a> : Rational.t -&gt; ComplexBall.t,
    <a href="#fld-complex_field.add">add</a> : ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t,
    <a href="#fld-complex_field.sub">sub</a> : ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t,
    <a href="#fld-complex_field.mul">mul</a> : ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t,
    <a href="#fld-complex_field.divide">divide</a> : ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t,
    <a href="#fld-complex_field.conj">conj</a> : ComplexBall.t -&gt; ComplexBall.t
  }
  type <a href="#type-prime_ring">prime_ring</a> = {
    <a href="#fld-prime_ring.characteristic">characteristic</a> : IntInf.int,
    <a href="#fld-prime_ring.iszerochar">isZeroChar</a> : bool,
    <a href="#fld-prime_ring.intring">intRing</a> : IntInf.int RingCtx.ring_ctx,
    <a href="#fld-prime_ring.modring">modRing</a> : Zn.ring option
  }
  type <a href="#type-ff">ff</a>
  eqtype <a href="#type-ff_elt">ff_elt</a>
  type <a href="#type-ff_morphism">ff_morphism</a>
  type <a href="#type-zn_ring">zn_ring</a>
  eqtype <a href="#type-zn_elt">zn_elt</a>
  type <a href="#type-factorization">factorization</a> = FactorInt.factorization
  val <a href="#val-integers">Integers</a> : unit -&gt; IntInf.int RingCtx.euclidean_ctx
  val <a href="#val-integerring">IntegerRing</a> : unit -&gt; IntInf.int RingCtx.ring_ctx
  val <a href="#val-integerringmod">IntegerRingMod</a> : IntInf.int -&gt; zn_ring
  val <a href="#val-residueringcontext">ResidueRingContext</a> : zn_ring -&gt; zn_elt RingCtx.ring_ctx
  val <a href="#val-residuefieldcontext">ResidueFieldContext</a> : zn_ring -&gt; zn_elt RingCtx.field_ctx option
  val <a href="#val-rationals">Rationals</a> : unit -&gt; Rational.t RingCtx.field_ctx
  val <a href="#val-orderedrationals">OrderedRationals</a> : unit -&gt; Rational.t RingCtx.ordered_field_ctx
  val <a href="#val-realfield">RealField</a> : int -&gt; real_field
  val <a href="#val-complexfield">ComplexField</a> : int -&gt; complex_field
  val <a href="#val-finitefield">FiniteField</a> : IntInf.int * int -&gt; ff
  val <a href="#val-gf">GF</a> : IntInf.int * int -&gt; ff
  val <a href="#val-gfprime">GFPrime</a> : IntInf.int -&gt; ff
  val <a href="#val-gfwithpoly">GFWithPoly</a> : IntInf.int * IntInf.int vector -&gt; ff
  val <a href="#val-gfwithhook">GFWithHook</a> : FiniteField.conway_hook -&gt; IntInf.int * int -&gt; ff
  val <a href="#val-fieldcontext">FieldContext</a> : ff -&gt; ff_elt RingCtx.field_ctx
  val <a href="#val-finitefieldcontext">FiniteFieldContext</a> : ff -&gt; ff_elt RingCtx.finite_field_ctx
  val <a href="#val-primering">PrimeRing</a> : 'a RingCtx.ring_ctx -&gt; prime_ring
  val <a href="#val-primefield">PrimeField</a> : ff -&gt; ff
  val <a href="#val-characteristic">Characteristic</a> : 'a RingCtx.ring_ctx -&gt; IntInf.int
  val <a href="#val-isprime">IsPrime</a> : IntInf.int -&gt; bool
  val <a href="#val-isprimepower">IsPrimePower</a> : IntInf.int -&gt; (IntInf.int * int) option
  val <a href="#val-nextprime">NextPrime</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-previousprime">PreviousPrime</a> : IntInf.int -&gt; IntInf.int option
  val <a href="#val-factorization">Factorization</a> : IntInf.int -&gt; factorization
  val <a href="#val-divisors">Divisors</a> : IntInf.int -&gt; IntInf.int vector
  val <a href="#val-eulerphi">EulerPhi</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-moebiusmu">MoebiusMu</a> : IntInf.int -&gt; int
  val <a href="#val-kroneckersymbol">KroneckerSymbol</a> : IntInf.int * IntInf.int -&gt; int
  val <a href="#val-gcd">GCD</a> : IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-xgcd">XGCD</a> : IntInf.int * IntInf.int -&gt; {<a href="#fld-xgcd.g">g</a> : IntInf.int, <a href="#fld-xgcd.u">u</a> : IntInf.int, <a href="#fld-xgcd.v">v</a> : IntInf.int}
  val <a href="#val-lcm">LCM</a> : IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-exactquotient">ExactQuotient</a> : IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-exactquotientctx">ExactQuotientCtx</a> : 'a RingCtx.euclidean_ctx -&gt; 'a * 'a -&gt; 'a option
  val <a href="#val-divrem">DivRem</a> : IntInf.int * IntInf.int -&gt; IntInf.int * IntInf.int
  val <a href="#val-modexp">Modexp</a> : IntInf.int * IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-crt">CRT</a> : (IntInf.int * IntInf.int) * (IntInf.int * IntInf.int) -&gt; (IntInf.int * IntInf.int) option
  val <a href="#val-primitiveroot">PrimitiveRoot</a> : IntInf.int -&gt; IntInf.int option
  val <a href="#val-primitiveelement">PrimitiveElement</a> : ff -&gt; ff_elt
  val <a href="#val-conwaypolynomial">ConwayPolynomial</a> : IntInf.int * int -&gt; IntInf.int vector option
  val <a href="#val-existsconwaypolynomial">ExistsConwayPolynomial</a> : IntInf.int * int -&gt; bool
  val <a href="#val-definingpolynomial">DefiningPolynomial</a> : ff -&gt; IntInf.int vector
  val <a href="#val-embed">Embed</a> : ff * ff -&gt; ff_morphism
  val <a href="#val-frobenius">Frobenius</a> : ff * ff_elt * int -&gt; ff_elt
  val <a href="#val-log">Log</a> : ff * ff_elt * ff_elt -&gt; IntInf.int option
  val <a href="#val-elementorder">ElementOrder</a> : ff * ff_elt -&gt; IntInf.int
  val <a href="#val-traceff">TraceFF</a> : ff * ff_elt -&gt; IntInf.int
  val <a href="#val-normff">NormFF</a> : ff * ff_elt -&gt; IntInf.int
  val <a href="#val-minimalpolynomialff">MinimalPolynomialFF</a> : ff * ff_elt -&gt; IntInf.int vector
end
</pre>

### <a name="type-real_field"></a>`real_field`

```sml
type real_field = {
  prec : int,
  zero : RealBall.t,
  one : RealBall.t,
  fromInt : IntInf.int -> RealBall.t,
  fromRat : Rational.t -> RealBall.t,
  add : RealBall.t * RealBall.t -> RealBall.t,
  sub : RealBall.t * RealBall.t -> RealBall.t,
  mul : RealBall.t * RealBall.t -> RealBall.t,
  divide : RealBall.t * RealBall.t -> RealBall.t,
  sqrt : RealBall.t -> RealBall.t
}
```

Certified real-field arithmetic handle backed by [`RealBall`](../../../math/realinf/str/RealBall.md) at fixed bit precision.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-real_field.prec"></a>`prec` | `int` | Working bit precision. |
| <a name="fld-real_field.zero"></a>`zero` | `RealBall.t` | Exact zero ball. |
| <a name="fld-real_field.one"></a>`one` | `RealBall.t` | Exact one ball. |
| <a name="fld-real_field.fromint"></a>`fromInt` | `IntInf.int -> RealBall.t` | Embeds an exact integer as a ball. |
| <a name="fld-real_field.fromrat"></a>`fromRat` | `Rational.t -> RealBall.t` | Encloses an exact rational at `prec` bits. |
| <a name="fld-real_field.add"></a>`add` | `RealBall.t * RealBall.t -> RealBall.t` | Certified ball addition at `prec` bits. |
| <a name="fld-real_field.sub"></a>`sub` | `RealBall.t * RealBall.t -> RealBall.t` | Certified ball subtraction at `prec` bits. |
| <a name="fld-real_field.mul"></a>`mul` | `RealBall.t * RealBall.t -> RealBall.t` | Certified ball multiplication at `prec` bits. |
| <a name="fld-real_field.divide"></a>`divide` | `RealBall.t * RealBall.t -> RealBall.t` | Certified ball division at `prec` bits. |
| <a name="fld-real_field.sqrt"></a>`sqrt` | `RealBall.t -> RealBall.t` | Certified real square root at `prec` bits. |

### <a name="type-complex_field"></a>`complex_field`

```sml
type complex_field = {
  prec : int,
  zero : ComplexBall.t,
  one : ComplexBall.t,
  i : ComplexBall.t,
  fromInt : IntInf.int -> ComplexBall.t,
  fromRat : Rational.t -> ComplexBall.t,
  add : ComplexBall.t * ComplexBall.t -> ComplexBall.t,
  sub : ComplexBall.t * ComplexBall.t -> ComplexBall.t,
  mul : ComplexBall.t * ComplexBall.t -> ComplexBall.t,
  divide : ComplexBall.t * ComplexBall.t -> ComplexBall.t,
  conj : ComplexBall.t -> ComplexBall.t
}
```

Certified complex-field arithmetic handle backed by [`ComplexBall`](../../../math/realinf/str/ComplexBall.md) at fixed bit precision.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complex_field.prec"></a>`prec` | `int` | Working bit precision. |
| <a name="fld-complex_field.zero"></a>`zero` | `ComplexBall.t` | Exact complex zero ball. |
| <a name="fld-complex_field.one"></a>`one` | `ComplexBall.t` | Exact complex one ball. |
| <a name="fld-complex_field.i"></a>`i` | `ComplexBall.t` | Exact imaginary unit `i`. |
| <a name="fld-complex_field.fromint"></a>`fromInt` | `IntInf.int -> ComplexBall.t` | Embeds an exact integer as a complex ball. |
| <a name="fld-complex_field.fromrat"></a>`fromRat` | `Rational.t -> ComplexBall.t` | Encloses a real rational as a complex ball. |
| <a name="fld-complex_field.add"></a>`add` | `ComplexBall.t * ComplexBall.t -> ComplexBall.t` | Certified complex addition at `prec` bits. |
| <a name="fld-complex_field.sub"></a>`sub` | `ComplexBall.t * ComplexBall.t -> ComplexBall.t` | Certified complex subtraction at `prec` bits. |
| <a name="fld-complex_field.mul"></a>`mul` | `ComplexBall.t * ComplexBall.t -> ComplexBall.t` | Certified complex multiplication at `prec` bits. |
| <a name="fld-complex_field.divide"></a>`divide` | `ComplexBall.t * ComplexBall.t -> ComplexBall.t` | Certified complex division at `prec` bits. |
| <a name="fld-complex_field.conj"></a>`conj` | `ComplexBall.t -> ComplexBall.t` | Exact complex conjugation. |

### <a name="type-prime_ring"></a>`prime_ring`

```sml
type prime_ring = {
  characteristic : IntInf.int,
  isZeroChar : bool,
  intRing : IntInf.int RingCtx.ring_ctx,
  modRing : Zn.ring option
}
```

Prime subring descriptor for an arbitrary [`RingCtx.ring_ctx`](../../../math/algebra/sig/RING_CTX.md#type-ring_ctx) (`Z` or `Z/mZ`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prime_ring.characteristic"></a>`characteristic` | `IntInf.int` | Ring characteristic `0` or `m > 0`. |
| <a name="fld-prime_ring.iszerochar"></a>`isZeroChar` | `bool` | `true` iff the prime subring is `Z`. |
| <a name="fld-prime_ring.intring"></a>`intRing` | `IntInf.int RingCtx.ring_ctx` | Canonical integer ring context `Z`. |
| <a name="fld-prime_ring.modring"></a>`modRing` | `Zn.ring option` | `SOME (Z/mZ)` when `characteristic > 0`, else `NONE`. |

### <a name="type-ff"></a>`ff`

```sml
type ff
```

Finite field handle ([`FiniteField.field`](../../../math/algebra/sig/FINITE_FIELD_MOD.md#type-field), refined via `where type`).

### <a name="type-ff_elt"></a>`ff_elt`

```sml
eqtype ff_elt
```

Finite field element ([`FiniteField.elt`](../../../math/algebra/sig/FINITE_FIELD_MOD.md#type-elt), refined via `where type`).

### <a name="type-ff_morphism"></a>`ff_morphism`

```sml
type ff_morphism
```

Finite field morphism ([`FiniteField.morphism`](../../../math/algebra/sig/FINITE_FIELD_MOD.md#type-morphism), refined via `where type`).

### <a name="type-zn_ring"></a>`zn_ring`

```sml
type zn_ring
```

Residue class ring `Z/nZ` ([`Zn.ring`](../../../math/algebra/sig/ZN.md#type-ring), refined via `where type`).

### <a name="type-zn_elt"></a>`zn_elt`

```sml
eqtype zn_elt
```

Residue class element ([`Zn.elem`](../../../math/algebra/sig/ZN.md#type-elem), refined via `where type`).

### <a name="type-factorization"></a>`factorization`

```sml
type factorization = FactorInt.factorization
```

Integer prime-power factorization result ([`FactorInt.factorization`](../../../math/nt/sig/FACTOR_INT.md#type-factorization)).

### <a name="val-integers"></a>`Integers`

```sml
val Integers : unit -> IntInf.int RingCtx.euclidean_ctx
```

`Integers ()` returns the Euclidean domain context for `Z`.

### <a name="val-integerring"></a>`IntegerRing`

```sml
val IntegerRing : unit -> IntInf.int RingCtx.ring_ctx
```

`IntegerRing ()` returns the ring context for `Z`.

### <a name="val-integerringmod"></a>`IntegerRingMod`

```sml
val IntegerRingMod : IntInf.int -> zn_ring
```

`IntegerRingMod n` constructs the residue class ring `Z/nZ` (`n >= 1`).

### <a name="val-residueringcontext"></a>`ResidueRingContext`

```sml
val ResidueRingContext : zn_ring -> zn_elt RingCtx.ring_ctx
```

`ResidueRingContext r` exposes `Z/nZ` as a [`RingCtx.ring_ctx`](../../../math/algebra/sig/RING_CTX.md#type-ring_ctx).

### <a name="val-residuefieldcontext"></a>`ResidueFieldContext`

```sml
val ResidueFieldContext : zn_ring -> zn_elt RingCtx.field_ctx option
```

`ResidueFieldContext r` exposes `Z/pZ` as a [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx) when `p` is prime, else `NONE`.

### <a name="val-rationals"></a>`Rationals`

```sml
val Rationals : unit -> Rational.t RingCtx.field_ctx
```

`Rationals ()` returns the field context for `Q`.

### <a name="val-orderedrationals"></a>`OrderedRationals`

```sml
val OrderedRationals : unit -> Rational.t RingCtx.ordered_field_ctx
```

`OrderedRationals ()` returns the ordered field context for `Q`.

### <a name="val-realfield"></a>`RealField`

```sml
val RealField : int -> real_field
```

`RealField prec` constructs a certified real-ball field handle at `prec` bits.

### <a name="val-complexfield"></a>`ComplexField`

```sml
val ComplexField : int -> complex_field
```

`ComplexField prec` constructs a certified complex-ball field handle at `prec` bits.

### <a name="val-finitefield"></a>`FiniteField`

```sml
val FiniteField : IntInf.int * int -> ff
```

`FiniteField (p, n)` constructs `F_{p^n}` using Conway polynomials when available.

### <a name="val-gf"></a>`GF`

```sml
val GF : IntInf.int * int -> ff
```

`GF (p, n)` constructs `F_{p^n}` (alias for [`FiniteField`](#val-finitefield)).

### <a name="val-gfprime"></a>`GFPrime`

```sml
val GFPrime : IntInf.int -> ff
```

`GFPrime p` constructs the prime field `F_p`.

### <a name="val-gfwithpoly"></a>`GFWithPoly`

```sml
val GFWithPoly : IntInf.int * IntInf.int vector -> ff
```

`GFWithPoly (p, coeffs)` constructs `F_p[t]/(P)` from ascending monic irreducible `coeffs`.

### <a name="val-gfwithhook"></a>`GFWithHook`

```sml
val GFWithHook : FiniteField.conway_hook -> IntInf.int * int -> ff
```

`GFWithHook hook (p, n)` constructs `F_{p^n}` consulting Conway lookup `hook`.

### <a name="val-fieldcontext"></a>`FieldContext`

```sml
val FieldContext : ff -> ff_elt RingCtx.field_ctx
```

`FieldContext f` exposes finite field `f` as a [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-finitefieldcontext"></a>`FiniteFieldContext`

```sml
val FiniteFieldContext : ff -> ff_elt RingCtx.finite_field_ctx
```

`FiniteFieldContext f` exposes finite field `f` as a [`RingCtx.finite_field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-finite_field_ctx).

### <a name="val-primering"></a>`PrimeRing`

```sml
val PrimeRing : 'a RingCtx.ring_ctx -> prime_ring
```

`PrimeRing ctx` returns the prime subring descriptor of `ctx` (`Z` or `Z/mZ`).

### <a name="val-primefield"></a>`PrimeField`

```sml
val PrimeField : ff -> ff
```

`PrimeField f` returns the prime subfield `F_p` of finite field `f`.

### <a name="val-characteristic"></a>`Characteristic`

```sml
val Characteristic : 'a RingCtx.ring_ctx -> IntInf.int
```

`Characteristic ctx` returns the characteristic of ring context `ctx`.

### <a name="val-isprime"></a>`IsPrime`

```sml
val IsPrime : IntInf.int -> bool
```

`IsPrime n` proves unconditionally whether integer `n > 1` is prime.

### <a name="val-isprimepower"></a>`IsPrimePower`

```sml
val IsPrimePower : IntInf.int -> (IntInf.int * int) option
```

`IsPrimePower n` returns `SOME (p, k)` if `n = p^k` is a prime power, else `NONE`.

### <a name="val-nextprime"></a>`NextPrime`

```sml
val NextPrime : IntInf.int -> IntInf.int
```

`NextPrime n` returns the smallest prime `p >= n`.

### <a name="val-previousprime"></a>`PreviousPrime`

```sml
val PreviousPrime : IntInf.int -> IntInf.int option
```

`PreviousPrime n` returns `SOME p` for the largest prime `p <= n`, or `NONE` if `n < 2`.

### <a name="val-factorization"></a>`Factorization`

```sml
val Factorization : IntInf.int -> factorization
```

`Factorization n` computes the complete prime-power factorization of integer `n`.

### <a name="val-divisors"></a>`Divisors`

```sml
val Divisors : IntInf.int -> IntInf.int vector
```

`Divisors n` returns all positive divisors of `|n|` in ascending order.

### <a name="val-eulerphi"></a>`EulerPhi`

```sml
val EulerPhi : IntInf.int -> IntInf.int
```

`EulerPhi n` computes Euler's totient `phi(|n|)`.

### <a name="val-moebiusmu"></a>`MoebiusMu`

```sml
val MoebiusMu : IntInf.int -> int
```

`MoebiusMu n` computes the Mobius function `mu(n)` in `{~1, 0, 1}`.

### <a name="val-kroneckersymbol"></a>`KroneckerSymbol`

```sml
val KroneckerSymbol : IntInf.int * IntInf.int -> int
```

`KroneckerSymbol (a, b)` computes the Kronecker-Jacobi-Legendre symbol `(a / b)`.

### <a name="val-gcd"></a>`GCD`

```sml
val GCD : IntInf.int * IntInf.int -> IntInf.int
```

`GCD (a, b)` computes the non-negative greatest common divisor of `a` and `b`.

### <a name="val-xgcd"></a>`XGCD`

```sml
val XGCD : IntInf.int * IntInf.int -> {g : IntInf.int, u : IntInf.int, v : IntInf.int}
```

`XGCD (a, b)` returns `{g, u, v}` with `u * a + v * b = g = gcd (a, b)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xgcd.g"></a>`g` | `IntInf.int` |  |
| <a name="fld-xgcd.u"></a>`u` | `IntInf.int` |  |
| <a name="fld-xgcd.v"></a>`v` | `IntInf.int` |  |

### <a name="val-lcm"></a>`LCM`

```sml
val LCM : IntInf.int * IntInf.int -> IntInf.int
```

`LCM (a, b)` computes the non-negative least common multiple of `a` and `b`.

### <a name="val-exactquotient"></a>`ExactQuotient`

```sml
val ExactQuotient : IntInf.int * IntInf.int -> IntInf.int
```

`ExactQuotient (a, b)` returns `a / b` when `b` divides `a` in `Z`, raising [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) otherwise.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `b` does not divide `a` evenly.

### <a name="val-exactquotientctx"></a>`ExactQuotientCtx`

```sml
val ExactQuotientCtx : 'a RingCtx.euclidean_ctx -> 'a * 'a -> 'a option
```

`ExactQuotientCtx ctx (a, b)` computes exact division `a / b` in Euclidean domain `ctx`, returning `NONE` if inexact.

### <a name="val-divrem"></a>`DivRem`

```sml
val DivRem : IntInf.int * IntInf.int -> IntInf.int * IntInf.int
```

`DivRem (a, b)` returns Euclidean quotient and remainder `(q, r)` for integers `a, b`.

### <a name="val-modexp"></a>`Modexp`

```sml
val Modexp : IntInf.int * IntInf.int * IntInf.int -> IntInf.int
```

`Modexp (a, e, m)` computes `a^e mod m` in `Z/mZ` (`m >= 1`).

### <a name="val-crt"></a>`CRT`

```sml
val CRT : (IntInf.int * IntInf.int) * (IntInf.int * IntInf.int) -> (IntInf.int * IntInf.int) option
```

`CRT ((a1, m1), (a2, m2))` solves `x = a1 (mod m1)` and `x = a2 (mod m2)`, returning `SOME (x, lcm)` or `NONE`.

### <a name="val-primitiveroot"></a>`PrimitiveRoot`

```sml
val PrimitiveRoot : IntInf.int -> IntInf.int option
```

`PrimitiveRoot n` returns the smallest primitive root modulo `n`, or `NONE` if `(Z/nZ)^*` is non-cyclic.

### <a name="val-primitiveelement"></a>`PrimitiveElement`

```sml
val PrimitiveElement : ff -> ff_elt
```

`PrimitiveElement f` returns a multiplicative generator of `f^*`.

### <a name="val-conwaypolynomial"></a>`ConwayPolynomial`

```sml
val ConwayPolynomial : IntInf.int * int -> IntInf.int vector option
```

`ConwayPolynomial (p, n)` returns `SOME coeffs` for the Conway polynomial `C_{p,n}` when tabulated, else `NONE`.

### <a name="val-existsconwaypolynomial"></a>`ExistsConwayPolynomial`

```sml
val ExistsConwayPolynomial : IntInf.int * int -> bool
```

`ExistsConwayPolynomial (p, n)` returns `true` iff `C_{p,n}` is built-in for `(p, n)`.

### <a name="val-definingpolynomial"></a>`DefiningPolynomial`

```sml
val DefiningPolynomial : ff -> IntInf.int vector
```

`DefiningPolynomial f` returns the ascending monic defining polynomial of `f` over `F_p`.

### <a name="val-embed"></a>`Embed`

```sml
val Embed : ff * ff -> ff_morphism
```

`Embed (src, dst)` constructs the canonical finite-field embedding `src -> dst`.

### <a name="val-frobenius"></a>`Frobenius`

```sml
val Frobenius : ff * ff_elt * int -> ff_elt
```

`Frobenius (f, x, k)` computes `x^(p^k)` in finite field `f`.

### <a name="val-log"></a>`Log`

```sml
val Log : ff * ff_elt * ff_elt -> IntInf.int option
```

`Log (f, x, base)` computes discrete logarithm `e >= 0` with `base^e = x`, or `NONE`.

### <a name="val-elementorder"></a>`ElementOrder`

```sml
val ElementOrder : ff * ff_elt -> IntInf.int
```

`ElementOrder (f, x)` computes the multiplicative order of nonzero `x` in `f^*`.

### <a name="val-traceff"></a>`TraceFF`

```sml
val TraceFF : ff * ff_elt -> IntInf.int
```

`TraceFF (f, x)` computes the absolute trace `Tr_{f/F_p}(x)`.

### <a name="val-normff"></a>`NormFF`

```sml
val NormFF : ff * ff_elt -> IntInf.int
```

`NormFF (f, x)` computes the absolute norm `N_{f/F_p}(x)`.

### <a name="val-minimalpolynomialff"></a>`MinimalPolynomialFF`

```sml
val MinimalPolynomialFF : ff * ff_elt -> IntInf.int vector
```

`MinimalPolynomialFF (f, x)` computes the monic minimal polynomial of `x` over `F_p`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_ring\_mat\_sig.sml; do not edit.</sub>
