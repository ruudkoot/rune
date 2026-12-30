# structure OptGlobal

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **OptGlobal**

|  |  |
| --- | --- |
| Signature | [`OPT_GLOBAL`](../sig/OPT_GLOBAL.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/math/opt/opt\_global.sml](../../../../../lib/math/opt/opt_global.sml) |

## Synopsis

```sml
structure OptGlobal :> OPT_GLOBAL
```

Global optimization solvers: Huyer-Neumaier Multi-Level Coordinate Search
([`mcs`](../sig/OPT_GLOBAL.md#val-mcs), `e05jb`), Particle Swarm Optimization ([`pso`](../sig/OPT_GLOBAL.md#val-pso), `e05sa`/`e05sb`),
QMC Multi-Start Constrained Local Optimization ([`multiStart`](../sig/OPT_GLOBAL.md#val-multistart), `e05uc`),
Differential Evolution (`DE/best/1/bin`, `DE/rand/1/bin`, `JADE`),
Dual Annealing (Tsallis GSA + local polish), and standalone Matern-5/2 GP
Bayesian Optimization (`EI`/`UCB` over [`Qmc`](../../../random/str/Qmc.md)).

## Members

What each means is on [`OPT_GLOBAL`](../sig/OPT_GLOBAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`acquisition`](../sig/OPT_GLOBAL.md#type-acquisition) | `ExpectedImprovement` &#124; `UpperConfidenceBound` |
| type | [`bo_options`](../sig/OPT_GLOBAL.md#type-bo_options) | `{acquisition : acquisition, design : design, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxIter : int, nCandidates : int, nInit : int, noiseVar : real, polish : bool, rng : Random.gen}` |
| type | [`box_problem`](../sig/OPT_GLOBAL.md#type-box_problem) | `{conLower : RealVector.vector option, conUpper : RealVector.vector option, evalCon : (RealVector.vector -> RealVector.vector) option, evalObj : RealVector.vector -> real, lower : RealVector.vector, sense : OptLp.sense, upper : RealVector.vector}` |
| type | [`da_options`](../sig/OPT_GLOBAL.md#type-da_options) | `{accept : real, initialTemp : real, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxFuncEvals : int, maxIter : int, polish : bool, restartTempRatio : real, rng : Random.gen, visit : real}` |
| type | [`de_options`](../sig/OPT_GLOBAL.md#type-de_options) | `{cr : real, fWeight : real, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxFuncEvals : int, maxIter : int, polish : bool, popSize : int, rng : Random.gen, strategy : de_strategy, tol : real}` |
| datatype | [`de_strategy`](../sig/OPT_GLOBAL.md#type-de_strategy) | `DeBest1Bin` &#124; `DeRand1Bin` &#124; `Jade` |
| datatype | [`design`](../sig/OPT_GLOBAL.md#type-design) | `SobolDesign` &#124; `LhsDesign` |
| type | [`mcs_options`](../sig/OPT_GLOBAL.md#type-mcs_options) | `{limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, localPolish : bool, maxFuncEvals : int, maxLevels : int, tol : real}` |
| type | [`multistart_options`](../sig/OPT_GLOBAL.md#type-multistart_options) | `{clusterRadius : real, design : design, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, nlpOptions : {hessianMode : OptNlp.hessian_mode, initMu : real, initTrustRadius : real, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxFuncEvals : int, maxIter : int, method : OptNlp.method, tolComp : real, tolFeas : real, tolOpt : real}, numSample : int, numStarts : int, rng : Random.gen}` |
| type | [`multistart_solution`](../sig/OPT_GLOBAL.md#type-multistart_solution) | `{best : {compRes : real, dualRes : real, funcEvals : int, iterations : int, objVal : real, primalRes : real, status : OptLp.status, x : RealVector.vector, yCon : RealVector.vector, yLin : RealVector.vector, zLower : RealVector.vector, zUpper : RealVector.vector}, localOptima : {compRes : real, dualRes : real, funcEvals : int, iterations : int, objVal : real, primalRes : real, status : OptLp.status, x : RealVector.vector, yCon : RealVector.vector, yLin : RealVector.vector, zLower : RealVector.vector, zUpper : RealVector.vector} list, startsTried : int, totalFuncEvals : int}` |
| type | [`pso_options`](../sig/OPT_GLOBAL.md#type-pso_options) | `{c1 : real, c2 : real, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxFuncEvals : int, maxIter : int, polish : bool, rng : Random.gen, swarmSize : int, tol : real, useConstriction : bool, wMax : real, wMin : real}` |
| datatype | [`sense`](../sig/OPT_GLOBAL.md#type-sense) | `Minimize` &#124; `Maximize` |
| type | [`solution`](../sig/OPT_GLOBAL.md#type-solution) | `{funcEvals : int, iterations : int, objVal : real, primalRes : real, rng : Random.gen option, status : OptLp.status, x : RealVector.vector}` |
| datatype | [`status`](../sig/OPT_GLOBAL.md#type-status) | `Optimal` &#124; `Infeasible` &#124; `Unbounded` &#124; `InfeasibleOrUnbounded` &#124; `MaxIter` &#124; `MaxEvals` &#124; `MaxNodes` &#124; `Stalled` &#124; `Suboptimal` |
| val | [`bayesOpt`](../sig/OPT_GLOBAL.md#val-bayesopt) | `bo_options -> box_problem -> solution` |
| val | [`defaultBoOptions`](../sig/OPT_GLOBAL.md#val-defaultbooptions) | `Random.gen -> bo_options` |
| val | [`defaultDaOptions`](../sig/OPT_GLOBAL.md#val-defaultdaoptions) | `Random.gen -> da_options` |
| val | [`defaultDeOptions`](../sig/OPT_GLOBAL.md#val-defaultdeoptions) | `Random.gen -> de_options` |
| val | [`defaultMcsOptions`](../sig/OPT_GLOBAL.md#val-defaultmcsoptions) | `mcs_options` |
| val | [`defaultMultiStartOptions`](../sig/OPT_GLOBAL.md#val-defaultmultistartoptions) | `Random.gen -> multistart_options` |
| val | [`defaultPsoOptions`](../sig/OPT_GLOBAL.md#val-defaultpsooptions) | `Random.gen -> pso_options` |
| val | [`diffEvol`](../sig/OPT_GLOBAL.md#val-diffevol) | `de_options -> box_problem -> solution` |
| val | [`dualAnnealing`](../sig/OPT_GLOBAL.md#val-dualannealing) | `da_options -> box_problem -> solution` |
| val | [`mcs`](../sig/OPT_GLOBAL.md#val-mcs) | `mcs_options -> box_problem -> solution` |
| val | [`multiStart`](../sig/OPT_GLOBAL.md#val-multistart) | `multistart_options -> {colLower : RealVector.vector, colUpper : RealVector.vector, conLower : RealVector.vector, conUpper : RealVector.vector, evalCon : (RealVector.vector -> RealVector.vector) option, evalGrad : (RealVector.vector -> RealVector.vector) option, evalHessLag : (RealVector.vector * real * RealVector.vector -> real SparseMat.t) option, evalJac : (RealVector.vector -> real SparseMat.t) option, evalObj : RealVector.vector -> real, linA : real SparseMat.t option, linLower : RealVector.vector option, linUpper : RealVector.vector option, m : int, n : int, sense : OptLp.sense, x0 : RealVector.vector} -> multistart_solution` |
| val | [`pso`](../sig/OPT_GLOBAL.md#val-pso) | `pso_options -> box_problem -> solution` |

---

<sub>Generated by runedoc from lib/math/opt/opt\_global.sml; do not edit.</sub>
