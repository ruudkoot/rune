# structure Nag.G08

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **Nag.G08**

|  |  |
| --- | --- |
| Signatures | none: [`NAG`](../sig/NAG.md) specifies it inside [`Nag`](../str/Nag.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/compat/nag/nag.sml](../../../../../lib/compat/nag/nag.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | `g08aa` | `{alternative : HypothesisTest.alternative, confLevel : real, mu : real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g08ag` | `{alternative : HypothesisTest.alternative, confLevel : real, correct : bool, exact : bool option, mu : real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g08ah` | `{alternative : HypothesisTest.alternative, confLevel : real, correct : bool, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g08al` | `int vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g08ba` | `{alternative : HypothesisTest.alternative} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g08bb` | `{alternative : HypothesisTest.alternative, correct : bool, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g08ca` | `{alternative : HypothesisTest.alternative, cdf : real -> real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g08cb` | `{alternative : HypothesisTest.alternative, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g08cc` | `real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g08cg` | `real vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g08da` | `real vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g08db` | `{alternative : HypothesisTest.alternative} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_anderson_darling` | `real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_cochran_q` | `int vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_friedman_test` | `real vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_kruskal_wallis` | `real vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_ks_1sample` | `{alternative : HypothesisTest.alternative, cdf : real -> real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_ks_2sample` | `{alternative : HypothesisTest.alternative, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_mann_whitney` | `{alternative : HypothesisTest.alternative, confLevel : real, correct : bool, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_mood_scale` | `{alternative : HypothesisTest.alternative} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_runs_test` | `{alternative : HypothesisTest.alternative} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_siegel_tukey` | `{alternative : HypothesisTest.alternative, correct : bool, exact : bool option} -> real vector * real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_sign_test` | `{alternative : HypothesisTest.alternative, confLevel : real, mu : real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_wilcoxon_test` | `{alternative : HypothesisTest.alternative, confLevel : real, correct : bool, exact : bool option, mu : real} -> real vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |

---

<sub>Generated by runedoc from lib/compat/nag/nag.sml; do not edit.</sub>
