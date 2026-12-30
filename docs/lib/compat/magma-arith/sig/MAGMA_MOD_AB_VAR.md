# signature MAGMA_MOD_AB_VAR

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_AB_VAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_modform\_sig.sml](../../../../../lib/compat/magma/arith/magma_modform_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_AB_VAR
structure MagmaModAbVar :> MAGMA_MOD_AB_VAR where type abvar = ModAbVar.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModAbVar`](../str/MagmaModAbVar.md) | Magma V2.30 typed Modular Abelian Varieties compatibility facade (`H148`). | [lib/compat/magma/arith/magma\_modform.sml](../../../../../lib/compat/magma/arith/magma_modform.sml) |

Magma V2.30 Modular Abelian Varieties compatibility facade (`H148`).

**Equivalents** Magma V2.30 `H148` ([`JZero`](#val-jzero), [`JOne`](#val-jone), [`ModularAbelianVariety`](#val-modularabelianvariety),
[`Dimension`](#val-dimension), [`Level`](#val-level), [`IsSimple`](#val-issimple), [`Decomposition`](#val-decomposition), [`HeckeOperator`](#val-heckeoperator),
[`AtkinLehnerOperator`](#val-atkinlehneroperator), `EndomorphismAlgebra`, [`TorsionMultiple`](#val-torsionmultiple),
[`TorsionLowerBound`](#val-torsionlowerbound), `ComponentGroupOrder`, `TamagawaNumber`,
[`ModularDegree`](#val-modulardegree), [`LSeries`](../../../math/realinf/str/LSeries.md)).

## Interface

<pre>
signature MAGMA_MOD_AB_VAR =
sig
  type <a href="#type-abvar">abvar</a>
  type <a href="#type-isogeny_factor">isogeny_factor</a> = ModAbVar.isogeny_factor
  type <a href="#type-l_series_data">l_series_data</a> = ModAbVar.l_series_data
  val <a href="#val-jzero">JZero</a> : int -&gt; abvar
  val <a href="#val-jone">JOne</a> : int -&gt; abvar
  val <a href="#val-modularabelianvariety">ModularAbelianVariety</a> : ModSym.space * ModSym.subspace -&gt; abvar
  val <a href="#val-dimension">Dimension</a> : abvar -&gt; int
  val <a href="#val-level">Level</a> : abvar -&gt; int
  val <a href="#val-issimple">IsSimple</a> : abvar -&gt; bool
  val <a href="#val-integralhomology">IntegralHomology</a> : abvar -&gt; IntMat.t
  val <a href="#val-decomposition">Decomposition</a> : abvar -&gt; isogeny_factor list
  val <a href="#val-heckeoperator">HeckeOperator</a> : abvar * int -&gt; RatMat.t
  val <a href="#val-atkinlehneroperator">AtkinLehnerOperator</a> : abvar * int -&gt; RatMat.t
  val <a href="#val-endomorphismalgebradimension">EndomorphismAlgebraDimension</a> : abvar -&gt; int
  val <a href="#val-frobeniuscardinality">FrobeniusCardinality</a> : abvar * int -&gt; IntInf.int
  val <a href="#val-torsionmultiple">TorsionMultiple</a> : abvar * int -&gt; IntInf.int
  val <a href="#val-torsionlowerbound">TorsionLowerBound</a> : abvar -&gt; IntInf.int
  val <a href="#val-componentgroup">ComponentGroup</a> : abvar * IntInf.int -&gt; ModSS.component_group_data
  val <a href="#val-modulardegree">ModularDegree</a> : abvar -&gt; IntInf.int
  val <a href="#val-lseriesdata">LSeriesData</a> : abvar -&gt; l_series_data
end
</pre>

### <a name="type-abvar"></a>`abvar`

```sml
type abvar
```

Modular abelian variety over `Q` ([`ModAbVar.t`](../../../math/modform/sig/MOD_AB_VAR.md#type-t), refined via `where type`).

### <a name="type-isogeny_factor"></a>`isogeny_factor`

```sml
type isogeny_factor = ModAbVar.isogeny_factor
```

Simple isogeny factor and multiplicity ([`ModAbVar.isogeny_factor`](../../../math/modform/sig/MOD_AB_VAR.md#type-isogeny_factor)).

### <a name="type-l_series_data"></a>`l_series_data`

```sml
type l_series_data = ModAbVar.l_series_data
```

Analytic L-series invariants and [`LSeries.spec`](../../../math/realinf/sig/L_SERIES.md#type-spec) ([`ModAbVar.l_series_data`](../../../math/modform/sig/MOD_AB_VAR.md#type-l_series_data)).

### <a name="val-jzero"></a>`JZero`

```sml
val JZero : int -> abvar
```

`JZero level` constructs the modular Jacobian `J_0(level)`.

### <a name="val-jone"></a>`JOne`

```sml
val JOne : int -> abvar
```

`JOne level` constructs the modular Jacobian `J_1(level)`.

### <a name="val-modularabelianvariety"></a>`ModularAbelianVariety`

```sml
val ModularAbelianVariety : ModSym.space * ModSym.subspace -> abvar
```

`ModularAbelianVariety (ms, eigSub)` constructs the optimal quotient `A_f`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : abvar -> int
```

`Dimension a` returns `dim(a)`.

### <a name="val-level"></a>`Level`

```sml
val Level : abvar -> int
```

`Level a` returns the ambient modular level `N` of `a`.

### <a name="val-issimple"></a>`IsSimple`

```sml
val IsSimple : abvar -> bool
```

`IsSimple a` tests whether `a` is simple over `Q`.

### <a name="val-integralhomology"></a>`IntegralHomology`

```sml
val IntegralHomology : abvar -> IntMat.t
```

`IntegralHomology a` returns a saturated integral basis of `H_1(a, Z)^+`.

### <a name="val-decomposition"></a>`Decomposition`

```sml
val Decomposition : abvar -> isogeny_factor list
```

`Decomposition a` splits `a` into simple isogeny factors `A_f` with multiplicities.

### <a name="val-heckeoperator"></a>`HeckeOperator`

```sml
val HeckeOperator : abvar * int -> RatMat.t
```

`HeckeOperator (a, m)` computes the matrix of `T_m` on `a`.

### <a name="val-atkinlehneroperator"></a>`AtkinLehnerOperator`

```sml
val AtkinLehnerOperator : abvar * int -> RatMat.t
```

`AtkinLehnerOperator (a, q)` computes the Atkin-Lehner involution `W_q` on `a`.

### <a name="val-endomorphismalgebradimension"></a>`EndomorphismAlgebraDimension`

```sml
val EndomorphismAlgebraDimension : abvar -> int
```

`EndomorphismAlgebraDimension a` returns `dim_Q End_Q^0(a)`.

### <a name="val-frobeniuscardinality"></a>`FrobeniusCardinality`

```sml
val FrobeniusCardinality : abvar * int -> IntInf.int
```

`FrobeniusCardinality (a, ell)` computes `#a(F_ell)` at good prime `ell`.

### <a name="val-torsionmultiple"></a>`TorsionMultiple`

```sml
val TorsionMultiple : abvar * int -> IntInf.int
```

`TorsionMultiple (a, primeBound)` computes a proven upper multiple of `|a(Q)_tors|`.

### <a name="val-torsionlowerbound"></a>`TorsionLowerBound`

```sml
val TorsionLowerBound : abvar -> IntInf.int
```

`TorsionLowerBound a` returns the rational cuspidal torsion lower bound on `|a(Q)_tors|`.

### <a name="val-componentgroup"></a>`ComponentGroup`

```sml
val ComponentGroup : abvar * IntInf.int -> ModSS.component_group_data
```

`ComponentGroup (a, p)` computes geometric/`F_p` component groups and Tamagawa number `c_p`.

### <a name="val-modulardegree"></a>`ModularDegree`

```sml
val ModularDegree : abvar -> IntInf.int
```

`ModularDegree a` computes the exact algebraic modular degree of optimal quotient `a`.

### <a name="val-lseriesdata"></a>`LSeriesData`

```sml
val LSeriesData : abvar -> l_series_data
```

`LSeriesData a` returns the analytic conductor, degree, root number, and [`LSeries.spec`](../../../math/realinf/sig/L_SERIES.md#type-spec) of `a`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_modform\_sig.sml; do not edit.</sub>
