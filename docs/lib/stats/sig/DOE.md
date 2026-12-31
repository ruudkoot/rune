# signature DOE

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **DOE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/stats/doe\_sig.sml](../../../../lib/stats/doe_sig.sml) |

## Synopsis

```sml
signature DOE
structure Doe :> DOE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Doe`](../str/Doe.md) | Design of Experiments (`DoE`, `G04`): orthogonal Latin squares, split-plot strata ANOVA, BIBD, `2^(k-p)` fractional factorials, CCD/Box-Behnken, Fedorov D-optimal design, and Newman-Keuls/Duncan/Scheffe/contrast inference (docs/plans/math/nag/stats-g.md, P8.M3). | [lib/stats/doe.sml](../../../../lib/stats/doe.sml) |

Design of Experiments (`DoE`): orthogonal Latin squares, split-plot strata
ANOVA, Balanced Incomplete Block Designs (BIBD), `2^(k-p)` fractional
factorials with defining relations and aliasing, Central Composite and
Box-Behnken response-surface designs, Fedorov D-optimal designs, and
Newman-Keuls, Duncan, Scheffe, and linear contrast comparisons (`G04`).

**Equivalents** NAG Mark 31.1 `G04` (`g04bb`, `g04bc`, `g04ca`, `g04da`,
`g04db`, `g04ea`); R `stats::aov`, `agricolae`, `AlgDesign`, `FrF2`, `rsm`.

## Contents

