# signature CYC_FIELD

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; **CYC_FIELD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 50 of 50 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/cyc\_field\_sig.sml](../../../../../lib/math/nf/cyc_field_sig.sml) |

## Synopsis

```sml
signature CYC_FIELD
structure CycField :> CYC_FIELD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CycField`](../str/CycField.md) |  | [lib/math/nf/cyc\_field.sml](../../../../../lib/math/nf/cyc_field.sml) |

Dedicated cyclotomic number fields `Q(zeta_m)` with dense and sparse
arithmetic, conductor minimization, complex conjugation, Galois automorphisms,
certified complex embeddings, real subfields, and [`Nf`](../str/Nf.md) / [`RingCtx`](../../algebra/str/RingCtx.md) bridges.

Implements exact arithmetic modulo the `m`\-th cyclotomic polynomial
`Phi_m(x)` (`SpecialPoly.cyclo m`), exact minimal conductor computation via
Galois fixed-field subgroups of `(Z/mZ)^*`, canonical embeddings
`Q(zeta_m) -> Q(zeta_{m*n})`, maximal totally real subfields
`Q(zeta_m + zeta_m^-1)`, and certified [`ComplexBall`](../../realinf/str/ComplexBall.md) evaluations via
[`RealElem.sinCosPi`](../../realinf/sig/REAL_ELEM.md#val-sincospi).

**Equivalents** Magma V2.30 H38 `CyclotomicField`, `Conductor`,
`ComplexConjugate`, `Automorphisms`, `RealSubfield`, `IsReal`, `Norm`,
`Trace`, `MinimalPolynomial`; GAP `CF`, `E`, `Conductor`, `GaloisCyc`,
`ComplexConjugate`; PARI/GP `polcyclo`.

## Contents

[Types](#types) &middot;
[Field construction and inspection](#field-construction-and-inspection) &middot;
[Element construction, conversions, and predicates](#element-construction-conversions-and-predicates) &middot;
[Field arithmetic](#field-arithmetic) &middot;
[Conjugation, Galois automorphisms, norms, traces, and conductors](#conjugation-galois-automorphisms-norms-traces-and-conductors) &middot;
[Subfields, embeddings, complex balls, and domain adapters](#subfields-embeddings-complex-balls-and-domain-adapters)

## Interface

<pre>
signature CYC_FIELD =
sig
  type <a href="#type-field">field</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-real_subfield">real_subfield</a> = {
    <a href="#fld-real_subfield.poly">poly</a> : IntPoly.t,
    <a href="#fld-real_subfield.nf">nf</a> : Nf.t,
    <a href="#fld-real_subfield.generator">generator</a> : elt,
    <a href="#fld-real_subfield.embed">embed</a> : (Nf.elt, elt) MathMap.hom
  }
  val <a href="#val-init">init</a> : int -&gt; field
  val <a href="#val-order">order</a> : field -&gt; int
  val <a href="#val-fieldconductor">fieldConductor</a> : field -&gt; int
  val <a href="#val-degree">degree</a> : field -&gt; int
  val <a href="#val-cyclopoly">cycloPoly</a> : field -&gt; IntPoly.t
  val <a href="#val-zero">zero</a> : field -&gt; elt
  val <a href="#val-one">one</a> : field -&gt; elt
  val <a href="#val-zeta">zeta</a> : field -&gt; elt
  val <a href="#val-zetapow">zetaPow</a> : field * int -&gt; elt
  val <a href="#val-fromint">fromInt</a> : field * IntInf.int -&gt; elt
  val <a href="#val-fromrat">fromRat</a> : field * Rational.t -&gt; elt
  val <a href="#val-frompoly">fromPoly</a> : field * RatPoly.t -&gt; elt
  val <a href="#val-fromsparse">fromSparse</a> : field * (int * Rational.t) list -&gt; elt
  val <a href="#val-topoly">toPoly</a> : elt -&gt; RatPoly.t
  val <a href="#val-tosparse">toSparse</a> : elt -&gt; (int * Rational.t) list
  val <a href="#val-iszero">isZero</a> : elt -&gt; bool
  val <a href="#val-equal">equal</a> : elt * elt -&gt; bool
  val <a href="#val-compare">compare</a> : elt * elt -&gt; order
  val <a href="#val-tostring">toString</a> : field * elt -&gt; string
  val <a href="#val-add">add</a> : field * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : field * elt * elt -&gt; elt
  val <a href="#val-neg">neg</a> : field * elt -&gt; elt
  val <a href="#val-scale">scale</a> : field * Rational.t * elt -&gt; elt
  val <a href="#val-mul">mul</a> : field * elt * elt -&gt; elt
  val <a href="#val-inv">inv</a> : field * elt -&gt; elt
  val <a href="#val-divf">divF</a> : field * elt * elt -&gt; elt
  val <a href="#val-pow">pow</a> : field * elt * IntInf.int -&gt; elt
  val <a href="#val-complexconjugate">complexConjugate</a> : field * elt -&gt; elt
  val <a href="#val-galoisaut">galoisAut</a> : field * int -&gt; elt -&gt; elt
  val <a href="#val-galoisauthom">galoisAutHom</a> : field * int -&gt; (elt, elt) MathMap.hom
  val <a href="#val-galoisgroupexps">galoisGroupExps</a> : field -&gt; int list
  val <a href="#val-isreal">isReal</a> : field * elt -&gt; bool
  val <a href="#val-isrational">isRational</a> : field * elt -&gt; bool
  val <a href="#val-torationalopt">toRationalOpt</a> : field * elt -&gt; Rational.t option
  val <a href="#val-conductor">conductor</a> : field * elt -&gt; int
  val <a href="#val-minimizeconductor">minimizeConductor</a> : field * elt -&gt; field * elt
  val <a href="#val-trace">trace</a> : field * elt -&gt; Rational.t
  val <a href="#val-norm">norm</a> : field * elt -&gt; Rational.t
  val <a href="#val-charpoly">charPoly</a> : field * elt -&gt; RatPoly.t
  val <a href="#val-minpoly">minPoly</a> : field * elt -&gt; RatPoly.t
  val <a href="#val-realsubfield">realSubfield</a> : field * int -&gt; real_subfield
  val <a href="#val-embedinhigher">embedInHigher</a> : field * field -&gt; (elt, elt) MathMap.hom
  val <a href="#val-embedelem">embedElem</a> : field * field * elt -&gt; elt
  val <a href="#val-complexembedding">complexEmbedding</a> : int -&gt; field * int * elt -&gt; ComplexBall.t
  val <a href="#val-allcomplexembeddings">allComplexEmbeddings</a> : int -&gt; field * elt -&gt; (int * ComplexBall.t) list
  val <a href="#val-tonf">toNf</a> : field * int -&gt; {<a href="#fld-tonf.nf">nf</a> : Nf.t, <a href="#fld-tonf.iso">iso</a> : (elt, Nf.elt) MathMap.iso}
  val <a href="#val-fieldctx">fieldCtx</a> : field -&gt; elt RingCtx.field_ctx
end
</pre>

## Types

### <a name="type-field"></a>`field`

```sml
type field
```

Handle for a cyclotomic field `Q(zeta_m)` with defining polynomial `Phi_m(x)`.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Exact element of `Q(zeta_m)` stored reduced modulo `Phi_m(x)`.

### <a name="type-real_subfield"></a>`real_subfield`

```sml
type real_subfield = {
  poly : IntPoly.t,
  nf : Nf.t,
  generator : elt,
  embed : (Nf.elt, elt) MathMap.hom
}
```

Maximal totally real subfield `Q(zeta_m + zeta_m^-1)` with embedding into `Q(zeta_m)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-real_subfield.poly"></a>`poly` | `IntPoly.t` | Monic irreducible defining polynomial of `zeta_m + zeta_m^-1`. |
| <a name="fld-real_subfield.nf"></a>`nf` | `Nf.t` | Number field handle for `Q(zeta_m + zeta_m^-1)`. |
| <a name="fld-real_subfield.generator"></a>`generator` | `elt` | Image `zeta_m + zeta_m^-1` in `Q(zeta_m)`. |
| <a name="fld-real_subfield.embed"></a>`embed` | `(Nf.elt, elt) MathMap.hom` | Canonical field embedding `Q(zeta_m)^+ -> Q(zeta_m)`. |

## Field construction and inspection

### <a name="val-init"></a>`init`

```sml
val init : int -> field
```

`init m` constructs the cyclotomic field `Q(zeta_m)` for `m >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 1`.

**Equivalents** Magma V2.30 H38 `CyclotomicField`; GAP `CF`.

### <a name="val-order"></a>`order`

```sml
val order : field -> int
```

`order cf` returns the cyclotomic order `m` of `cf = Q(zeta_m)`.

**Equivalents** Magma V2.30 H38 `CyclotomicOrder`.

### <a name="val-fieldconductor"></a>`fieldConductor`

```sml
val fieldConductor : field -> int
```

`fieldConductor cf` returns the canonical conductor of `cf` (`m div 2` when `m mod 4 = 2`, else `m`).

**Equivalents** Magma V2.30 H38 `Conductor`; GAP `Conductor`.

### <a name="val-degree"></a>`degree`

```sml
val degree : field -> int
```

`degree cf` returns `[Q(zeta_m) : Q] = phi(m)`.

### <a name="val-cyclopoly"></a>`cycloPoly`

```sml
val cycloPoly : field -> IntPoly.t
```

`cycloPoly cf` returns the defining cyclotomic polynomial `Phi_m(x)` in `Z[x]`.

**Equivalents** PARI/GP `polcyclo`.

## Element construction, conversions, and predicates

### <a name="val-zero"></a>`zero`

```sml
val zero : field -> elt
```

`zero cf` returns `0` in `cf`.

### <a name="val-one"></a>`one`

```sml
val one : field -> elt
```

`one cf` returns `1` in `cf`.

### <a name="val-zeta"></a>`zeta`

```sml
val zeta : field -> elt
```

`zeta cf` returns the canonical primitive `m`\-th root of unity `zeta_m = exp(2*pi*i/m)`.

**Equivalents** GAP `E`.

### <a name="val-zetapow"></a>`zetaPow`

```sml
val zetaPow : field * int -> elt
```

`zetaPow (cf, k)` returns `zeta_m^k` for any signed integer `k`.

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : field * IntInf.int -> elt
```

`fromInt (cf, n)` embeds integer `n` into `cf`.

### <a name="val-fromrat"></a>`fromRat`

```sml
val fromRat : field * Rational.t -> elt
```

`fromRat (cf, q)` embeds rational `q` into `cf`.

### <a name="val-frompoly"></a>`fromPoly`

```sml
val fromPoly : field * RatPoly.t -> elt
```

`fromPoly (cf, p)` constructs `p(zeta_m)` reduced modulo `Phi_m(x)`.

### <a name="val-fromsparse"></a>`fromSparse`

```sml
val fromSparse : field * (int * Rational.t) list -> elt
```

`fromSparse (cf, terms)` constructs `sum c_k * zeta_m^k` from sparse `(exponent, coeff)` pairs.

### <a name="val-topoly"></a>`toPoly`

```sml
val toPoly : elt -> RatPoly.t
```

`toPoly a` returns the canonical polynomial representative of `a` of degree `< phi(m)`.

### <a name="val-tosparse"></a>`toSparse`

```sml
val toSparse : elt -> (int * Rational.t) list
```

`toSparse a` returns the nonzero `(exponent, coeff)` terms of `a` in ascending exponent order.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : elt -> bool
```

`isZero a` returns `true` iff `a = 0`.

### <a name="val-equal"></a>`equal`

```sml
val equal : elt * elt -> bool
```

`equal (a, b)` tests exact equality of two elements of the same cyclotomic field.

### <a name="val-compare"></a>`compare`

```sml
val compare : elt * elt -> order
```

`compare (a, b)` compares two elements of the same cyclotomic field deterministically.

### <a name="val-tostring"></a>`toString`

```sml
val toString : field * elt -> string
```

`toString (cf, a)` formats `a` in canonical ASCII notation using `zeta_m`.

## Field arithmetic

### <a name="val-add"></a>`add`

```sml
val add : field * elt * elt -> elt
```

`add (cf, a, b)` computes `a + b` in `cf`.

### <a name="val-sub"></a>`sub`

```sml
val sub : field * elt * elt -> elt
```

`sub (cf, a, b)` computes `a - b` in `cf`.

### <a name="val-neg"></a>`neg`

```sml
val neg : field * elt -> elt
```

`neg (cf, a)` computes `-a` in `cf`.

### <a name="val-scale"></a>`scale`

```sml
val scale : field * Rational.t * elt -> elt
```

`scale (cf, q, a)` computes `q * a` for rational scalar `q`.

### <a name="val-mul"></a>`mul`

```sml
val mul : field * elt * elt -> elt
```

`mul (cf, a, b)` computes `a * b` in `cf`.

### <a name="val-inv"></a>`inv`

```sml
val inv : field * elt -> elt
```

`inv (cf, a)` computes `a^-1` in `cf`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero a`.

### <a name="val-divf"></a>`divF`

```sml
val divF : field * elt * elt -> elt
```

`divF (cf, a, b)` computes `a / b` in `cf`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero b`.

### <a name="val-pow"></a>`pow`

```sml
val pow : field * elt * IntInf.int -> elt
```

`pow (cf, a, e)` computes `a^e` for any signed integer `e`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `e < 0` and `isZero a`.

## Conjugation, Galois automorphisms, norms, traces, and conductors

### <a name="val-complexconjugate"></a>`complexConjugate`

```sml
val complexConjugate : field * elt -> elt
```

`complexConjugate (cf, a)` applies complex conjugation `zeta_m |-> zeta_m^-1` to `a`.

**Equivalents** Magma V2.30 H38 `ComplexConjugate`; GAP `ComplexConjugate`.

### <a name="val-galoisaut"></a>`galoisAut`

```sml
val galoisAut : field * int -> elt -> elt
```

`galoisAut (cf, k)` returns the Galois automorphism `sigma_k : zeta_m |-> zeta_m^k` for `gcd (k, m) = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gcd (k, m) <> 1`.

**Equivalents** Magma V2.30 H38 `Automorphisms`; GAP `GaloisCyc`.

### <a name="val-galoisauthom"></a>`galoisAutHom`

```sml
val galoisAutHom : field * int -> (elt, elt) MathMap.hom
```

`galoisAutHom (cf, k)` exposes `sigma_k` as a first-class `FieldHom` [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gcd (k, m) <> 1`.

### <a name="val-galoisgroupexps"></a>`galoisGroupExps`

```sml
val galoisGroupExps : field -> int list
```

`galoisGroupExps cf` returns all residues `k in [1, m]` with `gcd (k, m) = 1` in ascending order.

### <a name="val-isreal"></a>`isReal`

```sml
val isReal : field * elt -> bool
```

`isReal (cf, a)` returns `true` iff `a` equals its complex conjugate.

**Equivalents** Magma V2.30 H38 `IsReal`.

### <a name="val-isrational"></a>`isRational`

```sml
val isRational : field * elt -> bool
```

`isRational (cf, a)` returns `true` iff `a` belongs to `Q`.

### <a name="val-torationalopt"></a>`toRationalOpt`

```sml
val toRationalOpt : field * elt -> Rational.t option
```

`toRationalOpt (cf, a)` returns `SOME q` if `a = q in Q`, else `NONE`.

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : field * elt -> int
```

`conductor (cf, a)` returns the minimal conductor `m'` (`m' mod 4 <> 2`) such that `a in Q(zeta_{m'})`.

**Equivalents** Magma V2.30 H38 `Conductor`; GAP `Conductor`.

### <a name="val-minimizeconductor"></a>`minimizeConductor`

```sml
val minimizeConductor : field * elt -> field * elt
```

`minimizeConductor (cf, a)` lowers `a` into its minimal cyclotomic field `(Q(zeta_{m'}), a')`.

**Equivalents** GAP `Conductor`.

### <a name="val-trace"></a>`trace`

```sml
val trace : field * elt -> Rational.t
```

`trace (cf, a)` computes the absolute trace `Tr_{Q(zeta_m)/Q}(a)`.

**Equivalents** Magma V2.30 H38 `Trace`.

### <a name="val-norm"></a>`norm`

```sml
val norm : field * elt -> Rational.t
```

`norm (cf, a)` computes the absolute norm `N_{Q(zeta_m)/Q}(a)`.

**Equivalents** Magma V2.30 H38 `Norm`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : field * elt -> RatPoly.t
```

`charPoly (cf, a)` computes the characteristic polynomial of `a` over `Q`.

**Equivalents** Magma V2.30 H38 `CharacteristicPolynomial`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : field * elt -> RatPoly.t
```

`minPoly (cf, a)` computes the monic minimal polynomial of `a` over `Q`.

**Equivalents** Magma V2.30 H38 `MinimalPolynomial`.

## Subfields, embeddings, complex balls, and domain adapters

### <a name="val-realsubfield"></a>`realSubfield`

```sml
val realSubfield : field * int -> real_subfield
```

`realSubfield (cf, prec)` constructs the maximal totally real subfield `Q(zeta_m + zeta_m^-1)`.

**Equivalents** Magma V2.30 H38 `RealSubfield`.

### <a name="val-embedinhigher"></a>`embedInHigher`

```sml
val embedInHigher : field * field -> (elt, elt) MathMap.hom
```

`embedInHigher (src, dst)` builds the canonical embedding `Q(zeta_{m1}) -> Q(zeta_{m2})` when `fieldConductor src | order dst`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `src` does not embed into `dst`.

### <a name="val-embedelem"></a>`embedElem`

```sml
val embedElem : field * field * elt -> elt
```

`embedElem (src, dst, a)` embeds `a in src` into `dst` via `embedInHigher (src, dst)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `src` does not embed into `dst`.

### <a name="val-complexembedding"></a>`complexEmbedding`

```sml
val complexEmbedding : int -> field * int * elt -> ComplexBall.t
```

`complexEmbedding prec (cf, k, a)` evaluates `a` at `exp(2*pi*i*k/m)` as a certified [`ComplexBall.t`](../../realinf/sig/COMPLEX_BALL.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gcd (k, m) <> 1`.

### <a name="val-allcomplexembeddings"></a>`allComplexEmbeddings`

```sml
val allComplexEmbeddings : int -> field * elt -> (int * ComplexBall.t) list
```

`allComplexEmbeddings prec (cf, a)` returns certified [`ComplexBall.t`](../../realinf/sig/COMPLEX_BALL.md#type-t) conjugates `(k, sigma_k(a))` for all `gcd (k, m) = 1`.

### <a name="val-tonf"></a>`toNf`

```sml
val toNf : field * int -> {nf : Nf.t, iso : (elt, Nf.elt) MathMap.iso}
```

`toNf (cf, prec)` converts `cf = Q(zeta_m)` to an [`Nf.t`](../sig/NF.md#type-t) with explicit isomorphism [`MathMap.iso`](../../algebra/sig/MATH_MAP.md#type-iso).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tonf.nf"></a>`nf` | `Nf.t` |  |
| <a name="fld-tonf.iso"></a>`iso` | `(elt, Nf.elt) MathMap.iso` |  |

### <a name="val-fieldctx"></a>`fieldCtx`

```sml
val fieldCtx : field -> elt RingCtx.field_ctx
```

`fieldCtx cf` exposes `Q(zeta_m)` as a first-class [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

---

<sub>Generated by runedoc from lib/math/nf/cyc\_field\_sig.sml; do not edit.</sub>
