(* Magma V2.30 Linear Programming and Mixed-Integer Linear Programming bridge
   directly wrapping `RationalSimplex` and `FloatSimplex`, with immutable
   `LPProcess` construction, dual shadow prices, reduced costs, and budgeted
   branch-and-bound integer and 0-1 solvers.

   Area: Mathematics

   Equivalents: Magma V2.30 H173 `LPProcess`, `AddConstraints`, `SetObjectiveFunction`,
   `SetLowerBound`, `SetUpperBound`, `SetIntegerSolutionVariables`,
   `MaximalSolution`, `MinimalSolution`, `MaximalIntegerSolution`,
   `MinimalIntegerSolution`, `MaximalZeroOneSolution`, `MinimalZeroOneSolution`. *)
signature LP_BRIDGE =
sig
  (* ---- Types ---- *)

  (* Constraint relation between `coeffs . x` and `rhs`. *)
  datatype rel =
      Le  (* `coeffs . x <= rhs` *)
    | Eq  (* `coeffs . x = rhs` *)
    | Ge  (* `coeffs . x >= rhs` *)

  (* Integrality domain of an LP decision variable. *)
  datatype var_kind =
      Continuous  (* Real/rational variable. *)
    | Integer     (* General integer variable. *)
    | Binary      (* 0-1 binary integer variable (`0 <= x_j <= 1`, `x_j in Z`). *)

  (* Optimization direction. *)
  datatype sense =
      Maximize  (* Maximize `objective . x + objectiveConst`. *)
    | Minimize  (* Minimize `objective . x + objectiveConst`. *)

  (* Explicit termination status of an LP or MILP solve. *)
  datatype status =
      Optimal       (* Finite attained optimum found. *)
    | Unbounded     (* Objective is unbounded over the feasible region. *)
    | Infeasible    (* No feasible (integer/continuous) point exists. *)
    | Undetermined  (* Pivot or branch-and-bound budget exhausted before certification. *)

  (* Single linear constraint `coeffs . x rel rhs`. *)
  type constraint_row = {
    coeffs : Rational.t vector,  (* Constraint coefficient vector of length `numVars`. *)
    rel : rel,                   (* Relation `Le`, `Eq`, or `Ge`. *)
    rhs : Rational.t             (* Right-hand side constant. *)
  }

  (* Immutable linear / mixed-integer program builder (Magma `LPProcess`). *)
  type lp

  (* Exact rational LP or MILP solution with optional primal values, dual shadow prices, and reduced costs. *)
  type solution = {
    status : status,                        (* Termination status. *)
    objective : Rational.t option,          (* Optimal objective value when `status = Optimal`. *)
    values : Rational.t vector option,      (* Optimal primal variable assignment `x*` when `status = Optimal`. *)
    dualPrices : Rational.t vector option,  (* Exact dual shadow prices `y*` per constraint for continuous LPs. *)
    reducedCosts : Rational.t vector option,(* Exact reduced costs `c - A^T y*` per variable for continuous LPs. *)
    message : string                        (* Diagnostic summary or budget exhaustion reason. *)
  }

  (* Floating-point LP solution produced via `FloatSimplex`. *)
  type float_solution = {
    status : status,                  (* Termination status. *)
    objective : real option,          (* Optimal floating-point objective value when `status = Optimal`. *)
    values : real vector option,      (* Optimal floating-point primal assignment when `status = Optimal`. *)
    message : string                  (* Diagnostic summary. *)
  }

  (* ---- Immutable LPProcess construction and editing ---- *)

  (* `create n` constructs an immutable LP with `n >= 0` continuous variables having Magma default bounds `x_j >= 0`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 H173 `LPProcess`. *)
  val create : int -> lp

  (* `createUnbounded n` constructs an immutable LP with `n >= 0` unconstrained continuous variables.

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val createUnbounded : int -> lp

  (* `fromMatrix {lhs, relations, rhs, objective, nonNegative}` builds an LP directly from matrix rows `lhs * x rel rhs`.

     Raises: `MathError.Error` with `DimensionMismatch` on inconsistent row/column counts.

     Equivalents: Magma V2.30 H173 `MaximalSolution`, `MinimalSolution`. *)
  val fromMatrix : {
    lhs : RatMat.t,
    relations : rel vector,
    rhs : Rational.t vector,
    objective : Rational.t vector,
    nonNegative : bool
  } -> lp

  (* `numVars p` returns the number of decision variables in `p`. *)
  val numVars : lp -> int

  (* `numConstraints p` returns the number of explicit linear constraints in `p`. *)
  val numConstraints : lp -> int

  (* `objective p` returns the linear objective coefficient vector of `p`. *)
  val objective : lp -> Rational.t vector

  (* `constraints p` returns the constraints of `p` in insertion order. *)
  val constraints : lp -> constraint_row list

  (* `lowerBounds p` returns the optional lower bound for each variable. *)
  val lowerBounds : lp -> Rational.t option vector

  (* `upperBounds p` returns the optional upper bound for each variable. *)
  val upperBounds : lp -> Rational.t option vector

  (* `varKinds p` returns the integrality kind of each variable. *)
  val varKinds : lp -> var_kind vector

  (* `addVariable p` appends a new continuous variable with default lower bound `0` and objective coefficient `0`. *)
  val addVariable : lp -> lp

  (* `addConstraint (p, coeffs, rel, rhs)` appends `coeffs . x rel rhs` to `p`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length coeffs <> numVars p`.

     Equivalents: Magma V2.30 H173 `AddConstraints`. *)
  val addConstraint : lp * Rational.t vector * rel * Rational.t -> lp

  (* `addConstraints (p, rows)` appends multiple constraints in order.

     Raises: `MathError.Error` with `DimensionMismatch` on wrong coefficient vector length.

     Equivalents: Magma V2.30 H173 `AddConstraints`. *)
  val addConstraints : lp * (Rational.t vector * rel * Rational.t) list -> lp

  (* `setObjective (p, c)` sets the linear objective vector to `c`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length c <> numVars p`.

     Equivalents: Magma V2.30 H173 `SetObjectiveFunction`. *)
  val setObjective : lp * Rational.t vector -> lp

  (* `setObjectiveConst (p, c0)` sets the constant offset `c0` added to `objective . x`. *)
  val setObjectiveConst : lp * Rational.t -> lp

  (* `setLowerBound (p, j, boundOpt)` sets or clears the lower bound of 0-based variable `j`.

     Raises: `MathError.Error` with `Domain` if `j` is outside `0..numVars p - 1`.

     Equivalents: Magma V2.30 H173 `SetLowerBound`, `UnsetBounds`. *)
  val setLowerBound : lp * int * Rational.t option -> lp

  (* `setUpperBound (p, j, boundOpt)` sets or clears the upper bound of 0-based variable `j`.

     Raises: `MathError.Error` with `Domain` if `j` is outside `0..numVars p - 1`.

     Equivalents: Magma V2.30 H173 `SetUpperBound`, `UnsetBounds`. *)
  val setUpperBound : lp * int * Rational.t option -> lp

  (* `setAllUnbounded p` clears all lower and upper variable bounds on `p`.

     Equivalents: Magma V2.30 H173 `UnsetBounds`. *)
  val setAllUnbounded : lp -> lp

  (* `setVarKind (p, j, k)` sets the integrality kind of 0-based variable `j`.

     Raises: `MathError.Error` with `Domain` if `j` is out of range. *)
  val setVarKind : lp * int * var_kind -> lp

  (* `setIntegerVars (p, vars)` marks all 0-based indices in `vars` as `Integer`.

     Raises: `MathError.Error` with `Domain` if any index is out of range.

     Equivalents: Magma V2.30 H173 `SetIntegerSolutionVariables`. *)
  val setIntegerVars : lp * int list -> lp

  (* `setBinaryVars (p, vars)` marks all 0-based indices in `vars` as `Binary` (`0..1`).

     Raises: `MathError.Error` with `Domain` if any index is out of range. *)
  val setBinaryVars : lp * int list -> lp

  (* ---- Exact rational LP, floating-point LP, MILP, and 0-1 solvers ---- *)

  (* `solveWithBudget budget (sense, p)` solves continuous or mixed-integer `p` in direction `sense` over `RationalSimplex`.

     Computes exact dual shadow prices and reduced costs whenever all variables are `Continuous` and status is `Optimal`.

     Raises: `MathError.Error` with `Domain` if `budget` has negative fields. *)
  val solveWithBudget : PolytopeBudget.t -> sense * lp -> solution

  (* `maximalSolution p` maximizes `p` using `RationalSimplex` under `PolytopeBudget.default`.

     Equivalents: Magma V2.30 H173 `MaximalSolution`. *)
  val maximalSolution : lp -> solution

  (* `maximalSolutionWithBudget budget p` maximizes `p` under explicit `budget`. *)
  val maximalSolutionWithBudget : PolytopeBudget.t -> lp -> solution

  (* `minimalSolution p` minimizes `p` using `RationalSimplex` under `PolytopeBudget.default`.

     Equivalents: Magma V2.30 H173 `MinimalSolution`. *)
  val minimalSolution : lp -> solution

  (* `minimalSolutionWithBudget budget p` minimizes `p` under explicit `budget`. *)
  val minimalSolutionWithBudget : PolytopeBudget.t -> lp -> solution

  (* `maximalFloatSolution p` maximizes the continuous LP relaxation of `p` via `FloatSimplex`.

     Equivalents: Magma V2.30 H173 `MaximalSolution` over reals. *)
  val maximalFloatSolution : lp -> float_solution

  (* `maximalFloatSolutionWithBudget budget p` maximizes `p` via `FloatSimplex` under explicit `budget`. *)
  val maximalFloatSolutionWithBudget : PolytopeBudget.t -> lp -> float_solution

  (* `minimalFloatSolution p` minimizes the continuous LP relaxation of `p` via `FloatSimplex`.

     Equivalents: Magma V2.30 H173 `MinimalSolution` over reals. *)
  val minimalFloatSolution : lp -> float_solution

  (* `minimalFloatSolutionWithBudget budget p` minimizes `p` via `FloatSimplex` under explicit `budget`. *)
  val minimalFloatSolutionWithBudget : PolytopeBudget.t -> lp -> float_solution

  (* `maximalIntegerSolution p` maximizes `p` with every variable constrained to be an integer.

     Equivalents: Magma V2.30 H173 `MaximalIntegerSolution`. *)
  val maximalIntegerSolution : lp -> solution

  (* `maximalIntegerSolutionWithBudget budget p` maximizes integer `p` under explicit `budget`. *)
  val maximalIntegerSolutionWithBudget : PolytopeBudget.t -> lp -> solution

  (* `minimalIntegerSolution p` minimizes `p` with every variable constrained to be an integer.

     Equivalents: Magma V2.30 H173 `MinimalIntegerSolution`. *)
  val minimalIntegerSolution : lp -> solution

  (* `minimalIntegerSolutionWithBudget budget p` minimizes integer `p` under explicit `budget`. *)
  val minimalIntegerSolutionWithBudget : PolytopeBudget.t -> lp -> solution

  (* `maximalZeroOneSolution p` maximizes `p` with every variable constrained to `{0, 1}`.

     Equivalents: Magma V2.30 H173 `MaximalZeroOneSolution`. *)
  val maximalZeroOneSolution : lp -> solution

  (* `maximalZeroOneSolutionWithBudget budget p` maximizes 0-1 program `p` under explicit `budget`. *)
  val maximalZeroOneSolutionWithBudget : PolytopeBudget.t -> lp -> solution

  (* `minimalZeroOneSolution p` minimizes `p` with every variable constrained to `{0, 1}`.

     Equivalents: Magma V2.30 H173 `MinimalZeroOneSolution`. *)
  val minimalZeroOneSolution : lp -> solution

  (* `minimalZeroOneSolutionWithBudget budget p` minimizes 0-1 program `p` under explicit `budget`. *)
  val minimalZeroOneSolutionWithBudget : PolytopeBudget.t -> lp -> solution
end
