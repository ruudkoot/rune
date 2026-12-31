(* Bounded plain and Gzip-compressed file readers and atomic writers for MPS,
   QPS, CPLEX `.lp`/`.sol`, SDPA, binary snapshots, `MPModelProto`, and MathOpt.

   Enforces `#maxBytes` limits on both compressed and decompressed payloads,
   delegating all parsing and serialization strictly to `OptCodec` and
   `OptProto`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools `lp_parser`/`sol_reader`/`MPModelProto`/MathOpt
   `ModelProto`/`SolveResultProto` file I/O; NAG Mark 31.1 `E04`
   (`e04sa`/`e04sb`); Netlib `.mps.gz`, Maros-Meszaros `.qps.gz`, CPLEX
   `.lp.gz`, SDPA `.dat-s.gz` loaders.

   See also: `OPT_CODEC`, `OPT_PROTO`, `OPT_MODEL`, `OPT_LIMITS`, `OPT_ERROR` *)
signature OPT_IO =
sig
  (* `readMps lim path` reads a plain or `.gz`-compressed MPS file capped by `#maxBytes lim` into an `OptModel.t`.

     Raises: `IO.Io` on file read errors.

     Raises: `OptError.Error` on limit, codec, or non-finite failures. *)
  val readMps : OptLimits.t -> string -> OptModel.t

  (* `writeMps {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed MPS to `path`.

     Raises: `IO.Io` on file write errors.

     Raises: `OptError.Error` on unsupported model classes. *)
  val writeMps : {compress : bool} -> string * OptModel.t -> unit

  (* `readQps lim path` reads a plain or `.gz`-compressed QPS file capped by `#maxBytes lim` into an `OptModel.t`.

     Raises: `IO.Io` on file read errors.

     Raises: `OptError.Error` on limit, codec, or non-finite failures. *)
  val readQps : OptLimits.t -> string -> OptModel.t

  (* `writeQps {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed QPS to `path`.

     Raises: `IO.Io` on file write errors.

     Raises: `OptError.Error` on unsupported model classes. *)
  val writeQps : {compress : bool} -> string * OptModel.t -> unit

  (* `readLp lim path` reads a plain or `.gz`-compressed CPLEX `.lp` file capped by `#maxBytes lim` into `OptModel.t`.

     Raises: `IO.Io` on file read errors.

     Raises: `OptError.Error` on limit, codec, or non-finite failures. *)
  val readLp : OptLimits.t -> string -> OptModel.t

  (* `writeLp {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed CPLEX `.lp` text to `path`.

     Raises: `IO.Io` on file write errors.

     Raises: `OptError.Error` on unsupported model classes. *)
  val writeLp : {compress : bool} -> string * OptModel.t -> unit

  (* `readSol lim path` reads a plain or `.gz`-compressed `.sol` primal assignment file capped by `#maxBytes lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `OptError.Error` on limit, codec, or non-finite failures. *)
  val readSol : OptLimits.t -> string -> {objVal : real option, values : (string * real) list}

  (* `writeSol {compress} (path, sol)` atomically writes a `.sol` primal assignment as plain or Gzip text to `path`.

     Raises: `IO.Io` on file write errors.

     Raises: `OptError.Error` if `sol` contains non-finite values. *)
  val writeSol : {compress : bool} -> string * {objVal : real option, values : (string * real) list} -> unit

  (* `readMpModelProto lim path` reads a plain or `.gz`-compressed binary `MPModelProto` file capped by `#maxBytes lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `OptError.Error` on limit, codec, invalid model, or non-finite failures. *)
  val readMpModelProto : OptLimits.t -> string -> OptModel.t

  (* `writeMpModelProto {compress} (path, model)` atomically writes `model` as a plain or Gzip binary `MPModelProto`.

     Raises: `IO.Io` on file write errors.

     Raises: `OptError.Error` on unsupported model classes or non-finite entries. *)
  val writeMpModelProto : {compress : bool} -> string * OptModel.t -> unit

  (* `readMathOptModelProto lim path` reads a plain or Gzip MathOpt `ModelProto` file capped by `#maxBytes lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `OptError.Error` on limit, codec, invalid model, unsupported class, or non-finite failures. *)
  val readMathOptModelProto : OptLimits.t -> string -> OptModel.t

  (* `writeMathOptModelProto {compress} (path, model)` atomically writes `model` as plain or Gzip MathOpt `ModelProto`.

     Raises: `IO.Io` on file write errors.

     Raises: `OptError.Error` on unsupported model classes or non-finite entries. *)
  val writeMathOptModelProto : {compress : bool} -> string * OptModel.t -> unit

  (* `readMathOptResultProto lim path` reads a plain or Gzip MathOpt `SolveResultProto` file capped by `#maxBytes lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `OptError.Error` on limit, codec, or non-finite failures. *)
  val readMathOptResultProto : OptLimits.t -> string -> OptProto.mathopt_result

  (* `writeMathOptResultProto {compress} (path, res)` atomically writes `res` as plain or Gzip MathOpt `SolveResultProto`.

     Raises: `IO.Io` on file write errors.

     Raises: `OptError.Error` on invalid or non-finite entries. *)
  val writeMathOptResultProto : {compress : bool} -> string * OptProto.mathopt_result -> unit

  (* `readSdpa lim path` reads a plain or `.gz`-compressed SDPA sparse file capped by `#maxBytes lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `OptError.Error` on limit, codec, or non-finite failures. *)
  val readSdpa : OptLimits.t -> string -> OptSdp.problem

  (* `writeSdpa {compress} (path, prob)` atomically writes `prob` as plain or Gzip-compressed SDPA text to `path`.

     Raises: `IO.Io` on file write errors. *)
  val writeSdpa : {compress : bool} -> string * OptSdp.problem -> unit

  (* `readBinary lim path` reads a plain or `.gz`-compressed binary model snapshot capped by `#maxBytes lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `OptError.Error` on limit, codec, or non-finite failures. *)
  val readBinary : OptLimits.t -> string -> OptModel.t

  (* `writeBinary {compress} (path, model)` atomically writes `model` as a plain or Gzip-compressed binary snapshot.

     Raises: `IO.Io` on file write errors.

     Raises: `OptError.Error` if `model` contains nonlinear closures. *)
  val writeBinary : {compress : bool} -> string * OptModel.t -> unit

  (* `readAuto lim path` dispatches by extension (`.mps`, `.qps`, `.lp`, `.pb`, `.dat-s`, `.sdpa`, `.ropt`, `.gz`).

     Raises: `IO.Io` on file read errors.

     Raises: `OptError.Error` on unknown extensions, limits, or codec failures. *)
  val readAuto : OptLimits.t -> string -> OptModel.t
end