[Latin Squares, Split-Plot &amp; BIBD (\`G04BB\`, \`G04BC\`)](#latin-squares-split-plot--bibd-g04bb-g04bc) &middot;
[Fractional Factorials, Response Surface &amp; D-Optimal Designs](#fractional-factorials-response-surface--d-optimal-designs) &middot;
[Multiple Comparisons &amp; Linear Contrasts (\`G04DB\`)](#multiple-comparisons--linear-contrasts-g04db)

## Interface

<pre>
signature DOE =
sig
  type <a href="#type-anova_row">anova_row</a> = {
    <a href="#fld-anova_row.source">source</a> : string,
    <a href="#fld-anova_row.df">df</a> : int,
    <a href="#fld-anova_row.sumsq">sumSq</a> : real,
    <a href="#fld-anova_row.meansq">meanSq</a> : real,
    <a href="#fld-anova_row.fstat">fStat</a> : real option,
    <a href="#fld-anova_row.pvalue">pValue</a> : real option
  }
  type <a href="#type-latin_anova_result">latin_anova_result</a> = {
    <a href="#fld-latin_anova_result.rows">rows</a> : anova_row vector,
    <a href="#fld-latin_anova_result.treatmentmeans">treatmentMeans</a> : RealVector.vector,
    <a href="#fld-latin_anova_result.grandmean">grandMean</a> : real,
    <a href="#fld-latin_anova_result.residualms">residualMs</a> : real,
    <a href="#fld-latin_anova_result.residualdf">residualDf</a> : int
  }
  type <a href="#type-split_plot_result">split_plot_result</a> = {
    <a href="#fld-split_plot_result.wholeplotstratum">wholePlotStratum</a> : anova_row vector,
    <a href="#fld-split_plot_result.subplotstratum">subPlotStratum</a> : anova_row vector,
    <a href="#fld-split_plot_result.wholeploterrorms">wholePlotErrorMs</a> : real,
    <a href="#fld-split_plot_result.wholeploterrordf">wholePlotErrorDf</a> : int,
    <a href="#fld-split_plot_result.subploterrorms">subPlotErrorMs</a> : real,
    <a href="#fld-split_plot_result.subploterrordf">subPlotErrorDf</a> : int
  }
  type <a href="#type-bibd_design">bibd_design</a> = {
    <a href="#fld-bibd_design.v">v</a> : int,
    <a href="#fld-bibd_design.b">b</a> : int,
    <a href="#fld-bibd_design.r">r</a> : int,
    <a href="#fld-bibd_design.k">k</a> : int,
    <a href="#fld-bibd_design.lambda">lambda</a> : int,
    <a href="#fld-bibd_design.efficiency">efficiency</a> : real,
    <a href="#fld-bibd_design.blocks">blocks</a> : int vector vector,
    <a href="#fld-bibd_design.incidence">incidence</a> : Tensor.i64
  }
  type <a href="#type-bibd_anova_result">bibd_anova_result</a> = {
    <a href="#fld-bibd_anova_result.rows">rows</a> : anova_row vector,
    <a href="#fld-bibd_anova_result.adjustedmeans">adjustedMeans</a> : RealVector.vector,
    <a href="#fld-bibd_anova_result.efficiency">efficiency</a> : real,
    <a href="#fld-bibd_anova_result.residualms">residualMs</a> : real,
    <a href="#fld-bibd_anova_result.residualdf">residualDf</a> : int
  }
  type <a href="#type-frac_factorial_result">frac_factorial_result</a> = {
    <a href="#fld-frac_factorial_result.design">design</a> : Tensor.f64,
    <a href="#fld-frac_factorial_result.k">k</a> : int,
    <a href="#fld-frac_factorial_result.p">p</a> : int,
    <a href="#fld-frac_factorial_result.nruns">nRuns</a> : int,
    <a href="#fld-frac_factorial_result.resolution">resolution</a> : int,
    <a href="#fld-frac_factorial_result.definingrelation">definingRelation</a> : string vector,
    <a href="#fld-frac_factorial_result.aliases">aliases</a> : (string * string list) vector
  }
  type <a href="#type-d_optimal_result">d_optimal_result</a> = {
    <a href="#fld-d_optimal_result.selectedindices">selectedIndices</a> : int vector,
    <a href="#fld-d_optimal_result.design">design</a> : Tensor.f64,
    <a href="#fld-d_optimal_result.logdet">logDet</a> : real,
    <a href="#fld-d_optimal_result.defficiency">dEfficiency</a> : real,
    <a href="#fld-d_optimal_result.iterations">iterations</a> : int
  }
  type <a href="#type-range_pair">range_pair</a> = {
    <a href="#fld-range_pair.group1">group1</a> : int,
    <a href="#fld-range_pair.group2">group2</a> : int,
    <a href="#fld-range_pair.diff">diff</a> : real,
    <a href="#fld-range_pair.se">se</a> : real,
    <a href="#fld-range_pair.statistic">statistic</a> : real,
    <a href="#fld-range_pair.criticalvalue">criticalValue</a> : real,
    <a href="#fld-range_pair.pvalue">pValue</a> : real option,
    <a href="#fld-range_pair.ci">ci</a> : (real * real) option,
    <a href="#fld-range_pair.significant">significant</a> : bool
  }
  val <a href="#val-latinsquare">latinSquare</a> : {<a href="#fld-latinsquare.n">n</a> : int, <a href="#fld-latinsquare.seed">seed</a> : Word64.word} -&gt; Tensor.i64
  val <a href="#val-mutuallyorthogonallatinsquares">mutuallyOrthogonalLatinSquares</a> : {<a href="#fld-mutuallyorthogonallatinsquares.n">n</a> : int} -&gt; Tensor.i64 vector
  val <a href="#val-anovalatinsquare">anovaLatinSquare</a> : {
    <a href="#fld-anovalatinsquare.y">y</a> : real vector,
    <a href="#fld-anovalatinsquare.row">row</a> : int vector,
    <a href="#fld-anovalatinsquare.col">col</a> : int vector,
    <a href="#fld-anovalatinsquare.treatment">treatment</a> : int vector
  } -&gt; latin_anova_result
  val <a href="#val-anovasplitplot">anovaSplitPlot</a> : {
    <a href="#fld-anovasplitplot.y">y</a> : real vector,
    <a href="#fld-anovasplitplot.block">block</a> : int vector,
    <a href="#fld-anovasplitplot.wholeplot">wholePlot</a> : int vector,
    <a href="#fld-anovasplitplot.subplot">subPlot</a> : int vector
  } -&gt; split_plot_result
  val <a href="#val-bibddesign">bibdDesign</a> : {<a href="#fld-bibddesign.v">v</a> : int, <a href="#fld-bibddesign.k">k</a> : int, <a href="#fld-bibddesign.r">r</a> : int} -&gt; bibd_design
  val <a href="#val-anovabibd">anovaBibd</a> : {
    <a href="#fld-anovabibd.y">y</a> : real vector,
    <a href="#fld-anovabibd.treatment">treatment</a> : int vector,
    <a href="#fld-anovabibd.block">block</a> : int vector
  } -&gt; bibd_anova_result
  val <a href="#val-fractionalfactorial">fractionalFactorial</a> : {
    <a href="#fld-fractionalfactorial.k">k</a> : int,
    <a href="#fld-fractionalfactorial.generators">generators</a> : (int * int list) list
  } -&gt; frac_factorial_result
  val <a href="#val-centralcomposite">centralComposite</a> : {
    <a href="#fld-centralcomposite.k">k</a> : int,
    <a href="#fld-centralcomposite.alpha">alpha</a> : real option,
    <a href="#fld-centralcomposite.centerpoints">centerPoints</a> : int
  } -&gt; Tensor.f64
  val <a href="#val-boxbehnken">boxBehnken</a> : {<a href="#fld-boxbehnken.k">k</a> : int, <a href="#fld-boxbehnken.centerpoints">centerPoints</a> : int} -&gt; Tensor.f64
  val <a href="#val-doptimaldesign">dOptimalDesign</a> : {
    <a href="#fld-doptimaldesign.limits">limits</a> : StatsLimits.t,
    <a href="#fld-doptimaldesign.candidates">candidates</a> : Tensor.f64,
    <a href="#fld-doptimaldesign.nruns">nRuns</a> : int,
    <a href="#fld-doptimaldesign.maxiter">maxIter</a> : int,
    <a href="#fld-doptimaldesign.nrestarts">nRestarts</a> : int,
    <a href="#fld-doptimaldesign.rng">rng</a> : Random.gen
  } -&gt; d_optimal_result * Random.gen
  val <a href="#val-newmankeuls">newmanKeuls</a> : {<a href="#fld-newmankeuls.alpha">alpha</a> : real} -&gt; real vector vector -&gt; range_pair vector
  val <a href="#val-duncantest">duncanTest</a> : {<a href="#fld-duncantest.alpha">alpha</a> : real} -&gt; real vector vector -&gt; range_pair vector
  val <a href="#val-scheffetest">scheffeTest</a> : {<a href="#fld-scheffetest.conflevel">confLevel</a> : real} -&gt; real vector vector -&gt; range_pair vector
  val <a href="#val-linearcontrast">linearContrast</a> : {<a href="#fld-linearcontrast.contrast">contrast</a> : real vector, <a href="#fld-linearcontrast.conflevel">confLevel</a> : real} -&gt; real vector vector -&gt; {
    estimate : real,
    se : real,
    tStat : real,
    df : int,
    pValue : real,
    tCi : real * real,
    scheffeCi : real * real,
    scheffePValue : real
  }
end
</pre>

### <a name="type-anova_row"></a>`anova_row`

```sml
type anova_row = {
  source : string,
  df : int,
  sumSq : real,
  meanSq : real,
  fStat : real option,
  pValue : real option
}
```

Single ANOVA stratum or factor source row.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-anova_row.source"></a>`source` | `string` |  |
| <a name="fld-anova_row.df"></a>`df` | `int` |  |
| <a name="fld-anova_row.sumsq"></a>`sumSq` | `real` |  |
| <a name="fld-anova_row.meansq"></a>`meanSq` | `real` |  |
| <a name="fld-anova_row.fstat"></a>`fStat` | `real option` |  |
| <a name="fld-anova_row.pvalue"></a>`pValue` | `real option` |  |

### <a name="type-latin_anova_result"></a>`latin_anova_result`

```sml
type latin_anova_result = {
  rows : anova_row vector,
  treatmentMeans : RealVector.vector,
  grandMean : real,
  residualMs : real,
  residualDf : int
}
```

Latin square ANOVA table (`row`, `col`, `treatment`, `residual`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-latin_anova_result.rows"></a>`rows` | `anova_row vector` |  |
| <a name="fld-latin_anova_result.treatmentmeans"></a>`treatmentMeans` | `RealVector.vector` |  |
| <a name="fld-latin_anova_result.grandmean"></a>`grandMean` | `real` |  |
| <a name="fld-latin_anova_result.residualms"></a>`residualMs` | `real` |  |
| <a name="fld-latin_anova_result.residualdf"></a>`residualDf` | `int` |  |

### <a name="type-split_plot_result"></a>`split_plot_result`

```sml
type split_plot_result = {
  wholePlotStratum : anova_row vector,
  subPlotStratum : anova_row vector,
  wholePlotErrorMs : real,
  wholePlotErrorDf : int,
  subPlotErrorMs : real,
  subPlotErrorDf : int
}
```

Two-stratum split-plot ANOVA table (`wholePlot` and `subPlot` strata).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-split_plot_result.wholeplotstratum"></a>`wholePlotStratum` | `anova_row vector` |  |
| <a name="fld-split_plot_result.subplotstratum"></a>`subPlotStratum` | `anova_row vector` |  |
| <a name="fld-split_plot_result.wholeploterrorms"></a>`wholePlotErrorMs` | `real` |  |
| <a name="fld-split_plot_result.wholeploterrordf"></a>`wholePlotErrorDf` | `int` |  |
| <a name="fld-split_plot_result.subploterrorms"></a>`subPlotErrorMs` | `real` |  |
| <a name="fld-split_plot_result.subploterrordf"></a>`subPlotErrorDf` | `int` |  |

### <a name="type-bibd_design"></a>`bibd_design`

```sml
type bibd_design = {
  v : int,
  b : int,
  r : int,
  k : int,
  lambda : int,
  efficiency : real,
  blocks : int vector vector,
  incidence : Tensor.i64
}
```

Constructed Balanced Incomplete Block Design `(v, b, r, k, lambda)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bibd_design.v"></a>`v` | `int` |  |
| <a name="fld-bibd_design.b"></a>`b` | `int` |  |
| <a name="fld-bibd_design.r"></a>`r` | `int` |  |
| <a name="fld-bibd_design.k"></a>`k` | `int` |  |
| <a name="fld-bibd_design.lambda"></a>`lambda` | `int` |  |
| <a name="fld-bibd_design.efficiency"></a>`efficiency` | `real` |  |
| <a name="fld-bibd_design.blocks"></a>`blocks` | `int vector vector` |  |
| <a name="fld-bibd_design.incidence"></a>`incidence` | `Tensor.i64` |  |

### <a name="type-bibd_anova_result"></a>`bibd_anova_result`

```sml
type bibd_anova_result = {
  rows : anova_row vector,
  adjustedMeans : RealVector.vector,
  efficiency : real,
  residualMs : real,
  residualDf : int
}
```

Intra-block BIBD ANOVA result with adjusted treatment effects and efficiency factor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bibd_anova_result.rows"></a>`rows` | `anova_row vector` |  |
| <a name="fld-bibd_anova_result.adjustedmeans"></a>`adjustedMeans` | `RealVector.vector` |  |
| <a name="fld-bibd_anova_result.efficiency"></a>`efficiency` | `real` |  |
| <a name="fld-bibd_anova_result.residualms"></a>`residualMs` | `real` |  |
| <a name="fld-bibd_anova_result.residualdf"></a>`residualDf` | `int` |  |

### <a name="type-frac_factorial_result"></a>`frac_factorial_result`

```sml
type frac_factorial_result = {
  design : Tensor.f64,
  k : int,
  p : int,
  nRuns : int,
  resolution : int,
  definingRelation : string vector,
  aliases : (string * string list) vector
}
```

`2^(k-p)` fractional factorial design with defining relation, resolution, and alias chains.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frac_factorial_result.design"></a>`design` | `Tensor.f64` |  |
| <a name="fld-frac_factorial_result.k"></a>`k` | `int` |  |
| <a name="fld-frac_factorial_result.p"></a>`p` | `int` |  |
| <a name="fld-frac_factorial_result.nruns"></a>`nRuns` | `int` |  |
| <a name="fld-frac_factorial_result.resolution"></a>`resolution` | `int` |  |
| <a name="fld-frac_factorial_result.definingrelation"></a>`definingRelation` | `string vector` |  |
| <a name="fld-frac_factorial_result.aliases"></a>`aliases` | `(string * string list) vector` |  |

### <a name="type-d_optimal_result"></a>`d_optimal_result`

```sml
type d_optimal_result = {
  selectedIndices : int vector,
  design : Tensor.f64,
  logDet : real,
  dEfficiency : real,
  iterations : int
}
```

Fedorov coordinate-exchange D-optimal experimental design result.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d_optimal_result.selectedindices"></a>`selectedIndices` | `int vector` |  |
| <a name="fld-d_optimal_result.design"></a>`design` | `Tensor.f64` |  |
| <a name="fld-d_optimal_result.logdet"></a>`logDet` | `real` |  |
| <a name="fld-d_optimal_result.defficiency"></a>`dEfficiency` | `real` |  |
| <a name="fld-d_optimal_result.iterations"></a>`iterations` | `int` |  |

### <a name="type-range_pair"></a>`range_pair`

```sml
type range_pair = {
  group1 : int,
  group2 : int,
  diff : real,
  se : real,
  statistic : real,
  criticalValue : real,
  pValue : real option,
  ci : (real * real) option,
  significant : bool
}
```

Pairwise multiple-comparison entry for Newman-Keuls, Duncan, or Scheffe tests.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-range_pair.group1"></a>`group1` | `int` |  |
| <a name="fld-range_pair.group2"></a>`group2` | `int` |  |
| <a name="fld-range_pair.diff"></a>`diff` | `real` |  |
| <a name="fld-range_pair.se"></a>`se` | `real` |  |
| <a name="fld-range_pair.statistic"></a>`statistic` | `real` |  |
| <a name="fld-range_pair.criticalvalue"></a>`criticalValue` | `real` |  |
| <a name="fld-range_pair.pvalue"></a>`pValue` | `real option` |  |
| <a name="fld-range_pair.ci"></a>`ci` | `(real * real) option` |  |
| <a name="fld-range_pair.significant"></a>`significant` | `bool` |  |

## Latin Squares, Split-Plot &amp; BIBD (\`G04BB\`, \`G04BC\`)

### <a name="val-latinsquare"></a>`latinSquare`

```sml
val latinSquare : {n : int, seed : Word64.word} -> Tensor.i64
```

`latinSquare {n, seed}` generates a randomized `n x n` Latin square with entries in `0..n-1`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n < 1` or `n > 256`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-latinsquare.n"></a>`n` | `int` |  |
| <a name="fld-latinsquare.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-mutuallyorthogonallatinsquares"></a>`mutuallyOrthogonalLatinSquares`

```sml
val mutuallyOrthogonalLatinSquares : {n : int} -> Tensor.i64 vector
```

`mutuallyOrthogonalLatinSquares {n}` constructs `n - 1` mutually orthogonal Latin squares for prime or supported prime-power order `n`.

Supports all primes `n >= 3` and prime powers `4, 8, 9, 16, 25, 27`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n` is `< 3`, unsupported, or `n = 6` (Euler's impossible order).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mutuallyorthogonallatinsquares.n"></a>`n` | `int` |  |

### <a name="val-anovalatinsquare"></a>`anovaLatinSquare`

```sml
val anovaLatinSquare : {
  y : real vector,
  row : int vector,
  col : int vector,
  treatment : int vector
} -> latin_anova_result
```

`anovaLatinSquare spec` computes the complete Latin square ANOVA table for `row`, `col`, and `treatment`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-Latin design, insufficient df (`n < 3`), or non-finite responses.

**Equivalents** NAG `g04bb`; R `aov(y ~ row + col + trt)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-anovalatinsquare.y"></a>`y` | `real vector` |  |
| <a name="fld-anovalatinsquare.row"></a>`row` | `int vector` |  |
| <a name="fld-anovalatinsquare.col"></a>`col` | `int vector` |  |
| <a name="fld-anovalatinsquare.treatment"></a>`treatment` | `int vector` |  |

### <a name="val-anovasplitplot"></a>`anovaSplitPlot`

```sml
val anovaSplitPlot : {
  y : real vector,
  block : int vector,
  wholePlot : int vector,
  subPlot : int vector
} -> split_plot_result
```

`anovaSplitPlot spec` computes exact multi-stratum split-plot ANOVA with whole-plot (`block:wholePlot`) and subplot error terms.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on length mismatch, unbalanced/insufficient cells, zero error df, or non-finite values.

**Equivalents** NAG `g04bc`; R `aov(y ~ block + A * B + Error(block / A))`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-anovasplitplot.y"></a>`y` | `real vector` |  |
| <a name="fld-anovasplitplot.block"></a>`block` | `int vector` |  |
| <a name="fld-anovasplitplot.wholeplot"></a>`wholePlot` | `int vector` |  |
| <a name="fld-anovasplitplot.subplot"></a>`subPlot` | `int vector` |  |

### <a name="val-bibddesign"></a>`bibdDesign`

```sml
val bibdDesign : {v : int, k : int, r : int} -> bibd_design
```

`bibdDesign {v, k, r}` constructs a Balanced Incomplete Block Design with `v` treatments, block size `k`, and replication `r`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if parameters fail necessary divisibility conditions or no construction is available.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bibddesign.v"></a>`v` | `int` |  |
| <a name="fld-bibddesign.k"></a>`k` | `int` |  |
| <a name="fld-bibddesign.r"></a>`r` | `int` |  |

### <a name="val-anovabibd"></a>`anovaBibd`

```sml
val anovaBibd : {
  y : real vector,
  treatment : int vector,
  block : int vector
} -> bibd_anova_result
```

`anovaBibd spec` computes intra-block BIBD ANOVA with adjusted treatment sums of squares and adjusted means.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, insufficient treatments/blocks, disconnected design, or non-finite values.

**Equivalents** NAG `g04bb`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-anovabibd.y"></a>`y` | `real vector` |  |
| <a name="fld-anovabibd.treatment"></a>`treatment` | `int vector` |  |
| <a name="fld-anovabibd.block"></a>`block` | `int vector` |  |

## Fractional Factorials, Response Surface &amp; D-Optimal Designs

### <a name="val-fractionalfactorial"></a>`fractionalFactorial`

```sml
val fractionalFactorial : {
  k : int,
  generators : (int * int list) list
} -> frac_factorial_result
```

`fractionalFactorial {k, generators}` constructs a `2^(k-p)` fractional factorial design, defining relation, resolution, and alias table.

Each entry `(col, baseCols)` in `generators` sets factor `col` equal to the product of factors in `baseCols`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `k`, duplicate/cyclic generators, or run count exceeding limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fractionalfactorial.k"></a>`k` | `int` |  |
| <a name="fld-fractionalfactorial.generators"></a>`generators` | `(int * int list) list` |  |

### <a name="val-centralcomposite"></a>`centralComposite`

```sml
val centralComposite : {
  k : int,
  alpha : real option,
  centerPoints : int
} -> Tensor.f64
```

`centralComposite {k, alpha, centerPoints}` constructs a `k`\-factor Central Composite Design (`2^k` factorial + `2k` axial + center runs).

When `alpha = NONE`, uses the rotatable axial distance `2^(k / 4)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `k < 2`, `k > 10`, invalid `alpha <= 0`, or negative `centerPoints`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-centralcomposite.k"></a>`k` | `int` |  |
| <a name="fld-centralcomposite.alpha"></a>`alpha` | `real option` |  |
| <a name="fld-centralcomposite.centerpoints"></a>`centerPoints` | `int` |  |

### <a name="val-boxbehnken"></a>`boxBehnken`

```sml
val boxBehnken : {k : int, centerPoints : int} -> Tensor.f64
```

`boxBehnken {k, centerPoints}` constructs a `k`\-factor 3-level Box-Behnken response-surface design (`k >= 3`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `k < 3`, `k > 12`, or negative `centerPoints`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boxbehnken.k"></a>`k` | `int` |  |
| <a name="fld-boxbehnken.centerpoints"></a>`centerPoints` | `int` |  |

### <a name="val-doptimaldesign"></a>`dOptimalDesign`

```sml
val dOptimalDesign : {
  limits : StatsLimits.t,
  candidates : Tensor.f64,
  nRuns : int,
  maxIter : int,
  nRestarts : int,
  rng : Random.gen
} -> d_optimal_result * Random.gen
```

`dOptimalDesign spec` selects `nRuns` rows from `[N, p]` candidate model matrix `candidates` maximizing `log det(X^T X)` via Fedorov exchange.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on rank-deficient candidate set, `nRuns < p`, `nRuns > N`, or limit violation.

**Equivalents** Fedorov (1972); R `AlgDesign::optFederov`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-doptimaldesign.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-doptimaldesign.candidates"></a>`candidates` | `Tensor.f64` |  |
| <a name="fld-doptimaldesign.nruns"></a>`nRuns` | `int` |  |
| <a name="fld-doptimaldesign.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-doptimaldesign.nrestarts"></a>`nRestarts` | `int` |  |
| <a name="fld-doptimaldesign.rng"></a>`rng` | `Random.gen` |  |

## Multiple Comparisons &amp; Linear Contrasts (\`G04DB\`)

### <a name="val-newmankeuls"></a>`newmanKeuls`

```sml
val newmanKeuls : {alpha : real} -> real vector vector -> range_pair vector
```

`newmanKeuls {alpha} groups` performs the Student-Newman-Keuls step-down multiple-range test across group samples.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, MSE is zero, `alpha` is outside `(0, 1)`, or inputs are non-finite.

**Equivalents** NAG `g04db` (`nag_anova_confid_interval`); Student-Newman-Keuls.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newmankeuls.alpha"></a>`alpha` | `real` |  |

### <a name="val-duncantest"></a>`duncanTest`

```sml
val duncanTest : {alpha : real} -> real vector vector -> range_pair vector
```

`duncanTest {alpha} groups` performs Duncan's multiple-range test with adaptive protection levels `1 - (1 - alpha)^(r - 1)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, MSE is zero, `alpha` is outside `(0, 1)`, or inputs are non-finite.

**Equivalents** NAG `g04db`; Duncan (1955).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-duncantest.alpha"></a>`alpha` | `real` |  |

### <a name="val-scheffetest"></a>`scheffeTest`

```sml
val scheffeTest : {confLevel : real} -> real vector vector -> range_pair vector
```

`scheffeTest {confLevel} groups` performs Scheffe's simultaneous all-pairs comparison with exact F-based p-values and CIs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, MSE is zero, `confLevel` is outside `(0, 1)`, or inputs are non-finite.

**Equivalents** NAG `g04db`; Scheffe (1953).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scheffetest.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-linearcontrast"></a>`linearContrast`

```sml
val linearContrast : {contrast : real vector, confLevel : real} -> real vector vector -> {
  estimate : real,
  se : real,
  tStat : real,
  df : int,
  pValue : real,
  tCi : real * real,
  scheffeCi : real * real,
  scheffePValue : real
}
```

`linearContrast {contrast, confLevel} groups` tests linear contrast `sum c_i * mu_i = 0` returning t-test, t CI, and Scheffe simultaneous CI.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on length mismatch, all-zero contrast, zero MSE, invalid `confLevel`, or non-finite inputs.

**Equivalents** NAG `g04da`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linearcontrast.contrast"></a>`contrast` | `real vector` |  |
| <a name="fld-linearcontrast.conflevel"></a>`confLevel` | `real` |  |

---

<sub>Generated by runedoc from lib/stats/doe\_sig.sml; do not edit.</sub>
