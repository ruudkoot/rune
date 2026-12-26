# structure StatsArvizJson

[Statistical model persistence and Bayesian interchange](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **StatsArvizJson**

|  |  |
| --- | --- |
| Signature | [`STATS_ARVIZ_JSON`](../sig/STATS_ARVIZ_JSON.md) |
| Status | required |
| Members | 13 |
| Tests | not listed |
| Source | [lib/stats/io/stats\_arviz\_json.sml](../../../../lib/stats/io/stats_arviz_json.sml) |

## Synopsis

```sml
structure StatsArvizJson :> STATS_ARVIZ_JSON
```

ArviZ-compatible `InferenceData` JSON and `.npz` archive interchange over
`lib/json` and `lib/tensor/io` with pre-allocation [`StatsLimits.t`](../../stats-core/sig/STATS_LIMITS.md#type-t)
enforcement (`maxJsonDepth`, `maxChains`, `maxDraws`, `maxBytes`).

## Members

What each means is on [`STATS_ARVIZ_JSON`](../sig/STATS_ARVIZ_JSON.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`decode`](../sig/STATS_ARVIZ_JSON.md#val-decode) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> string -> {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}` |
| val | [`decodeArchive`](../sig/STATS_ARVIZ_JSON.md#val-decodearchive) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> Word8Vector.vector -> {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}` |
| val | [`decodeNpz`](../sig/STATS_ARVIZ_JSON.md#val-decodenpz) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> {json : string, npz : Word8Vector.vector} -> {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}` |
| val | [`encode`](../sig/STATS_ARVIZ_JSON.md#val-encode) | `{logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> string` |
| val | [`encodeArchive`](../sig/STATS_ARVIZ_JSON.md#val-encodearchive) | `{compress : bool} -> {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> Word8Vector.vector` |
| val | [`encodeNpz`](../sig/STATS_ARVIZ_JSON.md#val-encodenpz) | `{compress : bool} -> {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> {json : string, npz : Word8Vector.vector}` |
| val | [`encodePretty`](../sig/STATS_ARVIZ_JSON.md#val-encodepretty) | `{logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> string` |
| val | [`readArchiveFile`](../sig/STATS_ARVIZ_JSON.md#val-readarchivefile) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> string -> {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}` |
| val | [`readFile`](../sig/STATS_ARVIZ_JSON.md#val-readfile) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> string -> {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}` |
| val | [`readNpzFiles`](../sig/STATS_ARVIZ_JSON.md#val-readnpzfiles) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> {jsonPath : string, npzPath : string} -> {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}` |
| val | [`writeArchiveFile`](../sig/STATS_ARVIZ_JSON.md#val-writearchivefile) | `{compress : bool} -> string * {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> unit` |
| val | [`writeFile`](../sig/STATS_ARVIZ_JSON.md#val-writefile) | `string * {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> unit` |
| val | [`writeNpzFiles`](../sig/STATS_ARVIZ_JSON.md#val-writenpzfiles) | `{compress : bool} -> {jsonPath : string, npzPath : string} * {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> unit` |

---

<sub>Generated by runedoc from lib/stats/io/stats\_arviz\_json.sml; do not edit.</sub>
