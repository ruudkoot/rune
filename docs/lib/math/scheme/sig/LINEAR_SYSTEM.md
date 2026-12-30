# signature LINEAR_SYSTEM

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; **LINEAR_SYSTEM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/math/scheme/linear\_system\_sig.sml](../../../../../lib/math/scheme/linear_system_sig.sml) |

## Synopsis

```sml
signature LINEAR_SYSTEM
structure LinearSystem :> LINEAR_SYSTEM where type 'a ambient = 'a Scheme.ambient where type 'a scheme = 'a Scheme.scheme where type 'a scheme_map = 'a SchemeMap.scheme_map
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LinearSystem`](../str/LinearSystem.md) |  | [lib/math/scheme/linear\_system.sml](../../../../../lib/math/scheme/linear_system.sml) |

Linear systems of hypersurfaces on projective and affine ambient spaces:
sections, base loci, subsystems with point multiplicities, and maps.

Models vector subspaces of homogeneous forms of fixed degree or multi-degree
used in curve/surface adjoint systems, projections, and embeddings.

**Equivalents** Magma V2.30 H122 [`LinearSystem`](../str/LinearSystem.md), `Sections`, `BaseScheme`,
`BaseComponent`, `Dimension`, `LinearSystemTrace`, `Reduction`, `Complement`,
[`map`](../../../basis/sig/LIST.md#val-map) from linear system.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Base locus, subsystems, multiplicities, and rational maps](#base-locus-subsystems-multiplicities-and-rational-maps)

## Interface

<pre>
signature LINEAR_SYSTEM =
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
  val <a href="#val-complete">complete</a> : 'a ambient * int -&gt; 'a linear_system
  val <a href="#val-completewithbudget">completeWithBudget</a> : budget -&gt; 'a ambient * int -&gt; 'a linear_system
  val <a href="#val-completemultidegree">completeMultiDegree</a> : 'a ambient * int vector -&gt; 'a linear_system
  val <a href="#val-fromsections">fromSections</a> : 'a ambient * 'a MPoly.mpoly list -&gt; 'a linear_system
  val <a href="#val-fromscheme">fromScheme</a> :
      budget -&gt; 'a ambient * int * 'a scheme
      -&gt; ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-ambientof">ambientOf</a> : 'a linear_system -&gt; 'a ambient
  val <a href="#val-degree">degree</a> : 'a linear_system -&gt; int
  val <a href="#val-multidegree">multiDegree</a> : 'a linear_system -&gt; int vector
  val <a href="#val-sections">sections</a> : 'a linear_system -&gt; 'a MPoly.mpoly vector
  val <a href="#val-dimension">dimension</a> : 'a linear_system -&gt; int
  val <a href="#val-vectorspacedim">vectorSpaceDim</a> : 'a linear_system -&gt; int
  val <a href="#val-isempty">isEmpty</a> : 'a linear_system -&gt; bool
  val <a href="#val-containssection">containsSection</a> : 'a linear_system * 'a MPoly.mpoly -&gt; bool
  val <a href="#val-equal">equal</a> : 'a linear_system * 'a linear_system -&gt; bool
  val <a href="#val-basescheme">baseScheme</a> : 'a linear_system -&gt; 'a scheme
  val <a href="#val-baselocus">baseLocus</a> : budget -&gt; 'a linear_system -&gt; ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isbasepointfree">isBasePointFree</a> : budget -&gt; 'a linear_system -&gt; bool
  val <a href="#val-basecomponents">baseComponents</a> :
      budget -&gt; ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) -&gt; 'a linear_system
      -&gt; ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-throughpoints">throughPoints</a> : 'a linear_system * 'a vector list -&gt; 'a linear_system
  val <a href="#val-throughpointswithmult">throughPointsWithMult</a> : 'a linear_system * ('a vector * int) list -&gt; 'a linear_system
  val <a href="#val-containingscheme">containingScheme</a> :
      budget -&gt; 'a linear_system * 'a scheme
      -&gt; ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-subsystem">subsystem</a> : 'a linear_system * 'a MPoly.mpoly list -&gt; 'a linear_system
  val <a href="#val-intersection">intersection</a> : 'a linear_system * 'a linear_system -&gt; 'a linear_system
  val <a href="#val-sum">sum</a> : 'a linear_system * 'a linear_system -&gt; 'a linear_system
  val <a href="#val-complement">complement</a> : 'a linear_system * 'a linear_system -&gt; 'a linear_system
  val <a href="#val-reduction">reduction</a> :
      budget -&gt; 'a linear_system * 'a scheme
      -&gt; ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-traceonscheme">traceOnScheme</a> :
      budget -&gt; 'a linear_system * 'a scheme
      -&gt; ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-definingmap">definingMap</a> : 'a linear_system * 'a scheme -&gt; 'a scheme_map
  val <a href="#val-imageofmap">imageOfMap</a> :
      budget -&gt; 'a linear_system * 'a scheme
      -&gt; ('a scheme * 'a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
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

Immutable linear system of hypersurfaces of fixed degree on an ambient space.

## Construction and inspection

### <a name="val-complete"></a>`complete`

```sml
val complete : 'a ambient * int -> 'a linear_system
```

`complete (amb, deg)` builds the complete linear system `|O(deg)|` of degree-`deg` forms on `amb`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 0` or `Budget` if monomial count exceeds default limits.

**Equivalents** Magma V2.30 H122 `LinearSystem(A, d)`.

### <a name="val-completewithbudget"></a>`completeWithBudget`

```sml
val completeWithBudget : budget -> 'a ambient * int -> 'a linear_system
```

`completeWithBudget bdg (amb, deg)` builds the complete linear system `|O(deg)|` under explicit `bdg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 0` or `Budget`.

### <a name="val-completemultidegree"></a>`completeMultiDegree`

```sml
val completeMultiDegree : 'a ambient * int vector -> 'a linear_system
```

`completeMultiDegree (amb, mdeg)` builds the complete linear system of multi-degree `mdeg` on product-projective `amb`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid multi-degree.

**Equivalents** Magma V2.30 H122 `LinearSystem(A, mdeg)`.

### <a name="val-fromsections"></a>`fromSections`

```sml
val fromSections : 'a ambient * 'a MPoly.mpoly list -> 'a linear_system
```

`fromSections (amb, forms)` builds the linear system spanned by homogeneous forms `forms` on `amb`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if forms have mismatched degrees or invalid specs.

**Equivalents** Magma V2.30 H122 `LinearSystem(A, S)`.

### <a name="val-fromscheme"></a>`fromScheme`

```sml
val fromScheme :
    budget -> 'a ambient * int * 'a scheme
    -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
```

`fromScheme bdg (amb, deg, x)` builds the linear system of degree-`deg` forms on `amb` vanishing on subscheme `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 0` or ambients disagree.

**Equivalents** Magma V2.30 H122 `LinearSystem(L, X)`.

### <a name="val-ambientof"></a>`ambientOf`

```sml
val ambientOf : 'a linear_system -> 'a ambient
```

`ambientOf ls` returns the ambient space of linear system `ls`.

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a linear_system -> int
```

`degree ls` returns the total degree of forms in `ls`.

### <a name="val-multidegree"></a>`multiDegree`

```sml
val multiDegree : 'a linear_system -> int vector
```

`multiDegree ls` returns the multi-degree vector of forms in `ls`.

### <a name="val-sections"></a>`sections`

```sml
val sections : 'a linear_system -> 'a MPoly.mpoly vector
```

`sections ls` returns a linearly independent basis of defining forms of `ls`.

**Equivalents** Magma V2.30 H122 `Sections`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : 'a linear_system -> int
```

`dimension ls` returns the projective dimension `vectorSpaceDim ls - 1` (`~1` for the empty system).

**Equivalents** Magma V2.30 H122 `Dimension`.

### <a name="val-vectorspacedim"></a>`vectorSpaceDim`

```sml
val vectorSpaceDim : 'a linear_system -> int
```

`vectorSpaceDim ls` returns the vector-space dimension `Vector.length (sections ls)`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : 'a linear_system -> bool
```

`isEmpty ls` returns `true` iff `vectorSpaceDim ls = 0`.

### <a name="val-containssection"></a>`containsSection`

```sml
val containsSection : 'a linear_system * 'a MPoly.mpoly -> bool
```

`containsSection (ls, f)` tests whether polynomial `f` lies in the linear span of `sections ls`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a linear_system * 'a linear_system -> bool
```

`equal (ls1, ls2)` tests whether `ls1` and `ls2` span the same vector space of forms.

## Base locus, subsystems, multiplicities, and rational maps

### <a name="val-basescheme"></a>`baseScheme`

```sml
val baseScheme : 'a linear_system -> 'a scheme
```

`baseScheme ls` returns the scheme-theoretic base locus cut out by `sections ls`.

**Equivalents** Magma V2.30 H122 `BaseScheme`.

### <a name="val-baselocus"></a>`baseLocus`

```sml
val baseLocus : budget -> 'a linear_system -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision
```

`baseLocus bdg ls` computes the saturated base locus of `ls` in `ambientOf ls`.

**Equivalents** Magma V2.30 H122 `BaseScheme`.

### <a name="val-isbasepointfree"></a>`isBasePointFree`

```sml
val isBasePointFree : budget -> 'a linear_system -> bool
```

`isBasePointFree bdg ls` returns `true` iff `baseLocus bdg ls` is empty.

### <a name="val-basecomponents"></a>`baseComponents`

```sml
val baseComponents :
    budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a linear_system
    -> ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision
```

`baseComponents bdg factorUni ls` computes the irreducible components of the base locus of `ls`.

**Equivalents** Magma V2.30 H122 `BaseComponent`.

### <a name="val-throughpoints"></a>`throughPoints`

```sml
val throughPoints : 'a linear_system * 'a vector list -> 'a linear_system
```

`throughPoints (ls, pts)` computes the linear subsystem of `ls` vanishing at every point in `pts`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if any point has wrong coordinate length.

**Equivalents** Magma V2.30 H122 `LinearSystem(L, pts)`.

### <a name="val-throughpointswithmult"></a>`throughPointsWithMult`

```sml
val throughPointsWithMult : 'a linear_system * ('a vector * int) list -> 'a linear_system
```

`throughPointsWithMult (ls, ptMults)` computes the subsystem vanishing to multiplicity `>= m` at each `(pt, m)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any multiplicity is `< 0`, or `DimensionMismatch`.

