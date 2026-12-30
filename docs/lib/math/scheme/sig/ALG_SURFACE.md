# signature ALG_SURFACE

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; **ALG_SURFACE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/math/scheme/alg\_surface\_sig.sml](../../../../../lib/math/scheme/alg_surface_sig.sml) |

## Synopsis

```sml
signature ALG_SURFACE
structure AlgSurface :> ALG_SURFACE where type 'a ambient = 'a Scheme.ambient where type 'a scheme = 'a Scheme.scheme where type 'a scheme_map = 'a SchemeMap.scheme_map where type 'a linear_system = 'a LinearSystem.linear_system
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AlgSurface`](../str/AlgSurface.md) |  | [lib/math/scheme/alg\_surface.sml](../../../../../lib/math/scheme/alg_surface.sml) |

Algebraic surfaces: invariants `(p_g, q, K^2, chi)`, Beck-Schicho formal
desingularization, Kodaira-Enriques classification, Del Pezzo 1-9, and K3.

Provides formal desingularization of singular surfaces, adjoint linear
systems, canonical and pluricanonical maps, contraction of `(-1)`\-curves to
minimal models, Del Pezzo anticanonical analysis/lines/parametrization,
rational surface parametrization, and K3 surface recognition.

**Equivalents** Magma V2.30 H126 `Surface`, `ResolveSingFormal`,
`GeometricGenusOfDesingularization`, `Irregularity`, `ArithmeticGenus`,
`ChernNumber`, `KodairaEnriquesType`, `MinimalModelRationalSurface`,
`DelPezzoSurface`, `ParametrizeDelPezzo`, `ParametrizeProjectiveHypersurface`,
`IsRational`, `K3Surface`.

## Contents

