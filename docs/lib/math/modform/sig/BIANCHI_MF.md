# signature BIANCHI_MF

[Modular Forms and Modular Symbols](../README.md) &rsaquo; Mathematics &rsaquo; **BIANCHI_MF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/modform/bianchi\_mf\_sig.sml](../../../../../lib/math/modform/bianchi_mf_sig.sml) |

## Synopsis

```sml
signature BIANCHI_MF
structure BianchiMF :> BIANCHI_MF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BianchiMF`](../str/BianchiMF.md) |  | [lib/math/modform/bianchi\_mf.sml](../../../../../lib/math/modform/bianchi_mf.sml) |

Cremona / Gunnells-Yasaki Bianchi modular forms over imaginary quadratic
fields via hyperbolic 3-space polyhedral tessellations and M-symbols:
cusps, relative and cuspidal homology, Euclidean continued-fraction Hecke
operators `T_p`, Atkin-Lehner involutions `W_p`, and newform splitting.

**Equivalents** Magma V2.30 H150 `BianchiCuspForms`, `Dimension`, `Cusps`,
`HeckeOperator`, `AtkinLehnerOperator`, `NewformDecomposition`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Invariants and cusps](#invariants-and-cusps) &middot;
[Hecke operators, Atkin-Lehner, and newform decomposition](#hecke-operators-atkin-lehner-and-newform-decomposition)

## Interface

<pre>
signature BIANCHI_MF =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-newform">newform</a> = {
    <a href="#fld-newform.dimension">dimension</a> : int,
    <a href="#fld-newform.basis">basis</a> : RatMat.t,
    <a href="#fld-newform.eigenvalue">eigenvalue</a> : Ideal.t -&gt; Rational.t option,
    <a href="#fld-newform.minpoly">minPoly</a> : Ideal.t -&gt; RatPoly.t
  }
  val <a href="#val-bianchispace">bianchiSpace</a> : {
    <a href="#fld-bianchispace.disc">disc</a> : IntInf.int,
    <a href="#fld-bianchispace.level">level</a> : Ideal.t,
    <a href="#fld-bianchispace.weight">weight</a> : int,
    <a href="#fld-bianchispace.budget">budget</a> : MathBudget.t
  } -&gt; t
  val <a href="#val-fromfield">fromField</a> : {
    <a href="#fld-fromfield.field">field</a> : Nf.t,
    <a href="#fld-fromfield.level">level</a> : Ideal.t,
    <a href="#fld-fromfield.weight">weight</a> : int,
    <a href="#fld-fromfield.budget">budget</a> : MathBudget.t
  } -&gt; t
  val <a href="#val-field">field</a> : t -&gt; Nf.t
  val <a href="#val-discriminant">discriminant</a> : t -&gt; IntInf.int
  val <a href="#val-level">level</a> : t -&gt; Ideal.t
  val <a href="#val-weight">weight</a> : t -&gt; int
  val <a href="#val-cusps">cusps</a> : t -&gt; Nf.elt option list
  val <a href="#val-cuspcount">cuspCount</a> : t -&gt; int
  val <a href="#val-homologydim">homologyDim</a> : t -&gt; int
  val <a href="#val-cuspidaldimension">cuspidalDimension</a> : t -&gt; int
  val <a href="#val-heckeoperator">heckeOperator</a> : t * Ideal.t -&gt; RatMat.t
  val <a href="#val-atkinlehner">atkinLehner</a> : t * Ideal.t -&gt; RatMat.t
  val <a href="#val-newformdecomposition">newformDecomposition</a> : t * Ideal.t list -&gt; newform list
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Space of weight-2 Bianchi modular symbols and cuspidal homology `S_2(Gamma_0(level))` over an imaginary quadratic field.

### <a name="type-newform"></a>`newform`

```sml
type newform = {
  dimension : int,
  basis : RatMat.t,
  eigenvalue : Ideal.t -> Rational.t option,
  minPoly : Ideal.t -> RatPoly.t
}
```

Hecke-irreducible cuspidal Bianchi newform eigenspace with exact eigenvalues and minimal polynomials.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newform.dimension"></a>`dimension` | `int` | Dimension `[Q(f) : Q]` of the Galois-conjugate Bianchi eigenform orbit. |
| <a name="fld-newform.basis"></a>`basis` | `RatMat.t` | Row-basis matrix spanning the eigenspace inside cuspidal homology. |
| <a name="fld-newform.eigenvalue"></a>`eigenvalue` | `Ideal.t -> Rational.t option` | Returns `SOME a_p` when rational (`dimension = 1` or scalar), else `NONE`. |
| <a name="fld-newform.minpoly"></a>`minPoly` | `Ideal.t -> RatPoly.t` | Exact monic minimal polynomial of `T_p` over `Q` on the eigenspace. |

## Construction

### <a name="val-bianchispace"></a>`bianchiSpace`

```sml
val bianchiSpace : {
  disc : IntInf.int,
  level : Ideal.t,
  weight : int,
  budget : MathBudget.t
} -> t
```

`bianchiSpace {disc, level, weight, budget}` constructs weight-`weight` Bianchi modular symbols over `Q(sqrt(disc))`.

Supports all five norm-Euclidean imaginary quadratic fundamental discriminants `disc in {~3, ~4, ~7, ~8, ~11}`
with exact hyperbolic 3-space ideal polyhedral tessellation relations (tetrahedra, octahedra, prisms, and hexagons)
for `weight = 2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Budget`, or `Unsupported` on invalid discriminant, level, weight, or budget.

**Equivalents** Magma V2.30 H150 `BianchiCuspForms`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bianchispace.disc"></a>`disc` | `IntInf.int` |  |
| <a name="fld-bianchispace.level"></a>`level` | `Ideal.t` |  |
| <a name="fld-bianchispace.weight"></a>`weight` | `int` |  |
| <a name="fld-bianchispace.budget"></a>`budget` | `MathBudget.t` |  |

### <a name="val-fromfield"></a>`fromField`

```sml
val fromField : {
  field : Nf.t,
  level : Ideal.t,
  weight : int,
  budget : MathBudget.t
} -> t
```

`fromField {field, level, weight, budget}` constructs Bianchi modular symbols directly from an imaginary quadratic [`Nf.t`](../../nf/sig/NF.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Budget`, or `Unsupported` if `field` is not a supported imaginary quadratic field.

**Equivalents** Magma V2.30 H150 `BianchiCuspForms`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromfield.field"></a>`field` | `Nf.t` |  |
| <a name="fld-fromfield.level"></a>`level` | `Ideal.t` |  |
| <a name="fld-fromfield.weight"></a>`weight` | `int` |  |
| <a name="fld-fromfield.budget"></a>`budget` | `MathBudget.t` |  |

## Invariants and cusps

### <a name="val-field"></a>`field`

```sml
val field : t -> Nf.t
```

`field sp` returns the imaginary quadratic base number field `K` of `sp`.

### <a name="val-discriminant"></a>`discriminant`

```sml
val discriminant : t -> IntInf.int
```

`discriminant sp` returns the negative fundamental discriminant `D < 0` of `field sp`.

### <a name="val-level"></a>`level`

```sml
val level : t -> Ideal.t
```

`level sp` returns the level ideal `N` of `sp`.

### <a name="val-weight"></a>`weight`

```sml
val weight : t -> int
```

`weight sp` returns the modular weight (`2`) of `sp`.

### <a name="val-cusps"></a>`cusps`

```sml
val cusps : t -> Nf.elt option list
```

`cusps sp` returns inequivalent cusp representatives of `Gamma_0(N) \ P^1(K)` (`NONE` denotes `oo`).

**Equivalents** Magma V2.30 H150 `Cusps`.

### <a name="val-cuspcount"></a>`cuspCount`

```sml
val cuspCount : t -> int
```

`cuspCount sp` returns the exact number of inequivalent cusps of `Gamma_0(N)` in `P^1(K)`.

### <a name="val-homologydim"></a>`homologyDim`

```sml
val homologyDim : t -> int
```

`homologyDim sp` returns `dim_Q H_1(Gamma_0(N) \ H_3^*, cusps; Q)` (relative Bianchi modular symbol dimension).

### <a name="val-cuspidaldimension"></a>`cuspidalDimension`

```sml
val cuspidalDimension : t -> int
```

`cuspidalDimension sp` returns `dim_Q S_2(Gamma_0(N)) = dim_Q H_1^{cusp}(Gamma_0(N) \ H_3, Q)`.

**Equivalents** Magma V2.30 H150 `Dimension`.

## Hecke operators, Atkin-Lehner, and newform decomposition

### <a name="val-heckeoperator"></a>`heckeOperator`

```sml
val heckeOperator : t * Ideal.t -> RatMat.t
```

`heckeOperator (sp, primeIdeal)` computes the exact Hecke operator `T_p` on cuspidal homology `S_2(Gamma_0(N))`.

Uses exact Euclidean continued-fraction reduction of Cremona-Heilbronn coset actions in `O_K`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `primeIdeal` is not prime, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if it divides [`level`](#val-level).

**Equivalents** Magma V2.30 H150 `HeckeOperator`.

### <a name="val-atkinlehner"></a>`atkinLehner`

```sml
val atkinLehner : t * Ideal.t -> RatMat.t
```

`atkinLehner (sp, primeIdeal)` computes the exact Atkin-Lehner involution `W_{p^e}` on `S_2(Gamma_0(N))` for `p^e || level`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `primeIdeal` is not prime, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if it does not divide [`level`](#val-level).

**Equivalents** Magma V2.30 H150 `AtkinLehnerOperator`.

### <a name="val-newformdecomposition"></a>`newformDecomposition`

```sml
val newformDecomposition : t * Ideal.t list -> newform list
```

`newformDecomposition (sp, primes)` decomposes `S_2(Gamma_0(N))` into Hecke-irreducible eigenspaces using `primes`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any ideal in `primes` is not a good prime ideal.

**Equivalents** Magma V2.30 H150 `NewformDecomposition`.

---

<sub>Generated by runedoc from lib/math/modform/bianchi\_mf\_sig.sml; do not edit.</sub>
