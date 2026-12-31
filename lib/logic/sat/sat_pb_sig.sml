(* Exact arbitrary-precision (`IntInf.int`) Pseudo-Boolean (PB) constraints.

   Provides canonical PB normalization, cardinality helpers, linear-to-CNF
   encodings, PB decision/optimization solving, and OPB format codecs over
   `SatCore`.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/sat/pb_constraint.h`,
   `ortools/sat/opb_reader.h`; RoundingSat; Open-WBO.

   See also: `SAT_ERROR`, `SAT_CORE`, `SAT_MAX` *)
signature SAT_PB =
sig
  (* Signed 1-based Boolean literal shared with `SatCore.lit`. *)
  type lit = SatCore.lit

  (* Comparison operator for a pseudo-Boolean constraint. *)
  datatype rel =
      Ge  (* Greater-than-or-equal (`sum c_i * l_i >= rhs`). *)
    | Le  (* Less-than-or-equal (`sum c_i * l_i <= rhs`). *)
    | Eq  (* Equality (`sum c_i * l_i = rhs`). *)

  (* Pseudo-Boolean linear constraint over Boolean literals with exact `IntInf.int` coefficients. *)
  type pb_constraint = {
    terms : (IntInf.int * lit) list, (* Weighted Boolean literal terms `(coeff, lit)`. *)
    rel : rel,                       (* Constraint relation (`Ge`, `Le`, or `Eq`). *)
    rhs : IntInf.int                 (* Exact right-hand-side threshold. *)
  }

  (* Canonical normalized PB constraint `sum c_i * l_i >= rhs` with `c_i > 0` sorted ascending. *)
  type norm_pb = {
    terms : (IntInf.int * lit) vector, (* Positive-coefficient unique-literal terms. *)
    rhs : IntInf.int                   (* Normalized lower bound (after GCD saturation). *)
  }

  (* Complete pseudo-Boolean optimization or decision instance (OPB model). *)
  type pb_problem = {
    numVars : int,                         (* Total Boolean variables `1..numVars`. *)
    objective : (IntInf.int * lit) list,   (* Optional linear objective to minimize (empty for decision). *)
    constraints : pb_constraint list       (* List of PB constraints. *)
  }

  (* Outcome of solving a pseudo-Boolean decision or optimization instance. *)
  datatype pb_result =
      PbOptimal of {model : SatCore.model, objVal : IntInf.int, conflicts : int}
    | PbFeasible of {model : SatCore.model, objVal : IntInf.int, bestBound : IntInf.int, conflicts : int}
    | PbUnsat of {conflicts : int}
    | PbUnknown of {reason : string, conflicts : int}

  (* `normalize pb` converts `pb` into one (for `Ge`/`Le`) or two (for `Eq`) canonical `norm_pb` forms.

     Eliminates negative coefficients via literal complementation, merges duplicate
     literals, divides by term GCD, and saturates coefficients exceeding `rhs`.

     Raises: `SatError.Error` (`InvalidLiteral`) if any literal is zero. *)
  val normalize : pb_constraint -> norm_pb list

  (* `atMostOne lits` constructs the PB constraint `sum l_i <= 1`. *)
  val atMostOne : lit list -> pb_constraint

  (* `exactlyOne lits` constructs the PB constraint `sum l_i = 1`. *)
  val exactlyOne : lit list -> pb_constraint

  (* `atLeastK (k, lits)` constructs the cardinality constraint `sum l_i >= k`. *)
  val atLeastK : IntInf.int * lit list -> pb_constraint

  (* `atMostK (k, lits)` constructs the cardinality constraint `sum l_i <= k`. *)
  val atMostK : IntInf.int * lit list -> pb_constraint

  (* `encodeToCnf lim prob` translates PB constraints of `prob` into an equisatisfiable `SatCore.cnf`.

     Uses pairwise/commander encoding for `atMostOne`, sequential counters for small
     cardinalities, and binary-adder/BDD-threshold networks for weighted PB terms.

     Raises: `SatError.Error` (`InvalidLiteral`, `InvalidFormula`, or `LimitExceeded`). *)
  val encodeToCnf : SatCore.limits -> pb_problem -> SatCore.cnf

  (* `solve opts prob` solves PB decision or optimization problem `prob` with exact `IntInf.int` objective.

     Equivalents: OR-Tools `ortools/sat/pb_constraint.h` + `opb_reader`.

     Raises: `SatError.Error` on invalid problem, options, or limits. *)
  val solve : SatCore.options -> pb_problem -> pb_result

  (* `verifyPb (prob, m)` returns `true` iff Boolean assignment `m` satisfies every PB constraint in `prob`. *)
  val verifyPb : pb_problem * SatCore.model -> bool

  (* `parseOpb lim text` parses a standard PB Competition `.opb` text string bounded by `lim`.

     Equivalents: OR-Tools `OpbReader`.

     Raises: `SatError.Error` (`CodecError`, `InvalidLiteral`, or `LimitExceeded`). *)
  val parseOpb : SatCore.limits -> string -> pb_problem

  (* `formatOpb prob` formats `prob` in canonical `.opb` text syntax. *)
  val formatOpb : pb_problem -> string
end
