(* ArviZ-compatible `InferenceData` JSON and `.npz` archive interchange over
   `lib/json` and `lib/tensor/io` with pre-allocation `StatsError.limits`
   enforcement (`maxJsonDepth`, `maxChains`, `maxDraws`, `maxBytes`).

   External equivalents: Python ArviZ InferenceData JSON and NetCDF/NPZ
   archive interchange.

   Area: Mathematics, time, and finance *)
signature STATS_ARVIZ_JSON =
sig
  (* `encode idata` serializes `idata` as compact ArviZ-compatible `InferenceData` JSON.

     Raises: `StatsError.Error` on non-finite values, invalid shapes, or serialization failure.

     Example: `let val idata = {nChains = 1, nDraws = 2, posterior = [("mu", Tensor.fromList TensorDtype.f64 ([1, 2], [1.0, 2.0]))], logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE} val back = decode StatsError.defaultLimits (encode idata) in #nChains back = 1 andalso #nDraws back = 2 end` *)
  val encode : Mcmc.inference_data -> string

  (* `encodePretty idata` serializes `idata` as indented human-readable ArviZ JSON.

     Raises: `StatsError.Error` on non-finite values, invalid shapes, or serialization failure. *)
  val encodePretty : Mcmc.inference_data -> string

  (* `decode lim json` parses ArviZ-compatible `InferenceData` JSON `json` under `lim`.

     Enforces `maxBytes`, `maxJsonDepth`, `maxChains`, `maxDraws`, and `maxFeatures`
     before allocating tensor storage and rejects non-finite numeric entries.

     Raises: `StatsError.Error` on malformed JSON, exceeded limits, non-finite values, or shape mismatch. *)
  val decode : StatsError.limits -> string -> Mcmc.inference_data

  (* `readFile lim path` reads and decodes an ArviZ JSON file at `path` under `lim`.

     Raises: `StatsError.Error` on invalid or oversized input, or `IO.Io` if `path` cannot be opened. *)
  val readFile : StatsError.limits -> string -> Mcmc.inference_data

  (* `writeFile (path, idata)` atomically encodes and writes `idata` as ArviZ JSON to `path`.

     Raises: `StatsError.Error` on serialization failure, or `IO.Io` if `path` cannot be written. *)
  val writeFile : string * Mcmc.inference_data -> unit

  (* `encodeNpz opts idata` serializes `idata` into paired ArviZ JSON metadata and a `.npz` tensor archive.

     Uses Deflate compression in `.npz` when `#compress opts` is `true` and Store otherwise.

     Raises: `StatsError.Error` on non-finite values, invalid shapes, or encoding failure. *)
  val encodeNpz : {compress : bool} -> Mcmc.inference_data -> {
    json : string,
    npz : Word8Vector.vector
  }

  (* `decodeNpz lim bundle` decodes paired ArviZ JSON metadata and `.npz` bytes under `lim`.

     Raises: `StatsError.Error` on invalid format, ZIP/JSON bombs, exceeded limits, or non-finite tensors. *)
  val decodeNpz : StatsError.limits -> {
    json : string,
    npz : Word8Vector.vector
  } -> Mcmc.inference_data

  (* `readNpzFiles lim paths` reads and decodes paired `{jsonPath, npzPath}` files under `lim`.

     Raises: `StatsError.Error` on invalid or oversized inputs, or `IO.Io` if either file cannot be opened. *)
  val readNpzFiles : StatsError.limits -> {
    jsonPath : string,
    npzPath : string
  } -> Mcmc.inference_data

  (* `writeNpzFiles opts (paths, idata)` atomically writes paired ArviZ JSON and `.npz` archive files.

     Raises: `StatsError.Error` on serialization failure, or `IO.Io` if either file cannot be written. *)
  val writeNpzFiles : {compress : bool} -> {
    jsonPath : string,
    npzPath : string
  } * Mcmc.inference_data -> unit

  (* `encodeArchive opts idata` serializes `idata` into a self-contained `.npz` archive with embedded ArviZ metadata.

     Raises: `StatsError.Error` on non-finite values, invalid shapes, or encoding failure. *)
  val encodeArchive : {compress : bool} -> Mcmc.inference_data -> Word8Vector.vector

  (* `decodeArchive lim bytes` decodes a self-contained `.npz` `InferenceData` archive under `lim`.

     Raises: `StatsError.Error` on invalid format, ZIP/shape bombs, exceeded limits, or non-finite tensors. *)
  val decodeArchive : StatsError.limits -> Word8Vector.vector -> Mcmc.inference_data

  (* `readArchiveFile lim path` reads and decodes a `.npz` `InferenceData` archive from `path` under `lim`.

     Raises: `StatsError.Error` on invalid or oversized input, or `IO.Io` if `path` cannot be opened. *)
  val readArchiveFile : StatsError.limits -> string -> Mcmc.inference_data

  (* `writeArchiveFile opts (path, idata)` atomically writes a self-contained `.npz` `InferenceData` archive to `path`.

     Raises: `StatsError.Error` on serialization failure, or `IO.Io` if `path` cannot be written. *)
  val writeArchiveFile : {compress : bool} -> string * Mcmc.inference_data -> unit
end
