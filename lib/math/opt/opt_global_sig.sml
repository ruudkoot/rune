(* Global optimization solvers covering NAG Chapter `E05` and modern stochastic
   and Bayesian global optimization methods:
   - Deterministic Multi-Level Coordinate Search (`mcs`, `e05jb`, Huyer-Neumaier)
     with golden-ratio box splitting and local polish,
   - Particle Swarm Optimization (`pso`, `e05sa`/`e05sb`) with explicit
     `Random` generator state, Clerc-Kennedy constriction factor, adaptive
     inertia, and optional local polish,
   - Multi-Start Constrained Local Optimization (`multiStart`, `e05uc`) combining
     `Qmc` Sobol/Latin Hypercube designs, basin clustering, and `OptNlp.sqp`/`ipm`,
   - Differential Evolution (`diffEvol`: `DE/best/1/bin`, `DE/rand/1/bin`, and
     adaptive `JADE`),
   - Dual Annealing (`dualAnnealing`: Tsallis generalized simulated annealing
     with local polish),
   - Standalone Gaussian Process Bayesian Optimization (`bayesOpt`: Matern-5/2
     GP surrogate with Expected Improvement or Upper Confidence Bound over `Qmc`).

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E05` (`e05jb` MCS, `e05sa`/`e05sb` PSO,
   `e05uc` multi-start SQP); SciPy `scipy.optimize` (`differential_evolution`,
   `dual_annealing`); Huyer & Neumaier (1999) `MCS`.

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_NLP`, `OPT_DFO`, `QMC`, `RANDOM` *)
signature OPT_GLOBAL =
sig
  (* Solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization direction shared with `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Differential Evolution mutation and adaptation strategy. *)
  datatype de_strategy =
      DeBest1Bin  (* Classic `DE/best/1/bin` strategy. *)
    | DeRand1Bin  (* Classic `DE/rand/1/bin` strategy. *)
    | Jade        (* Adaptive `JADE` (`DE/current-to-pbest/1/bin` with external archive). *)

  (* Acquisition function for Gaussian Process Bayesian Optimization (`bayesOpt`). *)
  datatype acquisition =
      ExpectedImprovement of real   (* Expected Improvement `EI(x)` with exploration parameter `xi >= 0.0`. *)
    | UpperConfidenceBound of real  (* Lower/Upper Confidence Bound with exploration multiplier `kappa > 0.0`. *)

  (* Initial design generator for `multiStart` and `bayesOpt`. *)
  datatype design =
      SobolDesign  (* Deterministic/scrambled `Qmc.Sobol` low-discrepancy design. *)
    | LhsDesign    (* Stratified `Qmc.latinHypercube` design. *)

  (* Box-constrained global optimization problem with optional nonlinear inequality/equality constraints. *)
  type box_problem = {
    sense : sense,                                            (* Optimization direction (`Minimize` or `Maximize`). *)
    lower : RealVector.vector,                                (* Finite variable lower bounds of length `n`. *)
    upper : RealVector.vector,                                (* Finite variable upper bounds of length `n`. *)
    evalObj : RealVector.vector -> real,                      (* Objective function `f(x)`. *)
    evalCon : (RealVector.vector -> RealVector.vector) option,(* Optional constraint vector `c(x)` for constrained `pso`. *)
    conLower : RealVector.vector option,                      (* Optional lower bounds for `c(x)`. *)
    conUpper : RealVector.vector option                       (* Optional upper bounds for `c(x)`. *)
  }

  (* Unified solution record returned by global optimization routines. *)
  type solution = {
    status : status,           (* Solver termination status. *)
    objVal : real,             (* Best objective value discovered at `x`. *)
    x : RealVector.vector,     (* Best global solution vector of length `n`. *)
    primalRes : real,          (* Maximum bound or constraint violation at `x`. *)
    funcEvals : int,           (* Total objective evaluations performed. *)
    iterations : int,          (* Total outer sweeps, generations, or BO iterations performed. *)
    rng : Random.gen option    (* Updated RNG state for stochastic solvers (`NONE` for deterministic `mcs`). *)
  }

  (* Multi-start constrained optimization solution reporting global best and all distinct local optima. *)
  type multistart_solution = {
    best : OptNlp.solution,            (* Best feasible local optimum discovered across all starts. *)
    localOptima : OptNlp.solution list,(* Distinct local optima found (deduplicated by proximity). *)
    startsTried : int,                 (* Number of local NLP runs executed. *)
    totalFuncEvals : int               (* Aggregate objective evaluations across sampling and local runs. *)
  }

  (* Configuration options for Multi-Level Coordinate Search (`mcs`, `e05jb`). *)
  type mcs_options = {
    maxLevels : int,       (* Maximum box splitting depth `sMax >= 3`. *)
    maxFuncEvals : int,    (* Maximum objective evaluations (`> 0`). *)
    localPolish : bool,    (* Run local BOBYQA polish from deep candidate boxes. *)
    tol : real,            (* Stopping tolerance for local polish (`> 0.0`). *)
    limits : OptLimits.t   (* Pre-allocation dimension and evaluation limits. *)
  }

  (* Configuration options for Particle Swarm Optimization (`pso`, `e05sa`/`e05sb`). *)
  type pso_options = {
    swarmSize : int,        (* Number of particles (`>= 4`). *)
    maxIter : int,          (* Maximum swarm generations (`> 0`). *)
    maxFuncEvals : int,     (* Maximum objective evaluations (`> 0`). *)
    useConstriction : bool, (* Enable Clerc-Kennedy constriction factor when `true`, else adaptive inertia. *)
    wMax : real,            (* Initial inertia weight (`> 0.0`). *)
    wMin : real,            (* Final inertia weight (`> 0.0`). *)
    c1 : real,              (* Cognitive acceleration coefficient (`> 0.0`). *)
    c2 : real,              (* Social acceleration coefficient (`> 0.0`). *)
    polish : bool,          (* Run local BOBYQA polish from the global best particle. *)
    tol : real,             (* Swarm convergence tolerance (`> 0.0`). *)
    rng : Random.gen,       (* Explicit immutable random generator state. *)
    limits : OptLimits.t    (* Pre-allocation dimension and evaluation limits. *)
  }

  (* Configuration options for Multi-Start Constrained Local Optimization (`multiStart`, `e05uc`). *)
  type multistart_options = {
    numSample : int,         (* Total QMC design points sampled across the box (`>= numStarts`). *)
    numStarts : int,         (* Maximum number of clustered local NLP runs (`>= 1`). *)
    design : design,         (* Initial sampling design (`SobolDesign` or `LhsDesign`). *)
    clusterRadius : real,    (* Relative basin deduplication radius in `(0.0, 1.0)`. *)
    nlpOptions : OptNlp.options, (* Underlying local NLP solver configuration (`Sqp` or `Ipm`). *)
    rng : Random.gen,        (* Explicit immutable random generator state. *)
    limits : OptLimits.t     (* Pre-allocation dimension and evaluation limits. *)
  }

  (* Configuration options for Differential Evolution (`diffEvol`). *)
  type de_options = {
    strategy : de_strategy,  (* Mutation/adaptation rule (`DeBest1Bin`, `DeRand1Bin`, or `Jade`). *)
    popSize : int,           (* Population size (`>= 6`). *)
    maxIter : int,           (* Maximum generations (`> 0`). *)
    maxFuncEvals : int,      (* Maximum objective evaluations (`> 0`). *)
    fWeight : real,          (* Mutation scale factor `F in (0.0, 2.0]` (initial `mu_F` for `Jade`). *)
    cr : real,               (* Crossover probability `CR in [0.0, 1.0]` (initial `mu_CR` for `Jade`). *)
    polish : bool,           (* Run local BOBYQA polish on best population member. *)
    tol : real,              (* Population objective spread convergence tolerance (`> 0.0`). *)
    rng : Random.gen,        (* Explicit immutable random generator state. *)
    limits : OptLimits.t     (* Pre-allocation dimension and evaluation limits. *)
  }

  (* Configuration options for Dual Annealing (`dualAnnealing`). *)
  type da_options = {
    maxIter : int,           (* Maximum outer annealing steps (`> 0`). *)
    maxFuncEvals : int,      (* Maximum objective evaluations (`> 0`). *)
    initialTemp : real,      (* Initial annealing temperature `T_0 > 0.0`. *)
    visit : real,            (* Tsallis visiting distribution exponent `q_v in (1.0, 3.0)` (default `2.62`). *)
    accept : real,           (* Tsallis acceptance exponent `q_a < 1.0` (default `~5.0`). *)
    restartTempRatio : real, (* Re-annealing threshold ratio in `(0.0, 1.0)` (default `2e~5`). *)
    polish : bool,           (* Run local BOBYQA polish on new global best candidates. *)
    rng : Random.gen,        (* Explicit immutable random generator state. *)
    limits : OptLimits.t     (* Pre-allocation dimension and evaluation limits. *)
  }

  (* Configuration options for standalone Gaussian Process Bayesian Optimization (`bayesOpt`). *)
  type bo_options = {
    nInit : int,               (* Initial QMC space-filling evaluations (`>= 2`). *)
    maxIter : int,             (* Number of sequential BO acquisition steps (`>= 1`). *)
    nCandidates : int,         (* QMC candidate pool size evaluated per acquisition maximization (`>= 32`). *)
    design : design,           (* Space-filling design (`SobolDesign` or `LhsDesign`). *)
    acquisition : acquisition, (* Acquisition function (`ExpectedImprovement` or `UpperConfidenceBound`). *)
    noiseVar : real,           (* Observation noise variance / nugget jitter (`> 0.0`). *)
    polish : bool,             (* Run local BOBYQA polish from best BO observation at termination. *)
    rng : Random.gen,          (* Explicit immutable random generator state. *)
    limits : OptLimits.t       (* Pre-allocation dimension and evaluation limits. *)
  }

  (* Default options for `mcs`. *)
  val defaultMcsOptions : mcs_options

  (* `defaultPsoOptions rng` returns default options for `pso` seeded with `rng`. *)
  val defaultPsoOptions : Random.gen -> pso_options

  (* `defaultMultiStartOptions rng` returns default options for `multiStart` seeded with `rng`. *)
  val defaultMultiStartOptions : Random.gen -> multistart_options

  (* `defaultDeOptions rng` returns default options for `diffEvol` seeded with `rng`. *)
  val defaultDeOptions : Random.gen -> de_options

  (* `defaultDaOptions rng` returns default options for `dualAnnealing` seeded with `rng`. *)
  val defaultDaOptions : Random.gen -> da_options

  (* `defaultBoOptions rng` returns default options for `bayesOpt` seeded with `rng`. *)
  val defaultBoOptions : Random.gen -> bo_options

  (* `mcs opts prob` performs deterministic Huyer-Neumaier Multi-Level Coordinate Search on box `prob`.

     Equivalents: NAG `e05jb` (`nag_glopt_bnd_mcs_solve`); Huyer & Neumaier (1999).

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val mcs : mcs_options -> box_problem -> solution

  (* `pso opts prob` performs Particle Swarm Optimization over box or constrained `prob`.

     Equivalents: NAG `e05sa` / `e05sb` (`nag_glopt_bnd_pso` / `nag_glopt_nlp_pso`).

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val pso : pso_options -> box_problem -> solution

  (* `multiStart opts prob` performs QMC multi-start clustered local NLP optimization over `prob`.

     Equivalents: NAG `e05uc` (`nag_glopt_nlp_multistart_sqp`).

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val multiStart : multistart_options -> OptNlp.problem -> multistart_solution

  (* `diffEvol opts prob` performs Differential Evolution (`DE/best/1/bin`, `DE/rand/1/bin`, or `JADE`).

     Equivalents: SciPy `scipy.optimize.differential_evolution`; Zhang & Sanderson (2009) `JADE`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val diffEvol : de_options -> box_problem -> solution

  (* `dualAnnealing opts prob` performs Tsallis Generalized Simulated Annealing with local polish.

     Equivalents: SciPy `scipy.optimize.dual_annealing`; Xiang et al. (1997).

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val dualAnnealing : da_options -> box_problem -> solution

  (* `bayesOpt opts prob` performs standalone Matern-5/2 Gaussian Process Bayesian Optimization over `Qmc`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val bayesOpt : bo_options -> box_problem -> solution
end
