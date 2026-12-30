# signature GB_WALK

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **GB_WALK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/math/commalg/gb\_walk\_sig.sml](../../../../../lib/math/commalg/gb_walk_sig.sml) |

## Synopsis

```sml
signature GB_WALK
structure GbWalk :> GB_WALK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GbWalk`](../str/GbWalk.md) |  | [lib/math/commalg/gb\_walk.sml](../../../../../lib/math/commalg/gb_walk.sml) |

Collart-Kalkbrener-Mall Groebner Walk for converting Groebner bases of
arbitrary (including positive-dimensional) polynomial ideals between global
monomial orders via straight-line, perturbed, or fractal walks across the
Groebner fan.

**Equivalents** Magma `GroebnerBasis` (Walk); Singular `gwalk`, `pwalk`,
`fwalk`.

## Interface

<pre>
signature GB_WALK =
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
  datatype <a href="#type-walk_mode">walk_mode</a> =
      <a href="#con-standardwalk">StandardWalk</a>
    | <a href="#con-perturbedwalk">PerturbedWalk</a>
    | <a href="#con-fractalwalk">FractalWalk</a>
  type 'a <a href="#type-walk_result">walk_result</a> = {
    <a href="#fld-walk_result.basis">basis</a> : 'a GroebnerCtx.poly list,
    <a href="#fld-walk_result.steps">steps</a> : int,
    <a href="#fld-walk_result.facetscrossed">facetsCrossed</a> : int
  }
  val <a href="#val-initialform">initialForm</a> : 'a RingCtx.ring_ctx -&gt; IntInf.int vector * 'a GroebnerCtx.poly -&gt; 'a GroebnerCtx.poly
  val <a href="#val-nextweight">nextWeight</a> :
      IntInf.int vector * IntInf.int vector * 'a GroebnerCtx.poly list
      -&gt; (Rational.t * IntInf.int vector) option
  val <a href="#val-walk">walk</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; {<a href="#fld-walk.sourcegb">sourceGb</a> : 'a GroebnerCtx.poly list, <a href="#fld-walk.targetorder">targetOrder</a> : GroebnerCtx.mono_order, <a href="#fld-walk.mode">mode</a> : walk_mode}
      -&gt; ('a walk_result, 'a GroebnerCtx.poly list) MathError.decision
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

### <a name="type-walk_mode"></a>`walk_mode`

```sml
datatype walk_mode =
    StandardWalk
  | PerturbedWalk
  | FractalWalk
```

Groebner fan traversal strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-standardwalk"></a>`StandardWalk` |  | Direct straight-line weight-vector walk (Collart-Kalkbrener-Mall). |
| <a name="con-perturbedwalk"></a>`PerturbedWalk` |  | Generic perturbation avoiding high-codimension cones (Amrhein-Gloor-Kuchlin). |
| <a name="con-fractalwalk"></a>`FractalWalk` |  | Recursive symbolic perturbation walk (Tran / Fukuda-Jensen-Lauritzen-Thomas). |

### <a name="type-walk_result"></a>`walk_result`

```sml
type 'a walk_result = {
  basis : 'a GroebnerCtx.poly list,
  steps : int,
  facetsCrossed : int
}
```

Completed Groebner walk basis and cone-crossing statistics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-walk_result.basis"></a>`basis` | `'a GroebnerCtx.poly list` |  |
| <a name="fld-walk_result.steps"></a>`steps` | `int` |  |
| <a name="fld-walk_result.facetscrossed"></a>`facetsCrossed` | `int` |  |

### <a name="val-initialform"></a>`initialForm`

```sml
val initialForm : 'a RingCtx.ring_ctx -> IntInf.int vector * 'a GroebnerCtx.poly -> 'a GroebnerCtx.poly
```

`initialForm ctx (w, p)` extracts the `w`\-weighted initial form `in_w(p)` of maximal `w`\-degree.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if weight length mismatches `p`.

### <a name="val-nextweight"></a>`nextWeight`

```sml
val nextWeight :
    IntInf.int vector * IntInf.int vector * 'a GroebnerCtx.poly list
    -> (Rational.t * IntInf.int vector) option
```

`nextWeight (wCur, wTarget, gb)` computes the next facet crossing parameter `t in (0, 1]` and weight vector along `wCur -> wTarget`.

### <a name="val-walk"></a>`walk`

```sml
val walk :
    budget -> 'a RingCtx.field_ctx
    -> {sourceGb : 'a GroebnerCtx.poly list, targetOrder : GroebnerCtx.mono_order, mode : walk_mode}
    -> ('a walk_result, 'a GroebnerCtx.poly list) MathError.decision
```

`walk bdg fctx {sourceGb, targetOrder, mode}` converts `sourceGb` to a reduced Groebner basis under `targetOrder`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `targetOrder` is not global.

**Equivalents** Singular `gwalk`, `pwalk`, `fwalk`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-walk.sourcegb"></a>`sourceGb` | `'a GroebnerCtx.poly list` |  |
| <a name="fld-walk.targetorder"></a>`targetOrder` | `GroebnerCtx.mono_order` |  |
| <a name="fld-walk.mode"></a>`mode` | `walk_mode` |  |

---

<sub>Generated by runedoc from lib/math/commalg/gb\_walk\_sig.sml; do not edit.</sub>