**Equivalents** Magma V2.30 H122 `LinearSystem(L, pts, mults)`.

### <a name="val-containingscheme"></a>`containingScheme`

```sml
val containingScheme :
    budget -> 'a linear_system * 'a scheme
    -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
```

`containingScheme bdg (ls, x)` computes the linear subsystem of `ls` vanishing identically on subscheme `x`.

**Equivalents** Magma V2.30 H122 `LinearSystem(L, X)`.

### <a name="val-subsystem"></a>`subsystem`

```sml
val subsystem : 'a linear_system * 'a MPoly.mpoly list -> 'a linear_system
```

`subsystem (ls, forms)` intersects `ls` with the span of `forms`.

### <a name="val-intersection"></a>`intersection`

```sml
val intersection : 'a linear_system * 'a linear_system -> 'a linear_system
```

`intersection (ls1, ls2)` returns the intersection of two linear systems of the same degree.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if ambients or degrees differ.

### <a name="val-sum"></a>`sum`

```sml
val sum : 'a linear_system * 'a linear_system -> 'a linear_system
```

`sum (ls1, ls2)` returns the linear span of `ls1` and `ls2` of the same degree.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if ambients or degrees differ.

### <a name="val-complement"></a>`complement`

```sml
val complement : 'a linear_system * 'a linear_system -> 'a linear_system
```

