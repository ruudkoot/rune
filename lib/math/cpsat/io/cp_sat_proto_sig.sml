(* Bounded Protobuf v3 wire codecs for OR-Tools `CpModelProto` and `CpSolverResponse`.

   Encodes and decodes exact wire-compatible binary payloads matching
   `ortools/sat/cp_model.proto` field numbers, wire types, negative literal
   indices, packed and unpacked repeated fields, and strict resource limits.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `operations_research.sat.CpModelProto`
   and `operations_research.sat.CpSolverResponse`.

   See also: `CPSAT_IO` *)
signature CPSAT_PROTO =
sig
  (* `encodeModel m` serializes `m` into canonical binary CpModelProto bytes.

     Raises CpSatError.Error with CodecError if any integer exceeds signed 64-bit
     or 32-bit wire bounds. *)
  val encodeModel : CpModel.t -> Word8Vector.vector

  (* `decodeModel lim bytes` decodes binary CpModelProto `bytes` enforcing `lim`.

     Accepts both packed and unpacked repeated scalar fields and skips unknown
     extension fields cleanly. Raises CpSatError.Error with CodecError or
     LimitExceeded on malformed input or cap violations. *)
  val decodeModel : CpSatLimits.t -> Word8Vector.vector -> CpModel.t

  (* `encodeResponse resp` serializes `resp` into canonical binary CpSolverResponse bytes.

     Raises CpSatError.Error with CodecError if any value exceeds signed 64-bit
     or 32-bit wire bounds. *)
  val encodeResponse : CpSolver.response -> Word8Vector.vector

  (* `decodeResponse lim bytes` decodes binary CpSolverResponse `bytes` enforcing `lim`.

     Raises CpSatError.Error with CodecError or LimitExceeded on malformed input
     or cap violations. *)
  val decodeResponse : CpSatLimits.t -> Word8Vector.vector -> CpSolver.response
end
