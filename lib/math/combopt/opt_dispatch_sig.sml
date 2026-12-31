(* Multi-backend optimization dispatcher (`OptDispatch`) uniting all pure-SML
   solvers over `OptModel.t` with automatic routing, IIS, and warm sessions.

   Sits cleanly above `lib/math/opt`, `lib/math/cpsat`, and `lib/graph` to
   dispatch `OptModel.t` across Glop simplex, PDLP, IPM, branch-and-cut MILP,
   CP-SAT, BOP, exact min-cost flow, QP, SOCP, SDP, NLP, and MINLP without
   introducing cyclic dependencies or mutable handle state.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/math_opt/solvers`
   (`glop_solver`, `pdlp_solver`, `cp_sat_solver`, `min_cost_flow_solver`).

   See also: `OPT_MODEL`, `OPT_IIS`, `OPT_LP`, `OPT_PDLP`, `OPT_MILP`, `CP_SOLVER`, `BOP`, `GRAPH_FLOW_INT` *)
signature OPT_DISPATCH =
sig
  (* ---- Backend Selectors & Configuration ---- *)

  (* Pure-SML optimization solver backend selector for `OptModel.t`. *)
  datatype backend =
      BackendAuto        (* Automatically classify `OptModel.t` and pick the tightest solver backend. *)
    | BackendGlop        (* Revised dual/primal simplex LP solver (`OptLp`) with basis warm-start. *)
    | BackendPdlp        (* Matrix-free first-order PDHG solver (`OptPdlp`) for sparse LPs and diagonal QPs. *)
    | BackendIpm         (* Mehrotra predictor-corrector interior-point LP solver (`OptLp.Ipm`). *)
    | BackendMilp        (* Branch-and-cut MILP solver (`OptMilp`) with indicators, SOS1/2, and callbacks. *)
    | BackendCpSat       (* LCG CP-SAT solver (`CpSolver`) with native indicator enforcement and SOS encodings. *)
    | BackendBop         (* Pure 0-1 linear integer portfolio optimizer (`Bop`). *)
    | BackendMinCostFlow (* Exact `IntInf.int` network-flow LP solver over `GraphFlowInt.minCostFlow`. *)
    | BackendQp          (* Sparse/dense quadratic programming solver (`OptQp`). *)
    | BackendSocp        (* Second-order cone and convex QCQP solver (`OptSocp`). *)
    | BackendSdp         (* Semidefinite and BMI-SDP solver (`OptSdp`). *)
    | BackendNlp         (* Smooth nonlinear programming solver (`OptNlp`). *)
    | BackendMinlp       (* Mixed-integer nonlinear and MIQP solver (`OptMinlp`). *)

  (* Configuration options and resource ceilings for multi-backend dispatch. *)
  type options = {
    backend : backend,                                       (* Requested backend or `BackendAuto`. *)
    limits : OptLimits.t,                                    (* Pre-allocation and iteration bounds for `lib/math/opt`. *)
    cpLimits : CpSatLimits.t,                                (* Resource and search ceilings for `CpSolver` and `Bop`. *)
    maxTimeSteps : int,                                      (* Maximum solver iterations or IIS checks (`> 0`). *)
    maxConflicts : int,                                      (* Maximum CDCL/LCG conflicts for CP-SAT and BOP (`> 0`). *)
    scaleFactor : int,                                       (* Integer scaling factor for fractional CP-SAT/MCF terms (`> 0`). *)
    enableNetworkDetection : bool,                           (* Allow `BackendAuto` to route pure network LPs to `BackendMinCostFlow`. *)
    (* Optional pure functional MIP/LP solver callback. *)
    callback : (OptModel.callback_event -> OptModel.callback_action) option
  }

  (* Immutable incremental solve session caching model state and warm-start basis/primal hints. *)
  type session

  (* Default dispatch options (`BackendAuto`, network detection enabled, `scaleFactor = 1000`). *)
  val defaultOptions : options

  (* ---- Backend Introspection & Classification ---- *)

  (* `backendName b` returns the canonical lowercase identifier string for backend `b`. *)
  val backendName : backend -> string

  (* `isNetworkFlowLp m` returns `true` iff `m` is a pure network-flow incidence LP with finite integral capacities.

     Detects sign-normalizable incidence matrices where each column has at most
     one `+1` and one `-1` after row sign normalization, linear objective, and
     finite integral variable bounds and RHS values. *)
  val isNetworkFlowLp : OptModel.t -> bool

  (* `selectBackend m` automatically classifies `m` and selects the recommended pure-SML backend.

     Routes pure network-flow LPs to `BackendMinCostFlow`, huge sparse LPs to
     `BackendPdlp`, general LPs to `BackendGlop`, pure 0-1 MIPs to `BackendBop`,
     pure integer/indicator/SOS models to `BackendCpSat`, mixed continuous MILPs
     to `BackendMilp`, and conic/nonlinear models to their matching engines. *)
  val selectBackend : OptModel.t -> backend

  (* ---- Solving, Pluggable Backend & IIS ---- *)

  (* `solve opts m` validates `opts` and solves `m` using the configured or auto-selected backend.

     Equivalents: Google OR-Tools `MathOpt` (`Solve`).

     Raises: `OptError.Error` (`InvalidConfig`, `UnsupportedProblemClass`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val solve : options -> OptModel.t -> OptModel.solution

  (* `asBackend opts` constructs an acyclic `OptModel.backend` adapter record for `OptModel.solveWithBackend`.

     Raises: `OptError.Error` (`InvalidConfig` or `LimitExceeded`) if `opts` is invalid. *)
  val asBackend : options -> OptModel.backend

  (* `computeIis opts m` extracts a verified minimal or bounded infeasible subsystem for `m`.

     Uses `OptIis.compute` for LP and mixed continuous MILP models, and CP-SAT
     assumption-based UNSAT core extraction with minimality filtering for pure
     integer and CP-SAT models.

     Equivalents: Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystem`).

     Raises: `OptError.Error` (`InvalidConfig`, `UnsupportedProblemClass`, or `LimitExceeded`). *)
  val computeIis : options -> OptModel.t -> OptIis.iis

  (* ---- Immutable Incremental Sessions ---- *)

  (* `newSession opts m` validates `opts` and creates an immutable incremental session for `m`.

     Equivalents: Google OR-Tools `MathOpt` (`NewIncrementalSolver`).

     Raises: `OptError.Error` (`InvalidConfig` or `LimitExceeded`) if `opts` is invalid. *)
  val newSession : options -> OptModel.t -> session

  (* `sessionModel sess` returns the current immutable `OptModel.t` held by `sess`. *)
  val sessionModel : session -> OptModel.t

  (* `sessionBackend sess` returns the resolved concrete backend currently active for `sess`. *)
  val sessionBackend : session -> backend

  (* `solveSession sess` solves the session's model reusing cached warm-start state, returning `(sol, sess')`.

     Updates the cached simplex basis, primal solution, and dual vector inside
     the returned immutable `sess'` with zero exposed mutable references.

     Raises: `OptError.Error` on model validation, class mismatch, or limit failures. *)
  val solveSession : session -> OptModel.solution * session

  (* `updateAndSolve (edits, sess)` applies `edits` via `OptModel.applyEdits` and re-solves with warm-start reuse.

     Preserves compatible simplex basis and primal/dual warm hints across
     variable/constraint additions, bound updates, and objective edits.

     Equivalents: Google OR-Tools `MathOpt` incremental `Update` and `Solve`.

     Raises: `OptError.Error` on invalid edits, model validation, class mismatch, or limit failures. *)
  val updateAndSolve : OptModel.model_edit list * session -> OptModel.solution * session
end
