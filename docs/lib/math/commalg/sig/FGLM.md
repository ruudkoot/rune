# signature FGLM

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **FGLM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/math/commalg/fglm\_sig.sml](../../../../../lib/math/commalg/fglm_sig.sml) |

## Synopsis

```sml
signature FGLM
structure Fglm :> FGLM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Fglm`](../str/Fglm.md) |  | [lib/math/commalg/fglm.sml](../../../../../lib/math/commalg/fglm.sml) |

Faugere-Gianni-Lazard-Mora (FGLM) exact linear-algebra Groebner basis order
conversion for zero-dimensional polynomial ideals, converting a `GrevLex`
Groebner basis to `Lex` or any target global monomial order in `O(n D^3)`.

**Equivalents** Magma `GroebnerBasis` (FGLM conversion); Singular `fglm`;
SageMath `Ideal.transformed_basis`.

## Interface

<pre>
signature FGLM =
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
  type 'a <a href="#type-fglm_result">fglm_result</a> = {
    <a href="#fld-fglm_result.basis">basis</a> : 'a GroebnerCtx.poly list,
    <a href="#fld-fglm_result.normalmonos">normalMonos</a> : MPoly.mono list,
    <a href="#fld-fglm_result.quotientdim">quotientDim</a> : int,
    <a href="#fld-fglm_result.multmatrices">multMatrices</a> : 'a MatCtx.mat vector
  }
  val <a href="#val-iszerodimensional">isZeroDimensional</a> : 'a GroebnerCtx.poly list -&gt; bool
  val <a href="#val-quotientbasis">quotientBasis</a> : 'a GroebnerCtx.poly list -&gt; MPoly.mono list option
  val <a href="#val-convert">convert</a> :
      budget -&gt; 'a RingCtx.field_ctx
      -&gt; {<a href="#fld-convert.sourcegb">sourceGb</a> : 'a GroebnerCtx.poly list, <a href="#fld-convert.targetorder">targetOrder</a> : GroebnerCtx.mono_order}
      -&gt; ('a fglm_result, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-converttolex">convertToLex</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; 'a GroebnerCtx.poly list
      -&gt; ('a fglm_result, 'a GroebnerCtx.poly list) MathError.decision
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

### <a name="type-fglm_result"></a>`fglm_result`

```sml
type 'a fglm_result = {
  basis : 'a GroebnerCtx.poly list,
  normalMonos : MPoly.mono list,
  quotientDim : int,
  multMatrices : 'a MatCtx.mat vector
}
```

Outcome of FGLM basis conversion including quotient basis and multiplication matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fglm_result.basis"></a>`basis` | `'a GroebnerCtx.poly list` |  |
| <a name="fld-fglm_result.normalmonos"></a>`normalMonos` | `MPoly.mono list` |  |
| <a name="fld-fglm_result.quotientdim"></a>`quotientDim` | `int` |  |
| <a name="fld-fglm_result.multmatrices"></a>`multMatrices` | `'a MatCtx.mat vector` |  |

### <a name="val-iszerodimensional"></a>`isZeroDimensional`

```sml
val isZeroDimensional : 'a GroebnerCtx.poly list -> bool
```

`isZeroDimensional gb` tests whether the ideal `<gb>` has finite vector-space dimension `dim_K K[x]/<gb> < oo`.

### <a name="val-quotientbasis"></a>`quotientBasis`

```sml
val quotientBasis : 'a GroebnerCtx.poly list -> MPoly.mono list option
```

`quotientBasis gb` enumerates the standard monomial basis of `K[x]/<gb>`, returning `NONE` if positive-dimensional.

### <a name="val-convert"></a>`convert`

```sml
val convert :
    budget -> 'a RingCtx.field_ctx
    -> {sourceGb : 'a GroebnerCtx.poly list, targetOrder : GroebnerCtx.mono_order}
    -> ('a fglm_result, 'a GroebnerCtx.poly list) MathError.decision
```

`convert bdg fctx {sourceGb, targetOrder}` converts zero-dimensional Groebner basis `sourceGb` to `targetOrder` via FGLM.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sourceGb` is not zero-dimensional or `targetOrder` is not global.

**Equivalents** Singular `fglm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convert.sourcegb"></a>`sourceGb` | `'a GroebnerCtx.poly list` |  |
| <a name="fld-convert.targetorder"></a>`targetOrder` | `GroebnerCtx.mono_order` |  |

### <a name="val-converttolex"></a>`convertToLex`

```sml
val convertToLex :
    budget -> 'a RingCtx.field_ctx -> 'a GroebnerCtx.poly list
    -> ('a fglm_result, 'a GroebnerCtx.poly list) MathError.decision
```

`convertToLex bdg fctx sourceGb` converts zero-dimensional Groebner basis `sourceGb` directly to pure `Lex` order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sourceGb` is not zero-dimensional.

---

<sub>Generated by runedoc from lib/math/commalg/fglm\_sig.sml; do not edit.</sub>
