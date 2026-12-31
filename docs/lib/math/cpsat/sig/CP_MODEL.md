# signature CP_MODEL

[Constraint Programming SAT Solver](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **CP_MODEL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 81 of 81 entries documented |
| Tests | not listed |
| Source | [lib/math/cpsat/cp\_model\_sig.sml](../../../../../lib/math/cpsat/cp_model_sig.sml) |

## Synopsis

```sml
signature CP_MODEL
structure CpModel :> CP_MODEL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CpModel`](../str/CpModel.md) | Immutable arbitrary-precision CP-SAT model builder ([`CpModel.t`](#type-t)). | [lib/math/cpsat/cp\_model.sml](../../../../../lib/math/cpsat/cp_model.sml) |

Immutable arbitrary-precision CP-SAT model builder ([`CpModel.t`](#type-t)).

Represents integer variables over FdDomain.t, negative literal and
variable references, linear expressions, half-reified constraints covering
the full CpModelProto schema, integer and floating-point objectives,
decision strategies, solution hints, assumptions, and symmetries with zero
mutable `ref` state.

**Equivalents** Google OR-Tools v10.0 `ortools/sat/cp_model.h` (`CpModelBuilder`)
and `ortools/sat/cp_model.proto` (`CpModelProto`).

## Contents

[Identifiers and Literal References](#identifiers-and-literal-references) &middot;
[Variables and Expressions](#variables-and-expressions) &middot;
[Constraint Payloads](#constraint-payloads) &middot;
[Objectives, Search Strategies, Hints, and Symmetries](#objectives-search-strategies-hints-and-symmetries) &middot;
[Immutable Model Construction](#immutable-model-construction) &middot;
[Objective, Strategy, Hint, and Assumption Setters](#objective-strategy-hint-and-assumption-setters) &middot;
[Inspection and Reconstruction](#inspection-and-reconstruction)

## Interface

<pre>
signature CP_MODEL =
sig
  type <a href="#type-var_id">var_id</a> = int
  type <a href="#type-lit">lit</a> = int
  type <a href="#type-interval_id">interval_id</a> = int
  val <a href="#val-notlit">notLit</a> : lit -&gt; lit
  val <a href="#val-litvar">litVar</a> : lit -&gt; int
  val <a href="#val-litispositive">litIsPositive</a> : lit -&gt; bool
  type <a href="#type-int_var">int_var</a> = {
    <a href="#fld-int_var.name">name</a> : string,
    <a href="#fld-int_var.domain">domain</a> : FdDomain.t
  }
  type <a href="#type-linear_expr">linear_expr</a> = {
    <a href="#fld-linear_expr.vars">vars</a> : var_id vector,
    <a href="#fld-linear_expr.coeffs">coeffs</a> : IntInf.int vector,
    <a href="#fld-linear_expr.offset">offset</a> : IntInf.int
  }
  val <a href="#val-constexpr">constExpr</a> : IntInf.int -&gt; linear_expr
  val <a href="#val-varexpr">varExpr</a> : var_id -&gt; linear_expr
  val <a href="#val-termexpr">termExpr</a> : IntInf.int * var_id -&gt; linear_expr
  val <a href="#val-affineexpr">affineExpr</a> : IntInf.int * var_id * IntInf.int -&gt; linear_expr
  val <a href="#val-linearexpr">linearExpr</a> : (IntInf.int * var_id) list * IntInf.int -&gt; linear_expr
  val <a href="#val-negexpr">negExpr</a> : linear_expr -&gt; linear_expr
  val <a href="#val-addexpr">addExpr</a> : linear_expr * linear_expr -&gt; linear_expr
  val <a href="#val-scaleexpr">scaleExpr</a> : IntInf.int * linear_expr -&gt; linear_expr
  type <a href="#type-linear_con">linear_con</a> = {
    <a href="#fld-linear_con.vars">vars</a> : var_id vector,
    <a href="#fld-linear_con.coeffs">coeffs</a> : IntInf.int vector,
    <a href="#fld-linear_con.domain">domain</a> : FdDomain.t
  }
  type <a href="#type-linear_arg">linear_arg</a> = {
    <a href="#fld-linear_arg.target">target</a> : linear_expr,
    <a href="#fld-linear_arg.exprs">exprs</a> : linear_expr vector
  }
  type <a href="#type-element_con">element_con</a> = {
    <a href="#fld-element_con.index">index</a> : linear_expr,
    <a href="#fld-element_con.target">target</a> : linear_expr,
    <a href="#fld-element_con.exprs">exprs</a> : linear_expr vector
  }
  type <a href="#type-interval_con">interval_con</a> = {
    <a href="#fld-interval_con.start">start</a> : linear_expr,
    <a href="#fld-interval_con.endexpr">endExpr</a> : linear_expr,
    <a href="#fld-interval_con.size">size</a> : linear_expr
  }
  type <a href="#type-no_overlap_2d_con">no_overlap_2d_con</a> = {
    <a href="#fld-no_overlap_2d_con.xintervals">xIntervals</a> : interval_id vector,
    <a href="#fld-no_overlap_2d_con.yintervals">yIntervals</a> : interval_id vector
  }
  type <a href="#type-cumulative_con">cumulative_con</a> = {
    <a href="#fld-cumulative_con.capacity">capacity</a> : linear_expr,
    <a href="#fld-cumulative_con.intervals">intervals</a> : interval_id vector,
    <a href="#fld-cumulative_con.demands">demands</a> : linear_expr vector
  }
  type <a href="#type-reservoir_con">reservoir_con</a> = {
    <a href="#fld-reservoir_con.minlevel">minLevel</a> : IntInf.int,
    <a href="#fld-reservoir_con.maxlevel">maxLevel</a> : IntInf.int,
    <a href="#fld-reservoir_con.timeexprs">timeExprs</a> : linear_expr vector,
    <a href="#fld-reservoir_con.levelchanges">levelChanges</a> : linear_expr vector,
    <a href="#fld-reservoir_con.activeliterals">activeLiterals</a> : lit vector
  }
  type <a href="#type-circuit_con">circuit_con</a> = {
    <a href="#fld-circuit_con.tails">tails</a> : int vector,
    <a href="#fld-circuit_con.heads">heads</a> : int vector,
    <a href="#fld-circuit_con.literals">literals</a> : lit vector
  }
  type <a href="#type-routes_con">routes_con</a> = {
    <a href="#fld-routes_con.tails">tails</a> : int vector,
    <a href="#fld-routes_con.heads">heads</a> : int vector,
    <a href="#fld-routes_con.literals">literals</a> : lit vector,
    <a href="#fld-routes_con.dimensions">dimensions</a> : linear_expr vector vector
  }
  type <a href="#type-table_con">table_con</a> = {
    <a href="#fld-table_con.exprs">exprs</a> : linear_expr vector,
    <a href="#fld-table_con.values">values</a> : IntInf.int vector,
    <a href="#fld-table_con.negated">negated</a> : bool
  }
  type <a href="#type-inverse_con">inverse_con</a> = {
    <a href="#fld-inverse_con.direct">direct</a> : linear_expr vector,
    <a href="#fld-inverse_con.inverse">inverse</a> : linear_expr vector
  }
  type <a href="#type-automaton_con">automaton_con</a> = {
    <a href="#fld-automaton_con.startingstate">startingState</a> : IntInf.int,
    <a href="#fld-automaton_con.finalstates">finalStates</a> : IntInf.int vector,
    <a href="#fld-automaton_con.transitiontail">transitionTail</a> : IntInf.int vector,
    <a href="#fld-automaton_con.transitionhead">transitionHead</a> : IntInf.int vector,
    <a href="#fld-automaton_con.transitionlabel">transitionLabel</a> : IntInf.int vector,
    <a href="#fld-automaton_con.exprs">exprs</a> : linear_expr vector
  }
  datatype <a href="#type-constraint_kind">constraint_kind</a> =
      <a href="#con-boolor">BoolOr</a> of lit vector
    | <a href="#con-booland">BoolAnd</a> of lit vector
    | <a href="#con-atmostone">AtMostOne</a> of lit vector
    | <a href="#con-exactlyone">ExactlyOne</a> of lit vector
    | <a href="#con-boolxor">BoolXor</a> of lit vector
    | <a href="#con-intdiv">IntDiv</a> of linear_arg
    | <a href="#con-intmod">IntMod</a> of linear_arg
    | <a href="#con-intprod">IntProd</a> of linear_arg
    | <a href="#con-linmax">LinMax</a> of linear_arg
    | <a href="#con-linear">Linear</a> of linear_con
    | <a href="#con-alldiff">AllDiff</a> of linear_expr vector
    | <a href="#con-element">Element</a> of element_con
    | <a href="#con-circuit">Circuit</a> of circuit_con
    | <a href="#con-routes">Routes</a> of routes_con
    | <a href="#con-table">Table</a> of table_con
    | <a href="#con-automaton">Automaton</a> of automaton_con
    | <a href="#con-inverse">Inverse</a> of inverse_con
    | <a href="#con-reservoir">Reservoir</a> of reservoir_con
    | <a href="#con-interval">Interval</a> of interval_con
    | <a href="#con-nooverlap">NoOverlap</a> of interval_id vector
    | <a href="#con-nooverlap2d">NoOverlap2D</a> of no_overlap_2d_con
    | <a href="#con-cumulative">Cumulative</a> of cumulative_con
    | <a href="#con-dummy">Dummy</a> of var_id vector
  type <a href="#type-constraint_spec">constraint_spec</a> = {
    <a href="#fld-constraint_spec.name">name</a> : string,
    <a href="#fld-constraint_spec.enforcementliterals">enforcementLiterals</a> : lit vector,
    <a href="#fld-constraint_spec.kind">kind</a> : constraint_kind
  }
  type <a href="#type-cp_objective">cp_objective</a> = {
    <a href="#fld-cp_objective.vars">vars</a> : var_id vector,
    <a href="#fld-cp_objective.coeffs">coeffs</a> : IntInf.int vector,
    <a href="#fld-cp_objective.offset">offset</a> : real,
    <a href="#fld-cp_objective.scalingfactor">scalingFactor</a> : real,
    <a href="#fld-cp_objective.domain">domain</a> : FdDomain.t option,
    <a href="#fld-cp_objective.integerbeforeoffset">integerBeforeOffset</a> : IntInf.int,
    <a href="#fld-cp_objective.integerafteroffset">integerAfterOffset</a> : IntInf.int,
    <a href="#fld-cp_objective.integerscalingfactor">integerScalingFactor</a> : IntInf.int
  }
  type <a href="#type-float_objective">float_objective</a> = {
    <a href="#fld-float_objective.vars">vars</a> : var_id vector,
    <a href="#fld-float_objective.coeffs">coeffs</a> : real vector,
    <a href="#fld-float_objective.offset">offset</a> : real,
    <a href="#fld-float_objective.maximize">maximize</a> : bool
  }
  datatype <a href="#type-objective">objective</a> =
      <a href="#con-noobjective">NoObjective</a>
    | <a href="#con-intobjective">IntObjective</a> of cp_objective
    | <a href="#con-floatobjective">FloatObjective</a> of float_objective
  datatype <a href="#type-var_selection">var_selection</a> =
      <a href="#con-choosefirst">ChooseFirst</a>
    | <a href="#con-chooselowestmin">ChooseLowestMin</a>
    | <a href="#con-choosehighestmax">ChooseHighestMax</a>
    | <a href="#con-choosemindomainsize">ChooseMinDomainSize</a>
    | <a href="#con-choosemaxdomainsize">ChooseMaxDomainSize</a>
  datatype <a href="#type-domain_reduction">domain_reduction</a> =
      <a href="#con-selectminvalue">SelectMinValue</a>
    | <a href="#con-selectmaxvalue">SelectMaxValue</a>
    | <a href="#con-selectlowerhalf">SelectLowerHalf</a>
    | <a href="#con-selectupperhalf">SelectUpperHalf</a>
    | <a href="#con-selectmedianvalue">SelectMedianValue</a>
    | <a href="#con-selectrandomhalf">SelectRandomHalf</a>
  type <a href="#type-decision_strategy">decision_strategy</a> = {
    <a href="#fld-decision_strategy.variables">variables</a> : var_id vector,
    <a href="#fld-decision_strategy.exprs">exprs</a> : linear_expr vector,
    <a href="#fld-decision_strategy.varselection">varSelection</a> : var_selection,
    <a href="#fld-decision_strategy.domainreduction">domainReduction</a> : domain_reduction
  }
  type <a href="#type-solution_hint">solution_hint</a> = {
    <a href="#fld-solution_hint.vars">vars</a> : int vector,
    <a href="#fld-solution_hint.values">values</a> : IntInf.int vector
  }
  type <a href="#type-sparse_permutation">sparse_permutation</a> = {
    <a href="#fld-sparse_permutation.support">support</a> : int vector,
    <a href="#fld-sparse_permutation.cyclesizes">cycleSizes</a> : int vector
  }
  type <a href="#type-dense_matrix">dense_matrix</a> = {
    <a href="#fld-dense_matrix.numrows">numRows</a> : int,
    <a href="#fld-dense_matrix.numcols">numCols</a> : int,
    <a href="#fld-dense_matrix.entries">entries</a> : int vector
  }
  type <a href="#type-symmetry_info">symmetry_info</a> = {
    <a href="#fld-symmetry_info.permutations">permutations</a> : sparse_permutation vector,
    <a href="#fld-symmetry_info.orbitopes">orbitopes</a> : dense_matrix vector
  }
  type <a href="#type-model_view">model_view</a> = {
    <a href="#fld-model_view.name">name</a> : string,
    <a href="#fld-model_view.variables">variables</a> : int_var vector,
    <a href="#fld-model_view.constraints">constraints</a> : constraint_spec vector,
    <a href="#fld-model_view.objective">objective</a> : objective,
    <a href="#fld-model_view.searchstrategy">searchStrategy</a> : decision_strategy vector,
    <a href="#fld-model_view.solutionhint">solutionHint</a> : solution_hint option,
    <a href="#fld-model_view.assumptions">assumptions</a> : lit vector,
    <a href="#fld-model_view.symmetry">symmetry</a> : symmetry_info option,
    <a href="#fld-model_view.limits">limits</a> : CpSatLimits.t
  }
  type <a href="#type-summary">summary</a> = {
    <a href="#fld-summary.name">name</a> : string,
    <a href="#fld-summary.numvars">numVars</a> : int,
    <a href="#fld-summary.numboolvars">numBoolVars</a> : int,
    <a href="#fld-summary.numconstraints">numConstraints</a> : int,
    <a href="#fld-summary.hasobjective">hasObjective</a> : bool,
    <a href="#fld-summary.numassumptions">numAssumptions</a> : int,
    <a href="#fld-summary.numsearchstrategies">numSearchStrategies</a> : int
  }
  type <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : unit -&gt; t
  val <a href="#val-withname">withName</a> : string * t -&gt; t
  val <a href="#val-withlimits">withLimits</a> : CpSatLimits.t * t -&gt; t
  val <a href="#val-addvar">addVar</a> : {<a href="#fld-addvar.name">name</a> : string, <a href="#fld-addvar.domain">domain</a> : FdDomain.t} -&gt; t -&gt; int * t
  val <a href="#val-addintvar">addIntVar</a> : {<a href="#fld-addintvar.name">name</a> : string, <a href="#fld-addintvar.min">min</a> : IntInf.int, <a href="#fld-addintvar.max">max</a> : IntInf.int} -&gt; t -&gt; int * t
  val <a href="#val-addboolvar">addBoolVar</a> : string -&gt; t -&gt; int * t
  val <a href="#val-addconstant">addConstant</a> : IntInf.int -&gt; t -&gt; int * t
  val <a href="#val-setvardomain">setVarDomain</a> : int * FdDomain.t -&gt; t -&gt; t
  val <a href="#val-addconstraint">addConstraint</a> : constraint_spec -&gt; t -&gt; int * t
  val <a href="#val-addconstraintwith">addConstraintWith</a> : {
    <a href="#fld-addconstraintwith.name">name</a> : string,
    <a href="#fld-addconstraintwith.enforcementliterals">enforcementLiterals</a> : lit list,
    <a href="#fld-addconstraintwith.kind">kind</a> : constraint_kind
  } -&gt; t -&gt; int * t
  val <a href="#val-addboolor">addBoolOr</a> : lit list -&gt; t -&gt; int * t
  val <a href="#val-addbooland">addBoolAnd</a> : lit list -&gt; t -&gt; int * t
  val <a href="#val-addatmostone">addAtMostOne</a> : lit list -&gt; t -&gt; int * t
  val <a href="#val-addexactlyone">addExactlyOne</a> : lit list -&gt; t -&gt; int * t
  val <a href="#val-addboolxor">addBoolXor</a> : lit list -&gt; t -&gt; int * t
  val <a href="#val-addlinear">addLinear</a> : {<a href="#fld-addlinear.vars">vars</a> : var_id list, <a href="#fld-addlinear.coeffs">coeffs</a> : IntInf.int list, <a href="#fld-addlinear.domain">domain</a> : FdDomain.t} -&gt; t -&gt; int * t
  val <a href="#val-addlinearexpr">addLinearExpr</a> : linear_expr * FdDomain.t -&gt; t -&gt; int * t
  val <a href="#val-addintprod">addIntProd</a> : linear_arg -&gt; t -&gt; int * t
  val <a href="#val-addintdiv">addIntDiv</a> : linear_arg -&gt; t -&gt; int * t
  val <a href="#val-addintmod">addIntMod</a> : linear_arg -&gt; t -&gt; int * t
  val <a href="#val-addlinmax">addLinMax</a> : linear_arg -&gt; t -&gt; int * t
  val <a href="#val-addinterval">addInterval</a> : {
    <a href="#fld-addinterval.name">name</a> : string,
    <a href="#fld-addinterval.enforcementliterals">enforcementLiterals</a> : lit list,
    <a href="#fld-addinterval.start">start</a> : linear_expr,
    <a href="#fld-addinterval.size">size</a> : linear_expr,
    <a href="#fld-addinterval.endexpr">endExpr</a> : linear_expr
  } -&gt; t -&gt; interval_id * t
  val <a href="#val-minimize">minimize</a> : (IntInf.int * var_id) list * real -&gt; t -&gt; t
  val <a href="#val-maximize">maximize</a> : (IntInf.int * var_id) list * real -&gt; t -&gt; t
  val <a href="#val-setintobjective">setIntObjective</a> : cp_objective -&gt; t -&gt; t
  val <a href="#val-setfloatobjective">setFloatObjective</a> : float_objective -&gt; t -&gt; t
  val <a href="#val-clearobjective">clearObjective</a> : t -&gt; t
  val <a href="#val-adddecisionstrategy">addDecisionStrategy</a> : decision_strategy -&gt; t -&gt; t
  val <a href="#val-setsolutionhint">setSolutionHint</a> : (int * IntInf.int) list -&gt; t -&gt; t
  val <a href="#val-clearsolutionhint">clearSolutionHint</a> : t -&gt; t
  val <a href="#val-setassumptions">setAssumptions</a> : lit list -&gt; t -&gt; t
  val <a href="#val-setsymmetry">setSymmetry</a> : symmetry_info option -&gt; t -&gt; t
  val <a href="#val-fromview">fromView</a> : model_view -&gt; t
  val <a href="#val-numvars">numVars</a> : t -&gt; int
  val <a href="#val-numconstraints">numConstraints</a> : t -&gt; int
  val <a href="#val-vardomain">varDomain</a> : t * int -&gt; FdDomain.t
  val <a href="#val-summary">summary</a> : t -&gt; summary
  val <a href="#val-inspect">inspect</a> : t -&gt; model_view
end
</pre>

## Identifiers and Literal References

### <a name="type-var_id"></a>`var_id`

```sml
type var_id = int
```

0-based variable index (`>= 0`) or negated variable reference (`~v - 1`).

### <a name="type-lit"></a>`lit`

```sml
type lit = int
```

Boolean literal: `v >= 0` means `var[v] = 1`; `~v - 1` means `var[v] = 0`.

### <a name="type-interval_id"></a>`interval_id`

```sml
type interval_id = int
```

0-based constraint index referencing an [`Interval`](#con-interval) constraint.

### <a name="val-notlit"></a>`notLit`

```sml
val notLit : lit -> lit
```

`notLit l` returns the logical negation `~l - 1` of literal `l`.

### <a name="val-litvar"></a>`litVar`

```sml
val litVar : lit -> int
```

`litVar l` returns the underlying non-negative variable index of literal `l`.

### <a name="val-litispositive"></a>`litIsPositive`

```sml
val litIsPositive : lit -> bool
```

`litIsPositive l` returns `true` iff `l >= 0`.

## Variables and Expressions

### <a name="type-int_var"></a>`int_var`

```sml
type int_var = {
  name : string,
  domain : FdDomain.t
}
```

Integer variable metadata and exact FdDomain.t domain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-int_var.name"></a>`name` | `string` | Optional human-readable variable name. |
| <a name="fld-int_var.domain"></a>`domain` | `FdDomain.t` | Canonical sorted disjoint closed-interval domain. |

### <a name="type-linear_expr"></a>`linear_expr`

```sml
type linear_expr = {
  vars : var_id vector,
  coeffs : IntInf.int vector,
  offset : IntInf.int
}
```

Exact arbitrary-precision linear expression `sum coeffs[i] * vars[i] + offset`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linear_expr.vars"></a>`vars` | `var_id vector` | Variable references (may include negative refs). |
| <a name="fld-linear_expr.coeffs"></a>`coeffs` | `IntInf.int vector` | Exact integer coefficients aligned with `vars`. |
| <a name="fld-linear_expr.offset"></a>`offset` | `IntInf.int` | Exact additive constant offset. |

### <a name="val-constexpr"></a>`constExpr`

```sml
val constExpr : IntInf.int -> linear_expr
```

`constExpr c` builds the constant linear expression `c`.

### <a name="val-varexpr"></a>`varExpr`

```sml
val varExpr : var_id -> linear_expr
```

`varExpr v` builds the unit linear expression `1 * v`.

### <a name="val-termexpr"></a>`termExpr`

```sml
val termExpr : IntInf.int * var_id -> linear_expr
```

`termExpr (c, v)` builds the single-term linear expression `c * v`.

### <a name="val-affineexpr"></a>`affineExpr`

```sml
val affineExpr : IntInf.int * var_id * IntInf.int -> linear_expr
```

`affineExpr (c, v, off)` builds the affine expression `c * v + off`.

### <a name="val-linearexpr"></a>`linearExpr`

```sml
val linearExpr : (IntInf.int * var_id) list * IntInf.int -> linear_expr
```

`linearExpr (terms, off)` builds `sum c_i * v_i + off` from `(coeff, var)` pairs.

### <a name="val-negexpr"></a>`negExpr`

```sml
val negExpr : linear_expr -> linear_expr
```

`negExpr e` negates every coefficient and the offset of `e`.

### <a name="val-addexpr"></a>`addExpr`

```sml
val addExpr : linear_expr * linear_expr -> linear_expr
```

`addExpr (e1, e2)` returns the linear sum `e1 + e2`.

### <a name="val-scaleexpr"></a>`scaleExpr`

```sml
val scaleExpr : IntInf.int * linear_expr -> linear_expr
```

`scaleExpr (k, e)` multiplies `e` by exact integer scalar `k`.

## Constraint Payloads

### <a name="type-linear_con"></a>`linear_con`

```sml
type linear_con = {
  vars : var_id vector,
  coeffs : IntInf.int vector,
  domain : FdDomain.t
}
```

Linear constraint `sum coeffs[i] * vars[i] in domain`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linear_con.vars"></a>`vars` | `var_id vector` | Variable references. |
| <a name="fld-linear_con.coeffs"></a>`coeffs` | `IntInf.int vector` | Exact integer coefficients aligned with `vars`. |
| <a name="fld-linear_con.domain"></a>`domain` | `FdDomain.t` | Allowed exact domain for the linear sum. |

### <a name="type-linear_arg"></a>`linear_arg`

```sml
type linear_arg = {
  target : linear_expr,
  exprs : linear_expr vector
}
```

Arithmetic or max constraint relating `target` to `exprs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linear_arg.target"></a>`target` | `linear_expr` | Target linear expression. |
| <a name="fld-linear_arg.exprs"></a>`exprs` | `linear_expr vector` | Operand linear expressions. |

### <a name="type-element_con"></a>`element_con`

```sml
type element_con = {
  index : linear_expr,
  target : linear_expr,
  exprs : linear_expr vector
}
```

Element constraint `target = exprs[index]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-element_con.index"></a>`index` | `linear_expr` | 0-based selector index expression. |
| <a name="fld-element_con.target"></a>`target` | `linear_expr` | Selected value expression. |
| <a name="fld-element_con.exprs"></a>`exprs` | `linear_expr vector` | Array of candidate value expressions. |

### <a name="type-interval_con"></a>`interval_con`

```sml
type interval_con = {
  start : linear_expr,
  endExpr : linear_expr,
  size : linear_expr
}
```

Scheduling interval defined by `start`, [`size`](../../../basis/sig/STRING.md#val-size), and `endExpr`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-interval_con.start"></a>`start` | `linear_expr` | Interval start time expression. |
| <a name="fld-interval_con.endexpr"></a>`endExpr` | `linear_expr` | Interval end time expression. |
| <a name="fld-interval_con.size"></a>`size` | `linear_expr` | Non-negative interval duration expression. |

### <a name="type-no_overlap_2d_con"></a>`no_overlap_2d_con`

```sml
type no_overlap_2d_con = {
  xIntervals : interval_id vector,
  yIntervals : interval_id vector
}
```

Two-dimensional non-overlapping rectangles paired by `xIntervals` and `yIntervals`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-no_overlap_2d_con.xintervals"></a>`xIntervals` | `interval_id vector` | Horizontal interval constraint indices. |
| <a name="fld-no_overlap_2d_con.yintervals"></a>`yIntervals` | `interval_id vector` | Vertical interval constraint indices. |

### <a name="type-cumulative_con"></a>`cumulative_con`

```sml
type cumulative_con = {
  capacity : linear_expr,
  intervals : interval_id vector,
  demands : linear_expr vector
}
```

Cumulative resource capacity constraint over `intervals` and `demands`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cumulative_con.capacity"></a>`capacity` | `linear_expr` | Resource capacity expression. |
| <a name="fld-cumulative_con.intervals"></a>`intervals` | `interval_id vector` | Interval constraint indices. |
| <a name="fld-cumulative_con.demands"></a>`demands` | `linear_expr vector` | Non-negative demand expressions per interval. |

### <a name="type-reservoir_con"></a>`reservoir_con`

```sml
type reservoir_con = {
  minLevel : IntInf.int,
  maxLevel : IntInf.int,
  timeExprs : linear_expr vector,
  levelChanges : linear_expr vector,
  activeLiterals : lit vector
}
```

Reservoir level constraint keeping cumulative active `levelChanges` within `[minLevel, maxLevel]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reservoir_con.minlevel"></a>`minLevel` | `IntInf.int` | Minimum allowed reservoir level (`<= 0`). |
| <a name="fld-reservoir_con.maxlevel"></a>`maxLevel` | `IntInf.int` | Maximum allowed reservoir level (`>= 0`). |
| <a name="fld-reservoir_con.timeexprs"></a>`timeExprs` | `linear_expr vector` | Event time expressions. |
| <a name="fld-reservoir_con.levelchanges"></a>`levelChanges` | `linear_expr vector` | Signed level delta expressions. |
| <a name="fld-reservoir_con.activeliterals"></a>`activeLiterals` | `lit vector` | Optional activation literals (empty if always active). |

### <a name="type-circuit_con"></a>`circuit_con`

```sml
type circuit_con = {
  tails : int vector,
  heads : int vector,
  literals : lit vector
}
```

Hamiltonian single-circuit constraint over directed arcs `(tails[i], heads[i])`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-circuit_con.tails"></a>`tails` | `int vector` | Arc source node indices. |
| <a name="fld-circuit_con.heads"></a>`heads` | `int vector` | Arc target node indices. |
| <a name="fld-circuit_con.literals"></a>`literals` | `lit vector` | Arc presence literals. |

### <a name="type-routes_con"></a>`routes_con`

```sml
type routes_con = {
  tails : int vector,
  heads : int vector,
  literals : lit vector,
  dimensions : linear_expr vector vector
}
```

Multi-route vehicle routing constraint anchored at depot node `0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-routes_con.tails"></a>`tails` | `int vector` | Arc source node indices. |
| <a name="fld-routes_con.heads"></a>`heads` | `int vector` | Arc target node indices. |
| <a name="fld-routes_con.literals"></a>`literals` | `lit vector` | Arc presence literals. |
| <a name="fld-routes_con.dimensions"></a>`dimensions` | `linear_expr vector vector` | Optional per-dimension node expressions. |

### <a name="type-table_con"></a>`table_con`

```sml
type table_con = {
  exprs : linear_expr vector,
  values : IntInf.int vector,
  negated : bool
}
```

Positive or negated extensional table constraint over flattened `values`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table_con.exprs"></a>`exprs` | `linear_expr vector` | Tuple expressions of arity `k`. |
| <a name="fld-table_con.values"></a>`values` | `IntInf.int vector` | Flattened allowed or forbidden `k`\-tuples. |
| <a name="fld-table_con.negated"></a>`negated` | `bool` | `true` to forbid listed tuples, `false` to allow only them. |

### <a name="type-inverse_con"></a>`inverse_con`

```sml
type inverse_con = {
  direct : linear_expr vector,
  inverse : linear_expr vector
}
```

Channeling bijection `direct[i] = j <=> inverse[j] = i`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inverse_con.direct"></a>`direct` | `linear_expr vector` | Forward permutation expressions. |
| <a name="fld-inverse_con.inverse"></a>`inverse` | `linear_expr vector` | Inverse permutation expressions. |

### <a name="type-automaton_con"></a>`automaton_con`

```sml
type automaton_con = {
  startingState : IntInf.int,
  finalStates : IntInf.int vector,
  transitionTail : IntInf.int vector,
  transitionHead : IntInf.int vector,
  transitionLabel : IntInf.int vector,
  exprs : linear_expr vector
}
```

Deterministic finite automaton constraint over transition triples and `exprs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-automaton_con.startingstate"></a>`startingState` | `IntInf.int` | Initial DFA state identifier. |
| <a name="fld-automaton_con.finalstates"></a>`finalStates` | `IntInf.int vector` | Accepting DFA state identifiers. |
| <a name="fld-automaton_con.transitiontail"></a>`transitionTail` | `IntInf.int vector` | Transition source states. |
| <a name="fld-automaton_con.transitionhead"></a>`transitionHead` | `IntInf.int vector` | Transition target states. |
| <a name="fld-automaton_con.transitionlabel"></a>`transitionLabel` | `IntInf.int vector` | Transition input labels. |
| <a name="fld-automaton_con.exprs"></a>`exprs` | `linear_expr vector` | Input symbol expressions per step. |

### <a name="type-constraint_kind"></a>`constraint_kind`

```sml
datatype constraint_kind =
    BoolOr of lit vector
  | BoolAnd of lit vector
  | AtMostOne of lit vector
  | ExactlyOne of lit vector
  | BoolXor of lit vector
  | IntDiv of linear_arg
  | IntMod of linear_arg
  | IntProd of linear_arg
  | LinMax of linear_arg
  | Linear of linear_con
  | AllDiff of linear_expr vector
  | Element of element_con
  | Circuit of circuit_con
  | Routes of routes_con
  | Table of table_con
  | Automaton of automaton_con
  | Inverse of inverse_con
  | Reservoir of reservoir_con
  | Interval of interval_con
  | NoOverlap of interval_id vector
  | NoOverlap2D of no_overlap_2d_con
  | Cumulative of cumulative_con
  | Dummy of var_id vector
```

Discriminated union of all `CpModelProto` constraint variants.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-boolor"></a>`BoolOr` | `lit vector` | At least one literal is true. |
| <a name="con-booland"></a>`BoolAnd` | `lit vector` | Every literal is true. |
| <a name="con-atmostone"></a>`AtMostOne` | `lit vector` | At most one literal is true. |
| <a name="con-exactlyone"></a>`ExactlyOne` | `lit vector` | Exactly one literal is true. |
| <a name="con-boolxor"></a>`BoolXor` | `lit vector` | An odd number of literals are true. |
| <a name="con-intdiv"></a>`IntDiv` | `linear_arg` | `target = trunc(exprs[0] / exprs[1])`. |
| <a name="con-intmod"></a>`IntMod` | `linear_arg` | `target = rem(exprs[0], exprs[1])`. |
| <a name="con-intprod"></a>`IntProd` | `linear_arg` | `target = prod_i exprs[i]`. |
| <a name="con-linmax"></a>`LinMax` | `linear_arg` | `target = max_i exprs[i]`. |
| <a name="con-linear"></a>`Linear` | `linear_con` | `sum coeffs[i] * vars[i] in domain`. |
| <a name="con-alldiff"></a>`AllDiff` | `linear_expr vector` | All expressions take pairwise distinct values. |
| <a name="con-element"></a>`Element` | `element_con` | `target = exprs[index]`. |
| <a name="con-circuit"></a>`Circuit` | `circuit_con` | Single Hamiltonian circuit on active nodes. |
| <a name="con-routes"></a>`Routes` | `routes_con` | Vehicle routing cycles through depot node `0`. |
| <a name="con-table"></a>`Table` | `table_con` | Extensional allowed or forbidden tuple table. |
| <a name="con-automaton"></a>`Automaton` | `automaton_con` | Deterministic finite automaton acceptance. |
| <a name="con-inverse"></a>`Inverse` | `inverse_con` | Bijective inverse channeling constraint. |
| <a name="con-reservoir"></a>`Reservoir` | `reservoir_con` | Bounded cumulative reservoir level constraint. |
| <a name="con-interval"></a>`Interval` | `interval_con` | Scheduling interval definition. |
| <a name="con-nooverlap"></a>`NoOverlap` | `interval_id vector` | 1D disjunctive non-overlapping intervals. |
| <a name="con-nooverlap2d"></a>`NoOverlap2D` | `no_overlap_2d_con` | 2D non-overlapping rectangles. |
| <a name="con-cumulative"></a>`Cumulative` | `cumulative_con` | Cumulative resource capacity constraint. |
| <a name="con-dummy"></a>`Dummy` | `var_id vector` | Presolve test marker rejected by validation. |

### <a name="type-constraint_spec"></a>`constraint_spec`

```sml
type constraint_spec = {
  name : string,
  enforcementLiterals : lit vector,
  kind : constraint_kind
}
```

Named constraint with optional half-reification `enforcementLiterals`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-constraint_spec.name"></a>`name` | `string` | Optional human-readable constraint name. |
| <a name="fld-constraint_spec.enforcementliterals"></a>`enforcementLiterals` | `lit vector` | Constraint holds whenever all literals are true. |
| <a name="fld-constraint_spec.kind"></a>`kind` | `constraint_kind` | Constraint semantics and arguments. |

## Objectives, Search Strategies, Hints, and Symmetries

### <a name="type-cp_objective"></a>`cp_objective`

```sml
type cp_objective = {
  vars : var_id vector,
  coeffs : IntInf.int vector,
  offset : real,
  scalingFactor : real,
  domain : FdDomain.t option,
  integerBeforeOffset : IntInf.int,
  integerAfterOffset : IntInf.int,
  integerScalingFactor : IntInf.int
}
```

Exact integer minimization objective with display affine scaling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cp_objective.vars"></a>`vars` | `var_id vector` | Objective variable references. |
| <a name="fld-cp_objective.coeffs"></a>`coeffs` | `IntInf.int vector` | Exact integer objective coefficients. |
| <a name="fld-cp_objective.offset"></a>`offset` | `real` | Additive offset before `scalingFactor`. |
| <a name="fld-cp_objective.scalingfactor"></a>`scalingFactor` | `real` | Display multiplier (`0.0` denotes `1.0`). |
| <a name="fld-cp_objective.domain"></a>`domain` | `FdDomain.t option` | Optional allowed domain on the unscaled inner sum. |
| <a name="fld-cp_objective.integerbeforeoffset"></a>`integerBeforeOffset` | `IntInf.int` | Internal presolve recovery offset before scaling. |
| <a name="fld-cp_objective.integerafteroffset"></a>`integerAfterOffset` | `IntInf.int` | Internal presolve recovery offset after scaling. |
| <a name="fld-cp_objective.integerscalingfactor"></a>`integerScalingFactor` | `IntInf.int` | Internal presolve integer scaling factor. |

### <a name="type-float_objective"></a>`float_objective`

```sml
type float_objective = {
  vars : var_id vector,
  coeffs : real vector,
  offset : real,
  maximize : bool
}
```

Linear floating-point objective over integer variables.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-float_objective.vars"></a>`vars` | `var_id vector` | Objective variable references. |
| <a name="fld-float_objective.coeffs"></a>`coeffs` | `real vector` | Finite floating-point objective coefficients. |
| <a name="fld-float_objective.offset"></a>`offset` | `real` | Additive constant objective offset. |
| <a name="fld-float_objective.maximize"></a>`maximize` | `bool` | `true` to maximize, `false` to minimize. |

### <a name="type-objective"></a>`objective`

```sml
datatype objective =
    NoObjective
  | IntObjective of cp_objective
  | FloatObjective of float_objective
```

Optimization objective attached to a [`CpModel.t`](#type-t).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noobjective"></a>`NoObjective` |  | Pure feasibility problem. |
| <a name="con-intobjective"></a>`IntObjective` | `cp_objective` | Exact integer linear objective. |
| <a name="con-floatobjective"></a>`FloatObjective` | `float_objective` | Floating-point linear objective. |

### <a name="type-var_selection"></a>`var_selection`

```sml
datatype var_selection =
    ChooseFirst
  | ChooseLowestMin
  | ChooseHighestMax
  | ChooseMinDomainSize
  | ChooseMaxDomainSize
```

Variable selection rule in `DecisionStrategyProto`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-choosefirst"></a>`ChooseFirst` |  | First unfixed variable in list order. |
| <a name="con-chooselowestmin"></a>`ChooseLowestMin` |  | Unfixed variable with smallest lower bound. |
| <a name="con-choosehighestmax"></a>`ChooseHighestMax` |  | Unfixed variable with largest upper bound. |
| <a name="con-choosemindomainsize"></a>`ChooseMinDomainSize` |  | Unfixed variable with smallest domain span. |
| <a name="con-choosemaxdomainsize"></a>`ChooseMaxDomainSize` |  | Unfixed variable with largest domain span. |

### <a name="type-domain_reduction"></a>`domain_reduction`

```sml
datatype domain_reduction =
    SelectMinValue
  | SelectMaxValue
  | SelectLowerHalf
  | SelectUpperHalf
  | SelectMedianValue
  | SelectRandomHalf
```

Domain reduction rule in `DecisionStrategyProto`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-selectminvalue"></a>`SelectMinValue` |  | Branch `x = min(x)` first. |
| <a name="con-selectmaxvalue"></a>`SelectMaxValue` |  | Branch `x = max(x)` first. |
| <a name="con-selectlowerhalf"></a>`SelectLowerHalf` |  | Branch `x <= floor((min + max) / 2)` first. |
| <a name="con-selectupperhalf"></a>`SelectUpperHalf` |  | Branch `x >= ceil((min + max) / 2)` first. |
| <a name="con-selectmedianvalue"></a>`SelectMedianValue` |  | Branch `x = median(x)` first. |
| <a name="con-selectrandomhalf"></a>`SelectRandomHalf` |  | Randomly choose lower or upper half split. |

### <a name="type-decision_strategy"></a>`decision_strategy`

```sml
type decision_strategy = {
  variables : var_id vector,
  exprs : linear_expr vector,
  varSelection : var_selection,
  domainReduction : domain_reduction
}
```

Explicit branching specification over variables or affine expressions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decision_strategy.variables"></a>`variables` | `var_id vector` | Variable list (empty when `exprs` is used). |
| <a name="fld-decision_strategy.exprs"></a>`exprs` | `linear_expr vector` | Affine expression list (empty when `variables` is used). |
| <a name="fld-decision_strategy.varselection"></a>`varSelection` | `var_selection` | Variable ordering heuristic. |
| <a name="fld-decision_strategy.domainreduction"></a>`domainReduction` | `domain_reduction` | Value or half-domain branching rule. |

### <a name="type-solution_hint"></a>`solution_hint`

```sml
type solution_hint = {
  vars : int vector,
  values : IntInf.int vector
}
```

Partial or complete variable value hint for search guidance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution_hint.vars"></a>`vars` | `int vector` | Distinct non-negative variable indices. |
| <a name="fld-solution_hint.values"></a>`values` | `IntInf.int vector` | Hinted exact integer values aligned with `vars`. |

### <a name="type-sparse_permutation"></a>`sparse_permutation`

```sml
type sparse_permutation = {
  support : int vector,
  cycleSizes : int vector
}
```

Variable permutation encoded as disjoint cycles (`SparsePermutationProto`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparse_permutation.support"></a>`support` | `int vector` | Concatenated cycle elements. |
| <a name="fld-sparse_permutation.cyclesizes"></a>`cycleSizes` | `int vector` | Lengths of each cycle in `support`. |

### <a name="type-dense_matrix"></a>`dense_matrix`

```sml
type dense_matrix = {
  numRows : int,
  numCols : int,
  entries : int vector
}
```

Flat row-major integer matrix (`DenseMatrixProto`) representing an orbitope.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dense_matrix.numrows"></a>`numRows` | `int` | Number of rows in the matrix. |
| <a name="fld-dense_matrix.numcols"></a>`numCols` | `int` | Number of columns in the matrix. |
| <a name="fld-dense_matrix.entries"></a>`entries` | `int vector` | Row-major entries of length `numRows * numCols`. |

### <a name="type-symmetry_info"></a>`symmetry_info`

```sml
type symmetry_info = {
  permutations : sparse_permutation vector,
  orbitopes : dense_matrix vector
}
```

Detected model symmetry generators and column-interchangeable orbitopes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symmetry_info.permutations"></a>`permutations` | `sparse_permutation vector` | Automorphism group generators. |
| <a name="fld-symmetry_info.orbitopes"></a>`orbitopes` | `dense_matrix vector` | Detected 0-1 orbitope matrices. |

### <a name="type-model_view"></a>`model_view`

```sml
type model_view = {
  name : string,
  variables : int_var vector,
  constraints : constraint_spec vector,
  objective : objective,
  searchStrategy : decision_strategy vector,
  solutionHint : solution_hint option,
  assumptions : lit vector,
  symmetry : symmetry_info option,
  limits : CpSatLimits.t
}
```

Immutable structural snapshot of a [`CpModel.t`](#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-model_view.name"></a>`name` | `string` | Model name. |
| <a name="fld-model_view.variables"></a>`variables` | `int_var vector` | Variables in 0-based index order. |
| <a name="fld-model_view.constraints"></a>`constraints` | `constraint_spec vector` | Constraints in 0-based index order. |
| <a name="fld-model_view.objective"></a>`objective` | `objective` | Attached objective or [`NoObjective`](#con-noobjective). |
| <a name="fld-model_view.searchstrategy"></a>`searchStrategy` | `decision_strategy vector` | Configured branching strategies. |
| <a name="fld-model_view.solutionhint"></a>`solutionHint` | `solution_hint option` | Optional partial solution hint. |
| <a name="fld-model_view.assumptions"></a>`assumptions` | `lit vector` | Unit assumption literals for core extraction. |
| <a name="fld-model_view.symmetry"></a>`symmetry` | `symmetry_info option` | Optional symmetry metadata. |
| <a name="fld-model_view.limits"></a>`limits` | `CpSatLimits.t` | Active resource bounds. |

### <a name="type-summary"></a>`summary`

```sml
type summary = {
  name : string,
  numVars : int,
  numBoolVars : int,
  numConstraints : int,
  hasObjective : bool,
  numAssumptions : int,
  numSearchStrategies : int
}
```

Compact structural summary of a [`CpModel.t`](#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summary.name"></a>`name` | `string` | Model name. |
| <a name="fld-summary.numvars"></a>`numVars` | `int` | Total number of variables. |
| <a name="fld-summary.numboolvars"></a>`numBoolVars` | `int` | Variables whose domain is a subset of `[0, 1]`. |
| <a name="fld-summary.numconstraints"></a>`numConstraints` | `int` | Total number of constraints. |
| <a name="fld-summary.hasobjective"></a>`hasObjective` | `bool` | `true` iff an objective is attached. |
| <a name="fld-summary.numassumptions"></a>`numAssumptions` | `int` | Number of assumption literals. |
| <a name="fld-summary.numsearchstrategies"></a>`numSearchStrategies` | `int` | Number of decision strategies. |

### <a name="type-t"></a>`t`

```sml
type t
```

Abstract 100% immutable CP-SAT model handle (zero mutable refs).

## Immutable Model Construction

### <a name="val-empty"></a>`empty`

```sml
val empty : unit -> t
```

`empty ()` creates an empty CP model with [`CpSatLimits.default`](../sig/CPSAT_LIMITS.md#val-default).

### <a name="val-withname"></a>`withName`

```sml
val withName : string * t -> t
```

`withName (name, m)` returns a copy of `m` with model name `name`.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : CpSatLimits.t * t -> t
```

`withLimits (lim, m)` validates `lim` and returns a copy of `m` enforcing `lim`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `lim` is invalid or exceeded by `m`.

### <a name="val-addvar"></a>`addVar`

```sml
val addVar : {name : string, domain : FdDomain.t} -> t -> int * t
```

`addVar {name, domain} m` appends an integer variable and returns `(varIdx, m')`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if variable or interval limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addvar.name"></a>`name` | `string` |  |
| <a name="fld-addvar.domain"></a>`domain` | `FdDomain.t` |  |

### <a name="val-addintvar"></a>`addIntVar`

```sml
val addIntVar : {name : string, min : IntInf.int, max : IntInf.int} -> t -> int * t
```

`addIntVar {name, min, max} m` appends a variable with closed interval domain `[min, max]`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxVars` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addintvar.name"></a>`name` | `string` |  |
| <a name="fld-addintvar.min"></a>`min` | `IntInf.int` |  |
| <a name="fld-addintvar.max"></a>`max` | `IntInf.int` |  |

### <a name="val-addboolvar"></a>`addBoolVar`

```sml
val addBoolVar : string -> t -> int * t
```

`addBoolVar name m` appends a Boolean variable with domain `[0, 1]` and returns `(varIdx, m')`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxVars` is exceeded.

### <a name="val-addconstant"></a>`addConstant`

```sml
val addConstant : IntInf.int -> t -> int * t
```

`addConstant c m` appends a fixed constant variable with singleton domain `{c}`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxVars` is exceeded.

### <a name="val-setvardomain"></a>`setVarDomain`

```sml
val setVarDomain : int * FdDomain.t -> t -> t
```

`setVarDomain (v, dom) m` replaces variable `v`'s domain with `dom`, returning a new model.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`InvalidVar` or `LimitExceeded`).

### <a name="val-addconstraint"></a>`addConstraint`

```sml
val addConstraint : constraint_spec -> t -> int * t
```

`addConstraint spec m` appends constraint `spec` and returns `(conIdx, m')`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

### <a name="val-addconstraintwith"></a>`addConstraintWith`

```sml
val addConstraintWith : {
  name : string,
  enforcementLiterals : lit list,
  kind : constraint_kind
} -> t -> int * t
```

`addConstraintWith {name, enforcementLiterals, kind} m` appends a named possibly enforced constraint.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addconstraintwith.name"></a>`name` | `string` |  |
| <a name="fld-addconstraintwith.enforcementliterals"></a>`enforcementLiterals` | `lit list` |  |
| <a name="fld-addconstraintwith.kind"></a>`kind` | `constraint_kind` |  |

### <a name="val-addboolor"></a>`addBoolOr`

```sml
val addBoolOr : lit list -> t -> int * t
```

`addBoolOr lits m` appends an unenforced [`BoolOr`](#con-boolor) constraint over `lits`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

### <a name="val-addbooland"></a>`addBoolAnd`

```sml
val addBoolAnd : lit list -> t -> int * t
```

`addBoolAnd lits m` appends an unenforced [`BoolAnd`](#con-booland) constraint over `lits`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

### <a name="val-addatmostone"></a>`addAtMostOne`

```sml
val addAtMostOne : lit list -> t -> int * t
```

`addAtMostOne lits m` appends an unenforced [`AtMostOne`](#con-atmostone) constraint over `lits`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

### <a name="val-addexactlyone"></a>`addExactlyOne`

```sml
val addExactlyOne : lit list -> t -> int * t
```

`addExactlyOne lits m` appends an unenforced [`ExactlyOne`](#con-exactlyone) constraint over `lits`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

### <a name="val-addboolxor"></a>`addBoolXor`

```sml
val addBoolXor : lit list -> t -> int * t
```

`addBoolXor lits m` appends an unenforced [`BoolXor`](#con-boolxor) constraint over `lits`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

### <a name="val-addlinear"></a>`addLinear`

```sml
val addLinear : {vars : var_id list, coeffs : IntInf.int list, domain : FdDomain.t} -> t -> int * t
```

`addLinear {vars, coeffs, domain} m` appends an unenforced [`Linear`](#con-linear) constraint.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addlinear.vars"></a>`vars` | `var_id list` |  |
| <a name="fld-addlinear.coeffs"></a>`coeffs` | `IntInf.int list` |  |
| <a name="fld-addlinear.domain"></a>`domain` | `FdDomain.t` |  |

### <a name="val-addlinearexpr"></a>`addLinearExpr`

```sml
val addLinearExpr : linear_expr * FdDomain.t -> t -> int * t
```

`addLinearExpr (expr, dom) m` appends `expr in dom` by shifting `dom` by `~ (#offset expr)`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

### <a name="val-addintprod"></a>`addIntProd`

```sml
val addIntProd : linear_arg -> t -> int * t
```

`addIntProd arg m` appends an unenforced [`IntProd`](#con-intprod) constraint.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

### <a name="val-addintdiv"></a>`addIntDiv`

```sml
val addIntDiv : linear_arg -> t -> int * t
```

`addIntDiv arg m` appends an unenforced [`IntDiv`](#con-intdiv) constraint.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

### <a name="val-addintmod"></a>`addIntMod`

```sml
val addIntMod : linear_arg -> t -> int * t
```

`addIntMod arg m` appends an unenforced [`IntMod`](#con-intmod) constraint.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

### <a name="val-addlinmax"></a>`addLinMax`

```sml
val addLinMax : linear_arg -> t -> int * t
```

`addLinMax arg m` appends an unenforced [`LinMax`](#con-linmax) constraint.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

### <a name="val-addinterval"></a>`addInterval`

```sml
val addInterval : {
  name : string,
  enforcementLiterals : lit list,
  start : linear_expr,
  size : linear_expr,
  endExpr : linear_expr
} -> t -> interval_id * t
```

`addInterval spec m` appends an [`Interval`](#con-interval) constraint and returns `(intervalId, m')`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if `maxConstraints` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addinterval.name"></a>`name` | `string` |  |
| <a name="fld-addinterval.enforcementliterals"></a>`enforcementLiterals` | `lit list` |  |
| <a name="fld-addinterval.start"></a>`start` | `linear_expr` |  |
| <a name="fld-addinterval.size"></a>`size` | `linear_expr` |  |
| <a name="fld-addinterval.endexpr"></a>`endExpr` | `linear_expr` |  |

## Objective, Strategy, Hint, and Assumption Setters

### <a name="val-minimize"></a>`minimize`

```sml
val minimize : (IntInf.int * var_id) list * real -> t -> t
```

`minimize (terms, offset) m` sets an exact integer minimization objective `sum c_i * v_i + offset`.

### <a name="val-maximize"></a>`maximize`

```sml
val maximize : (IntInf.int * var_id) list * real -> t -> t
```

`maximize (terms, offset) m` sets an exact integer maximization objective via `scalingFactor = ~1.0`.

### <a name="val-setintobjective"></a>`setIntObjective`

```sml
val setIntObjective : cp_objective -> t -> t
```

`setIntObjective obj m` attaches exact integer objective `obj` to `m`.

### <a name="val-setfloatobjective"></a>`setFloatObjective`

```sml
val setFloatObjective : float_objective -> t -> t
```

`setFloatObjective obj m` attaches floating-point objective `obj` to `m`.

### <a name="val-clearobjective"></a>`clearObjective`

```sml
val clearObjective : t -> t
```

`clearObjective m` removes any attached objective, turning `m` into a feasibility model.

### <a name="val-adddecisionstrategy"></a>`addDecisionStrategy`

```sml
val addDecisionStrategy : decision_strategy -> t -> t
```

`addDecisionStrategy ds m` appends decision strategy `ds` to `m`.

### <a name="val-setsolutionhint"></a>`setSolutionHint`

```sml
val setSolutionHint : (int * IntInf.int) list -> t -> t
```

`setSolutionHint pairs m` attaches a partial variable assignment hint `(varIdx, value)`.

### <a name="val-clearsolutionhint"></a>`clearSolutionHint`

```sml
val clearSolutionHint : t -> t
```

`clearSolutionHint m` removes any attached solution hint from `m`.

### <a name="val-setassumptions"></a>`setAssumptions`

```sml
val setAssumptions : lit list -> t -> t
```

`setAssumptions lits m` replaces the assumption literal list of `m`.

### <a name="val-setsymmetry"></a>`setSymmetry`

```sml
val setSymmetry : symmetry_info option -> t -> t
```

`setSymmetry symOpt m` attaches or clears optional symmetry metadata on `m`.

## Inspection and Reconstruction

### <a name="val-fromview"></a>`fromView`

```sml
val fromView : model_view -> t
```

`fromView view` validates limits in `view` and constructs an immutable [`CpModel.t`](#type-t).

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../sig/CPSAT_ERROR.md#con-limitexceeded) if limits in `view` are invalid or exceeded.

### <a name="val-numvars"></a>`numVars`

```sml
val numVars : t -> int
```

`numVars m` returns the number of integer variables in `m`.

### <a name="val-numconstraints"></a>`numConstraints`

```sml
val numConstraints : t -> int
```

`numConstraints m` returns the number of constraints in `m`.

### <a name="val-vardomain"></a>`varDomain`

```sml
val varDomain : t * int -> FdDomain.t
```

`varDomain (m, v)` returns the FdDomain.t of variable `v`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.InvalidVar`](../sig/CPSAT_ERROR.md#con-invalidvar) if `v` is out of range.

### <a name="val-summary"></a>`summary`

```sml
val summary : t -> summary
```

`summary m` returns compact counts and metadata for `m`.

### <a name="val-inspect"></a>`inspect`

```sml
val inspect : t -> model_view
```

`inspect m` returns a complete immutable [`model_view`](#type-model_view) snapshot of `m`.

## See also

[`CPSAT_ERROR`](../sig/CPSAT_ERROR.md), [`CPSAT_LIMITS`](../sig/CPSAT_LIMITS.md), [`CP_MODEL_CHECKER`](../sig/CP_MODEL_CHECKER.md), [`CP_SOLVER`](../sig/CP_SOLVER.md)

---

<sub>Generated by runedoc from lib/math/cpsat/cp\_model\_sig.sml; do not edit.</sub>
