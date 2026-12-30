# signature MAGMA_FLD_CYC

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_FLD_CYC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_num\_sig.sml](../../../../../lib/compat/magma/fields/magma_fld_num_sig.sml) |

## Synopsis

```sml
signature MAGMA_FLD_CYC
structure MagmaFldCyc :> MAGMA_FLD_CYC where type fld = CycField.field and type elt = CycField.elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaFldCyc`](../str/MagmaFldCyc.md) | Magma V2.30 typed Cyclotomic Fields compatibility facade (`H38`). | [lib/compat/magma/fields/magma\_fld\_num.sml](../../../../../lib/compat/magma/fields/magma_fld_num.sml) |

Magma V2.30 Cyclotomic Fields compatibility facade (`H38`).

**Equivalents** Magma V2.30 H38 [`CyclotomicField`](#val-cyclotomicfield), [`CyclotomicOrder`](#val-cyclotomicorder),
[`Conductor`](#val-conductor), [`Degree`](#val-degree), [`CyclotomicPolynomial`](#val-cyclotomicpolynomial), [`RootOfUnity`](#val-rootofunity),
[`ComplexConjugate`](#val-complexconjugate), [`Automorphisms`](#val-automorphisms), [`IsReal`](#val-isreal), [`RealSubfield`](#val-realsubfield), [`Norm`](#val-norm),
[`Trace`](#val-trace), [`MinimalPolynomial`](#val-minimalpolynomial), [`CharacteristicPolynomial`](#val-characteristicpolynomial), [`Embed`](#val-embed).

## Interface

<pre>
signature MAGMA_FLD_CYC =
sig
  type <a href="#type-fld">fld</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-real_subfield">real_subfield</a> = CycField.real_subfield
  val <a href="#val-cyclotomicfield">CyclotomicField</a> : int -&gt; fld
  val <a href="#val-cyclotomicorder">CyclotomicOrder</a> : fld -&gt; int
  val <a href="#val-conductor">Conductor</a> : fld -&gt; int
  val <a href="#val-degree">Degree</a> : fld -&gt; int
  val <a href="#val-cyclotomicpolynomial">CyclotomicPolynomial</a> : fld -&gt; IntPoly.t
  val <a href="#val-rootofunity">RootOfUnity</a> : fld -&gt; elt
  val <a href="#val-rootofunitypower">RootOfUnityPower</a> : fld * int -&gt; elt
  val <a href="#val-fromrat">FromRat</a> : fld * Rational.t -&gt; elt
  val <a href="#val-frompoly">FromPoly</a> : fld * RatPoly.t -&gt; elt
  val <a href="#val-fromsparse">FromSparse</a> : fld * (int * Rational.t) list -&gt; elt
  val <a href="#val-add">Add</a> : fld * elt * elt -&gt; elt
  val <a href="#val-sub">Sub</a> : fld * elt * elt -&gt; elt
  val <a href="#val-mul">Mul</a> : fld * elt * elt -&gt; elt
  val <a href="#val-exactquotient">ExactQuotient</a> : fld * elt * elt -&gt; elt
  val <a href="#val-pow">Pow</a> : fld * elt * IntInf.int -&gt; elt
  val <a href="#val-complexconjugate">ComplexConjugate</a> : fld * elt -&gt; elt
  val <a href="#val-automorphism">Automorphism</a> : fld * int -&gt; (elt, elt) MathMap.hom
  val <a href="#val-automorphisms">Automorphisms</a> : fld -&gt; (elt, elt) MathMap.hom list
  val <a href="#val-isreal">IsReal</a> : fld * elt -&gt; bool
  val <a href="#val-isrational">IsRational</a> : fld * elt -&gt; bool
  val <a href="#val-elementconductor">ElementConductor</a> : fld * elt -&gt; int
  val <a href="#val-minimizeconductor">MinimizeConductor</a> : fld * elt -&gt; fld * elt
  val <a href="#val-norm">Norm</a> : fld * elt -&gt; Rational.t
  val <a href="#val-trace">Trace</a> : fld * elt -&gt; Rational.t
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : fld * elt -&gt; RatPoly.t
  val <a href="#val-characteristicpolynomial">CharacteristicPolynomial</a> : fld * elt -&gt; RatPoly.t
  val <a href="#val-realsubfield">RealSubfield</a> : fld -&gt; real_subfield
  val <a href="#val-embed">Embed</a> : fld * fld -&gt; (elt, elt) MathMap.hom
  val <a href="#val-conjugates">Conjugates</a> : int -&gt; fld * elt -&gt; (int * ComplexBall.t) list
  val <a href="#val-numberfield">NumberField</a> : fld -&gt; {<a href="#fld-numberfield.nf">nf</a> : Nf.t, <a href="#fld-numberfield.iso">iso</a> : (elt, Nf.elt) MathMap.iso}
  val <a href="#val-fieldcontext">FieldContext</a> : fld -&gt; elt RingCtx.field_ctx
end
</pre>

### <a name="type-fld"></a>`fld`

```sml
type fld
```

Cyclotomic field handle ([`CycField.field`](../../../math/nf/sig/CYC_FIELD.md#type-field), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Cyclotomic field element ([`CycField.elt`](../../../math/nf/sig/CYC_FIELD.md#type-elt), refined via `where type`).

### <a name="type-real_subfield"></a>`real_subfield`

```sml
type real_subfield = CycField.real_subfield
```

Maximal totally real subfield descriptor ([`CycField.real_subfield`](../../../math/nf/sig/CYC_FIELD.md#type-real_subfield)).

### <a name="val-cyclotomicfield"></a>`CyclotomicField`

```sml
val CyclotomicField : int -> fld
```

`CyclotomicField m` constructs `Q(zeta_m)` for `m >= 1`.

### <a name="val-cyclotomicorder"></a>`CyclotomicOrder`

```sml
val CyclotomicOrder : fld -> int
```

`CyclotomicOrder cf` returns `m`.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : fld -> int
```

`Conductor cf` returns the canonical conductor of `cf`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : fld -> int
```

`Degree cf` returns `phi(m)`.

### <a name="val-cyclotomicpolynomial"></a>`CyclotomicPolynomial`

```sml
val CyclotomicPolynomial : fld -> IntPoly.t
```

`CyclotomicPolynomial cf` returns `Phi_m(x)`.

### <a name="val-rootofunity"></a>`RootOfUnity`

```sml
val RootOfUnity : fld -> elt
```

`RootOfUnity cf` returns `zeta_m`.

### <a name="val-rootofunitypower"></a>`RootOfUnityPower`

```sml
val RootOfUnityPower : fld * int -> elt
```

`RootOfUnityPower (cf, k)` returns `zeta_m^k`.

### <a name="val-fromrat"></a>`FromRat`

```sml
val FromRat : fld * Rational.t -> elt
```

`FromRat (cf, q)` embeds rational `q` into `cf`.

### <a name="val-frompoly"></a>`FromPoly`

```sml
val FromPoly : fld * RatPoly.t -> elt
```

`FromPoly (cf, p)` constructs `p(zeta_m)` in `cf`.

### <a name="val-fromsparse"></a>`FromSparse`

```sml
val FromSparse : fld * (int * Rational.t) list -> elt
```

`FromSparse (cf, terms)` constructs `sum c_k * zeta_m^k`.

### <a name="val-add"></a>`Add`

```sml
val Add : fld * elt * elt -> elt
```

`Add (cf, a, b)` returns `a + b`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : fld * elt * elt -> elt
```

`Sub (cf, a, b)` returns `a - b`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : fld * elt * elt -> elt
```

`Mul (cf, a, b)` returns `a * b`.

### <a name="val-exactquotient"></a>`ExactQuotient`

```sml
val ExactQuotient : fld * elt * elt -> elt
```

`ExactQuotient (cf, a, b)` returns `a / b`.

**Equivalents** Magma V2.30 [`ExactQuotient`](#val-exactquotient), `/` (`FldCyc`).

### <a name="val-pow"></a>`Pow`

```sml
val Pow : fld * elt * IntInf.int -> elt
```

`Pow (cf, a, e)` returns `a^e`.

### <a name="val-complexconjugate"></a>`ComplexConjugate`

```sml
val ComplexConjugate : fld * elt -> elt
```

`ComplexConjugate (cf, a)` applies `zeta_m |-> zeta_m^-1`.

### <a name="val-automorphism"></a>`Automorphism`

```sml
val Automorphism : fld * int -> (elt, elt) MathMap.hom
```

`Automorphism (cf, k)` returns `sigma_k : zeta_m |-> zeta_m^k` as a [`MathMap.hom`](../../../math/algebra/sig/MATH_MAP.md#type-hom).

### <a name="val-automorphisms"></a>`Automorphisms`

```sml
val Automorphisms : fld -> (elt, elt) MathMap.hom list
```

`Automorphisms cf` returns all Galois automorphisms of `cf`.

### <a name="val-isreal"></a>`IsReal`

```sml
val IsReal : fld * elt -> bool
```

`IsReal (cf, a)` tests whether `a` equals its complex conjugate.

### <a name="val-isrational"></a>`IsRational`

```sml
val IsRational : fld * elt -> bool
```

`IsRational (cf, a)` tests whether `a` lies in `Q`.

### <a name="val-elementconductor"></a>`ElementConductor`

```sml
val ElementConductor : fld * elt -> int
```

`ElementConductor (cf, a)` returns the minimal conductor `m'` with `a in Q(zeta_{m'})`.

### <a name="val-minimizeconductor"></a>`MinimizeConductor`

```sml
val MinimizeConductor : fld * elt -> fld * elt
```

`MinimizeConductor (cf, a)` lowers `a` into its minimal cyclotomic field.

### <a name="val-norm"></a>`Norm`

```sml
val Norm : fld * elt -> Rational.t
```

`Norm (cf, a)` returns `N_{Q(zeta_m)/Q}(a)`.

### <a name="val-trace"></a>`Trace`

```sml
val Trace : fld * elt -> Rational.t
```

`Trace (cf, a)` returns `Tr_{Q(zeta_m)/Q}(a)`.

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : fld * elt -> RatPoly.t
```

`MinimalPolynomial (cf, a)` returns the monic minimal polynomial of `a` over `Q`.

### <a name="val-characteristicpolynomial"></a>`CharacteristicPolynomial`

```sml
val CharacteristicPolynomial : fld * elt -> RatPoly.t
```

`CharacteristicPolynomial (cf, a)` returns the characteristic polynomial of `a` over `Q`.

### <a name="val-realsubfield"></a>`RealSubfield`

```sml
val RealSubfield : fld -> real_subfield
```

`RealSubfield cf` returns the maximal totally real subfield `Q(zeta_m + zeta_m^-1)`.

### <a name="val-embed"></a>`Embed`

```sml
val Embed : fld * fld -> (elt, elt) MathMap.hom
```

`Embed (src, dst)` builds the canonical field embedding `src -> dst`.

### <a name="val-conjugates"></a>`Conjugates`

```sml
val Conjugates : int -> fld * elt -> (int * ComplexBall.t) list
```

`Conjugates prec (cf, a)` returns all complex embeddings `(k, sigma_k(a))` at `prec` bits.

### <a name="val-numberfield"></a>`NumberField`

```sml
val NumberField : fld -> {nf : Nf.t, iso : (elt, Nf.elt) MathMap.iso}
```

`NumberField cf` converts `cf` to an [`Nf.t`](../../../math/nf/sig/NF.md#type-t) with explicit isomorphism.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-numberfield.nf"></a>`nf` | `Nf.t` |  |
| <a name="fld-numberfield.iso"></a>`iso` | `(elt, Nf.elt) MathMap.iso` |  |

### <a name="val-fieldcontext"></a>`FieldContext`

```sml
val FieldContext : fld -> elt RingCtx.field_ctx
```

`FieldContext cf` exposes `cf` as a [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx).

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_num\_sig.sml; do not edit.</sub>
