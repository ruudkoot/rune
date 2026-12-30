# signature NAG_G11

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G11**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g11\_sig.sml](../../../../../lib/compat/nag/stats/nag_g11_sig.sml) |

## Synopsis

```sml
signature NAG_G11
structure NagG11 :> NAG_G11
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG11`](../str/NagG11.md) | NAG Mark 31.1 Chapter G11 compatibility facade. | [lib/compat/nag/stats/nag\_g11.sml](../../../../../lib/compat/nag/stats/nag_g11.sml) |

NAG Mark 31.1 Chapter `G11` compatibility facade: multi-way contingency
tables, cross-tabulation, marginalization, Deming-Stephan IPF log-linear
models, chi-square tests, and binary/ordered probit.

**Equivalents** NAG Mark 31.1 `G11` ([`g11aa`](#val-g11aa), [`g11ab`](#val-g11ab), [`g11ac`](#val-g11ac), [`g11ba`](#val-g11ba),
[`g11bb`](#val-g11bb), [`g11ca`](#val-g11ca)); [`Contingency`](../../../stats/str/Contingency.md), [`HypothesisTest`](../../../stats/str/HypothesisTest.md).

## Interface

<pre>
signature NAG_G11 =
sig
  val <a href="#val-g11aa">g11aa</a> : {<a href="#fld-g11aa.correct">correct</a> : bool, <a href="#fld-g11aa.simulatepvalue">simulatePValue</a> : bool, <a href="#fld-g11aa.nsim">nSim</a> : int, <a href="#fld-g11aa.seed">seed</a> : Word64.word} -&gt; int vector vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_contab_chi_sq">nag_contab_chi_sq</a> : {<a href="#fld-nag_contab_chi_sq.correct">correct</a> : bool, <a href="#fld-nag_contab_chi_sq.simulatepvalue">simulatePValue</a> : bool, <a href="#fld-nag_contab_chi_sq.nsim">nSim</a> : int, <a href="#fld-nag_contab_chi_sq.seed">seed</a> : Word64.word} -&gt; int vector vector -&gt; HypothesisTest.test_result
  val <a href="#val-g11ab">g11ab</a> : {<a href="#fld-g11ab.limits">limits</a> : StatsLimits.t, <a href="#fld-g11ab.x">x</a> : Tensor.f64, <a href="#fld-g11ab.y">y</a> : Tensor.i64, <a href="#fld-g11ab.maxiter">maxIter</a> : int, <a href="#fld-g11ab.tol">tol</a> : real} -&gt; Contingency.probit_fit
  val <a href="#val-nag_contab_probit">nag_contab_probit</a> : {<a href="#fld-nag_contab_probit.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_contab_probit.x">x</a> : Tensor.f64, <a href="#fld-nag_contab_probit.y">y</a> : Tensor.i64, <a href="#fld-nag_contab_probit.maxiter">maxIter</a> : int, <a href="#fld-nag_contab_probit.tol">tol</a> : real} -&gt; Contingency.probit_fit
  val <a href="#val-g11ac">g11ac</a> : {<a href="#fld-g11ac.limits">limits</a> : StatsLimits.t, <a href="#fld-g11ac.x">x</a> : Tensor.f64, <a href="#fld-g11ac.y">y</a> : Tensor.i64, <a href="#fld-g11ac.maxiter">maxIter</a> : int, <a href="#fld-g11ac.tol">tol</a> : real} -&gt; Contingency.ordered_probit_fit
  val <a href="#val-nag_contab_ordered_probit">nag_contab_ordered_probit</a> : {<a href="#fld-nag_contab_ordered_probit.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_contab_ordered_probit.x">x</a> : Tensor.f64, <a href="#fld-nag_contab_ordered_probit.y">y</a> : Tensor.i64, <a href="#fld-nag_contab_ordered_probit.maxiter">maxIter</a> : int, <a href="#fld-nag_contab_ordered_probit.tol">tol</a> : real} -&gt; Contingency.ordered_probit_fit
  val <a href="#val-g11ba">g11ba</a> : {<a href="#fld-g11ba.dims">dims</a> : int vector, <a href="#fld-g11ba.observations">observations</a> : Tensor.i64} -&gt; Contingency.table
  val <a href="#val-nag_contab_crosstab">nag_contab_crosstab</a> : {<a href="#fld-nag_contab_crosstab.dims">dims</a> : int vector, <a href="#fld-nag_contab_crosstab.observations">observations</a> : Tensor.i64} -&gt; Contingency.table
  val <a href="#val-g11bb">g11bb</a> : Contingency.table -&gt; int list -&gt; Contingency.table
  val <a href="#val-nag_contab_marginal">nag_contab_marginal</a> : Contingency.table -&gt; int list -&gt; Contingency.table
  val <a href="#val-g11ca">g11ca</a> : {
    <a href="#fld-g11ca.limits">limits</a> : StatsLimits.t, <a href="#fld-g11ca.table">table</a> : Contingency.table, <a href="#fld-g11ca.margins">margins</a> : int list list, <a href="#fld-g11ca.maxiter">maxIter</a> : int, <a href="#fld-g11ca.tol">tol</a> : real
  } -&gt; Contingency.loglin_result
  val <a href="#val-nag_contab_loglin_ipf">nag_contab_loglin_ipf</a> : {
    <a href="#fld-nag_contab_loglin_ipf.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_contab_loglin_ipf.table">table</a> : Contingency.table, <a href="#fld-nag_contab_loglin_ipf.margins">margins</a> : int list list, <a href="#fld-nag_contab_loglin_ipf.maxiter">maxIter</a> : int, <a href="#fld-nag_contab_loglin_ipf.tol">tol</a> : real
  } -&gt; Contingency.loglin_result
end
</pre>

### <a name="val-g11aa"></a>`g11aa`

```sml
val g11aa : {correct : bool, simulatePValue : bool, nSim : int, seed : Word64.word} -> int vector vector -> HypothesisTest.test_result
```

`g11aa opts table` performs a 2-way Pearson chi-square independence test ([`HypothesisTest.chiSqCont`](../../../stats/sig/HYPOTHESIS_TEST.md#val-chisqcont)).

**Equivalents** NAG [`g11aa`](#val-g11aa) ([`nag_contab_chi_sq`](#val-nag_contab_chi_sq)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g11aa.correct"></a>`correct` | `bool` |  |
| <a name="fld-g11aa.simulatepvalue"></a>`simulatePValue` | `bool` |  |
| <a name="fld-g11aa.nsim"></a>`nSim` | `int` |  |
| <a name="fld-g11aa.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-nag_contab_chi_sq"></a>`nag_contab_chi_sq`

```sml
val nag_contab_chi_sq : {correct : bool, simulatePValue : bool, nSim : int, seed : Word64.word} -> int vector vector -> HypothesisTest.test_result
```

`nag_contab_chi_sq opts table` performs a Pearson chi-square test ([`g11aa`](#val-g11aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_contab_chi_sq.correct"></a>`correct` | `bool` |  |
| <a name="fld-nag_contab_chi_sq.simulatepvalue"></a>`simulatePValue` | `bool` |  |
| <a name="fld-nag_contab_chi_sq.nsim"></a>`nSim` | `int` |  |
| <a name="fld-nag_contab_chi_sq.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-g11ab"></a>`g11ab`

```sml
val g11ab : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64, maxIter : int, tol : real} -> Contingency.probit_fit
```

`g11ab args` fits a binary latent-variable probit model ([`Contingency.fitProbit`](../../../stats/sig/CONTINGENCY.md#val-fitprobit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g11ab.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g11ab.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g11ab.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-g11ab.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g11ab.tol"></a>`tol` | `real` |  |

### <a name="val-nag_contab_probit"></a>`nag_contab_probit`

```sml
val nag_contab_probit : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64, maxIter : int, tol : real} -> Contingency.probit_fit
```

`nag_contab_probit args` fits a binary probit model ([`g11ab`](#val-g11ab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_contab_probit.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_contab_probit.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_contab_probit.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-nag_contab_probit.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_contab_probit.tol"></a>`tol` | `real` |  |

### <a name="val-g11ac"></a>`g11ac`

```sml
val g11ac : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64, maxIter : int, tol : real} -> Contingency.ordered_probit_fit
```

`g11ac args` fits a McKelvey-Zavoina ordered probit model ([`Contingency.fitOrderedProbit`](../../../stats/sig/CONTINGENCY.md#val-fitorderedprobit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g11ac.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g11ac.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g11ac.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-g11ac.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g11ac.tol"></a>`tol` | `real` |  |

### <a name="val-nag_contab_ordered_probit"></a>`nag_contab_ordered_probit`

```sml
val nag_contab_ordered_probit : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64, maxIter : int, tol : real} -> Contingency.ordered_probit_fit
```

`nag_contab_ordered_probit args` fits an ordered probit model ([`g11ac`](#val-g11ac)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_contab_ordered_probit.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_contab_ordered_probit.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_contab_ordered_probit.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-nag_contab_ordered_probit.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_contab_ordered_probit.tol"></a>`tol` | `real` |  |

### <a name="val-g11ba"></a>`g11ba`

```sml
val g11ba : {dims : int vector, observations : Tensor.i64} -> Contingency.table
```

`g11ba args` cross-tabulates integer observations into a multi-way table ([`Contingency.crosstab`](../../../stats/sig/CONTINGENCY.md#val-crosstab)).

**Equivalents** NAG [`g11ba`](#val-g11ba) ([`nag_contab_crosstab`](#val-nag_contab_crosstab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g11ba.dims"></a>`dims` | `int vector` |  |
| <a name="fld-g11ba.observations"></a>`observations` | `Tensor.i64` |  |

### <a name="val-nag_contab_crosstab"></a>`nag_contab_crosstab`

```sml
val nag_contab_crosstab : {dims : int vector, observations : Tensor.i64} -> Contingency.table
```

`nag_contab_crosstab args` constructs a multi-way cross-tabulation ([`g11ba`](#val-g11ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_contab_crosstab.dims"></a>`dims` | `int vector` |  |
| <a name="fld-nag_contab_crosstab.observations"></a>`observations` | `Tensor.i64` |  |

### <a name="val-g11bb"></a>`g11bb`

```sml
val g11bb : Contingency.table -> int list -> Contingency.table
```

`g11bb tbl axes` computes a marginal sub-table over `axes` ([`Contingency.marginal`](../../../stats/sig/CONTINGENCY.md#val-marginal)).

### <a name="val-nag_contab_marginal"></a>`nag_contab_marginal`

```sml
val nag_contab_marginal : Contingency.table -> int list -> Contingency.table
```

`nag_contab_marginal tbl axes` computes a marginal contingency table ([`g11bb`](#val-g11bb)).

### <a name="val-g11ca"></a>`g11ca`

```sml
val g11ca : {
  limits : StatsLimits.t, table : Contingency.table, margins : int list list, maxIter : int, tol : real
} -> Contingency.loglin_result
```

`g11ca args` fits a hierarchical log-linear model by Deming-Stephan IPF ([`Contingency.loglin`](../../../stats/sig/CONTINGENCY.md#val-loglin)).

**Equivalents** NAG [`g11ca`](#val-g11ca) ([`nag_contab_loglin_ipf`](#val-nag_contab_loglin_ipf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g11ca.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g11ca.table"></a>`table` | `Contingency.table` |  |
| <a name="fld-g11ca.margins"></a>`margins` | `int list list` |  |
| <a name="fld-g11ca.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g11ca.tol"></a>`tol` | `real` |  |

### <a name="val-nag_contab_loglin_ipf"></a>`nag_contab_loglin_ipf`

```sml
val nag_contab_loglin_ipf : {
  limits : StatsLimits.t, table : Contingency.table, margins : int list list, maxIter : int, tol : real
} -> Contingency.loglin_result
```

`nag_contab_loglin_ipf args` fits a log-linear model via IPF ([`g11ca`](#val-g11ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_contab_loglin_ipf.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_contab_loglin_ipf.table"></a>`table` | `Contingency.table` |  |
| <a name="fld-nag_contab_loglin_ipf.margins"></a>`margins` | `int list list` |  |
| <a name="fld-nag_contab_loglin_ipf.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_contab_loglin_ipf.tol"></a>`tol` | `real` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g11\_sig.sml; do not edit.</sub>
