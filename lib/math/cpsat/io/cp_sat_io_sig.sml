(* Bounded plain and Gzip-compressed file I/O for CP-SAT, BOP, and FlatZinc.

   Reads and atomically writes plain or `.gz`-compressed CpModelProto,
   CpSolverResponse, LinearBooleanProblem, and FlatZinc 2.0 files while
   enforcing `maxBytes` caps on both compressed and decompressed byte lengths.

   Area: Numerical computing and statistics

   Equivalents: `OptIo`; Google OR-Tools `ReadFileToProto` / `WriteProtoToFile`
   and `ParseFlatzincFile`.

   See also: `CPSAT_PROTO`, `BOP`, `FLATZINC` *)
signature CPSAT_IO =
sig
  (* `readModelProto lim path` reads a plain or `.gz`-compressed CpModelProto file capped by `lim`.

     Raises: `IO.Io` on file read errors (also raises CpSatError.Error on limit or codec failures). *)
  val readModelProto : CpSatLimits.t -> string -> CpModel.t

  (* `writeModelProto {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed CpModelProto.

     Raises: `IO.Io` on file write errors (also raises CpSatError.Error on 64-bit wire overflow). *)
  val writeModelProto : {compress : bool} -> string * CpModel.t -> unit

  (* `readResponseProto lim path` reads a plain or `.gz`-compressed CpSolverResponse file capped by `lim`.

     Raises: `IO.Io` on file read errors (also raises CpSatError.Error on limit or codec failures). *)
  val readResponseProto : CpSatLimits.t -> string -> CpSolver.response

  (* `writeResponseProto {compress} (path, resp)` atomically writes `resp` as plain or Gzip-compressed CpSolverResponse.

     Raises: `IO.Io` on file write errors (also raises CpSatError.Error on 64-bit wire overflow). *)
  val writeResponseProto : {compress : bool} -> string * CpSolver.response -> unit

  (* `readFlatZinc lim path` reads and parses a plain or `.gz`-compressed FlatZinc 2.0 file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CpSatError.Error` on syntax, gzip, or resource limit failures. *)
  val readFlatZinc : CpSatLimits.t -> string -> FlatZinc.model

  (* `readBooleanProblem lim path` reads a plain or `.gz`-compressed LinearBooleanProblem file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CpSatError.Error` on codec, gzip, or resource limit failures. *)
  val readBooleanProblem : CpSatLimits.t -> string -> Bop.problem

  (* `writeBooleanProblem {compress} (path, prob)` atomically writes `prob` as plain or Gzip-compressed LinearBooleanProblem.

     Raises: `IO.Io` on file write errors.

     Raises: `CpSatError.Error` on 64-bit or 32-bit wire overflow. *)
  val writeBooleanProblem : {compress : bool} -> string * Bop.problem -> unit
end
