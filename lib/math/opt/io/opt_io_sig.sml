(* Bounded plain and Gzip-compressed file readers and atomic writers for MPS,
   QPS, SDPA, and compact binary optimization model snapshots, delegating all
   parsing and serialization strictly to `OptCodec`.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E04` (`e04sa`/`e04sb` file I/O);
   Netlib `.mps.gz`, Maros-Meszaros `.qps.gz`, SDPA `.dat-s.gz` loaders.

   See also: `OPT_CODEC`, `OPT_MODEL`, `OPT_LIMITS`, `OPT_ERROR` *)
signature OPT_IO =
sig
  (* `readMps lim path` reads a plain or `.gz`-compressed MPS file capped by `#maxBytes lim` into an `OptModel`.

     Raises: `IO.Io` on file read errors (also raises OptError.Error on limit, codec, or non-finite failures). *)
  val readMps : OptLimits.t -> string -> OptModel.t

  (* `writeMps {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed MPS to `path`.

     Raises: `IO.Io` on file write errors (also raises OptError.Error on unsupported model classes). *)
  val writeMps : {compress : bool} -> string * OptModel.t -> unit

  (* `readQps lim path` reads a plain or `.gz`-compressed QPS file capped by `#maxBytes lim` into an `OptModel`.

     Raises: `IO.Io` on file read errors (also raises OptError.Error on limit, codec, or non-finite failures). *)
  val readQps : OptLimits.t -> string -> OptModel.t

  (* `writeQps {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed QPS to `path`.

     Raises: `IO.Io` on file write errors (also raises OptError.Error on unsupported model classes). *)
  val writeQps : {compress : bool} -> string * OptModel.t -> unit

  (* `readSdpa lim path` reads a plain or `.gz`-compressed SDPA sparse file capped by `#maxBytes lim`.

     Raises: `IO.Io` on file read errors (also raises OptError.Error on limit, codec, or non-finite failures). *)
  val readSdpa : OptLimits.t -> string -> OptSdp.problem

  (* `writeSdpa {compress} (path, prob)` atomically writes `prob` as plain or Gzip-compressed SDPA text to `path`.

     Raises: `IO.Io` on file write errors. *)
  val writeSdpa : {compress : bool} -> string * OptSdp.problem -> unit

  (* `readBinary lim path` reads a plain or `.gz`-compressed binary model snapshot capped by `#maxBytes lim`.

     Raises: `IO.Io` on file read errors (also raises OptError.Error on limit, codec, or non-finite failures). *)
  val readBinary : OptLimits.t -> string -> OptModel.t

  (* `writeBinary {compress} (path, model)` atomically writes `model` as a plain or Gzip-compressed binary snapshot.

     Raises: `IO.Io` on file write errors (also raises OptError.Error if `model` contains nonlinear closures). *)
  val writeBinary : {compress : bool} -> string * OptModel.t -> unit

  (* `readAuto lim path` dispatches by extension (`.mps`, `.qps`, `.dat-s`, `.sdpa`, `.ropt`, optional `.gz`) into an `OptModel`.

     Raises: `IO.Io` on file read errors (also raises OptError.Error on unknown extensions, limits, or codec failures). *)
  val readAuto : OptLimits.t -> string -> OptModel.t
end
