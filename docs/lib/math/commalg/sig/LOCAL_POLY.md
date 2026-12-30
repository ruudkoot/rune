# signature LOCAL_POLY

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **LOCAL_POLY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/math/commalg/local\_poly\_sig.sml](../../../../../lib/math/commalg/local_poly_sig.sml) |

## Synopsis

```sml
signature LOCAL_POLY
structure LocalPoly :> LOCAL_POLY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LocalPoly`](../str/LocalPoly.md) |  | [lib/math/commalg/local\_poly.sml](../../../../../lib/math/commalg/local_poly.sml) |

Local polynomial rings `K[x_1, ..., x_n]_{<x_1, ..., x_n>}` with local
monomial orders (`NegGrevLex` / `NegLex`), Mora tangent-cone standard bases,
local ideal operations, local Krull dimension and multiplicity, tangent
cones, and isolated singularity Milnor and Tjurina numbers.

**Equivalents** Magma `Localization`, `LocalPolynomialRing`, `StandardBasis`,
`MilnorNumber`, `TjurinaNumber`; Singular `std` (`ds`/`ls`), `milnor`,
`tjurina`, `vdim`, `mult`, `tangentcone`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Mora standard bases and local ideal operations](#mora-standard-bases-and-local-ideal-operations) &middot;
[Singularity invariants: dimension, multiplicity, tangent cone, Milnor and Tjurina](#singularity-invariants-dimension-multiplicity-tangent-cone-milnor-and-tjurina)

## Interface

<pre>
signature LOCAL_POLY =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxspolys">maxSPolys</a> : int,
    <a href="#fld-budget.maxmatrixrows">maxMatrixRows</a> : int,
    <a href="#fld-budget.maxmatrixcols">maxMatrixCols</a> : int,
    <a href="#fld-budget.maxnnz">maxNnz</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxterms">maxTerms</a> : int
  }
  type 'a <a href="#type-local_ring">local_ring</a>
  type 'a <a href="#type-local_ideal">local_ideal</a>
  val <a href="#val-init">init</a> : 'a RingCtx.field_ctx * MPoly.ring_spec * GroebnerCtx.mono_order -&gt; 'a local_ring
  val <a href="#val-spec">spec</a> : 'a local_ring -&gt; MPoly.ring_spec
  val <a href="#val-order">order</a> : 'a local_ring -&gt; GroebnerCtx.mono_order
  val <a href="#val-ideal">ideal</a> : 'a local_ring * 'a MPoly.mpoly list -&gt; 'a local_ideal
  val <a href="#val-gens">gens</a> : 'a local_ideal -&gt; 'a MPoly.mpoly list
  val <a href="#val-standardbasis">standardBasis</a> :
      budget -&gt; 'a local_ideal
      -&gt; ('a local_ideal * 'a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-moranormalform">moraNormalForm</a> :
      budget -&gt; 'a local_ideal * 'a MPoly.mpoly
      -&gt; ('a MPoly.mpoly, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-ismember">isMember</a> : budget -&gt; 'a local_ideal * 'a MPoly.mpoly -&gt; bool
  val <a href="#val-isunit">isUnit</a> : budget -&gt; 'a local_ideal -&gt; bool
  val <a href="#val-equal">equal</a> : budget -&gt; 'a local_ideal * 'a local_ideal -&gt; bool
  val <a href="#val-add">add</a> : 'a local_ideal * 'a local_ideal -&gt; 'a local_ideal
  val <a href="#val-mul">mul</a> : 'a local_ideal * 'a local_ideal -&gt; 'a local_ideal
  val <a href="#val-intersect">intersect</a> :
      budget -&gt; 'a local_ideal * 'a local_ideal
      -&gt; ('a local_ideal, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-colon">colon</a> :
      budget -&gt; 'a local_ideal * 'a local_ideal
      -&gt; ('a local_ideal, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-localdimension">localDimension</a> : budget -&gt; 'a local_ideal -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-localmultiplicity">localMultiplicity</a> : budget -&gt; 'a local_ideal -&gt; (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-tangentcone">tangentCone</a> :
      budget -&gt; 'a local_ideal
      -&gt; ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-jacobianideal">jacobianIdeal</a> : 'a local_ring * 'a MPoly.mpoly -&gt; 'a local_ideal
  val <a href="#val-milnornumber">milnorNumber</a> : budget -&gt; 'a local_ring * 'a MPoly.mpoly -&gt; (int option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-tjurinanumber">tjurinaNumber</a> : budget -&gt; 'a local_ring * 'a MPoly.mpoly -&gt; (int option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isisolatedsingularity">isIsolatedSingularity</a> : budget -&gt; 'a local_ring * 'a MPoly.mpoly -&gt; bool
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxSPolys : int,
  maxMatrixRows : int,
  maxMatrixCols : int,
  maxNnz : int,
  maxBasisSize : int,
  maxDegree : int,
  maxTerms : int
}
```

Commutative algebra resource budget matching [`COMM_ALG_BUDGET.t`](../sig/COMM_ALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxspolys"></a>`maxSPolys` | `int` |  |
| <a name="fld-budget.maxmatrixrows"></a>`maxMatrixRows` | `int` |  |
| <a name="fld-budget.maxmatrixcols"></a>`maxMatrixCols` | `int` |  |
| <a name="fld-budget.maxnnz"></a>`maxNnz` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxterms"></a>`maxTerms` | `int` |  |

### <a name="type-local_ring"></a>`local_ring`

```sml
type 'a local_ring
```

Local polynomial ring handle `K[x_1, ..., x_n]_{<x_1, ..., x_n>}` with a local monomial order.

### <a name="type-local_ideal"></a>`local_ideal`

```sml
type 'a local_ideal
```

Ideal of a local polynomial ring carrying generators and optional Mora standard basis witness.

## Construction and inspection

### <a name="val-init"></a>`init`

```sml
val init : 'a RingCtx.field_ctx * MPoly.ring_spec * GroebnerCtx.mono_order -> 'a local_ring
```

`init (fctx, spec, order)` constructs the local polynomial ring over `fctx` under local order `order`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `order` is not a local monomial order.

**Equivalents** Magma `LocalPolynomialRing`.

### <a name="val-spec"></a>`spec`

```sml
val spec : 'a local_ring -> MPoly.ring_spec
```

`spec lr` returns the variable descriptor of `lr`.

### <a name="val-order"></a>`order`

```sml
val order : 'a local_ring -> GroebnerCtx.mono_order
```

`order lr` returns the local monomial order of `lr`.

### <a name="val-ideal"></a>`ideal`

```sml
val ideal : 'a local_ring * 'a MPoly.mpoly list -> 'a local_ideal
```

`ideal (lr, gens)` constructs the local ideal generated by `gens` in `lr`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if any generator spec disagrees with `lr`.

### <a name="val-gens"></a>`gens`

```sml
val gens : 'a local_ideal -> 'a MPoly.mpoly list
```

`gens id` returns the generating polynomials of `id`.

## Mora standard bases and local ideal operations

### <a name="val-standardbasis"></a>`standardBasis`

```sml
val standardBasis :
    budget -> 'a local_ideal
    -> ('a local_ideal * 'a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision
```

`standardBasis bdg id` computes the Mora tangent-cone standard basis of `id`.

**Equivalents** Magma `StandardBasis`; Singular `std`.

### <a name="val-moranormalform"></a>`moraNormalForm`

```sml
val moraNormalForm :
    budget -> 'a local_ideal * 'a MPoly.mpoly
    -> ('a MPoly.mpoly, 'a GroebnerCtx.poly list) MathError.decision
```

`moraNormalForm bdg (id, f)` computes Mora's ecart-ordered normal form of `f` modulo `id`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `f` has a different spec.

### <a name="val-ismember"></a>`isMember`

```sml
val isMember : budget -> 'a local_ideal * 'a MPoly.mpoly -> bool
```

`isMember bdg (id, f)` tests local ideal membership `f in id` via Mora normal form.

### <a name="val-isunit"></a>`isUnit`

```sml
val isUnit : budget -> 'a local_ideal -> bool
```

`isUnit bdg id` tests whether `id` is the unit ideal (contains an invertible element with nonzero constant term).

### <a name="val-equal"></a>`equal`

```sml
val equal : budget -> 'a local_ideal * 'a local_ideal -> bool
```

`equal bdg (i1, i2)` tests equality of local ideals `i1` and `i2`.

### <a name="val-add"></a>`add`

```sml
val add : 'a local_ideal * 'a local_ideal -> 'a local_ideal
```

`add (i1, i2)` returns the local ideal sum `i1 + i2`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a local_ideal * 'a local_ideal -> 'a local_ideal
```

`mul (i1, i2)` returns the local ideal product `i1 * i2`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect :
    budget -> 'a local_ideal * 'a local_ideal
    -> ('a local_ideal, 'a GroebnerCtx.poly list) MathError.decision
```

`intersect bdg (i1, i2)` computes local ideal intersection `i1 cap i2`.

### <a name="val-colon"></a>`colon`

```sml
val colon :
    budget -> 'a local_ideal * 'a local_ideal
    -> ('a local_ideal, 'a GroebnerCtx.poly list) MathError.decision
```

`colon bdg (i1, i2)` computes the local ideal quotient `(i1 : i2)`.

## Singularity invariants: dimension, multiplicity, tangent cone, Milnor and Tjurina

### <a name="val-localdimension"></a>`localDimension`

```sml
val localDimension : budget -> 'a local_ideal -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`localDimension bdg id` computes the local Krull dimension `dim (K[x]_m / id)` (`~1` for unit ideal).

### <a name="val-localmultiplicity"></a>`localMultiplicity`

```sml
val localMultiplicity : budget -> 'a local_ideal -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
```

`localMultiplicity bdg id` computes the Samuel multiplicity of `K[x]_m / id` at the origin.

**Equivalents** Singular `mult`.

### <a name="val-tangentcone"></a>`tangentCone`

```sml
val tangentCone :
    budget -> 'a local_ideal
    -> ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision
```

`tangentCone bdg id` computes the ideal of lowest-degree homogeneous initial forms of `id`.

**Equivalents** Singular `tangentcone`.

### <a name="val-jacobianideal"></a>`jacobianIdeal`

```sml
val jacobianIdeal : 'a local_ring * 'a MPoly.mpoly -> 'a local_ideal
```

`jacobianIdeal (lr, f)` constructs the local Jacobian ideal `<df/dx_0, ..., df/dx_{n-1}>` in `lr`.

### <a name="val-milnornumber"></a>`milnorNumber`

```sml
val milnorNumber : budget -> 'a local_ring * 'a MPoly.mpoly -> (int option, 'a GroebnerCtx.poly list) MathError.decision
```

`milnorNumber bdg (lr, f)` computes the Milnor number `dim_K K[x]_m / J(f)` (`SOME mu`, or `NONE` if non-isolated).

**Equivalents** Magma `MilnorNumber`; Singular `milnor`.

### <a name="val-tjurinanumber"></a>`tjurinaNumber`

```sml
val tjurinaNumber : budget -> 'a local_ring * 'a MPoly.mpoly -> (int option, 'a GroebnerCtx.poly list) MathError.decision
```

`tjurinaNumber bdg (lr, f)` computes the Tjurina number `dim_K K[x]_m / (<f> + J(f))` (`SOME tau`, or `NONE` if non-isolated).

**Equivalents** Magma `TjurinaNumber`; Singular `tjurina`.

### <a name="val-isisolatedsingularity"></a>`isIsolatedSingularity`

```sml
val isIsolatedSingularity : budget -> 'a local_ring * 'a MPoly.mpoly -> bool
```

`isIsolatedSingularity bdg (lr, f)` tests whether `f` defines an isolated hypersurface singularity at the origin.

---

<sub>Generated by runedoc from lib/math/commalg/local\_poly\_sig.sml; do not edit.</sub>
