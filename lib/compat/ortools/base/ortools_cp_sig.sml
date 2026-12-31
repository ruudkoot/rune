(* Shallow vendor-isolated Google OR-Tools v10.0 classical CP facade.

   Provides a pure immutable model builder mirroring legacy
   `ortools/constraint_solver` and delegates 100% of propagation and search to
   `FdSolver` inside pure `solve` calls.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/constraint_solver`
   (`Solver`, `IntVar`, `AddAllDifferent`, `AddElement`, `AddAllowedAssignments`,
   `AddForbiddenAssignments`, `AddInverse`, `AddCumulative`, `AddDiffn`,
   `AddPack`, `AddReservoir`, `AddCount`, `AddDeviation`, `AddCircuit`,
   `AddAutomaton`).

   See also: `FD_SOLVER`, `FD_DOMAIN`, `ORTOOLS_UTIL` *)
signature ORTOOLS_CP =
sig
  (* ---- Types ---- *)

  (* Immutable classical CP model specification with zero exposed mutable state. *)
  type model

  (* Opaque 0-based handle to an integer decision variable within a `model`. *)
  eqtype int_var

  (* Linear relation operator replicated from `FdSolver.rel`. *)
  datatype rel = datatype FdSolver.rel

  (* Variable-selection heuristic replicated from `FdSolver.var_sel`. *)
  datatype var_sel = datatype FdSolver.var_sel

  (* Value-ordering strategy replicated from `FdSolver.val_ord`. *)
  datatype val_ord = datatype FdSolver.val_ord

  (* Termination status of a classical CP solve. *)
  datatype status =
      Optimal       (* Proven optimal assignment found (or feasible for satisfaction). *)
    | Feasible      (* Feasible assignment found before budget or solution cap expired. *)
    | Infeasible    (* No assignment satisfies all posted constraints. *)
    | ModelInvalid  (* Model or options contain invalid variable handles or dimensions. *)
    | Unknown       (* Search stopped before finding any feasible assignment. *)

  (* Search options passed to `solveWithOptions` and `solveAllWithOptions`. *)
  type options = {
    varSel : var_sel,         (* Variable-selection heuristic. *)
    valOrd : val_ord,         (* Value-ordering strategy. *)
    budget : FdSolver.budget, (* Propagation step and search node budgets. *)
    maxSolutions : int option (* Optional solution cap for `solveAllWithOptions`. *)
  }

  (* Complete assignment mapping each 0-based variable index to its solved value. *)
  type solution = IntInf.int vector

  (* Outcome of `solve` and `solveWithOptions`. *)
  type solve_result = {
    status : status,                   (* Solver termination status. *)
    solution : solution option,        (* Solved variable assignment when `Optimal` or `Feasible`. *)
    objectiveValue : IntInf.int option (* Solved objective value when an objective was set. *)
  }

  (* Outcome of `solveAll` and `solveAllWithOptions`. *)
  type solve_all_result = {
    status : status,          (* Solver termination status. *)
    solutions : solution list (* All collected feasible assignments in search order. *)
  }

  (* Default search options (`FirstFailConstrained`, `Up`, `FdSolver.defaultBudget`, uncapped). *)
  val defaultOptions : options

  (* ---- Model and variable construction ---- *)

  (* `empty ()` creates an empty immutable CP model with no variables or constraints. *)
  val empty : unit -> model

  (* `numVars m` returns the number of decision variables declared in `m`. *)
  val numVars : model -> int

  (* `varIndex v` returns the 0-based variable index of `v`. *)
  val varIndex : int_var -> int

  (* `intVar (lo, hi) m` adds a variable with closed interval domain `[lo, hi]` to `m`. *)
  val intVar : IntInf.int * IntInf.int -> model -> int_var * model

  (* `intVarFromDomain dom m` adds a variable with initial domain `dom` to `m`. *)
  val intVarFromDomain : FdDomain.t -> model -> int_var * model

  (* `boolVar m` adds a 0-1 Boolean integer variable to `m`. *)
  val boolVar : model -> int_var * model

  (* `intConst c m` adds a variable fixed to the singleton constant `c` to `m`. *)
  val intConst : IntInf.int -> model -> int_var * model

  (* ---- Constraints ---- *)

  (* `addLinear (terms, rel, rhs) m` constrains `sum (c * v) rel rhs` in `m`. *)
  val addLinear : (IntInf.int * int_var) list * rel * IntInf.int -> model -> model

  (* `addAllDifferent vars m` constrains all variables in `vars` to take distinct values. *)
  val addAllDifferent : int_var list -> model -> model

  (* `addAllDifferentExcept0 vars m` constrains all non-zero variables in `vars` to be distinct. *)
  val addAllDifferentExcept0 : int_var list -> model -> model

  (* `addElement (idx, arr, valVar) m` constrains 0-based lookup `arr[idx] = valVar`. *)
  val addElement : int_var * int_var vector * int_var -> model -> model

  (* `addAllowedAssignments (vars, tuples) m` restricts `vars` to belong to `tuples`. *)
  val addAllowedAssignments : int_var list * IntInf.int list list -> model -> model

  (* `addForbiddenAssignments (vars, tuples) m` forbids every tuple in `tuples` for `vars`. *)
  val addForbiddenAssignments : int_var list * IntInf.int list list -> model -> model

  (* `addInverse (f, inv) m` constrains 0-based bijection channeling `f[i] = j <=> inv[j] = i`. *)
  val addInverse : int_var vector * int_var vector -> model -> model

  (* `addCumulative (tasks, limit) m` constrains cumulative resource usage to at most `limit`. *)
  val addCumulative : {start : int_var, dur : int_var, end_ : int_var, height : int_var} list * int_var -> model -> model

  (* `addDiffn rects m` constrains 2D boxes `[x, x + dx) x [y, y + dy)` not to overlap. *)
  val addDiffn : {x : int_var, dx : int_var, y : int_var, dy : int_var} list -> model -> model

  (* `addPack spec m` enforces 0-based 1D bin packing of weighted items into bin loads. *)
  val addPack : {bins : int_var vector, weights : IntInf.int vector, loads : int_var vector} -> model -> model

  (* `addReservoir spec m` keeps cumulative reservoir levels within `[minLevel, maxLevel]`. *)
  val addReservoir : {minLevel : IntInf.int, maxLevel : IntInf.int,
                      events : {time : int_var, change : IntInf.int, active : int_var option} list} -> model -> model

  (* `addCount (vars, target, cnt) m` constrains `cnt` to the number of `vars` equal to `target`. *)
  val addCount : int_var list * IntInf.int * int_var -> model -> model

  (* `addDeviation (vars, sumVar, devVar) m` constrains `sum vars = sumVar` and scaled L1 deviation `<= devVar`. *)
  val addDeviation : int_var list * int_var * int_var -> model -> model

  (* `addCircuit succs m` constrains `succs` to form a single 0-based Hamiltonian cycle. *)
  val addCircuit : int_var vector -> model -> model

  (* `addAutomaton (vars, start, accept, transitions) m` constrains `vars` to an automaton language. *)
  val addAutomaton : int_var list * int * int list * (int * IntInf.int * int) list -> model -> model

  (* ---- Objective ---- *)

  (* `minimize v m` sets the objective of `m` to minimize variable `v`. *)
  val minimize : int_var -> model -> model

  (* `maximize v m` sets the objective of `m` to maximize variable `v`. *)
  val maximize : int_var -> model -> model

  (* `clearObjective m` removes any optimization objective from `m`. *)
  val clearObjective : model -> model

  (* ---- Solving and solution access ---- *)

  (* `solve m` solves `m` under `defaultOptions` by delegating to `FdSolver`. *)
  val solve : model -> solve_result

  (* `solveWithOptions opts m` solves `m` under `opts` by delegating to `FdSolver`. *)
  val solveWithOptions : options -> model -> solve_result

  (* `solveAll m` enumerates all feasible assignments of `m` under `defaultOptions`. *)
  val solveAll : model -> solve_all_result

  (* `solveAllWithOptions opts m` enumerates feasible assignments of `m` under `opts`. *)
  val solveAllWithOptions : options -> model -> solve_all_result

  (* `value (sol, v)` returns the assigned integer value of variable `v` in `sol`.

     Raises: `Subscript` if `v` is out of range for `sol`. *)
  val value : solution * int_var -> IntInf.int
end
