# signature MAGMA_SHEAF

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_SHEAF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_sheaf\_sig.sml](../../../../../lib/compat/magma/geom/magma_sheaf_sig.sml) |

## Synopsis

```sml
signature MAGMA_SHEAF
structure MagmaSheaf :> MAGMA_SHEAF where type 'a sch = 'a Scheme.scheme and type 'a mod_mpol = 'a PModule.pmodule and type 'a shf_coh = 'a Sheaf.sheaf
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaSheaf`](../str/MagmaSheaf.md) | Typed Magma V2.30 coherent sheaf facade (`H123`: `ShfCoh`), dispatching directly to [`Sheaf`](#val-sheaf). | [lib/compat/magma/geom/magma\_sheaf.sml](../../../../../lib/compat/magma/geom/magma_sheaf.sml) |

Typed Magma V2.30 coherent sheaf facade (`H123`: `ShfCoh`), wrapping
[`SHEAF`](../../../math/scheme/sig/SHEAF.md) saturation, twists, sections, [`SheafHom`](#val-sheafhom), and cohomology.

**Equivalents** Magma V2.30 Handbook Chapter H123 (`ShfCoh`).

## Contents

[Types](#types) &middot;
[Construction and operations](#construction-and-operations)

## Interface

<pre>
signature MAGMA_SHEAF =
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
  type 'a <a href="#type-sch">sch</a>
  type 'a <a href="#type-mod_mpol">mod_mpol</a>
  type 'a <a href="#type-shf_coh">shf_coh</a>
  type <a href="#type-coh_table">coh_table</a> = {
    <a href="#fld-coh_table.mintwist">minTwist</a> : int,
    <a href="#fld-coh_table.maxtwist">maxTwist</a> : int,
    <a href="#fld-coh_table.maxdegree">maxDegree</a> : int,
    <a href="#fld-coh_table.entries">entries</a> : int vector vector
  }
  val <a href="#val-sheaf">Sheaf</a> : 'a mod_mpol * 'a sch -&gt; 'a shf_coh
  val <a href="#val-structuresheaf">StructureSheaf</a> : 'a sch * int -&gt; 'a shf_coh
  val <a href="#val-canonicalsheaf">CanonicalSheaf</a> :
      budget * 'a sch -&gt; ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-twist">Twist</a> : 'a shf_coh * int -&gt; 'a shf_coh
  val <a href="#val-saturatesheaf">SaturateSheaf</a> :
      budget * 'a shf_coh -&gt; ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-globalsections">GlobalSections</a> :
      budget * 'a shf_coh * int
      -&gt; ('a MPoly.mpoly vector list, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-cohomologydimension">CohomologyDimension</a> :
      budget * 'a shf_coh * int * int -&gt; (int, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-cohomologytable">CohomologyTable</a> :
      budget * 'a shf_coh * int * int -&gt; (coh_table, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-eulercharacteristic">EulerCharacteristic</a> :
      budget * 'a shf_coh * int -&gt; (int, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-sheafhom">SheafHom</a> :
      budget * 'a shf_coh * 'a shf_coh -&gt; ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-divisortosheaf">DivisorToSheaf</a> :
      budget * 'a sch * ('a sch * int) list
      -&gt; ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-islocallyfree">IsLocallyFree</a> :
      budget * 'a shf_coh -&gt; (bool * int option, 'a MPoly.mpoly vector list) MathError.decision
  val <a href="#val-isarithmeticallycohenmacaulay">IsArithmeticallyCohenMacaulay</a> :
      budget * 'a shf_coh -&gt; (bool, 'a MPoly.mpoly vector list) MathError.decision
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

Algebraic geometry resource budget matching [`SCHEME_BUDGET.t`](../../../math/scheme/sig/SCHEME_BUDGET.md#type-t).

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

### <a name="type-sch"></a>`sch`

```sml
type 'a sch
```

Algebraic scheme handle ([`SCHEME.scheme`](../../../math/scheme/sig/SCHEME.md#type-scheme), refined via `where type`).

### <a name="type-mod_mpol"></a>`mod_mpol`

```sml
type 'a mod_mpol
```

Graded polynomial module handle ([`P_MODULE.pmodule`](../../../math/commalg/sig/P_MODULE.md#type-pmodule), refined via `where type`).

### <a name="type-shf_coh"></a>`shf_coh`

```sml
type 'a shf_coh
```

Coherent sheaf handle ([`SHEAF.sheaf`](../../../math/scheme/sig/SHEAF.md#type-sheaf), refined via `where type`).

### <a name="type-coh_table"></a>`coh_table`

```sml
type coh_table = {
  minTwist : int,
  maxTwist : int,
  maxDegree : int,
  entries : int vector vector
}
```

Cohomology dimension table matching [`SHEAF.cohomology_table`](../../../math/scheme/sig/SHEAF.md#type-cohomology_table).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coh_table.mintwist"></a>`minTwist` | `int` |  |
| <a name="fld-coh_table.maxtwist"></a>`maxTwist` | `int` |  |
| <a name="fld-coh_table.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-coh_table.entries"></a>`entries` | `int vector vector` |  |

## Construction and operations

### <a name="val-sheaf"></a>`Sheaf`

```sml
val Sheaf : 'a mod_mpol * 'a sch -> 'a shf_coh
```

`Sheaf (m, x)` constructs the coherent sheaf `m~` on projective scheme `x`.

**Equivalents** Magma V2.30 H123 [`Sheaf`](#val-sheaf).

### <a name="val-structuresheaf"></a>`StructureSheaf`

```sml
val StructureSheaf : 'a sch * int -> 'a shf_coh
```

`StructureSheaf (x, n)` constructs the twisted structure sheaf `O_x(n)`.

**Equivalents** Magma V2.30 H123 [`StructureSheaf`](#val-structuresheaf).

### <a name="val-canonicalsheaf"></a>`CanonicalSheaf`

```sml
val CanonicalSheaf :
    budget * 'a sch -> ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision
```

`CanonicalSheaf (bdg, x)` computes the canonical sheaf `omega_x` on `x`.

**Equivalents** Magma V2.30 H123 [`CanonicalSheaf`](#val-canonicalsheaf).

### <a name="val-twist"></a>`Twist`

```sml
val Twist : 'a shf_coh * int -> 'a shf_coh
```

`Twist (f, n)` returns the Serre twist `f(n)`.

**Equivalents** Magma V2.30 H123 [`Twist`](#val-twist).

### <a name="val-saturatesheaf"></a>`SaturateSheaf`

```sml
val SaturateSheaf :
    budget * 'a shf_coh -> ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision
```

`SaturateSheaf (bdg, f)` attaches the maximal defining module `Gamma_*(f)` to `f`.

**Equivalents** Magma V2.30 H123 [`SaturateSheaf`](#val-saturatesheaf).

### <a name="val-globalsections"></a>`GlobalSections`

```sml
val GlobalSections :
    budget * 'a shf_coh * int
    -> ('a MPoly.mpoly vector list, 'a MPoly.mpoly vector list) MathError.decision
```

`GlobalSections (bdg, f, n)` returns a basis of `H^0(X, f(n))`.

**Equivalents** Magma V2.30 H123 `GlobalSectionSubmodule`.

### <a name="val-cohomologydimension"></a>`CohomologyDimension`

```sml
val CohomologyDimension :
    budget * 'a shf_coh * int * int -> (int, 'a MPoly.mpoly vector list) MathError.decision
```

`CohomologyDimension (bdg, f, i, n)` computes `h^i(X, f(n))`.

**Equivalents** Magma V2.30 H123 [`CohomologyDimension`](#val-cohomologydimension).

### <a name="val-cohomologytable"></a>`CohomologyTable`

```sml
val CohomologyTable :
    budget * 'a shf_coh * int * int -> (coh_table, 'a MPoly.mpoly vector list) MathError.decision
```

`CohomologyTable (bdg, f, minTwist, maxTwist)` computes the table of `h^i(X, f(n))`.

**Equivalents** Magma V2.30 H123 [`CohomologyDimension`](#val-cohomologydimension).

### <a name="val-eulercharacteristic"></a>`EulerCharacteristic`

```sml
val EulerCharacteristic :
    budget * 'a shf_coh * int -> (int, 'a MPoly.mpoly vector list) MathError.decision
```

`EulerCharacteristic (bdg, f, n)` computes `chi(X, f(n))`.

**Equivalents** Magma V2.30 H123 [`EulerCharacteristic`](#val-eulercharacteristic).

### <a name="val-sheafhom"></a>`SheafHom`

```sml
val SheafHom :
    budget * 'a shf_coh * 'a shf_coh -> ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision
```

`SheafHom (bdg, f, g)` computes the internal Hom sheaf `Hom_{O_X}(f, g)`.

**Equivalents** Magma V2.30 H123 `SheafHoms`.

### <a name="val-divisortosheaf"></a>`DivisorToSheaf`

```sml
val DivisorToSheaf :
    budget * 'a sch * ('a sch * int) list
    -> ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision
```

`DivisorToSheaf (bdg, x, comps)` builds `O_x(D)` for Weil/Cartier divisor `D = sum m_i D_i`.

**Equivalents** Magma V2.30 H123 `Sheaf(D)`.

### <a name="val-islocallyfree"></a>`IsLocallyFree`

```sml
val IsLocallyFree :
    budget * 'a shf_coh -> (bool * int option, 'a MPoly.mpoly vector list) MathError.decision
```

`IsLocallyFree (bdg, f)` tests whether `f` is locally free, returning its rank if so.

**Equivalents** Magma V2.30 H123 [`IsLocallyFree`](#val-islocallyfree).

### <a name="val-isarithmeticallycohenmacaulay"></a>`IsArithmeticallyCohenMacaulay`

```sml
val IsArithmeticallyCohenMacaulay :
    budget * 'a shf_coh -> (bool, 'a MPoly.mpoly vector list) MathError.decision
```

`IsArithmeticallyCohenMacaulay (bdg, f)` tests whether `f` is ACM.

**Equivalents** Magma V2.30 H123 [`IsArithmeticallyCohenMacaulay`](#val-isarithmeticallycohenmacaulay).

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_sheaf\_sig.sml; do not edit.</sub>
