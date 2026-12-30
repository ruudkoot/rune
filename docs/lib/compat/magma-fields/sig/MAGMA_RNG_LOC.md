# signature MAGMA_RNG_LOC

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_LOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_rng\_loc\_sig.sml](../../../../../lib/compat/magma/fields/magma_rng_loc_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_LOC
structure MagmaRngLoc :> MAGMA_RNG_LOC where type ext = PadicExt.ext and type elt = PadicExt.elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngLoc`](../str/MagmaRngLoc.md) | Magma V2.30 typed compatibility facades for p-Adic Rings and Extensions (`H49`), General Local Fields (`H50`), Series Rings over p-Adic Rings (`H57`), and Local Galois Representations (`H58`). | [lib/compat/magma/fields/magma\_rng\_loc.sml](../../../../../lib/compat/magma/fields/magma_rng_loc.sml) |

Magma V2.30 p-Adic Rings and Extensions compatibility facade (`H49`).

**Equivalents** Magma V2.30 H49 [`pAdicField`](#val-padicfield), [`UnramifiedExtension`](#val-unramifiedextension),
[`TotallyRamifiedExtension`](#val-totallyramifiedextension), [`UniformizingElement`](#val-uniformizingelement), [`ResidueClassField`](#val-residueclassfield),
[`TeichmullerLift`](#val-teichmullerlift), [`FrobeniusImage`](#val-frobeniusimage), [`Norm`](#val-norm), [`Trace`](#val-trace), [`MinimalPolynomial`](#val-minimalpolynomial),
[`Roots`](#val-roots), [`Factorization`](#val-factorization), [`HilbertSymbol`](#val-hilbertsymbol), [`IsLocalNorm`](#val-islocalnorm).

## Interface

<pre>
signature MAGMA_RNG_LOC =
sig
  type <a href="#type-prec_mode">prec_mode</a> = PadicExt.prec_mode
  type <a href="#type-ext">ext</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-artin_symbol">artin_symbol</a> = PadicExt.artin_symbol
  val <a href="#val-padicfield">pAdicField</a> : IntInf.int * int -&gt; ext
  val <a href="#val-padicfieldwithmode">pAdicFieldWithMode</a> : IntInf.int * prec_mode -&gt; ext
  val <a href="#val-padicbasefield">pAdicBaseField</a> : IntInf.int -&gt; Padic.field
  val <a href="#val-unramifiedextension">UnramifiedExtension</a> : IntInf.int * int * prec_mode -&gt; ext
  val <a href="#val-unramifiedextensionfrompoly">UnramifiedExtensionFromPoly</a> : IntInf.int * IntPoly.t * prec_mode -&gt; ext
  val <a href="#val-totallyramifiedextension">TotallyRamifiedExtension</a> : ext * IntPoly.t -&gt; ext
  val <a href="#val-totallyramifiedextensionover">TotallyRamifiedExtensionOver</a> : ext * elt PolyCtx.poly -&gt; ext
  val <a href="#val-prime">Prime</a> : ext -&gt; IntInf.int
  val <a href="#val-ramificationindex">RamificationIndex</a> : ext -&gt; int
  val <a href="#val-inertiadegree">InertiaDegree</a> : ext -&gt; int
  val <a href="#val-degree">Degree</a> : ext -&gt; int
  val <a href="#val-uniformizingelement">UniformizingElement</a> : ext -&gt; elt
  val <a href="#val-residueclassfield">ResidueClassField</a> : ext -&gt; FiniteField.field
  val <a href="#val-fromint">FromInt</a> : ext * IntInf.int -&gt; elt
  val <a href="#val-fromrat">FromRat</a> : ext * Rational.t -&gt; elt
  val <a href="#val-add">Add</a> : ext * elt * elt -&gt; elt
  val <a href="#val-sub">Sub</a> : ext * elt * elt -&gt; elt
  val <a href="#val-mul">Mul</a> : ext * elt * elt -&gt; elt
  val <a href="#val-exactquotient">ExactQuotient</a> : ext * elt * elt -&gt; elt
  val <a href="#val-valuation">Valuation</a> : elt -&gt; int
  val <a href="#val-relativeprecision">RelativePrecision</a> : elt -&gt; int
  val <a href="#val-absoluteprecision">AbsolutePrecision</a> : elt -&gt; int
  val <a href="#val-changeprecision">ChangePrecision</a> : ext * elt * int -&gt; elt
  val <a href="#val-teichmullerlift">TeichmullerLift</a> : ext * elt -&gt; elt
  val <a href="#val-frobeniusimage">FrobeniusImage</a> : ext * elt * int -&gt; elt
  val <a href="#val-norm">Norm</a> : ext * elt -&gt; Padic.t
  val <a href="#val-trace">Trace</a> : ext * elt -&gt; Padic.t
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : ext * elt -&gt; Padic.t PolyCtx.poly
  val <a href="#val-characteristicpolynomial">CharacteristicPolynomial</a> : ext * elt -&gt; Padic.t PolyCtx.poly
  val <a href="#val-roots">Roots</a> : ext * elt PolyCtx.poly -&gt; (elt * int) list
  val <a href="#val-factorization">Factorization</a> : ext * elt PolyCtx.poly -&gt; elt * (elt PolyCtx.poly * int) list
  val <a href="#val-newtonpolygon">NewtonPolygon</a> : IntPoly.t * IntInf.int -&gt; Rational.t list
  val <a href="#val-hilbertsymbol">HilbertSymbol</a> : ext * elt * elt -&gt; int
  val <a href="#val-islocalnorm">IsLocalNorm</a> : ext * Padic.t -&gt; bool
  val <a href="#val-localconductor">LocalConductor</a> : ext -&gt; int
  val <a href="#val-localartinsymbol">LocalArtinSymbol</a> : ext * Padic.t -&gt; artin_symbol
  val <a href="#val-padicfields">PadicFields</a> : IntInf.int * int -&gt; PadicPoly.local_ext list
  val <a href="#val-valuationringcontext">ValuationRingContext</a> : ext -&gt; elt RingCtx.euclidean_ctx
end
</pre>

### <a name="type-prec_mode"></a>`prec_mode`

```sml
type prec_mode = PadicExt.prec_mode
```

Precision mode ([`PadicExt.prec_mode`](../../../math/padic/sig/PADIC_EXT.md#type-prec_mode)).

### <a name="type-ext"></a>`ext`

```sml
type ext
```

Local field tower handle ([`PadicExt.ext`](../../../math/padic/sig/PADIC_EXT.md#type-ext)).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Local field element ([`PadicExt.elt`](../../../math/padic/sig/PADIC_EXT.md#type-elt)).

### <a name="type-artin_symbol"></a>`artin_symbol`

```sml
type artin_symbol = PadicExt.artin_symbol
```

Local Artin symbol ([`PadicExt.artin_symbol`](../../../math/padic/sig/PADIC_EXT.md#type-artin_symbol)).

### <a name="val-padicfield"></a>`pAdicField`

```sml
val pAdicField : IntInf.int * int -> ext
```

`pAdicField (p, prec)` constructs `Q_p` at fixed precision `prec`.

### <a name="val-padicfieldwithmode"></a>`pAdicFieldWithMode`

```sml
val pAdicFieldWithMode : IntInf.int * prec_mode -> ext
```

`pAdicFieldWithMode (p, mode)` constructs `Q_p` with explicit precision mode `mode`.

### <a name="val-padicbasefield"></a>`pAdicBaseField`

```sml
val pAdicBaseField : IntInf.int -> Padic.field
```

`pAdicBaseField p` constructs a raw [`Padic.field`](../../../math/padic/sig/PADIC.md#type-field) handle for `Q_p`.

### <a name="val-unramifiedextension"></a>`UnramifiedExtension`

```sml
val UnramifiedExtension : IntInf.int * int * prec_mode -> ext
```

`UnramifiedExtension (p, f, mode)` constructs the Conway unramified extension `Q_{p^f}`.

### <a name="val-unramifiedextensionfrompoly"></a>`UnramifiedExtensionFromPoly`

```sml
val UnramifiedExtensionFromPoly : IntInf.int * IntPoly.t * prec_mode -> ext
```

`UnramifiedExtensionFromPoly (p, poly, mode)` constructs an unramified extension from `poly`.

### <a name="val-totallyramifiedextension"></a>`TotallyRamifiedExtension`

```sml
val TotallyRamifiedExtension : ext * IntPoly.t -> ext
```

`TotallyRamifiedExtension (base, eisenPoly)` constructs an Eisenstein totally ramified extension.

### <a name="val-totallyramifiedextensionover"></a>`TotallyRamifiedExtensionOver`

```sml
val TotallyRamifiedExtensionOver : ext * elt PolyCtx.poly -> ext
```

`TotallyRamifiedExtensionOver (base, eisenPoly)` constructs a totally ramified extension over `base`.

### <a name="val-prime"></a>`Prime`

```sml
val Prime : ext -> IntInf.int
```

`Prime k` returns `p`.

### <a name="val-ramificationindex"></a>`RamificationIndex`

```sml
val RamificationIndex : ext -> int
```

`RamificationIndex k` returns `e`.

### <a name="val-inertiadegree"></a>`InertiaDegree`

```sml
val InertiaDegree : ext -> int
```

`InertiaDegree k` returns `f`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : ext -> int
```

`Degree k` returns `e * f`.

### <a name="val-uniformizingelement"></a>`UniformizingElement`

```sml
val UniformizingElement : ext -> elt
```

`UniformizingElement k` returns `pi`.

### <a name="val-residueclassfield"></a>`ResidueClassField`

```sml
val ResidueClassField : ext -> FiniteField.field
```

`ResidueClassField k` returns `F_{p^f}`.

### <a name="val-fromint"></a>`FromInt`

```sml
val FromInt : ext * IntInf.int -> elt
```

`FromInt (k, n)` embeds `n` into `k`.

### <a name="val-fromrat"></a>`FromRat`

```sml
val FromRat : ext * Rational.t -> elt
```

`FromRat (k, r)` embeds `r` into `k`.

### <a name="val-add"></a>`Add`

```sml
val Add : ext * elt * elt -> elt
```

`Add (k, a, b)` returns `a + b`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : ext * elt * elt -> elt
```

`Sub (k, a, b)` returns `a - b`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : ext * elt * elt -> elt
```

`Mul (k, a, b)` returns `a * b`.

### <a name="val-exactquotient"></a>`ExactQuotient`

```sml
val ExactQuotient : ext * elt * elt -> elt
```

`ExactQuotient (k, a, b)` returns `a / b`.

**Equivalents** Magma V2.30 [`ExactQuotient`](#val-exactquotient), `/` (`RngLoc`).

### <a name="val-valuation"></a>`Valuation`

```sml
val Valuation : elt -> int
```

`Valuation x` returns `v_k(x)`.

### <a name="val-relativeprecision"></a>`RelativePrecision`

```sml
val RelativePrecision : elt -> int
```

`RelativePrecision x` returns significant uniformizer digits of `x`.

### <a name="val-absoluteprecision"></a>`AbsolutePrecision`

```sml
val AbsolutePrecision : elt -> int
```

`AbsolutePrecision x` returns `Valuation x + RelativePrecision x`.

### <a name="val-changeprecision"></a>`ChangePrecision`

```sml
val ChangePrecision : ext * elt * int -> elt
```

`ChangePrecision (k, x, newRelPrec)` adjusts relative precision of `x`.

### <a name="val-teichmullerlift"></a>`TeichmullerLift`

```sml
val TeichmullerLift : ext * elt -> elt
```

`TeichmullerLift (k, x)` returns the `(p^f - 1)`\-st root of unity congruent to `x mod pi`.

### <a name="val-frobeniusimage"></a>`FrobeniusImage`

```sml
val FrobeniusImage : ext * elt * int -> elt
```

`FrobeniusImage (k, x, m)` applies the `m`\-th Frobenius power to `x`.

### <a name="val-norm"></a>`Norm`

```sml
val Norm : ext * elt -> Padic.t
```

`Norm (k, x)` returns `N_{k/Q_p}(x)`.

### <a name="val-trace"></a>`Trace`

```sml
val Trace : ext * elt -> Padic.t
```

`Trace (k, x)` returns `Tr_{k/Q_p}(x)`.

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : ext * elt -> Padic.t PolyCtx.poly
```

`MinimalPolynomial (k, x)` returns the minimal polynomial of `x` over `Q_p`.

### <a name="val-characteristicpolynomial"></a>`CharacteristicPolynomial`

```sml
val CharacteristicPolynomial : ext * elt -> Padic.t PolyCtx.poly
```

`CharacteristicPolynomial (k, x)` returns the characteristic polynomial of `x` over `Q_p`.

### <a name="val-roots"></a>`Roots`

```sml
val Roots : ext * elt PolyCtx.poly -> (elt * int) list
```

`Roots (k, poly)` returns all roots of `poly` in `k` with multiplicities.

### <a name="val-factorization"></a>`Factorization`

```sml
val Factorization : ext * elt PolyCtx.poly -> elt * (elt PolyCtx.poly * int) list
```

`Factorization (k, poly)` factors `poly` over `k[x]`.

### <a name="val-newtonpolygon"></a>`NewtonPolygon`

```sml
val NewtonPolygon : IntPoly.t * IntInf.int -> Rational.t list
```

`NewtonPolygon (poly, p)` returns the `p`\-adic Newton polygon slopes of `poly`.

### <a name="val-hilbertsymbol"></a>`HilbertSymbol`

```sml
val HilbertSymbol : ext * elt * elt -> int
```

`HilbertSymbol (k, a, b)` returns `(a, b)_k in {~1, 1}`.

### <a name="val-islocalnorm"></a>`IsLocalNorm`

```sml
val IsLocalNorm : ext * Padic.t -> bool
```

`IsLocalNorm (k, x)` tests whether `x in N_{k/Q_p}(k^x)`.

### <a name="val-localconductor"></a>`LocalConductor`

```sml
val LocalConductor : ext -> int
```

`LocalConductor k` returns the conductor exponent `c` of `k^ab / Q_p`.

### <a name="val-localartinsymbol"></a>`LocalArtinSymbol`

```sml
val LocalArtinSymbol : ext * Padic.t -> artin_symbol
```

`LocalArtinSymbol (k, x)` evaluates the local Artin reciprocity symbol `theta_k(x)`.

### <a name="val-padicfields"></a>`PadicFields`

```sml
val PadicFields : IntInf.int * int -> PadicPoly.local_ext list
```

`PadicFields (p, deg)` enumerates all degree-`deg` extensions of `Q_p`.

### <a name="val-valuationringcontext"></a>`ValuationRingContext`

```sml
val ValuationRingContext : ext -> elt RingCtx.euclidean_ctx
```

`ValuationRingContext k` exposes `O_k` as a [`RingCtx.euclidean_ctx`](../../../math/algebra/sig/RING_CTX.md#type-euclidean_ctx).

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_rng\_loc\_sig.sml; do not edit.</sub>
