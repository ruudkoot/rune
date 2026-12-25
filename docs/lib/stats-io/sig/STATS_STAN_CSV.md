# signature STATS_STAN_CSV

[Statistical model persistence and Bayesian interchange](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **STATS_STAN_CSV**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/stats/io/stats\_stan\_csv\_sig.sml](../../../../lib/stats/io/stats_stan_csv_sig.sml) |

## Synopsis

```sml
signature STATS_STAN_CSV
structure StatsStanCsv :> STATS_STAN_CSV
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsStanCsv`](../str/StatsStanCsv.md) | Constant-memory streaming CmdStan-compatible CSV draws codec preserving `#` adaptation metadata comments, sampler diagnostics (`lp__`, `accept_stat__`, `stepsize__`, `treedepth__`, `n_leapfrog__`, `divergent__`, `energy__`), and multi-dimensional `param.1.2` parameter tensors. | [lib/stats/io/stats\_stan\_csv.sml](../../../../lib/stats/io/stats_stan_csv.sml) |

Constant-memory streaming CmdStan-compatible CSV draws codec preserving `#`
adaptation metadata comments, sampler diagnostics (`lp__`, `accept_stat__`,
`stepsize__`, `treedepth__`, `n_leapfrog__`, `divergent__`, `energy__`), and
multi-dimensional `param.1.2` parameter tensors.

External equivalents: CmdStan, R posterior `read_cmdstan_csv`, and ArviZ
`from_cmdstan`.

## Interface

<pre>
signature STATS_STAN_CSV =
sig
  type <a href="#type-stan_csv">stan_csv</a> = {
    <a href="#fld-stan_csv.comments">comments</a> : string list list,
    <a href="#fld-stan_csv.paramnames">paramNames</a> : string list,
    <a href="#fld-stan_csv.nleapfrog">nLeapfrog</a> : Tensor.i64 option,
    <a href="#fld-stan_csv.stepsizes">stepSizes</a> : Tensor.f64 option,
    <a href="#fld-stan_csv.idata">idata</a> : Mcmc.inference_data
  }
  val <a href="#val-readsource">readSource</a> : StatsLimits.t -&gt; ByteSource.source -&gt; stan_csv
  val <a href="#val-readsources">readSources</a> : StatsLimits.t -&gt; ByteSource.source list -&gt; stan_csv
  val <a href="#val-readfile">readFile</a> : StatsLimits.t -&gt; string -&gt; stan_csv
  val <a href="#val-readfiles">readFiles</a> : StatsLimits.t -&gt; string list -&gt; stan_csv
  val <a href="#val-writechainsink">writeChainSink</a> : {<a href="#fld-writechainsink.comments">comments</a> : string list, <a href="#fld-writechainsink.chain">chain</a> : int} -&gt; ByteSink.sink * Mcmc.inference_data -&gt; unit
  val <a href="#val-writesink">writeSink</a> : {<a href="#fld-writesink.comments">comments</a> : string list} -&gt; ByteSink.sink * Mcmc.inference_data -&gt; unit
  val <a href="#val-writefile">writeFile</a> : {<a href="#fld-writefile.comments">comments</a> : string list} -&gt; string * Mcmc.inference_data -&gt; unit
  val <a href="#val-writefiles">writeFiles</a> : {<a href="#fld-writefiles.comments">comments</a> : string list} -&gt; string list * Mcmc.inference_data -&gt; unit
  val <a href="#val-writestancsvfile">writeStanCsvFile</a> : string * stan_csv -&gt; unit
  val <a href="#val-writestancsvfiles">writeStanCsvFiles</a> : string list * stan_csv -&gt; unit
end
</pre>

### <a name="type-stan_csv"></a>`stan_csv`

```sml
type stan_csv = {
  comments : string list list,
  paramNames : string list,
  nLeapfrog : Tensor.i64 option,
  stepSizes : Tensor.f64 option,
  idata : Mcmc.inference_data
}
```

Parsed CmdStan CSV draws and metadata across one or more chains.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stan_csv.comments"></a>`comments` | `string list list` |  |
| <a name="fld-stan_csv.paramnames"></a>`paramNames` | `string list` |  |
| <a name="fld-stan_csv.nleapfrog"></a>`nLeapfrog` | `Tensor.i64 option` |  |
| <a name="fld-stan_csv.stepsizes"></a>`stepSizes` | `Tensor.f64 option` |  |
| <a name="fld-stan_csv.idata"></a>`idata` | `Mcmc.inference_data` |  |

