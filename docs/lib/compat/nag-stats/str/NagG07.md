# structure NagG07

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagG07**

|  |  |
| --- | --- |
| Signature | [`NAG_G07`](../sig/NAG_G07.md) |
| Status | required |
| Members | 16 |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g07.sml](../../../../../lib/compat/nag/stats/nag_g07.sml) |

## Synopsis

```sml
structure NagG07 :> NAG_G07
```

NAG Mark 31.1 Chapter G07 compatibility facade.

## Members

What each means is on [`NAG_G07`](../sig/NAG_G07.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`g07bb`](../sig/NAG_G07.md#val-g07bb) | `{confLevel : real, maxIter : int, obs : StatsRobust.censor_obs vector, tol : real} -> {aic : real, bic : real, converged : bool, family : string, logLik : real, nCensored : int, nExact : int, nObs : int, paramNames : string vector, params : RealVector.vector, profileCi : (real * real) vector, se : RealVector.vector}` |
| val | [`g07bc`](../sig/NAG_G07.md#val-g07bc) | `{confLevel : real, counts : int vector, edges : RealVector.vector, maxIter : int, tol : real} -> {aic : real, bic : real, converged : bool, family : string, logLik : real, nCensored : int, nExact : int, nObs : int, paramNames : string vector, params : RealVector.vector, profileCi : (real * real) vector, se : RealVector.vector}` |
| val | [`g07be`](../sig/NAG_G07.md#val-g07be) | `{confLevel : real, maxIter : int, obs : StatsRobust.censor_obs vector, tol : real} -> {aic : real, bic : real, converged : bool, family : string, logLik : real, nCensored : int, nExact : int, nObs : int, paramNames : string vector, params : RealVector.vector, profileCi : (real * real) vector, se : RealVector.vector}` |
| val | [`g07bf`](../sig/NAG_G07.md#val-g07bf) | `{confLevel : real, maxIter : int, obs : StatsRobust.censor_obs vector, threshold : real, tol : real} -> {aic : real, bic : real, converged : bool, family : string, logLik : real, nCensored : int, nExact : int, nObs : int, paramNames : string vector, params : RealVector.vector, profileCi : (real * real) vector, se : RealVector.vector}` |
| val | [`g07da`](../sig/NAG_G07.md#val-g07da) | `{maxOutliers : int option, nParams : int} -> real vector -> {cutoffZ : real, mean : real, nOutliers : int, outlierIndices : int vector, sd : real}` |
| val | [`g07db`](../sig/NAG_G07.md#val-g07db) | `{k : real, maxIter : int, tol : real} -> real vector -> {converged : bool, iterations : int, location : real, scale : real, seLocation : real}` |
| val | [`g07dd`](../sig/NAG_G07.md#val-g07dd) | `{confLevel : real, trim : real} -> real vector -> {ciHi : real, ciLo : real, df : int, mean : real, nTrimmedEach : int, se : real}` |
| val | [`g07de`](../sig/NAG_G07.md#val-g07de) | `{confLevel : real, trim : real} -> real vector -> {ciHi : real, ciLo : real, df : int, mean : real, nWinsorizedEach : int, se : real, variance : real}` |
| val | [`nag_outlier_peirce`](../sig/NAG_G07.md#val-nag_outlier_peirce) | `{maxOutliers : int option, nParams : int} -> real vector -> {cutoffZ : real, mean : real, nOutliers : int, outlierIndices : int vector, sd : real}` |
| val | [`nag_robust_1var_mestim`](../sig/NAG_G07.md#val-nag_robust_1var_mestim) | `{k : real, maxIter : int, tol : real} -> real vector -> {converged : bool, iterations : int, location : real, scale : real, seLocation : real}` |
| val | [`nag_univar_gpd_censored`](../sig/NAG_G07.md#val-nag_univar_gpd_censored) | `{confLevel : real, maxIter : int, obs : StatsRobust.censor_obs vector, threshold : real, tol : real} -> {aic : real, bic : real, converged : bool, family : string, logLik : real, nCensored : int, nExact : int, nObs : int, paramNames : string vector, params : RealVector.vector, profileCi : (real * real) vector, se : RealVector.vector}` |
| val | [`nag_univar_normal_censored`](../sig/NAG_G07.md#val-nag_univar_normal_censored) | `{confLevel : real, maxIter : int, obs : StatsRobust.censor_obs vector, tol : real} -> {aic : real, bic : real, converged : bool, family : string, logLik : real, nCensored : int, nExact : int, nObs : int, paramNames : string vector, params : RealVector.vector, profileCi : (real * real) vector, se : RealVector.vector}` |
| val | [`nag_univar_normal_grouped`](../sig/NAG_G07.md#val-nag_univar_normal_grouped) | `{confLevel : real, counts : int vector, edges : RealVector.vector, maxIter : int, tol : real} -> {aic : real, bic : real, converged : bool, family : string, logLik : real, nCensored : int, nExact : int, nObs : int, paramNames : string vector, params : RealVector.vector, profileCi : (real * real) vector, se : RealVector.vector}` |
| val | [`nag_univar_trimmed_mean`](../sig/NAG_G07.md#val-nag_univar_trimmed_mean) | `{confLevel : real, trim : real} -> real vector -> {ciHi : real, ciLo : real, df : int, mean : real, nTrimmedEach : int, se : real}` |
| val | [`nag_univar_weibull_censored`](../sig/NAG_G07.md#val-nag_univar_weibull_censored) | `{confLevel : real, maxIter : int, obs : StatsRobust.censor_obs vector, tol : real} -> {aic : real, bic : real, converged : bool, family : string, logLik : real, nCensored : int, nExact : int, nObs : int, paramNames : string vector, params : RealVector.vector, profileCi : (real * real) vector, se : RealVector.vector}` |
| val | [`nag_univar_winsorized_mean`](../sig/NAG_G07.md#val-nag_univar_winsorized_mean) | `{confLevel : real, trim : real} -> real vector -> {ciHi : real, ciLo : real, df : int, mean : real, nWinsorizedEach : int, se : real, variance : real}` |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g07.sml; do not edit.</sub>
