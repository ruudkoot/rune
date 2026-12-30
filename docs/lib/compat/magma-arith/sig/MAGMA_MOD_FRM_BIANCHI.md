# signature MAGMA_MOD_FRM_BIANCHI

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_FRM_BIANCHI**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_FRM_BIANCHI
structure MagmaModFrmBianchi :> MAGMA_MOD_FRM_BIANCHI where type space = BianchiMF.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModFrmBianchi`](../str/MagmaModFrmBianchi.md) | Magma V2.30 typed Modular Forms over Imaginary Quadratic Fields compatibility facade (`H150`). | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |

Magma V2.30 Modular Forms over Imaginary Quadratic Fields (Bianchi) compatibility facade (`H150`).

**Equivalents** Magma V2.30 `H150` ([`BianchiCuspForms`](#val-bianchicuspforms), [`Dimension`](#val-dimension), [`Cusps`](#val-cusps),
[`HeckeOperator`](#val-heckeoperator), [`AtkinLehnerOperator`](#val-atkinlehneroperator), [`NewformDecomposition`](#val-newformdecomposition)).

## Interface

<pre>
signature MAGMA_MOD_FRM_BIANCHI =
sig
  type <a href="#type-space">space</a>
  type <a href="#type-newform">newform</a> = BianchiMF.newform
  val <a href="#val-bianchicuspforms">BianchiCuspForms</a> : {
    <a href="#fld-bianchicuspforms.disc">disc</a> : IntInf.int,
    <a href="#fld-bianchicuspforms.level">level</a> : Ideal.t,
    <a href="#fld-bianchicuspforms.weight">weight</a> : int,
    <a href="#fld-bianchicuspforms.budget">budget</a> : MathBudget.t
  } -&gt; space
  val <a href="#val-bianchicuspformsfromfield">BianchiCuspFormsFromField</a> : {
    <a href="#fld-bianchicuspformsfromfield.field">field</a> : Nf.t,
    <a href="#fld-bianchicuspformsfromfield.level">level</a> : Ideal.t,
    <a href="#fld-bianchicuspformsfromfield.weight">weight</a> : int,
    <a href="#fld-bianchicuspformsfromfield.budget">budget</a> : MathBudget.t
  } -&gt; space
  val <a href="#val-basefield">BaseField</a> : space -&gt; Nf.t
  val <a href="#val-discriminant">Discriminant</a> : space -&gt; IntInf.int
  val <a href="#val-level">Level</a> : space -&gt; Ideal.t
  val <a href="#val-weight">Weight</a> : space -&gt; int
  val <a href="#val-cusps">Cusps</a> : space -&gt; Nf.elt option list
  val <a href="#val-numberofcusps">NumberOfCusps</a> : space -&gt; int
  val <a href="#val-homologydimension">HomologyDimension</a> : space -&gt; int
  val <a href="#val-dimension">Dimension</a> : space -&gt; int
  val <a href="#val-heckeoperator">HeckeOperator</a> : space * Ideal.t -&gt; RatMat.t
  val <a href="#val-atkinlehneroperator">AtkinLehnerOperator</a> : space * Ideal.t -&gt; RatMat.t
  val <a href="#val-newformdecomposition">NewformDecomposition</a> : space * Ideal.t list -&gt; newform list
end
</pre>

### <a name="type-space"></a>`space`

```sml
type space
```

Bianchi modular symbols and cuspidal homology space ([`BianchiMF.t`](../../../math/modform/sig/BIANCHI_MF.md#type-t), refined via `where type`).

### <a name="type-newform"></a>`newform`

```sml
type newform = BianchiMF.newform
```

Hecke-irreducible cuspidal Bianchi newform ([`BianchiMF.newform`](../../../math/modform/sig/BIANCHI_MF.md#type-newform)).

### <a name="val-bianchicuspforms"></a>`BianchiCuspForms`

```sml
val BianchiCuspForms : {
  disc : IntInf.int,
  level : Ideal.t,
  weight : int,
  budget : MathBudget.t
} -> space
```

`BianchiCuspForms spec` constructs weight-`weight` Bianchi modular symbols over `Q(sqrt(disc))`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bianchicuspforms.disc"></a>`disc` | `IntInf.int` |  |
| <a name="fld-bianchicuspforms.level"></a>`level` | `Ideal.t` |  |
| <a name="fld-bianchicuspforms.weight"></a>`weight` | `int` |  |
| <a name="fld-bianchicuspforms.budget"></a>`budget` | `MathBudget.t` |  |

### <a name="val-bianchicuspformsfromfield"></a>`BianchiCuspFormsFromField`

```sml
val BianchiCuspFormsFromField : {
  field : Nf.t,
  level : Ideal.t,
  weight : int,
  budget : MathBudget.t
} -> space
```

`BianchiCuspFormsFromField spec` constructs Bianchi modular symbols from an imaginary quadratic [`Nf.t`](../../../math/nf/sig/NF.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bianchicuspformsfromfield.field"></a>`field` | `Nf.t` |  |
| <a name="fld-bianchicuspformsfromfield.level"></a>`level` | `Ideal.t` |  |
| <a name="fld-bianchicuspformsfromfield.weight"></a>`weight` | `int` |  |
| <a name="fld-bianchicuspformsfromfield.budget"></a>`budget` | `MathBudget.t` |  |

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : space -> Nf.t
```

`BaseField sp` returns the imaginary quadratic base field `K` of `sp`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : space -> IntInf.int
```

`Discriminant sp` returns the fundamental discriminant `D < 0` of `BaseField sp`.

### <a name="val-level"></a>`Level`

```sml
val Level : space -> Ideal.t
```

`Level sp` returns the level ideal `N` of `sp`.

### <a name="val-weight"></a>`Weight`

```sml
val Weight : space -> int
```

`Weight sp` returns the modular weight of `sp`.

### <a name="val-cusps"></a>`Cusps`

```sml
val Cusps : space -> Nf.elt option list
```

`Cusps sp` returns inequivalent cusp representatives of `Gamma_0(N) \ P^1(K)`.

### <a name="val-numberofcusps"></a>`NumberOfCusps`

```sml
val NumberOfCusps : space -> int
```

`NumberOfCusps sp` returns the number of inequivalent cusps of `Gamma_0(N)`.

### <a name="val-homologydimension"></a>`HomologyDimension`

```sml
val HomologyDimension : space -> int
```

`HomologyDimension sp` returns the relative Bianchi modular symbol dimension.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : space -> int
```

`Dimension sp` returns the cuspidal dimension `dim_Q S_2(Gamma_0(N))`.

### <a name="val-heckeoperator"></a>`HeckeOperator`

```sml
val HeckeOperator : space * Ideal.t -> RatMat.t
```

`HeckeOperator (sp, primeIdeal)` computes the exact Hecke matrix `T_p` on cuspidal homology.

### <a name="val-atkinlehneroperator"></a>`AtkinLehnerOperator`

```sml
val AtkinLehnerOperator : space * Ideal.t -> RatMat.t
```

`AtkinLehnerOperator (sp, primeIdeal)` computes the Atkin-Lehner involution `W_{p^e}`.

### <a name="val-newformdecomposition"></a>`NewformDecomposition`

```sml
val NewformDecomposition : space * Ideal.t list -> newform list
```

`NewformDecomposition (sp, primes)` splits `S_2(Gamma_0(N))` into Hecke-irreducible eigenspaces.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml; do not edit.</sub>