[Types](#types) &middot;
[Construction and basic inspection](#construction-and-basic-inspection) &middot;
[Formal desingularization, invariants, adjoint systems, and Kodaira-Enriques](#formal-desingularization-invariants-adjoint-systems-and-kodaira-enriques) &middot;
[Del Pezzo surfaces (degrees 1-9), rational parametrization, and K3 models](#del-pezzo-surfaces-degrees-1-9-rational-parametrization-and-k3-models)

## Interface

<pre>
signature ALG_SURFACE =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxambientdim">maxAmbientDim</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxblowupsteps">maxBlowupSteps</a> : int,
    <a href="#fld-budget.maxtwistrange">maxTwistRange</a> : int,
    <a href="#fld-budget.maxpoints">maxPoints</a> : int,
    <a href="#fld-budget.maxprecisionbits">maxPrecisionBits</a> : int,
    <a href="#fld-budget.maxquadraturenodes">maxQuadratureNodes</a> : int,
    <a href="#fld-budget.maxfancones">maxFanCones</a> : int
  }
  type 'a <a href="#type-ambient">ambient</a>
  type 'a <a href="#type-scheme">scheme</a>
  type 'a <a href="#type-scheme_map">scheme_map</a>
  type 'a <a href="#type-linear_system">linear_system</a>
  type 'a <a href="#type-surface">surface</a>
  datatype <a href="#type-kodaira_class">kodaira_class</a> =
      <a href="#con-rational">Rational</a>
    | <a href="#con-ruled">Ruled</a> of {<a href="#fld-ruled.basegenus">baseGenus</a> : int}
    | <a href="#con-k3">K3</a>
    | <a href="#con-enriques">Enriques</a>
    | <a href="#con-abelian">Abelian</a>
    | <a href="#con-bielliptic">Bielliptic</a>
    | <a href="#con-properlyelliptic">ProperlyElliptic</a>
    | <a href="#con-generaltype">GeneralType</a>
  type <a href="#type-surface_invariants">surface_invariants</a> = {
    <a href="#fld-surface_invariants.geometricgenus">geometricGenus</a> : int,
    <a href="#fld-surface_invariants.irregularity">irregularity</a> : int,
    <a href="#fld-surface_invariants.eulerchar">eulerChar</a> : int,
    <a href="#fld-surface_invariants.canonicalselfint">canonicalSelfInt</a> : int,
    <a href="#fld-surface_invariants.kodairadimension">kodairaDimension</a> : int,
    <a href="#fld-surface_invariants.isminimal">isMinimal</a> : bool,
    <a href="#fld-surface_invariants.classification">classification</a> : kodaira_class
  }
  type 'a <a href="#type-formal_component">formal_component</a> = {
    <a href="#fld-formal_component.centerideal">centerIdeal</a> : 'a MPoly.mpoly list,
    <a href="#fld-formal_component.paramseries">paramSeries</a> : 'a PowerSeries.ser vector,
    <a href="#fld-formal_component.canonicalorder">canonicalOrder</a> : int
  }
  type 'a <a href="#type-formal_desing">formal_desing</a> = {
    <a href="#fld-formal_desing.surface">surface</a> : 'a surface,
    <a href="#fld-formal_desing.components">components</a> : 'a formal_component list,
    <a href="#fld-formal_desing.isonlysimplesing">isOnlySimpleSing</a> : bool
  }
  type 'a <a href="#type-del_pezzo_info">del_pezzo_info</a> = {
    <a href="#fld-del_pezzo_info.degree">degree</a> : int,
    <a href="#fld-del_pezzo_info.anticanonicalmodel">anticanonicalModel</a> : 'a surface,
    <a href="#fld-del_pezzo_info.anticanonicalmap">anticanonicalMap</a> : 'a scheme_map,
    <a href="#fld-del_pezzo_info.lines">lines</a> : 'a scheme list,
    <a href="#fld-del_pezzo_info.issmooth">isSmooth</a> : bool
  }
  type 'a <a href="#type-minimal_model_result">minimal_model_result</a> = {
    <a href="#fld-minimal_model_result.minimalsurface">minimalSurface</a> : 'a surface,
    <a href="#fld-minimal_model_result.contractionmap">contractionMap</a> : 'a scheme_map,
    <a href="#fld-minimal_model_result.contractedcurves">contractedCurves</a> : 'a scheme list
  }
  datatype 'a <a href="#type-rational_param">rational_param</a> =
      <a href="#con-p2param">P2Param</a> of 'a scheme_map
    | <a href="#con-conicbundle">ConicBundle</a> of {<a href="#fld-conicbundle.basemap">baseMap</a> : 'a scheme_map, <a href="#fld-conicbundle.fiberconic">fiberConic</a> : 'a MPoly.mpoly}
    | <a href="#con-delpezzoreduction">DelPezzoReduction</a> of {<a href="#fld-delpezzoreduction.degree">degree</a> : int, <a href="#fld-delpezzoreduction.map">map</a> : 'a scheme_map}
  val <a href="#val-fromscheme">fromScheme</a> : budget -&gt; 'a scheme -&gt; ('a surface, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-hypersurfacep3">hypersurfaceP3</a> : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -&gt; 'a surface
  val <a href="#val-toscheme">toScheme</a> : 'a surface -&gt; 'a scheme
  val <a href="#val-ambientof">ambientOf</a> : 'a surface -&gt; 'a ambient
  val <a href="#val-degree">degree</a> : budget -&gt; 'a surface -&gt; (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isnonsingular">isNonsingular</a> : budget -&gt; 'a surface -&gt; bool
  val <a href="#val-isonlysimplesingularities">isOnlySimpleSingularities</a> :
      budget -&gt; 'a surface -&gt; (bool * string list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-resolvesing">resolveSing</a> : budget -&gt; 'a surface -&gt; ('a formal_desing, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-geometricgenus">geometricGenus</a> : budget -&gt; 'a surface -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-irregularity">irregularity</a> : budget -&gt; 'a surface -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-holomorphiceulerchar">holomorphicEulerChar</a> : budget -&gt; 'a surface -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-canonicalselfintersection">canonicalSelfIntersection</a> : budget -&gt; 'a surface -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-plurigenus">plurigenus</a> : budget -&gt; 'a surface * int -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-invariants">invariants</a> : budget -&gt; 'a surface -&gt; (surface_invariants, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-kodairaenriquestype">kodairaEnriquesType</a> :
      budget -&gt; 'a surface -&gt; (kodaira_class * int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-adjointlinearsystem">adjointLinearSystem</a> :
      budget -&gt; 'a surface * int * int -&gt; ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-canonicalmap">canonicalMap</a> : budget -&gt; 'a surface -&gt; ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-pluricanonicalmap">pluricanonicalMap</a> :
      budget -&gt; 'a surface * int -&gt; ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-contractminusonecurves">contractMinusOneCurves</a> :
      budget -&gt; 'a surface -&gt; ('a minimal_model_result, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-delpezzo">delPezzo</a> :
      budget -&gt; 'a RingCtx.field_ctx * int * 'a MPoly.mpoly list
      -&gt; ('a surface, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isdelpezzo">isDelPezzo</a> :
      budget -&gt; 'a surface -&gt; (bool * int option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-delpezzoanalysis">delPezzoAnalysis</a> :
      budget -&gt; 'a surface -&gt; ('a del_pezzo_info, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-delpezzolines">delPezzoLines</a> :
      budget -&gt; 'a AlgClosure.closure * 'a surface
      -&gt; ('a AlgClosure.closure * 'a AlgClosure.elt MPoly.mpoly list list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-parametrizedelpezzo">parametrizeDelPezzo</a> :
      budget -&gt; 'a surface -&gt; ('a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-parametrizerational">parametrizeRational</a> :
      budget -&gt; 'a surface -&gt; ('a rational_param option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isrational">isRational</a> : budget -&gt; 'a surface -&gt; (bool, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-k3surface">k3Surface</a> :
      budget -&gt; 'a RingCtx.field_ctx * 'a MPoly.mpoly list
      -&gt; ('a surface, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isk3surface">isK3Surface</a> : budget -&gt; 'a surface -&gt; (bool, 'a GroebnerCtx.poly list) MathError.decision
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAmbientDim : int,
  maxDegree : int,
  maxBasisSize : int,
  maxBlowupSteps : int,
  maxTwistRange : int,
  maxPoints : int,
  maxPrecisionBits : int,
  maxQuadratureNodes : int,
  maxFanCones : int
}
```

Algebraic geometry resource budget matching [`SCHEME_BUDGET.t`](../sig/SCHEME_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxambientdim"></a>`maxAmbientDim` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxblowupsteps"></a>`maxBlowupSteps` | `int` |  |
| <a name="fld-budget.maxtwistrange"></a>`maxTwistRange` | `int` |  |
| <a name="fld-budget.maxpoints"></a>`maxPoints` | `int` |  |
| <a name="fld-budget.maxprecisionbits"></a>`maxPrecisionBits` | `int` |  |
| <a name="fld-budget.maxquadraturenodes"></a>`maxQuadratureNodes` | `int` |  |
| <a name="fld-budget.maxfancones"></a>`maxFanCones` | `int` |  |

### <a name="type-ambient"></a>`ambient`

```sml
type 'a ambient
```

Ambient space handle matching [`SCHEME.ambient`](../sig/SCHEME.md#type-ambient) (refined via `where type`).

### <a name="type-scheme"></a>`scheme`

```sml
type 'a scheme
```

Algebraic scheme handle matching [`SCHEME.scheme`](../sig/SCHEME.md#type-scheme) (refined via `where type`).

### <a name="type-scheme_map"></a>`scheme_map`

```sml
type 'a scheme_map
```

Scheme map handle matching [`SCHEME_MAP.scheme_map`](../sig/SCHEME_MAP.md#type-scheme_map) (refined via `where type`).

### <a name="type-linear_system"></a>`linear_system`

```sml
type 'a linear_system
```

Linear system handle matching [`LINEAR_SYSTEM.linear_system`](../sig/LINEAR_SYSTEM.md#type-linear_system) (refined via `where type`).

### <a name="type-surface"></a>`surface`

```sml
type 'a surface
```

Immutable algebraic surface handle wrapping a 2-dimensional projective scheme.

### <a name="type-kodaira_class"></a>`kodaira_class`

```sml
datatype kodaira_class =
    Rational
  | Ruled of {baseGenus : int}
  | K3
  | Enriques
  | Abelian
  | Bielliptic
  | ProperlyElliptic
  | GeneralType
```

Kodaira-Enriques birational classification of an algebraic surface.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rational"></a>`Rational` |  | Kodaira dimension `~1`, `p_g = q = 0`. |
| <a name="con-ruled"></a>`Ruled` | `{baseGenus : int}` | Kodaira dimension `~1`, `q = baseGenus >= 1`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ruled.basegenus"></a>`baseGenus` | `int` |  |
| <a name="con-k3"></a>`K3` |  | Kodaira dimension `0`, `p_g = 1, q = 0`. |
| <a name="con-enriques"></a>`Enriques` |  | Kodaira dimension `0`, `p_g = 0, q = 0, P_2 = 1`. |
| <a name="con-abelian"></a>`Abelian` |  | Kodaira dimension `0`, `p_g = 1, q = 2`. |
| <a name="con-bielliptic"></a>`Bielliptic` |  | Kodaira dimension `0`, `p_g = 0, q = 1`. |
| <a name="con-properlyelliptic"></a>`ProperlyElliptic` |  | Kodaira dimension `1`. |
| <a name="con-generaltype"></a>`GeneralType` |  | Kodaira dimension `2`. |

### <a name="type-surface_invariants"></a>`surface_invariants`

```sml
type surface_invariants = {
  geometricGenus : int,
  irregularity : int,
  eulerChar : int,
  canonicalSelfInt : int,
  kodairaDimension : int,
  isMinimal : bool,
  classification : kodaira_class
}
```

Birational and numerical invariants `(p_g, q, chi, K^2, kappa)` of a surface.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-surface_invariants.geometricgenus"></a>`geometricGenus` | `int` | Geometric genus `p_g = h^0(S, K_S)`. |
| <a name="fld-surface_invariants.irregularity"></a>`irregularity` | `int` | Irregularity `q = h^1(S, O_S)`. |
| <a name="fld-surface_invariants.eulerchar"></a>`eulerChar` | `int` | Holomorphic Euler characteristic `chi(O_S) = 1 - q + p_g`. |
| <a name="fld-surface_invariants.canonicalselfint"></a>`canonicalSelfInt` | `int` | Canonical self-intersection `K_S^2` (on minimal model). |
| <a name="fld-surface_invariants.kodairadimension"></a>`kodairaDimension` | `int` | Kodaira dimension `kappa in {~1, 0, 1, 2}`. |
| <a name="fld-surface_invariants.isminimal"></a>`isMinimal` | `bool` | `true` iff no `(-1)`\-curves remain to contract. |
| <a name="fld-surface_invariants.classification"></a>`classification` | `kodaira_class` | Kodaira-Enriques class of the surface. |

### <a name="type-formal_component"></a>`formal_component`

```sml
type 'a formal_component = {
  centerIdeal : 'a MPoly.mpoly list,
  paramSeries : 'a PowerSeries.ser vector,
  canonicalOrder : int
}
```

Single prime-divisor component of a Beck-Schicho formal desingularization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formal_component.centerideal"></a>`centerIdeal` | `'a MPoly.mpoly list` | Ideal of the center on the surface. |
| <a name="fld-formal_component.paramseries"></a>`paramSeries` | `'a PowerSeries.ser vector` | Formal parametrization series along the prime divisor. |
| <a name="fld-formal_component.canonicalorder"></a>`canonicalOrder` | `int` | Order of vanishing of the pullback of a canonical form. |

### <a name="type-formal_desing"></a>`formal_desing`

```sml
type 'a formal_desing = {
  surface : 'a surface,
  components : 'a formal_component list,
  isOnlySimpleSing : bool
}
```

Output of Beck-Schicho formal desingularization (`ResolveSingFormal`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formal_desing.surface"></a>`surface` | `'a surface` | Input algebraic surface. |
| <a name="fld-formal_desing.components"></a>`components` | `'a formal_component list` | Formal prime divisors resolving the singular locus. |
| <a name="fld-formal_desing.isonlysimplesing"></a>`isOnlySimpleSing` | `bool` | `true` iff all singularities are rational double points (ADE). |

### <a name="type-del_pezzo_info"></a>`del_pezzo_info`

```sml
type 'a del_pezzo_info = {
  degree : int,
  anticanonicalModel : 'a surface,
  anticanonicalMap : 'a scheme_map,
  lines : 'a scheme list,
  isSmooth : bool
}
```

Anticanonical model and exceptional lines of a Del Pezzo surface of degree `1..9`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-del_pezzo_info.degree"></a>`degree` | `int` | Del Pezzo degree `d = K_S^2` in `1..9`. |
| <a name="fld-del_pezzo_info.anticanonicalmodel"></a>`anticanonicalModel` | `'a surface` | Anticanonical model in `P^d` (`d >= 3`) or weighted projective space. |
| <a name="fld-del_pezzo_info.anticanonicalmap"></a>`anticanonicalMap` | `'a scheme_map` | Anticanonical morphism `S -> anticanonicalModel`. |
| <a name="fld-del_pezzo_info.lines"></a>`lines` | `'a scheme list` | `K`\-rational `(-1)`\-lines found on `anticanonicalModel`. |
| <a name="fld-del_pezzo_info.issmooth"></a>`isSmooth` | `bool` | `true` iff `S` is nonsingular (not weak Del Pezzo). |

### <a name="type-minimal_model_result"></a>`minimal_model_result`

```sml
type 'a minimal_model_result = {
  minimalSurface : 'a surface,
  contractionMap : 'a scheme_map,
  contractedCurves : 'a scheme list
}
```

Result of contracting `(-1)`\-curves toward a minimal model.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minimal_model_result.minimalsurface"></a>`minimalSurface` | `'a surface` | Contracted surface model. |
| <a name="fld-minimal_model_result.contractionmap"></a>`contractionMap` | `'a scheme_map` | Birational contraction morphism `S -> minimalSurface`. |
| <a name="fld-minimal_model_result.contractedcurves"></a>`contractedCurves` | `'a scheme list` | Exceptional `(-1)`\-curves contracted. |

### <a name="type-rational_param"></a>`rational_param`

```sml
datatype 'a rational_param =
    P2Param of 'a scheme_map
  | ConicBundle of {baseMap : 'a scheme_map, fiberConic : 'a MPoly.mpoly}
  | DelPezzoReduction of {degree : int, map : 'a scheme_map}
```

Rational surface parametrization witness: `P^2` map, conic bundle, or Del Pezzo reduction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-p2param"></a>`P2Param` | `'a scheme_map` | Birational map `P^2 -> S`. |
| <a name="con-conicbundle"></a>`ConicBundle` | `{baseMap : 'a scheme_map, fiberConic : 'a MPoly.mpoly}` | Conic bundle `S -> P^1`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-conicbundle.basemap"></a>`baseMap` | `'a scheme_map` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-conicbundle.fiberconic"></a>`fiberConic` | `'a MPoly.mpoly` |  |
| <a name="con-delpezzoreduction"></a>`DelPezzoReduction` | `{degree : int, map : 'a scheme_map}` | Reduction to Del Pezzo of degree [`degree`](#val-degree). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-delpezzoreduction.degree"></a>`degree` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-delpezzoreduction.map"></a>`map` | `'a scheme_map` |  |

## Construction and basic inspection

### <a name="val-fromscheme"></a>`fromScheme`

```sml
val fromScheme : budget -> 'a scheme -> ('a surface, 'a GroebnerCtx.poly list) MathError.decision
```

`fromScheme bdg x` validates that `x` is a 2-dimensional projective scheme and wraps it as a surface.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is not a 2-dimensional projective scheme.

**Equivalents** Magma V2.30 H126 `Surface`.

### <a name="val-hypersurfacep3"></a>`hypersurfaceP3`

```sml
val hypersurfaceP3 : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -> 'a surface
```

`hypersurfaceP3 (fctx, vars, f)` constructs a projective surface `{f = 0}` in `P^3` over `fctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `Vector.length vars <> 4` or `f` is non-homogeneous.

**Equivalents** Magma V2.30 H126 `Surface(P3, f)`.

### <a name="val-toscheme"></a>`toScheme`

```sml
val toScheme : 'a surface -> 'a scheme
```

`toScheme s` returns the underlying [`SCHEME.scheme`](../sig/SCHEME.md#type-scheme) handle of surface `s`.

### <a name="val-ambientof"></a>`ambientOf`

```sml
val ambientOf : 'a surface -> 'a ambient
```

`ambientOf s` returns the ambient projective space of surface `s`.

### <a name="val-degree"></a>`degree`

```sml
val degree : budget -> 'a surface -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
```

`degree bdg s` computes the projective degree of surface `s`.

**Equivalents** Magma V2.30 H126 `Degree`.

### <a name="val-isnonsingular"></a>`isNonsingular`

```sml
val isNonsingular : budget -> 'a surface -> bool
```

`isNonsingular bdg s` tests whether surface `s` is smooth everywhere.

**Equivalents** Magma V2.30 H126 `IsNonsingular`.

### <a name="val-isonlysimplesingularities"></a>`isOnlySimpleSingularities`

```sml
val isOnlySimpleSingularities :
    budget -> 'a surface -> (bool * string list, 'a GroebnerCtx.poly list) MathError.decision
```

`isOnlySimpleSingularities bdg s` tests whether `s` has only ADE Du Val singularities, returning their types.

**Equivalents** Magma V2.30 H126 `HasOnlySimpleSingularities`.

## Formal desingularization, invariants, adjoint systems, and Kodaira-Enriques

### <a name="val-resolvesing"></a>`resolveSing`

```sml
val resolveSing : budget -> 'a surface -> ('a formal_desing, 'a GroebnerCtx.poly list) MathError.decision
```

`resolveSing bdg s` computes a Beck-Schicho formal desingularization of projective surface `s`.

**Equivalents** Magma V2.30 H126 `ResolveSingFormal`.

### <a name="val-geometricgenus"></a>`geometricGenus`

```sml
val geometricGenus : budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`geometricGenus bdg s` computes the geometric genus `p_g(S)` of a desingularization of `s`.

**Equivalents** Magma V2.30 H126 `GeometricGenusOfDesingularization`.

### <a name="val-irregularity"></a>`irregularity`

```sml
val irregularity : budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`irregularity bdg s` computes the irregularity `q(S) = h^1(S, O_S)` of a desingularization of `s`.

**Equivalents** Magma V2.30 H126 `Irregularity`.

### <a name="val-holomorphiceulerchar"></a>`holomorphicEulerChar`

```sml
val holomorphicEulerChar : budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`holomorphicEulerChar bdg s` computes `chi(O_S) = 1 - q(S) + p_g(S)`.

**Equivalents** Magma V2.30 H126 `ArithmeticGenus` (plus 1).

### <a name="val-canonicalselfintersection"></a>`canonicalSelfIntersection`

```sml
val canonicalSelfIntersection : budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`canonicalSelfIntersection bdg s` computes `K_S^2` on a smooth model of `s`.

**Equivalents** Magma V2.30 H126 `ChernNumber(S, 1)`.

### <a name="val-plurigenus"></a>`plurigenus`

```sml
val plurigenus : budget -> 'a surface * int -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`plurigenus bdg (s, m)` computes the `m`\-th plurigenus `P_m(S) = h^0(S, m * K_S)` for `m >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 1`.

**Equivalents** Magma V2.30 H126 `PlurigenusOfDesingularization`.

### <a name="val-invariants"></a>`invariants`

```sml
val invariants : budget -> 'a surface -> (surface_invariants, 'a GroebnerCtx.poly list) MathError.decision
```

`invariants bdg s` computes the full invariant summary `(p_g, q, chi, K^2, kappa, class)` of `s`.

**Equivalents** Magma V2.30 H126 `KodairaEnriquesType`.

### <a name="val-kodairaenriquestype"></a>`kodairaEnriquesType`

```sml
val kodairaEnriquesType :
    budget -> 'a surface -> (kodaira_class * int, 'a GroebnerCtx.poly list) MathError.decision
```

`kodairaEnriquesType bdg s` determines the Kodaira-Enriques class and Kodaira dimension of `s`.

**Equivalents** Magma V2.30 H126 `KodairaEnriquesType`.

### <a name="val-adjointlinearsystem"></a>`adjointLinearSystem`

```sml
val adjointLinearSystem :
    budget -> 'a surface * int * int -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
```

`adjointLinearSystem bdg (s, m, n)` computes the adjoint linear system `|m * K_S + n * H|` on `s`.

**Equivalents** Magma V2.30 H126 `HomAdjoints`.

### <a name="val-canonicalmap"></a>`canonicalMap`

```sml
val canonicalMap : budget -> 'a surface -> ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
```

`canonicalMap bdg s` computes the canonical rational map `S -> P^{p_g - 1}` of `s`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p_g(S) = 0`.

**Equivalents** Magma V2.30 H126 `CanonicalMap`.

### <a name="val-pluricanonicalmap"></a>`pluricanonicalMap`

```sml
val pluricanonicalMap :
    budget -> 'a surface * int -> ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
```

`pluricanonicalMap bdg (s, m)` computes the `m`\-canonical rational map `|m * K_S|` for `m >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 1` or `P_m(S) = 0`.

**Equivalents** Magma V2.30 H126 `PluricanonicalMap`.

### <a name="val-contractminusonecurves"></a>`contractMinusOneCurves`

```sml
val contractMinusOneCurves :
    budget -> 'a surface -> ('a minimal_model_result, 'a GroebnerCtx.poly list) MathError.decision
```

`contractMinusOneCurves bdg s` iteratively contracts `(-1)`\-curves on `s` toward a minimal model.

**Equivalents** Magma V2.30 H126 `MinimalModelRationalSurface`, `MinimalModelGeneralType`.

## Del Pezzo surfaces (degrees 1-9), rational parametrization, and K3 models

### <a name="val-delpezzo"></a>`delPezzo`

```sml
val delPezzo :
    budget -> 'a RingCtx.field_ctx * int * 'a MPoly.mpoly list
    -> ('a surface, 'a GroebnerCtx.poly list) MathError.decision
```

`delPezzo bdg (fctx, deg, eqs)` validates and constructs a Del Pezzo surface of degree `deg` in `1..9`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 1` or `deg > 9` or `eqs` do not define a Del Pezzo model.

**Equivalents** Magma V2.30 H126 `DelPezzoSurface`.

### <a name="val-isdelpezzo"></a>`isDelPezzo`

```sml
val isDelPezzo :
    budget -> 'a surface -> (bool * int option, 'a GroebnerCtx.poly list) MathError.decision
```

`isDelPezzo bdg s` tests whether `s` is a Del Pezzo surface, returning `SOME d` (`1 <= d <= 9`) if so.

**Equivalents** Magma V2.30 H126 `IsDelPezzo`.

### <a name="val-delpezzoanalysis"></a>`delPezzoAnalysis`

```sml
val delPezzoAnalysis :
    budget -> 'a surface -> ('a del_pezzo_info, 'a GroebnerCtx.poly list) MathError.decision
```

`delPezzoAnalysis bdg s` computes the degree, anticanonical model, map, and rational `(-1)`\-lines of Del Pezzo `s`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `s` is not a Del Pezzo surface.

### <a name="val-delpezzolines"></a>`delPezzoLines`

```sml
val delPezzoLines :
    budget -> 'a AlgClosure.closure * 'a surface
    -> ('a AlgClosure.closure * 'a AlgClosure.elt MPoly.mpoly list list, 'a GroebnerCtx.poly list) MathError.decision
```

`delPezzoLines bdg (ac, s)` finds all geometric `(-1)`\-lines on Del Pezzo surface `s` over [`AlgClosure`](../../algebra/str/AlgClosure.md).

**Equivalents** Magma V2.30 H126 `Lines` on Del Pezzo surfaces.

### <a name="val-parametrizedelpezzo"></a>`parametrizeDelPezzo`

```sml
val parametrizeDelPezzo :
    budget -> 'a surface -> ('a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision
```

`parametrizeDelPezzo bdg s` computes a birational parametrization `P^2 -> s` for Del Pezzo surface `s` if rational.

**Equivalents** Magma V2.30 H126 `ParametrizeDelPezzo`, `ParametrizeDegree3DelPezzo`, `ParametrizeDegree4DelPezzo`.

### <a name="val-parametrizerational"></a>`parametrizeRational`

```sml
val parametrizeRational :
    budget -> 'a surface -> ('a rational_param option, 'a GroebnerCtx.poly list) MathError.decision
```

`parametrizeRational bdg s` attempts full rational parametrization of surface `s` via adjoint reduction and Del Pezzo/conic models.

**Equivalents** Magma V2.30 H126 `ParametrizeProjectiveHypersurface`, `ParametrizePencil`.

### <a name="val-isrational"></a>`isRational`

```sml
val isRational : budget -> 'a surface -> (bool, 'a GroebnerCtx.poly list) MathError.decision
```

`isRational bdg s` tests Castelnuovo's rationality criterion (`q = P_2 = 0`) for surface `s`.

**Equivalents** Magma V2.30 H126 `IsRational`.

### <a name="val-k3surface"></a>`k3Surface`

```sml
val k3Surface :
    budget -> 'a RingCtx.field_ctx * 'a MPoly.mpoly list
    -> ('a surface, 'a GroebnerCtx.poly list) MathError.decision
```

`k3Surface bdg (fctx, eqs)` validates and constructs a K3 surface model (quartic in `P^3`, complete intersection, etc.).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `eqs` do not define a K3 surface.

**Equivalents** Magma V2.30 H126 `K3Surface`.

### <a name="val-isk3surface"></a>`isK3Surface`

```sml
val isK3Surface : budget -> 'a surface -> (bool, 'a GroebnerCtx.poly list) MathError.decision
```

`isK3Surface bdg s` tests whether smooth/ADE surface `s` is a K3 surface (`kappa = 0, p_g = 1, q = 0`).

---

<sub>Generated by runedoc from lib/math/scheme/alg\_surface\_sig.sml; do not edit.</sub>
