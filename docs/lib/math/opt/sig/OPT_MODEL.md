# signature OPT_MODEL

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_MODEL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 65 of 65 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_model\_sig.sml](../../../../../lib/math/opt/opt_model_sig.sml) |

## Synopsis

```sml
signature OPT_MODEL
structure OptModel :> OPT_MODEL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptModel`](../str/OptModel.md) | Immutable composable optimization modelling suite ([`OptModel.t`](#type-t)). | [lib/math/opt/opt\_model.sml](../../../../../lib/math/opt/opt_model.sml) |

Immutable composable optimization modelling suite ([`OptModel.t`](#type-t)) backing
NAG `E04` NOMS (`e04ra`\-`e04zz`). Supports linear, quadratic, second-order
cone, semidefinite, bilinear matrix inequality, integer/binary, and
nonlinear objectives and constraints with zero mutable handle state,
automatic problem classification, and conic solver dispatch.

**Equivalents** NAG Mark 31.1 `E04` Optimization Modelling Suite
(`e04ra`\-`e04zz`); JuMP `Model`; CVXPY `Problem`.

## Contents

[MathOpt Algebraic Extensions, Incremental Edits &amp; Callbacks](#mathopt-algebraic-extensions-incremental-edits--callbacks) &middot;
[Immutable Model Construction &amp; Modification](#immutable-model-construction--modification) &middot;
[Inspection, Classification &amp; Conic Dispatch](#inspection-classification--conic-dispatch) &middot;
[MathOpt Extensions: Indicators, SOS1/2, Multi-Objective, Edits &amp; Callbacks](#mathopt-extensions-indicators-sos12-multi-objective-edits--callbacks)

## Interface

<pre>
signature OPT_MODEL =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  type <a href="#type-t">t</a>
  datatype <a href="#type-var_kind">var_kind</a> = datatype OptMilp.var_kind
  datatype <a href="#type-problem_class">problem_class</a> =
      <a href="#con-classlp">ClassLp</a>
    | <a href="#con-classqp">ClassQp</a>
    | <a href="#con-classqcqp">ClassQcqp</a>
    | <a href="#con-classsocp">ClassSocp</a>
    | <a href="#con-classsdp">ClassSdp</a>
    | <a href="#con-classbmisdp">ClassBmiSdp</a>
    | <a href="#con-classnlp">ClassNlp</a>
    | <a href="#con-classmilp">ClassMilp</a>
    | <a href="#con-classmiqp">ClassMiqp</a>
    | <a href="#con-classminlp">ClassMinlp</a>
  datatype <a href="#type-option_val">option_val</a> =
      <a href="#con-optint">OptInt</a> of int
    | <a href="#con-optreal">OptReal</a> of real
    | <a href="#con-optbool">OptBool</a> of bool
    | <a href="#con-optstring">OptString</a> of string
  datatype <a href="#type-soc_kind">soc_kind</a> =
      <a href="#con-standardsoc">StandardSoc</a>
    | <a href="#con-rotatedsoc">RotatedSoc</a>
  type <a href="#type-lin_con">lin_con</a> = {
    <a href="#fld-lin_con.name">name</a> : string,
    <a href="#fld-lin_con.coeffs">coeffs</a> : (int * real) list,
    <a href="#fld-lin_con.lower">lower</a> : real,
    <a href="#fld-lin_con.upper">upper</a> : real
  }
  type <a href="#type-quad_con">quad_con</a> = {
    <a href="#fld-quad_con.name">name</a> : string,
    <a href="#fld-quad_con.q">q</a> : SparseMat.f64,
    <a href="#fld-quad_con.lin">lin</a> : (int * real) list,
    <a href="#fld-quad_con.lower">lower</a> : real,
    <a href="#fld-quad_con.upper">upper</a> : real
  }
  type <a href="#type-soc_con">soc_con</a> = {
    <a href="#fld-soc_con.name">name</a> : string,
    <a href="#fld-soc_con.kind">kind</a> : soc_kind,
    <a href="#fld-soc_con.a">a</a> : SparseMat.f64,
    <a href="#fld-soc_con.b">b</a> : RealVector.vector
  }
  type <a href="#type-sdp_con">sdp_con</a> = {
    <a href="#fld-sdp_con.name">name</a> : string,
    <a href="#fld-sdp_con.dim">dim</a> : int,
    <a href="#fld-sdp_con.f0">f0</a> : Tensor.f64,
    <a href="#fld-sdp_con.fi">fi</a> : (int * Tensor.f64) list,
    <a href="#fld-sdp_con.bij">bij</a> : (int * int * Tensor.f64) list
  }
  type <a href="#type-nonlin_obj">nonlin_obj</a> = {
    <a href="#fld-nonlin_obj.eval">eval</a> : RealVector.vector -&gt; real,
    <a href="#fld-nonlin_obj.grad">grad</a> : (RealVector.vector -&gt; RealVector.vector) option,
    <a href="#fld-nonlin_obj.hess">hess</a> : (RealVector.vector -&gt; SparseMat.f64) option
  }
  type <a href="#type-nonlin_con">nonlin_con</a> = {
    <a href="#fld-nonlin_con.name">name</a> : string,
    <a href="#fld-nonlin_con.dim">dim</a> : int,
    <a href="#fld-nonlin_con.lower">lower</a> : RealVector.vector,
    <a href="#fld-nonlin_con.upper">upper</a> : RealVector.vector,
    <a href="#fld-nonlin_con.eval">eval</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nonlin_con.jac">jac</a> : (RealVector.vector -&gt; SparseMat.f64) option,
    <a href="#fld-nonlin_con.jacpattern">jacPattern</a> : (int * int) list option
  }
  type <a href="#type-summary">summary</a> = {
    <a href="#fld-summary.name">name</a> : string,
    <a href="#fld-summary.sense">sense</a> : sense,
    <a href="#fld-summary.numvars">numVars</a> : int,
    <a href="#fld-summary.numintvars">numIntVars</a> : int,
    <a href="#fld-summary.numbinvars">numBinVars</a> : int,
    <a href="#fld-summary.numlincons">numLinCons</a> : int,
    <a href="#fld-summary.numquadcons">numQuadCons</a> : int,
    <a href="#fld-summary.numsoccons">numSocCons</a> : int,
    <a href="#fld-summary.numsdpcons">numSdpCons</a> : int,
    <a href="#fld-summary.hasquadobj">hasQuadObj</a> : bool,
    <a href="#fld-summary.hasnonlinobj">hasNonlinObj</a> : bool,
    <a href="#fld-summary.numnonlincons">numNonlinCons</a> : int,
    <a href="#fld-summary.problemclass">problemClass</a> : problem_class
  }
  type <a href="#type-model_view">model_view</a> = {
    <a href="#fld-model_view.name">name</a> : string,
    <a href="#fld-model_view.sense">sense</a> : sense,
    <a href="#fld-model_view.objoffset">objOffset</a> : real,
    <a href="#fld-model_view.varnames">varNames</a> : string vector,
    <a href="#fld-model_view.varlower">varLower</a> : RealVector.vector,
    <a href="#fld-model_view.varupper">varUpper</a> : RealVector.vector,
    <a href="#fld-model_view.varkinds">varKinds</a> : var_kind vector,
    <a href="#fld-model_view.linobj">linObj</a> : RealVector.vector,
    <a href="#fld-model_view.quadobj">quadObj</a> : SparseMat.f64 option,
    <a href="#fld-model_view.lincons">linCons</a> : lin_con vector,
    <a href="#fld-model_view.quadcons">quadCons</a> : quad_con vector,
    <a href="#fld-model_view.soccons">socCons</a> : soc_con vector,
    <a href="#fld-model_view.sdpcons">sdpCons</a> : sdp_con vector,
    <a href="#fld-model_view.nonlinobj">nonlinObj</a> : nonlin_obj option,
    <a href="#fld-model_view.nonlincons">nonlinCons</a> : nonlin_con vector,
    <a href="#fld-model_view.options">options</a> : (string * option_val) list,
    <a href="#fld-model_view.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.problemclass">problemClass</a> : problem_class,
    <a href="#fld-solution.objval">objVal</a> : real,
    <a href="#fld-solution.x">x</a> : RealVector.vector,
    <a href="#fld-solution.ylin">yLin</a> : RealVector.vector,
    <a href="#fld-solution.zvars">zVars</a> : RealVector.vector,
    <a href="#fld-solution.sdpprimals">sdpPrimals</a> : Tensor.f64 list,
    <a href="#fld-solution.sdpduals">sdpDuals</a> : Tensor.f64 list,
    <a href="#fld-solution.primalres">primalRes</a> : real,
    <a href="#fld-solution.dualres">dualRes</a> : real,
    <a href="#fld-solution.dualitygap">dualityGap</a> : real,
    <a href="#fld-solution.iterations">iterations</a> : int
  }
  type <a href="#type-indicator_con">indicator_con</a> = {
    <a href="#fld-indicator_con.name">name</a> : string,
    <a href="#fld-indicator_con.indicatorvar">indicatorVar</a> : int,
    <a href="#fld-indicator_con.activateonzero">activateOnZero</a> : bool,
    <a href="#fld-indicator_con.coeffs">coeffs</a> : (int * real) list,
    <a href="#fld-indicator_con.lower">lower</a> : real,
    <a href="#fld-indicator_con.upper">upper</a> : real
  }
  type <a href="#type-sos_con">sos_con</a> = {
    <a href="#fld-sos_con.name">name</a> : string,
    <a href="#fld-sos_con.vars">vars</a> : int vector,
    <a href="#fld-sos_con.weights">weights</a> : real vector
  }
  type <a href="#type-aux_objective">aux_objective</a> = {
    <a href="#fld-aux_objective.name">name</a> : string,
    <a href="#fld-aux_objective.priority">priority</a> : int,
    <a href="#fld-aux_objective.sense">sense</a> : sense,
    <a href="#fld-aux_objective.coeffs">coeffs</a> : (int * real) list,
    <a href="#fld-aux_objective.offset">offset</a> : real,
    <a href="#fld-aux_objective.abstol">absTol</a> : real,
    <a href="#fld-aux_objective.reltol">relTol</a> : real
  }
  datatype <a href="#type-model_edit">model_edit</a> =
      <a href="#con-updatevarbounds">UpdateVarBounds</a> of {<a href="#fld-updatevarbounds.idx">idx</a> : int, <a href="#fld-updatevarbounds.lower">lower</a> : real, <a href="#fld-updatevarbounds.upper">upper</a> : real}
    | <a href="#con-updatevarkind">UpdateVarKind</a> of {<a href="#fld-updatevarkind.idx">idx</a> : int, <a href="#fld-updatevarkind.kind">kind</a> : var_kind}
    | <a href="#con-updatelinobjcoeff">UpdateLinObjCoeff</a> of {<a href="#fld-updatelinobjcoeff.idx">idx</a> : int, <a href="#fld-updatelinobjcoeff.coeff">coeff</a> : real}
    | <a href="#con-updatelinconbounds">UpdateLinConBounds</a> of {<a href="#fld-updatelinconbounds.conidx">conIdx</a> : int, <a href="#fld-updatelinconbounds.lower">lower</a> : real, <a href="#fld-updatelinconbounds.upper">upper</a> : real}
    | <a href="#con-updatelinconcoeff">UpdateLinConCoeff</a> of {<a href="#fld-updatelinconcoeff.conidx">conIdx</a> : int, <a href="#fld-updatelinconcoeff.varidx">varIdx</a> : int, <a href="#fld-updatelinconcoeff.coeff">coeff</a> : real}
    | <a href="#con-addvarsedit">AddVarsEdit</a> of {
        <a href="#fld-addvarsedit.count">count</a> : int,
        <a href="#fld-addvarsedit.names">names</a> : string list option,
        <a href="#fld-addvarsedit.lower">lower</a> : real,
        <a href="#fld-addvarsedit.upper">upper</a> : real,
        <a href="#fld-addvarsedit.kind">kind</a> : var_kind
      }
    | <a href="#con-addlinconedit">AddLinConEdit</a> of lin_con
    | <a href="#con-deletevar">DeleteVar</a> of int
    | <a href="#con-deletelincon">DeleteLinCon</a> of int
  type <a href="#type-warm_hint">warm_hint</a> = {
    <a href="#fld-warm_hint.primal">primal</a> : RealVector.vector option,
    <a href="#fld-warm_hint.basis">basis</a> : OptLp.warm_basis option
  }
  datatype <a href="#type-callback_event">callback_event</a> = datatype OptMilp.callback_event
  datatype <a href="#type-callback_action">callback_action</a> = datatype OptMilp.callback_action
  type <a href="#type-backend_args">backend_args</a> = {
    <a href="#fld-backend_args.x0">x0</a> : RealVector.vector option,
    <a href="#fld-backend_args.callback">callback</a> : (callback_event -&gt; callback_action) option
  }
  type <a href="#type-backend">backend</a> = {
    <a href="#fld-backend.name">name</a> : string,
    <a href="#fld-backend.solve">solve</a> : t * backend_args -&gt; solution
  }
  val <a href="#val-empty">empty</a> : unit -&gt; t
  val <a href="#val-withname">withName</a> : string * t -&gt; t
  val <a href="#val-withlimits">withLimits</a> : OptLimits.t * t -&gt; t
  val <a href="#val-setsense">setSense</a> : sense * t -&gt; t
  val <a href="#val-addvars">addVars</a> : {
    <a href="#fld-addvars.count">count</a> : int,
    <a href="#fld-addvars.names">names</a> : string list option,
    <a href="#fld-addvars.lower">lower</a> : real,
    <a href="#fld-addvars.upper">upper</a> : real,
    <a href="#fld-addvars.kind">kind</a> : var_kind
  } -&gt; t -&gt; t
  val <a href="#val-setbounds">setBounds</a> : {<a href="#fld-setbounds.idx">idx</a> : int, <a href="#fld-setbounds.lower">lower</a> : real, <a href="#fld-setbounds.upper">upper</a> : real} -&gt; t -&gt; t
  val <a href="#val-setallbounds">setAllBounds</a> : {<a href="#fld-setallbounds.lower">lower</a> : RealVector.vector, <a href="#fld-setallbounds.upper">upper</a> : RealVector.vector} -&gt; t -&gt; t
  val <a href="#val-setvarkind">setVarKind</a> : {<a href="#fld-setvarkind.idx">idx</a> : int, <a href="#fld-setvarkind.kind">kind</a> : var_kind} -&gt; t -&gt; t
  val <a href="#val-setlinobj">setLinObj</a> : {<a href="#fld-setlinobj.coeffs">coeffs</a> : RealVector.vector, <a href="#fld-setlinobj.offset">offset</a> : real} -&gt; t -&gt; t
  val <a href="#val-setlinobjsparse">setLinObjSparse</a> : {<a href="#fld-setlinobjsparse.coeffs">coeffs</a> : (int * real) list, <a href="#fld-setlinobjsparse.offset">offset</a> : real} -&gt; t -&gt; t
  val <a href="#val-setquadobj">setQuadObj</a> : SparseMat.f64 -&gt; t -&gt; t
  val <a href="#val-addlincon">addLinCon</a> : lin_con -&gt; t -&gt; t
  val <a href="#val-addquadcon">addQuadCon</a> : quad_con -&gt; t -&gt; t
  val <a href="#val-addsoccon">addSocCon</a> : soc_con -&gt; t -&gt; t
  val <a href="#val-addsdpcon">addSdpCon</a> : sdp_con -&gt; t -&gt; t
  val <a href="#val-setnonlinobj">setNonlinObj</a> : nonlin_obj -&gt; t -&gt; t
  val <a href="#val-setnonlincon">setNonlinCon</a> : nonlin_con -&gt; t -&gt; t
  val <a href="#val-addnonlincon">addNonlinCon</a> : nonlin_con -&gt; t -&gt; t
  val <a href="#val-setoption">setOption</a> : string * option_val -&gt; t -&gt; t
  val <a href="#val-getoption">getOption</a> : string * t -&gt; option_val option
  val <a href="#val-classtostring">classToString</a> : problem_class -&gt; string
  val <a href="#val-classify">classify</a> : t -&gt; problem_class
  val <a href="#val-summary">summary</a> : t -&gt; summary
  val <a href="#val-inspect">inspect</a> : t -&gt; model_view
  val <a href="#val-solveconic">solveConic</a> : t -&gt; solution
  val <a href="#val-solve">solve</a> : t -&gt; solution
  val <a href="#val-solvewithstart">solveWithStart</a> : RealVector.vector -&gt; t -&gt; solution
  val <a href="#val-addindicatorcon">addIndicatorCon</a> : indicator_con -&gt; t -&gt; t
  val <a href="#val-indicatorcons">indicatorCons</a> : t -&gt; indicator_con vector
  val <a href="#val-addsos1con">addSos1Con</a> : sos_con -&gt; t -&gt; t
  val <a href="#val-addsos2con">addSos2Con</a> : sos_con -&gt; t -&gt; t
  val <a href="#val-sos1cons">sos1Cons</a> : t -&gt; sos_con vector
  val <a href="#val-sos2cons">sos2Cons</a> : t -&gt; sos_con vector
  val <a href="#val-addauxobjective">addAuxObjective</a> : aux_objective -&gt; t -&gt; t
  val <a href="#val-auxobjectives">auxObjectives</a> : t -&gt; aux_objective vector
  val <a href="#val-applyedits">applyEdits</a> : model_edit list -&gt; t -&gt; t
  val <a href="#val-setwarmhint">setWarmHint</a> : warm_hint -&gt; t -&gt; t
  val <a href="#val-warmhint">warmHint</a> : t -&gt; warm_hint option
  val <a href="#val-solvewithcallback">solveWithCallback</a> : (callback_event -&gt; callback_action) -&gt; t -&gt; solution
  val <a href="#val-solvewithbackend">solveWithBackend</a> : backend -&gt; backend_args -&gt; t -&gt; solution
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

### <a name="type-t"></a>`t`

```sml
type t
```

Abstract immutable optimization model handle (purely functional, zero mutable refs).

### <a name="type-var_kind"></a>`var_kind`

```sml
datatype var_kind = datatype OptMilp.var_kind
```

Integrality classification of a decision variable shared with [`OptMilp.var_kind`](../sig/OPT_MILP.md#type-var_kind).

### <a name="type-problem_class"></a>`problem_class`

```sml
datatype problem_class =
    ClassLp
  | ClassQp
  | ClassQcqp
  | ClassSocp
  | ClassSdp
  | ClassBmiSdp
  | ClassNlp
  | ClassMilp
  | ClassMiqp
  | ClassMinlp
```

Automatically inferred mathematical programming problem class.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-classlp"></a>`ClassLp` |  | Linear program (continuous, linear objective and constraints). |
| <a name="con-classqp"></a>`ClassQp` |  | Quadratic program (continuous, quadratic objective, linear constraints). |
| <a name="con-classqcqp"></a>`ClassQcqp` |  | Quadratically constrained quadratic program. |
| <a name="con-classsocp"></a>`ClassSocp` |  | Second-order cone program (including rotated cones and mixed QCQP/SOCP). |
| <a name="con-classsdp"></a>`ClassSdp` |  | Semidefinite program with linear matrix inequalities. |
| <a name="con-classbmisdp"></a>`ClassBmiSdp` |  | Semidefinite program containing bilinear matrix inequalities. |
| <a name="con-classnlp"></a>`ClassNlp` |  | Continuous nonlinear program with nonlinear objective or constraints. |
| <a name="con-classmilp"></a>`ClassMilp` |  | Mixed-integer linear program. |
| <a name="con-classmiqp"></a>`ClassMiqp` |  | Mixed-integer quadratic or conic program. |
| <a name="con-classminlp"></a>`ClassMinlp` |  | Mixed-integer nonlinear program. |

### <a name="type-option_val"></a>`option_val`

```sml
datatype option_val =
    OptInt of int
  | OptReal of real
  | OptBool of bool
  | OptString of string
```

Typed solver option value attached to a model via [`setOption`](#val-setoption).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-optint"></a>`OptInt` | `int` | Integer option (e.g., `"maxIter"`). |
| <a name="con-optreal"></a>`OptReal` | `real` | Floating-point option (e.g., `"tolFeas"`, `"tolGap"`). |
| <a name="con-optbool"></a>`OptBool` | `bool` | Boolean option (e.g., `"presolve"`, `"scale"`). |
| <a name="con-optstring"></a>`OptString` | `string` | String option (e.g., `"method"`). |

### <a name="type-soc_kind"></a>`soc_kind`

```sml
datatype soc_kind =
    StandardSoc
  | RotatedSoc
```

Second-order cone geometry selector for [`addSocCon`](#val-addsoccon).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-standardsoc"></a>`StandardSoc` |  | Lorentz cone `(a x + b)_0 >= \|\|(a x + b)_{1..}\|\|_2` (`dim >= 2`). |
| <a name="con-rotatedsoc"></a>`RotatedSoc` |  | Rotated cone `2 (a x + b)_0 (a x + b)_1 >= \|\|(a x + b)_{2..}\|\|_2^2` (`dim >= 3`). |

### <a name="type-lin_con"></a>`lin_con`

```sml
type lin_con = {
  name : string,
  coeffs : (int * real) list,
  lower : real,
  upper : real
}
```

Linear constraint `lower <= sum_j coeff_j * x_j <= upper`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lin_con.name"></a>`name` | `string` | Human-readable constraint name. |
| <a name="fld-lin_con.coeffs"></a>`coeffs` | `(int * real) list` | Sparse `(varIdx, coeff)` linear terms. |
| <a name="fld-lin_con.lower"></a>`lower` | `real` | Lower bound (`Real.negInf` if unbounded below). |
| <a name="fld-lin_con.upper"></a>`upper` | `real` | Upper bound (`Real.posInf` if unbounded above). |

### <a name="type-quad_con"></a>`quad_con`

```sml
type quad_con = {
  name : string,
  q : SparseMat.f64,
  lin : (int * real) list,
  lower : real,
  upper : real
}
```

Quadratic constraint `lower <= 0.5 x^T q x + lin^T x <= upper`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad_con.name"></a>`name` | `string` | Human-readable constraint name. |
| <a name="fld-quad_con.q"></a>`q` | `SparseMat.f64` | Symmetric `[n, n]` quadratic matrix `Q`. |
| <a name="fld-quad_con.lin"></a>`lin` | `(int * real) list` | Sparse `(varIdx, coeff)` linear terms. |
| <a name="fld-quad_con.lower"></a>`lower` | `real` | Lower bound (`Real.negInf` if unbounded below). |
| <a name="fld-quad_con.upper"></a>`upper` | `real` | Upper bound (`Real.posInf` if unbounded above). |

### <a name="type-soc_con"></a>`soc_con`

```sml
type soc_con = {
  name : string,
  kind : soc_kind,
  a : SparseMat.f64,
  b : RealVector.vector
}
```

Second-order cone constraint `a * x + b in K` ([`StandardSoc`](#con-standardsoc) or [`RotatedSoc`](#con-rotatedsoc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-soc_con.name"></a>`name` | `string` | Human-readable cone constraint name. |
| <a name="fld-soc_con.kind"></a>`kind` | `soc_kind` | [`StandardSoc`](#con-standardsoc) (`Q_k`) or [`RotatedSoc`](#con-rotatedsoc) (`Q_k^r`). |
| <a name="fld-soc_con.a"></a>`a` | `SparseMat.f64` | Affine map matrix `[k, n]`. |
| <a name="fld-soc_con.b"></a>`b` | `RealVector.vector` | Constant offset vector of length `k`. |

### <a name="type-sdp_con"></a>`sdp_con`

```sml
type sdp_con = {
  name : string,
  dim : int,
  f0 : Tensor.f64,
  fi : (int * Tensor.f64) list,
  bij : (int * int * Tensor.f64) list
}
```

Linear or bilinear matrix inequality `f0 + sum_i x_i f_i + sum_{i,j} x_i x_j b_{ij} >= 0` (PSD).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sdp_con.name"></a>`name` | `string` | Human-readable matrix inequality name. |
| <a name="fld-sdp_con.dim"></a>`dim` | `int` | Symmetric matrix dimension `d >= 1`. |
| <a name="fld-sdp_con.f0"></a>`f0` | `Tensor.f64` | Constant symmetric `[d, d]` matrix `F_0`. |
| <a name="fld-sdp_con.fi"></a>`fi` | `(int * Tensor.f64) list` | Linear symmetric `[d, d]` terms `(varIdx, F_i)`. |
| <a name="fld-sdp_con.bij"></a>`bij` | `(int * int * Tensor.f64) list` | Bilinear symmetric `[d, d]` terms `(i, j, B_{ij})`. |

### <a name="type-nonlin_obj"></a>`nonlin_obj`

```sml
type nonlin_obj = {
  eval : RealVector.vector -> real,
  grad : (RealVector.vector -> RealVector.vector) option,
  hess : (RealVector.vector -> SparseMat.f64) option
}
```

Nonlinear objective callback bundle with optional analytic gradient and sparse Hessian.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nonlin_obj.eval"></a>`eval` | `RealVector.vector -> real` | Scalar objective `f(x)`. |
| <a name="fld-nonlin_obj.grad"></a>`grad` | `(RealVector.vector -> RealVector.vector) option` | Optional analytic gradient `grad f(x)`. |
| <a name="fld-nonlin_obj.hess"></a>`hess` | `(RealVector.vector -> SparseMat.f64) option` | Optional analytic sparse Hessian `H_f(x)`. |

### <a name="type-nonlin_con"></a>`nonlin_con`

```sml
type nonlin_con = {
  name : string,
  dim : int,
  lower : RealVector.vector,
  upper : RealVector.vector,
  eval : RealVector.vector -> RealVector.vector,
  jac : (RealVector.vector -> SparseMat.f64) option,
  jacPattern : (int * int) list option
}
```

Nonlinear vector constraint `lower <= eval(x) <= upper` with optional sparse Jacobian.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nonlin_con.name"></a>`name` | `string` | Human-readable nonlinear constraint block name. |
| <a name="fld-nonlin_con.dim"></a>`dim` | `int` | Output vector dimension `m_nl >= 1`. |
| <a name="fld-nonlin_con.lower"></a>`lower` | `RealVector.vector` | Lower bounds of length `dim`. |
| <a name="fld-nonlin_con.upper"></a>`upper` | `RealVector.vector` | Upper bounds of length `dim`. |
| <a name="fld-nonlin_con.eval"></a>`eval` | `RealVector.vector -> RealVector.vector` | Vector constraint map `c(x)`. |
| <a name="fld-nonlin_con.jac"></a>`jac` | `(RealVector.vector -> SparseMat.f64) option` | Optional sparse `[dim, n]` Jacobian callback. |
| <a name="fld-nonlin_con.jacpattern"></a>`jacPattern` | `(int * int) list option` | Optional `(row, col)` Jacobian sparsity pattern. |

### <a name="type-summary"></a>`summary`

```sml
type summary = {
  name : string,
  sense : sense,
  numVars : int,
  numIntVars : int,
  numBinVars : int,
  numLinCons : int,
  numQuadCons : int,
  numSocCons : int,
  numSdpCons : int,
  hasQuadObj : bool,
  hasNonlinObj : bool,
  numNonlinCons : int,
  problemClass : problem_class
}
```

Compact structural summary of an [`OptModel.t`](#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summary.name"></a>`name` | `string` | Model name. |
| <a name="fld-summary.sense"></a>`sense` | `sense` | Optimization direction. |
| <a name="fld-summary.numvars"></a>`numVars` | `int` | Total number of decision variables. |
| <a name="fld-summary.numintvars"></a>`numIntVars` | `int` | Number of `Integer` variables. |
| <a name="fld-summary.numbinvars"></a>`numBinVars` | `int` | Number of `Binary` variables. |
| <a name="fld-summary.numlincons"></a>`numLinCons` | `int` | Number of linear constraints. |
| <a name="fld-summary.numquadcons"></a>`numQuadCons` | `int` | Number of quadratic constraints. |
| <a name="fld-summary.numsoccons"></a>`numSocCons` | `int` | Number of second-order cone constraints. |
| <a name="fld-summary.numsdpcons"></a>`numSdpCons` | `int` | Number of SDP/BMI matrix inequalities. |
| <a name="fld-summary.hasquadobj"></a>`hasQuadObj` | `bool` | `true` iff a quadratic objective Hessian is attached. |
| <a name="fld-summary.hasnonlinobj"></a>`hasNonlinObj` | `bool` | `true` iff a nonlinear objective callback is attached. |
| <a name="fld-summary.numnonlincons"></a>`numNonlinCons` | `int` | Number of nonlinear constraint blocks. |
| <a name="fld-summary.problemclass"></a>`problemClass` | `problem_class` | Inferred problem classification. |

### <a name="type-model_view"></a>`model_view`

```sml
type model_view = {
  name : string,
  sense : sense,
  objOffset : real,
  varNames : string vector,
  varLower : RealVector.vector,
  varUpper : RealVector.vector,
  varKinds : var_kind vector,
  linObj : RealVector.vector,
  quadObj : SparseMat.f64 option,
  linCons : lin_con vector,
  quadCons : quad_con vector,
  socCons : soc_con vector,
  sdpCons : sdp_con vector,
  nonlinObj : nonlin_obj option,
  nonlinCons : nonlin_con vector,
  options : (string * option_val) list,
  limits : OptLimits.t
}
```

Read-only structural snapshot of [`OptModel.t`](#type-t) for codecs, formatters, and specialized solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-model_view.name"></a>`name` | `string` | Model name. |
| <a name="fld-model_view.sense"></a>`sense` | `sense` | Optimization direction. |
| <a name="fld-model_view.objoffset"></a>`objOffset` | `real` | Additive constant objective offset. |
| <a name="fld-model_view.varnames"></a>`varNames` | `string vector` | Variable names of length `n`. |
| <a name="fld-model_view.varlower"></a>`varLower` | `RealVector.vector` | Variable lower bounds of length `n`. |
| <a name="fld-model_view.varupper"></a>`varUpper` | `RealVector.vector` | Variable upper bounds of length `n`. |
| <a name="fld-model_view.varkinds"></a>`varKinds` | `var_kind vector` | Variable kinds of length `n`. |
| <a name="fld-model_view.linobj"></a>`linObj` | `RealVector.vector` | Linear objective vector of length `n`. |
| <a name="fld-model_view.quadobj"></a>`quadObj` | `SparseMat.f64 option` | Optional symmetric `[n, n]` quadratic objective Hessian. |
| <a name="fld-model_view.lincons"></a>`linCons` | `lin_con vector` | Linear constraints in insertion order. |
| <a name="fld-model_view.quadcons"></a>`quadCons` | `quad_con vector` | Quadratic constraints in insertion order. |
| <a name="fld-model_view.soccons"></a>`socCons` | `soc_con vector` | Second-order cone constraints in insertion order. |
| <a name="fld-model_view.sdpcons"></a>`sdpCons` | `sdp_con vector` | SDP/BMI constraints in insertion order. |
| <a name="fld-model_view.nonlinobj"></a>`nonlinObj` | `nonlin_obj option` | Optional nonlinear objective callback bundle. |
| <a name="fld-model_view.nonlincons"></a>`nonlinCons` | `nonlin_con vector` | Nonlinear constraint blocks in insertion order. |
| <a name="fld-model_view.options"></a>`options` | `(string * option_val) list` | Attached `(key, value)` solver options. |
| <a name="fld-model_view.limits"></a>`limits` | `OptLimits.t` | Active resource limits attached to the model. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  problemClass : problem_class,
  objVal : real,
  x : RealVector.vector,
  yLin : RealVector.vector,
  zVars : RealVector.vector,
  sdpPrimals : Tensor.f64 list,
  sdpDuals : Tensor.f64 list,
  primalRes : real,
  dualRes : real,
  dualityGap : real,
  iterations : int
}
```

Unified solution record returned by [`solveConic`](#val-solveconic).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination outcome. |
| <a name="fld-solution.problemclass"></a>`problemClass` | `problem_class` | Dispatched problem class. |
| <a name="fld-solution.objval"></a>`objVal` | `real` | Primal objective value at `x`. |
| <a name="fld-solution.x"></a>`x` | `RealVector.vector` | Optimal decision vector of length `n`. |
| <a name="fld-solution.ylin"></a>`yLin` | `RealVector.vector` | Dual multipliers for linear constraints (length `numLinCons` or `0`). |
| <a name="fld-solution.zvars"></a>`zVars` | `RealVector.vector` | Reduced costs / bound multipliers for variables (length `n` or `0`). |
| <a name="fld-solution.sdpprimals"></a>`sdpPrimals` | `Tensor.f64 list` | Evaluated SDP/BMI slack matrices `G_k(x)` (empty for non-SDP). |
| <a name="fld-solution.sdpduals"></a>`sdpDuals` | `Tensor.f64 list` | Dual PSD multiplier matrices `U_k >= 0` (empty for non-SDP). |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Primal feasibility residual. |
| <a name="fld-solution.dualres"></a>`dualRes` | `real` | Dual stationarity residual. |
| <a name="fld-solution.dualitygap"></a>`dualityGap` | `real` | Relative primal-dual / complementarity gap. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Total solver iterations performed. |

## MathOpt Algebraic Extensions, Incremental Edits &amp; Callbacks

### <a name="type-indicator_con"></a>`indicator_con`

```sml
type indicator_con = {
  name : string,
  indicatorVar : int,
  activateOnZero : bool,
  coeffs : (int * real) list,
  lower : real,
  upper : real
}
```

Indicator constraint `x[indicatorVar] = (if activateOnZero then 0 else 1) => lower <= coeffs^T x <= upper`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-indicator_con.name"></a>`name` | `string` | Human-readable indicator constraint name. |
| <a name="fld-indicator_con.indicatorvar"></a>`indicatorVar` | `int` | Binary indicator variable index (`0..n-1`). |
| <a name="fld-indicator_con.activateonzero"></a>`activateOnZero` | `bool` | If `true`, enforces the constraint when `x[indicatorVar] = 0`; else when `= 1`. |
| <a name="fld-indicator_con.coeffs"></a>`coeffs` | `(int * real) list` | Sparse `(varIdx, coeff)` terms of the implied linear constraint. |
| <a name="fld-indicator_con.lower"></a>`lower` | `real` | Implied linear lower bound (`Real.negInf` if unbounded below). |
| <a name="fld-indicator_con.upper"></a>`upper` | `real` | Implied linear upper bound (`Real.posInf` if unbounded above). |

### <a name="type-sos_con"></a>`sos_con`

```sml
type sos_con = {
  name : string,
  vars : int vector,
  weights : real vector
}
```

Special Ordered Set (`SOS1` or `SOS2`) constraint over ordered variables and distinct weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sos_con.name"></a>`name` | `string` | Human-readable SOS constraint name. |
| <a name="fld-sos_con.vars"></a>`vars` | `int vector` | Variable indices participating in the SOS set. |
| <a name="fld-sos_con.weights"></a>`weights` | `real vector` | Distinct ordering weights (empty for default `1.0, 2.0, ...`). |

### <a name="type-aux_objective"></a>`aux_objective`

```sml
type aux_objective = {
  name : string,
  priority : int,
  sense : sense,
  coeffs : (int * real) list,
  offset : real,
  absTol : real,
  relTol : real
}
```

Auxiliary objective for hierarchical lexicographic multi-objective optimization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aux_objective.name"></a>`name` | `string` | Human-readable objective name. |
| <a name="fld-aux_objective.priority"></a>`priority` | `int` | Non-negative priority level (lower number is solved first). |
| <a name="fld-aux_objective.sense"></a>`sense` | `sense` | Optimization direction (`Minimize` or `Maximize`). |
| <a name="fld-aux_objective.coeffs"></a>`coeffs` | `(int * real) list` | Sparse `(varIdx, coeff)` linear objective terms. |
| <a name="fld-aux_objective.offset"></a>`offset` | `real` | Additive constant objective offset. |
| <a name="fld-aux_objective.abstol"></a>`absTol` | `real` | Allowed absolute degradation (`>= 0.0`) when optimizing lower priorities. |
| <a name="fld-aux_objective.reltol"></a>`relTol` | `real` | Allowed relative degradation (`>= 0.0`) when optimizing lower priorities. |

### <a name="type-model_edit"></a>`model_edit`

```sml
datatype model_edit =
    UpdateVarBounds of {idx : int, lower : real, upper : real}
  | UpdateVarKind of {idx : int, kind : var_kind}
  | UpdateLinObjCoeff of {idx : int, coeff : real}
  | UpdateLinConBounds of {conIdx : int, lower : real, upper : real}
  | UpdateLinConCoeff of {conIdx : int, varIdx : int, coeff : real}
  | AddVarsEdit of {
      count : int,
      names : string list option,
      lower : real,
      upper : real,
      kind : var_kind
    }
  | AddLinConEdit of lin_con
  | DeleteVar of int
  | DeleteLinCon of int
```

Incremental model edit applied via [`applyEdits`](#val-applyedits) while preserving stable variable and constraint IDs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-updatevarbounds"></a>`UpdateVarBounds` | `{idx : int, lower : real, upper : real}` | Replace bounds of variable `idx`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatevarbounds.idx"></a>`idx` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatevarbounds.lower"></a>`lower` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatevarbounds.upper"></a>`upper` | `real` |  |
| <a name="con-updatevarkind"></a>`UpdateVarKind` | `{idx : int, kind : var_kind}` | Change integrality kind of variable `idx`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatevarkind.idx"></a>`idx` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatevarkind.kind"></a>`kind` | `var_kind` |  |
| <a name="con-updatelinobjcoeff"></a>`UpdateLinObjCoeff` | `{idx : int, coeff : real}` | Set linear objective coefficient of `idx`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatelinobjcoeff.idx"></a>`idx` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatelinobjcoeff.coeff"></a>`coeff` | `real` |  |
| <a name="con-updatelinconbounds"></a>`UpdateLinConBounds` | `{conIdx : int, lower : real, upper : real}` | Replace bounds of linear constraint `conIdx`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatelinconbounds.conidx"></a>`conIdx` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatelinconbounds.lower"></a>`lower` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatelinconbounds.upper"></a>`upper` | `real` |  |
| <a name="con-updatelinconcoeff"></a>`UpdateLinConCoeff` | `{conIdx : int, varIdx : int, coeff : real}` | Set matrix entry `(conIdx, varIdx)` to `coeff`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatelinconcoeff.conidx"></a>`conIdx` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatelinconcoeff.varidx"></a>`varIdx` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-updatelinconcoeff.coeff"></a>`coeff` | `real` |  |
| <a name="con-addvarsedit"></a>`AddVarsEdit` | `{ count : int, names : string list option, lower : real, upper : real, kind : var_kind }` | Append new variables with monotonic IDs. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addvarsedit.count"></a>`count` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addvarsedit.names"></a>`names` | `string list option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addvarsedit.lower"></a>`lower` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addvarsedit.upper"></a>`upper` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addvarsedit.kind"></a>`kind` | `var_kind` |  |
| <a name="con-addlinconedit"></a>`AddLinConEdit` | `lin_con` | Append a new linear constraint. |
| <a name="con-deletevar"></a>`DeleteVar` | `int` | Mask and fix variable `idx` to zero. |
| <a name="con-deletelincon"></a>`DeleteLinCon` | `int` | Relax and delete linear constraint `conIdx`. |

### <a name="type-warm_hint"></a>`warm_hint`

```sml
type warm_hint = {
  primal : RealVector.vector option,
  basis : OptLp.warm_basis option
}
```

Warm-start primal solution hint and optional simplex basis attached via [`setWarmHint`](#val-setwarmhint).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-warm_hint.primal"></a>`primal` | `RealVector.vector option` | Optional primal starting point / MIP solution hint of length `n`. |
| <a name="fld-warm_hint.basis"></a>`basis` | `OptLp.warm_basis option` | Optional prior LP simplex basis status for warm-started solves. |

### <a name="type-callback_event"></a>`callback_event`

```sml
datatype callback_event = datatype OptMilp.callback_event
```

Solver event delivered to a pure functional callback, shared with [`OptMilp.callback_event`](../sig/OPT_MILP.md#type-callback_event).

### <a name="type-callback_action"></a>`callback_action`

```sml
datatype callback_action = datatype OptMilp.callback_action
```

Algebraic action returned by a pure functional callback, shared with [`OptMilp.callback_action`](../sig/OPT_MILP.md#type-callback_action).

### <a name="type-backend_args"></a>`backend_args`

```sml
type backend_args = {
  x0 : RealVector.vector option,
  callback : (callback_event -> callback_action) option
}
```

Per-solve arguments passed to a pluggable optimization backend via [`solveWithBackend`](#val-solvewithbackend).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-backend_args.x0"></a>`x0` | `RealVector.vector option` | Optional primal starting point or MIP hint. |
| <a name="fld-backend_args.callback"></a>`callback` | `(callback_event -> callback_action) option` | Optional functional solver callback. |

### <a name="type-backend"></a>`backend`

```sml
type backend = {
  name : string,
  solve : t * backend_args -> solution
}
```

Pluggable acyclic solver backend record invoked by [`solveWithBackend`](#val-solvewithbackend).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-backend.name"></a>`name` | `string` | Human-readable backend identifier (e.g., `"glop"`, `"cpsat"`). |
| <a name="fld-backend.solve"></a>`solve` | `t * backend_args -> solution` | Pure solve function mapping `(model, args)` to a [`solution`](#type-solution). |

## Immutable Model Construction &amp; Modification

### <a name="val-empty"></a>`empty`

```sml
val empty : unit -> t
```

`empty ()` creates an empty `Minimize` optimization model with zero variables and [`OptLimits.default`](../sig/OPT_LIMITS.md#val-default).

### <a name="val-withname"></a>`withName`

```sml
val withName : string * t -> t
```

`withName (name, m)` returns a copy of `m` with model name set to `name`.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : OptLimits.t * t -> t
```

`withLimits (lim, m)` validates `lim` and returns a copy of `m` enforcing resource limits `lim`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`LimitExceeded`) if `lim` is invalid or `m` already exceeds `lim`.

### <a name="val-setsense"></a>`setSense`

```sml
val setSense : sense * t -> t
```

`setSense (s, m)` returns a copy of `m` with optimization sense `s`.

### <a name="val-addvars"></a>`addVars`

```sml
val addVars : {
  count : int,
  names : string list option,
  lower : real,
  upper : real,
  kind : var_kind
} -> t -> t
```

`addVars spec m` appends `count` variables with bounds `[lower, upper]` and `kind`, returning a new model.

When `kind = Binary`, bounds are tightened to `[max(0.0, lower), min(1.0, upper)]`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addvars.count"></a>`count` | `int` |  |
| <a name="fld-addvars.names"></a>`names` | `string list option` |  |
| <a name="fld-addvars.lower"></a>`lower` | `real` |  |
| <a name="fld-addvars.upper"></a>`upper` | `real` |  |
| <a name="fld-addvars.kind"></a>`kind` | `var_kind` |  |

### <a name="val-setbounds"></a>`setBounds`

```sml
val setBounds : {idx : int, lower : real, upper : real} -> t -> t
```

`setBounds {idx, lower, upper} m` updates the bounds of variable `idx`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setbounds.idx"></a>`idx` | `int` |  |
| <a name="fld-setbounds.lower"></a>`lower` | `real` |  |
| <a name="fld-setbounds.upper"></a>`upper` | `real` |  |

### <a name="val-setallbounds"></a>`setAllBounds`

```sml
val setAllBounds : {lower : RealVector.vector, upper : RealVector.vector} -> t -> t
```

`setAllBounds {lower, upper} m` replaces bounds for all variables in `m`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setallbounds.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-setallbounds.upper"></a>`upper` | `RealVector.vector` |  |

### <a name="val-setvarkind"></a>`setVarKind`

```sml
val setVarKind : {idx : int, kind : var_kind} -> t -> t
```

`setVarKind {idx, kind} m` sets variable `idx` to `Continuous`, `Integer`, or `Binary`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`) if `idx` is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setvarkind.idx"></a>`idx` | `int` |  |
| <a name="fld-setvarkind.kind"></a>`kind` | `var_kind` |  |

### <a name="val-setlinobj"></a>`setLinObj`

```sml
val setLinObj : {coeffs : RealVector.vector, offset : real} -> t -> t
```

`setLinObj {coeffs, offset} m` sets the dense linear objective `coeffs^T x + offset`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setlinobj.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-setlinobj.offset"></a>`offset` | `real` |  |

### <a name="val-setlinobjsparse"></a>`setLinObjSparse`

```sml
val setLinObjSparse : {coeffs : (int * real) list, offset : real} -> t -> t
```

`setLinObjSparse {coeffs, offset} m` sets the linear objective from sparse `(varIdx, coeff)` pairs.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setlinobjsparse.coeffs"></a>`coeffs` | `(int * real) list` |  |
| <a name="fld-setlinobjsparse.offset"></a>`offset` | `real` |  |

### <a name="val-setquadobj"></a>`setQuadObj`

```sml
val setQuadObj : SparseMat.f64 -> t -> t
```

`setQuadObj q m` attaches symmetric `[n, n]` quadratic Hessian `q` (`0.5 x^T q x`), returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-addlincon"></a>`addLinCon`

```sml
val addLinCon : lin_con -> t -> t
```

`addLinCon con m` appends linear constraint `con`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-addquadcon"></a>`addQuadCon`

```sml
val addQuadCon : quad_con -> t -> t
```

`addQuadCon con m` appends quadratic constraint `con`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-addsoccon"></a>`addSocCon`

```sml
val addSocCon : soc_con -> t -> t
```

`addSocCon con m` appends second-order cone constraint `con`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-addsdpcon"></a>`addSdpCon`

```sml
val addSdpCon : sdp_con -> t -> t
```

`addSdpCon con m` appends linear or bilinear matrix inequality `con`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-setnonlinobj"></a>`setNonlinObj`

```sml
val setNonlinObj : nonlin_obj -> t -> t
```

`setNonlinObj obj m` attaches nonlinear objective callback bundle `obj`, returning a new model.

### <a name="val-setnonlincon"></a>`setNonlinCon`

```sml
val setNonlinCon : nonlin_con -> t -> t
```

`setNonlinCon con m` appends nonlinear constraint block `con`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-addnonlincon"></a>`addNonlinCon`

```sml
val addNonlinCon : nonlin_con -> t -> t
```

`addNonlinCon con m` appends nonlinear constraint block `con`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-setoption"></a>`setOption`

```sml
val setOption : string * option_val -> t -> t
```

`setOption (key, value) m` attaches or overwrites solver option `key` in `m`, returning a new model.

### <a name="val-getoption"></a>`getOption`

```sml
val getOption : string * t -> option_val option
```

`getOption (key, m)` returns `SOME value` if option `key` is set on `m`, else `NONE`.

## Inspection, Classification &amp; Conic Dispatch

### <a name="val-classtostring"></a>`classToString`

```sml
val classToString : problem_class -> string
```

`classToString cls` returns the canonical human-readable name of problem class `cls`.

### <a name="val-classify"></a>`classify`

```sml
val classify : t -> problem_class
```

`classify m` infers the tightest mathematical programming class of model `m`.

### <a name="val-summary"></a>`summary`

```sml
val summary : t -> summary
```

`summary m` returns compact counts and classification metadata for `m`.

### <a name="val-inspect"></a>`inspect`

```sml
val inspect : t -> model_view
```

`inspect m` returns a complete immutable [`model_view`](#type-model_view) snapshot of `m`.

### <a name="val-solveconic"></a>`solveConic`

```sml
val solveConic : t -> solution
```

`solveConic m` dispatches LP, QP, QCQP, SOCP, SDP, and BMI-SDP models to their matching solver.

**Equivalents** NAG `E04` NOMS dispatcher (`e04mt`, `e04nf`, `e04pt`, `e04sv`).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass` for integer or general nonlinear models, or solver validation errors).

### <a name="val-solve"></a>`solve`

```sml
val solve : t -> solution
```

`solve m` automatically classifies `m` and dispatches all problem classes (`LP`, `QP`, `QCQP`, `SOCP`, `SDP`, `BMI-SDP`, `NLP`, `MILP`, `MIQP`, `MINLP`).

**Equivalents** NAG `E04`/`H` universal NOMS dispatcher (`e04mt`, `e04nf`, `e04pt`, `e04st`, `e04sr`, `e04sv`, `h02bk`, `h02da`).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on model validation, limit, or solver failures.

### <a name="val-solvewithstart"></a>`solveWithStart`

```sml
val solveWithStart : RealVector.vector -> t -> solution
```

`solveWithStart x0 m` solves `m` using universal dispatch with initial primal guess `x0` for NLP, MINLP, and BMI-SDP classes.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `NonFiniteInput`, or solver validation errors).

## MathOpt Extensions: Indicators, SOS1/2, Multi-Objective, Edits &amp; Callbacks

### <a name="val-addindicatorcon"></a>`addIndicatorCon`

```sml
val addIndicatorCon : indicator_con -> t -> t
```

`addIndicatorCon con m` appends indicator constraint `con` to `m`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-indicatorcons"></a>`indicatorCons`

```sml
val indicatorCons : t -> indicator_con vector
```

`indicatorCons m` returns all indicator constraints attached to `m` in insertion order.

### <a name="val-addsos1con"></a>`addSos1Con`

```sml
val addSos1Con : sos_con -> t -> t
```

`addSos1Con con m` appends SOS1 constraint `con` to `m`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-addsos2con"></a>`addSos2Con`

```sml
val addSos2Con : sos_con -> t -> t
```

`addSos2Con con m` appends SOS2 constraint `con` to `m`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-sos1cons"></a>`sos1Cons`

```sml
val sos1Cons : t -> sos_con vector
```

`sos1Cons m` returns all SOS1 constraints attached to `m` in insertion order.

### <a name="val-sos2cons"></a>`sos2Cons`

```sml
val sos2Cons : t -> sos_con vector
```

`sos2Cons m` returns all SOS2 constraints attached to `m` in insertion order.

### <a name="val-addauxobjective"></a>`addAuxObjective`

```sml
val addAuxObjective : aux_objective -> t -> t
```

`addAuxObjective obj m` appends prioritized auxiliary objective `obj` to `m`, returning a new model.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

### <a name="val-auxobjectives"></a>`auxObjectives`

```sml
val auxObjectives : t -> aux_objective vector
```

`auxObjectives m` returns all auxiliary objectives attached to `m` in insertion order.

### <a name="val-applyedits"></a>`applyEdits`

```sml
val applyEdits : model_edit list -> t -> t
```

`applyEdits edits m` applies incremental edits `edits` to `m` while preserving stable IDs.

Deleted variables are fixed to zero and masked while keeping existing variable and constraint IDs
unchanged.

**Equivalents** Google OR-Tools `MathOpt` (`ModelUpdateProto`).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-setwarmhint"></a>`setWarmHint`

```sml
val setWarmHint : warm_hint -> t -> t
```

`setWarmHint hint m` attaches primal solution hint and optional simplex basis `hint` to `m`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`).

### <a name="val-warmhint"></a>`warmHint`

```sml
val warmHint : t -> warm_hint option
```

`warmHint m` returns the attached warm-start hint of `m`, or `NONE` if unset.

### <a name="val-solvewithcallback"></a>`solveWithCallback`

```sml
val solveWithCallback : (callback_event -> callback_action) -> t -> solution
```

`solveWithCallback cb m` solves `m` invoking functional callback `cb` at MIP and LP events.

Supports lazy-constraint separation (`AddLazyConstraints`), user cutting planes (`AddUserCuts`),
primal hints (`AddHint`), and early termination (`Terminate`).

**Equivalents** Google OR-Tools `MathOpt` solver callbacks.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on model validation, limit, or solver failures.

### <a name="val-solvewithbackend"></a>`solveWithBackend`

```sml
val solveWithBackend : backend -> backend_args -> t -> solution
```

`solveWithBackend backend args m` validates `args` and dispatches `m` to pluggable `backend`.

Enables acyclic multi-backend dispatchers (such as `OptDispatch`) to solve [`OptModel.t`](#type-t) without
introducing cyclic dependencies on higher-level solver libraries.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`) if `x0` in `args` is invalid.

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_LP`](../sig/OPT_LP.md), [`OPT_QP`](../sig/OPT_QP.md), [`OPT_SOCP`](../sig/OPT_SOCP.md), [`OPT_SDP`](../sig/OPT_SDP.md), [`OPT_CODEC`](../sig/OPT_CODEC.md)

---

<sub>Generated by runedoc from lib/math/opt/opt\_model\_sig.sml; do not edit.</sub>
