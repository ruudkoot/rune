(* Incremental linear constraint solver using general Simplex with symbolic
   infinitesimals, Bland's rule, backtracking trails, branch-and-bound MIP,
   and Fourier-Motzkin variable projection.

   Constraints are affine forms `sum (c_i * x_i) + const` related to zero by
   `Eq`, `Le`, `Lt`, `Ge`, or `Gt`. Strict inequalities are handled exactly
   using symbolic infinitesimals `(v, k)` representing `v + k * eps`.

   Area: Logic and solvers *)
signature SIMPLEX =
sig
  (* The scalar field used for coefficients, bounds, and solutions. *)
  structure F : SIMPLEX_FIELD

  (* Mutable, trail-checkpointable Simplex tableau and constraint store. *)
  type state

  (* Variable identifier allocated by `freshVar`. *)
  type var = int

  (* Affine linear expression `(terms, const)` representing `sum (c_i * x_i) + const` with `(coeff, var)` pairs. *)
  type lin = (F.num * var) list * F.num

  (* Comparison relation between an affine linear expression and zero. *)
  datatype rel =
      Eq                               (* equal to zero *)
    | Le                               (* less than or equal to zero *)
    | Lt                               (* strictly less than zero *)
    | Ge                               (* greater than or equal to zero *)
    | Gt                               (* strictly greater than zero *)

  (* Outcome of optimizing an affine linear expression over the current store. *)
  datatype opt_result =
      Unbounded                        (* objective is unbounded in the requested direction *)
    | Infeasible                       (* current constraint store has no solution *)
    | Optimal of F.num * bool          (* finite extremum `(v, strict)` where `strict` is `true` iff unattained *)

  (* Resource limits on pivots, branch-and-bound nodes, and Fourier-Motzkin
     inequalities. *)
  type budget = {maxPivots : int, maxNodes : int, maxIneqs : int}

  (* Default resource limits `(100000, 100000, 50000)`. *)
  val defaultBudget : budget

  (* Raised when an operation exceeds a configured resource limit. *)
  exception BudgetExceeded of string

  (* `create ()` is a new empty feasible solver state with no variables. *)
  val create : unit -> state

  (* `checkpoint st` returns a trail mark capturing the current logical state of `st`. *)
  val checkpoint : state -> int

  (* `restore (st, mark)` reverts all variables, bounds, and constraints added after `mark`.

     Raises: `Domain` if `mark` is negative or beyond the current trail depth. *)
  val restore : state * int -> unit

  (* `freshVar st` allocates and returns a new unconstrained variable in `st`. *)
  val freshVar : state -> var

  (* `addConstraint (st, lin, rel)` asserts `lin rel 0`, returning `true` iff `st` remains satisfiable.

     If the constraint makes `st` unsatisfiable, `st` becomes infeasible until
     restored to an earlier feasible checkpoint via `restore`.

     Raises: `Domain` if a coefficient or constant is non-finite, `Subscript` if
     a variable is out of range, or `BudgetExceeded` if `defaultBudget` is exceeded. *)
  val addConstraint : state * lin * rel -> bool

  (* `addConstraintWithBudget budget (st, lin, rel)` asserts `lin rel 0` under `budget`.

     Behaves like `addConstraint` under explicit resource bounds `budget`,
     restoring `st` before raising `BudgetExceeded` if feasibility checking
     exhausts `maxPivots`.

     Raises: `Domain` if `budget` has negative fields or a coefficient/constant
     is non-finite, `Subscript` on out-of-range variable, or `BudgetExceeded`. *)
  val addConstraintWithBudget : budget -> state * lin * rel -> bool

  (* `entailed (st, lin, rel)` is `true` iff every solution of `st` satisfies `lin rel 0`.

     Tests unsatisfiability of the negated constraint under an internal
     checkpoint and restores `st` before returning. *)
  val entailed : state * lin * rel -> bool

  (* `fixedValue (st, v)` is `SOME c` iff `st` is feasible and implies `v = c`, and `NONE` otherwise. *)
  val fixedValue : state * var -> F.num option

  (* `inf (st, lin)` computes the infimum of `lin` over the current feasible region of `st`.

     Returns `Optimal (v, true)` when `v` is a strict (unattained) infimum and
     `Optimal (v, false)` when `v` is attained.

     Raises: `Domain` if a coefficient or constant is non-finite, `Subscript` if
     a variable is out of range, or `BudgetExceeded` if `defaultBudget` is exceeded. *)
  val inf : state * lin -> opt_result

  (* `infWithBudget budget (st, lin)` computes the infimum of `lin` under
     explicit pivot limit `budget`.

     Raises: `Domain` if `budget` has negative fields or an input is non-finite,
     `Subscript` on out-of-range variable, or `BudgetExceeded`. *)
  val infWithBudget : budget -> state * lin -> opt_result

  (* `sup (st, lin)` computes the supremum of `lin` over the current feasible region of `st`.

     Returns `Optimal (v, true)` when `v` is a strict (unattained) supremum and
     `Optimal (v, false)` when `v` is attained.

     Raises: `Domain` if a coefficient or constant is non-finite, `Subscript` if
     a variable is out of range, or `BudgetExceeded` if `defaultBudget` is exceeded. *)
  val sup : state * lin -> opt_result

  (* `supWithBudget budget (st, lin)` computes the supremum of `lin` under
     explicit pivot limit `budget`.

     Raises: `Domain` if `budget` has negative fields or an input is non-finite,
     `Subscript` on out-of-range variable, or `BudgetExceeded`. *)
  val supWithBudget : budget -> state * lin -> opt_result

  (* `minimize (st, lin)` constrains `lin` to its infimum when finite and attained, returning `true` iff attained. *)
  val minimize : state * lin -> bool

  (* `maximize (st, lin)` constrains `lin` to its supremum when finite and attained, returning `true` iff attained. *)
  val maximize : state * lin -> bool

  (* `bbInf (st, intVars, lin, eps)` minimizes `lin` with `intVars` constrained to integers by branch-and-bound.

     Prunes branches whose LP lower bound is within `eps` of the current
     incumbent. Returns `SOME (bestVal, assignment)` with integer values for
     `intVars`, or `NONE` if the mixed-integer problem is infeasible or
     unbounded. Restores `st` before returning.

     Raises: `Domain` if an input or `eps` is non-finite, `Subscript` on
     out-of-range variable, or `BudgetExceeded` if `defaultBudget` is exceeded. *)
  val bbInf : state * var list * lin * F.num -> (F.num * (var * F.num) list) option

  (* `bbInfWithBudget budget (st, intVars, lin, eps)` minimizes `lin` under `budget`.

     Behaves like `bbInf` under explicit resource limits `budget`, restoring
     `st` before returning or raising `BudgetExceeded`.

     Raises: `Domain` if `budget` has negative fields or an input is non-finite,
     `Subscript` on out-of-range variable, or `BudgetExceeded`. *)
  val bbInfWithBudget : budget -> state * var list * lin * F.num -> (F.num * (var * F.num) list) option

  (* `project (st, keepVars)` eliminates all variables outside `keepVars` and removes redundant constraints.

     Uses Gaussian elimination for equalities, Fourier-Motzkin elimination for
     inequalities, implicit-equality detection, and entailment-based redundancy
     removal. Does not modify `st`.

     Raises: `Subscript` on out-of-range variable, or `BudgetExceeded` if
     `defaultBudget` is exceeded. *)
  val project : state * var list -> (lin * rel) list

  (* `projectWithBudget budget (st, keepVars)` projects `st` onto `keepVars`
     under explicit resource limits `budget` without modifying `st`.

     Raises: `Domain` if `budget` has negative fields, `Subscript` on
     out-of-range variable, or `BudgetExceeded`. *)
  val projectWithBudget : budget -> state * var list -> (lin * rel) list
end
