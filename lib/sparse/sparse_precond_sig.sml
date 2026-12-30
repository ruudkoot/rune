(* Sparse matrix preconditioners including Jacobi, Block Jacobi, SOR/SSOR,
   IC(0)/MIC/ICT, ILU(0)/ILU(k)/ILUT/ILUTP, matrix-free Chebyshev polynomials,
   SPAI approximate inverses, Ruge-Stuben and Smoothed Aggregation AMG, and
   overlapping Additive / Restricted Additive Schwarz domain decomposition.

   Equivalents: NAG Mark 31.1 `F11` (`f11d*`), SciPy `scipy.sparse.linalg.spilu`,
   PyAMG `ruge_stuben_solver` and `smoothed_aggregation_solver`, Hypre
   `BoomerAMG`, Trilinos `Ifpack2` and `MueLu`, PETSc `PC` (`PCASM`, `PCRAS`).

   Area: Numerical computing and statistics *)
signature SPARSE_PRECOND =
sig
  (* Algebraic multigrid coarsening and prolongation strategy. *)
  datatype amg_method =
      AmgClassical            (* Ruge-Stuben two-pass C/F splitting and classical interpolation. *)
    | AmgSmoothedAggregation  (* Vanek-Mandel-Brezina greedy aggregates and Jacobi-smoothed prolongator. *)

  (* Algebraic multigrid cycling schedule. *)
  datatype amg_cycle =
      VCycle  (* Standard V(pre, post)-cycle recursion down to the coarsest level. *)
    | WCycle  (* W-cycle performing two coarse-grid recursive visits per level. *)
    | FCycle  (* Full multigrid F-cycle visiting coarser grids before each V-cycle. *)

  (* Level relaxation smoother used in AMG pre- and post-smoothing steps. *)
  datatype amg_smoother =
      SmoothJacobi            (* Damped Jacobi relaxation using the diagonal inverse. *)
    | SmoothGaussSeidel       (* Forward pre-smoothing and backward post-smoothing Gauss-Seidel sweeps. *)
    | SmoothSsor of real      (* Symmetric successive over-relaxation sweep with damping factor omega. *)
    | SmoothChebyshev of int  (* Matrix-free degree-d Chebyshev polynomial smoother. *)

  (* Configuration parameters governing AMG setup and cycling. *)
  type amg_options = {
    method : amg_method,      (* Coarsening and prolongation scheme (`AmgClassical` or `AmgSmoothedAggregation`). *)
    cycle : amg_cycle,        (* Multigrid cycle schedule (`VCycle`, `WCycle`, or `FCycle`). *)
    theta : real,             (* Strength-of-connection threshold in `(0.0, 1.0)`. *)
    omega : real,             (* Damping weight for Jacobi smoothing and prolongator smoothing. *)
    smoother : amg_smoother,  (* Level smoother choice. *)
    preSmooth : int,          (* Number of pre-smoothing sweeps per level (`>= 0`). *)
    postSmooth : int,         (* Number of post-smoothing sweeps per level (`>= 0`). *)
    maxLevels : int,          (* Maximum number of hierarchy levels (`>= 1`). *)
    coarseSize : int          (* Direct-solve coarsest grid size threshold (`>= 1`). *)
  }

  (* Default AMG configuration (`AmgSmoothedAggregation`, `VCycle`, `theta = 0.25`, `omega = 4.0 / 3.0`). *)
  val defaultAmgOptions : amg_options

  (* Subdomain combination scheme for overlapping Schwarz domain decomposition (`f11d*`). *)
  datatype schwarz_variant =
      SchwarzAdditive        (* Additive Schwarz `sum_k R_k^T A_k^-1 R_k` (symmetric for SPD `A`). *)
    | SchwarzRestricted      (* Restricted Additive Schwarz (RAS) `sum_k R_{k,0}^T A_k^-1 R_k`. *)
    | SchwarzMultiplicative  (* Multiplicative Schwarz updating residuals sequentially across subdomains. *)

  (* Local subdomain solver used inside Additive / Restricted / Multiplicative Schwarz. *)
  datatype schwarz_local_solver =
      SchwarzLu    (* Direct sparse LU factorization (`SparseLu`) on each local subdomain block. *)
    | SchwarzChol  (* Direct sparse Cholesky (`SparseChol`) with `SparseLu` fallback if non-SPD. *)
    | SchwarzIlu0  (* Zero-fill incomplete LU (`PrecondIlu0`) on each local subdomain block. *)

  (* Configuration parameters governing overlapping Schwarz domain decomposition. *)
  type schwarz_options = {
    numSubdomains : int,                (* Target number of disjoint base subdomains `p >= 1`. *)
    overlap : int,                      (* Algebraic graph-distance overlap layers `delta >= 0`. *)
    variant : schwarz_variant,          (* Subdomain update scheme (`SchwarzAdditive`, `SchwarzRestricted`, or `SchwarzMultiplicative`). *)
    localSolver : schwarz_local_solver, (* Local subdomain solver (`SchwarzLu`, `SchwarzChol`, or `SchwarzIlu0`). *)
    coarseCorrection : bool,            (* Enable two-level Nicolaides/Galerkin coarse-grid correction. *)
    limits : SparseLimits.t             (* Resource limits bounding overlap growth and local factor fill. *)
  }

  (* Default Schwarz configuration (`numSubdomains = 4`, `overlap = 1`, `SchwarzRestricted`, `SchwarzLu`, `coarseCorrection = false`). *)
  val defaultSchwarzOptions : schwarz_options

  (* Preconditioner specification covering stationary, incomplete, polynomial, SPAI, AMG, and Schwarz methods. *)
  datatype precond_spec =
      PrecondNone                                                          (* Identity no-op preconditioner. *)
    | PrecondJacobi                                                        (* Point diagonal Jacobi preconditioner `D^-1`. *)
    | PrecondBlockJacobi of int                                            (* Contiguous dense block-diagonal Jacobi with given block size. *)
    | PrecondSor of real                                                   (* Forward successive over-relaxation with parameter omega in `(0, 2)`. *)
    | PrecondSsor of real                                                  (* Symmetric successive over-relaxation with parameter omega in `(0, 2)`. *)
    | PrecondIc0                                                           (* Zero-fill incomplete Cholesky `IC(0)` with diagonal shift fallback. *)
    | PrecondMic of {diagShift : real}                                     (* Modified incomplete Cholesky preserving row sums. *)
    | PrecondIct of {dropTol : real, fillFactor : real, diagShift : real}  (* Dual-threshold incomplete Cholesky `ICT`. *)
    | PrecondIlu0                                                          (* Zero-fill incomplete LU `ILU(0)` on CSR sparsity pattern. *)
    | PrecondIluk of {level : int}                                         (* Level-of-fill incomplete LU `ILU(k)` for `level >= 0`. *)
    | PrecondIlut of {dropTol : real, fillFactor : real}                   (* Dual-threshold incomplete LU `ILUT`. *)
    | PrecondIlutp of {dropTol : real, fillFactor : real, pivTol : real}   (* Dual-threshold incomplete LU with column pivoting `ILUTP`. *)
    | PrecondChebyshev of {degree : int, eigMin : real option, eigMax : real option}  (* Polynomial Chebyshev preconditioner. *)
    | PrecondSpai of {maxFill : int, eps : real}                           (* Sparse approximate inverse minimizing Frobenius residual via QR/least-squares. *)
    | PrecondAmg of amg_options                                            (* Algebraic multigrid V/W/F-cycle preconditioner. *)
    | PrecondSchwarz of schwarz_options                                    (* Overlapping Additive, Restricted, or Multiplicative Schwarz preconditioner. *)

  (* Opaque algebraic multigrid hierarchy storing level operators, transfers, smoothers, and coarse solver. *)
  type 'a amg_hierarchy

  (* Opaque overlapping Schwarz preconditioner storing subdomains, local solvers, and optional coarse operator. *)
  type 'a schwarz_precond

  (* ---- AMG Hierarchy Construction, Inspection & Application ---- *)

  (* `setupAmg opts a` constructs an algebraic multigrid hierarchy for square matrix `a`.

     Supports `F64`, `F32`, `C128`, and `C64` matrices and factors the coarsest
     grid with `SparseDirect.factorize`.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `NonFiniteInput`, or `InvalidOption`). *)
  val setupAmg : amg_options -> 'a SparseMat.t -> 'a amg_hierarchy

  (* `amgLevels h` returns the number of grid levels in hierarchy `h`. *)
  val amgLevels : 'a amg_hierarchy -> int

  (* `gridComplexity h` returns the sum of unknowns across all levels divided by fine-level unknowns. *)
  val gridComplexity : 'a amg_hierarchy -> real

  (* `operatorComplexity h` returns the sum of matrix non-zeros across all levels divided by fine-level non-zeros. *)
  val operatorComplexity : 'a amg_hierarchy -> real

  (* `amgLevelSizes h` returns `{rows, nnz}` for each level from finest to coarsest. *)
  val amgLevelSizes : 'a amg_hierarchy -> {rows : int, nnz : int} list

  (* `amgAsLinearOp h` wraps AMG cycle application `h` as a `'a LinearOp.t` preconditioner. *)
  val amgAsLinearOp : 'a amg_hierarchy -> 'a LinearOp.t

  (* `amgSolve (h, b)` applies one AMG cycle to right-hand side vector `b` starting from zero initial guess.

     Raises: `SparseError.Error` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val amgSolve : 'a amg_hierarchy * 'a Tensor.t -> 'a Tensor.t

  (* ---- Overlapping Additive / Restricted Additive Schwarz (`F11`) ---- *)

  (* `setupSchwarz opts a` builds an overlapping Additive, Restricted, or Multiplicative Schwarz preconditioner for `a`.

     Partitions the symmetrized graph via `SparseOrder`, expands algebraic overlap
     layers, factors subdomain blocks, and optionally builds a Nicolaides coarse solver.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `NonFiniteInput`,
     `InvalidOption`, `LimitExceeded`, `FillLimitExceeded`, or `SingularMatrix`). *)
  val setupSchwarz : schwarz_options -> 'a SparseMat.t -> 'a schwarz_precond

  (* `schwarzSubdomains sp` returns the number of non-empty subdomains in `sp`. *)
  val schwarzSubdomains : 'a schwarz_precond -> int

  (* `schwarzSubdomainSizes sp` returns `{owned, extended}` vertex counts for each subdomain in `sp`. *)
  val schwarzSubdomainSizes : 'a schwarz_precond -> {owned : int, extended : int} list

  (* `schwarzAsLinearOp sp` wraps Schwarz preconditioner `sp` as a `'a LinearOp.t`. *)
  val schwarzAsLinearOp : 'a schwarz_precond -> 'a LinearOp.t

  (* `schwarzSolve (sp, b)` applies overlapping Schwarz preconditioner `sp` to vector `b`.

     Raises: `SparseError.Error` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val schwarzSolve : 'a schwarz_precond * 'a Tensor.t -> 'a Tensor.t

  (* ---- General Preconditioner Builders ---- *)

  (* `build spec a` constructs preconditioner `M^-1` for square matrix `a` as a `'a LinearOp.t`.

     Supports `F64`, `F32`, `C128`, and `C64` matrices and fast-fails on non-finite entries.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `NonFiniteInput`,
     `InvalidOption`, or `Breakdown`). *)
  val build : precond_spec -> 'a SparseMat.t -> 'a LinearOp.t

  (* `buildChebyshev opts linOp` constructs a matrix-free degree-`d` Chebyshev preconditioner for square `linOp`.

     Estimates `[eigMin, eigMax]` via Lanczos/power iteration when omitted.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`). *)
  val buildChebyshev : {degree : int, eigMin : real option, eigMax : real option} -> 'a LinearOp.t -> 'a LinearOp.t
end
