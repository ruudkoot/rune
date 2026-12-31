(* Bounded pure-SML binary Protobuf wire codecs for Google OR-Tools linear,
   mixed-integer, quadratic, Glop, and PDLP messages over `ProtoWire`.

   Matches official OR-Tools v10.0 proto2 field numbers, wire types, packed
   repeated encodings, and default semantics for `MPModelProto`,
   `MPModelRequest`, `MPSolutionResponse`, `GlopParameters`, and
   `PrimalDualHybridGradientParams`, enforcing `#maxBytes`, `#maxVars`,
   `#maxCons`, and `#maxNnz` of `OptLimits.t` pre-allocation.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/linear_solver/linear_solver.proto`,
   `ortools/glop/parameters.proto`, `ortools/pdlp/solvers.proto`.

   See also: `OPT_IO`, `OPT_MODEL`, `OPT_LP`, `OPT_PDLP`, `OPT_LIMITS`, `OPT_ERROR`, `PROTO_WIRE` *)
signature OPT_PROTO =
sig
  (* Solver backend selector matching OR-Tools `MPModelRequest::SolverType`. *)
  datatype solver_type =
      SolverGlop  (* `GLOP_LINEAR_PROGRAMMING` (`2`). *)
    | SolverPdlp  (* `PDLP_LINEAR_PROGRAMMING` (`8`). *)
    | SolverSat   (* `SAT_INTEGER_PROGRAMMING` (`14`). *)
    | SolverScip  (* `SCIP_MIXED_INTEGER_PROGRAMMING` (`3`). *)
    | SolverHighs (* `HIGHS_LINEAR_PROGRAMMING` (`15`). *)

  (* ---- MPModelProto & MPModelRequest ---- *)

  (* `encodeMpModel model` encodes an LP, MILP, QP, or MIQP `OptModel.t` as an OR-Tools `MPModelProto` wire payload.

     Encodes variables, bounds, integrality flags, linear objective coefficients,
     objective offset, maximization flag, linear constraints, and optional
     symmetric quadratic objective Hessian (`0.5 x^T Q x` converted to
     `MPQuadraticObjective` terms).

     Raises: `OptError.Error` (`UnsupportedProblemClass` or `NonFiniteInput`). *)
  val encodeMpModel : OptModel.t -> Word8Vector.vector

  (* `decodeMpModel lim bytes` decodes an OR-Tools `MPModelProto` wire payload into `OptModel.t` enforcing `lim`.

     Enforces `#maxBytes`, `#maxVars`, `#maxCons`, and `#maxNnz` of `lim`,
     applies proto2 defaults (`-inf`/`+inf` bounds), and accepts both packed
     and unpacked repeated fields.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidModel`, or `NonFiniteInput`). *)
  val decodeMpModel : OptLimits.t -> Word8Vector.vector -> OptModel.t

  (* `encodeMpModelRequest req` encodes an OR-Tools `MPModelRequest` wrapping `model` and solver metadata.

     Raises: `OptError.Error` (`UnsupportedProblemClass` or `NonFiniteInput`). *)
  val encodeMpModelRequest : {
    model : OptModel.t,
    solverType : solver_type,
    timeLimitSec : real option,
    enableOutput : bool,
    solverSpecificParams : string
  } -> Word8Vector.vector

  (* `decodeMpModelRequest lim bytes` decodes an OR-Tools `MPModelRequest` wire payload enforcing `lim`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidModel`, or `NonFiniteInput`). *)
  val decodeMpModelRequest : OptLimits.t -> Word8Vector.vector -> {
    model : OptModel.t,
    solverType : solver_type,
    timeLimitSec : real option,
    enableOutput : bool,
    solverSpecificParams : string
  }

  (* ---- MPSolutionResponse ---- *)

  (* `encodeMpSolution sol` encodes an `OptLp.solution` as an OR-Tools `MPSolutionResponse` wire payload.

     Raises: `OptError.Error` (`NonFiniteInput`) if any primal, dual, reduced-cost, or objective entry is NaN. *)
  val encodeMpSolution : OptLp.solution -> Word8Vector.vector

  (* `decodeMpSolution lim bytes` decodes an OR-Tools `MPSolutionResponse` payload enforcing `lim`.

     Enforces `#maxBytes`, `#maxVars` (on primal and reduced-cost vectors), and
     `#maxCons` (on dual vector) of `lim`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, or `NonFiniteInput`). *)
  val decodeMpSolution : OptLimits.t -> Word8Vector.vector -> {
    status : OptLp.status,
    objVal : real,
    x : RealVector.vector,
    y : RealVector.vector,
    z : RealVector.vector
  }

  (* ---- PDLP PrimalDualHybridGradientParams ---- *)

  (* `encodePdlpParams opts` encodes `OptPdlp.options` as an OR-Tools `PrimalDualHybridGradientParams` payload.

     Raises: `OptError.Error` (`InvalidConfig` or `NonFiniteInput`) if any parameter is invalid or non-finite. *)
  val encodePdlpParams : OptPdlp.options -> Word8Vector.vector

  (* `decodePdlpParams lim bytes` decodes an OR-Tools `PrimalDualHybridGradientParams` payload enforcing `lim`.

     Supports both `SimpleOptimalityCriteria` and `DetailedOptimalityCriteria`,
     attaching `lim` as the returned options record's `#limits` field.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidConfig`, or `NonFiniteInput`). *)
  val decodePdlpParams : OptLimits.t -> Word8Vector.vector -> OptPdlp.options

  (* ---- Glop GlopParameters ---- *)

  (* `encodeGlopParams opts` encodes `OptLp.options` as an OR-Tools `GlopParameters` wire payload.

     Raises: `OptError.Error` (`InvalidConfig` or `NonFiniteInput`) if any tolerance or limit is invalid. *)
  val encodeGlopParams : OptLp.options -> Word8Vector.vector

  (* `decodeGlopParams lim bytes` decodes an OR-Tools `GlopParameters` wire payload enforcing `lim`.

     Attaches `lim` as the returned options record's `#limits` field.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidConfig`, or `NonFiniteInput`). *)
  val decodeGlopParams : OptLimits.t -> Word8Vector.vector -> OptLp.options
end
