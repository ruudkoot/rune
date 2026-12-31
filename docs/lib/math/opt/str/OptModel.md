# structure OptModel

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **OptModel**

|  |  |
| --- | --- |
| Signature | [`OPT_MODEL`](../sig/OPT_MODEL.md) |
| Status | required |
| Members | 65 |
| Tests | not listed |
| Source | [lib/math/opt/opt\_model.sml](../../../../../lib/math/opt/opt_model.sml) |

## Synopsis

```sml
structure OptModel :> OPT_MODEL
```

Immutable composable optimization modelling suite ([`OptModel.t`](../sig/OPT_MODEL.md#type-t)).

## Members

What each means is on [`OPT_MODEL`](../sig/OPT_MODEL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`aux_objective`](../sig/OPT_MODEL.md#type-aux_objective) | `{absTol : real, coeffs : (int * real) list, name : string, offset : real, priority : int, relTol : real, sense : OptLp.sense}` |
| type | [`backend`](../sig/OPT_MODEL.md#type-backend) | `{name : string, solve : t * backend_args -> solution}` |
| type | [`backend_args`](../sig/OPT_MODEL.md#type-backend_args) | `{callback : (OptMilp.callback_event -> OptMilp.callback_action) option, x0 : RealVector.vector option}` |
| datatype | [`callback_action`](../sig/OPT_MODEL.md#type-callback_action) | `Continue` &#124; `AddLazyConstraints` &#124; `AddUserCuts` &#124; `AddHint` &#124; `Terminate` |
| datatype | [`callback_event`](../sig/OPT_MODEL.md#type-callback_event) | `MipSolution` &#124; `MipNode` &#124; `SolverMessage` |
| type | [`indicator_con`](../sig/OPT_MODEL.md#type-indicator_con) | `{activateOnZero : bool, coeffs : (int * real) list, indicatorVar : int, lower : real, name : string, upper : real}` |
| type | [`lin_con`](../sig/OPT_MODEL.md#type-lin_con) | `{coeffs : (int * real) list, lower : real, name : string, upper : real}` |
| datatype | [`model_edit`](../sig/OPT_MODEL.md#type-model_edit) | `UpdateVarBounds` &#124; `UpdateVarKind` &#124; `UpdateLinObjCoeff` &#124; `UpdateLinConBounds` &#124; `UpdateLinConCoeff` &#124; `AddVarsEdit` &#124; `AddLinConEdit` &#124; `DeleteVar` &#124; `DeleteLinCon` |
| type | [`model_view`](../sig/OPT_MODEL.md#type-model_view) | `{limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, linCons : lin_con vector, linObj : RealVector.vector, name : string, nonlinCons : nonlin_con vector, nonlinObj : nonlin_obj option, objOffset : real, options : (string * option_val) list, quadCons : quad_con vector, quadObj : real SparseMat.t option, sdpCons : sdp_con vector, sense : OptLp.sense, socCons : soc_con vector, varKinds : OptMilp.var_kind vector, varLower : RealVector.vector, varNames : string vector, varUpper : RealVector.vector}` |
| type | [`nonlin_con`](../sig/OPT_MODEL.md#type-nonlin_con) | `{dim : int, eval : RealVector.vector -> RealVector.vector, jac : (RealVector.vector -> real SparseMat.t) option, jacPattern : (int * int) list option, lower : RealVector.vector, name : string, upper : RealVector.vector}` |
| type | [`nonlin_obj`](../sig/OPT_MODEL.md#type-nonlin_obj) | `{eval : RealVector.vector -> real, grad : (RealVector.vector -> RealVector.vector) option, hess : (RealVector.vector -> real SparseMat.t) option}` |
| datatype | [`option_val`](../sig/OPT_MODEL.md#type-option_val) | `OptInt` &#124; `OptReal` &#124; `OptBool` &#124; `OptString` |
| datatype | [`problem_class`](../sig/OPT_MODEL.md#type-problem_class) | `ClassLp` &#124; `ClassQp` &#124; `ClassQcqp` &#124; `ClassSocp` &#124; `ClassSdp` &#124; `ClassBmiSdp` &#124; `ClassNlp` &#124; `ClassMilp` &#124; `ClassMiqp` &#124; `ClassMinlp` |
| type | [`quad_con`](../sig/OPT_MODEL.md#type-quad_con) | `{lin : (int * real) list, lower : real, name : string, q : real SparseMat.t, upper : real}` |
| type | [`sdp_con`](../sig/OPT_MODEL.md#type-sdp_con) | `{bij : (int * int * real Tensor.t) list, dim : int, f0 : real Tensor.t, fi : (int * real Tensor.t) list, name : string}` |
| datatype | [`sense`](../sig/OPT_MODEL.md#type-sense) | `Minimize` &#124; `Maximize` |
| type | [`soc_con`](../sig/OPT_MODEL.md#type-soc_con) | `{a : real SparseMat.t, b : RealVector.vector, kind : soc_kind, name : string}` |
| datatype | [`soc_kind`](../sig/OPT_MODEL.md#type-soc_kind) | `StandardSoc` &#124; `RotatedSoc` |
| type | [`solution`](../sig/OPT_MODEL.md#type-solution) | `{dualRes : real, dualityGap : real, iterations : int, objVal : real, primalRes : real, problemClass : problem_class, sdpDuals : real Tensor.t list, sdpPrimals : real Tensor.t list, status : OptLp.status, x : RealVector.vector, yLin : RealVector.vector, zVars : RealVector.vector}` |
| type | [`sos_con`](../sig/OPT_MODEL.md#type-sos_con) | `{name : string, vars : int vector, weights : real vector}` |
| datatype | [`status`](../sig/OPT_MODEL.md#type-status) | `Optimal` &#124; `Infeasible` &#124; `Unbounded` &#124; `InfeasibleOrUnbounded` &#124; `MaxIter` &#124; `MaxEvals` &#124; `MaxNodes` &#124; `Stalled` &#124; `Suboptimal` |
| type | [`summary`](../sig/OPT_MODEL.md#type-summary) | `{hasNonlinObj : bool, hasQuadObj : bool, name : string, numBinVars : int, numIntVars : int, numLinCons : int, numNonlinCons : int, numQuadCons : int, numSdpCons : int, numSocCons : int, numVars : int, problemClass : problem_class, sense : OptLp.sense}` |
| type | [`t`](../sig/OPT_MODEL.md#type-t) | *a type of its own* |
| datatype | [`var_kind`](../sig/OPT_MODEL.md#type-var_kind) | `Continuous` &#124; `Integer` &#124; `Binary` |
| type | [`warm_hint`](../sig/OPT_MODEL.md#type-warm_hint) | `{basis : {colStatus : OptLp.basis_status vector, rowStatus : OptLp.basis_status vector} option, primal : RealVector.vector option}` |
| val | [`addAuxObjective`](../sig/OPT_MODEL.md#val-addauxobjective) | `aux_objective -> t -> t` |
| val | [`addIndicatorCon`](../sig/OPT_MODEL.md#val-addindicatorcon) | `indicator_con -> t -> t` |
| val | [`addLinCon`](../sig/OPT_MODEL.md#val-addlincon) | `lin_con -> t -> t` |
| val | [`addNonlinCon`](../sig/OPT_MODEL.md#val-addnonlincon) | `nonlin_con -> t -> t` |
| val | [`addQuadCon`](../sig/OPT_MODEL.md#val-addquadcon) | `quad_con -> t -> t` |
| val | [`addSdpCon`](../sig/OPT_MODEL.md#val-addsdpcon) | `sdp_con -> t -> t` |
| val | [`addSocCon`](../sig/OPT_MODEL.md#val-addsoccon) | `soc_con -> t -> t` |
| val | [`addSos1Con`](../sig/OPT_MODEL.md#val-addsos1con) | `sos_con -> t -> t` |
| val | [`addSos2Con`](../sig/OPT_MODEL.md#val-addsos2con) | `sos_con -> t -> t` |
| val | [`addVars`](../sig/OPT_MODEL.md#val-addvars) | `{count : int, kind : OptMilp.var_kind, lower : real, names : string list option, upper : real} -> t -> t` |
| val | [`applyEdits`](../sig/OPT_MODEL.md#val-applyedits) | `model_edit list -> t -> t` |
| val | [`auxObjectives`](../sig/OPT_MODEL.md#val-auxobjectives) | `t -> aux_objective vector` |
| val | [`classToString`](../sig/OPT_MODEL.md#val-classtostring) | `problem_class -> string` |
| val | [`classify`](../sig/OPT_MODEL.md#val-classify) | `t -> problem_class` |
| val | [`empty`](../sig/OPT_MODEL.md#val-empty) | `unit -> t` |
| val | [`getOption`](../sig/OPT_MODEL.md#val-getoption) | `string * t -> option_val option` |
| val | [`indicatorCons`](../sig/OPT_MODEL.md#val-indicatorcons) | `t -> indicator_con vector` |
| val | [`inspect`](../sig/OPT_MODEL.md#val-inspect) | `t -> model_view` |
| val | [`setAllBounds`](../sig/OPT_MODEL.md#val-setallbounds) | `{lower : RealVector.vector, upper : RealVector.vector} -> t -> t` |
| val | [`setBounds`](../sig/OPT_MODEL.md#val-setbounds) | `{idx : int, lower : real, upper : real} -> t -> t` |
| val | [`setLinObj`](../sig/OPT_MODEL.md#val-setlinobj) | `{coeffs : RealVector.vector, offset : real} -> t -> t` |
| val | [`setLinObjSparse`](../sig/OPT_MODEL.md#val-setlinobjsparse) | `{coeffs : (int * real) list, offset : real} -> t -> t` |
| val | [`setNonlinCon`](../sig/OPT_MODEL.md#val-setnonlincon) | `nonlin_con -> t -> t` |
| val | [`setNonlinObj`](../sig/OPT_MODEL.md#val-setnonlinobj) | `nonlin_obj -> t -> t` |
| val | [`setOption`](../sig/OPT_MODEL.md#val-setoption) | `string * option_val -> t -> t` |
| val | [`setQuadObj`](../sig/OPT_MODEL.md#val-setquadobj) | `real SparseMat.t -> t -> t` |
| val | [`setSense`](../sig/OPT_MODEL.md#val-setsense) | `OptLp.sense * t -> t` |
| val | [`setVarKind`](../sig/OPT_MODEL.md#val-setvarkind) | `{idx : int, kind : OptMilp.var_kind} -> t -> t` |
| val | [`setWarmHint`](../sig/OPT_MODEL.md#val-setwarmhint) | `warm_hint -> t -> t` |
| val | [`solve`](../sig/OPT_MODEL.md#val-solve) | `t -> solution` |
| val | [`solveConic`](../sig/OPT_MODEL.md#val-solveconic) | `t -> solution` |
| val | [`solveWithBackend`](../sig/OPT_MODEL.md#val-solvewithbackend) | `backend -> backend_args -> t -> solution` |
| val | [`solveWithCallback`](../sig/OPT_MODEL.md#val-solvewithcallback) | `(OptMilp.callback_event -> OptMilp.callback_action) -> t -> solution` |
| val | [`solveWithStart`](../sig/OPT_MODEL.md#val-solvewithstart) | `RealVector.vector -> t -> solution` |
| val | [`sos1Cons`](../sig/OPT_MODEL.md#val-sos1cons) | `t -> sos_con vector` |
| val | [`sos2Cons`](../sig/OPT_MODEL.md#val-sos2cons) | `t -> sos_con vector` |
| val | [`summary`](../sig/OPT_MODEL.md#val-summary) | `t -> summary` |
| val | [`warmHint`](../sig/OPT_MODEL.md#val-warmhint) | `t -> warm_hint option` |
| val | [`withLimits`](../sig/OPT_MODEL.md#val-withlimits) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} * t -> t` |
| val | [`withName`](../sig/OPT_MODEL.md#val-withname) | `string * t -> t` |

---

<sub>Generated by runedoc from lib/math/opt/opt\_model.sml; do not edit.</sub>
