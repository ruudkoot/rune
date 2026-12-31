# structure OrTools.CpModel

[Google OR-Tools Compatibility](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **OrTools.CpModel**

|  |  |
| --- | --- |
| Signatures | none: [`ORTOOLS`](../sig/ORTOOLS.md) specifies it inside [`OrTools`](../str/OrTools.md) |
| Status | required |
| Members | 55 |
| Tests | not listed |
| Source | [lib/compat/ortools/ortools.sml](../../../../../lib/compat/ortools/ortools.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | `bool_var` | `int` |
| type | `constraint_ref` | `int` |
| type | `int_var` | `int` |
| type | `interval_var` | `int` |
| type | `linear_expr` | `{coeffs : IntInf.int vector, offset : IntInf.int, vars : int vector}` |
| type | `t` | *a type of its own* |
| val | `addAllDifferent` | `linear_expr list -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addAllowedAssignments` | `{exprs : linear_expr list, tuples : IntInf.int list list} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addAssumptions` | `int list -> OrToolsCpModel.t -> OrToolsCpModel.t` |
| val | `addAtMostOne` | `int list -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addAutomaton` | `{exprs : linear_expr list, finalStates : IntInf.int list, startingState : IntInf.int, transitions : (IntInf.int * IntInf.int * IntInf.int) list} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addBoolAnd` | `int list -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addBoolOr` | `int list -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addBoolXor` | `int list -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addCircuit` | `(int * int * int) list -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addCumulative` | `{capacity : linear_expr, demands : linear_expr list, intervals : int list} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addDecisionStrategy` | `{domainReduction : CpModel.domain_reduction, varSelection : CpModel.var_selection, variables : int list} -> OrToolsCpModel.t -> OrToolsCpModel.t` |
| val | `addDivisionEquality` | `{denominator : linear_expr, numerator : linear_expr, target : linear_expr} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addElement` | `{exprs : linear_expr list, index : linear_expr, target : linear_expr} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addExactlyOne` | `int list -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addExpr` | `linear_expr * linear_expr -> linear_expr` |
| val | `addForbiddenAssignments` | `{exprs : linear_expr list, tuples : IntInf.int list list} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addHint` | `int * IntInf.int -> OrToolsCpModel.t -> OrToolsCpModel.t` |
| val | `addInverse` | `{direct : linear_expr list, inverse : linear_expr list} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addLinearConstraint` | `{expr : linear_expr, lb : IntInf.int, ub : IntInf.int} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addLinearConstraintInDomain` | `{domain : FdDomain.t, expr : linear_expr} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addMaxEquality` | `{exprs : linear_expr list, target : linear_expr} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addMinEquality` | `{exprs : linear_expr list, target : linear_expr} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addModuloEquality` | `{dividend : linear_expr, modulus : linear_expr, target : linear_expr} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addMultipleCircuit` | `{arcs : (int * int * int) list, dimensions : linear_expr list list} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addMultiplicationEquality` | `{exprs : linear_expr list, target : linear_expr} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addNoOverlap` | `int list -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addNoOverlap2D` | `(int * int) list -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `addReservoirConstraint` | `{activeLiterals : int list, levelChanges : linear_expr list, maxLevel : IntInf.int, minLevel : IntInf.int, times : linear_expr list} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `affineExpr` | `IntInf.int * int * IntInf.int -> linear_expr` |
| val | `constExpr` | `IntInf.int -> linear_expr` |
| val | `fromCpModel` | `CpModel.t -> OrToolsCpModel.t` |
| val | `linearExpr` | `(IntInf.int * int) list * IntInf.int -> linear_expr` |
| val | `maximize` | `linear_expr -> OrToolsCpModel.t -> OrToolsCpModel.t` |
| val | `minimize` | `linear_expr -> OrToolsCpModel.t -> OrToolsCpModel.t` |
| val | `negExpr` | `linear_expr -> linear_expr` |
| val | `newBoolVar` | `string -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `newConstant` | `IntInf.int -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `newIntVar` | `{lb : IntInf.int, name : string, ub : IntInf.int} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `newIntVarFromDomain` | `{domain : FdDomain.t, name : string} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `newIntervalVar` | `{endExpr : linear_expr, name : string, size : linear_expr, start : linear_expr} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `newModel` | `unit -> OrToolsCpModel.t` |
| val | `newOptionalIntervalVar` | `{endExpr : linear_expr, isPresent : int, name : string, size : linear_expr, start : linear_expr} -> OrToolsCpModel.t -> int * OrToolsCpModel.t` |
| val | `notBool` | `int -> int` |
| val | `onlyEnforceIf` | `int * int list -> OrToolsCpModel.t -> OrToolsCpModel.t` |
| val | `scaleExpr` | `IntInf.int * linear_expr -> linear_expr` |
| val | `termExpr` | `IntInf.int * int -> linear_expr` |
| val | `toCpModel` | `OrToolsCpModel.t -> CpModel.t` |
| val | `varExpr` | `int -> linear_expr` |
| val | `withName` | `string * OrToolsCpModel.t -> OrToolsCpModel.t` |

---

<sub>Generated by runedoc from lib/compat/ortools/ortools.sml; do not edit.</sub>
