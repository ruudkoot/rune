# structure StatsStanCsv

[Statistical model persistence and Bayesian interchange](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **StatsStanCsv**

|  |  |
| --- | --- |
| Signature | [`STATS_STAN_CSV`](../sig/STATS_STAN_CSV.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/stats/io/stats\_stan\_csv.sml](../../../../lib/stats/io/stats_stan_csv.sml) |

## Synopsis

```sml
structure StatsStanCsv :> STATS_STAN_CSV
```

Constant-memory streaming CmdStan-compatible CSV draws codec preserving `#`
adaptation metadata comments, sampler diagnostics (`lp__`, `accept_stat__`,
`stepsize__`, `treedepth__`, `n_leapfrog__`, `divergent__`, `energy__`), and
multi-dimensional `param.1.2` parameter tensors.

## Members

What each means is on [`STATS_STAN_CSV`](../sig/STATS_STAN_CSV.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`stan_csv`](../sig/STATS_STAN_CSV.md#type-stan_csv) | `{comments : string list list, idata : {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}, nLeapfrog : Int64.int Tensor.t option, paramNames : string list, stepSizes : real Tensor.t option}` |
| val | [`readFile`](../sig/STATS_STAN_CSV.md#val-readfile) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> string -> stan_csv` |
| val | [`readFiles`](../sig/STATS_STAN_CSV.md#val-readfiles) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> string list -> stan_csv` |
| val | [`readSource`](../sig/STATS_STAN_CSV.md#val-readsource) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> ByteSource.source -> stan_csv` |
| val | [`readSources`](../sig/STATS_STAN_CSV.md#val-readsources) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> ByteSource.source list -> stan_csv` |
| val | [`writeChainSink`](../sig/STATS_STAN_CSV.md#val-writechainsink) | `{chain : int, comments : string list} -> ByteSink.sink * {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> unit` |
| val | [`writeFile`](../sig/STATS_STAN_CSV.md#val-writefile) | `{comments : string list} -> string * {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> unit` |
| val | [`writeFiles`](../sig/STATS_STAN_CSV.md#val-writefiles) | `{comments : string list} -> string list * {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> unit` |
| val | [`writeSink`](../sig/STATS_STAN_CSV.md#val-writesink) | `{comments : string list} -> ByteSink.sink * {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> unit` |
| val | [`writeStanCsvFile`](../sig/STATS_STAN_CSV.md#val-writestancsvfile) | `string * stan_csv -> unit` |
| val | [`writeStanCsvFiles`](../sig/STATS_STAN_CSV.md#val-writestancsvfiles) | `string list * stan_csv -> unit` |

---

<sub>Generated by runedoc from lib/stats/io/stats\_stan\_csv.sml; do not edit.</sub>
