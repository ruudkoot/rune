# structure LpBridge

[Convex Polytopes, Cones, Polyhedra, and Linear Programming](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **LpBridge**

|  |  |
| --- | --- |
| Signature | [`LP_BRIDGE`](../sig/LP_BRIDGE.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/math/polytope/lp\_bridge.sml](../../../../../lib/math/polytope/lp_bridge.sml) |

## Synopsis

```sml
structure LpBridge :> LP_BRIDGE
```

LpBridge: exact rational, floating-point, integer, and 0-1 LP over `lib/simplex`.

## Members

What each means is on [`LP_BRIDGE`](../sig/LP_BRIDGE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`constraint_row`](../sig/LP_BRIDGE.md#type-constraint_row) | `{coeffs : Rational.t vector, rel : rel, rhs : Rational.t}` |
| type | [`float_solution`](../sig/LP_BRIDGE.md#type-float_solution) | `{message : string, objective : real option, status : status, values : real vector option}` |
| type | [`lp`](../sig/LP_BRIDGE.md#type-lp) | *a type of its own* |
| datatype | [`rel`](../sig/LP_BRIDGE.md#type-rel) | `Le` &#124; `Eq` &#124; `Ge` |
| datatype | [`sense`](../sig/LP_BRIDGE.md#type-sense) | `Maximize` &#124; `Minimize` |
| type | [`solution`](../sig/LP_BRIDGE.md#type-solution) | `{dualPrices : Rational.t vector option, message : string, objective : Rational.t option, reducedCosts : Rational.t vector option, status : status, values : Rational.t vector option}` |
| datatype | [`status`](../sig/LP_BRIDGE.md#type-status) | `Optimal` &#124; `Unbounded` &#124; `Infeasible` &#124; `Undetermined` |
| datatype | [`var_kind`](../sig/LP_BRIDGE.md#type-var_kind) | `Continuous` &#124; `Integer` &#124; `Binary` |
| val | [`addConstraint`](../sig/LP_BRIDGE.md#val-addconstraint) | `lp * Rational.t vector * rel * Rational.t -> lp` |
| val | [`addConstraints`](../sig/LP_BRIDGE.md#val-addconstraints) | `lp * (Rational.t vector * rel * Rational.t) list -> lp` |
| val | [`addVariable`](../sig/LP_BRIDGE.md#val-addvariable) | `lp -> lp` |
| val | [`constraints`](../sig/LP_BRIDGE.md#val-constraints) | `lp -> constraint_row list` |
| val | [`create`](../sig/LP_BRIDGE.md#val-create) | `int -> lp` |
| val | [`createUnbounded`](../sig/LP_BRIDGE.md#val-createunbounded) | `int -> lp` |
| val | [`fromMatrix`](../sig/LP_BRIDGE.md#val-frommatrix) | `{lhs : RatMat.t, nonNegative : bool, objective : Rational.t vector, relations : rel vector, rhs : Rational.t vector} -> lp` |
| val | [`lowerBounds`](../sig/LP_BRIDGE.md#val-lowerbounds) | `lp -> Rational.t option vector` |
| val | [`maximalFloatSolution`](../sig/LP_BRIDGE.md#val-maximalfloatsolution) | `lp -> float_solution` |
| val | [`maximalFloatSolutionWithBudget`](../sig/LP_BRIDGE.md#val-maximalfloatsolutionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> lp -> float_solution` |
| val | [`maximalIntegerSolution`](../sig/LP_BRIDGE.md#val-maximalintegersolution) | `lp -> solution` |
| val | [`maximalIntegerSolutionWithBudget`](../sig/LP_BRIDGE.md#val-maximalintegersolutionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> lp -> solution` |
| val | [`maximalSolution`](../sig/LP_BRIDGE.md#val-maximalsolution) | `lp -> solution` |
| val | [`maximalSolutionWithBudget`](../sig/LP_BRIDGE.md#val-maximalsolutionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> lp -> solution` |
| val | [`maximalZeroOneSolution`](../sig/LP_BRIDGE.md#val-maximalzeroonesolution) | `lp -> solution` |
| val | [`maximalZeroOneSolutionWithBudget`](../sig/LP_BRIDGE.md#val-maximalzeroonesolutionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> lp -> solution` |
| val | [`minimalFloatSolution`](../sig/LP_BRIDGE.md#val-minimalfloatsolution) | `lp -> float_solution` |
| val | [`minimalFloatSolutionWithBudget`](../sig/LP_BRIDGE.md#val-minimalfloatsolutionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> lp -> float_solution` |
| val | [`minimalIntegerSolution`](../sig/LP_BRIDGE.md#val-minimalintegersolution) | `lp -> solution` |
| val | [`minimalIntegerSolutionWithBudget`](../sig/LP_BRIDGE.md#val-minimalintegersolutionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> lp -> solution` |
| val | [`minimalSolution`](../sig/LP_BRIDGE.md#val-minimalsolution) | `lp -> solution` |
| val | [`minimalSolutionWithBudget`](../sig/LP_BRIDGE.md#val-minimalsolutionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> lp -> solution` |
| val | [`minimalZeroOneSolution`](../sig/LP_BRIDGE.md#val-minimalzeroonesolution) | `lp -> solution` |
| val | [`minimalZeroOneSolutionWithBudget`](../sig/LP_BRIDGE.md#val-minimalzeroonesolutionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> lp -> solution` |
| val | [`numConstraints`](../sig/LP_BRIDGE.md#val-numconstraints) | `lp -> int` |
| val | [`numVars`](../sig/LP_BRIDGE.md#val-numvars) | `lp -> int` |
| val | [`objective`](../sig/LP_BRIDGE.md#val-objective) | `lp -> Rational.t vector` |
| val | [`setAllUnbounded`](../sig/LP_BRIDGE.md#val-setallunbounded) | `lp -> lp` |
| val | [`setBinaryVars`](../sig/LP_BRIDGE.md#val-setbinaryvars) | `lp * int list -> lp` |
| val | [`setIntegerVars`](../sig/LP_BRIDGE.md#val-setintegervars) | `lp * int list -> lp` |
| val | [`setLowerBound`](../sig/LP_BRIDGE.md#val-setlowerbound) | `lp * int * Rational.t option -> lp` |
| val | [`setObjective`](../sig/LP_BRIDGE.md#val-setobjective) | `lp * Rational.t vector -> lp` |
| val | [`setObjectiveConst`](../sig/LP_BRIDGE.md#val-setobjectiveconst) | `lp * Rational.t -> lp` |
| val | [`setUpperBound`](../sig/LP_BRIDGE.md#val-setupperbound) | `lp * int * Rational.t option -> lp` |
| val | [`setVarKind`](../sig/LP_BRIDGE.md#val-setvarkind) | `lp * int * var_kind -> lp` |
| val | [`solveWithBudget`](../sig/LP_BRIDGE.md#val-solvewithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> sense * lp -> solution` |
| val | [`upperBounds`](../sig/LP_BRIDGE.md#val-upperbounds) | `lp -> Rational.t option vector` |
| val | [`varKinds`](../sig/LP_BRIDGE.md#val-varkinds) | `lp -> var_kind vector` |

---

<sub>Generated by runedoc from lib/math/polytope/lp\_bridge.sml; do not edit.</sub>
