# structure MagmaLP

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaLP**

|  |  |
| --- | --- |
| Signature | [`MAGMA_LP`](../sig/MAGMA_LP.md) |
| Status | required |
| Members | 49 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

## Synopsis

```sml
structure MagmaLP :> MAGMA_LP where type lp = LpBridge.lp
```

Magma V2.30 typed Linear Programming compatibility facade (`H173`).

## Members

What each means is on [`MAGMA_LP`](../sig/MAGMA_LP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_LP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int}` |
| type | [`constraint_row`](../sig/MAGMA_LP.md#type-constraint_row) | `{coeffs : Rational.t vector, rel : LpBridge.rel, rhs : Rational.t}` |
| type | [`float_solution`](../sig/MAGMA_LP.md#type-float_solution) | `{message : string, objective : real option, status : LpBridge.status, values : real vector option}` |
| type | [`lp`](../sig/MAGMA_LP.md#type-lp) | `LpBridge.lp` |
| type | [`rel`](../sig/MAGMA_LP.md#type-rel) | `LpBridge.rel` |
| type | [`sense`](../sig/MAGMA_LP.md#type-sense) | `LpBridge.sense` |
| type | [`solution`](../sig/MAGMA_LP.md#type-solution) | `{dualPrices : Rational.t vector option, message : string, objective : Rational.t option, reducedCosts : Rational.t vector option, status : LpBridge.status, values : Rational.t vector option}` |
| type | [`status`](../sig/MAGMA_LP.md#type-status) | `LpBridge.status` |
| type | [`var_kind`](../sig/MAGMA_LP.md#type-var_kind) | `LpBridge.var_kind` |
| val | [`AddConstraint`](../sig/MAGMA_LP.md#val-addconstraint) | `LpBridge.lp * Rational.t vector * LpBridge.rel * Rational.t -> LpBridge.lp` |
| val | [`AddConstraints`](../sig/MAGMA_LP.md#val-addconstraints) | `LpBridge.lp * (Rational.t vector * LpBridge.rel * Rational.t) list -> LpBridge.lp` |
| val | [`AddVariable`](../sig/MAGMA_LP.md#val-addvariable) | `LpBridge.lp -> LpBridge.lp` |
| val | [`Constraints`](../sig/MAGMA_LP.md#val-constraints) | `LpBridge.lp -> constraint_row list` |
| val | [`DefaultBudget`](../sig/MAGMA_LP.md#val-defaultbudget) | `budget` |
| val | [`FromMatrix`](../sig/MAGMA_LP.md#val-frommatrix) | `{lhs : RatMat.t, nonNegative : bool, objective : Rational.t vector, relations : LpBridge.rel vector, rhs : Rational.t vector} -> LpBridge.lp` |
| val | [`LPProcess`](../sig/MAGMA_LP.md#val-lpprocess) | `int -> LpBridge.lp` |
| val | [`LPProcessUnbounded`](../sig/MAGMA_LP.md#val-lpprocessunbounded) | `int -> LpBridge.lp` |
| val | [`LowerBounds`](../sig/MAGMA_LP.md#val-lowerbounds) | `LpBridge.lp -> Rational.t option vector` |
| val | [`MaximalFloatSolution`](../sig/MAGMA_LP.md#val-maximalfloatsolution) | `LpBridge.lp -> float_solution` |
| val | [`MaximalFloatSolutionWithBudget`](../sig/MAGMA_LP.md#val-maximalfloatsolutionwithbudget) | `budget -> LpBridge.lp -> float_solution` |
| val | [`MaximalIntegerSolution`](../sig/MAGMA_LP.md#val-maximalintegersolution) | `LpBridge.lp -> solution` |
| val | [`MaximalIntegerSolutionWithBudget`](../sig/MAGMA_LP.md#val-maximalintegersolutionwithbudget) | `budget -> LpBridge.lp -> solution` |
| val | [`MaximalSolution`](../sig/MAGMA_LP.md#val-maximalsolution) | `LpBridge.lp -> solution` |
| val | [`MaximalSolutionWithBudget`](../sig/MAGMA_LP.md#val-maximalsolutionwithbudget) | `budget -> LpBridge.lp -> solution` |
| val | [`MaximalZeroOneSolution`](../sig/MAGMA_LP.md#val-maximalzeroonesolution) | `LpBridge.lp -> solution` |
| val | [`MaximalZeroOneSolutionWithBudget`](../sig/MAGMA_LP.md#val-maximalzeroonesolutionwithbudget) | `budget -> LpBridge.lp -> solution` |
| val | [`MinimalFloatSolution`](../sig/MAGMA_LP.md#val-minimalfloatsolution) | `LpBridge.lp -> float_solution` |
| val | [`MinimalFloatSolutionWithBudget`](../sig/MAGMA_LP.md#val-minimalfloatsolutionwithbudget) | `budget -> LpBridge.lp -> float_solution` |
| val | [`MinimalIntegerSolution`](../sig/MAGMA_LP.md#val-minimalintegersolution) | `LpBridge.lp -> solution` |
| val | [`MinimalIntegerSolutionWithBudget`](../sig/MAGMA_LP.md#val-minimalintegersolutionwithbudget) | `budget -> LpBridge.lp -> solution` |
| val | [`MinimalSolution`](../sig/MAGMA_LP.md#val-minimalsolution) | `LpBridge.lp -> solution` |
| val | [`MinimalSolutionWithBudget`](../sig/MAGMA_LP.md#val-minimalsolutionwithbudget) | `budget -> LpBridge.lp -> solution` |
| val | [`MinimalZeroOneSolution`](../sig/MAGMA_LP.md#val-minimalzeroonesolution) | `LpBridge.lp -> solution` |
| val | [`MinimalZeroOneSolutionWithBudget`](../sig/MAGMA_LP.md#val-minimalzeroonesolutionwithbudget) | `budget -> LpBridge.lp -> solution` |
| val | [`NumberOfConstraints`](../sig/MAGMA_LP.md#val-numberofconstraints) | `LpBridge.lp -> int` |
| val | [`NumberOfVariables`](../sig/MAGMA_LP.md#val-numberofvariables) | `LpBridge.lp -> int` |
| val | [`ObjectiveFunction`](../sig/MAGMA_LP.md#val-objectivefunction) | `LpBridge.lp -> Rational.t vector` |
| val | [`SetBinarySolutionVariables`](../sig/MAGMA_LP.md#val-setbinarysolutionvariables) | `LpBridge.lp * int list -> LpBridge.lp` |
| val | [`SetIntegerSolutionVariables`](../sig/MAGMA_LP.md#val-setintegersolutionvariables) | `LpBridge.lp * int list -> LpBridge.lp` |
| val | [`SetLowerBound`](../sig/MAGMA_LP.md#val-setlowerbound) | `LpBridge.lp * int * Rational.t option -> LpBridge.lp` |
| val | [`SetObjectiveConstant`](../sig/MAGMA_LP.md#val-setobjectiveconstant) | `LpBridge.lp * Rational.t -> LpBridge.lp` |
| val | [`SetObjectiveFunction`](../sig/MAGMA_LP.md#val-setobjectivefunction) | `LpBridge.lp * Rational.t vector -> LpBridge.lp` |
| val | [`SetUpperBound`](../sig/MAGMA_LP.md#val-setupperbound) | `LpBridge.lp * int * Rational.t option -> LpBridge.lp` |
| val | [`SetVariableKind`](../sig/MAGMA_LP.md#val-setvariablekind) | `LpBridge.lp * int * LpBridge.var_kind -> LpBridge.lp` |
| val | [`SolveWithBudget`](../sig/MAGMA_LP.md#val-solvewithbudget) | `budget -> LpBridge.sense * LpBridge.lp -> solution` |
| val | [`Strict16MiBBudget`](../sig/MAGMA_LP.md#val-strict16mibbudget) | `budget` |
| val | [`UnsetBounds`](../sig/MAGMA_LP.md#val-unsetbounds) | `LpBridge.lp -> LpBridge.lp` |
| val | [`UpperBounds`](../sig/MAGMA_LP.md#val-upperbounds) | `LpBridge.lp -> Rational.t option vector` |
| val | [`VariableKinds`](../sig/MAGMA_LP.md#val-variablekinds) | `LpBridge.lp -> LpBridge.var_kind vector` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp.sml; do not edit.</sub>
