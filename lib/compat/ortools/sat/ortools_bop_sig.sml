(* Shallow vendor-isolated Google OR-Tools v10.0 BOP 0-1 optimizer facade.

   Provides a pure immutable builder for LinearBooleanProblem instances and
   delegates 100% of 0-1 portfolio optimization, checking, and Protobuf wire
   I/O to `Bop`, `CpSatProto`, and `CpSatIo`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/bop/bop_solver.h`
   (`BopSolver`, `LinearBooleanProblem`).

   See also: `BOP`, `CPSAT_PROTO`, `CPSAT_IO` *)
signature ORTOOLS_BOP =
sig
  (* Pure immutable builder handle for constructing a `Bop.problem`. *)
  type builder

  (* 0-1 linear Boolean problem type aliasing `Bop.problem`. *)
  type problem = Bop.problem

  (* Portfolio solver configuration aliasing `Bop.options`. *)
  type options = Bop.options

  (* Portfolio solve result aliasing `Bop.solution`. *)
  type solution = Bop.solution

  (* Termination status replicated from `Bop.status`. *)
  datatype status = datatype Bop.status

  (* Default BOP portfolio options (`Bop.defaultOptions`). *)
  val defaultOptions : options

  (* `posLit v` returns the positive 1-based literal `v + 1` for 0-based variable `v`. *)
  val posLit : int -> Bop.lit

  (* `negLit v` returns the negated 1-based literal `~(v + 1)` for 0-based variable `v`. *)
  val negLit : int -> Bop.lit

  (* `newBuilder name` creates an empty immutable BOP problem builder named `name`. *)
  val newBuilder : string -> builder

  (* `addVariable name b` appends a named Boolean variable and returns `(varIdx, b')`. *)
  val addVariable : string -> builder -> int * builder

  (* `addConstraint spec b` appends a linear Boolean constraint to `b`. *)
  val addConstraint : {
    name : string,
    literals : Bop.lit list,
    coefficients : IntInf.int list,
    lowerBound : IntInf.int option,
    upperBound : IntInf.int option
  } -> builder -> builder

  (* `setObjective spec b` attaches a scaled linear minimization objective to `b`. *)
  val setObjective : {
    literals : Bop.lit list,
    coefficients : IntInf.int list,
    offset : real,
    scalingFactor : real
  } -> builder -> builder

  (* `setAssignment lits b` attaches an optional partial or complete literal assignment to `b`. *)
  val setAssignment : Bop.lit list -> builder -> builder

  (* `setOriginalNumVars n b` records the original variable count `n` on `b`. *)
  val setOriginalNumVars : int -> builder -> builder

  (* `build b` materializes `b` as a `Bop.problem`. *)
  val build : builder -> problem

  (* `solve opts prob` solves `prob` under `opts` by delegating to `Bop.solve`.

     Raises: `CpSatError.Error` on invalid options or exceeded resource limits. *)
  val solve : options -> problem -> solution

  (* `solveDefault prob` solves `prob` under `defaultOptions`.

     Raises: `CpSatError.Error` on exceeded resource limits. *)
  val solveDefault : problem -> solution

  (* `checkSolution (prob, sol)` returns `NONE` iff `sol` satisfies all constraints of `prob`. *)
  val checkSolution : problem * bool vector -> string option

  (* `objectiveValue (prob, sol)` returns the displayed objective value of `prob` at `sol`.

     Raises: `CpSatError.Error` with `CpSatError.InvalidModel` on assignment length mismatch. *)
  val objectiveValue : problem * bool vector -> real

  (* `statusToString st` returns the canonical uppercase name of `st`. *)
  val statusToString : status -> string

  (* `encodeProblem prob` encodes `prob` to binary LinearBooleanProblem bytes via `CpSatProto`.

     Raises: `CpSatError.Error` on wire range overflow. *)
  val encodeProblem : problem -> Word8Vector.vector

  (* `decodeProblem lim bytes` decodes binary LinearBooleanProblem `bytes` enforcing `lim`.

     Raises: `CpSatError.Error` on codec or resource limit failures. *)
  val decodeProblem : CpSatLimits.t -> Word8Vector.vector -> problem

  (* `exportToFile {compress} (path, prob)` writes `prob` as plain or Gzip LinearBooleanProblem.

     Raises: `IO.Io` on file write errors.

     Raises: `CpSatError.Error` on wire range overflow. *)
  val exportToFile : {compress : bool} -> string * problem -> unit

  (* `importFromFile lim path` reads a plain or Gzip LinearBooleanProblem file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CpSatError.Error` on codec or resource limit failures. *)
  val importFromFile : CpSatLimits.t -> string -> problem
end
