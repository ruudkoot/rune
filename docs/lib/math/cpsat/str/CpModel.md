# structure CpModel

[Constraint Programming SAT Solver](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **CpModel**

|  |  |
| --- | --- |
| Signature | [`CP_MODEL`](../sig/CP_MODEL.md) |
| Status | required |
| Members | 81 |
| Tests | not listed |
| Source | [lib/math/cpsat/cp\_model.sml](../../../../../lib/math/cpsat/cp_model.sml) |

## Synopsis

```sml
structure CpModel :> CP_MODEL
```

Immutable arbitrary-precision CP-SAT model builder ([`CpModel.t`](../sig/CP_MODEL.md#type-t)).

## Members

What each means is on [`CP_MODEL`](../sig/CP_MODEL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`automaton_con`](../sig/CP_MODEL.md#type-automaton_con) | `{exprs : linear_expr vector, finalStates : IntInf.int vector, startingState : IntInf.int, transitionHead : IntInf.int vector, transitionLabel : IntInf.int vector, transitionTail : IntInf.int vector}` |
| type | [`circuit_con`](../sig/CP_MODEL.md#type-circuit_con) | `{heads : int vector, literals : int vector, tails : int vector}` |
| datatype | [`constraint_kind`](../sig/CP_MODEL.md#type-constraint_kind) | `BoolOr` &#124; `BoolAnd` &#124; `AtMostOne` &#124; `ExactlyOne` &#124; `BoolXor` &#124; `IntDiv` &#124; `IntMod` &#124; `IntProd` &#124; `LinMax` &#124; `Linear` &#124; `AllDiff` &#124; `Element` &#124; `Circuit` &#124; `Routes` &#124; `Table` &#124; `Automaton` &#124; `Inverse` &#124; `Reservoir` &#124; `Interval` &#124; `NoOverlap` &#124; `NoOverlap2D` &#124; `Cumulative` &#124; `Dummy` |
| type | [`constraint_spec`](../sig/CP_MODEL.md#type-constraint_spec) | `{enforcementLiterals : int vector, kind : constraint_kind, name : string}` |
| type | [`cp_objective`](../sig/CP_MODEL.md#type-cp_objective) | `{coeffs : IntInf.int vector, domain : FdDomain.t option, integerAfterOffset : IntInf.int, integerBeforeOffset : IntInf.int, integerScalingFactor : IntInf.int, offset : real, scalingFactor : real, vars : int vector}` |
| type | [`cumulative_con`](../sig/CP_MODEL.md#type-cumulative_con) | `{capacity : linear_expr, demands : linear_expr vector, intervals : int vector}` |
| type | [`decision_strategy`](../sig/CP_MODEL.md#type-decision_strategy) | `{domainReduction : domain_reduction, exprs : linear_expr vector, varSelection : var_selection, variables : int vector}` |
| type | [`dense_matrix`](../sig/CP_MODEL.md#type-dense_matrix) | `{entries : int vector, numCols : int, numRows : int}` |
| datatype | [`domain_reduction`](../sig/CP_MODEL.md#type-domain_reduction) | `SelectMinValue` &#124; `SelectMaxValue` &#124; `SelectLowerHalf` &#124; `SelectUpperHalf` &#124; `SelectMedianValue` &#124; `SelectRandomHalf` |
| type | [`element_con`](../sig/CP_MODEL.md#type-element_con) | `{exprs : linear_expr vector, index : linear_expr, target : linear_expr}` |
| type | [`float_objective`](../sig/CP_MODEL.md#type-float_objective) | `{coeffs : real vector, maximize : bool, offset : real, vars : int vector}` |
| type | [`int_var`](../sig/CP_MODEL.md#type-int_var) | `{domain : FdDomain.t, name : string}` |
| type | [`interval_con`](../sig/CP_MODEL.md#type-interval_con) | `{endExpr : linear_expr, size : linear_expr, start : linear_expr}` |
| type | [`interval_id`](../sig/CP_MODEL.md#type-interval_id) | `int` |
| type | [`inverse_con`](../sig/CP_MODEL.md#type-inverse_con) | `{direct : linear_expr vector, inverse : linear_expr vector}` |
| type | [`linear_arg`](../sig/CP_MODEL.md#type-linear_arg) | `{exprs : linear_expr vector, target : linear_expr}` |
| type | [`linear_con`](../sig/CP_MODEL.md#type-linear_con) | `{coeffs : IntInf.int vector, domain : FdDomain.t, vars : int vector}` |
| type | [`linear_expr`](../sig/CP_MODEL.md#type-linear_expr) | `{coeffs : IntInf.int vector, offset : IntInf.int, vars : int vector}` |
| type | [`lit`](../sig/CP_MODEL.md#type-lit) | `int` |
| type | [`model_view`](../sig/CP_MODEL.md#type-model_view) | `{assumptions : int vector, constraints : constraint_spec vector, limits : {maxBoolLiterals : int, maxBranches : int, maxBytes : IntInf.int, maxConflicts : int, maxConstraints : int, maxDomainIntervals : int, maxLpSolves : int, maxPresolvePasses : int, maxVars : int}, name : string, objective : objective, searchStrategy : decision_strategy vector, solutionHint : solution_hint option, symmetry : symmetry_info option, variables : int_var vector}` |
| type | [`no_overlap_2d_con`](../sig/CP_MODEL.md#type-no_overlap_2d_con) | `{xIntervals : int vector, yIntervals : int vector}` |
| datatype | [`objective`](../sig/CP_MODEL.md#type-objective) | `NoObjective` &#124; `IntObjective` &#124; `FloatObjective` |
| type | [`reservoir_con`](../sig/CP_MODEL.md#type-reservoir_con) | `{activeLiterals : int vector, levelChanges : linear_expr vector, maxLevel : IntInf.int, minLevel : IntInf.int, timeExprs : linear_expr vector}` |
| type | [`routes_con`](../sig/CP_MODEL.md#type-routes_con) | `{dimensions : linear_expr vector vector, heads : int vector, literals : int vector, tails : int vector}` |
| type | [`solution_hint`](../sig/CP_MODEL.md#type-solution_hint) | `{values : IntInf.int vector, vars : int vector}` |
| type | [`sparse_permutation`](../sig/CP_MODEL.md#type-sparse_permutation) | `{cycleSizes : int vector, support : int vector}` |
| type | [`summary`](../sig/CP_MODEL.md#type-summary) | `{hasObjective : bool, name : string, numAssumptions : int, numBoolVars : int, numConstraints : int, numSearchStrategies : int, numVars : int}` |
| type | [`symmetry_info`](../sig/CP_MODEL.md#type-symmetry_info) | `{orbitopes : dense_matrix vector, permutations : sparse_permutation vector}` |
| type | [`t`](../sig/CP_MODEL.md#type-t) | *a type of its own* |
| type | [`table_con`](../sig/CP_MODEL.md#type-table_con) | `{exprs : linear_expr vector, negated : bool, values : IntInf.int vector}` |
| type | [`var_id`](../sig/CP_MODEL.md#type-var_id) | `int` |
| datatype | [`var_selection`](../sig/CP_MODEL.md#type-var_selection) | `ChooseFirst` &#124; `ChooseLowestMin` &#124; `ChooseHighestMax` &#124; `ChooseMinDomainSize` &#124; `ChooseMaxDomainSize` |
| val | [`addAtMostOne`](../sig/CP_MODEL.md#val-addatmostone) | `int list -> t -> int * t` |
| val | [`addBoolAnd`](../sig/CP_MODEL.md#val-addbooland) | `int list -> t -> int * t` |
| val | [`addBoolOr`](../sig/CP_MODEL.md#val-addboolor) | `int list -> t -> int * t` |
| val | [`addBoolVar`](../sig/CP_MODEL.md#val-addboolvar) | `string -> t -> int * t` |
| val | [`addBoolXor`](../sig/CP_MODEL.md#val-addboolxor) | `int list -> t -> int * t` |
| val | [`addConstant`](../sig/CP_MODEL.md#val-addconstant) | `IntInf.int -> t -> int * t` |
| val | [`addConstraint`](../sig/CP_MODEL.md#val-addconstraint) | `constraint_spec -> t -> int * t` |
| val | [`addConstraintWith`](../sig/CP_MODEL.md#val-addconstraintwith) | `{enforcementLiterals : int list, kind : constraint_kind, name : string} -> t -> int * t` |
| val | [`addDecisionStrategy`](../sig/CP_MODEL.md#val-adddecisionstrategy) | `decision_strategy -> t -> t` |
| val | [`addExactlyOne`](../sig/CP_MODEL.md#val-addexactlyone) | `int list -> t -> int * t` |
| val | [`addExpr`](../sig/CP_MODEL.md#val-addexpr) | `linear_expr * linear_expr -> linear_expr` |
| val | [`addIntDiv`](../sig/CP_MODEL.md#val-addintdiv) | `linear_arg -> t -> int * t` |
| val | [`addIntMod`](../sig/CP_MODEL.md#val-addintmod) | `linear_arg -> t -> int * t` |
| val | [`addIntProd`](../sig/CP_MODEL.md#val-addintprod) | `linear_arg -> t -> int * t` |
| val | [`addIntVar`](../sig/CP_MODEL.md#val-addintvar) | `{max : IntInf.int, min : IntInf.int, name : string} -> t -> int * t` |
| val | [`addInterval`](../sig/CP_MODEL.md#val-addinterval) | `{endExpr : linear_expr, enforcementLiterals : int list, name : string, size : linear_expr, start : linear_expr} -> t -> int * t` |
| val | [`addLinMax`](../sig/CP_MODEL.md#val-addlinmax) | `linear_arg -> t -> int * t` |
| val | [`addLinear`](../sig/CP_MODEL.md#val-addlinear) | `{coeffs : IntInf.int list, domain : FdDomain.t, vars : int list} -> t -> int * t` |
| val | [`addLinearExpr`](../sig/CP_MODEL.md#val-addlinearexpr) | `linear_expr * FdDomain.t -> t -> int * t` |
| val | [`addVar`](../sig/CP_MODEL.md#val-addvar) | `int_var -> t -> int * t` |
| val | [`affineExpr`](../sig/CP_MODEL.md#val-affineexpr) | `IntInf.int * int * IntInf.int -> linear_expr` |
| val | [`clearObjective`](../sig/CP_MODEL.md#val-clearobjective) | `t -> t` |
| val | [`clearSolutionHint`](../sig/CP_MODEL.md#val-clearsolutionhint) | `t -> t` |
| val | [`constExpr`](../sig/CP_MODEL.md#val-constexpr) | `IntInf.int -> linear_expr` |
| val | [`empty`](../sig/CP_MODEL.md#val-empty) | `unit -> t` |
| val | [`fromView`](../sig/CP_MODEL.md#val-fromview) | `model_view -> t` |
| val | [`inspect`](../sig/CP_MODEL.md#val-inspect) | `t -> model_view` |
| val | [`linearExpr`](../sig/CP_MODEL.md#val-linearexpr) | `(IntInf.int * int) list * IntInf.int -> linear_expr` |
| val | [`litIsPositive`](../sig/CP_MODEL.md#val-litispositive) | `int -> bool` |
| val | [`litVar`](../sig/CP_MODEL.md#val-litvar) | `int -> int` |
| val | [`maximize`](../sig/CP_MODEL.md#val-maximize) | `(IntInf.int * int) list * real -> t -> t` |
| val | [`minimize`](../sig/CP_MODEL.md#val-minimize) | `(IntInf.int * int) list * real -> t -> t` |
| val | [`negExpr`](../sig/CP_MODEL.md#val-negexpr) | `linear_expr -> linear_expr` |
| val | [`notLit`](../sig/CP_MODEL.md#val-notlit) | `int -> int` |
| val | [`numConstraints`](../sig/CP_MODEL.md#val-numconstraints) | `t -> int` |
| val | [`numVars`](../sig/CP_MODEL.md#val-numvars) | `t -> int` |
| val | [`scaleExpr`](../sig/CP_MODEL.md#val-scaleexpr) | `IntInf.int * linear_expr -> linear_expr` |
| val | [`setAssumptions`](../sig/CP_MODEL.md#val-setassumptions) | `int list -> t -> t` |
| val | [`setFloatObjective`](../sig/CP_MODEL.md#val-setfloatobjective) | `float_objective -> t -> t` |
| val | [`setIntObjective`](../sig/CP_MODEL.md#val-setintobjective) | `cp_objective -> t -> t` |
| val | [`setSolutionHint`](../sig/CP_MODEL.md#val-setsolutionhint) | `(int * IntInf.int) list -> t -> t` |
| val | [`setSymmetry`](../sig/CP_MODEL.md#val-setsymmetry) | `symmetry_info option -> t -> t` |
| val | [`setVarDomain`](../sig/CP_MODEL.md#val-setvardomain) | `int * FdDomain.t -> t -> t` |
| val | [`summary`](../sig/CP_MODEL.md#val-summary) | `t -> summary` |
| val | [`termExpr`](../sig/CP_MODEL.md#val-termexpr) | `IntInf.int * int -> linear_expr` |
| val | [`varDomain`](../sig/CP_MODEL.md#val-vardomain) | `t * int -> FdDomain.t` |
| val | [`varExpr`](../sig/CP_MODEL.md#val-varexpr) | `int -> linear_expr` |
| val | [`withLimits`](../sig/CP_MODEL.md#val-withlimits) | `{maxBoolLiterals : int, maxBranches : int, maxBytes : IntInf.int, maxConflicts : int, maxConstraints : int, maxDomainIntervals : int, maxLpSolves : int, maxPresolvePasses : int, maxVars : int} * t -> t` |
| val | [`withName`](../sig/CP_MODEL.md#val-withname) | `string * t -> t` |

---

<sub>Generated by runedoc from lib/math/cpsat/cp\_model.sml; do not edit.</sub>