`complement (ls, sub)` returns a complementary linear subsystem to `sub` inside `ls`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is not contained in `ls`.

**Equivalents** Magma V2.30 H122 `Complement`.

### <a name="val-reduction"></a>`reduction`

```sml
val reduction :
    budget -> 'a linear_system * 'a scheme
    -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
```

`reduction bdg (ls, fixedHyp)` divides out fixed hypersurface component `fixedHyp` from `ls`.

**Equivalents** Magma V2.30 H122 `Reduction`.

### <a name="val-traceonscheme"></a>`traceOnScheme`

```sml
val traceOnScheme :
    budget -> 'a linear_system * 'a scheme
    -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision
```

`traceOnScheme bdg (ls, x)` restricts `ls` to the trace linear system on subscheme `x` modulo `I_x`.

**Equivalents** Magma V2.30 H122 `LinearSystemTrace`.

### <a name="val-definingmap"></a>`definingMap`

```sml
val definingMap : 'a linear_system * 'a scheme -> 'a scheme_map
```

`definingMap (ls, x)` constructs the rational map `x -> P^r` defined by `sections ls` (`r = dimension ls`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `isEmpty ls` or `x` lies in a different ambient space.

**Equivalents** Magma V2.30 H122 `map<X -> P^r | Sections(L)>`.

### <a name="val-imageofmap"></a>`imageOfMap`

```sml
val imageOfMap :
    budget -> 'a linear_system * 'a scheme
    -> ('a scheme * 'a scheme_map, 'a GroebnerCtx.poly list) MathError.decision
```

`imageOfMap bdg (ls, x)` computes the image scheme and rational map induced by `ls` on `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `isEmpty ls`.

---

<sub>Generated by runedoc from lib/math/scheme/linear\_system\_sig.sml; do not edit.</sub>
