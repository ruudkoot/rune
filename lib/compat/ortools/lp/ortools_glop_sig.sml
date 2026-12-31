(* Shallow vendor-isolated Google OR-Tools v10.0 Glop LP compatibility facade.

   Provides a pure immutable handle-passing `LinearProgram` builder mirroring
   `operations_research::glop::LinearProgram` and delegates 100% of simplex,
   sifting, warm-start, block decomposition, `.lp` text, and `MPModelProto`/
   `GlopParameters` Protobuf operations to `OptLp`, `OptCodec`, and `OptProto`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/glop` (`LinearProgram`,
   `GlopParameters`, `RevisedSimplex`, `Sifting`) and `ortools/lp_data`
   (`LPDecomposer`, `lp_parser`, `proto_utils`).

   See also: `OPT_LP`, `OPT_MODEL`, `OPT_CODEC`, `OPT_PROTO`, `OPT_LIMITS`, `OPT_ERROR` *)
signature ORTOOLS_GLOP =
sig
  (* ---- Types ---- *)

  (* Pure immutable linear program handle mirroring OR-Tools `LinearProgram`. *)
  type linear_program

  (* Solver termination outcome replicated from `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization sense replicated from `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* LP solver algorithm selector replicated from `OptLp.method`. *)
  datatype method = datatype OptLp.method

  (* Basic/nonbasic variable or slack status replicated from `OptLp.basis_status`. *)
  datatype basis_status = datatype OptLp.basis_status

  (* Solver parameter record mirroring OR-Tools `GlopParameters` (`OptLp.options`). *)
  type params = OptLp.options

  (* Prior column and row basis status record for warm-start solves (`OptLp.warm_basis`). *)
  type warm_basis = OptLp.warm_basis

  (* Complete primal/dual LP solution record (`OptLp.solution`). *)
  type solution = OptLp.solution

  (* Default Glop parameters (`OptLp.defaultOptions`). *)
  val defaultParams : params

  (* ---- Immutable LinearProgram Construction ---- *)

  (* `empty ()` creates an empty minimization `linear_program` with zero variables and constraints. *)
  val empty : unit -> linear_program

  (* `withName (name, lp)` returns a copy of `lp` with its model name set to `name`. *)
  val withName : string * linear_program -> linear_program

  (* `numVariables lp` returns the number of decision variables in `lp`. *)
  val numVariables : linear_program -> int

  (* `numConstraints lp` returns the number of linear constraints in `lp`. *)
  val numConstraints : linear_program -> int

  (* `addVariable {name, lower, upper} lp` appends a continuous variable and returns `(colIndex, lp')`.

     Raises: `OptError.Error` (`InvalidModel` or `NonFiniteInput`) on invalid bounds. *)
  val addVariable : {name : string, lower : real, upper : real} -> linear_program -> int * linear_program

  (* `addConstraint {name, lower, upper} lp` appends a linear constraint row and returns `(rowIndex, lp')`.

     Raises: `OptError.Error` (`InvalidModel` or `NonFiniteInput`) on invalid bounds. *)
  val addConstraint : {name : string, lower : real, upper : real} -> linear_program -> int * linear_program

  (* `setVariableBounds {col, lower, upper} lp` updates bounds of variable `col`, returning a new program.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val setVariableBounds : {col : int, lower : real, upper : real} -> linear_program -> linear_program

  (* `setConstraintBounds {row, lower, upper} lp` updates bounds of constraint `row`, returning a new program.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val setConstraintBounds : {row : int, lower : real, upper : real} -> linear_program -> linear_program

  (* `setCoefficient {row, col, coeff} lp` sets matrix entry `(row, col)` to `coeff` (overwriting any prior entry).

     Setting `coeff` to `0.0` removes the entry from the sparse row representation.

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`). *)
  val setCoefficient : {row : int, col : int, coeff : real} -> linear_program -> linear_program

  (* `setObjectiveCoefficient {col, coeff} lp` sets linear objective weight `c[col]` to `coeff`.

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`). *)
  val setObjectiveCoefficient : {col : int, coeff : real} -> linear_program -> linear_program

  (* `setObjectiveOffset offset lp` sets the additive constant objective offset of `lp`.

     Raises: `OptError.Error` (`NonFiniteInput`) if `offset` is non-finite. *)
  val setObjectiveOffset : real -> linear_program -> linear_program

  (* `setMaximization isMax lp` sets sense to `Maximize` when `isMax` is `true`, else `Minimize`. *)
  val setMaximization : bool -> linear_program -> linear_program

  (* ---- Solving, Warm-Start & Block Decomposition ---- *)

  (* `solve lp` solves `lp` under `defaultParams` by delegating to `OptLp.solve`.

     Raises: `OptError.Error` on model validation or limit failures. *)
  val solve : linear_program -> solution

  (* `solveWithParams params lp` solves `lp` under `params` by delegating to `OptLp.solve`.

     Raises: `OptError.Error` on configuration, model validation, or limit failures. *)
  val solveWithParams : params -> linear_program -> solution

  (* `solveWarmStart params basisOpt lp` solves `lp` reusing prior basis `basisOpt` via `OptLp.solveWarmStart`.

     Raises: `OptError.Error` on configuration, model validation, or limit failures. *)
  val solveWarmStart : params -> warm_basis option -> linear_program -> solution

  (* `decompose lp` partitions `lp` into independent variable-constraint blocks via `OptLp.decompose`.

     Raises: `OptError.Error` on model validation or limit failures. *)
  val decompose : linear_program -> {blocks : (int vector * int vector * linear_program) list}

  (* `solveDecomposed params lp` solves each independent block via `OptLp.solveDecomposed` and stitches solutions.

     Raises: `OptError.Error` on configuration, model validation, or limit failures. *)
  val solveDecomposed : params -> linear_program -> solution

  (* ---- Conversions, CPLEX `.lp`, and Protobuf Wire Codecs ---- *)

  (* `toOptLpProblem lp` materializes `lp` as an `OptLp.problem`. *)
  val toOptLpProblem : linear_program -> OptLp.problem

  (* `fromOptLpProblem prob` wraps an `OptLp.problem` into an immutable `linear_program`. *)
  val fromOptLpProblem : OptLp.problem -> linear_program

  (* `toOptModel lp` converts `lp` into an immutable `OptModel.t`. *)
  val toOptModel : linear_program -> OptModel.t

  (* `fromOptModel model` extracts a continuous LP relaxation `linear_program` from `model`.

     Raises: `OptError.Error` (`UnsupportedProblemClass`) if `model` has quadratic, conic, or nonlinear terms. *)
  val fromOptModel : OptModel.t -> linear_program

  (* `toLpString lp` formats `lp` as CPLEX `.lp` text via `OptCodec.formatLp`. *)
  val toLpString : linear_program -> string

  (* `fromLpString lim text` parses CPLEX `.lp` text via `OptCodec.parseLp` into a `linear_program`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `UnsupportedProblemClass`, or `NonFiniteInput`). *)
  val fromLpString : OptLimits.t -> string -> linear_program

  (* `toMpModelProto lp` encodes `lp` as an OR-Tools `MPModelProto` wire payload via `OptProto.encodeMpModel`. *)
  val toMpModelProto : linear_program -> Word8Vector.vector

  (* `fromMpModelProto lim bytes` decodes an OR-Tools `MPModelProto` payload via `OptProto.decodeMpModel`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `UnsupportedProblemClass`, or `NonFiniteInput`). *)
  val fromMpModelProto : OptLimits.t -> Word8Vector.vector -> linear_program

  (* `encodeParams params` encodes `params` as an OR-Tools `GlopParameters` wire payload via `OptProto.encodeGlopParams`.

     Raises: `OptError.Error` (`InvalidConfig` or `NonFiniteInput`). *)
  val encodeParams : params -> Word8Vector.vector

  (* `decodeParams lim bytes` decodes an OR-Tools `GlopParameters` payload via `OptProto.decodeGlopParams`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidConfig`, or `NonFiniteInput`). *)
  val decodeParams : OptLimits.t -> Word8Vector.vector -> params

  (* `encodeSolution sol` encodes `sol` as an OR-Tools `MPSolutionResponse` wire payload via `OptProto.encodeMpSolution`.

     Raises: `OptError.Error` (`NonFiniteInput`) if any entry is NaN. *)
  val encodeSolution : solution -> Word8Vector.vector

  (* `decodeSolution lim bytes` decodes an OR-Tools `MPSolutionResponse` payload via `OptProto.decodeMpSolution`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, or `NonFiniteInput`). *)
  val decodeSolution : OptLimits.t -> Word8Vector.vector -> {
    status : status,
    objVal : real,
    x : RealVector.vector,
    y : RealVector.vector,
    z : RealVector.vector
  }
end
