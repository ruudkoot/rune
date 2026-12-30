# signature NAG_G07

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G07**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g07\_sig.sml](../../../../../lib/compat/nag/stats/nag_g07_sig.sml) |

## Synopsis

```sml
signature NAG_G07
structure NagG07 :> NAG_G07
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG07`](../str/NagG07.md) | NAG Mark 31.1 Chapter G07 compatibility facade. | [lib/compat/nag/stats/nag\_g07.sml](../../../../../lib/compat/nag/stats/nag_g07.sml) |

NAG Mark 31.1 Chapter `G07` compatibility facade: censored and grouped
univariate Normal, Weibull, and GPD MLE with profile CIs, Huber Proposal-2
location/scale M-estimation, trimmed/Winsorized means, and Peirce outliers.

**Equivalents** NAG Mark 31.1 `G07` ([`g07bb`](#val-g07bb), [`g07bc`](#val-g07bc), [`g07be`](#val-g07be), [`g07bf`](#val-g07bf),
[`g07da`](#val-g07da), [`g07db`](#val-g07db), [`g07dd`](#val-g07dd), [`g07de`](#val-g07de)); [`StatsRobust`](../../../stats/str/StatsRobust.md).

## Interface

<pre>
signature NAG_G07 =
sig
  val <a href="#val-g07bb">g07bb</a> : {
    <a href="#fld-g07bb.obs">obs</a> : StatsRobust.censor_obs vector, <a href="#fld-g07bb.conflevel">confLevel</a> : real, <a href="#fld-g07bb.maxiter">maxIter</a> : int, <a href="#fld-g07bb.tol">tol</a> : real
  } -&gt; StatsRobust.censored_fit
  val <a href="#val-nag_univar_normal_censored">nag_univar_normal_censored</a> : {
    <a href="#fld-nag_univar_normal_censored.obs">obs</a> : StatsRobust.censor_obs vector, <a href="#fld-nag_univar_normal_censored.conflevel">confLevel</a> : real, <a href="#fld-nag_univar_normal_censored.maxiter">maxIter</a> : int, <a href="#fld-nag_univar_normal_censored.tol">tol</a> : real
  } -&gt; StatsRobust.censored_fit
  val <a href="#val-g07bc">g07bc</a> : {
    <a href="#fld-g07bc.edges">edges</a> : RealVector.vector, <a href="#fld-g07bc.counts">counts</a> : int vector, <a href="#fld-g07bc.conflevel">confLevel</a> : real, <a href="#fld-g07bc.maxiter">maxIter</a> : int, <a href="#fld-g07bc.tol">tol</a> : real
  } -&gt; StatsRobust.censored_fit
  val <a href="#val-nag_univar_normal_grouped">nag_univar_normal_grouped</a> : {
    <a href="#fld-nag_univar_normal_grouped.edges">edges</a> : RealVector.vector, <a href="#fld-nag_univar_normal_grouped.counts">counts</a> : int vector, <a href="#fld-nag_univar_normal_grouped.conflevel">confLevel</a> : real, <a href="#fld-nag_univar_normal_grouped.maxiter">maxIter</a> : int, <a href="#fld-nag_univar_normal_grouped.tol">tol</a> : real
  } -&gt; StatsRobust.censored_fit
  val <a href="#val-g07be">g07be</a> : {
    <a href="#fld-g07be.obs">obs</a> : StatsRobust.censor_obs vector, <a href="#fld-g07be.conflevel">confLevel</a> : real, <a href="#fld-g07be.maxiter">maxIter</a> : int, <a href="#fld-g07be.tol">tol</a> : real
  } -&gt; StatsRobust.censored_fit
  val <a href="#val-nag_univar_weibull_censored">nag_univar_weibull_censored</a> : {
    <a href="#fld-nag_univar_weibull_censored.obs">obs</a> : StatsRobust.censor_obs vector, <a href="#fld-nag_univar_weibull_censored.conflevel">confLevel</a> : real, <a href="#fld-nag_univar_weibull_censored.maxiter">maxIter</a> : int, <a href="#fld-nag_univar_weibull_censored.tol">tol</a> : real
  } -&gt; StatsRobust.censored_fit
  val <a href="#val-g07bf">g07bf</a> : {
    <a href="#fld-g07bf.obs">obs</a> : StatsRobust.censor_obs vector, <a href="#fld-g07bf.threshold">threshold</a> : real, <a href="#fld-g07bf.conflevel">confLevel</a> : real, <a href="#fld-g07bf.maxiter">maxIter</a> : int, <a href="#fld-g07bf.tol">tol</a> : real
  } -&gt; StatsRobust.censored_fit
  val <a href="#val-nag_univar_gpd_censored">nag_univar_gpd_censored</a> : {
    <a href="#fld-nag_univar_gpd_censored.obs">obs</a> : StatsRobust.censor_obs vector, <a href="#fld-nag_univar_gpd_censored.threshold">threshold</a> : real, <a href="#fld-nag_univar_gpd_censored.conflevel">confLevel</a> : real, <a href="#fld-nag_univar_gpd_censored.maxiter">maxIter</a> : int, <a href="#fld-nag_univar_gpd_censored.tol">tol</a> : real
  } -&gt; StatsRobust.censored_fit
  val <a href="#val-g07da">g07da</a> : {<a href="#fld-g07da.nparams">nParams</a> : int, <a href="#fld-g07da.maxoutliers">maxOutliers</a> : int option} -&gt; real vector -&gt; {
    outlierIndices : int vector, cutoffZ : real, mean : real, sd : real, nOutliers : int
  }
  val <a href="#val-nag_outlier_peirce">nag_outlier_peirce</a> : {<a href="#fld-nag_outlier_peirce.nparams">nParams</a> : int, <a href="#fld-nag_outlier_peirce.maxoutliers">maxOutliers</a> : int option} -&gt; real vector -&gt; {
    outlierIndices : int vector, cutoffZ : real, mean : real, sd : real, nOutliers : int
  }
  val <a href="#val-g07db">g07db</a> : {<a href="#fld-g07db.k">k</a> : real, <a href="#fld-g07db.maxiter">maxIter</a> : int, <a href="#fld-g07db.tol">tol</a> : real} -&gt; real vector -&gt; {
    location : real, scale : real, seLocation : real, iterations : int, converged : bool
  }
  val <a href="#val-nag_robust_1var_mestim">nag_robust_1var_mestim</a> : {<a href="#fld-nag_robust_1var_mestim.k">k</a> : real, <a href="#fld-nag_robust_1var_mestim.maxiter">maxIter</a> : int, <a href="#fld-nag_robust_1var_mestim.tol">tol</a> : real} -&gt; real vector -&gt; {
    location : real, scale : real, seLocation : real, iterations : int, converged : bool
  }
  val <a href="#val-g07dd">g07dd</a> : {<a href="#fld-g07dd.trim">trim</a> : real, <a href="#fld-g07dd.conflevel">confLevel</a> : real} -&gt; real vector -&gt; {
    mean : real, se : real, df : int, ciLo : real, ciHi : real, nTrimmedEach : int
  }
  val <a href="#val-nag_univar_trimmed_mean">nag_univar_trimmed_mean</a> : {<a href="#fld-nag_univar_trimmed_mean.trim">trim</a> : real, <a href="#fld-nag_univar_trimmed_mean.conflevel">confLevel</a> : real} -&gt; real vector -&gt; {
    mean : real, se : real, df : int, ciLo : real, ciHi : real, nTrimmedEach : int
  }
  val <a href="#val-g07de">g07de</a> : {<a href="#fld-g07de.trim">trim</a> : real, <a href="#fld-g07de.conflevel">confLevel</a> : real} -&gt; real vector -&gt; {
    mean : real, variance : real, se : real, df : int, ciLo : real, ciHi : real, nWinsorizedEach : int
  }
  val <a href="#val-nag_univar_winsorized_mean">nag_univar_winsorized_mean</a> : {<a href="#fld-nag_univar_winsorized_mean.trim">trim</a> : real, <a href="#fld-nag_univar_winsorized_mean.conflevel">confLevel</a> : real} -&gt; real vector -&gt; {
    mean : real, variance : real, se : real, df : int, ciLo : real, ciHi : real, nWinsorizedEach : int
  }
end
</pre>

### <a name="val-g07bb"></a>`g07bb`

```sml
val g07bb : {
  obs : StatsRobust.censor_obs vector, confLevel : real, maxIter : int, tol : real
} -> StatsRobust.censored_fit
```

`g07bb args` fits Normal `(mu, sigma)` under censoring with profile CIs ([`StatsRobust.fitCensoredNormal`](../../../stats/sig/STATS_ROBUST.md#val-fitcensorednormal)).

**Equivalents** NAG [`g07bb`](#val-g07bb) ([`nag_univar_normal_censored`](#val-nag_univar_normal_censored)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g07bb.obs"></a>`obs` | `StatsRobust.censor_obs vector` |  |
| <a name="fld-g07bb.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-g07bb.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g07bb.tol"></a>`tol` | `real` |  |

### <a name="val-nag_univar_normal_censored"></a>`nag_univar_normal_censored`

```sml
val nag_univar_normal_censored : {
  obs : StatsRobust.censor_obs vector, confLevel : real, maxIter : int, tol : real
} -> StatsRobust.censored_fit
```

`nag_univar_normal_censored args` fits censored Normal MLE ([`g07bb`](#val-g07bb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_univar_normal_censored.obs"></a>`obs` | `StatsRobust.censor_obs vector` |  |
| <a name="fld-nag_univar_normal_censored.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-nag_univar_normal_censored.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_univar_normal_censored.tol"></a>`tol` | `real` |  |

### <a name="val-g07bc"></a>`g07bc`

```sml
val g07bc : {
  edges : RealVector.vector, counts : int vector, confLevel : real, maxIter : int, tol : real
} -> StatsRobust.censored_fit
```

`g07bc args` fits Normal `(mu, sigma)` to grouped frequency bins ([`StatsRobust.fitGroupedNormal`](../../../stats/sig/STATS_ROBUST.md#val-fitgroupednormal)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g07bc.edges"></a>`edges` | `RealVector.vector` |  |
| <a name="fld-g07bc.counts"></a>`counts` | `int vector` |  |
| <a name="fld-g07bc.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-g07bc.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g07bc.tol"></a>`tol` | `real` |  |

### <a name="val-nag_univar_normal_grouped"></a>`nag_univar_normal_grouped`

```sml
val nag_univar_normal_grouped : {
  edges : RealVector.vector, counts : int vector, confLevel : real, maxIter : int, tol : real
} -> StatsRobust.censored_fit
```

`nag_univar_normal_grouped args` fits grouped Normal MLE ([`g07bc`](#val-g07bc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_univar_normal_grouped.edges"></a>`edges` | `RealVector.vector` |  |
| <a name="fld-nag_univar_normal_grouped.counts"></a>`counts` | `int vector` |  |
| <a name="fld-nag_univar_normal_grouped.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-nag_univar_normal_grouped.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_univar_normal_grouped.tol"></a>`tol` | `real` |  |

### <a name="val-g07be"></a>`g07be`

```sml
val g07be : {
  obs : StatsRobust.censor_obs vector, confLevel : real, maxIter : int, tol : real
} -> StatsRobust.censored_fit
```

`g07be args` fits Weibull `(shape, scale)` under censoring with profile CIs ([`StatsRobust.fitCensoredWeibull`](../../../stats/sig/STATS_ROBUST.md#val-fitcensoredweibull)).

**Equivalents** NAG [`g07be`](#val-g07be) ([`nag_univar_weibull_censored`](#val-nag_univar_weibull_censored)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g07be.obs"></a>`obs` | `StatsRobust.censor_obs vector` |  |
| <a name="fld-g07be.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-g07be.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g07be.tol"></a>`tol` | `real` |  |

### <a name="val-nag_univar_weibull_censored"></a>`nag_univar_weibull_censored`

```sml
val nag_univar_weibull_censored : {
  obs : StatsRobust.censor_obs vector, confLevel : real, maxIter : int, tol : real
} -> StatsRobust.censored_fit
```

`nag_univar_weibull_censored args` fits censored Weibull MLE ([`g07be`](#val-g07be)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_univar_weibull_censored.obs"></a>`obs` | `StatsRobust.censor_obs vector` |  |
| <a name="fld-nag_univar_weibull_censored.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-nag_univar_weibull_censored.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_univar_weibull_censored.tol"></a>`tol` | `real` |  |

### <a name="val-g07bf"></a>`g07bf`

```sml
val g07bf : {
  obs : StatsRobust.censor_obs vector, threshold : real, confLevel : real, maxIter : int, tol : real
} -> StatsRobust.censored_fit
```

`g07bf args` fits Generalized Pareto `(scale, shape)` under censoring ([`StatsRobust.fitCensoredGpd`](../../../stats/sig/STATS_ROBUST.md#val-fitcensoredgpd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g07bf.obs"></a>`obs` | `StatsRobust.censor_obs vector` |  |
| <a name="fld-g07bf.threshold"></a>`threshold` | `real` |  |
| <a name="fld-g07bf.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-g07bf.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g07bf.tol"></a>`tol` | `real` |  |

### <a name="val-nag_univar_gpd_censored"></a>`nag_univar_gpd_censored`

```sml
val nag_univar_gpd_censored : {
  obs : StatsRobust.censor_obs vector, threshold : real, confLevel : real, maxIter : int, tol : real
} -> StatsRobust.censored_fit
```

`nag_univar_gpd_censored args` fits censored GPD MLE ([`g07bf`](#val-g07bf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_univar_gpd_censored.obs"></a>`obs` | `StatsRobust.censor_obs vector` |  |
| <a name="fld-nag_univar_gpd_censored.threshold"></a>`threshold` | `real` |  |
| <a name="fld-nag_univar_gpd_censored.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-nag_univar_gpd_censored.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_univar_gpd_censored.tol"></a>`tol` | `real` |  |

### <a name="val-g07da"></a>`g07da`

```sml
val g07da : {nParams : int, maxOutliers : int option} -> real vector -> {
  outlierIndices : int vector, cutoffZ : real, mean : real, sd : real, nOutliers : int
}
```

`g07da opts xs` runs Peirce's outlier criterion ([`StatsRobust.peirceOutlierTest`](../../../stats/sig/STATS_ROBUST.md#val-peirceoutliertest)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g07da.nparams"></a>`nParams` | `int` |  |
| <a name="fld-g07da.maxoutliers"></a>`maxOutliers` | `int option` |  |

### <a name="val-nag_outlier_peirce"></a>`nag_outlier_peirce`

```sml
val nag_outlier_peirce : {nParams : int, maxOutliers : int option} -> real vector -> {
  outlierIndices : int vector, cutoffZ : real, mean : real, sd : real, nOutliers : int
}
```

`nag_outlier_peirce opts xs` runs Peirce's outlier criterion ([`g07da`](#val-g07da)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_outlier_peirce.nparams"></a>`nParams` | `int` |  |
| <a name="fld-nag_outlier_peirce.maxoutliers"></a>`maxOutliers` | `int option` |  |

### <a name="val-g07db"></a>`g07db`

```sml
val g07db : {k : real, maxIter : int, tol : real} -> real vector -> {
  location : real, scale : real, seLocation : real, iterations : int, converged : bool
}
```

`g07db opts xs` computes Huber Proposal-2 simultaneous location/scale M-estimates ([`StatsRobust.huberProposal2`](../../../stats/sig/STATS_ROBUST.md#val-huberproposal2)).

**Equivalents** NAG [`g07db`](#val-g07db) ([`nag_robust_1var_mestim`](#val-nag_robust_1var_mestim)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g07db.k"></a>`k` | `real` |  |
| <a name="fld-g07db.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g07db.tol"></a>`tol` | `real` |  |

### <a name="val-nag_robust_1var_mestim"></a>`nag_robust_1var_mestim`

```sml
val nag_robust_1var_mestim : {k : real, maxIter : int, tol : real} -> real vector -> {
  location : real, scale : real, seLocation : real, iterations : int, converged : bool
}
```

`nag_robust_1var_mestim opts xs` computes Huber Proposal-2 M-estimates ([`g07db`](#val-g07db)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_robust_1var_mestim.k"></a>`k` | `real` |  |
| <a name="fld-nag_robust_1var_mestim.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_robust_1var_mestim.tol"></a>`tol` | `real` |  |

### <a name="val-g07dd"></a>`g07dd`

```sml
val g07dd : {trim : real, confLevel : real} -> real vector -> {
  mean : real, se : real, df : int, ciLo : real, ciHi : real, nTrimmedEach : int
}
```

`g07dd opts xs` computes the symmetric trimmed mean and Student-t CI ([`StatsRobust.trimmedMean`](../../../stats/sig/STATS_ROBUST.md#val-trimmedmean)).

**Equivalents** NAG [`g07dd`](#val-g07dd) ([`nag_univar_trimmed_mean`](#val-nag_univar_trimmed_mean)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g07dd.trim"></a>`trim` | `real` |  |
| <a name="fld-g07dd.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-nag_univar_trimmed_mean"></a>`nag_univar_trimmed_mean`

```sml
val nag_univar_trimmed_mean : {trim : real, confLevel : real} -> real vector -> {
  mean : real, se : real, df : int, ciLo : real, ciHi : real, nTrimmedEach : int
}
```

`nag_univar_trimmed_mean opts xs` computes the trimmed mean and CI ([`g07dd`](#val-g07dd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_univar_trimmed_mean.trim"></a>`trim` | `real` |  |
| <a name="fld-nag_univar_trimmed_mean.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-g07de"></a>`g07de`

```sml
val g07de : {trim : real, confLevel : real} -> real vector -> {
  mean : real, variance : real, se : real, df : int, ciLo : real, ciHi : real, nWinsorizedEach : int
}
```

`g07de opts xs` computes the symmetric Winsorized mean and CI ([`StatsRobust.winsorizedMean`](../../../stats/sig/STATS_ROBUST.md#val-winsorizedmean)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g07de.trim"></a>`trim` | `real` |  |
| <a name="fld-g07de.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-nag_univar_winsorized_mean"></a>`nag_univar_winsorized_mean`

```sml
val nag_univar_winsorized_mean : {trim : real, confLevel : real} -> real vector -> {
  mean : real, variance : real, se : real, df : int, ciLo : real, ciHi : real, nWinsorizedEach : int
}
```

`nag_univar_winsorized_mean opts xs` computes the Winsorized mean and CI ([`g07de`](#val-g07de)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_univar_winsorized_mean.trim"></a>`trim` | `real` |  |
| <a name="fld-nag_univar_winsorized_mean.conflevel"></a>`confLevel` | `real` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g07\_sig.sml; do not edit.</sub>
