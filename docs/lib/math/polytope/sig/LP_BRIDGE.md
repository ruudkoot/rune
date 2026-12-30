# signature LP_BRIDGE

[Convex Polytopes, Cones, Polyhedra, and Linear Programming](../README.md) &rsaquo; Mathematics &rsaquo; **LP_BRIDGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/math/polytope/lp\_bridge\_sig.sml](../../../../../lib/math/polytope/lp_bridge_sig.sml) |

## Synopsis

```sml
signature LP_BRIDGE
structure LpBridge :> LP_BRIDGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LpBridge`](../str/LpBridge.md) | LpBridge: exact rational, floating-point, integer, and 0-1 LP over `lib/simplex`. | [lib/math/polytope/lp\_bridge.sml](../../../../../lib/math/polytope/lp_bridge.sml) |

Magma V2.30 Linear Programming and Mixed-Integer Linear Programming bridge
directly wrapping [`RationalSimplex`](../../../simplex/str/RationalSimplex.md) and [`FloatSimplex`](../../../simplex/str/FloatSimplex.md), with immutable
`LPProcess` construction, dual shadow prices, reduced costs, and budgeted
branch-and-bound integer and 0-1 solvers.

**Equivalents** Magma V2.30 H173 `LPProcess`, `AddConstraints`, `SetObjectiveFunction`,
`SetLowerBound`, `SetUpperBound`, `SetIntegerSolutionVariables`,
`MaximalSolution`, `MinimalSolution`, `MaximalIntegerSolution`,
`MinimalIntegerSolution`, `MaximalZeroOneSolution`, `MinimalZeroOneSolution`.

## Contents

