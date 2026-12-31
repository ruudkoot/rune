(* Shallow vendor-isolated Google OR-Tools v10.0 PDLP compatibility facade.

   Provides a pure immutable handle-passing `QuadraticProgram` builder
   mirroring `operations_research::pdlp::QuadraticProgram` and delegates 100%
   of matrix-free Primal-Dual Hybrid Gradient solving and parameter wire
   codecs to `OptPdlp` and `OptProto`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/pdlp` (`QuadraticProgram`,
   `PrimalDualHybridGradient`, `PrimalDualHybridGradientParams`).

   See also: `OPT_PDLP`, `OPT_LP`, `OPT_MODEL`, `OPT_PROTO`, `OPT_LIMITS`, `OPT_ERROR`, `ORTOOLS_GLOP` *)
signature ORTOOLS_PDLP =
sig
  (* ---- Types ---- *)

  (* Pure immutable LP or diagonal QP handle mirroring OR-Tools `QuadraticProgram`. *)
  type quadratic_program

  (* Solver termination outcome replicated from `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization sense replicated from `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Optimality residual norm replicated from `OptPdlp.optimality_norm`. *)
  datatype optimality_norm = datatype OptPdlp.optimality_norm

  (* Step-size update rule replicated from `OptPdlp.step_rule`. *)
  datatype step_rule = datatype OptPdlp.step_rule

  (* Restart strategy replicated from `OptPdlp.restart_scheme`. *)
  datatype restart_scheme = datatype OptPdlp.restart_scheme

  (* Solver parameter record mirroring `PrimalDualHybridGradientParams` (`OptPdlp.options`). *)
  type params = OptPdlp.options

  (* Complete primal/dual PDLP solution record (`OptPdlp.solution`). *)
  type solution = OptPdlp.solution

  (* Default PDLP parameters (`OptPdlp.defaultOptions`). *)
  val defaultParams : params

  (* ---- Immutable QuadraticProgram Construction ---- *)

  (* `empty ()` creates an empty minimization `quadratic_program` with zero variables and constraints. *)
  val empty : unit -> quadratic_program

  (* `withName (name, qp)` returns a copy of `qp` with its model name set to `name`. *)
  val withName : string * quadratic_program -> quadratic_program

  (* `numVariables qp` returns the number of decision variables in `qp`. *)
  val numVariables : quadratic_program -> int

  (* `numConstraints qp` returns the number of linear constraints in `qp`. *)
  val numConstraints : quadratic_program -> int

  (* `addVariable {name, lower, upper} qp` appends a variable and returns `(colIndex, qp')`.

     Raises: `OptError.Error` (`InvalidModel` or `NonFiniteInput`) on invalid bounds. *)
  val addVariable : {name : string, lower : real, upper : real} -> quadratic_program -> int * quadratic_program

  (* `addConstraint {name, lower, upper} qp` appends a linear constraint row and returns `(rowIndex, qp')`.

     Raises: `OptError.Error` (`InvalidModel` or `NonFiniteInput`) on invalid bounds. *)
  val addConstraint : {name : string, lower : real, upper : real} -> quadratic_program -> int * quadratic_program

  (* `setVariableBounds {col, lower, upper} qp` updates bounds of variable `col`, returning a new program.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val setVariableBounds : {col : int, lower : real, upper : real} -> quadratic_program -> quadratic_program

  (* `setConstraintBounds {row, lower, upper} qp` updates bounds of constraint `row`, returning a new program.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val setConstraintBounds : {row : int, lower : real, upper : real} -> quadratic_program -> quadratic_program

  (* `setCoefficient {row, col, coeff} qp` sets constraint matrix entry `(row, col)` to `coeff`.

     Setting `coeff` to `0.0` removes the entry from the sparse row representation.

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`). *)
  val setCoefficient : {row : int, col : int, coeff : real} -> quadratic_program -> quadratic_program

  (* `setObjectiveCoefficient {col, coeff} qp` sets linear objective coefficient `c[col]` to `coeff`.

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`). *)
  val setObjectiveCoefficient : {col : int, coeff : real} -> quadratic_program -> quadratic_program

  (* `setObjectiveDiagonalQuad {col, coeff} qp` sets diagonal quadratic objective entry `q[col]` (`0.5 * q[col] * x[col]^2`).

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`). *)
  val setObjectiveDiagonalQuad : {col : int, coeff : real} -> quadratic_program -> quadratic_program

  (* `setObjectiveOffset offset qp` sets the additive constant objective offset of `qp`.

     Raises: `OptError.Error` (`NonFiniteInput`) if `offset` is non-finite. *)
  val setObjectiveOffset : real -> quadratic_program -> quadratic_program

  (* `setMaximization isMax qp` sets sense to `Maximize` when `isMax` is `true`, else `Minimize`. *)
  val setMaximization : bool -> quadratic_program -> quadratic_program

  (* ---- Solving & Parameter Protobuf Codecs ---- *)

  (* `primalDualHybridGradient params qp` solves `qp` via `OptPdlp.solve`.

     Equivalents: Google OR-Tools `operations_research::pdlp::PrimalDualHybridGradient`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, `NonConvexProblem`, or `LimitExceeded`). *)
  val primalDualHybridGradient : params -> quadratic_program -> solution

  (* `primalDualHybridGradientFromStart params start qp` warm-starts PDLP from projected `(x0, y0)` via `OptPdlp.solveFromStart`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, `NonConvexProblem`, or `LimitExceeded`). *)
  val primalDualHybridGradientFromStart : params -> {x0 : RealVector.vector, y0 : RealVector.vector} -> quadratic_program -> solution

  (* `solve qp` solves `qp` under `defaultParams` via `primalDualHybridGradient`.

     Raises: `OptError.Error` on validation, convexity, or limit failures. *)
  val solve : quadratic_program -> solution

  (* `encodeParams params` encodes `params` as an OR-Tools `PrimalDualHybridGradientParams` wire payload via `OptProto.encodePdlpParams`.

     Raises: `OptError.Error` (`InvalidConfig` or `NonFiniteInput`). *)
  val encodeParams : params -> Word8Vector.vector

  (* `decodeParams lim bytes` decodes an OR-Tools `PrimalDualHybridGradientParams` wire payload via `OptProto.decodePdlpParams`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidConfig`, or `NonFiniteInput`). *)
  val decodeParams : OptLimits.t -> Word8Vector.vector -> params

  (* ---- Conversions & MPModelProto Interchange ---- *)

  (* `toOptPdlpProblem qp` materializes `qp` as an `OptPdlp.problem`. *)
  val toOptPdlpProblem : quadratic_program -> OptPdlp.problem

  (* `fromOptPdlpProblem prob` wraps an `OptPdlp.problem` into an immutable `quadratic_program`. *)
  val fromOptPdlpProblem : OptPdlp.problem -> quadratic_program

  (* `fromOptLpProblem prob` lifts an `OptLp.problem` into a linear `quadratic_program`. *)
  val fromOptLpProblem : OptLp.problem -> quadratic_program

  (* `toOptModel qp` converts `qp` into an immutable `OptModel.t`. *)
  val toOptModel : quadratic_program -> OptModel.t

  (* `fromOptModel model` extracts an LP or diagonal QP `quadratic_program` from `model`.

     Raises: `OptError.Error` (`UnsupportedProblemClass`) if `model` has off-diagonal quadratic, conic, or nonlinear terms. *)
  val fromOptModel : OptModel.t -> quadratic_program

  (* `toMpModelProto qp` encodes `qp` as an OR-Tools `MPModelProto` wire payload via `OptProto.encodeMpModel`. *)
  val toMpModelProto : quadratic_program -> Word8Vector.vector

  (* `fromMpModelProto lim bytes` decodes an OR-Tools `MPModelProto` payload into a `quadratic_program`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `UnsupportedProblemClass`, or `NonFiniteInput`). *)
  val fromMpModelProto : OptLimits.t -> Word8Vector.vector -> quadratic_program
end
