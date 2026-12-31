(* Shallow vendor-isolated Google OR-Tools v10.0 CP-SAT Protobuf facade.

   Delegates binary CpModelProto and CpSolverResponse wire serialization,
   deserialization, and plain/Gzip file export and import strictly to
   `CpSatProto` and `CpSatIo`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `CpModel::ExportToFile`,
   `CpModelProto`, and `CpSolverResponse` Protobuf I/O.

   See also: `CPSAT_PROTO`, `CPSAT_IO`, `ORTOOLS_CP_MODEL`, `ORTOOLS_CP_SOLVER` *)
signature ORTOOLS_CP_PROTO =
sig
  (* `exportToFile {compress} (path, model)` writes `model` as plain or Gzip CpModelProto.

     Raises: `IO.Io` on file write errors.

     Raises: `CpSatError.Error` on 64-bit wire overflow. *)
  val exportToFile : {compress : bool} -> string * OrToolsCpModel.t -> unit

  (* `importFromFile lim path` reads a plain or Gzip CpModelProto file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CpSatError.Error` on codec or resource limit failures. *)
  val importFromFile : CpSatLimits.t -> string -> OrToolsCpModel.t

  (* `encodeModel model` serializes `model` into binary CpModelProto wire bytes.

     Raises: `CpSatError.Error` on wire range overflow. *)
  val encodeModel : OrToolsCpModel.t -> Word8Vector.vector

  (* `decodeModel lim bytes` decodes binary CpModelProto `bytes` enforcing `lim`.

     Raises: `CpSatError.Error` on codec or resource limit failures. *)
  val decodeModel : CpSatLimits.t -> Word8Vector.vector -> OrToolsCpModel.t

  (* `encodeResponse resp` serializes `resp` into binary CpSolverResponse wire bytes.

     Raises: `CpSatError.Error` on wire range overflow. *)
  val encodeResponse : OrToolsCpSolver.response -> Word8Vector.vector

  (* `decodeResponse lim bytes` decodes binary CpSolverResponse `bytes` enforcing `lim`.

     Raises: `CpSatError.Error` on codec or resource limit failures. *)
  val decodeResponse : CpSatLimits.t -> Word8Vector.vector -> OrToolsCpSolver.response
end
