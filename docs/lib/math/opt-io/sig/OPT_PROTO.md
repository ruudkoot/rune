# signature OPT_PROTO

[Optimization Problem File I/O and Protobuf Codecs](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_PROTO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/io/opt\_proto\_sig.sml](../../../../../lib/math/opt/io/opt_proto_sig.sml) |

## Synopsis

```sml
signature OPT_PROTO
structure OptProto :> OPT_PROTO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptProto`](../str/OptProto.md) | Bounded pure-SML binary Protobuf wire codecs for Google OR-Tools v10.0 `MPModelProto`, `MPModelRequest`, `MPSolutionResponse`, `GlopParameters`, `PrimalDualHybridGradientParams`, and MathOpt `ModelProto`, `ModelUpdateProto`, `SolveResultProto`, and `ComputeInfeasibleSubsystemResultProto` over `ProtoWire` and `ByteBuf`. | [lib/math/opt/io/opt\_proto.sml](../../../../../lib/math/opt/io/opt_proto.sml) |

Bounded pure-SML binary Protobuf wire codecs for Google OR-Tools linear,
mixed-integer, quadratic, conic, Glop, PDLP, and MathOpt messages.

Matches official OR-Tools v10.0 proto2 and proto3 field numbers, wire types,
packed repeated encodings, and default semantics for `MPModelProto`,
`MPModelRequest`, `MPSolutionResponse`, `GlopParameters`,
`PrimalDualHybridGradientParams`, and MathOpt `ModelProto`,
`ModelUpdateProto`, `SolveResultProto`, and
`ComputeInfeasibleSubsystemResultProto`, enforcing `#maxBytes`, `#maxVars`,
`#maxCons`, and `#maxNnz` of [`OptLimits.t`](../../opt/sig/OPT_LIMITS.md#type-t) pre-allocation.

**Equivalents** Google OR-Tools v10.0 `ortools/linear_solver/linear_solver.proto`,
`ortools/glop/parameters.proto`, `ortools/pdlp/solvers.proto`,
`ortools/math_opt/model.proto`, `ortools/math_opt/model_update.proto`,
`ortools/math_opt/result.proto`, `ortools/math_opt/solution.proto`,
`ortools/math_opt/infeasible_subsystem.proto`,
`ortools/math_opt/sparse_containers.proto`.

## Contents

[MPModelProto &amp; MPModelRequest](#mpmodelproto--mpmodelrequest) &middot;
[MPSolutionResponse](#mpsolutionresponse) &middot;
[PDLP PrimalDualHybridGradientParams](#pdlp-primaldualhybridgradientparams) &middot;
[Glop GlopParameters](#glop-glopparameters) &middot;
[MathOpt Proto3 Types](#mathopt-proto3-types) &middot;
[MathOpt ModelProto](#mathopt-modelproto) &middot;
[MathOpt ModelUpdateProto](#mathopt-modelupdateproto) &middot;
[MathOpt SolveResultProto](#mathopt-solveresultproto) &middot;
[MathOpt ComputeInfeasibleSubsystemResultProto](#mathopt-computeinfeasiblesubsystemresultproto)

## Interface

<pre>
signature OPT_PROTO =
sig
  datatype <a href="#type-solver_type">solver_type</a> =
      <a href="#con-solverglop">SolverGlop</a>
    | <a href="#con-solverpdlp">SolverPdlp</a>
    | <a href="#con-solversat">SolverSat</a>
    | <a href="#con-solverscip">SolverScip</a>
    | <a href="#con-solverhighs">SolverHighs</a>
  val <a href="#val-encodempmodel">encodeMpModel</a> : OptModel.t -&gt; Word8Vector.vector
  val <a href="#val-decodempmodel">decodeMpModel</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; OptModel.t
  val <a href="#val-encodempmodelrequest">encodeMpModelRequest</a> : {
    <a href="#fld-encodempmodelrequest.model">model</a> : OptModel.t,
    <a href="#fld-encodempmodelrequest.solvertype">solverType</a> : solver_type,
    <a href="#fld-encodempmodelrequest.timelimitsec">timeLimitSec</a> : real option,
    <a href="#fld-encodempmodelrequest.enableoutput">enableOutput</a> : bool,
    <a href="#fld-encodempmodelrequest.solverspecificparams">solverSpecificParams</a> : string
  } -&gt; Word8Vector.vector
  val <a href="#val-decodempmodelrequest">decodeMpModelRequest</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; {
    <a href="#fld-decodempmodelrequest.model">model</a> : OptModel.t,
    <a href="#fld-decodempmodelrequest.solvertype">solverType</a> : solver_type,
    <a href="#fld-decodempmodelrequest.timelimitsec">timeLimitSec</a> : real option,
    <a href="#fld-decodempmodelrequest.enableoutput">enableOutput</a> : bool,
    <a href="#fld-decodempmodelrequest.solverspecificparams">solverSpecificParams</a> : string
  }
  val <a href="#val-encodempsolution">encodeMpSolution</a> : OptLp.solution -&gt; Word8Vector.vector
  val <a href="#val-decodempsolution">decodeMpSolution</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; {
    <a href="#fld-decodempsolution.status">status</a> : OptLp.status,
    <a href="#fld-decodempsolution.objval">objVal</a> : real,
    <a href="#fld-decodempsolution.x">x</a> : RealVector.vector,
    <a href="#fld-decodempsolution.y">y</a> : RealVector.vector,
    <a href="#fld-decodempsolution.z">z</a> : RealVector.vector
  }
  val <a href="#val-encodepdlpparams">encodePdlpParams</a> : OptPdlp.options -&gt; Word8Vector.vector
  val <a href="#val-decodepdlpparams">decodePdlpParams</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; OptPdlp.options
  val <a href="#val-encodeglopparams">encodeGlopParams</a> : OptLp.options -&gt; Word8Vector.vector
  val <a href="#val-decodeglopparams">decodeGlopParams</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; OptLp.options
  datatype <a href="#type-mathopt_feasibility">mathopt_feasibility</a> =
      <a href="#con-feasunspecified">FeasUnspecified</a>
    | <a href="#con-feasundetermined">FeasUndetermined</a>
    | <a href="#con-feasfeasible">FeasFeasible</a>
    | <a href="#con-feasinfeasible">FeasInfeasible</a>
  datatype <a href="#type-mathopt_limit">mathopt_limit</a> =
      <a href="#con-limitunspecified">LimitUnspecified</a>
    | <a href="#con-limitundetermined">LimitUndetermined</a>
    | <a href="#con-limititeration">LimitIteration</a>
    | <a href="#con-limittime">LimitTime</a>
    | <a href="#con-limitnode">LimitNode</a>
    | <a href="#con-limitsolution">LimitSolution</a>
    | <a href="#con-limitmemory">LimitMemory</a>
    | <a href="#con-limitobjective">LimitObjective</a>
    | <a href="#con-limitnorm">LimitNorm</a>
    | <a href="#con-limitinterrupted">LimitInterrupted</a>
    | <a href="#con-limitslowprogress">LimitSlowProgress</a>
    | <a href="#con-limitother">LimitOther</a>
    | <a href="#con-limitcutoff">LimitCutoff</a>
  type <a href="#type-mathopt_new_var">mathopt_new_var</a> = {
    <a href="#fld-mathopt_new_var.id">id</a> : int,
    <a href="#fld-mathopt_new_var.name">name</a> : string,
    <a href="#fld-mathopt_new_var.lower">lower</a> : real,
    <a href="#fld-mathopt_new_var.upper">upper</a> : real,
    <a href="#fld-mathopt_new_var.kind">kind</a> : OptModel.var_kind
  }
  type <a href="#type-mathopt_new_lin_con">mathopt_new_lin_con</a> = {
    <a href="#fld-mathopt_new_lin_con.id">id</a> : int,
    <a href="#fld-mathopt_new_lin_con.name">name</a> : string,
    <a href="#fld-mathopt_new_lin_con.lower">lower</a> : real,
    <a href="#fld-mathopt_new_lin_con.upper">upper</a> : real
  }
  type <a href="#type-mathopt_quad_con_raw">mathopt_quad_con_raw</a> = {
    <a href="#fld-mathopt_quad_con_raw.name">name</a> : string,
    <a href="#fld-mathopt_quad_con_raw.lower">lower</a> : real,
    <a href="#fld-mathopt_quad_con_raw.upper">upper</a> : real,
    <a href="#fld-mathopt_quad_con_raw.lin">lin</a> : (int * real) list,
    <a href="#fld-mathopt_quad_con_raw.quad">quad</a> : (int * int * real) list
  }
  type <a href="#type-mathopt_soc_con_raw">mathopt_soc_con_raw</a> = {
    <a href="#fld-mathopt_soc_con_raw.name">name</a> : string,
    <a href="#fld-mathopt_soc_con_raw.upperbound">upperBound</a> : (int * real) list * real,
    <a href="#fld-mathopt_soc_con_raw.args">args</a> : ((int * real) list * real) list
  }
  type <a href="#type-mathopt_aux_obj_update">mathopt_aux_obj_update</a> = {
    <a href="#fld-mathopt_aux_obj_update.senseupdate">senseUpdate</a> : OptModel.sense option,
    <a href="#fld-mathopt_aux_obj_update.offsetupdate">offsetUpdate</a> : real option,
    <a href="#fld-mathopt_aux_obj_update.linupdates">linUpdates</a> : (int * real) list,
    <a href="#fld-mathopt_aux_obj_update.priorityupdate">priorityUpdate</a> : int option
  }
  type <a href="#type-mathopt_update">mathopt_update</a> = {
    <a href="#fld-mathopt_update.deletedvars">deletedVars</a> : int list,
    <a href="#fld-mathopt_update.deletedlincons">deletedLinCons</a> : int list,
    <a href="#fld-mathopt_update.varlowerupdates">varLowerUpdates</a> : (int * real) list,
    <a href="#fld-mathopt_update.varupperupdates">varUpperUpdates</a> : (int * real) list,
    <a href="#fld-mathopt_update.varintupdates">varIntUpdates</a> : (int * bool) list,
    <a href="#fld-mathopt_update.linconlowerupdates">linConLowerUpdates</a> : (int * real) list,
    <a href="#fld-mathopt_update.linconupperupdates">linConUpperUpdates</a> : (int * real) list,
    <a href="#fld-mathopt_update.newvars">newVars</a> : mathopt_new_var list,
    <a href="#fld-mathopt_update.newlincons">newLinCons</a> : mathopt_new_lin_con list,
    <a href="#fld-mathopt_update.objsenseupdate">objSenseUpdate</a> : OptModel.sense option,
    <a href="#fld-mathopt_update.objoffsetupdate">objOffsetUpdate</a> : real option,
    <a href="#fld-mathopt_update.objlinupdates">objLinUpdates</a> : (int * real) list,
    <a href="#fld-mathopt_update.objquadupdates">objQuadUpdates</a> : (int * int * real) list,
    <a href="#fld-mathopt_update.objpriorityupdate">objPriorityUpdate</a> : int option,
    <a href="#fld-mathopt_update.matrixupdates">matrixUpdates</a> : (int * int * real) list,
    <a href="#fld-mathopt_update.deletedquadcons">deletedQuadCons</a> : int list,
    <a href="#fld-mathopt_update.newquadcons">newQuadCons</a> : (int * mathopt_quad_con_raw) list,
    <a href="#fld-mathopt_update.deletedsoccons">deletedSocCons</a> : int list,
    <a href="#fld-mathopt_update.newsoccons">newSocCons</a> : (int * mathopt_soc_con_raw) list,
    <a href="#fld-mathopt_update.deletedsos1cons">deletedSos1Cons</a> : int list,
    <a href="#fld-mathopt_update.newsos1cons">newSos1Cons</a> : (int * OptModel.sos_con) list,
    <a href="#fld-mathopt_update.deletedsos2cons">deletedSos2Cons</a> : int list,
    <a href="#fld-mathopt_update.newsos2cons">newSos2Cons</a> : (int * OptModel.sos_con) list,
    <a href="#fld-mathopt_update.deletedindicatorcons">deletedIndicatorCons</a> : int list,
    <a href="#fld-mathopt_update.newindicatorcons">newIndicatorCons</a> : (int * OptModel.indicator_con) list,
    <a href="#fld-mathopt_update.deletedauxobjs">deletedAuxObjs</a> : int list,
    <a href="#fld-mathopt_update.newauxobjs">newAuxObjs</a> : (int * OptModel.aux_objective) list,
    <a href="#fld-mathopt_update.auxobjupdates">auxObjUpdates</a> : (int * mathopt_aux_obj_update) list
  }
  type <a href="#type-mathopt_primal_solution">mathopt_primal_solution</a> = {
    <a href="#fld-mathopt_primal_solution.variablevalues">variableValues</a> : (int * real) list,
    <a href="#fld-mathopt_primal_solution.objectivevalue">objectiveValue</a> : real,
    <a href="#fld-mathopt_primal_solution.auxobjectivevalues">auxObjectiveValues</a> : (int * real) list,
    <a href="#fld-mathopt_primal_solution.feasibilitystatus">feasibilityStatus</a> : mathopt_feasibility
  }
  type <a href="#type-mathopt_dual_solution">mathopt_dual_solution</a> = {
    <a href="#fld-mathopt_dual_solution.dualvalues">dualValues</a> : (int * real) list,
    <a href="#fld-mathopt_dual_solution.reducedcosts">reducedCosts</a> : (int * real) list,
    <a href="#fld-mathopt_dual_solution.quaddualvalues">quadDualValues</a> : (int * real) list,
    <a href="#fld-mathopt_dual_solution.objectivevalue">objectiveValue</a> : real option,
    <a href="#fld-mathopt_dual_solution.feasibilitystatus">feasibilityStatus</a> : mathopt_feasibility
  }
  type <a href="#type-mathopt_basis">mathopt_basis</a> = {
    <a href="#fld-mathopt_basis.constraintstatus">constraintStatus</a> : (int * OptLp.basis_status) list,
    <a href="#fld-mathopt_basis.variablestatus">variableStatus</a> : (int * OptLp.basis_status) list,
    <a href="#fld-mathopt_basis.basicdualfeasibility">basicDualFeasibility</a> : mathopt_feasibility
  }
  type <a href="#type-mathopt_solution">mathopt_solution</a> = {
    <a href="#fld-mathopt_solution.primal">primal</a> : mathopt_primal_solution option,
    <a href="#fld-mathopt_solution.dual">dual</a> : mathopt_dual_solution option,
    <a href="#fld-mathopt_solution.basis">basis</a> : mathopt_basis option
  }
  type <a href="#type-mathopt_dual_ray">mathopt_dual_ray</a> = {
    <a href="#fld-mathopt_dual_ray.dualvalues">dualValues</a> : (int * real) list,
    <a href="#fld-mathopt_dual_ray.reducedcosts">reducedCosts</a> : (int * real) list
  }
  type <a href="#type-mathopt_result">mathopt_result</a> = {
    <a href="#fld-mathopt_result.status">status</a> : OptModel.status,
    <a href="#fld-mathopt_result.limit">limit</a> : mathopt_limit,
    <a href="#fld-mathopt_result.detail">detail</a> : string,
    <a href="#fld-mathopt_result.primalstatus">primalStatus</a> : mathopt_feasibility,
    <a href="#fld-mathopt_result.dualstatus">dualStatus</a> : mathopt_feasibility,
    <a href="#fld-mathopt_result.primalordualinfeasible">primalOrDualInfeasible</a> : bool,
    <a href="#fld-mathopt_result.primalbound">primalBound</a> : real,
    <a href="#fld-mathopt_result.dualbound">dualBound</a> : real,
    <a href="#fld-mathopt_result.solutions">solutions</a> : mathopt_solution list,
    <a href="#fld-mathopt_result.primalrays">primalRays</a> : ((int * real) list) list,
    <a href="#fld-mathopt_result.dualrays">dualRays</a> : mathopt_dual_ray list,
    <a href="#fld-mathopt_result.solvetimesec">solveTimeSec</a> : real,
    <a href="#fld-mathopt_result.simplexiterations">simplexIterations</a> : int,
    <a href="#fld-mathopt_result.barrieriterations">barrierIterations</a> : int,
    <a href="#fld-mathopt_result.firstorderiterations">firstOrderIterations</a> : int,
    <a href="#fld-mathopt_result.nodecount">nodeCount</a> : int
  }
  type <a href="#type-mathopt_model_subset">mathopt_model_subset</a> = {
    <a href="#fld-mathopt_model_subset.varbounds">varBounds</a> : (int * OptIis.bound_side) list,
    <a href="#fld-mathopt_model_subset.varintegrality">varIntegrality</a> : int list,
    <a href="#fld-mathopt_model_subset.lincons">linCons</a> : (int * OptIis.bound_side) list,
    <a href="#fld-mathopt_model_subset.quadcons">quadCons</a> : (int * OptIis.bound_side) list,
    <a href="#fld-mathopt_model_subset.soccons">socCons</a> : int list,
    <a href="#fld-mathopt_model_subset.sos1cons">sos1Cons</a> : int list,
    <a href="#fld-mathopt_model_subset.sos2cons">sos2Cons</a> : int list,
    <a href="#fld-mathopt_model_subset.indicatorcons">indicatorCons</a> : int list
  }
  type <a href="#type-mathopt_iis">mathopt_iis</a> = {
    <a href="#fld-mathopt_iis.feasibility">feasibility</a> : mathopt_feasibility,
    <a href="#fld-mathopt_iis.subset">subset</a> : mathopt_model_subset,
    <a href="#fld-mathopt_iis.isminimal">isMinimal</a> : bool
  }
  val <a href="#val-emptymathoptupdate">emptyMathOptUpdate</a> : mathopt_update
  val <a href="#val-encodemathoptmodel">encodeMathOptModel</a> : OptModel.t -&gt; Word8Vector.vector
  val <a href="#val-decodemathoptmodel">decodeMathOptModel</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; OptModel.t
  val <a href="#val-encodemathoptupdate">encodeMathOptUpdate</a> : OptModel.t * OptModel.model_edit list -&gt; Word8Vector.vector
  val <a href="#val-decodemathoptupdate">decodeMathOptUpdate</a> : OptLimits.t -&gt; OptModel.t -&gt; Word8Vector.vector -&gt; OptModel.model_edit list
  val <a href="#val-encodemathoptupdateraw">encodeMathOptUpdateRaw</a> : mathopt_update -&gt; Word8Vector.vector
  val <a href="#val-decodemathoptupdateraw">decodeMathOptUpdateRaw</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; mathopt_update
  val <a href="#val-applymathoptupdate">applyMathOptUpdate</a> : mathopt_update -&gt; OptModel.t -&gt; OptModel.t
  val <a href="#val-mathoptresultfromsolution">mathOptResultFromSolution</a> : OptModel.solution -&gt; mathopt_result
  val <a href="#val-mathoptresulttosolution">mathOptResultToSolution</a> : {
    <a href="#fld-mathoptresulttosolution.numvars">numVars</a> : int,
    <a href="#fld-mathoptresulttosolution.numlincons">numLinCons</a> : int,
    <a href="#fld-mathoptresulttosolution.problemclass">problemClass</a> : OptModel.problem_class
  } -&gt; mathopt_result -&gt; OptModel.solution
  val <a href="#val-encodemathoptresult">encodeMathOptResult</a> : mathopt_result -&gt; Word8Vector.vector
  val <a href="#val-decodemathoptresult">decodeMathOptResult</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; mathopt_result
  val <a href="#val-encodemathoptiis">encodeMathOptIis</a> : OptIis.iis -&gt; Word8Vector.vector
  val <a href="#val-decodemathoptiis">decodeMathOptIis</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; OptIis.iis
  val <a href="#val-encodemathoptiisfull">encodeMathOptIisFull</a> : mathopt_iis -&gt; Word8Vector.vector
  val <a href="#val-decodemathoptiisfull">decodeMathOptIisFull</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; mathopt_iis
end
</pre>

### <a name="type-solver_type"></a>`solver_type`

```sml
datatype solver_type =
    SolverGlop
  | SolverPdlp
  | SolverSat
  | SolverScip
  | SolverHighs
```

Solver backend selector matching OR-Tools `MPModelRequest::SolverType`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-solverglop"></a>`SolverGlop` |  | `GLOP_LINEAR_PROGRAMMING` (`2`). |
| <a name="con-solverpdlp"></a>`SolverPdlp` |  | `PDLP_LINEAR_PROGRAMMING` (`8`). |
| <a name="con-solversat"></a>`SolverSat` |  | `SAT_INTEGER_PROGRAMMING` (`14`). |
| <a name="con-solverscip"></a>`SolverScip` |  | `SCIP_MIXED_INTEGER_PROGRAMMING` (`3`). |
| <a name="con-solverhighs"></a>`SolverHighs` |  | `HIGHS_LINEAR_PROGRAMMING` (`15`). |

## MPModelProto &amp; MPModelRequest

### <a name="val-encodempmodel"></a>`encodeMpModel`

```sml
val encodeMpModel : OptModel.t -> Word8Vector.vector
```

`encodeMpModel model` encodes an LP, MILP, QP, or MIQP [`OptModel.t`](../../opt/sig/OPT_MODEL.md#type-t) as an OR-Tools `MPModelProto` wire payload.

Encodes variables, bounds, integrality flags, linear objective coefficients,
objective offset, maximization flag, linear constraints, and optional
symmetric quadratic objective Hessian (`0.5 x^T Q x` converted to
`MPQuadraticObjective` terms).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass` or `NonFiniteInput`).

### <a name="val-decodempmodel"></a>`decodeMpModel`

```sml
val decodeMpModel : OptLimits.t -> Word8Vector.vector -> OptModel.t
```

`decodeMpModel lim bytes` decodes an OR-Tools `MPModelProto` wire payload into [`OptModel.t`](../../opt/sig/OPT_MODEL.md#type-t) enforcing `lim`.

Enforces `#maxBytes`, `#maxVars`, `#maxCons`, and `#maxNnz` of `lim`,
applies proto2 defaults (`-inf`/`+inf` bounds), and accepts both packed
and unpacked repeated fields.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidModel`, or `NonFiniteInput`).

### <a name="val-encodempmodelrequest"></a>`encodeMpModelRequest`

```sml
val encodeMpModelRequest : {
  model : OptModel.t,
  solverType : solver_type,
  timeLimitSec : real option,
  enableOutput : bool,
  solverSpecificParams : string
} -> Word8Vector.vector
```

`encodeMpModelRequest req` encodes an OR-Tools `MPModelRequest` wrapping `model` and solver metadata.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass` or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodempmodelrequest.model"></a>`model` | `OptModel.t` |  |
| <a name="fld-encodempmodelrequest.solvertype"></a>`solverType` | `solver_type` |  |
| <a name="fld-encodempmodelrequest.timelimitsec"></a>`timeLimitSec` | `real option` |  |
| <a name="fld-encodempmodelrequest.enableoutput"></a>`enableOutput` | `bool` |  |
| <a name="fld-encodempmodelrequest.solverspecificparams"></a>`solverSpecificParams` | `string` |  |

### <a name="val-decodempmodelrequest"></a>`decodeMpModelRequest`

```sml
val decodeMpModelRequest : OptLimits.t -> Word8Vector.vector -> {
  model : OptModel.t,
  solverType : solver_type,
  timeLimitSec : real option,
  enableOutput : bool,
  solverSpecificParams : string
}
```

`decodeMpModelRequest lim bytes` decodes an OR-Tools `MPModelRequest` wire payload enforcing `lim`.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidModel`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodempmodelrequest.model"></a>`model` | `OptModel.t` |  |
| <a name="fld-decodempmodelrequest.solvertype"></a>`solverType` | `solver_type` |  |
| <a name="fld-decodempmodelrequest.timelimitsec"></a>`timeLimitSec` | `real option` |  |
| <a name="fld-decodempmodelrequest.enableoutput"></a>`enableOutput` | `bool` |  |
| <a name="fld-decodempmodelrequest.solverspecificparams"></a>`solverSpecificParams` | `string` |  |

## MPSolutionResponse

### <a name="val-encodempsolution"></a>`encodeMpSolution`

```sml
val encodeMpSolution : OptLp.solution -> Word8Vector.vector
```

`encodeMpSolution sol` encodes an [`OptLp.solution`](../../opt/sig/OPT_LP.md#type-solution) as an OR-Tools `MPSolutionResponse` wire payload.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`NonFiniteInput`) if any primal, dual, reduced-cost, or objective entry is NaN.

### <a name="val-decodempsolution"></a>`decodeMpSolution`

```sml
val decodeMpSolution : OptLimits.t -> Word8Vector.vector -> {
  status : OptLp.status,
  objVal : real,
  x : RealVector.vector,
  y : RealVector.vector,
  z : RealVector.vector
}
```

`decodeMpSolution lim bytes` decodes an OR-Tools `MPSolutionResponse` payload enforcing `lim`.

Enforces `#maxBytes`, `#maxVars` (on primal and reduced-cost vectors), and
`#maxCons` (on dual vector) of `lim`.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodempsolution.status"></a>`status` | `OptLp.status` |  |
| <a name="fld-decodempsolution.objval"></a>`objVal` | `real` |  |
| <a name="fld-decodempsolution.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-decodempsolution.y"></a>`y` | `RealVector.vector` |  |
| <a name="fld-decodempsolution.z"></a>`z` | `RealVector.vector` |  |

## PDLP PrimalDualHybridGradientParams

### <a name="val-encodepdlpparams"></a>`encodePdlpParams`

```sml
val encodePdlpParams : OptPdlp.options -> Word8Vector.vector
```

`encodePdlpParams opts` encodes [`OptPdlp.options`](../../opt/sig/OPT_PDLP.md#type-options) as an OR-Tools `PrimalDualHybridGradientParams` payload.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig` or `NonFiniteInput`) if any parameter is invalid or non-finite.

### <a name="val-decodepdlpparams"></a>`decodePdlpParams`

```sml
val decodePdlpParams : OptLimits.t -> Word8Vector.vector -> OptPdlp.options
```

`decodePdlpParams lim bytes` decodes an OR-Tools `PrimalDualHybridGradientParams` payload enforcing `lim`.

Supports both `SimpleOptimalityCriteria` and `DetailedOptimalityCriteria`,
attaching `lim` as the returned options record's `#limits` field.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidConfig`, or `NonFiniteInput`).

## Glop GlopParameters

### <a name="val-encodeglopparams"></a>`encodeGlopParams`

```sml
val encodeGlopParams : OptLp.options -> Word8Vector.vector
```

`encodeGlopParams opts` encodes [`OptLp.options`](../../opt/sig/OPT_LP.md#type-options) as an OR-Tools `GlopParameters` wire payload.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig` or `NonFiniteInput`) if any tolerance or limit is invalid.

### <a name="val-decodeglopparams"></a>`decodeGlopParams`

```sml
val decodeGlopParams : OptLimits.t -> Word8Vector.vector -> OptLp.options
```

`decodeGlopParams lim bytes` decodes an OR-Tools `GlopParameters` wire payload enforcing `lim`.

Attaches `lim` as the returned options record's `#limits` field.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidConfig`, or `NonFiniteInput`).

## MathOpt Proto3 Types

### <a name="type-mathopt_feasibility"></a>`mathopt_feasibility`

```sml
datatype mathopt_feasibility =
    FeasUnspecified
  | FeasUndetermined
  | FeasFeasible
  | FeasInfeasible
```

Feasibility claim matching MathOpt `FeasibilityStatusProto` and `SolutionStatusProto`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-feasunspecified"></a>`FeasUnspecified` |  | Guard value representing no feasibility claim (`0`). |
| <a name="con-feasundetermined"></a>`FeasUndetermined` |  | Solver does not claim feasibility or infeasibility (`1`). |
| <a name="con-feasfeasible"></a>`FeasFeasible` |  | Solver claims the problem or solution is feasible (`2`). |
| <a name="con-feasinfeasible"></a>`FeasInfeasible` |  | Solver claims the problem or solution is infeasible (`3`). |

### <a name="type-mathopt_limit"></a>`mathopt_limit`

```sml
datatype mathopt_limit =
    LimitUnspecified
  | LimitUndetermined
  | LimitIteration
  | LimitTime
  | LimitNode
  | LimitSolution
  | LimitMemory
  | LimitObjective
  | LimitNorm
  | LimitInterrupted
  | LimitSlowProgress
  | LimitOther
  | LimitCutoff
```

Early termination limit matching MathOpt `LimitProto`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-limitunspecified"></a>`LimitUnspecified` |  | Terminated without hitting a configured limit (`0`). |
| <a name="con-limitundetermined"></a>`LimitUndetermined` |  | Underlying solver did not identify which limit fired (`1`). |
| <a name="con-limititeration"></a>`LimitIteration` |  | Maximum simplex, barrier, or first-order iterations reached (`2`). |
| <a name="con-limittime"></a>`LimitTime` |  | Wall-clock time limit reached (`3`). |
| <a name="con-limitnode"></a>`LimitNode` |  | Maximum branch-and-bound tree nodes reached (`4`). |
| <a name="con-limitsolution"></a>`LimitSolution` |  | Maximum solution count limit reached (`5`). |
| <a name="con-limitmemory"></a>`LimitMemory` |  | Memory budget exhausted (`6`). |
| <a name="con-limitobjective"></a>`LimitObjective` |  | Target objective or best-bound limit reached (`7`). |
| <a name="con-limitnorm"></a>`LimitNorm` |  | Iterate norm limit exceeded (`8`). |
| <a name="con-limitinterrupted"></a>`LimitInterrupted` |  | Interrupted by user signal or callback action (`9`). |
| <a name="con-limitslowprogress"></a>`LimitSlowProgress` |  | Solver stalled with insufficient progress (`10`). |
| <a name="con-limitother"></a>`LimitOther` |  | Solver-specific limit not covered by standard variants (`11`). |
| <a name="con-limitcutoff"></a>`LimitCutoff` |  | Objective cutoff threshold reached (`12`). |

### <a name="type-mathopt_new_var"></a>`mathopt_new_var`

```sml
type mathopt_new_var = {
  id : int,
  name : string,
  lower : real,
  upper : real,
  kind : OptModel.var_kind
}
```

Newly added decision variable in MathOpt `ModelUpdateProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_new_var.id"></a>`id` | `int` | Non-negative monotonic variable ID strictly above prior IDs. |
| <a name="fld-mathopt_new_var.name"></a>`name` | `string` | Optional human-readable variable name (empty if unnamed). |
| <a name="fld-mathopt_new_var.lower"></a>`lower` | `real` | Variable lower bound in `[-inf, inf)`. |
| <a name="fld-mathopt_new_var.upper"></a>`upper` | `real` | Variable upper bound in `(-inf, inf]`. |
| <a name="fld-mathopt_new_var.kind"></a>`kind` | `OptModel.var_kind` | Integrality classification (`Continuous`, `Integer`, or `Binary`). |

### <a name="type-mathopt_new_lin_con"></a>`mathopt_new_lin_con`

```sml
type mathopt_new_lin_con = {
  id : int,
  name : string,
  lower : real,
  upper : real
}
```

Newly added linear constraint header in MathOpt `ModelUpdateProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_new_lin_con.id"></a>`id` | `int` | Non-negative monotonic linear constraint ID strictly above prior IDs. |
| <a name="fld-mathopt_new_lin_con.name"></a>`name` | `string` | Optional human-readable constraint name (empty if unnamed). |
| <a name="fld-mathopt_new_lin_con.lower"></a>`lower` | `real` | Constraint lower bound in `[-inf, inf)`. |
| <a name="fld-mathopt_new_lin_con.upper"></a>`upper` | `real` | Constraint upper bound in `(-inf, inf]`. |

### <a name="type-mathopt_quad_con_raw"></a>`mathopt_quad_con_raw`

```sml
type mathopt_quad_con_raw = {
  name : string,
  lower : real,
  upper : real,
  lin : (int * real) list,
  quad : (int * int * real) list
}
```

Raw sparse quadratic constraint payload matching MathOpt `QuadraticConstraintProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_quad_con_raw.name"></a>`name` | `string` | Human-readable quadratic constraint name. |
| <a name="fld-mathopt_quad_con_raw.lower"></a>`lower` | `real` | Lower bound in `[-inf, inf)`. |
| <a name="fld-mathopt_quad_con_raw.upper"></a>`upper` | `real` | Upper bound in `(-inf, inf]`. |
| <a name="fld-mathopt_quad_con_raw.lin"></a>`lin` | `(int * real) list` | Sparse `(varId, coeff)` linear terms. |
| <a name="fld-mathopt_quad_con_raw.quad"></a>`quad` | `(int * int * real) list` | Upper-triangular `(rowVarId, colVarId, coeff)` quadratic terms. |

### <a name="type-mathopt_soc_con_raw"></a>`mathopt_soc_con_raw`

```sml
type mathopt_soc_con_raw = {
  name : string,
  upperBound : (int * real) list * real,
  args : ((int * real) list * real) list
}
```

Raw sparse second-order cone constraint matching MathOpt `SecondOrderConeConstraintProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_soc_con_raw.name"></a>`name` | `string` | Human-readable SOC constraint name. |
| <a name="fld-mathopt_soc_con_raw.upperbound"></a>`upperBound` | `(int * real) list * real` | Affine upper-bound expression `(terms, offset)`. |
| <a name="fld-mathopt_soc_con_raw.args"></a>`args` | `((int * real) list * real) list` | Affine expressions passed to the Euclidean norm. |

### <a name="type-mathopt_aux_obj_update"></a>`mathopt_aux_obj_update`

```sml
type mathopt_aux_obj_update = {
  senseUpdate : OptModel.sense option,
  offsetUpdate : real option,
  linUpdates : (int * real) list,
  priorityUpdate : int option
}
```

In-place update to an existing auxiliary objective matching MathOpt `ObjectiveUpdatesProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_aux_obj_update.senseupdate"></a>`senseUpdate` | `OptModel.sense option` | Optional updated optimization direction. |
| <a name="fld-mathopt_aux_obj_update.offsetupdate"></a>`offsetUpdate` | `real option` | Optional updated finite constant offset. |
| <a name="fld-mathopt_aux_obj_update.linupdates"></a>`linUpdates` | `(int * real) list` | Sparse `(varId, coeff)` linear updates (`0.0` removes term). |
| <a name="fld-mathopt_aux_obj_update.priorityupdate"></a>`priorityUpdate` | `int option` | Optional updated non-negative objective priority. |

### <a name="type-mathopt_update"></a>`mathopt_update`

```sml
type mathopt_update = {
  deletedVars : int list,
  deletedLinCons : int list,
  varLowerUpdates : (int * real) list,
  varUpperUpdates : (int * real) list,
  varIntUpdates : (int * bool) list,
  linConLowerUpdates : (int * real) list,
  linConUpperUpdates : (int * real) list,
  newVars : mathopt_new_var list,
  newLinCons : mathopt_new_lin_con list,
  objSenseUpdate : OptModel.sense option,
  objOffsetUpdate : real option,
  objLinUpdates : (int * real) list,
  objQuadUpdates : (int * int * real) list,
  objPriorityUpdate : int option,
  matrixUpdates : (int * int * real) list,
  deletedQuadCons : int list,
  newQuadCons : (int * mathopt_quad_con_raw) list,
  deletedSocCons : int list,
  newSocCons : (int * mathopt_soc_con_raw) list,
  deletedSos1Cons : int list,
  newSos1Cons : (int * OptModel.sos_con) list,
  deletedSos2Cons : int list,
  newSos2Cons : (int * OptModel.sos_con) list,
  deletedIndicatorCons : int list,
  newIndicatorCons : (int * OptModel.indicator_con) list,
  deletedAuxObjs : int list,
  newAuxObjs : (int * OptModel.aux_objective) list,
  auxObjUpdates : (int * mathopt_aux_obj_update) list
}
```

Complete incremental model diff matching MathOpt `ModelUpdateProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_update.deletedvars"></a>`deletedVars` | `int list` | Strictly increasing deleted variable IDs. |
| <a name="fld-mathopt_update.deletedlincons"></a>`deletedLinCons` | `int list` | Strictly increasing deleted linear constraint IDs. |
| <a name="fld-mathopt_update.varlowerupdates"></a>`varLowerUpdates` | `(int * real) list` | Sparse `(varId, lower)` updates on existing variables. |
| <a name="fld-mathopt_update.varupperupdates"></a>`varUpperUpdates` | `(int * real) list` | Sparse `(varId, upper)` updates on existing variables. |
| <a name="fld-mathopt_update.varintupdates"></a>`varIntUpdates` | `(int * bool) list` | Sparse `(varId, isInteger)` updates on existing variables. |
| <a name="fld-mathopt_update.linconlowerupdates"></a>`linConLowerUpdates` | `(int * real) list` | Sparse `(conId, lower)` updates on existing linear constraints. |
| <a name="fld-mathopt_update.linconupperupdates"></a>`linConUpperUpdates` | `(int * real) list` | Sparse `(conId, upper)` updates on existing linear constraints. |
| <a name="fld-mathopt_update.newvars"></a>`newVars` | `mathopt_new_var list` | New variables appended with strictly increasing IDs. |
| <a name="fld-mathopt_update.newlincons"></a>`newLinCons` | `mathopt_new_lin_con list` | New linear constraints appended with strictly increasing IDs. |
| <a name="fld-mathopt_update.objsenseupdate"></a>`objSenseUpdate` | `OptModel.sense option` | Optional update to primary objective direction. |
| <a name="fld-mathopt_update.objoffsetupdate"></a>`objOffsetUpdate` | `real option` | Optional update to primary objective constant offset. |
| <a name="fld-mathopt_update.objlinupdates"></a>`objLinUpdates` | `(int * real) list` | Sparse `(varId, coeff)` primary linear objective updates. |
| <a name="fld-mathopt_update.objquadupdates"></a>`objQuadUpdates` | `(int * int * real) list` | Upper-triangular `(rowId, colId, coeff)` primary quadratic updates. |
| <a name="fld-mathopt_update.objpriorityupdate"></a>`objPriorityUpdate` | `int option` | Optional update to primary objective priority. |
| <a name="fld-mathopt_update.matrixupdates"></a>`matrixUpdates` | `(int * int * real) list` | Row-major `(conId, varId, coeff)` constraint matrix updates. |
| <a name="fld-mathopt_update.deletedquadcons"></a>`deletedQuadCons` | `int list` | Strictly increasing deleted quadratic constraint IDs. |
| <a name="fld-mathopt_update.newquadcons"></a>`newQuadCons` | `(int * mathopt_quad_con_raw) list` | Newly added `(id, constraint)` quadratic constraints. |
| <a name="fld-mathopt_update.deletedsoccons"></a>`deletedSocCons` | `int list` | Strictly increasing deleted SOC constraint IDs. |
| <a name="fld-mathopt_update.newsoccons"></a>`newSocCons` | `(int * mathopt_soc_con_raw) list` | Newly added `(id, constraint)` second-order cone constraints. |
| <a name="fld-mathopt_update.deletedsos1cons"></a>`deletedSos1Cons` | `int list` | Strictly increasing deleted SOS1 constraint IDs. |
| <a name="fld-mathopt_update.newsos1cons"></a>`newSos1Cons` | `(int * OptModel.sos_con) list` | Newly added `(id, constraint)` SOS1 constraints. |
| <a name="fld-mathopt_update.deletedsos2cons"></a>`deletedSos2Cons` | `int list` | Strictly increasing deleted SOS2 constraint IDs. |
| <a name="fld-mathopt_update.newsos2cons"></a>`newSos2Cons` | `(int * OptModel.sos_con) list` | Newly added `(id, constraint)` SOS2 constraints. |
| <a name="fld-mathopt_update.deletedindicatorcons"></a>`deletedIndicatorCons` | `int list` | Strictly increasing deleted indicator constraint IDs. |
| <a name="fld-mathopt_update.newindicatorcons"></a>`newIndicatorCons` | `(int * OptModel.indicator_con) list` | Newly added `(id, constraint)` indicator constraints. |
| <a name="fld-mathopt_update.deletedauxobjs"></a>`deletedAuxObjs` | `int list` | Strictly increasing deleted auxiliary objective IDs. |
| <a name="fld-mathopt_update.newauxobjs"></a>`newAuxObjs` | `(int * OptModel.aux_objective) list` | Newly added `(id, objective)` auxiliary objectives. |
| <a name="fld-mathopt_update.auxobjupdates"></a>`auxObjUpdates` | `(int * mathopt_aux_obj_update) list` | In-place `(id, update)` auxiliary objective updates. |

### <a name="type-mathopt_primal_solution"></a>`mathopt_primal_solution`

```sml
type mathopt_primal_solution = {
  variableValues : (int * real) list,
  objectiveValue : real,
  auxObjectiveValues : (int * real) list,
  feasibilityStatus : mathopt_feasibility
}
```

Primal assignment matching MathOpt `PrimalSolutionProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_primal_solution.variablevalues"></a>`variableValues` | `(int * real) list` | Sparse `(varId, value)` primal variable assignment. |
| <a name="fld-mathopt_primal_solution.objectivevalue"></a>`objectiveValue` | `real` | Finite primal objective value reported by the solver. |
| <a name="fld-mathopt_primal_solution.auxobjectivevalues"></a>`auxObjectiveValues` | `(int * real) list` | Auxiliary objective `(objId, value)` evaluations. |
| <a name="fld-mathopt_primal_solution.feasibilitystatus"></a>`feasibilityStatus` | `mathopt_feasibility` | Solver feasibility claim for this primal point. |

### <a name="type-mathopt_dual_solution"></a>`mathopt_dual_solution`

```sml
type mathopt_dual_solution = {
  dualValues : (int * real) list,
  reducedCosts : (int * real) list,
  quadDualValues : (int * real) list,
  objectiveValue : real option,
  feasibilityStatus : mathopt_feasibility
}
```

Dual assignment matching MathOpt `DualSolutionProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_dual_solution.dualvalues"></a>`dualValues` | `(int * real) list` | Sparse `(linConId, dual)` linear constraint multipliers. |
| <a name="fld-mathopt_dual_solution.reducedcosts"></a>`reducedCosts` | `(int * real) list` | Sparse `(varId, reducedCost)` variable bound multipliers. |
| <a name="fld-mathopt_dual_solution.quaddualvalues"></a>`quadDualValues` | `(int * real) list` | Sparse `(quadConId, dual)` quadratic constraint multipliers. |
| <a name="fld-mathopt_dual_solution.objectivevalue"></a>`objectiveValue` | `real option` | Optional dual objective value reported by the solver. |
| <a name="fld-mathopt_dual_solution.feasibilitystatus"></a>`feasibilityStatus` | `mathopt_feasibility` | Solver feasibility claim for this dual point. |

### <a name="type-mathopt_basis"></a>`mathopt_basis`

```sml
type mathopt_basis = {
  constraintStatus : (int * OptLp.basis_status) list,
  variableStatus : (int * OptLp.basis_status) list,
  basicDualFeasibility : mathopt_feasibility
}
```

Simplex vertex basis matching MathOpt `BasisProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_basis.constraintstatus"></a>`constraintStatus` | `(int * OptLp.basis_status) list` | Sparse `(linConId, status)` linear constraint statuses. |
| <a name="fld-mathopt_basis.variablestatus"></a>`variableStatus` | `(int * OptLp.basis_status) list` | Sparse `(varId, status)` variable basis statuses. |
| <a name="fld-mathopt_basis.basicdualfeasibility"></a>`basicDualFeasibility` | `mathopt_feasibility` | Dual feasibility status of the basic solution. |

### <a name="type-mathopt_solution"></a>`mathopt_solution`

```sml
type mathopt_solution = {
  primal : mathopt_primal_solution option,
  dual : mathopt_dual_solution option,
  basis : mathopt_basis option
}
```

Bundled primal, dual, and basis entry matching MathOpt `SolutionProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_solution.primal"></a>`primal` | `mathopt_primal_solution option` | Optional primal solution payload. |
| <a name="fld-mathopt_solution.dual"></a>`dual` | `mathopt_dual_solution option` | Optional dual solution payload. |
| <a name="fld-mathopt_solution.basis"></a>`basis` | `mathopt_basis option` | Optional simplex basis payload. |

### <a name="type-mathopt_dual_ray"></a>`mathopt_dual_ray`

```sml
type mathopt_dual_ray = {
  dualValues : (int * real) list,
  reducedCosts : (int * real) list
}
```

Dual infeasibility certificate matching MathOpt `DualRayProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_dual_ray.dualvalues"></a>`dualValues` | `(int * real) list` | Sparse `(linConId, value)` Farkas dual ray on linear constraints. |
| <a name="fld-mathopt_dual_ray.reducedcosts"></a>`reducedCosts` | `(int * real) list` | Sparse `(varId, value)` reduced-cost ray on decision variables. |

### <a name="type-mathopt_result"></a>`mathopt_result`

```sml
type mathopt_result = {
  status : OptModel.status,
  limit : mathopt_limit,
  detail : string,
  primalStatus : mathopt_feasibility,
  dualStatus : mathopt_feasibility,
  primalOrDualInfeasible : bool,
  primalBound : real,
  dualBound : real,
  solutions : mathopt_solution list,
  primalRays : ((int * real) list) list,
  dualRays : mathopt_dual_ray list,
  solveTimeSec : real,
  simplexIterations : int,
  barrierIterations : int,
  firstOrderIterations : int,
  nodeCount : int
}
```

Complete MathOpt `SolveResultProto` payload interoperable with [`OptModel.solution`](../../opt/sig/OPT_MODEL.md#type-solution).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_result.status"></a>`status` | `OptModel.status` | Termination status mapped to `OptModel.status`. |
| <a name="fld-mathopt_result.limit"></a>`limit` | `mathopt_limit` | Early stopping limit when terminated before optimality. |
| <a name="fld-mathopt_result.detail"></a>`detail` | `string` | Optional solver-specific termination detail string. |
| <a name="fld-mathopt_result.primalstatus"></a>`primalStatus` | `mathopt_feasibility` | Claimed feasibility status of the primal problem. |
| <a name="fld-mathopt_result.dualstatus"></a>`dualStatus` | `mathopt_feasibility` | Claimed feasibility status of the dual problem. |
| <a name="fld-mathopt_result.primalordualinfeasible"></a>`primalOrDualInfeasible` | `bool` | `true` when primal or dual is infeasible without distinguishing which. |
| <a name="fld-mathopt_result.primalbound"></a>`primalBound` | `real` | Best primal objective bound (may be infinite, never NaN). |
| <a name="fld-mathopt_result.dualbound"></a>`dualBound` | `real` | Best dual objective bound (may be infinite, never NaN). |
| <a name="fld-mathopt_result.solutions"></a>`solutions` | `mathopt_solution list` | Ordered list of returned primal, dual, and basis solutions. |
| <a name="fld-mathopt_result.primalrays"></a>`primalRays` | `((int * real) list) list` | Primal recession rays certifying unboundedness. |
| <a name="fld-mathopt_result.dualrays"></a>`dualRays` | `mathopt_dual_ray list` | Dual Farkas rays certifying primal infeasibility. |
| <a name="fld-mathopt_result.solvetimesec"></a>`solveTimeSec` | `real` | Elapsed solve wall-clock time in seconds (`>= 0.0`). |
| <a name="fld-mathopt_result.simplexiterations"></a>`simplexIterations` | `int` | Simplex pivot count (`>= 0`). |
| <a name="fld-mathopt_result.barrieriterations"></a>`barrierIterations` | `int` | Interior-point barrier iteration count (`>= 0`). |
| <a name="fld-mathopt_result.firstorderiterations"></a>`firstOrderIterations` | `int` | First-order PDLP iteration count (`>= 0`). |
| <a name="fld-mathopt_result.nodecount"></a>`nodeCount` | `int` | Branch-and-bound tree node count (`>= 0`). |

### <a name="type-mathopt_model_subset"></a>`mathopt_model_subset`

```sml
type mathopt_model_subset = {
  varBounds : (int * OptIis.bound_side) list,
  varIntegrality : int list,
  linCons : (int * OptIis.bound_side) list,
  quadCons : (int * OptIis.bound_side) list,
  socCons : int list,
  sos1Cons : int list,
  sos2Cons : int list,
  indicatorCons : int list
}
```

Constraint and variable-bound subset matching MathOpt `ModelSubsetProto`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_model_subset.varbounds"></a>`varBounds` | `(int * OptIis.bound_side) list` | Sorted `(varId, side)` variable bounds in the subset. |
| <a name="fld-mathopt_model_subset.varintegrality"></a>`varIntegrality` | `int list` | Strictly increasing variable IDs whose integrality is included. |
| <a name="fld-mathopt_model_subset.lincons"></a>`linCons` | `(int * OptIis.bound_side) list` | Sorted `(linConId, side)` linear constraint bounds in the subset. |
| <a name="fld-mathopt_model_subset.quadcons"></a>`quadCons` | `(int * OptIis.bound_side) list` | Sorted `(quadConId, side)` quadratic constraint bounds in the subset. |
| <a name="fld-mathopt_model_subset.soccons"></a>`socCons` | `int list` | Strictly increasing second-order cone constraint IDs. |
| <a name="fld-mathopt_model_subset.sos1cons"></a>`sos1Cons` | `int list` | Strictly increasing SOS1 constraint IDs. |
| <a name="fld-mathopt_model_subset.sos2cons"></a>`sos2Cons` | `int list` | Strictly increasing SOS2 constraint IDs. |
| <a name="fld-mathopt_model_subset.indicatorcons"></a>`indicatorCons` | `int list` | Strictly increasing indicator constraint IDs. |

### <a name="type-mathopt_iis"></a>`mathopt_iis`

```sml
type mathopt_iis = {
  feasibility : mathopt_feasibility,
  subset : mathopt_model_subset,
  isMinimal : bool
}
```

Full MathOpt `ComputeInfeasibleSubsystemResultProto` payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathopt_iis.feasibility"></a>`feasibility` | `mathopt_feasibility` | Primal feasibility claim of the input model. |
| <a name="fld-mathopt_iis.subset"></a>`subset` | `mathopt_model_subset` | Identified infeasible subsystem when infeasible. |
| <a name="fld-mathopt_iis.isminimal"></a>`isMinimal` | `bool` | `true` iff the solver certified the subsystem minimal. |

### <a name="val-emptymathoptupdate"></a>`emptyMathOptUpdate`

```sml
val emptyMathOptUpdate : mathopt_update
```

Empty [`mathopt_update`](#type-mathopt_update) with no deletions, additions, or modifications.

## MathOpt ModelProto

### <a name="val-encodemathoptmodel"></a>`encodeMathOptModel`

```sml
val encodeMathOptModel : OptModel.t -> Word8Vector.vector
```

`encodeMathOptModel model` encodes `model` as an OR-Tools MathOpt `ModelProto` wire payload.

Encodes variables, bounds, integrality, linear and quadratic objectives,
prioritized auxiliary objectives, linear constraints and matrix, quadratic
constraints, second-order cones, SOS1/SOS2 constraints, and indicators.

**Equivalents** Google OR-Tools `MathOpt` (`ModelProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass` or `NonFiniteInput`).

### <a name="val-decodemathoptmodel"></a>`decodeMathOptModel`

```sml
val decodeMathOptModel : OptLimits.t -> Word8Vector.vector -> OptModel.t
```

`decodeMathOptModel lim bytes` decodes a MathOpt `ModelProto` wire payload into [`OptModel.t`](../../opt/sig/OPT_MODEL.md#type-t) enforcing `lim`.

Enforces `#maxBytes`, `#maxVars`, `#maxCons`, and `#maxNnz` of `lim`,
maps strictly-increasing variable and constraint IDs compactly, accepts
packed and unpacked repeated fields, and skips unknown fields.

**Equivalents** Google OR-Tools `MathOpt` (`ModelProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidModel`, `UnsupportedProblemClass`, or `NonFiniteInput`).

## MathOpt ModelUpdateProto

### <a name="val-encodemathoptupdate"></a>`encodeMathOptUpdate`

```sml
val encodeMathOptUpdate : OptModel.t * OptModel.model_edit list -> Word8Vector.vector
```

`encodeMathOptUpdate (baseModel, edits)` encodes `edits` against `baseModel` as a MathOpt `ModelUpdateProto`.

Assigns monotonic IDs above `baseModel` for newly added variables and
constraints, folds edits on newly added entities into `new_variables` and
`new_linear_constraints`, and strips deleted IDs from update sections.

**Equivalents** Google OR-Tools `MathOpt` (`ModelUpdateProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

### <a name="val-decodemathoptupdate"></a>`decodeMathOptUpdate`

```sml
val decodeMathOptUpdate : OptLimits.t -> OptModel.t -> Word8Vector.vector -> OptModel.model_edit list
```

`decodeMathOptUpdate lim baseModel bytes` decodes a MathOpt `ModelUpdateProto` into `OptModel.model_edit list`.

Resolves single-sided bound updates against `baseModel`, folds new-row
matrix entries into [`OptModel.AddLinConEdit`](../../opt/sig/OPT_MODEL.md#con-addlinconedit), and enforces `lim`.

**Equivalents** Google OR-Tools `MathOpt` (`ModelUpdateProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidModel`, `UnsupportedProblemClass`, or `NonFiniteInput`).

### <a name="val-encodemathoptupdateraw"></a>`encodeMathOptUpdateRaw`

```sml
val encodeMathOptUpdateRaw : mathopt_update -> Word8Vector.vector
```

`encodeMathOptUpdateRaw upd` encodes full [`mathopt_update`](#type-mathopt_update) `upd` as a MathOpt `ModelUpdateProto` wire payload.

**Equivalents** Google OR-Tools `MathOpt` (`ModelUpdateProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel` or `NonFiniteInput`).

### <a name="val-decodemathoptupdateraw"></a>`decodeMathOptUpdateRaw`

```sml
val decodeMathOptUpdateRaw : OptLimits.t -> Word8Vector.vector -> mathopt_update
```

`decodeMathOptUpdateRaw lim bytes` decodes a MathOpt `ModelUpdateProto` payload into [`mathopt_update`](#type-mathopt_update) enforcing `lim`.

**Equivalents** Google OR-Tools `MathOpt` (`ModelUpdateProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidModel`, `UnsupportedProblemClass`, or `NonFiniteInput`).

### <a name="val-applymathoptupdate"></a>`applyMathOptUpdate`

```sml
val applyMathOptUpdate : mathopt_update -> OptModel.t -> OptModel.t
```

`applyMathOptUpdate upd model` applies full [`mathopt_update`](#type-mathopt_update) `upd` directly to `model`, returning a new model.

Applies variable, linear, objective, quadratic, SOC, SOS1, SOS2, indicator,
and auxiliary-objective additions and modifications while preserving IDs.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `ShapeMismatch`, `InvalidModel`, `UnsupportedProblemClass`, `NonFiniteInput`, or `LimitExceeded`).

## MathOpt SolveResultProto

### <a name="val-mathoptresultfromsolution"></a>`mathOptResultFromSolution`

```sml
val mathOptResultFromSolution : OptModel.solution -> mathopt_result
```

`mathOptResultFromSolution sol` converts an [`OptModel.solution`](../../opt/sig/OPT_MODEL.md#type-solution) into a [`mathopt_result`](#type-mathopt_result) record.

### <a name="val-mathoptresulttosolution"></a>`mathOptResultToSolution`

```sml
val mathOptResultToSolution : {
  numVars : int,
  numLinCons : int,
  problemClass : OptModel.problem_class
} -> mathopt_result -> OptModel.solution
```

`mathOptResultToSolution {numVars, numLinCons, problemClass} res` projects `res` into an [`OptModel.solution`](../../opt/sig/OPT_MODEL.md#type-solution).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`) if dimensions are negative or solution indices exceed bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathoptresulttosolution.numvars"></a>`numVars` | `int` |  |
| <a name="fld-mathoptresulttosolution.numlincons"></a>`numLinCons` | `int` |  |
| <a name="fld-mathoptresulttosolution.problemclass"></a>`problemClass` | `OptModel.problem_class` |  |

### <a name="val-encodemathoptresult"></a>`encodeMathOptResult`

```sml
val encodeMathOptResult : mathopt_result -> Word8Vector.vector
```

`encodeMathOptResult res` encodes `res` as an OR-Tools MathOpt `SolveResultProto` wire payload.

**Equivalents** Google OR-Tools `MathOpt` (`SolveResultProto`, `SolutionProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel` or `NonFiniteInput`).

### <a name="val-decodemathoptresult"></a>`decodeMathOptResult`

```sml
val decodeMathOptResult : OptLimits.t -> Word8Vector.vector -> mathopt_result
```

`decodeMathOptResult lim bytes` decodes a MathOpt `SolveResultProto` wire payload enforcing `lim`.

Enforces `#maxBytes`, `#maxVars`, `#maxCons`, and `#maxNnz` of `lim`
across termination bounds, solutions, basis vectors, rays, and stats.

**Equivalents** Google OR-Tools `MathOpt` (`SolveResultProto`, `SolutionProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, or `NonFiniteInput`).

## MathOpt ComputeInfeasibleSubsystemResultProto

### <a name="val-encodemathoptiis"></a>`encodeMathOptIis`

```sml
val encodeMathOptIis : OptIis.iis -> Word8Vector.vector
```

`encodeMathOptIis iis` encodes [`OptIis.iis`](../../opt/sig/OPT_IIS.md#type-iis) as a MathOpt `ComputeInfeasibleSubsystemResultProto` payload.

**Equivalents** Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystemResultProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel`) if any ID in `iis` is negative.

### <a name="val-decodemathoptiis"></a>`decodeMathOptIis`

```sml
val decodeMathOptIis : OptLimits.t -> Word8Vector.vector -> OptIis.iis
```

`decodeMathOptIis lim bytes` decodes a MathOpt `ComputeInfeasibleSubsystemResultProto` into [`OptIis.iis`](../../opt/sig/OPT_IIS.md#type-iis).

Enforces `#maxBytes`, `#maxVars`, and `#maxCons` of `lim` and validates
all `ModelSubsetProto` fields.

**Equivalents** Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystemResultProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError` or `LimitExceeded`).

### <a name="val-encodemathoptiisfull"></a>`encodeMathOptIisFull`

```sml
val encodeMathOptIisFull : mathopt_iis -> Word8Vector.vector
```

`encodeMathOptIisFull iis` encodes full [`mathopt_iis`](#type-mathopt_iis) as a MathOpt `ComputeInfeasibleSubsystemResultProto` payload.

**Equivalents** Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystemResultProto`, `ModelSubsetProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel`) if any ID in `iis` is negative.

### <a name="val-decodemathoptiisfull"></a>`decodeMathOptIisFull`

```sml
val decodeMathOptIisFull : OptLimits.t -> Word8Vector.vector -> mathopt_iis
```

`decodeMathOptIisFull lim bytes` decodes a MathOpt `ComputeInfeasibleSubsystemResultProto` into [`mathopt_iis`](#type-mathopt_iis).

**Equivalents** Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystemResultProto`, `ModelSubsetProto`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`CodecError` or `LimitExceeded`).

## See also

[`OPT_IO`](../sig/OPT_IO.md), `OPT_MODEL`, `OPT_IIS`, `OPT_LP`, `OPT_PDLP`, `OPT_LIMITS`, `OPT_ERROR`, `PROTO_WIRE`

---

<sub>Generated by runedoc from lib/math/opt/io/opt\_proto\_sig.sml; do not edit.</sub>
