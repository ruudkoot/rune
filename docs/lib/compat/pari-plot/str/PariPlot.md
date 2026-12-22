# structure PariPlot

[PARI/GP Plotting Compatibility Bridge](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **PariPlot**

|  |  |
| --- | --- |
| Signature | [`PARI_PLOT`](../sig/PARI_PLOT.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/compat/pari/plot/pari\_plot.sml](../../../../../lib/compat/pari/plot/pari_plot.sml) |

## Synopsis

```sml
structure PariPlot :> PARI_PLOT
```

## Members

What each means is on [`PARI_PLOT`](../sig/PARI_PLOT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`canvas`](../sig/PARI_PLOT.md#type-canvas) | *a type of its own* |
| datatype | [`format`](../sig/PARI_PLOT.md#type-format) | `FmtSvg` &#124; `FmtPs` &#124; `FmtPng` &#124; `FmtPdf` |
| val | [`emptyCanvas`](../sig/PARI_PLOT.md#val-emptycanvas) | `canvas` |
| val | [`plot`](../sig/PARI_PLOT.md#val-plot) | `{bitPrec : int, budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataCfg : {budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option}, extraPrimes : IntInf.int list, factorProven : bool, rng : Random.gen, seriesPrec : int, varOrder : string list} -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * {height : int, width : int, ymax : RealBall.t option, ymin : RealBall.t option} -> string` |
| val | [`plotarc`](../sig/PARI_PLOT.md#val-plotarc) | `canvas * int * real * real * real * real * bool -> canvas` |
| val | [`plotbox`](../sig/PARI_PLOT.md#val-plotbox) | `canvas * int * real * real * bool -> canvas` |
| val | [`plotclip`](../sig/PARI_PLOT.md#val-plotclip) | `canvas * int -> canvas` |
| val | [`plotcolor`](../sig/PARI_PLOT.md#val-plotcolor) | `canvas * int * int -> canvas` |
| val | [`plotcopy`](../sig/PARI_PLOT.md#val-plotcopy) | `canvas * int * int * real * real * int -> canvas` |
| val | [`plotcursor`](../sig/PARI_PLOT.md#val-plotcursor) | `canvas * int -> real * real` |
| val | [`plotdraw`](../sig/PARI_PLOT.md#val-plotdraw) | `canvas * (int * real * real) list * int -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`plotexport`](../sig/PARI_PLOT.md#val-plotexport) | `format * canvas * (int * real * real) list * int -> Word8Vector.vector` |
| val | [`ploth`](../sig/PARI_PLOT.md#val-ploth) | `{bitPrec : int, budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataCfg : {budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option}, extraPrimes : IntInf.int list, factorProven : bool, rng : Random.gen, seriesPrec : int, varOrder : string list} -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real} * {xmax : real, xmin : real, ymax : real, ymin : real}` |
| val | [`plothexport`](../sig/PARI_PLOT.md#val-plothexport) | `{bitPrec : int, budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataCfg : {budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option}, extraPrimes : IntInf.int list, factorProven : bool, rng : Random.gen, seriesPrec : int, varOrder : string list} -> format * (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> Word8Vector.vector` |
| val | [`plothraw`](../sig/PARI_PLOT.md#val-plothraw) | `{bitPrec : int, budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataCfg : {budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option}, extraPrimes : IntInf.int list, factorProven : bool, rng : Random.gen, seriesPrec : int, varOrder : string list} -> PariGen.gen * PariGen.gen * int -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`plothrawexport`](../sig/PARI_PLOT.md#val-plothrawexport) | `{bitPrec : int, budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataCfg : {budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option}, extraPrimes : IntInf.int list, factorProven : bool, rng : Random.gen, seriesPrec : int, varOrder : string list} -> format * PariGen.gen * PariGen.gen * int -> Word8Vector.vector` |
| val | [`plothsizes`](../sig/PARI_PLOT.md#val-plothsizes) | `unit -> {dpi : int, fheight : int, fwidth : int, height : int, hunit : int, vunit : int, width : int}` |
| val | [`plotinit`](../sig/PARI_PLOT.md#val-plotinit) | `canvas * int * int option * int option * int -> canvas` |
| val | [`plotkill`](../sig/PARI_PLOT.md#val-plotkill) | `canvas * int -> canvas` |
| val | [`plotlines`](../sig/PARI_PLOT.md#val-plotlines) | `canvas * int * real vector * real vector * bool -> canvas` |
| val | [`plotlinetype`](../sig/PARI_PLOT.md#val-plotlinetype) | `canvas * int * int -> canvas` |
| val | [`plotmove`](../sig/PARI_PLOT.md#val-plotmove) | `canvas * int * real * real -> canvas` |
| val | [`plotpoints`](../sig/PARI_PLOT.md#val-plotpoints) | `canvas * int * real vector * real vector -> canvas` |
| val | [`plotpointsize`](../sig/PARI_PLOT.md#val-plotpointsize) | `canvas * int * real -> canvas` |
| val | [`plotpointtype`](../sig/PARI_PLOT.md#val-plotpointtype) | `canvas * int * int -> canvas` |
| val | [`plotrbox`](../sig/PARI_PLOT.md#val-plotrbox) | `canvas * int * real * real * bool -> canvas` |
| val | [`plotrecth`](../sig/PARI_PLOT.md#val-plotrecth) | `{bitPrec : int, budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataCfg : {budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option}, extraPrimes : IntInf.int list, factorProven : bool, rng : Random.gen, seriesPrec : int, varOrder : string list} -> canvas * int * (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> canvas * {xmax : real, xmin : real, ymax : real, ymin : real}` |
| val | [`plotrecthraw`](../sig/PARI_PLOT.md#val-plotrecthraw) | `{bitPrec : int, budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataCfg : {budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option}, extraPrimes : IntInf.int list, factorProven : bool, rng : Random.gen, seriesPrec : int, varOrder : string list} -> canvas * int * PariGen.gen * int -> canvas` |
| val | [`plotrline`](../sig/PARI_PLOT.md#val-plotrline) | `canvas * int * real * real -> canvas` |
| val | [`plotrmove`](../sig/PARI_PLOT.md#val-plotrmove) | `canvas * int * real * real -> canvas` |
| val | [`plotrpoint`](../sig/PARI_PLOT.md#val-plotrpoint) | `canvas * int * real * real -> canvas` |
| val | [`plotscale`](../sig/PARI_PLOT.md#val-plotscale) | `canvas * int * real * real * real * real -> canvas` |
| val | [`plotstring`](../sig/PARI_PLOT.md#val-plotstring) | `canvas * int * string * int -> canvas` |
| val | [`psdraw`](../sig/PARI_PLOT.md#val-psdraw) | `canvas * (int * real * real) list * int -> string` |
| val | [`psploth`](../sig/PARI_PLOT.md#val-psploth) | `{bitPrec : int, budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataCfg : {budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option}, extraPrimes : IntInf.int list, factorProven : bool, rng : Random.gen, seriesPrec : int, varOrder : string list} -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> string` |
| val | [`psplothraw`](../sig/PARI_PLOT.md#val-psplothraw) | `{bitPrec : int, budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataCfg : {budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option}, extraPrimes : IntInf.int list, factorProven : bool, rng : Random.gen, seriesPrec : int, varOrder : string list} -> PariGen.gen * PariGen.gen * int -> string` |

---

<sub>Generated by runedoc from lib/compat/pari/plot/pari\_plot.sml; do not edit.</sub>
