(* Sparse and dense linear programming (LP) solver with presolve, equilibration,
   primal/dual simplex, sifting, sparse IPM, warm-start, and block decomposition.

   Features expanded Glop-style presolve and exact primal/dual postsolve, Ruiz
   equilibration, dual and primal revised simplex with steepest-edge pricing,
   Harris two-pass bound-flipping ratio tests, and adaptive sparse LU eta
   updates over `SparseLu`, Glop column-generation sifting for wide LPs,
   Mehrotra predictor-corrector primal-dual sparse IPM over `SparseLdlt` with
   Gondzio centrality correctors and optional crossover, warm-started basis
   reuse, bipartite connected-component LP block decomposition, and exact
   objective and RHS sensitivity ranging.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools `Glop` (`revised_simplex`, `sifting`,
   `preprocessor`, `LPDecomposer`); NAG Mark 31.1 `E04` (`e04mt`, `e04mf`);
   SciPy `scipy.optimize.linprog` (`HiGHS`); COIN-OR `Clp`.

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_MODEL`, `SPARSE_LU`, `SPARSE_LDLT` *)
signature OPT_LP =
sig
  (* Algebraic solver termination outcome shared across all optimization solvers. *)
  datatype status =
      Optimal                (* Proven primal and dual optimal within configured tolerances. *)
    | Infeasible             (* Proven primal infeasible (with Farkas certificate when available). *)
    | Unbounded              (* Proven primal unbounded (with recession ray when available). *)
    | InfeasibleOrUnbounded  (* Dual infeasible with primal feasibility unresolved. *)
    | MaxIter                (* Iteration budget exhausted before achieving tolerance. *)
    | MaxEvals               (* Function evaluation budget exhausted before convergence. *)
    | MaxNodes               (* Branch-and-bound node limit reached before optimality gap closed. *)
    | Stalled                (* Numerical progress stalled before achieving requested tolerance. *)
    | Suboptimal             (* Feasible point returned that does not satisfy full optimality tolerance. *)

  (* Optimization direction for linear, quadratic, conic, and nonlinear objectives. *)
  datatype sense =
      Minimize  (* Minimize the objective value. *)
    | Maximize  (* Maximize the objective value. *)

  (* LP solver algorithm selector. *)
  datatype method =
      DualSimplex    (* Dual revised simplex with steepest-edge pricing and sparse LU eta updates. *)
    | PrimalSimplex  (* Primal revised simplex with elastic Phase-I, steepest-edge pricing, and Harris ratio test. *)
    | Sifting        (* Glop column-generation working-set sifting over dual simplex for wide LPs (`n >> m`). *)
    | Ipm            (* Mehrotra predictor-corrector primal-dual IPM with Gondzio correctors. *)
    | Auto           (* Automatically selects `DualSimplex`, `Sifting`, or `Ipm` based on problem shape. *)

  (* Basis status of a structural variable or constraint slack at a basic solution. *)
  datatype basis_status =
      Basic          (* Variable or slack is in the optimal basis. *)
    | AtLower        (* Nonbasic variable or slack fixed at its finite lower bound. *)
    | AtUpper        (* Nonbasic variable or slack fixed at its finite upper bound. *)
    | FreeSuperbasic (* Nonbasic unbounded variable at zero or interior nonbasic IPM value. *)
    | Fixed          (* Variable or constraint with equal finite lower and upper bounds. *)

  (* Two-sided bounded sparse LP: `sense (c^T x + objOffset)` s.t. `rowLower <= A x <= rowUpper`, `colLower <= x <= colUpper`. *)
  type problem = {
    sense : sense,                (* Optimization direction (`Minimize` or `Maximize`). *)
    c : RealVector.vector,        (* Linear objective coefficients of length `n`. *)
    objOffset : real,             (* Constant additive objective term. *)
    a : SparseMat.f64,            (* Sparse `[m, n]` linear constraint matrix. *)
    rowLower : RealVector.vector, (* Row lower bounds of length `m` (`Real.negInf` for unbounded below). *)
    rowUpper : RealVector.vector, (* Row upper bounds of length `m` (`Real.posInf` for unbounded above). *)
    colLower : RealVector.vector, (* Variable lower bounds of length `n` (`Real.negInf` for unbounded below). *)
    colUpper : RealVector.vector  (* Variable upper bounds of length `n` (`Real.posInf` for unbounded above). *)
  }

  (* Configuration options for LP presolve, equilibration, solver method, tolerances, and limits. *)
  type options = {
    method : method,         (* Solver engine (`DualSimplex`, `PrimalSimplex`, `Sifting`, `Ipm`, or `Auto`). *)
    presolve : bool,         (* Enable presolve reductions and exact primal/dual postsolve. *)
    scale : bool,            (* Enable Ruiz row/column equilibration prior to solving. *)
    crossover : bool,        (* Polish an IPM solution to a basic vertex solution via dual simplex. *)
    tolFeas : real,          (* Primal feasibility tolerance (`> 0.0`). *)
    tolOpt : real,           (* Dual feasibility / optimality tolerance (`> 0.0`). *)
    tolGap : real,           (* Relative primal-dual gap tolerance for IPM (`> 0.0`). *)
    maxIter : int,           (* Maximum simplex pivots or IPM iterations (`> 0`). *)
    refactorFreq : int,      (* Basis refactorization period in revised simplex (`> 0`). *)
    limits : OptLimits.t     (* Pre-allocation dimension, nonzero, and iteration limits. *)
  }

  (* Prior variable and constraint slack basis statuses for warm-started simplex solves. *)
  type warm_basis = {
    colStatus : basis_status vector, (* Prior basis status for each structural variable (`0..n-1`). *)
    rowStatus : basis_status vector  (* Prior basis status for each constraint slack (`0..m-1`). *)
  }

  (* Exact basis-preserving objective and RHS sensitivity intervals. *)
  type ranging = {
    objLower : RealVector.vector, (* Minimum `c[j]` preserving current optimal basis (`Real.negInf` if unbounded). *)
    objUpper : RealVector.vector, (* Maximum `c[j]` preserving current optimal basis (`Real.posInf` if unbounded). *)
    rhsLower : RealVector.vector, (* Minimum shift in active RHS `i` preserving basis feasibility. *)
    rhsUpper : RealVector.vector  (* Maximum shift in active RHS `i` preserving basis feasibility. *)
  }

  (* Complete LP primal/dual solution, residuals, basis status, and infeasibility/unbounded rays.

     For `Minimize`, dual multipliers satisfy `A^T y + z = c` with `y[i] >= 0`
     at active `rowLower`, `y[i] <= 0` at active `rowUpper`, `z[j] >= 0` at
     active `colLower`, and `z[j] <= 0` at active `colUpper`. For `Maximize`,
     `y` and `z` are negated so `A^T y + z = c` holds with positive shadow prices
     on upper bounds. *)
  type solution = {
    status : status,                      (* Solver termination status. *)
    objVal : real,                        (* Objective value `c^T x + objOffset` at `x`. *)
    x : RealVector.vector,                (* Primal variable vector of length `n`. *)
    y : RealVector.vector,                (* Row dual shadow prices of length `m`. *)
    z : RealVector.vector,                (* Variable reduced costs of length `n`. *)
    rowActivity : RealVector.vector,      (* Constraint activities `A x` of length `m`. *)
    colStatus : basis_status vector,      (* Basis status for each variable (`0..n-1`). *)
    rowStatus : basis_status vector,      (* Basis status for each constraint slack (`0..m-1`). *)
    primalRes : real,                     (* Maximum primal bound/constraint violation. *)
    dualRes : real,                       (* Maximum dual stationarity violation `||A^T y + z - c||_inf`. *)
    dualityGap : real,                    (* Relative primal-dual objective gap. *)
    iterations : int,                     (* Total simplex pivots or IPM iterations performed. *)
    presolveElimRows : int,               (* Number of constraints eliminated by presolve. *)
    presolveElimCols : int,               (* Number of variables eliminated by presolve. *)
    infeasibleRay : RealVector.vector option, (* Farkas ray `y` certifying `Infeasible` when available. *)
    unboundedRay : RealVector.vector option   (* Recession ray `d` certifying `Unbounded` when available. *)
  }

  (* Default LP options (`Auto`, presolve/scale/crossover enabled, `tol = 1e~8`, `maxIter = 5000`). *)
  val defaultOptions : options

  (* `statusToString st` returns a human-readable string label for termination status `st`. *)
  val statusToString : status -> string

  (* `solve opts prob` solves sparse linear program `prob` under options `opts`.

     Equivalents: NAG `e04mt` / `e04mf`; SciPy `scipy.optimize.linprog`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val solve : options -> problem -> solution

  (* `solveDense opts spec` converts dense `[m, n]` constraint matrix `a` to sparse form and solves the LP.

     Raises: `OptError.Error` on invalid shapes, non-finite inputs, options, or limits. *)
  val solveDense : options -> {
    sense : sense,
    c : RealVector.vector,
    a : Tensor.f64,
    rowLower : RealVector.vector,
    rowUpper : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector
  } -> solution

  (* `sensitivity (prob, sol)` computes exact allowable objective and RHS ranges around optimal basic `sol`.

     Raises: `OptError.Error` (`InvalidModel`, `ShapeMismatch`, or `SingularKkt`) if `sol` is not optimal or lacks a valid basis. *)
  val sensitivity : problem * solution -> ranging

  (* `solveWarmStart opts basisOpt prob` solves `prob` reusing prior basis `basisOpt` when compatible.

     Falls back smoothly to a fresh crash basis if `basisOpt` is `NONE`, has
     mismatched dimensions, or induces a rank-deficient basis matrix.

     Equivalents: Google OR-Tools `Glop` incremental simplex warm-start.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val solveWarmStart : options -> warm_basis option -> problem -> solution

  (* `decompose prob` partitions `prob` into independent variable-constraint connected blocks.

     Uses bipartite union-find over the sparsity pattern of `a`, returning
     `(colIndices, rowIndices, subProblem)` for each connected component.

     Equivalents: Google OR-Tools `LPDecomposer`.

     Raises: `OptError.Error` (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val decompose : problem -> {blocks : (int vector * int vector * problem) list}

  (* `solveDecomposed opts prob` decomposes `prob` into independent blocks and stitches their solutions.

     Solves each block independently via `solve`, combining primal/dual vectors,
     basis statuses, and objective values, or propagating `Infeasible` /
     `Unbounded` certificates.

     Equivalents: Google OR-Tools `LPDecomposer` independent block solve.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val solveDecomposed : options -> problem -> solution
end
