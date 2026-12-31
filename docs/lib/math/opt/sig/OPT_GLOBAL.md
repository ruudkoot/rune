# signature OPT_GLOBAL

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_GLOBAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_global\_sig.sml](../../../../../lib/math/opt/opt_global_sig.sml) |

## Synopsis

```sml
signature OPT_GLOBAL
structure OptGlobal :> OPT_GLOBAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptGlobal`](../str/OptGlobal.md) | Global optimization solvers: Huyer-Neumaier Multi-Level Coordinate Search ([`mcs`](#val-mcs), `e05jb`), Particle Swarm Optimization ([`pso`](#val-pso), `e05sa`/`e05sb`), QMC Multi-Start Constrained Local Optimization ([`multiStart`](#val-multistart), `e05uc`), Differential Evolution (`DE/best/1/bin`, `DE/rand/1/bin`, `JADE`), Dual Annealing (Tsallis GSA + local polish), and standalone Matern-5/2 GP Bayesian Optimization (`EI`/`UCB` over `Qmc`). | [lib/math/opt/opt\_global.sml](../../../../../lib/math/opt/opt_global.sml) |

Global optimization solvers covering NAG Chapter `E05` and modern stochastic
and Bayesian global optimization methods:
\- Deterministic Multi-Level Coordinate Search ([`mcs`](#val-mcs), `e05jb`, Huyer-Neumaier)
  with golden-ratio box splitting and local polish,
\- Particle Swarm Optimization ([`pso`](#val-pso), `e05sa`/`e05sb`) with explicit
  [`Random`](../../../random/str/Random.md) generator state, Clerc-Kennedy constriction factor, adaptive
  inertia, and optional local polish,
\- Multi-Start Constrained Local Optimization ([`multiStart`](#val-multistart), `e05uc`) combining
  [`Qmc`](../../../random/str/Qmc.md) Sobol/Latin Hypercube designs, basin clustering, and [`OptNlp.sqp`](../sig/OPT_NLP.md#val-sqp)/`ipm`,
\- Differential Evolution ([`diffEvol`](#val-diffevol): `DE/best/1/bin`, `DE/rand/1/bin`, and
  adaptive `JADE`),
\- Dual Annealing ([`dualAnnealing`](#val-dualannealing): Tsallis generalized simulated annealing
  with local polish),
\- Standalone Gaussian Process Bayesian Optimization ([`bayesOpt`](#val-bayesopt): Matern-5/2
  GP surrogate with Expected Improvement or Upper Confidence Bound over [`Qmc`](../../../random/str/Qmc.md)).

**Equivalents** NAG Mark 31.1 `E05` (`e05jb` MCS, `e05sa`/`e05sb` PSO,
`e05uc` multi-start SQP); SciPy `scipy.optimize` (`differential_evolution`,
`dual_annealing`); Huyer &amp; Neumaier (1999) `MCS`.

## Interface

<pre>
signature OPT_GLOBAL =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-de_strategy">de_strategy</a> =
      <a href="#con-debest1bin">DeBest1Bin</a>
    | <a href="#con-derand1bin">DeRand1Bin</a>
    | <a href="#con-jade">Jade</a>
  datatype <a href="#type-acquisition">acquisition</a> =
      <a href="#con-expectedimprovement">ExpectedImprovement</a> of real
    | <a href="#con-upperconfidencebound">UpperConfidenceBound</a> of real
  datatype <a href="#type-design">design</a> =
      <a href="#con-soboldesign">SobolDesign</a>
    | <a href="#con-lhsdesign">LhsDesign</a>
  type <a href="#type-box_problem">box_problem</a> = {
    <a href="#fld-box_problem.sense">sense</a> : sense,
    <a href="#fld-box_problem.lower">lower</a> : RealVector.vector,
    <a href="#fld-box_problem.upper">upper</a> : RealVector.vector,
    <a href="#fld-box_problem.evalobj">evalObj</a> : RealVector.vector -&gt; real,
    <a href="#fld-box_problem.evalcon">evalCon</a> : (RealVector.vector -&gt; RealVector.vector) option,
    <a href="#fld-box_problem.conlower">conLower</a> : RealVector.vector option,
    <a href="#fld-box_problem.conupper">conUpper</a> : RealVector.vector option
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.objval">objVal</a> : real,
    <a href="#fld-solution.x">x</a> : RealVector.vector,
    <a href="#fld-solution.primalres">primalRes</a> : real,
    <a href="#fld-solution.funcevals">funcEvals</a> : int,
    <a href="#fld-solution.iterations">iterations</a> : int,
    <a href="#fld-solution.rng">rng</a> : Random.gen option
  }
  type <a href="#type-multistart_solution">multistart_solution</a> = {
    <a href="#fld-multistart_solution.best">best</a> : OptNlp.solution,
    <a href="#fld-multistart_solution.localoptima">localOptima</a> : OptNlp.solution list,
    <a href="#fld-multistart_solution.startstried">startsTried</a> : int,
    <a href="#fld-multistart_solution.totalfuncevals">totalFuncEvals</a> : int
  }
  type <a href="#type-mcs_options">mcs_options</a> = {
    <a href="#fld-mcs_options.maxlevels">maxLevels</a> : int,
    <a href="#fld-mcs_options.maxfuncevals">maxFuncEvals</a> : int,
    <a href="#fld-mcs_options.localpolish">localPolish</a> : bool,
    <a href="#fld-mcs_options.tol">tol</a> : real,
    <a href="#fld-mcs_options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-pso_options">pso_options</a> = {
    <a href="#fld-pso_options.swarmsize">swarmSize</a> : int,
    <a href="#fld-pso_options.maxiter">maxIter</a> : int,
    <a href="#fld-pso_options.maxfuncevals">maxFuncEvals</a> : int,
    <a href="#fld-pso_options.useconstriction">useConstriction</a> : bool,
    <a href="#fld-pso_options.wmax">wMax</a> : real,
    <a href="#fld-pso_options.wmin">wMin</a> : real,
    <a href="#fld-pso_options.c1">c1</a> : real,
    <a href="#fld-pso_options.c2">c2</a> : real,
    <a href="#fld-pso_options.polish">polish</a> : bool,
    <a href="#fld-pso_options.tol">tol</a> : real,
    <a href="#fld-pso_options.rng">rng</a> : Random.gen,
    <a href="#fld-pso_options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-multistart_options">multistart_options</a> = {
    <a href="#fld-multistart_options.numsample">numSample</a> : int,
    <a href="#fld-multistart_options.numstarts">numStarts</a> : int,
    <a href="#fld-multistart_options.design">design</a> : design,
    <a href="#fld-multistart_options.clusterradius">clusterRadius</a> : real,
    <a href="#fld-multistart_options.nlpoptions">nlpOptions</a> : OptNlp.options,
    <a href="#fld-multistart_options.rng">rng</a> : Random.gen,
    <a href="#fld-multistart_options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-de_options">de_options</a> = {
    <a href="#fld-de_options.strategy">strategy</a> : de_strategy,
    <a href="#fld-de_options.popsize">popSize</a> : int,
    <a href="#fld-de_options.maxiter">maxIter</a> : int,
    <a href="#fld-de_options.maxfuncevals">maxFuncEvals</a> : int,
    <a href="#fld-de_options.fweight">fWeight</a> : real,
    <a href="#fld-de_options.cr">cr</a> : real,
    <a href="#fld-de_options.polish">polish</a> : bool,
    <a href="#fld-de_options.tol">tol</a> : real,
    <a href="#fld-de_options.rng">rng</a> : Random.gen,
    <a href="#fld-de_options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-da_options">da_options</a> = {
    <a href="#fld-da_options.maxiter">maxIter</a> : int,
    <a href="#fld-da_options.maxfuncevals">maxFuncEvals</a> : int,
    <a href="#fld-da_options.initialtemp">initialTemp</a> : real,
    <a href="#fld-da_options.visit">visit</a> : real,
    <a href="#fld-da_options.accept">accept</a> : real,
    <a href="#fld-da_options.restarttempratio">restartTempRatio</a> : real,
    <a href="#fld-da_options.polish">polish</a> : bool,
    <a href="#fld-da_options.rng">rng</a> : Random.gen,
    <a href="#fld-da_options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-bo_options">bo_options</a> = {
    <a href="#fld-bo_options.ninit">nInit</a> : int,
    <a href="#fld-bo_options.maxiter">maxIter</a> : int,
    <a href="#fld-bo_options.ncandidates">nCandidates</a> : int,
    <a href="#fld-bo_options.design">design</a> : design,
    <a href="#fld-bo_options.acquisition">acquisition</a> : acquisition,
    <a href="#fld-bo_options.noisevar">noiseVar</a> : real,
    <a href="#fld-bo_options.polish">polish</a> : bool,
    <a href="#fld-bo_options.rng">rng</a> : Random.gen,
    <a href="#fld-bo_options.limits">limits</a> : OptLimits.t
  }
  val <a href="#val-defaultmcsoptions">defaultMcsOptions</a> : mcs_options
  val <a href="#val-defaultpsooptions">defaultPsoOptions</a> : Random.gen -&gt; pso_options
  val <a href="#val-defaultmultistartoptions">defaultMultiStartOptions</a> : Random.gen -&gt; multistart_options
  val <a href="#val-defaultdeoptions">defaultDeOptions</a> : Random.gen -&gt; de_options
  val <a href="#val-defaultdaoptions">defaultDaOptions</a> : Random.gen -&gt; da_options
  val <a href="#val-defaultbooptions">defaultBoOptions</a> : Random.gen -&gt; bo_options
  val <a href="#val-mcs">mcs</a> : mcs_options -&gt; box_problem -&gt; solution
  val <a href="#val-pso">pso</a> : pso_options -&gt; box_problem -&gt; solution
  val <a href="#val-multistart">multiStart</a> : multistart_options -&gt; OptNlp.problem -&gt; multistart_solution
  val <a href="#val-diffevol">diffEvol</a> : de_options -&gt; box_problem -&gt; solution
  val <a href="#val-dualannealing">dualAnnealing</a> : da_options -&gt; box_problem -&gt; solution
  val <a href="#val-bayesopt">bayesOpt</a> : bo_options -&gt; box_problem -&gt; solution
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status = datatype OptLp.status
```

Solver termination outcome shared with [`OptLp.status`](../sig/OPT_LP.md#type-status).

### <a name="type-sense"></a>`sense`

```sml
datatype sense = datatype OptLp.sense
```

Optimization direction shared with [`OptLp.sense`](../sig/OPT_LP.md#type-sense).

### <a name="type-de_strategy"></a>`de_strategy`

```sml
datatype de_strategy =
    DeBest1Bin
  | DeRand1Bin
  | Jade
```

Differential Evolution mutation and adaptation strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-debest1bin"></a>`DeBest1Bin` |  | Classic `DE/best/1/bin` strategy. |
| <a name="con-derand1bin"></a>`DeRand1Bin` |  | Classic `DE/rand/1/bin` strategy. |
| <a name="con-jade"></a>`Jade` |  | Adaptive `JADE` (`DE/current-to-pbest/1/bin` with external archive). |

### <a name="type-acquisition"></a>`acquisition`

```sml
datatype acquisition =
    ExpectedImprovement of real
  | UpperConfidenceBound of real
```

Acquisition function for Gaussian Process Bayesian Optimization ([`bayesOpt`](#val-bayesopt)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-expectedimprovement"></a>`ExpectedImprovement` | `real` | Expected Improvement `EI(x)` with exploration parameter `xi >= 0.0`. |
| <a name="con-upperconfidencebound"></a>`UpperConfidenceBound` | `real` | Lower/Upper Confidence Bound with exploration multiplier `kappa > 0.0`. |

### <a name="type-design"></a>`design`

```sml
datatype design =
    SobolDesign
  | LhsDesign
```

Initial design generator for [`multiStart`](#val-multistart) and [`bayesOpt`](#val-bayesopt).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-soboldesign"></a>`SobolDesign` |  | Deterministic/scrambled `Qmc.Sobol` low-discrepancy design. |
| <a name="con-lhsdesign"></a>`LhsDesign` |  | Stratified `Qmc.latinHypercube` design. |

### <a name="type-box_problem"></a>`box_problem`

```sml
type box_problem = {
  sense : sense,
  lower : RealVector.vector,
  upper : RealVector.vector,
  evalObj : RealVector.vector -> real,
  evalCon : (RealVector.vector -> RealVector.vector) option,
  conLower : RealVector.vector option,
  conUpper : RealVector.vector option
}
```

Box-constrained global optimization problem with optional nonlinear inequality/equality constraints.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-box_problem.sense"></a>`sense` | `sense` | Optimization direction (`Minimize` or `Maximize`). |
| <a name="fld-box_problem.lower"></a>`lower` | `RealVector.vector` | Finite variable lower bounds of length `n`. |
| <a name="fld-box_problem.upper"></a>`upper` | `RealVector.vector` | Finite variable upper bounds of length `n`. |
| <a name="fld-box_problem.evalobj"></a>`evalObj` | `RealVector.vector -> real` | Objective function `f(x)`. |
| <a name="fld-box_problem.evalcon"></a>`evalCon` | `(RealVector.vector -> RealVector.vector) option` | Optional constraint vector `c(x)` for constrained [`pso`](#val-pso). |
| <a name="fld-box_problem.conlower"></a>`conLower` | `RealVector.vector option` | Optional lower bounds for `c(x)`. |
| <a name="fld-box_problem.conupper"></a>`conUpper` | `RealVector.vector option` | Optional upper bounds for `c(x)`. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  objVal : real,
  x : RealVector.vector,
  primalRes : real,
  funcEvals : int,
  iterations : int,
  rng : Random.gen option
}
```

Unified solution record returned by global optimization routines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solution.objval"></a>`objVal` | `real` | Best objective value discovered at `x`. |
| <a name="fld-solution.x"></a>`x` | `RealVector.vector` | Best global solution vector of length `n`. |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Maximum bound or constraint violation at `x`. |
| <a name="fld-solution.funcevals"></a>`funcEvals` | `int` | Total objective evaluations performed. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Total outer sweeps, generations, or BO iterations performed. |
| <a name="fld-solution.rng"></a>`rng` | `Random.gen option` | Updated RNG state for stochastic solvers (`NONE` for deterministic [`mcs`](#val-mcs)). |

### <a name="type-multistart_solution"></a>`multistart_solution`

```sml
type multistart_solution = {
  best : OptNlp.solution,
  localOptima : OptNlp.solution list,
  startsTried : int,
  totalFuncEvals : int
}
```

Multi-start constrained optimization solution reporting global best and all distinct local optima.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multistart_solution.best"></a>`best` | `OptNlp.solution` | Best feasible local optimum discovered across all starts. |
| <a name="fld-multistart_solution.localoptima"></a>`localOptima` | `OptNlp.solution list` | Distinct local optima found (deduplicated by proximity). |
| <a name="fld-multistart_solution.startstried"></a>`startsTried` | `int` | Number of local NLP runs executed. |
| <a name="fld-multistart_solution.totalfuncevals"></a>`totalFuncEvals` | `int` | Aggregate objective evaluations across sampling and local runs. |

### <a name="type-mcs_options"></a>`mcs_options`

```sml
type mcs_options = {
  maxLevels : int,
  maxFuncEvals : int,
  localPolish : bool,
  tol : real,
  limits : OptLimits.t
}
```

Configuration options for Multi-Level Coordinate Search ([`mcs`](#val-mcs), `e05jb`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mcs_options.maxlevels"></a>`maxLevels` | `int` | Maximum box splitting depth `sMax >= 3`. |
| <a name="fld-mcs_options.maxfuncevals"></a>`maxFuncEvals` | `int` | Maximum objective evaluations (`> 0`). |
| <a name="fld-mcs_options.localpolish"></a>`localPolish` | `bool` | Run local BOBYQA polish from deep candidate boxes. |
| <a name="fld-mcs_options.tol"></a>`tol` | `real` | Stopping tolerance for local polish (`> 0.0`). |
| <a name="fld-mcs_options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension and evaluation limits. |

### <a name="type-pso_options"></a>`pso_options`

```sml
type pso_options = {
  swarmSize : int,
  maxIter : int,
  maxFuncEvals : int,
  useConstriction : bool,
  wMax : real,
  wMin : real,
  c1 : real,
  c2 : real,
  polish : bool,
  tol : real,
  rng : Random.gen,
  limits : OptLimits.t
}
```

Configuration options for Particle Swarm Optimization ([`pso`](#val-pso), `e05sa`/`e05sb`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pso_options.swarmsize"></a>`swarmSize` | `int` | Number of particles (`>= 4`). |
| <a name="fld-pso_options.maxiter"></a>`maxIter` | `int` | Maximum swarm generations (`> 0`). |
| <a name="fld-pso_options.maxfuncevals"></a>`maxFuncEvals` | `int` | Maximum objective evaluations (`> 0`). |
| <a name="fld-pso_options.useconstriction"></a>`useConstriction` | `bool` | Enable Clerc-Kennedy constriction factor when `true`, else adaptive inertia. |
| <a name="fld-pso_options.wmax"></a>`wMax` | `real` | Initial inertia weight (`> 0.0`). |
| <a name="fld-pso_options.wmin"></a>`wMin` | `real` | Final inertia weight (`> 0.0`). |
| <a name="fld-pso_options.c1"></a>`c1` | `real` | Cognitive acceleration coefficient (`> 0.0`). |
| <a name="fld-pso_options.c2"></a>`c2` | `real` | Social acceleration coefficient (`> 0.0`). |
| <a name="fld-pso_options.polish"></a>`polish` | `bool` | Run local BOBYQA polish from the global best particle. |
| <a name="fld-pso_options.tol"></a>`tol` | `real` | Swarm convergence tolerance (`> 0.0`). |
| <a name="fld-pso_options.rng"></a>`rng` | `Random.gen` | Explicit immutable random generator state. |
| <a name="fld-pso_options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension and evaluation limits. |

### <a name="type-multistart_options"></a>`multistart_options`

```sml
type multistart_options = {
  numSample : int,
  numStarts : int,
  design : design,
  clusterRadius : real,
  nlpOptions : OptNlp.options,
  rng : Random.gen,
  limits : OptLimits.t
}
```

Configuration options for Multi-Start Constrained Local Optimization ([`multiStart`](#val-multistart), `e05uc`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multistart_options.numsample"></a>`numSample` | `int` | Total QMC design points sampled across the box (`>= numStarts`). |
| <a name="fld-multistart_options.numstarts"></a>`numStarts` | `int` | Maximum number of clustered local NLP runs (`>= 1`). |
| <a name="fld-multistart_options.design"></a>`design` | `design` | Initial sampling design ([`SobolDesign`](#con-soboldesign) or [`LhsDesign`](#con-lhsdesign)). |
| <a name="fld-multistart_options.clusterradius"></a>`clusterRadius` | `real` | Relative basin deduplication radius in `(0.0, 1.0)`. |
| <a name="fld-multistart_options.nlpoptions"></a>`nlpOptions` | `OptNlp.options` | Underlying local NLP solver configuration (`Sqp` or `Ipm`). |
| <a name="fld-multistart_options.rng"></a>`rng` | `Random.gen` | Explicit immutable random generator state. |
| <a name="fld-multistart_options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension and evaluation limits. |

### <a name="type-de_options"></a>`de_options`

```sml
type de_options = {
  strategy : de_strategy,
  popSize : int,
  maxIter : int,
  maxFuncEvals : int,
  fWeight : real,
  cr : real,
  polish : bool,
  tol : real,
  rng : Random.gen,
  limits : OptLimits.t
}
```

Configuration options for Differential Evolution ([`diffEvol`](#val-diffevol)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-de_options.strategy"></a>`strategy` | `de_strategy` | Mutation/adaptation rule ([`DeBest1Bin`](#con-debest1bin), [`DeRand1Bin`](#con-derand1bin), or [`Jade`](#con-jade)). |
| <a name="fld-de_options.popsize"></a>`popSize` | `int` | Population size (`>= 6`). |
| <a name="fld-de_options.maxiter"></a>`maxIter` | `int` | Maximum generations (`> 0`). |
| <a name="fld-de_options.maxfuncevals"></a>`maxFuncEvals` | `int` | Maximum objective evaluations (`> 0`). |
| <a name="fld-de_options.fweight"></a>`fWeight` | `real` | Mutation scale factor `F in (0.0, 2.0]` (initial `mu_F` for [`Jade`](#con-jade)). |
| <a name="fld-de_options.cr"></a>`cr` | `real` | Crossover probability `CR in [0.0, 1.0]` (initial `mu_CR` for [`Jade`](#con-jade)). |
| <a name="fld-de_options.polish"></a>`polish` | `bool` | Run local BOBYQA polish on best population member. |
| <a name="fld-de_options.tol"></a>`tol` | `real` | Population objective spread convergence tolerance (`> 0.0`). |
| <a name="fld-de_options.rng"></a>`rng` | `Random.gen` | Explicit immutable random generator state. |
| <a name="fld-de_options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension and evaluation limits. |

### <a name="type-da_options"></a>`da_options`

```sml
type da_options = {
  maxIter : int,
  maxFuncEvals : int,
  initialTemp : real,
  visit : real,
  accept : real,
  restartTempRatio : real,
  polish : bool,
  rng : Random.gen,
  limits : OptLimits.t
}
```

Configuration options for Dual Annealing ([`dualAnnealing`](#val-dualannealing)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-da_options.maxiter"></a>`maxIter` | `int` | Maximum outer annealing steps (`> 0`). |
| <a name="fld-da_options.maxfuncevals"></a>`maxFuncEvals` | `int` | Maximum objective evaluations (`> 0`). |
| <a name="fld-da_options.initialtemp"></a>`initialTemp` | `real` | Initial annealing temperature `T_0 > 0.0`. |
| <a name="fld-da_options.visit"></a>`visit` | `real` | Tsallis visiting distribution exponent `q_v in (1.0, 3.0)` (default `2.62`). |
| <a name="fld-da_options.accept"></a>`accept` | `real` | Tsallis acceptance exponent `q_a < 1.0` (default `~5.0`). |
| <a name="fld-da_options.restarttempratio"></a>`restartTempRatio` | `real` | Re-annealing threshold ratio in `(0.0, 1.0)` (default `2e~5`). |
| <a name="fld-da_options.polish"></a>`polish` | `bool` | Run local BOBYQA polish on new global best candidates. |
| <a name="fld-da_options.rng"></a>`rng` | `Random.gen` | Explicit immutable random generator state. |
| <a name="fld-da_options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension and evaluation limits. |

### <a name="type-bo_options"></a>`bo_options`

```sml
type bo_options = {
  nInit : int,
  maxIter : int,
  nCandidates : int,
  design : design,
  acquisition : acquisition,
  noiseVar : real,
  polish : bool,
  rng : Random.gen,
  limits : OptLimits.t
}
```

Configuration options for standalone Gaussian Process Bayesian Optimization ([`bayesOpt`](#val-bayesopt)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bo_options.ninit"></a>`nInit` | `int` | Initial QMC space-filling evaluations (`>= 2`). |
| <a name="fld-bo_options.maxiter"></a>`maxIter` | `int` | Number of sequential BO acquisition steps (`>= 1`). |
| <a name="fld-bo_options.ncandidates"></a>`nCandidates` | `int` | QMC candidate pool size evaluated per acquisition maximization (`>= 32`). |
| <a name="fld-bo_options.design"></a>`design` | `design` | Space-filling design ([`SobolDesign`](#con-soboldesign) or [`LhsDesign`](#con-lhsdesign)). |
| <a name="fld-bo_options.acquisition"></a>`acquisition` | `acquisition` | Acquisition function ([`ExpectedImprovement`](#con-expectedimprovement) or [`UpperConfidenceBound`](#con-upperconfidencebound)). |
| <a name="fld-bo_options.noisevar"></a>`noiseVar` | `real` | Observation noise variance / nugget jitter (`> 0.0`). |
| <a name="fld-bo_options.polish"></a>`polish` | `bool` | Run local BOBYQA polish from best BO observation at termination. |
| <a name="fld-bo_options.rng"></a>`rng` | `Random.gen` | Explicit immutable random generator state. |
| <a name="fld-bo_options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension and evaluation limits. |

### <a name="val-defaultmcsoptions"></a>`defaultMcsOptions`

```sml
val defaultMcsOptions : mcs_options
```

Default options for [`mcs`](#val-mcs).

### <a name="val-defaultpsooptions"></a>`defaultPsoOptions`

```sml
val defaultPsoOptions : Random.gen -> pso_options
```

`defaultPsoOptions rng` returns default options for [`pso`](#val-pso) seeded with `rng`.

### <a name="val-defaultmultistartoptions"></a>`defaultMultiStartOptions`

```sml
val defaultMultiStartOptions : Random.gen -> multistart_options
```

`defaultMultiStartOptions rng` returns default options for [`multiStart`](#val-multistart) seeded with `rng`.

### <a name="val-defaultdeoptions"></a>`defaultDeOptions`

```sml
val defaultDeOptions : Random.gen -> de_options
```

`defaultDeOptions rng` returns default options for [`diffEvol`](#val-diffevol) seeded with `rng`.

### <a name="val-defaultdaoptions"></a>`defaultDaOptions`

```sml
val defaultDaOptions : Random.gen -> da_options
```

`defaultDaOptions rng` returns default options for [`dualAnnealing`](#val-dualannealing) seeded with `rng`.

### <a name="val-defaultbooptions"></a>`defaultBoOptions`

```sml
val defaultBoOptions : Random.gen -> bo_options
```

`defaultBoOptions rng` returns default options for [`bayesOpt`](#val-bayesopt) seeded with `rng`.

### <a name="val-mcs"></a>`mcs`

```sml
val mcs : mcs_options -> box_problem -> solution
```

`mcs opts prob` performs deterministic Huyer-Neumaier Multi-Level Coordinate Search on box `prob`.

**Equivalents** NAG `e05jb` (`nag_glopt_bnd_mcs_solve`); Huyer &amp; Neumaier (1999).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-pso"></a>`pso`

```sml
val pso : pso_options -> box_problem -> solution
```

`pso opts prob` performs Particle Swarm Optimization over box or constrained `prob`.

**Equivalents** NAG `e05sa` / `e05sb` (`nag_glopt_bnd_pso` / `nag_glopt_nlp_pso`).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-multistart"></a>`multiStart`

```sml
val multiStart : multistart_options -> OptNlp.problem -> multistart_solution
```

`multiStart opts prob` performs QMC multi-start clustered local NLP optimization over `prob`.

**Equivalents** NAG `e05uc` (`nag_glopt_nlp_multistart_sqp`).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-diffevol"></a>`diffEvol`

```sml
val diffEvol : de_options -> box_problem -> solution
```

`diffEvol opts prob` performs Differential Evolution (`DE/best/1/bin`, `DE/rand/1/bin`, or `JADE`).

**Equivalents** SciPy `scipy.optimize.differential_evolution`; Zhang &amp; Sanderson (2009) `JADE`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-dualannealing"></a>`dualAnnealing`

```sml
val dualAnnealing : da_options -> box_problem -> solution
```

`dualAnnealing opts prob` performs Tsallis Generalized Simulated Annealing with local polish.

**Equivalents** SciPy `scipy.optimize.dual_annealing`; Xiang et al. (1997).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-bayesopt"></a>`bayesOpt`

```sml
val bayesOpt : bo_options -> box_problem -> solution
```

`bayesOpt opts prob` performs standalone Matern-5/2 Gaussian Process Bayesian Optimization over [`Qmc`](../../../random/str/Qmc.md).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_NLP`](../sig/OPT_NLP.md), [`OPT_DFO`](../sig/OPT_DFO.md), `QMC`, `RANDOM`

---

<sub>Generated by runedoc from lib/math/opt/opt\_global\_sig.sml; do not edit.</sub>
