# signature MAGMA_RNG_LOC_A

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_LOC_A**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_rng\_loc\_sig.sml](../../../../../lib/compat/magma/fields/magma_rng_loc_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_LOC_A
structure MagmaRngLocA :> MAGMA_RNG_LOC_A where type fld = LocalField.field and type elt = LocalField.elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngLocA`](../str/MagmaRngLocA.md) | Magma V2.30 typed General Local Fields compatibility facade (`H50`). | [lib/compat/magma/fields/magma\_rng\_loc.sml](../../../../../lib/compat/magma/fields/magma_rng_loc.sml) |

Magma V2.30 General Local Fields compatibility facade (`H50`).

**Equivalents** Magma V2.30 H50 [`LocalField`](#val-localfield), [`Degree`](#val-degree), [`RamificationDegree`](#val-ramificationdegree),
[`InertiaDegree`](#val-inertiadegree), [`Discriminant`](#val-discriminant), [`Different`](#val-different), [`UniformizingElement`](#val-uniformizingelement),
[`ResidueClassField`](#val-residueclassfield), [`IntegralBasis`](#val-integralbasis), [`AutomorphismGroup`](#val-automorphismgroup),
[`RamificationFiltration`](#val-ramificationfiltration), [`Subfields`](#val-subfields), [`IsIsomorphic`](#val-isisomorphic), [`Completion`](#val-completion).

## Interface

<pre>
signature MAGMA_RNG_LOC_A =
sig
  type <a href="#type-fld">fld</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-auto_group">auto_group</a> = LocalField.auto_group
  type <a href="#type-ram_filtration">ram_filtration</a> = LocalField.ram_filtration
  type <a href="#type-subfield_info">subfield_info</a> = LocalField.subfield_info
  type <a href="#type-completion_info">completion_info</a> = LocalField.completion_info
  val <a href="#val-localfield">LocalField</a> : IntInf.int * IntPoly.t * PadicExt.prec_mode -&gt; fld
  val <a href="#val-localfieldrat">LocalFieldRat</a> : IntInf.int * RatPoly.t * PadicExt.prec_mode -&gt; fld
  val <a href="#val-localfieldpadic">LocalFieldPadic</a> : Padic.field * Padic.t PolyCtx.poly * PadicExt.prec_mode -&gt; fld
  val <a href="#val-localfieldfromtower">LocalFieldFromTower</a> : PadicExt.ext -&gt; fld
  val <a href="#val-prime">Prime</a> : fld -&gt; IntInf.int
  val <a href="#val-degree">Degree</a> : fld -&gt; int
  val <a href="#val-ramificationdegree">RamificationDegree</a> : fld -&gt; int
  val <a href="#val-inertiadegree">InertiaDegree</a> : fld -&gt; int
  val <a href="#val-discriminant">Discriminant</a> : fld -&gt; int
  val <a href="#val-different">Different</a> : fld -&gt; int
  val <a href="#val-definingpolynomial">DefiningPolynomial</a> : fld -&gt; RatPoly.t
  val <a href="#val-residueclassfield">ResidueClassField</a> : fld -&gt; FiniteField.field
  val <a href="#val-uniformizingelement">UniformizingElement</a> : fld -&gt; elt
  val <a href="#val-integralbasis">IntegralBasis</a> : fld -&gt; RatPoly.t vector
  val <a href="#val-valuation">Valuation</a> : elt -&gt; int
  val <a href="#val-norm">Norm</a> : fld * elt -&gt; Padic.t
  val <a href="#val-trace">Trace</a> : fld * elt -&gt; Padic.t
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : fld * elt -&gt; Padic.t PolyCtx.poly
  val <a href="#val-automorphismgroup">AutomorphismGroup</a> : fld -&gt; auto_group
  val <a href="#val-ramificationfiltration">RamificationFiltration</a> : fld -&gt; ram_filtration
  val <a href="#val-herbrandphi">HerbrandPhi</a> : fld * Rational.t -&gt; Rational.t
  val <a href="#val-herbrandpsi">HerbrandPsi</a> : fld * Rational.t -&gt; Rational.t
  val <a href="#val-upperramificationsubgroup">UpperRamificationSubgroup</a> : fld * Rational.t -&gt; int list
  val <a href="#val-subfields">Subfields</a> : fld -&gt; subfield_info list
  val <a href="#val-isisomorphic">IsIsomorphic</a> : fld * fld -&gt; bool * (elt, elt) MathMap.iso option
  val <a href="#val-completion">Completion</a> : IntPoly.t * IntInf.int * PadicExt.prec_mode -&gt; completion_info list
end
</pre>

### <a name="type-fld"></a>`fld`

```sml
type fld
```

General local field handle ([`LocalField.field`](../../../math/padic/sig/LOCAL_FIELD.md#type-field)).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Local field element ([`LocalField.elt`](../../../math/padic/sig/LOCAL_FIELD.md#type-elt)).

### <a name="type-auto_group"></a>`auto_group`

```sml
type auto_group = LocalField.auto_group
```

Automorphism group descriptor ([`LocalField.auto_group`](../../../math/padic/sig/LOCAL_FIELD.md#type-auto_group)).

### <a name="type-ram_filtration"></a>`ram_filtration`

```sml
type ram_filtration = LocalField.ram_filtration
```

Ramification filtration descriptor ([`LocalField.ram_filtration`](../../../math/padic/sig/LOCAL_FIELD.md#type-ram_filtration)).

### <a name="type-subfield_info"></a>`subfield_info`

```sml
type subfield_info = LocalField.subfield_info
```

Subfield descriptor ([`LocalField.subfield_info`](../../../math/padic/sig/LOCAL_FIELD.md#type-subfield_info)).

### <a name="type-completion_info"></a>`completion_info`

```sml
type completion_info = LocalField.completion_info
```

Completion descriptor ([`LocalField.completion_info`](../../../math/padic/sig/LOCAL_FIELD.md#type-completion_info)).

### <a name="val-localfield"></a>`LocalField`

```sml
val LocalField : IntInf.int * IntPoly.t * PadicExt.prec_mode -> fld
```

`LocalField (p, poly, mode)` constructs `Q_p[x]/(poly)` from an integer polynomial.

### <a name="val-localfieldrat"></a>`LocalFieldRat`

```sml
val LocalFieldRat : IntInf.int * RatPoly.t * PadicExt.prec_mode -> fld
```

`LocalFieldRat (p, poly, mode)` constructs `Q_p[x]/(poly)` from a rational polynomial.

### <a name="val-localfieldpadic"></a>`LocalFieldPadic`

```sml
val LocalFieldPadic : Padic.field * Padic.t PolyCtx.poly * PadicExt.prec_mode -> fld
```

`LocalFieldPadic (qp, poly, mode)` constructs `Q_p[x]/(poly)` from a `Q_p`\-polynomial.

### <a name="val-localfieldfromtower"></a>`LocalFieldFromTower`

```sml
val LocalFieldFromTower : PadicExt.ext -> fld
```

`LocalFieldFromTower ext` wraps a [`PadicExt.ext`](../../../math/padic/sig/PADIC_EXT.md#type-ext) as a [`LocalField.field`](../../../math/padic/sig/LOCAL_FIELD.md#type-field).

### <a name="val-prime"></a>`Prime`

```sml
val Prime : fld -> IntInf.int
```

`Prime k` returns `p`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : fld -> int
```

`Degree k` returns `[k : Q_p]`.

### <a name="val-ramificationdegree"></a>`RamificationDegree`

```sml
val RamificationDegree : fld -> int
```

`RamificationDegree k` returns `e`.

### <a name="val-inertiadegree"></a>`InertiaDegree`

```sml
val InertiaDegree : fld -> int
```

`InertiaDegree k` returns `f`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : fld -> int
```

`Discriminant k` returns `v_p(Disc(k / Q_p))`.

### <a name="val-different"></a>`Different`

```sml
val Different : fld -> int
```

`Different k` returns `v_k(D_{k / Q_p})`.

### <a name="val-definingpolynomial"></a>`DefiningPolynomial`

```sml
val DefiningPolynomial : fld -> RatPoly.t
```

`DefiningPolynomial k` returns the defining polynomial of `k` over `Q_p`.

### <a name="val-residueclassfield"></a>`ResidueClassField`

```sml
val ResidueClassField : fld -> FiniteField.field
```

`ResidueClassField k` returns `F_{p^f}`.

### <a name="val-uniformizingelement"></a>`UniformizingElement`

```sml
val UniformizingElement : fld -> elt
```

`UniformizingElement k` returns the canonical uniformizer `pi`.

### <a name="val-integralbasis"></a>`IntegralBasis`

```sml
val IntegralBasis : fld -> RatPoly.t vector
```

`IntegralBasis k` returns a `Z_p`\-basis of `O_k`.

### <a name="val-valuation"></a>`Valuation`

```sml
val Valuation : elt -> int
```

`Valuation x` returns `v_k(x)`.

### <a name="val-norm"></a>`Norm`

```sml
val Norm : fld * elt -> Padic.t
```

`Norm (k, x)` returns `N_{k / Q_p}(x)`.

### <a name="val-trace"></a>`Trace`

```sml
val Trace : fld * elt -> Padic.t
```

`Trace (k, x)` returns `Tr_{k / Q_p}(x)`.

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : fld * elt -> Padic.t PolyCtx.poly
```

`MinimalPolynomial (k, x)` returns the minimal polynomial of `x` over `Q_p`.

### <a name="val-automorphismgroup"></a>`AutomorphismGroup`

```sml
val AutomorphismGroup : fld -> auto_group
```

`AutomorphismGroup k` computes `Aut(k / Q_p)`.

### <a name="val-ramificationfiltration"></a>`RamificationFiltration`

```sml
val RamificationFiltration : fld -> ram_filtration
```

`RamificationFiltration k` computes the lower and upper ramification filtrations of `k`.

### <a name="val-herbrandphi"></a>`HerbrandPhi`

```sml
val HerbrandPhi : fld * Rational.t -> Rational.t
```

`HerbrandPhi (k, u)` evaluates Herbrand's function `phi(u)`.

### <a name="val-herbrandpsi"></a>`HerbrandPsi`

```sml
val HerbrandPsi : fld * Rational.t -> Rational.t
```

`HerbrandPsi (k, v)` evaluates inverse Herbrand function `psi(v)`.

### <a name="val-upperramificationsubgroup"></a>`UpperRamificationSubgroup`

```sml
val UpperRamificationSubgroup : fld * Rational.t -> int list
```

`UpperRamificationSubgroup (k, v)` returns the 0-based indices of `G^v`.

### <a name="val-subfields"></a>`Subfields`

```sml
val Subfields : fld -> subfield_info list
```

`Subfields k` computes all intermediate subfields `Q_p <= M <= k`.

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : fld * fld -> bool * (elt, elt) MathMap.iso option
```

`IsIsomorphic (k1, k2)` returns `(true, SOME iso)` if `k1` and `k2` are `Q_p`\-isomorphic, else `(false, NONE)`.

### <a name="val-completion"></a>`Completion`

```sml
val Completion : IntPoly.t * IntInf.int * PadicExt.prec_mode -> completion_info list
```

`Completion (poly, p, mode)` computes all local completions of `Q[x]/(poly)` at prime `p`.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_rng\_loc\_sig.sml; do not edit.</sub>
