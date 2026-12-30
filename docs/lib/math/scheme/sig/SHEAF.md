# signature SHEAF

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; **SHEAF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/math/scheme/sheaf\_sig.sml](../../../../../lib/math/scheme/sheaf_sig.sml) |

## Synopsis

```sml
signature SHEAF
structure Sheaf :> SHEAF where type 'a scheme = 'a Scheme.scheme where type 'a ideal = 'a PolyIdeal.ideal where type 'a pmodule = 'a PModule.pmodule
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Sheaf`](../str/Sheaf.md) |  | [lib/math/scheme/sheaf.sml](../../../../../lib/math/scheme/sheaf.sml) |

Coherent sheaves on projective schemes represented by graded polynomial
modules, with saturation, twists, [`sheafHom`](#val-sheafhom), and Serre-Grothendieck cohomology.

Computes `h^i(X, F(n))`, Euler characteristics, global sections, canonical
sheaves, and divisor-to-sheaf correspondences via [`P_MODULE`](../../commalg/sig/P_MODULE.md) minimal free
resolutions and local duality.

**Equivalents** Magma V2.30 H123 [`Sheaf`](../str/Sheaf.md), `StructureSheaf`, `CanonicalSheaf`,
`Twist`, `SaturateSheaf`, `FullModule`, `GlobalSectionSubmodule`,
`CohomologyDimension`, `EulerCharacteristic`, `SheafHoms`, `SheafHom`,
`IsLocallyFree`, `IsArithmeticallyCohenMacaulay`, `DivisorToSheaf`.

## Contents

[Types](#types) &middot;
[Construction and saturation](#construction-and-saturation) &middot;
[Sheaf operations](#sheaf-operations) &middot;
[Global sections, Serre-Grothendieck cohomology, and predicates](#global-sections-serre-grothendieck-cohomology-and-predicates)

## Interface

<pre>
signature SHEAF =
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
  type 'a <a href="#type-scheme">scheme</a>
  type 'a <a href="#type-ideal">ideal</a>
  type 'a <a href="#type-pmodule">pmodule</a>
  type 'a <a href="#type-sheaf">sheaf</a>
  type 'a <a href="#type-sheaf_hom_space">sheaf_hom_space</a> = {
    <a href="#fld-sheaf_hom_space.dim">dim</a> : int,
    <a href="#fld-sheaf_hom_space.basis">basis</a> : 'a pmodule vector,
    <a href="#fld-sheaf_hom_space.source">source</a> : 'a sheaf,
    <a href="#fld-sheaf_hom_space.target">target</a> : 'a sheaf
  }
  type <a href="#type-cohomology_table">cohomology_table</a> = {
    <a href="#fld-cohomology_table.mintwist">minTwist</a> : int,
    <a href="#fld-cohomology_table.maxtwist">maxTwist</a> : int,
    <a href="#fld-cohomology_table.maxdegree">maxDegree</a> : int,
    <a href="#fld-cohomology_table.entries">entries</a> : int vector vector
  }
  val <a href="#val-create">create</a> : 'a scheme * 'a pmodule -&gt; 'a sheaf
  val <a href="#val-structuresheaf">structureSheaf</a> : 'a scheme -&gt; 'a sheaf
  val <a href="#val-twistingsheaf">twistingSheaf</a> : 'a scheme * int -&gt; 'a sheaf
  val <a href="#val-idealsheaf">idealSheaf</a> : 'a scheme * 'a ideal -&gt; 'a sheaf
  val <a href="#val-canonicalsheaf">canonicalSheaf</a> :
      budget -&gt; 'a scheme -&gt; ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-tangentsheaf">tangentSheaf</a> :
      budget -&gt; 'a scheme -&gt; ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-cotangentsheaf">cotangentSheaf</a> :
      budget -&gt; 'a scheme -&gt; ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-divisortosheaf">divisorToSheaf</a> :
      budget -&gt; 'a scheme * ('a scheme * int) list
      -&gt; ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-schemeof">schemeOf</a> : 'a sheaf -&gt; 'a scheme
  val <a href="#val-moduleof">moduleOf</a> : 'a sheaf -&gt; 'a pmodule
  val <a href="#val-issaturated">isSaturated</a> : 'a sheaf -&gt; bool
  val <a href="#val-saturatesheaf">saturateSheaf</a> :
      budget -&gt; 'a sheaf -&gt; ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-fullmodule">fullModule</a> :
      budget -&gt; 'a sheaf -&gt; ('a pmodule, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-serretwist">serreTwist</a> : 'a sheaf * int -&gt; 'a sheaf
  val <a href="#val-directsum">directSum</a> : 'a sheaf * 'a sheaf -&gt; 'a sheaf
  val <a href="#val-tensorproduct">tensorProduct</a> :
      budget -&gt; 'a sheaf * 'a sheaf -&gt; ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-sheafhom">sheafHom</a> :
      budget -&gt; 'a sheaf * 'a sheaf -&gt; ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-dual">dual</a> :
      budget -&gt; 'a sheaf -&gt; ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-globalhomspace">globalHomSpace</a> :
      budget -&gt; 'a sheaf * 'a sheaf
      -&gt; ('a sheaf_hom_space, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-restriction">restriction</a> :
      budget -&gt; 'a sheaf * 'a scheme -&gt; ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-globalsections">globalSections</a> :
      budget -&gt; 'a sheaf * int
      -&gt; ('a MPoly.mpoly vector list, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-globalsectionsubmodule">globalSectionSubmodule</a> :
      budget -&gt; 'a sheaf -&gt; ('a pmodule, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-cohomologydim">cohomologyDim</a> :
      budget -&gt; 'a sheaf * int * int -&gt; (int, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-cohomologytable">cohomologyTable</a> :
      budget -&gt; 'a sheaf * {<a href="#fld-cohomologytable.mintwist">minTwist</a> : int, <a href="#fld-cohomologytable.maxtwist">maxTwist</a> : int}
      -&gt; (cohomology_table, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-eulercharacteristic">eulerCharacteristic</a> :
      budget -&gt; 'a sheaf * int -&gt; (int, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-hilbertpolynomial">hilbertPolynomial</a> :
      budget -&gt; 'a sheaf -&gt; (RatPoly.t, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-islocallyfree">isLocallyFree</a> :
      budget -&gt; 'a sheaf -&gt; (bool * int option, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-isarithmeticallycohenmacaulay">isArithmeticallyCohenMacaulay</a> :
      budget -&gt; 'a sheaf -&gt; (bool, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-isisomorphic">isIsomorphic</a> :
      budget -&gt; 'a sheaf * 'a sheaf -&gt; (bool, 'a MPoly.mpoly vector list) MathError.decision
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

### <a name="type-scheme"></a>`scheme`

```sml
type 'a scheme
```

Algebraic scheme handle matching [`SCHEME.scheme`](../sig/SCHEME.md#type-scheme) (refined via `where type`).

### <a name="type-ideal"></a>`ideal`

```sml
type 'a ideal
```

Polynomial ideal handle matching [`POLY_IDEAL.ideal`](../../commalg/sig/POLY_IDEAL.md#type-ideal) (refined via `where type`).

### <a name="type-pmodule"></a>`pmodule`

```sml
type 'a pmodule
```

Graded polynomial module handle matching [`P_MODULE.pmodule`](../../commalg/sig/P_MODULE.md#type-pmodule) (refined via `where type`).

### <a name="type-sheaf"></a>`sheaf`

```sml
type 'a sheaf
```

Immutable coherent sheaf `F = M~` on a projective scheme represented by a graded `P`\-module.

### <a name="type-sheaf_hom_space"></a>`sheaf_hom_space`

```sml
type 'a sheaf_hom_space = {
  dim : int,
  basis : 'a pmodule vector,
  source : 'a sheaf,
  target : 'a sheaf
}
```

Finite-dimensional vector space of global sheaf homomorphisms `Hom_X(F, G)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sheaf_hom_space.dim"></a>`dim` | `int` | Exact dimension `dim_K Hom_X(F, G)`. |
| <a name="fld-sheaf_hom_space.basis"></a>`basis` | `'a pmodule vector` | Basis of degree-0 module maps between saturated defining modules. |
| <a name="fld-sheaf_hom_space.source"></a>`source` | `'a sheaf` | Source coherent sheaf `F`. |
| <a name="fld-sheaf_hom_space.target"></a>`target` | `'a sheaf` | Target coherent sheaf `G`. |

### <a name="type-cohomology_table"></a>`cohomology_table`

```sml
type cohomology_table = {
  minTwist : int,
  maxTwist : int,
  maxDegree : int,
  entries : int vector vector
}
```

Cohomology table storing `entries[i][n - minTwist] = h^i(X, F(n))`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cohomology_table.mintwist"></a>`minTwist` | `int` | Minimum Serre twist `n` included in the table. |
| <a name="fld-cohomology_table.maxtwist"></a>`maxTwist` | `int` | Maximum Serre twist `n` included in the table. |
| <a name="fld-cohomology_table.maxdegree"></a>`maxDegree` | `int` | Maximum cohomological index `i` (`0 .. maxDegree`). |
| <a name="fld-cohomology_table.entries"></a>`entries` | `int vector vector` | Dimensions `h^i(X, F(n))` indexed by `(i, n - minTwist)`. |

## Construction and saturation

### <a name="val-create"></a>`create`

```sml
val create : 'a scheme * 'a pmodule -> 'a sheaf
```

`create (x, m)` constructs the coherent sheaf `m~` on projective scheme `x` from graded module `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` if `x` is not projective or rings disagree.

**Equivalents** Magma V2.30 H123 `Sheaf(M, X)`.

### <a name="val-structuresheaf"></a>`structureSheaf`

```sml
val structureSheaf : 'a scheme -> 'a sheaf
```

`structureSheaf x` constructs the structure sheaf `O_x` of projective scheme `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is affine.

**Equivalents** Magma V2.30 H123 `StructureSheaf`.

### <a name="val-twistingsheaf"></a>`twistingSheaf`

```sml
val twistingSheaf : 'a scheme * int -> 'a sheaf
```

`twistingSheaf (x, n)` constructs the Serre twisting sheaf `O_x(n)` on projective scheme `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is affine.

**Equivalents** Magma V2.30 H123 `StructureSheaf(X, n)`.

### <a name="val-idealsheaf"></a>`idealSheaf`

```sml
val idealSheaf : 'a scheme * 'a ideal -> 'a sheaf
```

`idealSheaf (x, idl)` constructs the coherent ideal sheaf of ideal `idl` on projective scheme `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` on invalid inputs.

### <a name="val-canonicalsheaf"></a>`canonicalSheaf`

```sml
val canonicalSheaf :
    budget -> 'a scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
```

`canonicalSheaf bdg x` computes the canonical/dualizing sheaf `omega_x = Ext^c_S(S/I_x, S(-n-1))~`.

**Equivalents** Magma V2.30 H123 `CanonicalSheaf`.

### <a name="val-tangentsheaf"></a>`tangentSheaf`

```sml
val tangentSheaf :
    budget -> 'a scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
```

`tangentSheaf bdg x` computes the tangent sheaf `T_x` of smooth projective scheme `x`.

**Equivalents** Magma V2.30 H123 `TangentSheaf`.

### <a name="val-cotangentsheaf"></a>`cotangentSheaf`

```sml
val cotangentSheaf :
    budget -> 'a scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
```

`cotangentSheaf bdg x` computes the sheaf of Kahler differentials `Omega^1_x` of projective scheme `x`.

### <a name="val-divisortosheaf"></a>`divisorToSheaf`

```sml
val divisorToSheaf :
    budget -> 'a scheme * ('a scheme * int) list
    -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
```

`divisorToSheaf bdg (x, comps)` converts a Weil or Cartier divisor `sum m_i * D_i` on `x` to `O_x(D)`.

**Equivalents** Magma V2.30 H123 `Sheaf(D)`, `DivisorToSheaf`.

### <a name="val-schemeof"></a>`schemeOf`

```sml
val schemeOf : 'a sheaf -> 'a scheme
```

`schemeOf f` returns the underlying projective scheme of sheaf `f`.

**Equivalents** Magma V2.30 H123 [`Scheme`](../str/Scheme.md).

### <a name="val-moduleof"></a>`moduleOf`

```sml
val moduleOf : 'a sheaf -> 'a pmodule
```

`moduleOf f` returns the currently attached graded defining [`P_MODULE.pmodule`](../../commalg/sig/P_MODULE.md#type-pmodule) of `f`.

**Equivalents** Magma V2.30 H123 `Module`.

### <a name="val-issaturated"></a>`isSaturated`

```sml
val isSaturated : 'a sheaf -> bool
```

`isSaturated f` returns `true` iff `f` already carries its saturated maximal defining module.

**Equivalents** Magma V2.30 H123 `IsSaturated`.

### <a name="val-saturatesheaf"></a>`saturateSheaf`

```sml
val saturateSheaf :
    budget -> 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
```

`saturateSheaf bdg f` computes and attaches the maximal defining module `Gamma_*(f) = (+) H^0(X, f(n))`.

**Equivalents** Magma V2.30 H123 `SaturateSheaf`.

### <a name="val-fullmodule"></a>`fullModule`

```sml
val fullModule :
    budget -> 'a sheaf -> ('a pmodule, 'a MPoly.mpoly vector list) MathError.decision
```

`fullModule bdg f` returns the saturated graded module `Gamma_*(f)` of coherent sheaf `f`.

**Equivalents** Magma V2.30 H123 `FullModule`.

## Sheaf operations

### <a name="val-serretwist"></a>`serreTwist`

```sml
val serreTwist : 'a sheaf * int -> 'a sheaf
```

`serreTwist (f, n)` returns the Serre twist `f(n)` shifting grading degrees by `n`.

**Equivalents** Magma V2.30 H123 `Twist`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : 'a sheaf * 'a sheaf -> 'a sheaf
```

`directSum (f, g)` constructs the direct sum sheaf `f (+) g` on a shared projective scheme.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if underlying schemes differ.

**Equivalents** Magma V2.30 H123 `DirectSum`.

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct :
    budget -> 'a sheaf * 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
```

`tensorProduct bdg (f, g)` computes the tensor product sheaf `f (x)_{O_X} g`.

**Equivalents** Magma V2.30 H123 `TensorProduct`.

### <a name="val-sheafhom"></a>`sheafHom`

```sml
val sheafHom :
    budget -> 'a sheaf * 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
```

`sheafHom bdg (f, g)` computes the internal Hom sheaf `Hom_{O_X}(f, g)`.

**Equivalents** Magma V2.30 H123 `SheafHoms`, `SheafHom`.

### <a name="val-dual"></a>`dual`

```sml
val dual :
    budget -> 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
```

`dual bdg f` computes the dual coherent sheaf `Hom_{O_X}(f, O_X)`.

**Equivalents** Magma V2.30 H123 `Dual`.

### <a name="val-globalhomspace"></a>`globalHomSpace`

```sml
val globalHomSpace :
    budget -> 'a sheaf * 'a sheaf
    -> ('a sheaf_hom_space, 'a MPoly.mpoly vector list) MathError.decision
```

`globalHomSpace bdg (f, g)` computes a basis of `Hom_X(f, g) = H^0(X, Hom_{O_X}(f, g))`.

**Equivalents** Magma V2.30 H123 `SheafHoms`.

### <a name="val-restriction"></a>`restriction`

```sml
val restriction :
    budget -> 'a sheaf * 'a scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision
```

`restriction bdg (f, y)` computes the pullback/restriction `f|_y` to closed subscheme `y` of `schemeOf f`.

**Equivalents** Magma V2.30 H123 `Restriction`.

## Global sections, Serre-Grothendieck cohomology, and predicates

### <a name="val-globalsections"></a>`globalSections`

```sml
val globalSections :
    budget -> 'a sheaf * int
    -> ('a MPoly.mpoly vector list, 'a MPoly.mpoly vector list) MathError.decision
```

`globalSections bdg (f, n)` returns a `K`\-basis of `H^0(X, f(n))` as graded module elements.

**Equivalents** Magma V2.30 H123 `GlobalSectionSubmodule`.

### <a name="val-globalsectionsubmodule"></a>`globalSectionSubmodule`

```sml
val globalSectionSubmodule :
    budget -> 'a sheaf -> ('a pmodule, 'a MPoly.mpoly vector list) MathError.decision
```

`globalSectionSubmodule bdg f` computes the submodule of `Gamma_*(f)` generated in degree `>= 0`.

**Equivalents** Magma V2.30 H123 `GlobalSectionSubmodule`.

### <a name="val-cohomologydim"></a>`cohomologyDim`

```sml
val cohomologyDim :
    budget -> 'a sheaf * int * int -> (int, 'a MPoly.mpoly vector list) MathError.decision
```

`cohomologyDim bdg (f, i, n)` computes `h^i(X, f(n))` via Serre-Grothendieck local duality and minimal free resolutions.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i < 0`.

**Equivalents** Magma V2.30 H123 `CohomologyDimension`.

### <a name="val-cohomologytable"></a>`cohomologyTable`

```sml
val cohomologyTable :
    budget -> 'a sheaf * {minTwist : int, maxTwist : int}
    -> (cohomology_table, 'a MPoly.mpoly vector list) MathError.decision
```

`cohomologyTable bdg (f, {minTwist, maxTwist})` computes `h^i(X, f(n))` for all `i >= 0` and `minTwist <= n <= maxTwist`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `maxTwist < minTwist` or `Budget` if span exceeds `#maxTwistRange bdg`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cohomologytable.mintwist"></a>`minTwist` | `int` |  |
| <a name="fld-cohomologytable.maxtwist"></a>`maxTwist` | `int` |  |

### <a name="val-eulercharacteristic"></a>`eulerCharacteristic`

```sml
val eulerCharacteristic :
    budget -> 'a sheaf * int -> (int, 'a MPoly.mpoly vector list) MathError.decision
```

`eulerCharacteristic bdg (f, n)` computes `chi(X, f(n)) = sum (-1)^i h^i(X, f(n))`.

**Equivalents** Magma V2.30 H123 `EulerCharacteristic`.

### <a name="val-hilbertpolynomial"></a>`hilbertPolynomial`

```sml
val hilbertPolynomial :
    budget -> 'a sheaf -> (RatPoly.t, 'a MPoly.mpoly vector list) MathError.decision
```

`hilbertPolynomial bdg f` computes the Hilbert polynomial `P_f(t) = chi(X, f(t))`.

**Equivalents** Magma V2.30 H123 `HilbertPolynomial`.

### <a name="val-islocallyfree"></a>`isLocallyFree`

```sml
val isLocallyFree :
    budget -> 'a sheaf -> (bool * int option, 'a MPoly.mpoly vector list) MathError.decision
```

`isLocallyFree bdg f` tests whether `f` is locally free on `schemeOf f`, returning its rank if so.

**Equivalents** Magma V2.30 H123 `IsLocallyFree`.

### <a name="val-isarithmeticallycohenmacaulay"></a>`isArithmeticallyCohenMacaulay`

```sml
val isArithmeticallyCohenMacaulay :
    budget -> 'a sheaf -> (bool, 'a MPoly.mpoly vector list) MathError.decision
```

`isArithmeticallyCohenMacaulay bdg f` tests whether `f` is ACM (`H^i(X, f(n)) = 0` for `0 < i < dim X`).

**Equivalents** Magma V2.30 H123 `IsArithmeticallyCohenMacaulay`.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic :
    budget -> 'a sheaf * 'a sheaf -> (bool, 'a MPoly.mpoly vector list) MathError.decision
```

`isIsomorphic bdg (f, g)` tests whether coherent sheaves `f` and `g` on the same scheme are isomorphic.

**Equivalents** Magma V2.30 H123 `IsIsomorphic`.

---

<sub>Generated by runedoc from lib/math/scheme/sheaf\_sig.sml; do not edit.</sub>
