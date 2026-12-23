(* Constant-memory streaming CmdStan-compatible CSV draws codec preserving `#`
   adaptation metadata comments, sampler diagnostics (`lp__`, `accept_stat__`,
   `stepsize__`, `treedepth__`, `n_leapfrog__`, `divergent__`, `energy__`), and
   multi-dimensional `param.1.2` parameter tensors.

   External equivalents: CmdStan, R posterior `read_cmdstan_csv`, and ArviZ
   `from_cmdstan`.

   Area: Mathematics, time, and finance *)
signature STATS_STAN_CSV =
sig
  (* Parsed CmdStan CSV draws and metadata across one or more chains. *)
  type stan_csv = {
    comments : string list list,
    paramNames : string list,
    nLeapfrog : Tensor.i64 option,
    stepSizes : Tensor.f64 option,
    idata : Mcmc.inference_data
  }

  (* `readSource lim src` streams a single-chain CmdStan CSV from `src` directly into unboxed `RealArray` column buffers.

     Enforces `lim` (`maxBytes`, `maxFeatures`, `maxDraws`, `maxChains`) during
     streaming and rejects non-finite draws without buffering lines or rows.

     Raises: `StatsError.Error` on invalid syntax, non-finite draws, empty data, or exceeded limits, or `IO.Io` on read error.

     Example: `let val csv = "# model = demo\nlp__,accept_stat__,mu\n-1.0,0.9,1.5\n-1.2,0.8,1.7\n" val src = ByteSource.fromBytes (Byte.stringToBytes csv) val res = readSource StatsError.defaultLimits src in #nChains (#idata res) = 1 andalso #nDraws (#idata res) = 2 end` *)
  val readSource : StatsError.limits -> ByteSource.source -> stan_csv

  (* `readSources lim srcs` streams multi-chain CmdStan CSV draws from `srcs` into `[nChains, nDraws, ...]` tensors.

     Raises: `StatsError.Error` on empty sources, header/draw-count mismatch across chains, non-finite draws, or exceeded limits, or `IO.Io` on read error. *)
  val readSources : StatsError.limits -> ByteSource.source list -> stan_csv

  (* `readFile lim path` streams a single-chain CmdStan CSV file at `path` under `lim`.

     Raises: `StatsError.Error` on invalid or oversized data, or `IO.Io` if `path` cannot be opened. *)
  val readFile : StatsError.limits -> string -> stan_csv

  (* `readFiles lim paths` streams multi-chain CmdStan CSV files at `paths` under `lim`.

     Raises: `StatsError.Error` on invalid, mismatched, or oversized data, or `IO.Io` if a file cannot be opened. *)
  val readFiles : StatsError.limits -> string list -> stan_csv

  (* `writeChainSink opts (sink, idata)` streams chain `#chain opts` of `idata` in CmdStan CSV format to `sink`.

     Raises: `StatsError.Error` on out-of-range chain index, non-finite values, or invalid `idata` shapes. *)
  val writeChainSink : {comments : string list, chain : int} -> ByteSink.sink * Mcmc.inference_data -> unit

  (* `writeSink opts (sink, idata)` streams single-chain `idata` (`nChains = 1`) in CmdStan CSV format to `sink`.

     Raises: `StatsError.Error` if `nChains <> 1`, values are non-finite, or `idata` shapes are invalid. *)
  val writeSink : {comments : string list} -> ByteSink.sink * Mcmc.inference_data -> unit

  (* `writeFile opts (path, idata)` atomically writes single-chain `idata` (`nChains = 1`) in CmdStan CSV format to `path`.

     Raises: `StatsError.Error` if `nChains <> 1` or values are non-finite, or `IO.Io` if `path` cannot be written. *)
  val writeFile : {comments : string list} -> string * Mcmc.inference_data -> unit

  (* `writeFiles opts (paths, idata)` atomically writes one CmdStan CSV file per chain of `idata` to `paths`.

     Raises: `StatsError.Error` if `List.length paths <> #nChains idata` or values are non-finite, or `IO.Io` on write failure. *)
  val writeFiles : {comments : string list} -> string list * Mcmc.inference_data -> unit

  (* `writeStanCsvFile (path, csv)` atomically writes single-chain `csv` preserving its `#` comments and `nLeapfrog`/`stepSizes`.

     Raises: `StatsError.Error` if `nChains <> 1` or values are non-finite, or `IO.Io` on write failure. *)
  val writeStanCsvFile : string * stan_csv -> unit

  (* `writeStanCsvFiles (paths, csv)` atomically writes multi-chain `csv` preserving per-chain `#` comments.

     Raises: `StatsError.Error` if `List.length paths <> #nChains (#idata csv)` or values are non-finite, or `IO.Io` on write failure. *)
  val writeStanCsvFiles : string list * stan_csv -> unit
end
