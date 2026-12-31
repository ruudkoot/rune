(* Bounded Protobuf wire codecs for OR-Tools CP-SAT and BOP messages.

   Encodes and decodes wire-compatible binary payloads matching cp_model.proto
   and boolean_problem.proto field numbers, wire types, negative literal
   indices, packed and unpacked repeated fields, and strict resource limits.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `operations_research.sat.CpModelProto`,
   `operations_research.sat.CpSolverResponse`, and
   `operations_research.bop.LinearBooleanProblem`.

   See also: `CPSAT_IO`, `BOP` *)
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

     Raises: `CpSatError.Error` on malformed wire data or cap violations. *)
  val decodeResponse : CpSatLimits.t -> Word8Vector.vector -> CpSolver.response

  (* `encodeBooleanProblem prob` serializes `prob` into canonical LinearBooleanProblem wire bytes.

     Matches all field numbers of boolean_problem.proto.

     Raises: `CpSatError.Error` if any integer exceeds signed 64-bit or 32-bit wire bounds. *)
  val encodeBooleanProblem : Bop.problem -> Word8Vector.vector

  (* `decodeBooleanProblem lim bytes` decodes binary LinearBooleanProblem `bytes` enforcing `lim`.

     Accepts both packed and unpacked repeated scalar fields and skips unknown
     fields cleanly.

     Raises: `CpSatError.Error` on malformed wire input or exceeded limits. *)
  val decodeBooleanProblem : CpSatLimits.t -> Word8Vector.vector -> Bop.problem
end
