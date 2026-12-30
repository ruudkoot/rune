# signature NAG_G22

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G22**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g22\_sig.sml](../../../../../lib/compat/nag/stats/nag_g22_sig.sml) |

## Synopsis

```sml
signature NAG_G22
structure NagG22 :> NAG_G22
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG22`](../str/NagG22.md) | NAG Mark 31.1 Chapter G22 compatibility facade. | [lib/compat/nag/stats/nag\_g22.sml](../../../../../lib/compat/nag/stats/nag_g22.sml) |

NAG Mark 31.1 Chapter `G22` compatibility facade: pure immutable handle-based
linear-model formula specification, incremental term editing, contrast
configuration, and design-matrix builder feeding [`Regression`](../../../stats/str/Regression.md), [`Glm`](../../../stats/str/Glm.md), and
[`MixedEffects`](../../../stats/str/MixedEffects.md).

**Equivalents** NAG Mark 31.1 `G22` ([`g22ya`](#val-g22ya), [`g22yb`](#val-g22yb), [`g22yc`](#val-g22yc), [`g22yd`](#val-g22yd),
[`g22ye`](#val-g22ye), [`g22za`](#val-g22za)); [`StatsFormula`](../../../stats/str/StatsFormula.md).

## Interface

<pre>
signature NAG_G22 =
sig
  type <a href="#type-formula_handle">formula_handle</a> = StatsFormula.handle_t
  val <a href="#val-g22ya">g22ya</a> : {
    <a href="#fld-g22ya.limits">limits</a> : StatsLimits.t,
    <a href="#fld-g22ya.vars">vars</a> : StatsFormula.var_spec vector,
    <a href="#fld-g22ya.formula">formula</a> : string
  } -&gt; formula_handle
  val <a href="#val-nag_lm_formula_init">nag_lm_formula_init</a> : {
    <a href="#fld-nag_lm_formula_init.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nag_lm_formula_init.vars">vars</a> : StatsFormula.var_spec vector,
    <a href="#fld-nag_lm_formula_init.formula">formula</a> : string
  } -&gt; formula_handle
  val <a href="#val-g22yb">g22yb</a> : formula_handle * string -&gt; formula_handle
  val <a href="#val-nag_lm_formula_update">nag_lm_formula_update</a> : formula_handle * string -&gt; formula_handle
  val <a href="#val-g22yc">g22yc</a> : formula_handle * string -&gt; formula_handle
  val <a href="#val-nag_lm_formula_add_term">nag_lm_formula_add_term</a> : formula_handle * string -&gt; formula_handle
  val <a href="#val-g22yd">g22yd</a> : formula_handle * string -&gt; formula_handle
  val <a href="#val-nag_lm_formula_drop_term">nag_lm_formula_drop_term</a> : formula_handle * string -&gt; formula_handle
  val <a href="#val-g22ye">g22ye</a> : formula_handle * string * StatsFormula.contrast_kind -&gt; formula_handle
  val <a href="#val-nag_lm_formula_set_contrast">nag_lm_formula_set_contrast</a> : formula_handle * string * StatsFormula.contrast_kind -&gt; formula_handle
  val <a href="#val-g22yf">g22yf</a> : formula_handle -&gt; string vector
  val <a href="#val-nag_lm_formula_terms">nag_lm_formula_terms</a> : formula_handle -&gt; string vector
  val <a href="#val-g22za">g22za</a> : formula_handle -&gt; {
    <a href="#fld-g22za.numeric">numeric</a> : (string * Tensor.f64) list,
    <a href="#fld-g22za.categorical">categorical</a> : (string * int vector) list
  } -&gt; {
    x : Tensor.f64,
    y : Tensor.f64 option,
    offset : Tensor.f64 option,
    columnNames : string vector,
    termIndices : int vector
  }
  val <a href="#val-nag_lm_design_matrix">nag_lm_design_matrix</a> : formula_handle -&gt; {
    <a href="#fld-nag_lm_design_matrix.numeric">numeric</a> : (string * Tensor.f64) list,
    <a href="#fld-nag_lm_design_matrix.categorical">categorical</a> : (string * int vector) list
  } -&gt; {
    x : Tensor.f64,
    y : Tensor.f64 option,
    offset : Tensor.f64 option,
    columnNames : string vector,
    termIndices : int vector
  }
end
</pre>

### <a name="type-formula_handle"></a>`formula_handle`

```sml
type formula_handle = StatsFormula.handle_t
```

Immutable `G22` formula and submodel specification handle ([`StatsFormula.handle_t`](../../../stats/sig/STATS_FORMULA.md#type-handle_t)).

### <a name="val-g22ya"></a>`g22ya`

```sml
val g22ya : {
  limits : StatsLimits.t,
  vars : StatsFormula.var_spec vector,
  formula : string
} -> formula_handle
```

`g22ya spec` creates an immutable `G22` formula handle ([`StatsFormula.createHandle`](../../../stats/sig/STATS_FORMULA.md#val-createhandle)).

**Equivalents** NAG [`g22ya`](#val-g22ya) ([`nag_lm_formula_init`](#val-nag_lm_formula_init)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g22ya.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g22ya.vars"></a>`vars` | `StatsFormula.var_spec vector` |  |
| <a name="fld-g22ya.formula"></a>`formula` | `string` |  |

### <a name="val-nag_lm_formula_init"></a>`nag_lm_formula_init`

```sml
val nag_lm_formula_init : {
  limits : StatsLimits.t,
  vars : StatsFormula.var_spec vector,
  formula : string
} -> formula_handle
```

`nag_lm_formula_init spec` creates an immutable `G22` formula handle ([`g22ya`](#val-g22ya)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_lm_formula_init.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_lm_formula_init.vars"></a>`vars` | `StatsFormula.var_spec vector` |  |
| <a name="fld-nag_lm_formula_init.formula"></a>`formula` | `string` |  |

### <a name="val-g22yb"></a>`g22yb`

```sml
val g22yb : formula_handle * string -> formula_handle
```

`g22yb (h, formula)` updates the formula string on an immutable handle ([`StatsFormula.withFormula`](../../../stats/sig/STATS_FORMULA.md#val-withformula)).

**Equivalents** NAG [`g22ya`](#val-g22ya) ([`nag_lm_formula_update`](#val-nag_lm_formula_update)).

### <a name="val-nag_lm_formula_update"></a>`nag_lm_formula_update`

```sml
val nag_lm_formula_update : formula_handle * string -> formula_handle
```

`nag_lm_formula_update (h, formula)` updates the formula string ([`g22yb`](#val-g22yb)).

### <a name="val-g22yc"></a>`g22yc`

```sml
val g22yc : formula_handle * string -> formula_handle
```

`g22yc (h, term)` returns a handle with Wilkinson term `term` added ([`StatsFormula.addTerm`](../../../stats/sig/STATS_FORMULA.md#val-addterm)).

**Equivalents** NAG [`g22ya`](#val-g22ya) ([`nag_lm_formula_add_term`](#val-nag_lm_formula_add_term)).

### <a name="val-nag_lm_formula_add_term"></a>`nag_lm_formula_add_term`

```sml
val nag_lm_formula_add_term : formula_handle * string -> formula_handle
```

`nag_lm_formula_add_term (h, term)` adds a term to a formula handle ([`g22yc`](#val-g22yc)).

### <a name="val-g22yd"></a>`g22yd`

```sml
val g22yd : formula_handle * string -> formula_handle
```

`g22yd (h, term)` returns a handle with Wilkinson term `term` dropped ([`StatsFormula.dropTerm`](../../../stats/sig/STATS_FORMULA.md#val-dropterm)).

**Equivalents** NAG [`g22ya`](#val-g22ya) ([`nag_lm_formula_drop_term`](#val-nag_lm_formula_drop_term)).

### <a name="val-nag_lm_formula_drop_term"></a>`nag_lm_formula_drop_term`

```sml
val nag_lm_formula_drop_term : formula_handle * string -> formula_handle
```

`nag_lm_formula_drop_term (h, term)` drops a term from a formula handle ([`g22yd`](#val-g22yd)).

### <a name="val-g22ye"></a>`g22ye`

```sml
val g22ye : formula_handle * string * StatsFormula.contrast_kind -> formula_handle
```

`g22ye (h, varName, kind)` returns a handle overriding categorical contrasts ([`StatsFormula.withContrast`](../../../stats/sig/STATS_FORMULA.md#val-withcontrast)).

**Equivalents** NAG [`g22ya`](#val-g22ya) ([`nag_lm_formula_set_contrast`](#val-nag_lm_formula_set_contrast)).

### <a name="val-nag_lm_formula_set_contrast"></a>`nag_lm_formula_set_contrast`

```sml
val nag_lm_formula_set_contrast : formula_handle * string * StatsFormula.contrast_kind -> formula_handle
```

`nag_lm_formula_set_contrast (h, varName, kind)` overrides factor contrasts ([`g22ye`](#val-g22ye)).

### <a name="val-g22yf"></a>`g22yf`

```sml
val g22yf : formula_handle -> string vector
```

`g22yf h` returns the expanded fixed-effect term names held by `h` ([`StatsFormula.handleTermNames`](../../../stats/sig/STATS_FORMULA.md#val-handletermnames)).

### <a name="val-nag_lm_formula_terms"></a>`nag_lm_formula_terms`

```sml
val nag_lm_formula_terms : formula_handle -> string vector
```

`nag_lm_formula_terms h` returns the expanded fixed-effect term names ([`g22yf`](#val-g22yf)).

### <a name="val-g22za"></a>`g22za`

```sml
val g22za : formula_handle -> {
  numeric : (string * Tensor.f64) list,
  categorical : (string * int vector) list
} -> {
  x : Tensor.f64,
  y : Tensor.f64 option,
  offset : Tensor.f64 option,
  columnNames : string vector,
  termIndices : int vector
}
```

`g22za h data` constructs the design matrix, optional response, optional offset, and column names ([`StatsFormula.buildDesignMatrix`](../../../stats/sig/STATS_FORMULA.md#val-builddesignmatrix)).

**Equivalents** NAG [`g22za`](#val-g22za) ([`nag_lm_design_matrix`](#val-nag_lm_design_matrix)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g22za.numeric"></a>`numeric` | `(string * Tensor.f64) list` |  |
| <a name="fld-g22za.categorical"></a>`categorical` | `(string * int vector) list` |  |

### <a name="val-nag_lm_design_matrix"></a>`nag_lm_design_matrix`

```sml
val nag_lm_design_matrix : formula_handle -> {
  numeric : (string * Tensor.f64) list,
  categorical : (string * int vector) list
} -> {
  x : Tensor.f64,
  y : Tensor.f64 option,
  offset : Tensor.f64 option,
  columnNames : string vector,
  termIndices : int vector
}
```

`nag_lm_design_matrix h data` constructs the linear-model design matrix ([`g22za`](#val-g22za)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_lm_design_matrix.numeric"></a>`numeric` | `(string * Tensor.f64) list` |  |
| <a name="fld-nag_lm_design_matrix.categorical"></a>`categorical` | `(string * int vector) list` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g22\_sig.sml; do not edit.</sub>
