(* Bounded plain and Gzip-compressed file I/O for CP-SAT Protobuf payloads.

   Reads and atomically writes `.pb` and `.pb.gz` CpModelProto and
   CpSolverResponse files while enforcing `maxBytes` caps on both compressed
   file size and decompressed byte output.

   Area: Numerical computing and statistics

   Equivalents: `OptIo`; Google OR-Tools `ReadFileToProto` / `WriteProtoToFile`.

   See also: `CPSAT_PROTO` *)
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
end
