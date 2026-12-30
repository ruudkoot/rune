# structure NagG12

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagG12**

|  |  |
| --- | --- |
| Signature | [`NAG_G12`](../sig/NAG_G12.md) |
| Status | required |
| Members | 14 |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g12.sml](../../../../../lib/compat/nag/stats/nag_g12.sml) |

## Synopsis

```sml
structure NagG12 :> NAG_G12
```

NAG Mark 31.1 Chapter G12 compatibility facade.

## Members

What each means is on [`NAG_G12`](../sig/NAG_G12.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`g12aa`](../sig/NAG_G12.md#val-g12aa) | `{breaks : RealVector.vector, confLevel : real, event : Int64.int Tensor.t, time : real Tensor.t} -> {confLevel : real, median : real option, nDeaths : real, nTotal : real, nWithdrawals : real, rows : {ciHi : real, ciLo : real, cumSurvival : real, density : real, hazard : real, hazardSe : real, lower : real, mortality : real, nDeath : real, nEffective : real, nEnter : real, nWithdraw : real, se : real, survivalProb : real, upper : real, width : real} vector}` |
| val | [`g12ab`](../sig/NAG_G12.md#val-g12ab) | `{breaks : RealVector.vector, confLevel : real, nDeath : RealVector.vector, nEnter0 : real, nWithdraw : RealVector.vector} -> {confLevel : real, median : real option, nDeaths : real, nTotal : real, nWithdrawals : real, rows : {ciHi : real, ciLo : real, cumSurvival : real, density : real, hazard : real, hazardSe : real, lower : real, mortality : real, nDeath : real, nEffective : real, nEnter : real, nWithdraw : real, se : real, survivalProb : real, upper : real, width : real} vector}` |
| val | [`g12ac`](../sig/NAG_G12.md#val-g12ac) | `{confLevel : real, entry : real Tensor.t option, event : Int64.int Tensor.t, time : real Tensor.t, weights : real Tensor.t option} -> {ciHi : real Tensor.t, ciLo : real Tensor.t, confLevel : real, median : real option, medianCi : real option * real option, nCensor : real Tensor.t, nEvent : real Tensor.t, nEvents : int, nRisk : real Tensor.t, nTotal : int, se : real Tensor.t, survival : real Tensor.t, times : real Tensor.t}` |
| val | [`g12ad`](../sig/NAG_G12.md#val-g12ad) | `{confLevel : real, entry : real Tensor.t option, event : Int64.int Tensor.t, time : real Tensor.t, weights : real Tensor.t option} -> {ciHi : real Tensor.t, ciLo : real Tensor.t, confLevel : real, cumHazard : real Tensor.t, nEvent : real Tensor.t, nEvents : int, nRisk : real Tensor.t, nTotal : int, se : real Tensor.t, survival : real Tensor.t, times : real Tensor.t, variance : real Tensor.t}` |
| val | [`g12ae`](../sig/NAG_G12.md#val-g12ae) | `{event : Int64.int Tensor.t, group : Int64.int Tensor.t, strata : Int64.int Tensor.t option, time : real Tensor.t, weight : Survival.diff_weight} -> {df : int, expected : real Tensor.t, groupLabels : Int64.int Tensor.t, n : Int64.int Tensor.t, observed : real Tensor.t, pValue : real, statistic : real, weight : Survival.diff_weight, zStat : real option}` |
| val | [`g12ba`](../sig/NAG_G12.md#val-g12ba) | `{alpha : real, cluster : Int64.int Tensor.t option, event : Int64.int Tensor.t, featureNames : string vector option, maxIter : int, offset : real Tensor.t option, ridge : real, robust : bool, startTime : real Tensor.t option, strata : Int64.int Tensor.t option, tieMethod : Survival.tie_method, time : real Tensor.t, tol : real, weights : real Tensor.t option, x : real Tensor.t} -> Survival.cox_fit` |
| val | [`g12za`](../sig/NAG_G12.md#val-g12za) | `{alpha : real, dist : Survival.aft_dist, event : Int64.int Tensor.t, featureNames : string vector option, maxIter : int, offset : real Tensor.t option, time : real Tensor.t, tol : real, weights : real Tensor.t option, x : real Tensor.t} -> Survival.aft_fit` |
| val | [`nag_surviv_aft_model`](../sig/NAG_G12.md#val-nag_surviv_aft_model) | `{alpha : real, dist : Survival.aft_dist, event : Int64.int Tensor.t, featureNames : string vector option, maxIter : int, offset : real Tensor.t option, time : real Tensor.t, tol : real, weights : real Tensor.t option, x : real Tensor.t} -> Survival.aft_fit` |
| val | [`nag_surviv_cox_model`](../sig/NAG_G12.md#val-nag_surviv_cox_model) | `{alpha : real, cluster : Int64.int Tensor.t option, event : Int64.int Tensor.t, featureNames : string vector option, maxIter : int, offset : real Tensor.t option, ridge : real, robust : bool, startTime : real Tensor.t option, strata : Int64.int Tensor.t option, tieMethod : Survival.tie_method, time : real Tensor.t, tol : real, weights : real Tensor.t option, x : real Tensor.t} -> Survival.cox_fit` |
| val | [`nag_surviv_kaplan_meier`](../sig/NAG_G12.md#val-nag_surviv_kaplan_meier) | `{confLevel : real, entry : real Tensor.t option, event : Int64.int Tensor.t, time : real Tensor.t, weights : real Tensor.t option} -> {ciHi : real Tensor.t, ciLo : real Tensor.t, confLevel : real, median : real option, medianCi : real option * real option, nCensor : real Tensor.t, nEvent : real Tensor.t, nEvents : int, nRisk : real Tensor.t, nTotal : int, se : real Tensor.t, survival : real Tensor.t, times : real Tensor.t}` |
| val | [`nag_surviv_life_table`](../sig/NAG_G12.md#val-nag_surviv_life_table) | `{breaks : RealVector.vector, confLevel : real, event : Int64.int Tensor.t, time : real Tensor.t} -> {confLevel : real, median : real option, nDeaths : real, nTotal : real, nWithdrawals : real, rows : {ciHi : real, ciLo : real, cumSurvival : real, density : real, hazard : real, hazardSe : real, lower : real, mortality : real, nDeath : real, nEffective : real, nEnter : real, nWithdraw : real, se : real, survivalProb : real, upper : real, width : real} vector}` |
| val | [`nag_surviv_life_table_counts`](../sig/NAG_G12.md#val-nag_surviv_life_table_counts) | `{breaks : RealVector.vector, confLevel : real, nDeath : RealVector.vector, nEnter0 : real, nWithdraw : RealVector.vector} -> {confLevel : real, median : real option, nDeaths : real, nTotal : real, nWithdrawals : real, rows : {ciHi : real, ciLo : real, cumSurvival : real, density : real, hazard : real, hazardSe : real, lower : real, mortality : real, nDeath : real, nEffective : real, nEnter : real, nWithdraw : real, se : real, survivalProb : real, upper : real, width : real} vector}` |
| val | [`nag_surviv_logrank`](../sig/NAG_G12.md#val-nag_surviv_logrank) | `{event : Int64.int Tensor.t, group : Int64.int Tensor.t, strata : Int64.int Tensor.t option, time : real Tensor.t, weight : Survival.diff_weight} -> {df : int, expected : real Tensor.t, groupLabels : Int64.int Tensor.t, n : Int64.int Tensor.t, observed : real Tensor.t, pValue : real, statistic : real, weight : Survival.diff_weight, zStat : real option}` |
| val | [`nag_surviv_nelson_aalen`](../sig/NAG_G12.md#val-nag_surviv_nelson_aalen) | `{confLevel : real, entry : real Tensor.t option, event : Int64.int Tensor.t, time : real Tensor.t, weights : real Tensor.t option} -> {ciHi : real Tensor.t, ciLo : real Tensor.t, confLevel : real, cumHazard : real Tensor.t, nEvent : real Tensor.t, nEvents : int, nRisk : real Tensor.t, nTotal : int, se : real Tensor.t, survival : real Tensor.t, times : real Tensor.t, variance : real Tensor.t}` |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g12.sml; do not edit.</sub>
