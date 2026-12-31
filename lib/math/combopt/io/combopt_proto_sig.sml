(* Bounded Protobuf v3 wire encoders and decoders for combinatorial OR schemas.

   Matches Google OR-Tools v10.0 field numbers for SetCoverProto,
   CapacityConstraintProto, SetCoverSolutionResponse, VectorBinPackingProblem,
   VectorBinPackingSolution, MultipleDimensionsBinPackingProblem,
   JsspInputProblem, RcpspProblem, and CourseSchedulingModel over `ProtoWire`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `SetCoverProto`, `CapacityConstraintProto`,
   `VectorBinPackingProblem`, `MultipleDimensionsBinPackingProblem`,
   `JsspInputProblem`, `RcpspProblem`, and `CourseSchedulingModel`.

   See also: `SET_COVER`, `BIN_PACK`, `SCHEDULE`, `COMBOPT_IO`, `PROTO_WIRE` *)
signature COMBOPT_PROTO =
sig
  (* ---- Set Cover ---- *)

  (* `encodeSetCoverProto m` encodes `SetCover.model` `m` as OR-Tools SetCoverProto wire bytes.

     Raises: `CombOptError.Error` with `CodecError` or `LimitExceeded`. *)
  val encodeSetCoverProto : SetCover.model -> Word8Vector.vector

  (* `decodeSetCoverProto lim bytes` decodes OR-Tools SetCoverProto wire bytes bounded by `lim`.

     Raises: `CombOptError.Error` with `CodecError`, `InvalidModel`, or `LimitExceeded`. *)
  val decodeSetCoverProto : CombOptLimits.t -> Word8Vector.vector -> SetCover.model

  (* `encodeCapacityConstraint cap` encodes `cap` as OR-Tools CapacityConstraintProto wire bytes.

     Raises: `CombOptError.Error` with `CodecError` or `LimitExceeded`. *)
  val encodeCapacityConstraint : SetCover.capacity_constraint -> Word8Vector.vector

  (* `decodeCapacityConstraint lim bytes` decodes OR-Tools CapacityConstraintProto wire bytes bounded by `lim`.

     Raises: `CombOptError.Error` with `CodecError`, `InvalidModel`, or `LimitExceeded`. *)
  val decodeCapacityConstraint : CombOptLimits.t -> Word8Vector.vector -> SetCover.capacity_constraint

  (* `encodeSetCoverSolution (problemName, sol)` encodes `sol` as SetCoverSolutionResponse wire bytes.

     Raises: `CombOptError.Error` with `CodecError` or `LimitExceeded`. *)
  val encodeSetCoverSolution : string * SetCover.solution -> Word8Vector.vector

  (* `decodeSetCoverSolution lim bytes` decodes SetCoverSolutionResponse wire bytes bounded by `lim`.

     Raises: `CombOptError.Error` with `CodecError` or `LimitExceeded`. *)
  val decodeSetCoverSolution : CombOptLimits.t -> Word8Vector.vector -> SetCover.solution

  (* ---- Bin Packing ---- *)

  (* `encodeVbpProblem prob` encodes `prob` as VectorBinPackingProblem wire bytes.

     Raises: `CombOptError.Error` with `CodecError` or `LimitExceeded`. *)
  val encodeVbpProblem : BinPack.vbp_problem -> Word8Vector.vector

  (* `decodeVbpProblem lim bytes` decodes VectorBinPackingProblem wire bytes bounded by `lim`.

     Raises: `CombOptError.Error` with `CodecError`, `InvalidModel`, or `LimitExceeded`. *)
  val decodeVbpProblem : CombOptLimits.t -> Word8Vector.vector -> BinPack.vbp_problem

  (* `encodeVbpSolution sol` encodes `sol` as VectorBinPackingSolution wire bytes.

     Raises: `CombOptError.Error` with `CodecError` or `LimitExceeded`. *)
  val encodeVbpSolution : BinPack.vbp_solution -> Word8Vector.vector

  (* `decodeVbpSolution lim bytes` decodes VectorBinPackingSolution wire bytes bounded by `lim`.

     Raises: `CombOptError.Error` with `CodecError` or `LimitExceeded`. *)
  val decodeVbpSolution : CombOptLimits.t -> Word8Vector.vector -> BinPack.vbp_solution

  (* `encodePack2dProblem prob` encodes `prob` as MultipleDimensionsBinPackingProblem wire bytes.

     Raises: `CombOptError.Error` with `CodecError` or `LimitExceeded`. *)
  val encodePack2dProblem : BinPack.pack2d_problem -> Word8Vector.vector

  (* `decodePack2dProblem lim bytes` decodes MultipleDimensionsBinPackingProblem wire bytes bounded by `lim`.

     Raises: `CombOptError.Error` with `CodecError`, `InvalidModel`, or `LimitExceeded`. *)
  val decodePack2dProblem : CombOptLimits.t -> Word8Vector.vector -> BinPack.pack2d_problem

  (* ---- Scheduling ---- *)

  (* `encodeJsspProblem prob` encodes `prob` as JsspInputProblem wire bytes.

     Raises: `CombOptError.Error` with `CodecError` or `LimitExceeded`. *)
  val encodeJsspProblem : Schedule.jssp_problem -> Word8Vector.vector

  (* `decodeJsspProblem lim bytes` decodes JsspInputProblem wire bytes bounded by `lim`.

     Raises: `CombOptError.Error` with `CodecError`, `InvalidModel`, `CyclicGraph`, or `LimitExceeded`. *)
  val decodeJsspProblem : CombOptLimits.t -> Word8Vector.vector -> Schedule.jssp_problem

  (* `encodeRcpspProblem prob` encodes `prob` as RcpspProblem wire bytes.

     Raises: `CombOptError.Error` with `CodecError` or `LimitExceeded`. *)
  val encodeRcpspProblem : Schedule.rcpsp_problem -> Word8Vector.vector

  (* `decodeRcpspProblem lim bytes` decodes RcpspProblem wire bytes bounded by `lim`.

     Raises: `CombOptError.Error` with `CodecError`, `InvalidModel`, `CyclicGraph`, or `LimitExceeded`. *)
  val decodeRcpspProblem : CombOptLimits.t -> Word8Vector.vector -> Schedule.rcpsp_problem

  (* `encodeCourseModel prob` encodes `prob` as CourseSchedulingModel wire bytes.

     Raises: `CombOptError.Error` with `CodecError` or `LimitExceeded`. *)
  val encodeCourseModel : Schedule.course_problem -> Word8Vector.vector

  (* `decodeCourseModel lim bytes` decodes CourseSchedulingModel wire bytes bounded by `lim`.

     Raises: `CombOptError.Error` with `CodecError`, `InvalidModel`, or `LimitExceeded`. *)
  val decodeCourseModel : CombOptLimits.t -> Word8Vector.vector -> Schedule.course_problem
end
