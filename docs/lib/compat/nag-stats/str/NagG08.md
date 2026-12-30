# structure NagG08

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagG08**

|  |  |
| --- | --- |
| Signature | [`NAG_G08`](../sig/NAG_G08.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g08.sml](../../../../../lib/compat/nag/stats/nag_g08.sml) |

## Synopsis

```sml
structure NagG08 :> NAG_G08
```

NAG Mark 31.1 Chapter G08 compatibility facade.

## Members

What each means is on [`NAG_G08`](../sig/NAG_G08.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`g08aa`](../sig/NAG_G08.md#val-g08aa) | `{alternative : HypothesisTest.alternative, confLevel : real, mu : real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`g08ag`](../sig/NAG_G08.md#val-g08ag) | `{alternative : HypothesisTest.alternative, confLevel : real, correct : bool, exact : bool option, mu : real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`g08ah`](../sig/NAG_G08.md#val-g08ah) | `{alternative : HypothesisTest.alternative, confLevel : real, correct : bool, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`g08al`](../sig/NAG_G08.md#val-g08al) | `int vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`g08ba`](../sig/NAG_G08.md#val-g08ba) | `{alternative : HypothesisTest.alternative} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`g08bb`](../sig/NAG_G08.md#val-g08bb) | `{alternative : HypothesisTest.alternative, correct : bool, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`g08ca`](../sig/NAG_G08.md#val-g08ca) | `{alternative : HypothesisTest.alternative, cdf : real -> real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`g08cb`](../sig/NAG_G08.md#val-g08cb) | `{alternative : HypothesisTest.alternative, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`g08cc`](../sig/NAG_G08.md#val-g08cc) | `real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`g08cg`](../sig/NAG_G08.md#val-g08cg) | `real vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`g08da`](../sig/NAG_G08.md#val-g08da) | `real vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`g08db`](../sig/NAG_G08.md#val-g08db) | `{alternative : HypothesisTest.alternative} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_anderson_darling`](../sig/NAG_G08.md#val-nag_anderson_darling) | `real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_cochran_q`](../sig/NAG_G08.md#val-nag_cochran_q) | `int vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_friedman_test`](../sig/NAG_G08.md#val-nag_friedman_test) | `real vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_kruskal_wallis`](../sig/NAG_G08.md#val-nag_kruskal_wallis) | `real vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_ks_1sample`](../sig/NAG_G08.md#val-nag_ks_1sample) | `{alternative : HypothesisTest.alternative, cdf : real -> real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_ks_2sample`](../sig/NAG_G08.md#val-nag_ks_2sample) | `{alternative : HypothesisTest.alternative, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_mann_whitney`](../sig/NAG_G08.md#val-nag_mann_whitney) | `{alternative : HypothesisTest.alternative, confLevel : real, correct : bool, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_mood_scale`](../sig/NAG_G08.md#val-nag_mood_scale) | `{alternative : HypothesisTest.alternative} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_runs_test`](../sig/NAG_G08.md#val-nag_runs_test) | `{alternative : HypothesisTest.alternative} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_siegel_tukey`](../sig/NAG_G08.md#val-nag_siegel_tukey) | `{alternative : HypothesisTest.alternative, correct : bool, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_sign_test`](../sig/NAG_G08.md#val-nag_sign_test) | `{alternative : HypothesisTest.alternative, confLevel : real, mu : real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`nag_wilcoxon_test`](../sig/NAG_G08.md#val-nag_wilcoxon_test) | `{alternative : HypothesisTest.alternative, confLevel : real, correct : bool, exact : bool option, mu : real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g08.sml; do not edit.</sub>
