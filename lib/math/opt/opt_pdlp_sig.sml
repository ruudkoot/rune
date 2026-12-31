(* Matrix-free first-order Primal-Dual Hybrid Gradient (PDLP) solver for sparse
   linear programs and diagonal convex quadratic programs.

   Solves general two-sided bounded sparse LPs and diagonal convex QPs using
   Chambolle-Pock primal-dual iterations over matrix-free CSR/CSC SpMV without
   matrix factorization. Supports Ruiz L-infinity and Pock-Chambolle diagonal
   rescaling, adaptive and Malitsky-Pock line searches, adaptive and fixed
   restarts with primal-weight updates, optional Halpern anchoring, all three
   OR-Tools optimality norms, and certified Farkas and recession rays.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/pdlp`
   (`PrimalDualHybridGradient`, `QuadraticProgram`,
   `PrimalDualHybridGradientParams`).

   See also: `OPT_LP`, `OPT_QP`, `OPT_ERROR`, `OPT_LIMITS`, `SPARSE_MAT` *)
signature OPT_PDLP =
sig
  (* Algebraic solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization direction shared with `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Norm used to evaluate primal and dual optimality residuals. *)
  datatype optimality_norm =
      L2                (* Euclidean L2 norm matching OR-Tools `OPTIMALITY_NORM_L2`. *)
    | LInf              (* Infinity norm matching OR-Tools `OPTIMALITY_NORM_L_INF`. *)
    | LInfComponentwise (* Componentwise relative infinity norm matching `OPTIMALITY_NORM_L_INF_COMPONENTWISE`. *)

  (* Step-size update strategy for PDHG iterations. *)
  datatype step_rule =
      AdaptiveLinesearch (* Adaptive step-size heuristic from Applegate et al. (2021). *)
    | MalitskyPock       (* Backtracking line search from Malitsky and Pock (2016). *)
    | ConstantStep       (* Fixed step size derived from power-iteration estimate of `||A||_2`. *)

  (* Restart policy governing ergodic-average resets and primal-weight updates. *)
  datatype restart_scheme =
      AdaptiveRestart      (* Adaptive KKT-decay and artificial restart heuristic. *)
    | FixedFrequency of int (* Deterministic restart every `k` iterations (`k > 0`). *)
    | NoRestart            (* Disables restarts and maintains a continuous ergodic average. *)

  (* Two-sided bounded sparse LP or diagonal convex QP problem specification.

     Represents `sense (0.5 * sum_j q_j x_j^2 + c^T x + objOffset)` subject to
     `rowLower <= A x <= rowUpper` and `colLower <= x <= colUpper`. Supplying
     `q = NONE` specifies a pure linear program; when `q = SOME qVec`, convexity
     requires `qVec[j] >= 0.0` for `Minimize` and `qVec[j] <= 0.0` for
     `Maximize`. *)
  type problem = {
    sense : sense,                    (* Optimization direction (`Minimize` or `Maximize`). *)
    q : RealVector.vector option,     (* Optional diagonal quadratic coefficients of length `n` (`NONE` for LP). *)
    c : RealVector.vector,            (* Linear objective coefficients of length `n`. *)
    objOffset : real,                 (* Constant additive objective term. *)
    a : SparseMat.f64,                (* Sparse `[m, n]` linear constraint matrix. *)
    rowLower : RealVector.vector,     (* Row lower bounds of length `m` (`Real.negInf` if unbounded below). *)
    rowUpper : RealVector.vector,     (* Row upper bounds of length `m` (`Real.posInf` if unbounded above). *)
    colLower : RealVector.vector,     (* Variable lower bounds of length `n` (`Real.negInf` if unbounded below). *)
    colUpper : RealVector.vector      (* Variable upper bounds of length `n` (`Real.posInf` if unbounded above). *)
  }

  (* Configuration parameters for PDLP tolerances, scaling, step rule, restarts, and limits. *)
  type options = {
    norm : optimality_norm,    (* Optimality norm (`L2`, `LInf`, or `LInfComponentwise`). *)
    epsPrimalAbs : real,       (* Absolute primal residual tolerance (`>= 0.0`). *)
    epsPrimalRel : real,       (* Relative primal residual tolerance (`>= 0.0`). *)
    epsDualAbs : real,         (* Absolute dual residual tolerance (`>= 0.0`). *)
    epsDualRel : real,         (* Relative dual residual tolerance (`>= 0.0`). *)
    epsGapAbs : real,          (* Absolute primal-dual objective gap tolerance (`>= 0.0`). *)
    epsGapRel : real,          (* Relative primal-dual objective gap tolerance (`>= 0.0`). *)
    epsPrimalInfeas : real,    (* Dual-ray tolerance for certifying primal infeasibility (`>= 0.0`). *)
    epsDualInfeas : real,      (* Primal-ray tolerance for certifying dual infeasibility (`>= 0.0`). *)
    stepRule : step_rule,      (* PDHG step-size rule (`AdaptiveLinesearch`, `MalitskyPock`, or `ConstantStep`). *)
    restartScheme : restart_scheme, (* Restart scheme (`AdaptiveRestart`, `FixedFrequency k`, or `NoRestart`). *)
    ruizIters : int,           (* Number of alternating Ruiz L-infinity equilibration passes (`>= 0`). *)
    usePockChambolle : bool,   (* Enable Pock-Chambolle diagonal rescaling after Ruiz equilibration. *)
    pockChambolleAlpha : real, (* Exponent `alpha` in `[0.0, 2.0]` for Pock-Chambolle rescaling. *)
    halpernWeight : real,      (* Halpern anchor weight in `[0.0, 1.0]` (`0.0` disables anchoring). *)
    maxIter : int,             (* Maximum number of PDHG iterations (`> 0`). *)
    maxKktPasses : int,        (* Maximum number of full KKT matrix passes (`> 0`). *)
    checkInterval : int,       (* Iteration period between termination and adaptive-restart checks (`> 0`). *)
    limits : OptLimits.t       (* Pre-allocation dimension, nonzero, and iteration resource bounds. *)
  }

  (* Primal-dual PDLP solution record with residuals, work counters, and rays.

     For `Minimize`, reduced costs satisfy `q * x + c - A^T y - reducedCosts = 0`
     with `y[i] >= 0` at active `rowLower` and `y[i] <= 0` at active `rowUpper`.
     For `Maximize`, `y` and `reducedCosts` are negated so the same stationarity
     relation holds with positive shadow prices on upper bounds. *)
  type solution = {
    status : status,                          (* Solver termination status. *)
    objVal : real,                            (* Primal objective value at `x`. *)
    dualObjVal : real,                        (* Dual objective value at `(x, y)`. *)
    x : RealVector.vector,                    (* Primal variable vector of length `n`. *)
    y : RealVector.vector,                    (* Dual constraint multiplier vector of length `m`. *)
    reducedCosts : RealVector.vector,         (* Reduced cost vector `q * x + c - A^T y` of length `n`. *)
    primalRes : real,                         (* Primal residual measured under the configured optimality norm. *)
    dualRes : real,                           (* Dual residual measured under the configured optimality norm. *)
    dualityGap : real,                        (* Relative primal-dual objective gap `|P - D| / (1 + |P| + |D|)`. *)
    iterations : int,                         (* Total accepted PDHG iterations performed. *)
    kktPasses : int,                          (* Total KKT matrix passes including rejected line-search steps. *)
    restarts : int,                           (* Total number of restarts executed. *)
    infeasibleRay : RealVector.vector option, (* Unit L-infinity Farkas dual ray certifying `Infeasible`. *)
    unboundedRay : RealVector.vector option   (* Unit L-infinity recession ray certifying `Unbounded`. *)
  }

  (* Default PDLP options (`L2`, `1e~6` tolerances, `AdaptiveLinesearch`, `AdaptiveRestart`, 10 Ruiz passes). *)
  val defaultOptions : options

  (* `solve opts prob` solves sparse LP or diagonal convex QP `prob` from a projected zero start.

     Equivalents: Google OR-Tools `operations_research::pdlp::PrimalDualHybridGradient`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`,
     `NonFiniteInput`, `NonConvexProblem`, or `LimitExceeded`). *)
  val solve : options -> problem -> solution

  (* `solveFromStart opts {x0, y0} prob` solves `prob` warm-started from projected `(x0, y0)`.

     Initial vectors are projected onto primal variable bounds and the dual cone
     before rescaling and iteration.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`,
     `NonFiniteInput`, `NonConvexProblem`, or `LimitExceeded`). *)
  val solveFromStart : options -> {x0 : RealVector.vector, y0 : RealVector.vector} -> problem -> solution

  (* `solveLp opts prob` solves pure linear program `prob` using PDLP.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`,
     `NonFiniteInput`, or `LimitExceeded`). *)
  val solveLp : options -> OptLp.problem -> solution
end
