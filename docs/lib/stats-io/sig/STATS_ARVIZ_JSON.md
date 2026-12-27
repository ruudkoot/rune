# signature STATS_ARVIZ_JSON

[Statistical model persistence and Bayesian interchange](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_ARVIZ_JSON**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/stats/io/stats\_arviz\_json\_sig.sml](../../../../lib/stats/io/stats_arviz_json_sig.sml) |

## Synopsis

```sml
signature STATS_ARVIZ_JSON
structure StatsArvizJson :> STATS_ARVIZ_JSON
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsArvizJson`](../str/StatsArvizJson.md) | ArviZ-compatible `InferenceData` JSON and `.npz` archive interchange over `lib/json` and `lib/tensor/io` with pre-allocation `StatsLimits.t` enforcement (`maxJsonDepth`, `maxChains`, `maxDraws`, `maxBytes`). | [lib/stats/io/stats\_arviz\_json.sml](../../../../lib/stats/io/stats_arviz_json.sml) |

ArviZ-compatible `InferenceData` JSON and `.npz` archive interchange over
`lib/json` and `lib/tensor/io` with pre-allocation [`StatsLimits.t`](../../stats-core/sig/STATS_LIMITS.md#type-t)
enforcement (`maxJsonDepth`, `maxChains`, `maxDraws`, `maxBytes`).

**Equivalents** Python ArviZ `InferenceData` JSON and NetCDF/NPZ
archive interchange.

## Interface

<pre>
signature STATS_ARVIZ_JSON =
sig
  val <a href="#val-encode">encode</a> : Mcmc.inference_data -&gt; string
  val <a href="#val-encodepretty">encodePretty</a> : Mcmc.inference_data -&gt; string
  val <a href="#val-decode">decode</a> : StatsLimits.t -&gt; string -&gt; Mcmc.inference_data
  val <a href="#val-readfile">readFile</a> : StatsLimits.t -&gt; string -&gt; Mcmc.inference_data
  val <a href="#val-writefile">writeFile</a> : string * Mcmc.inference_data -&gt; unit
  val <a href="#val-encodenpz">encodeNpz</a> : {<a href="#fld-encodenpz.compress">compress</a> : bool} -&gt; Mcmc.inference_data -&gt; {
    json : string,
    npz : Word8Vector.vector
  }
  val <a href="#val-decodenpz">decodeNpz</a> : StatsLimits.t -&gt; {
    <a href="#fld-decodenpz.json">json</a> : string,
    <a href="#fld-decodenpz.npz">npz</a> : Word8Vector.vector
  } -&gt; Mcmc.inference_data
  val <a href="#val-readnpzfiles">readNpzFiles</a> : StatsLimits.t -&gt; {
    <a href="#fld-readnpzfiles.jsonpath">jsonPath</a> : string,
    <a href="#fld-readnpzfiles.npzpath">npzPath</a> : string
  } -&gt; Mcmc.inference_data
  val <a href="#val-writenpzfiles">writeNpzFiles</a> : {<a href="#fld-writenpzfiles.compress">compress</a> : bool} -&gt; {
    jsonPath : string,
    npzPath : string
  } * Mcmc.inference_data -&gt; unit
  val <a href="#val-encodearchive">encodeArchive</a> : {<a href="#fld-encodearchive.compress">compress</a> : bool} -&gt; Mcmc.inference_data -&gt; Word8Vector.vector
  val <a href="#val-decodearchive">decodeArchive</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; Mcmc.inference_data
  val <a href="#val-readarchivefile">readArchiveFile</a> : StatsLimits.t -&gt; string -&gt; Mcmc.inference_data
  val <a href="#val-writearchivefile">writeArchiveFile</a> : {<a href="#fld-writearchivefile.compress">compress</a> : bool} -&gt; string * Mcmc.inference_data -&gt; unit
end
</pre>

### <a name="val-encode"></a>`encode`

```sml
val encode : Mcmc.inference_data -> string
```

`encode idata` serializes `idata` as compact ArviZ-compatible `InferenceData` JSON.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values, invalid shapes, or serialization failure.

**Example** `let val idata = {nChains = 1, nDraws = 2, posterior = [("mu", Tensor.fromList TensorDtype.f64 ([1, 2], [1.0, 2.0]))], logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE} val back = decode StatsLimits.default (encode idata) in #nChains back = 1 andalso #nDraws back = 2 end`

### <a name="val-encodepretty"></a>`encodePretty`

```sml
val encodePretty : Mcmc.inference_data -> string
```

`encodePretty idata` serializes `idata` as indented human-readable ArviZ JSON.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values, invalid shapes, or serialization failure.

### <a name="val-decode"></a>`decode`

```sml
val decode : StatsLimits.t -> string -> Mcmc.inference_data
```

`decode lim json` parses ArviZ-compatible `InferenceData` JSON `json` under `lim`.

Enforces `maxBytes`, `maxJsonDepth`, `maxChains`, `maxDraws`, and `maxFeatures`
before allocating tensor storage and rejects non-finite numeric entries.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on malformed JSON, exceeded limits, non-finite values, or shape mismatch.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : StatsLimits.t -> string -> Mcmc.inference_data
```

`readFile lim path` reads and decodes an ArviZ JSON file at `path` under `lim`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid or oversized input, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * Mcmc.inference_data -> unit
```

`writeFile (path, idata)` atomically encodes and writes `idata` as ArviZ JSON to `path`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on serialization failure, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

### <a name="val-encodenpz"></a>`encodeNpz`

```sml
val encodeNpz : {compress : bool} -> Mcmc.inference_data -> {
  json : string,
  npz : Word8Vector.vector
}
```

`encodeNpz opts idata` serializes `idata` into paired ArviZ JSON metadata and a `.npz` tensor archive.

Uses Deflate compression in `.npz` when `#compress opts` is `true` and Store otherwise.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values, invalid shapes, or encoding failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodenpz.compress"></a>`compress` | `bool` |  |

### <a name="val-decodenpz"></a>`decodeNpz`

```sml
val decodeNpz : StatsLimits.t -> {
  json : string,
  npz : Word8Vector.vector
} -> Mcmc.inference_data
```

`decodeNpz lim bundle` decodes paired ArviZ JSON metadata and `.npz` bytes under `lim`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, ZIP/JSON bombs, exceeded limits, or non-finite tensors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodenpz.json"></a>`json` | `string` |  |
| <a name="fld-decodenpz.npz"></a>`npz` | `Word8Vector.vector` |  |

### <a name="val-readnpzfiles"></a>`readNpzFiles`

```sml
val readNpzFiles : StatsLimits.t -> {
  jsonPath : string,
  npzPath : string
} -> Mcmc.inference_data
```

`readNpzFiles lim paths` reads and decodes paired `{jsonPath, npzPath}` files under `lim`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid or oversized inputs, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if either file cannot be opened.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readnpzfiles.jsonpath"></a>`jsonPath` | `string` |  |
| <a name="fld-readnpzfiles.npzpath"></a>`npzPath` | `string` |  |

### <a name="val-writenpzfiles"></a>`writeNpzFiles`

```sml
val writeNpzFiles : {compress : bool} -> {
  jsonPath : string,
  npzPath : string
} * Mcmc.inference_data -> unit
```

`writeNpzFiles opts (paths, idata)` atomically writes paired ArviZ JSON and `.npz` archive files.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on serialization failure, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if either file cannot be written.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writenpzfiles.compress"></a>`compress` | `bool` |  |

### <a name="val-encodearchive"></a>`encodeArchive`

```sml
val encodeArchive : {compress : bool} -> Mcmc.inference_data -> Word8Vector.vector
```

`encodeArchive opts idata` serializes `idata` into a self-contained `.npz` archive with embedded ArviZ metadata.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values, invalid shapes, or encoding failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodearchive.compress"></a>`compress` | `bool` |  |

### <a name="val-decodearchive"></a>`decodeArchive`

```sml
val decodeArchive : StatsLimits.t -> Word8Vector.vector -> Mcmc.inference_data
```

`decodeArchive lim bytes` decodes a self-contained `.npz` `InferenceData` archive under `lim`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, ZIP/shape bombs, exceeded limits, or non-finite tensors.

### <a name="val-readarchivefile"></a>`readArchiveFile`

```sml
val readArchiveFile : StatsLimits.t -> string -> Mcmc.inference_data
```

`readArchiveFile lim path` reads and decodes a `.npz` `InferenceData` archive from `path` under `lim`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid or oversized input, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

### <a name="val-writearchivefile"></a>`writeArchiveFile`

```sml
val writeArchiveFile : {compress : bool} -> string * Mcmc.inference_data -> unit
```

`writeArchiveFile opts (path, idata)` atomically writes a self-contained `.npz` `InferenceData` archive to `path`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on serialization failure, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writearchivefile.compress"></a>`compress` | `bool` |  |

---

<sub>Generated by runedoc from lib/stats/io/stats\_arviz\_json\_sig.sml; do not edit.</sub>
