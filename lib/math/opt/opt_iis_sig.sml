(* Irreducible Infeasible Subsystem (IIS) extraction and verification for LP
   and MILP `OptModel.t` models.

   Uses Farkas infeasibility ray support pruning followed by deletion filtering
   to isolate a provably minimal infeasible subset of variable bounds, linear
   constraints, and indicator constraints, matching OR-Tools MathOpt
   `ComputeInfeasibleSubsystem`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystem`,
   `infeasible_subsystem.proto`); Gurobi `computeIIS`; CPLEX Conflict Refiner.

   See also: `OPT_MODEL`, `OPT_LP`, `OPT_MILP`, `OPT_ERROR`, `OPT_LIMITS` *)
signature OPT_IIS =
sig
  (* Bound side included in an infeasible subsystem for a decision variable. *)
  datatype bound_side =
      LowerBound  (* Only the finite lower bound `x_j >= lower_j` is in the IIS. *)
    | UpperBound  (* Only the finite upper bound `x_j <= upper_j` is in the IIS. *)
    | BothBounds  (* Both lower and upper bounds `lower_j <= x_j <= upper_j` are in the IIS. *)

  (* Certified infeasible subsystem naming essential variable bounds, linear constraints, and indicators. *)
  type iis = {
    isInfeasible : bool,                 (* `true` iff the model was proven infeasible. *)
    isMinimal : bool,                    (* `true` iff removing any single member yields a feasible subproblem. *)
    varBounds : (int * bound_side) list, (* Sorted `(varIdx, side)` variable bounds belonging to the IIS. *)
    linCons : int list,                  (* Sorted linear constraint indices (`0..numLinCons-1`) in the IIS. *)
    indicatorCons : int list,            (* Sorted indicator constraint indices (`0..numInds-1`) in the IIS. *)
    iterations : int                     (* Total LP/MILP feasibility checks performed during extraction. *)
  }

  (* Configuration options and resource limits for IIS extraction. *)
  type options = {
    maxIter : int,       (* Maximum number of deletion-filter feasibility checks (`> 0`). *)
    limits : OptLimits.t (* Pre-allocation and solver resource bounds enforced on subproblems. *)
  }

  (* Default IIS options (`maxIter = 500`, `limits = OptLimits.default`). *)
  val defaultOptions : options

  (* `compute opts m` computes a certified infeasible subsystem for LP or MILP model `m`.

     For LP models, Farkas ray support from `OptLp` immediately prunes the active
     set before deletion filtering verifies minimality. For MILP models, deletion
     filtering over `OptMilp` isolates a minimal infeasible set of bounds, linear
     constraints, and indicator constraints. Returns `isInfeasible = false` with
     empty lists when `m` is feasible.

     Equivalents: Google OR-Tools `MathOpt.ComputeInfeasibleSubsystem`.

     Raises: `OptError.Error` (`InvalidConfig`, `UnsupportedProblemClass`, or `LimitExceeded`). *)
  val compute : options -> OptModel.t -> iis

  (* `verifyIis (m, iis)` independently checks that `iis` is infeasible and minimal if claimed.

     When `isInfeasible = false`, verifies that `m` is feasible and `iis` lists are
     empty. When `isInfeasible = true`, verifies that the named subset is infeasible
     and, if `isMinimal = true`, that removing any single constraint or variable
     bound side restores feasibility.

     Raises: `OptError.Error` (`UnsupportedProblemClass`) if `m` is neither LP nor MILP. *)
  val verifyIis : OptModel.t * iis -> bool
end