### <a name="val-readsource"></a>`readSource`

```sml
val readSource : StatsLimits.t -> ByteSource.source -> stan_csv
```

`readSource lim src` streams a single-chain CmdStan CSV from `src` directly into unboxed [`RealArray`](../../basis/str/RealArray.md) column buffers.

Enforces `lim` (`maxBytes`, `maxFeatures`, `maxDraws`, `maxChains`) during
streaming and rejects non-finite draws without buffering lines or rows.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid syntax, non-finite draws, empty data, or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on read error.

**Example** `let val csv = "# model = demo\nlp__,accept_stat__,mu\n-1.0,0.9,1.5\n-1.2,0.8,1.7\n" val src = ByteSource.fromBytes (Byte.stringToBytes csv) val res = readSource StatsLimits.default src in #nChains (#idata res) = 1 andalso #nDraws (#idata res) = 2 end`

### <a name="val-readsources"></a>`readSources`

```sml
val readSources : StatsLimits.t -> ByteSource.source list -> stan_csv
```

`readSources lim srcs` streams multi-chain CmdStan CSV draws from `srcs` into `[nChains, nDraws, ...]` tensors.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty sources, header/draw-count mismatch across chains, non-finite draws, or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on read error.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : StatsLimits.t -> string -> stan_csv
```

`readFile lim path` streams a single-chain CmdStan CSV file at `path` under `lim`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid or oversized data, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

### <a name="val-readfiles"></a>`readFiles`

```sml
val readFiles : StatsLimits.t -> string list -> stan_csv
```

`readFiles lim paths` streams multi-chain CmdStan CSV files at `paths` under `lim`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid, mismatched, or oversized data, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if a file cannot be opened.

### <a name="val-writechainsink"></a>`writeChainSink`

```sml
val writeChainSink : {comments : string list, chain : int} -> ByteSink.sink * Mcmc.inference_data -> unit
```

`writeChainSink opts (sink, idata)` streams chain `#chain opts` of `idata` in CmdStan CSV format to `sink`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on out-of-range chain index, non-finite values, or invalid `idata` shapes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writechainsink.comments"></a>`comments` | `string list` |  |
| <a name="fld-writechainsink.chain"></a>`chain` | `int` |  |

### <a name="val-writesink"></a>`writeSink`

```sml
val writeSink : {comments : string list} -> ByteSink.sink * Mcmc.inference_data -> unit
```

`writeSink opts (sink, idata)` streams single-chain `idata` (`nChains = 1`) in CmdStan CSV format to `sink`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `nChains <> 1`, values are non-finite, or `idata` shapes are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesink.comments"></a>`comments` | `string list` |  |

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : {comments : string list} -> string * Mcmc.inference_data -> unit
```

`writeFile opts (path, idata)` atomically writes single-chain `idata` (`nChains = 1`) in CmdStan CSV format to `path`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `nChains <> 1` or values are non-finite, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writefile.comments"></a>`comments` | `string list` |  |

### <a name="val-writefiles"></a>`writeFiles`

```sml
val writeFiles : {comments : string list} -> string list * Mcmc.inference_data -> unit
```

`writeFiles opts (paths, idata)` atomically writes one CmdStan CSV file per chain of `idata` to `paths`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `List.length paths <> #nChains idata` or values are non-finite, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on write failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writefiles.comments"></a>`comments` | `string list` |  |

### <a name="val-writestancsvfile"></a>`writeStanCsvFile`

```sml
val writeStanCsvFile : string * stan_csv -> unit
```

`writeStanCsvFile (path, csv)` atomically writes single-chain `csv` preserving its `#` comments and `nLeapfrog`/`stepSizes`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `nChains <> 1` or values are non-finite, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on write failure.

### <a name="val-writestancsvfiles"></a>`writeStanCsvFiles`

```sml
val writeStanCsvFiles : string list * stan_csv -> unit
```

`writeStanCsvFiles (paths, csv)` atomically writes multi-chain `csv` preserving per-chain `#` comments.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `List.length paths <> #nChains (#idata csv)` or values are non-finite, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on write failure.

---

<sub>Generated by runedoc from lib/stats/io/stats\_stan\_csv\_sig.sml; do not edit.</sub>
