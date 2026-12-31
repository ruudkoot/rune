# signature NAG_G04

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G04**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g04\_sig.sml](../../../../../lib/compat/nag/stats/nag_g04_sig.sml) |

## Synopsis

```sml
signature NAG_G04
structure NagG04 :> NAG_G04
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG04`](../str/NagG04.md) | NAG Mark 31.1 Chapter G04 compatibility facade. | [lib/compat/nag/stats/nag\_g04.sml](../../../../../lib/compat/nag/stats/nag_g04.sml) |

NAG Mark 31.1 Chapter `G04` compatibility facade: Latin squares, MOLS,
split-plot and BIBD ANOVA, fractional factorials, CCD/Box-Behnken, Fedorov
D-optimal designs, multiple comparisons, and linear contrasts.

**Equivalents** NAG Mark 31.1 `G04` ([`g04bb`](#val-g04bb), [`g04bc`](#val-g04bc), [`g04ca`](#val-g04ca), [`g04da`](#val-g04da),
[`g04db`](#val-g04db), [`g04ea`](#val-g04ea)); [`Doe`](../../../stats/str/Doe.md), [`HypothesisTest`](../../../stats/str/HypothesisTest.md).

## Interface

<pre>
signature NAG_G04 =
sig
  val <a href="#val-g04bb">g04bb</a> : {<a href="#fld-g04bb.y">y</a> : real vector, <a href="#fld-g04bb.row">row</a> : int vector, <a href="#fld-g04bb.col">col</a> : int vector, <a href="#fld-g04bb.treatment">treatment</a> : int vector} -&gt; Doe.latin_anova_result
  val <a href="#val-nag_anova_latin_square">nag_anova_latin_square</a> : {<a href="#fld-nag_anova_latin_square.y">y</a> : real vector, <a href="#fld-nag_anova_latin_square.row">row</a> : int vector, <a href="#fld-nag_anova_latin_square.col">col</a> : int vector, <a href="#fld-nag_anova_latin_square.treatment">treatment</a> : int vector} -&gt; Doe.latin_anova_result
  val <a href="#val-g04bc">g04bc</a> : {<a href="#fld-g04bc.y">y</a> : real vector, <a href="#fld-g04bc.block">block</a> : int vector, <a href="#fld-g04bc.wholeplot">wholePlot</a> : int vector, <a href="#fld-g04bc.subplot">subPlot</a> : int vector} -&gt; Doe.split_plot_result
  val <a href="#val-nag_anova_split_plot">nag_anova_split_plot</a> : {<a href="#fld-nag_anova_split_plot.y">y</a> : real vector, <a href="#fld-nag_anova_split_plot.block">block</a> : int vector, <a href="#fld-nag_anova_split_plot.wholeplot">wholePlot</a> : int vector, <a href="#fld-nag_anova_split_plot.subplot">subPlot</a> : int vector} -&gt; Doe.split_plot_result
  val <a href="#val-g04bd">g04bd</a> : {<a href="#fld-g04bd.y">y</a> : real vector, <a href="#fld-g04bd.treatment">treatment</a> : int vector, <a href="#fld-g04bd.block">block</a> : int vector} -&gt; Doe.bibd_anova_result
  val <a href="#val-nag_anova_bibd">nag_anova_bibd</a> : {<a href="#fld-nag_anova_bibd.y">y</a> : real vector, <a href="#fld-nag_anova_bibd.treatment">treatment</a> : int vector, <a href="#fld-nag_anova_bibd.block">block</a> : int vector} -&gt; Doe.bibd_anova_result
  val <a href="#val-g04ca">g04ca</a> : {<a href="#fld-g04ca.sstype">ssType</a> : HypothesisTest.anova_ss_type} -&gt; {y : real vector, factors : int vector vector} -&gt; HypothesisTest.factorial_anova_result
  val <a href="#val-nag_anova_factorial">nag_anova_factorial</a> : {<a href="#fld-nag_anova_factorial.sstype">ssType</a> : HypothesisTest.anova_ss_type} -&gt; {y : real vector, factors : int vector vector} -&gt; HypothesisTest.factorial_anova_result
  val <a href="#val-g04da">g04da</a> : {<a href="#fld-g04da.contrast">contrast</a> : real vector, <a href="#fld-g04da.conflevel">confLevel</a> : real} -&gt; real vector vector -&gt; {
    estimate : real, se : real, tStat : real, df : int, pValue : real,
    tCi : real * real, scheffeCi : real * real, scheffePValue : real
  }
  val <a href="#val-nag_anova_contrast">nag_anova_contrast</a> : {<a href="#fld-nag_anova_contrast.contrast">contrast</a> : real vector, <a href="#fld-nag_anova_contrast.conflevel">confLevel</a> : real} -&gt; real vector vector -&gt; {
    estimate : real, se : real, tStat : real, df : int, pValue : real,
    tCi : real * real, scheffeCi : real * real, scheffePValue : real
  }
  val <a href="#val-g04db">g04db</a> : {<a href="#fld-g04db.conflevel">confLevel</a> : real} -&gt; real vector vector -&gt; HypothesisTest.posthoc_pair vector
  val <a href="#val-nag_anova_confid_interval">nag_anova_confid_interval</a> : {<a href="#fld-nag_anova_confid_interval.conflevel">confLevel</a> : real} -&gt; real vector vector -&gt; HypothesisTest.posthoc_pair vector
  val <a href="#val-g04dc">g04dc</a> : {<a href="#fld-g04dc.alpha">alpha</a> : real} -&gt; real vector vector -&gt; Doe.range_pair vector
  val <a href="#val-nag_anova_newman_keuls">nag_anova_newman_keuls</a> : {<a href="#fld-nag_anova_newman_keuls.alpha">alpha</a> : real} -&gt; real vector vector -&gt; Doe.range_pair vector
  val <a href="#val-g04dd">g04dd</a> : {<a href="#fld-g04dd.alpha">alpha</a> : real} -&gt; real vector vector -&gt; Doe.range_pair vector
  val <a href="#val-nag_anova_duncan">nag_anova_duncan</a> : {<a href="#fld-nag_anova_duncan.alpha">alpha</a> : real} -&gt; real vector vector -&gt; Doe.range_pair vector
  val <a href="#val-g04de">g04de</a> : {<a href="#fld-g04de.conflevel">confLevel</a> : real} -&gt; real vector vector -&gt; Doe.range_pair vector
  val <a href="#val-nag_anova_scheffe">nag_anova_scheffe</a> : {<a href="#fld-nag_anova_scheffe.conflevel">confLevel</a> : real} -&gt; real vector vector -&gt; Doe.range_pair vector
  val <a href="#val-g04ea">g04ea</a> : {<a href="#fld-g04ea.n">n</a> : int, <a href="#fld-g04ea.seed">seed</a> : Word64.word} -&gt; Tensor.i64
  val <a href="#val-nag_doe_latin_square">nag_doe_latin_square</a> : {<a href="#fld-nag_doe_latin_square.n">n</a> : int, <a href="#fld-nag_doe_latin_square.seed">seed</a> : Word64.word} -&gt; Tensor.i64
  val <a href="#val-g04eb">g04eb</a> : {<a href="#fld-g04eb.n">n</a> : int} -&gt; Tensor.i64 vector
  val <a href="#val-nag_doe_mols">nag_doe_mols</a> : {<a href="#fld-nag_doe_mols.n">n</a> : int} -&gt; Tensor.i64 vector
  val <a href="#val-g04ec">g04ec</a> : {<a href="#fld-g04ec.v">v</a> : int, <a href="#fld-g04ec.k">k</a> : int, <a href="#fld-g04ec.r">r</a> : int} -&gt; Doe.bibd_design
  val <a href="#val-nag_doe_bibd">nag_doe_bibd</a> : {<a href="#fld-nag_doe_bibd.v">v</a> : int, <a href="#fld-nag_doe_bibd.k">k</a> : int, <a href="#fld-nag_doe_bibd.r">r</a> : int} -&gt; Doe.bibd_design
  val <a href="#val-g04ed">g04ed</a> : {<a href="#fld-g04ed.k">k</a> : int, <a href="#fld-g04ed.generators">generators</a> : (int * int list) list} -&gt; Doe.frac_factorial_result
  val <a href="#val-nag_doe_frac_factorial">nag_doe_frac_factorial</a> : {<a href="#fld-nag_doe_frac_factorial.k">k</a> : int, <a href="#fld-nag_doe_frac_factorial.generators">generators</a> : (int * int list) list} -&gt; Doe.frac_factorial_result
  val <a href="#val-g04ee">g04ee</a> : {<a href="#fld-g04ee.k">k</a> : int, <a href="#fld-g04ee.alpha">alpha</a> : real option, <a href="#fld-g04ee.centerpoints">centerPoints</a> : int} -&gt; Tensor.f64
  val <a href="#val-nag_doe_ccd">nag_doe_ccd</a> : {<a href="#fld-nag_doe_ccd.k">k</a> : int, <a href="#fld-nag_doe_ccd.alpha">alpha</a> : real option, <a href="#fld-nag_doe_ccd.centerpoints">centerPoints</a> : int} -&gt; Tensor.f64
  val <a href="#val-g04ef">g04ef</a> : {<a href="#fld-g04ef.k">k</a> : int, <a href="#fld-g04ef.centerpoints">centerPoints</a> : int} -&gt; Tensor.f64
  val <a href="#val-nag_doe_box_behnken">nag_doe_box_behnken</a> : {<a href="#fld-nag_doe_box_behnken.k">k</a> : int, <a href="#fld-nag_doe_box_behnken.centerpoints">centerPoints</a> : int} -&gt; Tensor.f64
  val <a href="#val-g04eg">g04eg</a> : {
    <a href="#fld-g04eg.limits">limits</a> : StatsLimits.t, <a href="#fld-g04eg.candidates">candidates</a> : Tensor.f64, <a href="#fld-g04eg.nruns">nRuns</a> : int,
    <a href="#fld-g04eg.maxiter">maxIter</a> : int, <a href="#fld-g04eg.nrestarts">nRestarts</a> : int, <a href="#fld-g04eg.rng">rng</a> : Random.gen
  } -&gt; Doe.d_optimal_result * Random.gen
  val <a href="#val-nag_doe_d_optimal">nag_doe_d_optimal</a> : {
    <a href="#fld-nag_doe_d_optimal.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_doe_d_optimal.candidates">candidates</a> : Tensor.f64, <a href="#fld-nag_doe_d_optimal.nruns">nRuns</a> : int,
    <a href="#fld-nag_doe_d_optimal.maxiter">maxIter</a> : int, <a href="#fld-nag_doe_d_optimal.nrestarts">nRestarts</a> : int, <a href="#fld-nag_doe_d_optimal.rng">rng</a> : Random.gen
  } -&gt; Doe.d_optimal_result * Random.gen
end
</pre>

### <a name="val-g04bb"></a>`g04bb`

```sml
val g04bb : {y : real vector, row : int vector, col : int vector, treatment : int vector} -> Doe.latin_anova_result
```

`g04bb args` performs Latin square ANOVA ([`Doe.anovaLatinSquare`](../../../stats/sig/DOE.md#val-anovalatinsquare)).

**Equivalents** NAG [`g04bb`](#val-g04bb) ([`nag_anova_latin_square`](#val-nag_anova_latin_square)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04bb.y"></a>`y` | `real vector` |  |
| <a name="fld-g04bb.row"></a>`row` | `int vector` |  |
| <a name="fld-g04bb.col"></a>`col` | `int vector` |  |
| <a name="fld-g04bb.treatment"></a>`treatment` | `int vector` |  |

### <a name="val-nag_anova_latin_square"></a>`nag_anova_latin_square`

```sml
val nag_anova_latin_square : {y : real vector, row : int vector, col : int vector, treatment : int vector} -> Doe.latin_anova_result
```

`nag_anova_latin_square args` performs Latin square ANOVA ([`g04bb`](#val-g04bb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_anova_latin_square.y"></a>`y` | `real vector` |  |
| <a name="fld-nag_anova_latin_square.row"></a>`row` | `int vector` |  |
| <a name="fld-nag_anova_latin_square.col"></a>`col` | `int vector` |  |
| <a name="fld-nag_anova_latin_square.treatment"></a>`treatment` | `int vector` |  |

### <a name="val-g04bc"></a>`g04bc`

```sml
val g04bc : {y : real vector, block : int vector, wholePlot : int vector, subPlot : int vector} -> Doe.split_plot_result
```

`g04bc args` performs two-stratum split-plot ANOVA ([`Doe.anovaSplitPlot`](../../../stats/sig/DOE.md#val-anovasplitplot)).

**Equivalents** NAG [`g04bc`](#val-g04bc) ([`nag_anova_split_plot`](#val-nag_anova_split_plot)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04bc.y"></a>`y` | `real vector` |  |
| <a name="fld-g04bc.block"></a>`block` | `int vector` |  |
| <a name="fld-g04bc.wholeplot"></a>`wholePlot` | `int vector` |  |
| <a name="fld-g04bc.subplot"></a>`subPlot` | `int vector` |  |

### <a name="val-nag_anova_split_plot"></a>`nag_anova_split_plot`

```sml
val nag_anova_split_plot : {y : real vector, block : int vector, wholePlot : int vector, subPlot : int vector} -> Doe.split_plot_result
```

`nag_anova_split_plot args` performs split-plot ANOVA ([`g04bc`](#val-g04bc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_anova_split_plot.y"></a>`y` | `real vector` |  |
| <a name="fld-nag_anova_split_plot.block"></a>`block` | `int vector` |  |
| <a name="fld-nag_anova_split_plot.wholeplot"></a>`wholePlot` | `int vector` |  |
| <a name="fld-nag_anova_split_plot.subplot"></a>`subPlot` | `int vector` |  |

### <a name="val-g04bd"></a>`g04bd`

```sml
val g04bd : {y : real vector, treatment : int vector, block : int vector} -> Doe.bibd_anova_result
```

`g04bd args` performs intra-block BIBD ANOVA ([`Doe.anovaBibd`](../../../stats/sig/DOE.md#val-anovabibd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04bd.y"></a>`y` | `real vector` |  |
| <a name="fld-g04bd.treatment"></a>`treatment` | `int vector` |  |
| <a name="fld-g04bd.block"></a>`block` | `int vector` |  |

### <a name="val-nag_anova_bibd"></a>`nag_anova_bibd`

```sml
val nag_anova_bibd : {y : real vector, treatment : int vector, block : int vector} -> Doe.bibd_anova_result
```

`nag_anova_bibd args` performs intra-block BIBD ANOVA ([`g04bd`](#val-g04bd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_anova_bibd.y"></a>`y` | `real vector` |  |
| <a name="fld-nag_anova_bibd.treatment"></a>`treatment` | `int vector` |  |
| <a name="fld-nag_anova_bibd.block"></a>`block` | `int vector` |  |

### <a name="val-g04ca"></a>`g04ca`

```sml
val g04ca : {ssType : HypothesisTest.anova_ss_type} -> {y : real vector, factors : int vector vector} -> HypothesisTest.factorial_anova_result
```

`g04ca opts data` performs factorial ANOVA ([`HypothesisTest.anovaFactorial`](../../../stats/sig/HYPOTHESIS_TEST.md#val-anovafactorial)).

**Equivalents** NAG [`g04ca`](#val-g04ca) ([`nag_anova_factorial`](#val-nag_anova_factorial)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04ca.sstype"></a>`ssType` | `HypothesisTest.anova_ss_type` |  |

### <a name="val-nag_anova_factorial"></a>`nag_anova_factorial`

```sml
val nag_anova_factorial : {ssType : HypothesisTest.anova_ss_type} -> {y : real vector, factors : int vector vector} -> HypothesisTest.factorial_anova_result
```

`nag_anova_factorial opts data` performs factorial ANOVA ([`g04ca`](#val-g04ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_anova_factorial.sstype"></a>`ssType` | `HypothesisTest.anova_ss_type` |  |

### <a name="val-g04da"></a>`g04da`

```sml
val g04da : {contrast : real vector, confLevel : real} -> real vector vector -> {
  estimate : real, se : real, tStat : real, df : int, pValue : real,
  tCi : real * real, scheffeCi : real * real, scheffePValue : real
}
```

`g04da opts groups` tests a linear contrast across groups ([`Doe.linearContrast`](../../../stats/sig/DOE.md#val-linearcontrast)).

**Equivalents** NAG [`g04da`](#val-g04da) ([`nag_anova_contrast`](#val-nag_anova_contrast)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04da.contrast"></a>`contrast` | `real vector` |  |
| <a name="fld-g04da.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-nag_anova_contrast"></a>`nag_anova_contrast`

```sml
val nag_anova_contrast : {contrast : real vector, confLevel : real} -> real vector vector -> {
  estimate : real, se : real, tStat : real, df : int, pValue : real,
  tCi : real * real, scheffeCi : real * real, scheffePValue : real
}
```

`nag_anova_contrast opts groups` tests a linear contrast ([`g04da`](#val-g04da)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_anova_contrast.contrast"></a>`contrast` | `real vector` |  |
| <a name="fld-nag_anova_contrast.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-g04db"></a>`g04db`

```sml
val g04db : {confLevel : real} -> real vector vector -> HypothesisTest.posthoc_pair vector
```

`g04db opts groups` computes Tukey-Kramer HSD simultaneous intervals ([`HypothesisTest.tukeyHsd`](../../../stats/sig/HYPOTHESIS_TEST.md#val-tukeyhsd)).

**Equivalents** NAG [`g04db`](#val-g04db) ([`nag_anova_confid_interval`](#val-nag_anova_confid_interval)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04db.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-nag_anova_confid_interval"></a>`nag_anova_confid_interval`

```sml
val nag_anova_confid_interval : {confLevel : real} -> real vector vector -> HypothesisTest.posthoc_pair vector
```

`nag_anova_confid_interval opts groups` computes Tukey-Kramer HSD intervals ([`g04db`](#val-g04db)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_anova_confid_interval.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-g04dc"></a>`g04dc`

```sml
val g04dc : {alpha : real} -> real vector vector -> Doe.range_pair vector
```

`g04dc opts groups` performs Student-Newman-Keuls comparisons ([`Doe.newmanKeuls`](../../../stats/sig/DOE.md#val-newmankeuls)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04dc.alpha"></a>`alpha` | `real` |  |

### <a name="val-nag_anova_newman_keuls"></a>`nag_anova_newman_keuls`

```sml
val nag_anova_newman_keuls : {alpha : real} -> real vector vector -> Doe.range_pair vector
```

`nag_anova_newman_keuls opts groups` performs Student-Newman-Keuls comparisons ([`g04dc`](#val-g04dc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_anova_newman_keuls.alpha"></a>`alpha` | `real` |  |

### <a name="val-g04dd"></a>`g04dd`

```sml
val g04dd : {alpha : real} -> real vector vector -> Doe.range_pair vector
```

`g04dd opts groups` performs Duncan's multiple-range test ([`Doe.duncanTest`](../../../stats/sig/DOE.md#val-duncantest)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04dd.alpha"></a>`alpha` | `real` |  |

### <a name="val-nag_anova_duncan"></a>`nag_anova_duncan`

```sml
val nag_anova_duncan : {alpha : real} -> real vector vector -> Doe.range_pair vector
```

`nag_anova_duncan opts groups` performs Duncan's multiple-range test ([`g04dd`](#val-g04dd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_anova_duncan.alpha"></a>`alpha` | `real` |  |

### <a name="val-g04de"></a>`g04de`

```sml
val g04de : {confLevel : real} -> real vector vector -> Doe.range_pair vector
```

`g04de opts groups` performs Scheffe's simultaneous all-pairs comparisons ([`Doe.scheffeTest`](../../../stats/sig/DOE.md#val-scheffetest)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04de.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-nag_anova_scheffe"></a>`nag_anova_scheffe`

```sml
val nag_anova_scheffe : {confLevel : real} -> real vector vector -> Doe.range_pair vector
```

`nag_anova_scheffe opts groups` performs Scheffe's all-pairs comparisons ([`g04de`](#val-g04de)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_anova_scheffe.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-g04ea"></a>`g04ea`

```sml
val g04ea : {n : int, seed : Word64.word} -> Tensor.i64
```

`g04ea args` generates a randomized Latin square ([`Doe.latinSquare`](../../../stats/sig/DOE.md#val-latinsquare)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04ea.n"></a>`n` | `int` |  |
| <a name="fld-g04ea.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-nag_doe_latin_square"></a>`nag_doe_latin_square`

```sml
val nag_doe_latin_square : {n : int, seed : Word64.word} -> Tensor.i64
```

`nag_doe_latin_square args` generates a randomized Latin square ([`g04ea`](#val-g04ea)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_doe_latin_square.n"></a>`n` | `int` |  |
| <a name="fld-nag_doe_latin_square.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-g04eb"></a>`g04eb`

```sml
val g04eb : {n : int} -> Tensor.i64 vector
```

`g04eb args` constructs mutually orthogonal Latin squares ([`Doe.mutuallyOrthogonalLatinSquares`](../../../stats/sig/DOE.md#val-mutuallyorthogonallatinsquares)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04eb.n"></a>`n` | `int` |  |

### <a name="val-nag_doe_mols"></a>`nag_doe_mols`

```sml
val nag_doe_mols : {n : int} -> Tensor.i64 vector
```

`nag_doe_mols args` constructs mutually orthogonal Latin squares ([`g04eb`](#val-g04eb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_doe_mols.n"></a>`n` | `int` |  |

### <a name="val-g04ec"></a>`g04ec`

```sml
val g04ec : {v : int, k : int, r : int} -> Doe.bibd_design
```

`g04ec args` constructs a Balanced Incomplete Block Design ([`Doe.bibdDesign`](../../../stats/sig/DOE.md#val-bibddesign)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04ec.v"></a>`v` | `int` |  |
| <a name="fld-g04ec.k"></a>`k` | `int` |  |
| <a name="fld-g04ec.r"></a>`r` | `int` |  |

### <a name="val-nag_doe_bibd"></a>`nag_doe_bibd`

```sml
val nag_doe_bibd : {v : int, k : int, r : int} -> Doe.bibd_design
```

`nag_doe_bibd args` constructs a Balanced Incomplete Block Design ([`g04ec`](#val-g04ec)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_doe_bibd.v"></a>`v` | `int` |  |
| <a name="fld-nag_doe_bibd.k"></a>`k` | `int` |  |
| <a name="fld-nag_doe_bibd.r"></a>`r` | `int` |  |

### <a name="val-g04ed"></a>`g04ed`

```sml
val g04ed : {k : int, generators : (int * int list) list} -> Doe.frac_factorial_result
```

`g04ed args` constructs a `2^(k-p)` fractional factorial design ([`Doe.fractionalFactorial`](../../../stats/sig/DOE.md#val-fractionalfactorial)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04ed.k"></a>`k` | `int` |  |
| <a name="fld-g04ed.generators"></a>`generators` | `(int * int list) list` |  |

### <a name="val-nag_doe_frac_factorial"></a>`nag_doe_frac_factorial`

```sml
val nag_doe_frac_factorial : {k : int, generators : (int * int list) list} -> Doe.frac_factorial_result
```

`nag_doe_frac_factorial args` constructs a fractional factorial design ([`g04ed`](#val-g04ed)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_doe_frac_factorial.k"></a>`k` | `int` |  |
| <a name="fld-nag_doe_frac_factorial.generators"></a>`generators` | `(int * int list) list` |  |

### <a name="val-g04ee"></a>`g04ee`

```sml
val g04ee : {k : int, alpha : real option, centerPoints : int} -> Tensor.f64
```

`g04ee args` constructs a Central Composite Design ([`Doe.centralComposite`](../../../stats/sig/DOE.md#val-centralcomposite)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04ee.k"></a>`k` | `int` |  |
| <a name="fld-g04ee.alpha"></a>`alpha` | `real option` |  |
| <a name="fld-g04ee.centerpoints"></a>`centerPoints` | `int` |  |

### <a name="val-nag_doe_ccd"></a>`nag_doe_ccd`

```sml
val nag_doe_ccd : {k : int, alpha : real option, centerPoints : int} -> Tensor.f64
```

`nag_doe_ccd args` constructs a Central Composite Design ([`g04ee`](#val-g04ee)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_doe_ccd.k"></a>`k` | `int` |  |
| <a name="fld-nag_doe_ccd.alpha"></a>`alpha` | `real option` |  |
| <a name="fld-nag_doe_ccd.centerpoints"></a>`centerPoints` | `int` |  |

### <a name="val-g04ef"></a>`g04ef`

```sml
val g04ef : {k : int, centerPoints : int} -> Tensor.f64
```

`g04ef args` constructs a Box-Behnken response-surface design ([`Doe.boxBehnken`](../../../stats/sig/DOE.md#val-boxbehnken)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04ef.k"></a>`k` | `int` |  |
| <a name="fld-g04ef.centerpoints"></a>`centerPoints` | `int` |  |

### <a name="val-nag_doe_box_behnken"></a>`nag_doe_box_behnken`

```sml
val nag_doe_box_behnken : {k : int, centerPoints : int} -> Tensor.f64
```

`nag_doe_box_behnken args` constructs a Box-Behnken design ([`g04ef`](#val-g04ef)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_doe_box_behnken.k"></a>`k` | `int` |  |
| <a name="fld-nag_doe_box_behnken.centerpoints"></a>`centerPoints` | `int` |  |

### <a name="val-g04eg"></a>`g04eg`

```sml
val g04eg : {
  limits : StatsLimits.t, candidates : Tensor.f64, nRuns : int,
  maxIter : int, nRestarts : int, rng : Random.gen
} -> Doe.d_optimal_result * Random.gen
```

`g04eg args` computes a Fedorov D-optimal experimental design ([`Doe.dOptimalDesign`](../../../stats/sig/DOE.md#val-doptimaldesign)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g04eg.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g04eg.candidates"></a>`candidates` | `Tensor.f64` |  |
| <a name="fld-g04eg.nruns"></a>`nRuns` | `int` |  |
| <a name="fld-g04eg.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g04eg.nrestarts"></a>`nRestarts` | `int` |  |
| <a name="fld-g04eg.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-nag_doe_d_optimal"></a>`nag_doe_d_optimal`

```sml
val nag_doe_d_optimal : {
  limits : StatsLimits.t, candidates : Tensor.f64, nRuns : int,
  maxIter : int, nRestarts : int, rng : Random.gen
} -> Doe.d_optimal_result * Random.gen
```

`nag_doe_d_optimal args` computes a Fedorov D-optimal design ([`g04eg`](#val-g04eg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_doe_d_optimal.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_doe_d_optimal.candidates"></a>`candidates` | `Tensor.f64` |  |
| <a name="fld-nag_doe_d_optimal.nruns"></a>`nRuns` | `int` |  |
| <a name="fld-nag_doe_d_optimal.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_doe_d_optimal.nrestarts"></a>`nRestarts` | `int` |  |
| <a name="fld-nag_doe_d_optimal.rng"></a>`rng` | `Random.gen` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g04\_sig.sml; do not edit.</sub>
