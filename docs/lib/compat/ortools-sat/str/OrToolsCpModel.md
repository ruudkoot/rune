# structure OrToolsCpModel

[Google OR-Tools CP-SAT and BOP Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **OrToolsCpModel**

|  |  |
| --- | --- |
| Signature | [`ORTOOLS_CP_MODEL`](../sig/ORTOOLS_CP_MODEL.md) |
| Status | required |
| Members | 55 |
| Tests | not listed |
| Source | [lib/compat/ortools/sat/ortools\_cp\_model.sml](../../../../../lib/compat/ortools/sat/ortools_cp_model.sml) |

## Synopsis

```sml
structure OrToolsCpModel :> ORTOOLS_CP_MODEL
```

Shallow vendor-isolated Google OR-Tools v10.0 `CpModelBuilder` facade.

## Members

What each means is on [`ORTOOLS_CP_MODEL`](../sig/ORTOOLS_CP_MODEL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bool_var`](../sig/ORTOOLS_CP_MODEL.md#type-bool_var) | `int` |
| type | [`constraint_ref`](../sig/ORTOOLS_CP_MODEL.md#type-constraint_ref) | `int` |
| type | [`int_var`](../sig/ORTOOLS_CP_MODEL.md#type-int_var) | `int` |
| type | [`interval_var`](../sig/ORTOOLS_CP_MODEL.md#type-interval_var) | `int` |
| type | [`linear_expr`](../sig/ORTOOLS_CP_MODEL.md#type-linear_expr) | `{coeffs : IntInf.int vector, offset : IntInf.int, vars : int vector}` |
| type | [`t`](../sig/ORTOOLS_CP_MODEL.md#type-t) | *a type of its own* |
| val | [`addAllDifferent`](../sig/ORTOOLS_CP_MODEL.md#val-addalldifferent) | `linear_expr list -> t -> int * t` |
| val | [`addAllowedAssignments`](../sig/ORTOOLS_CP_MODEL.md#val-addallowedassignments) | `{exprs : linear_expr list, tuples : IntInf.int list list} -> t -> int * t` |
| val | [`addAssumptions`](../sig/ORTOOLS_CP_MODEL.md#val-addassumptions) | `int list -> t -> t` |
| val | [`addAtMostOne`](../sig/ORTOOLS_CP_MODEL.md#val-addatmostone) | `int list -> t -> int * t` |
| val | [`addAutomaton`](../sig/ORTOOLS_CP_MODEL.md#val-addautomaton) | `{exprs : linear_expr list, finalStates : IntInf.int list, startingState : IntInf.int, transitions : (IntInf.int * IntInf.int * IntInf.int) list} -> t -> int * t` |
| val | [`addBoolAnd`](../sig/ORTOOLS_CP_MODEL.md#val-addbooland) | `int list -> t -> int * t` |
| val | [`addBoolOr`](../sig/ORTOOLS_CP_MODEL.md#val-addboolor) | `int list -> t -> int * t` |
| val | [`addBoolXor`](../sig/ORTOOLS_CP_MODEL.md#val-addboolxor) | `int list -> t -> int * t` |
| val | [`addCircuit`](../sig/ORTOOLS_CP_MODEL.md#val-addcircuit) | `(int * int * int) list -> t -> int * t` |
| val | [`addCumulative`](../sig/ORTOOLS_CP_MODEL.md#val-addcumulative) | `{capacity : linear_expr, demands : linear_expr list, intervals : int list} -> t -> int * t` |
| val | [`addDecisionStrategy`](../sig/ORTOOLS_CP_MODEL.md#val-adddecisionstrategy) | `{domainReduction : CpModel.domain_reduction, varSelection : CpModel.var_selection, variables : int list} -> t -> t` |
| val | [`addDivisionEquality`](../sig/ORTOOLS_CP_MODEL.md#val-adddivisionequality) | `{denominator : linear_expr, numerator : linear_expr, target : linear_expr} -> t -> int * t` |
| val | [`addElement`](../sig/ORTOOLS_CP_MODEL.md#val-addelement) | `{exprs : linear_expr list, index : linear_expr, target : linear_expr} -> t -> int * t` |
| val | [`addExactlyOne`](../sig/ORTOOLS_CP_MODEL.md#val-addexactlyone) | `int list -> t -> int * t` |
| val | [`addExpr`](../sig/ORTOOLS_CP_MODEL.md#val-addexpr) | `linear_expr * linear_expr -> linear_expr` |
| val | [`addForbiddenAssignments`](../sig/ORTOOLS_CP_MODEL.md#val-addforbiddenassignments) | `{exprs : linear_expr list, tuples : IntInf.int list list} -> t -> int * t` |
| val | [`addHint`](../sig/ORTOOLS_CP_MODEL.md#val-addhint) | `int * IntInf.int -> t -> t` |
| val | [`addInverse`](../sig/ORTOOLS_CP_MODEL.md#val-addinverse) | `{direct : linear_expr list, inverse : linear_expr list} -> t -> int * t` |
| val | [`addLinearConstraint`](../sig/ORTOOLS_CP_MODEL.md#val-addlinearconstraint) | `{expr : linear_expr, lb : IntInf.int, ub : IntInf.int} -> t -> int * t` |
| val | [`addLinearConstraintInDomain`](../sig/ORTOOLS_CP_MODEL.md#val-addlinearconstraintindomain) | `{domain : FdDomain.t, expr : linear_expr} -> t -> int * t` |
| val | [`addMaxEquality`](../sig/ORTOOLS_CP_MODEL.md#val-addmaxequality) | `{exprs : linear_expr list, target : linear_expr} -> t -> int * t` |
| val | [`addMinEquality`](../sig/ORTOOLS_CP_MODEL.md#val-addminequality) | `{exprs : linear_expr list, target : linear_expr} -> t -> int * t` |
| val | [`addModuloEquality`](../sig/ORTOOLS_CP_MODEL.md#val-addmoduloequality) | `{dividend : linear_expr, modulus : linear_expr, target : linear_expr} -> t -> int * t` |
| val | [`addMultipleCircuit`](../sig/ORTOOLS_CP_MODEL.md#val-addmultiplecircuit) | `{arcs : (int * int * int) list, dimensions : linear_expr list list} -> t -> int * t` |
| val | [`addMultiplicationEquality`](../sig/ORTOOLS_CP_MODEL.md#val-addmultiplicationequality) | `{exprs : linear_expr list, target : linear_expr} -> t -> int * t` |
| val | [`addNoOverlap`](../sig/ORTOOLS_CP_MODEL.md#val-addnooverlap) | `int list -> t -> int * t` |
| val | [`addNoOverlap2D`](../sig/ORTOOLS_CP_MODEL.md#val-addnooverlap2d) | `(int * int) list -> t -> int * t` |
| val | [`addReservoirConstraint`](../sig/ORTOOLS_CP_MODEL.md#val-addreservoirconstraint) | `{activeLiterals : int list, levelChanges : linear_expr list, maxLevel : IntInf.int, minLevel : IntInf.int, times : linear_expr list} -> t -> int * t` |
| val | [`affineExpr`](../sig/ORTOOLS_CP_MODEL.md#val-affineexpr) | `IntInf.int * int * IntInf.int -> linear_expr` |
| val | [`constExpr`](../sig/ORTOOLS_CP_MODEL.md#val-constexpr) | `IntInf.int -> linear_expr` |
| val | [`fromCpModel`](../sig/ORTOOLS_CP_MODEL.md#val-fromcpmodel) | `CpModel.t -> t` |
| val | [`linearExpr`](../sig/ORTOOLS_CP_MODEL.md#val-linearexpr) | `(IntInf.int * int) list * IntInf.int -> linear_expr` |
| val | [`maximize`](../sig/ORTOOLS_CP_MODEL.md#val-maximize) | `linear_expr -> t -> t` |
| val | [`minimize`](../sig/ORTOOLS_CP_MODEL.md#val-minimize) | `linear_expr -> t -> t` |
| val | [`negExpr`](../sig/ORTOOLS_CP_MODEL.md#val-negexpr) | `linear_expr -> linear_expr` |
| val | [`newBoolVar`](../sig/ORTOOLS_CP_MODEL.md#val-newboolvar) | `string -> t -> int * t` |
| val | [`newConstant`](../sig/ORTOOLS_CP_MODEL.md#val-newconstant) | `IntInf.int -> t -> int * t` |
| val | [`newIntVar`](../sig/ORTOOLS_CP_MODEL.md#val-newintvar) | `{lb : IntInf.int, name : string, ub : IntInf.int} -> t -> int * t` |
| val | [`newIntVarFromDomain`](../sig/ORTOOLS_CP_MODEL.md#val-newintvarfromdomain) | `{domain : FdDomain.t, name : string} -> t -> int * t` |
| val | [`newIntervalVar`](../sig/ORTOOLS_CP_MODEL.md#val-newintervalvar) | `{endExpr : linear_expr, name : string, size : linear_expr, start : linear_expr} -> t -> int * t` |
| val | [`newModel`](../sig/ORTOOLS_CP_MODEL.md#val-newmodel) | `unit -> t` |
| val | [`newOptionalIntervalVar`](../sig/ORTOOLS_CP_MODEL.md#val-newoptionalintervalvar) | `{endExpr : linear_expr, isPresent : int, name : string, size : linear_expr, start : linear_expr} -> t -> int * t` |
| val | [`notBool`](../sig/ORTOOLS_CP_MODEL.md#val-notbool) | `int -> int` |
| val | [`onlyEnforceIf`](../sig/ORTOOLS_CP_MODEL.md#val-onlyenforceif) | `int * int list -> t -> t` |
| val | [`scaleExpr`](../sig/ORTOOLS_CP_MODEL.md#val-scaleexpr) | `IntInf.int * linear_expr -> linear_expr` |
| val | [`termExpr`](../sig/ORTOOLS_CP_MODEL.md#val-termexpr) | `IntInf.int * int -> linear_expr` |
| val | [`toCpModel`](../sig/ORTOOLS_CP_MODEL.md#val-tocpmodel) | `t -> CpModel.t` |
| val | [`varExpr`](../sig/ORTOOLS_CP_MODEL.md#val-varexpr) | `int -> linear_expr` |
| val | [`withName`](../sig/ORTOOLS_CP_MODEL.md#val-withname) | `string * t -> t` |

---

<sub>Generated by runedoc from lib/compat/ortools/sat/ortools\_cp\_model.sml; do not edit.</sub>