[Types](#types) &middot;
[Immutable LPProcess construction and editing](#immutable-lpprocess-construction-and-editing) &middot;
[Exact rational LP, floating-point LP, MILP, and 0-1 solvers](#exact-rational-lp-floating-point-lp-milp-and-0-1-solvers)

## Interface

<pre>
signature LP_BRIDGE =
sig
  datatype <a href="#type-rel">rel</a> =
      <a href="#con-le">Le</a>
    | <a href="#con-eq">Eq</a>
    | <a href="#con-ge">Ge</a>
  datatype <a href="#type-var_kind">var_kind</a> =
      <a href="#con-continuous">Continuous</a>
    | <a href="#con-integer">Integer</a>
    | <a href="#con-binary">Binary</a>
  datatype <a href="#type-sense">sense</a> =
      <a href="#con-maximize">Maximize</a>
    | <a href="#con-minimize">Minimize</a>
  datatype <a href="#type-status">status</a> =
      <a href="#con-optimal">Optimal</a>
    | <a href="#con-unbounded">Unbounded</a>
    | <a href="#con-infeasible">Infeasible</a>
    | <a href="#con-undetermined">Undetermined</a>
  type <a href="#type-constraint_row">constraint_row</a> = {
    <a href="#fld-constraint_row.coeffs">coeffs</a> : Rational.t vector,
    <a href="#fld-constraint_row.rel">rel</a> : rel,
    <a href="#fld-constraint_row.rhs">rhs</a> : Rational.t
  }
  type <a href="#type-lp">lp</a>
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.objective">objective</a> : Rational.t option,
    <a href="#fld-solution.values">values</a> : Rational.t vector option,
    <a href="#fld-solution.dualprices">dualPrices</a> : Rational.t vector option,
    <a href="#fld-solution.reducedcosts">reducedCosts</a> : Rational.t vector option,
    <a href="#fld-solution.message">message</a> : string
  }
  type <a href="#type-float_solution">float_solution</a> = {
    <a href="#fld-float_solution.status">status</a> : status,
    <a href="#fld-float_solution.objective">objective</a> : real option,
    <a href="#fld-float_solution.values">values</a> : real vector option,
    <a href="#fld-float_solution.message">message</a> : string
  }
  val <a href="#val-create">create</a> : int -&gt; lp
  val <a href="#val-createunbounded">createUnbounded</a> : int -&gt; lp
  val <a href="#val-frommatrix">fromMatrix</a> : {
    <a href="#fld-frommatrix.lhs">lhs</a> : RatMat.t,
    <a href="#fld-frommatrix.relations">relations</a> : rel vector,
    <a href="#fld-frommatrix.rhs">rhs</a> : Rational.t vector,
    <a href="#fld-frommatrix.objective">objective</a> : Rational.t vector,
    <a href="#fld-frommatrix.nonnegative">nonNegative</a> : bool
  } -&gt; lp
  val <a href="#val-numvars">numVars</a> : lp -&gt; int
  val <a href="#val-numconstraints">numConstraints</a> : lp -&gt; int
  val <a href="#val-objective">objective</a> : lp -&gt; Rational.t vector
  val <a href="#val-constraints">constraints</a> : lp -&gt; constraint_row list
  val <a href="#val-lowerbounds">lowerBounds</a> : lp -&gt; Rational.t option vector
  val <a href="#val-upperbounds">upperBounds</a> : lp -&gt; Rational.t option vector
  val <a href="#val-varkinds">varKinds</a> : lp -&gt; var_kind vector
  val <a href="#val-addvariable">addVariable</a> : lp -&gt; lp
  val <a href="#val-addconstraint">addConstraint</a> : lp * Rational.t vector * rel * Rational.t -&gt; lp
  val <a href="#val-addconstraints">addConstraints</a> : lp * (Rational.t vector * rel * Rational.t) list -&gt; lp
  val <a href="#val-setobjective">setObjective</a> : lp * Rational.t vector -&gt; lp
  val <a href="#val-setobjectiveconst">setObjectiveConst</a> : lp * Rational.t -&gt; lp
  val <a href="#val-setlowerbound">setLowerBound</a> : lp * int * Rational.t option -&gt; lp
  val <a href="#val-setupperbound">setUpperBound</a> : lp * int * Rational.t option -&gt; lp
  val <a href="#val-setallunbounded">setAllUnbounded</a> : lp -&gt; lp
  val <a href="#val-setvarkind">setVarKind</a> : lp * int * var_kind -&gt; lp
  val <a href="#val-setintegervars">setIntegerVars</a> : lp * int list -&gt; lp
  val <a href="#val-setbinaryvars">setBinaryVars</a> : lp * int list -&gt; lp
  val <a href="#val-solvewithbudget">solveWithBudget</a> : PolytopeBudget.t -&gt; sense * lp -&gt; solution
  val <a href="#val-maximalsolution">maximalSolution</a> : lp -&gt; solution
  val <a href="#val-maximalsolutionwithbudget">maximalSolutionWithBudget</a> : PolytopeBudget.t -&gt; lp -&gt; solution
  val <a href="#val-minimalsolution">minimalSolution</a> : lp -&gt; solution
  val <a href="#val-minimalsolutionwithbudget">minimalSolutionWithBudget</a> : PolytopeBudget.t -&gt; lp -&gt; solution
  val <a href="#val-maximalfloatsolution">maximalFloatSolution</a> : lp -&gt; float_solution
  val <a href="#val-maximalfloatsolutionwithbudget">maximalFloatSolutionWithBudget</a> : PolytopeBudget.t -&gt; lp -&gt; float_solution
  val <a href="#val-minimalfloatsolution">minimalFloatSolution</a> : lp -&gt; float_solution
  val <a href="#val-minimalfloatsolutionwithbudget">minimalFloatSolutionWithBudget</a> : PolytopeBudget.t -&gt; lp -&gt; float_solution
  val <a href="#val-maximalintegersolution">maximalIntegerSolution</a> : lp -&gt; solution
  val <a href="#val-maximalintegersolutionwithbudget">maximalIntegerSolutionWithBudget</a> : PolytopeBudget.t -&gt; lp -&gt; solution
  val <a href="#val-minimalintegersolution">minimalIntegerSolution</a> : lp -&gt; solution
  val <a href="#val-minimalintegersolutionwithbudget">minimalIntegerSolutionWithBudget</a> : PolytopeBudget.t -&gt; lp -&gt; solution
  val <a href="#val-maximalzeroonesolution">maximalZeroOneSolution</a> : lp -&gt; solution
  val <a href="#val-maximalzeroonesolutionwithbudget">maximalZeroOneSolutionWithBudget</a> : PolytopeBudget.t -&gt; lp -&gt; solution
  val <a href="#val-minimalzeroonesolution">minimalZeroOneSolution</a> : lp -&gt; solution
  val <a href="#val-minimalzeroonesolutionwithbudget">minimalZeroOneSolutionWithBudget</a> : PolytopeBudget.t -&gt; lp -&gt; solution
end
</pre>

## Types

### <a name="type-rel"></a>`rel`

```sml
datatype rel =
    Le
  | Eq
  | Ge
```

Constraint relation between `coeffs . x` and `rhs`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-le"></a>`Le` |  | `coeffs . x <= rhs` |
| <a name="con-eq"></a>`Eq` |  | `coeffs . x = rhs` |
| <a name="con-ge"></a>`Ge` |  | `coeffs . x >= rhs` |

### <a name="type-var_kind"></a>`var_kind`

```sml
datatype var_kind =
    Continuous
  | Integer
  | Binary
```

Integrality domain of an LP decision variable.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-continuous"></a>`Continuous` |  | Real/rational variable. |
| <a name="con-integer"></a>`Integer` |  | General integer variable. |
| <a name="con-binary"></a>`Binary` |  | 0-1 binary integer variable (`0 <= x_j <= 1`, `x_j in Z`). |

### <a name="type-sense"></a>`sense`

```sml
datatype sense =
    Maximize
  | Minimize
```

Optimization direction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-maximize"></a>`Maximize` |  | Maximize `objective . x + objectiveConst`. |
| <a name="con-minimize"></a>`Minimize` |  | Minimize `objective . x + objectiveConst`. |

### <a name="type-status"></a>`status`

```sml
datatype status =
    Optimal
  | Unbounded
  | Infeasible
  | Undetermined
```

Explicit termination status of an LP or MILP solve.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-optimal"></a>`Optimal` |  | Finite attained optimum found. |
| <a name="con-unbounded"></a>`Unbounded` |  | Objective is unbounded over the feasible region. |
| <a name="con-infeasible"></a>`Infeasible` |  | No feasible (integer/continuous) point exists. |
| <a name="con-undetermined"></a>`Undetermined` |  | Pivot or branch-and-bound budget exhausted before certification. |

### <a name="type-constraint_row"></a>`constraint_row`

```sml
type constraint_row = {
  coeffs : Rational.t vector,
  rel : rel,
  rhs : Rational.t
}
```

Single linear constraint `coeffs . x rel rhs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-constraint_row.coeffs"></a>`coeffs` | `Rational.t vector` | Constraint coefficient vector of length [`numVars`](#val-numvars). |
| <a name="fld-constraint_row.rel"></a>`rel` | `rel` | Relation [`Le`](#con-le), [`Eq`](#con-eq), or [`Ge`](#con-ge). |
| <a name="fld-constraint_row.rhs"></a>`rhs` | `Rational.t` | Right-hand side constant. |

### <a name="type-lp"></a>`lp`

```sml
type lp
```

Immutable linear / mixed-integer program builder (Magma `LPProcess`).

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  objective : Rational.t option,
  values : Rational.t vector option,
  dualPrices : Rational.t vector option,
  reducedCosts : Rational.t vector option,
  message : string
}
```

Exact rational LP or MILP solution with optional primal values, dual shadow prices, and reduced costs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Termination status. |
| <a name="fld-solution.objective"></a>`objective` | `Rational.t option` | Optimal objective value when `status = Optimal`. |
| <a name="fld-solution.values"></a>`values` | `Rational.t vector option` | Optimal primal variable assignment `x*` when `status = Optimal`. |
| <a name="fld-solution.dualprices"></a>`dualPrices` | `Rational.t vector option` | Exact dual shadow prices `y*` per constraint for continuous LPs. |
| <a name="fld-solution.reducedcosts"></a>`reducedCosts` | `Rational.t vector option` | Exact reduced costs `c - A^T y*` per variable for continuous LPs. |
| <a name="fld-solution.message"></a>`message` | `string` | Diagnostic summary or budget exhaustion reason. |

### <a name="type-float_solution"></a>`float_solution`

```sml
type float_solution = {
  status : status,
  objective : real option,
  values : real vector option,
  message : string
}
```

Floating-point LP solution produced via [`FloatSimplex`](../../../simplex/str/FloatSimplex.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-float_solution.status"></a>`status` | `status` | Termination status. |
| <a name="fld-float_solution.objective"></a>`objective` | `real option` | Optimal floating-point objective value when `status = Optimal`. |
| <a name="fld-float_solution.values"></a>`values` | `real vector option` | Optimal floating-point primal assignment when `status = Optimal`. |
| <a name="fld-float_solution.message"></a>`message` | `string` | Diagnostic summary. |

## Immutable LPProcess construction and editing

### <a name="val-create"></a>`create`

```sml
val create : int -> lp
```

`create n` constructs an immutable LP with `n >= 0` continuous variables having Magma default bounds `x_j >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 H173 `LPProcess`.

### <a name="val-createunbounded"></a>`createUnbounded`

```sml
val createUnbounded : int -> lp
```

`createUnbounded n` constructs an immutable LP with `n >= 0` unconstrained continuous variables.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-frommatrix"></a>`fromMatrix`

```sml
val fromMatrix : {
  lhs : RatMat.t,
  relations : rel vector,
  rhs : Rational.t vector,
  objective : Rational.t vector,
  nonNegative : bool
} -> lp
```

`fromMatrix {lhs, relations, rhs, objective, nonNegative}` builds an LP directly from matrix rows `lhs * x rel rhs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on inconsistent row/column counts.

**Equivalents** Magma V2.30 H173 `MaximalSolution`, `MinimalSolution`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frommatrix.lhs"></a>`lhs` | `RatMat.t` |  |
| <a name="fld-frommatrix.relations"></a>`relations` | `rel vector` |  |
| <a name="fld-frommatrix.rhs"></a>`rhs` | `Rational.t vector` |  |
| <a name="fld-frommatrix.objective"></a>`objective` | `Rational.t vector` |  |
| <a name="fld-frommatrix.nonnegative"></a>`nonNegative` | `bool` |  |

### <a name="val-numvars"></a>`numVars`

```sml
val numVars : lp -> int
```

`numVars p` returns the number of decision variables in `p`.

### <a name="val-numconstraints"></a>`numConstraints`

```sml
val numConstraints : lp -> int
```

`numConstraints p` returns the number of explicit linear constraints in `p`.

### <a name="val-objective"></a>`objective`

```sml
val objective : lp -> Rational.t vector
```

`objective p` returns the linear objective coefficient vector of `p`.

### <a name="val-constraints"></a>`constraints`

```sml
val constraints : lp -> constraint_row list
```

`constraints p` returns the constraints of `p` in insertion order.

### <a name="val-lowerbounds"></a>`lowerBounds`

```sml
val lowerBounds : lp -> Rational.t option vector
```

`lowerBounds p` returns the optional lower bound for each variable.

### <a name="val-upperbounds"></a>`upperBounds`

```sml
val upperBounds : lp -> Rational.t option vector
```

`upperBounds p` returns the optional upper bound for each variable.

### <a name="val-varkinds"></a>`varKinds`

```sml
val varKinds : lp -> var_kind vector
```

`varKinds p` returns the integrality kind of each variable.

### <a name="val-addvariable"></a>`addVariable`

```sml
val addVariable : lp -> lp
```

`addVariable p` appends a new continuous variable with default lower bound `0` and objective coefficient `0`.

### <a name="val-addconstraint"></a>`addConstraint`

```sml
val addConstraint : lp * Rational.t vector * rel * Rational.t -> lp
```

`addConstraint (p, coeffs, rel, rhs)` appends `coeffs . x rel rhs` to `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length coeffs <> numVars p`.

**Equivalents** Magma V2.30 H173 `AddConstraints`.

### <a name="val-addconstraints"></a>`addConstraints`

```sml
val addConstraints : lp * (Rational.t vector * rel * Rational.t) list -> lp
```

`addConstraints (p, rows)` appends multiple constraints in order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on wrong coefficient vector length.

**Equivalents** Magma V2.30 H173 `AddConstraints`.

### <a name="val-setobjective"></a>`setObjective`

```sml
val setObjective : lp * Rational.t vector -> lp
```

`setObjective (p, c)` sets the linear objective vector to `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length c <> numVars p`.

**Equivalents** Magma V2.30 H173 `SetObjectiveFunction`.

### <a name="val-setobjectiveconst"></a>`setObjectiveConst`

```sml
val setObjectiveConst : lp * Rational.t -> lp
```

`setObjectiveConst (p, c0)` sets the constant offset `c0` added to `objective . x`.

### <a name="val-setlowerbound"></a>`setLowerBound`

```sml
val setLowerBound : lp * int * Rational.t option -> lp
```

`setLowerBound (p, j, boundOpt)` sets or clears the lower bound of 0-based variable `j`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `j` is outside `0..numVars p - 1`.

**Equivalents** Magma V2.30 H173 `SetLowerBound`, `UnsetBounds`.

### <a name="val-setupperbound"></a>`setUpperBound`

```sml
val setUpperBound : lp * int * Rational.t option -> lp
```

`setUpperBound (p, j, boundOpt)` sets or clears the upper bound of 0-based variable `j`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `j` is outside `0..numVars p - 1`.

**Equivalents** Magma V2.30 H173 `SetUpperBound`, `UnsetBounds`.

### <a name="val-setallunbounded"></a>`setAllUnbounded`

```sml
val setAllUnbounded : lp -> lp
```

`setAllUnbounded p` clears all lower and upper variable bounds on `p`.

**Equivalents** Magma V2.30 H173 `UnsetBounds`.

### <a name="val-setvarkind"></a>`setVarKind`

```sml
val setVarKind : lp * int * var_kind -> lp
```

`setVarKind (p, j, k)` sets the integrality kind of 0-based variable `j`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `j` is out of range.

### <a name="val-setintegervars"></a>`setIntegerVars`

```sml
val setIntegerVars : lp * int list -> lp
```

`setIntegerVars (p, vars)` marks all 0-based indices in `vars` as [`Integer`](#con-integer).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any index is out of range.

**Equivalents** Magma V2.30 H173 `SetIntegerSolutionVariables`.

### <a name="val-setbinaryvars"></a>`setBinaryVars`

```sml
val setBinaryVars : lp * int list -> lp
```

`setBinaryVars (p, vars)` marks all 0-based indices in `vars` as [`Binary`](#con-binary) (`0..1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any index is out of range.

## Exact rational LP, floating-point LP, MILP, and 0-1 solvers

### <a name="val-solvewithbudget"></a>`solveWithBudget`

```sml
val solveWithBudget : PolytopeBudget.t -> sense * lp -> solution
```

`solveWithBudget budget (sense, p)` solves continuous or mixed-integer `p` in direction `sense` over [`RationalSimplex`](../../../simplex/str/RationalSimplex.md).

Computes exact dual shadow prices and reduced costs whenever all variables are [`Continuous`](#con-continuous) and status is [`Optimal`](#con-optimal).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `budget` has negative fields.

### <a name="val-maximalsolution"></a>`maximalSolution`

```sml
val maximalSolution : lp -> solution
```

`maximalSolution p` maximizes `p` using [`RationalSimplex`](../../../simplex/str/RationalSimplex.md) under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Equivalents** Magma V2.30 H173 `MaximalSolution`.

### <a name="val-maximalsolutionwithbudget"></a>`maximalSolutionWithBudget`

```sml
val maximalSolutionWithBudget : PolytopeBudget.t -> lp -> solution
```

`maximalSolutionWithBudget budget p` maximizes `p` under explicit `budget`.

### <a name="val-minimalsolution"></a>`minimalSolution`

```sml
val minimalSolution : lp -> solution
```

`minimalSolution p` minimizes `p` using [`RationalSimplex`](../../../simplex/str/RationalSimplex.md) under [`PolytopeBudget.default`](../sig/POLYTOPE_BUDGET.md#val-default).

**Equivalents** Magma V2.30 H173 `MinimalSolution`.

### <a name="val-minimalsolutionwithbudget"></a>`minimalSolutionWithBudget`

```sml
val minimalSolutionWithBudget : PolytopeBudget.t -> lp -> solution
```

`minimalSolutionWithBudget budget p` minimizes `p` under explicit `budget`.

### <a name="val-maximalfloatsolution"></a>`maximalFloatSolution`

```sml
val maximalFloatSolution : lp -> float_solution
```

`maximalFloatSolution p` maximizes the continuous LP relaxation of `p` via [`FloatSimplex`](../../../simplex/str/FloatSimplex.md).

**Equivalents** Magma V2.30 H173 `MaximalSolution` over reals.

### <a name="val-maximalfloatsolutionwithbudget"></a>`maximalFloatSolutionWithBudget`

```sml
val maximalFloatSolutionWithBudget : PolytopeBudget.t -> lp -> float_solution
```

`maximalFloatSolutionWithBudget budget p` maximizes `p` via [`FloatSimplex`](../../../simplex/str/FloatSimplex.md) under explicit `budget`.

### <a name="val-minimalfloatsolution"></a>`minimalFloatSolution`

```sml
val minimalFloatSolution : lp -> float_solution
```

`minimalFloatSolution p` minimizes the continuous LP relaxation of `p` via [`FloatSimplex`](../../../simplex/str/FloatSimplex.md).

**Equivalents** Magma V2.30 H173 `MinimalSolution` over reals.

### <a name="val-minimalfloatsolutionwithbudget"></a>`minimalFloatSolutionWithBudget`

```sml
val minimalFloatSolutionWithBudget : PolytopeBudget.t -> lp -> float_solution
```

`minimalFloatSolutionWithBudget budget p` minimizes `p` via [`FloatSimplex`](../../../simplex/str/FloatSimplex.md) under explicit `budget`.

### <a name="val-maximalintegersolution"></a>`maximalIntegerSolution`

```sml
val maximalIntegerSolution : lp -> solution
```

`maximalIntegerSolution p` maximizes `p` with every variable constrained to be an integer.

**Equivalents** Magma V2.30 H173 `MaximalIntegerSolution`.

### <a name="val-maximalintegersolutionwithbudget"></a>`maximalIntegerSolutionWithBudget`

```sml
val maximalIntegerSolutionWithBudget : PolytopeBudget.t -> lp -> solution
```

`maximalIntegerSolutionWithBudget budget p` maximizes integer `p` under explicit `budget`.

### <a name="val-minimalintegersolution"></a>`minimalIntegerSolution`

```sml
val minimalIntegerSolution : lp -> solution
```

`minimalIntegerSolution p` minimizes `p` with every variable constrained to be an integer.

**Equivalents** Magma V2.30 H173 `MinimalIntegerSolution`.

### <a name="val-minimalintegersolutionwithbudget"></a>`minimalIntegerSolutionWithBudget`

```sml
val minimalIntegerSolutionWithBudget : PolytopeBudget.t -> lp -> solution
```

`minimalIntegerSolutionWithBudget budget p` minimizes integer `p` under explicit `budget`.

### <a name="val-maximalzeroonesolution"></a>`maximalZeroOneSolution`

```sml
val maximalZeroOneSolution : lp -> solution
```

`maximalZeroOneSolution p` maximizes `p` with every variable constrained to `{0, 1}`.

**Equivalents** Magma V2.30 H173 `MaximalZeroOneSolution`.

### <a name="val-maximalzeroonesolutionwithbudget"></a>`maximalZeroOneSolutionWithBudget`

```sml
val maximalZeroOneSolutionWithBudget : PolytopeBudget.t -> lp -> solution
```

`maximalZeroOneSolutionWithBudget budget p` maximizes 0-1 program `p` under explicit `budget`.

### <a name="val-minimalzeroonesolution"></a>`minimalZeroOneSolution`

```sml
val minimalZeroOneSolution : lp -> solution
```

`minimalZeroOneSolution p` minimizes `p` with every variable constrained to `{0, 1}`.

**Equivalents** Magma V2.30 H173 `MinimalZeroOneSolution`.

### <a name="val-minimalzeroonesolutionwithbudget"></a>`minimalZeroOneSolutionWithBudget`

```sml
val minimalZeroOneSolutionWithBudget : PolytopeBudget.t -> lp -> solution
```

`minimalZeroOneSolutionWithBudget budget p` minimizes 0-1 program `p` under explicit `budget`.

---

<sub>Generated by runedoc from lib/math/polytope/lp\_bridge\_sig.sml; do not edit.</sub>
