# signature MAGMA_LP

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_LP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp\_sig.sml](../../../../../lib/compat/magma/discrete/magma_code_lp_sig.sml) |

## Synopsis

```sml
signature MAGMA_LP
structure MagmaLP :> MAGMA_LP where type lp = LpBridge.lp
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaLP`](../str/MagmaLP.md) | Magma V2.30 typed Linear Programming compatibility facade (`H173`). | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

Magma V2.30 Linear Programming compatibility facade (`H173`).

**Equivalents** Magma V2.30 `H173` ([`LPProcess`](#val-lpprocess), [`AddConstraints`](#val-addconstraints),
[`SetObjectiveFunction`](#val-setobjectivefunction), [`SetLowerBound`](#val-setlowerbound), [`SetUpperBound`](#val-setupperbound), [`UnsetBounds`](#val-unsetbounds),
[`SetIntegerSolutionVariables`](#val-setintegersolutionvariables), [`MaximalSolution`](#val-maximalsolution), [`MinimalSolution`](#val-minimalsolution),
[`MaximalIntegerSolution`](#val-maximalintegersolution), [`MinimalIntegerSolution`](#val-minimalintegersolution),
[`MaximalZeroOneSolution`](#val-maximalzeroonesolution), [`MinimalZeroOneSolution`](#val-minimalzeroonesolution)).

## Interface

<pre>
signature MAGMA_LP =
sig
  type <a href="#type-lp">lp</a>
  type <a href="#type-rel">rel</a> = LpBridge.rel
  type <a href="#type-var_kind">var_kind</a> = LpBridge.var_kind
  type <a href="#type-sense">sense</a> = LpBridge.sense
  type <a href="#type-status">status</a> = LpBridge.status
  type <a href="#type-constraint_row">constraint_row</a> = LpBridge.constraint_row
  type <a href="#type-solution">solution</a> = LpBridge.solution
  type <a href="#type-float_solution">float_solution</a> = LpBridge.float_solution
  type <a href="#type-budget">budget</a> = PolytopeBudget.t
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-strict16mibbudget">Strict16MiBBudget</a> : budget
  val <a href="#val-lpprocess">LPProcess</a> : int -&gt; lp
  val <a href="#val-lpprocessunbounded">LPProcessUnbounded</a> : int -&gt; lp
  val <a href="#val-frommatrix">FromMatrix</a> : {
    <a href="#fld-frommatrix.lhs">lhs</a> : RatMat.t,
    <a href="#fld-frommatrix.relations">relations</a> : rel vector,
    <a href="#fld-frommatrix.rhs">rhs</a> : Rational.t vector,
    <a href="#fld-frommatrix.objective">objective</a> : Rational.t vector,
    <a href="#fld-frommatrix.nonnegative">nonNegative</a> : bool
  } -&gt; lp
  val <a href="#val-numberofvariables">NumberOfVariables</a> : lp -&gt; int
  val <a href="#val-numberofconstraints">NumberOfConstraints</a> : lp -&gt; int
  val <a href="#val-objectivefunction">ObjectiveFunction</a> : lp -&gt; Rational.t vector
  val <a href="#val-constraints">Constraints</a> : lp -&gt; constraint_row list
  val <a href="#val-lowerbounds">LowerBounds</a> : lp -&gt; Rational.t option vector
  val <a href="#val-upperbounds">UpperBounds</a> : lp -&gt; Rational.t option vector
  val <a href="#val-variablekinds">VariableKinds</a> : lp -&gt; var_kind vector
  val <a href="#val-addvariable">AddVariable</a> : lp -&gt; lp
  val <a href="#val-addconstraint">AddConstraint</a> : lp * Rational.t vector * rel * Rational.t -&gt; lp
  val <a href="#val-addconstraints">AddConstraints</a> : lp * (Rational.t vector * rel * Rational.t) list -&gt; lp
  val <a href="#val-setobjectivefunction">SetObjectiveFunction</a> : lp * Rational.t vector -&gt; lp
  val <a href="#val-setobjectiveconstant">SetObjectiveConstant</a> : lp * Rational.t -&gt; lp
  val <a href="#val-setlowerbound">SetLowerBound</a> : lp * int * Rational.t option -&gt; lp
  val <a href="#val-setupperbound">SetUpperBound</a> : lp * int * Rational.t option -&gt; lp
  val <a href="#val-unsetbounds">UnsetBounds</a> : lp -&gt; lp
  val <a href="#val-setvariablekind">SetVariableKind</a> : lp * int * var_kind -&gt; lp
  val <a href="#val-setintegersolutionvariables">SetIntegerSolutionVariables</a> : lp * int list -&gt; lp
  val <a href="#val-setbinarysolutionvariables">SetBinarySolutionVariables</a> : lp * int list -&gt; lp
  val <a href="#val-solvewithbudget">SolveWithBudget</a> : budget -&gt; sense * lp -&gt; solution
  val <a href="#val-maximalsolution">MaximalSolution</a> : lp -&gt; solution
  val <a href="#val-maximalsolutionwithbudget">MaximalSolutionWithBudget</a> : budget -&gt; lp -&gt; solution
  val <a href="#val-minimalsolution">MinimalSolution</a> : lp -&gt; solution
  val <a href="#val-minimalsolutionwithbudget">MinimalSolutionWithBudget</a> : budget -&gt; lp -&gt; solution
  val <a href="#val-maximalfloatsolution">MaximalFloatSolution</a> : lp -&gt; float_solution
  val <a href="#val-maximalfloatsolutionwithbudget">MaximalFloatSolutionWithBudget</a> : budget -&gt; lp -&gt; float_solution
  val <a href="#val-minimalfloatsolution">MinimalFloatSolution</a> : lp -&gt; float_solution
  val <a href="#val-minimalfloatsolutionwithbudget">MinimalFloatSolutionWithBudget</a> : budget -&gt; lp -&gt; float_solution
  val <a href="#val-maximalintegersolution">MaximalIntegerSolution</a> : lp -&gt; solution
  val <a href="#val-maximalintegersolutionwithbudget">MaximalIntegerSolutionWithBudget</a> : budget -&gt; lp -&gt; solution
  val <a href="#val-minimalintegersolution">MinimalIntegerSolution</a> : lp -&gt; solution
  val <a href="#val-minimalintegersolutionwithbudget">MinimalIntegerSolutionWithBudget</a> : budget -&gt; lp -&gt; solution
  val <a href="#val-maximalzeroonesolution">MaximalZeroOneSolution</a> : lp -&gt; solution
  val <a href="#val-maximalzeroonesolutionwithbudget">MaximalZeroOneSolutionWithBudget</a> : budget -&gt; lp -&gt; solution
  val <a href="#val-minimalzeroonesolution">MinimalZeroOneSolution</a> : lp -&gt; solution
  val <a href="#val-minimalzeroonesolutionwithbudget">MinimalZeroOneSolutionWithBudget</a> : budget -&gt; lp -&gt; solution
end
</pre>

### <a name="type-lp"></a>`lp`

```sml
type lp
```

Immutable LP / MILP handle ([`LpBridge.lp`](../../../math/polytope/sig/LP_BRIDGE.md#type-lp), refined via `where type`).

### <a name="type-rel"></a>`rel`

```sml
type rel = LpBridge.rel
```

Linear constraint relation ([`LpBridge.rel`](../../../math/polytope/sig/LP_BRIDGE.md#type-rel)).

### <a name="type-var_kind"></a>`var_kind`

```sml
type var_kind = LpBridge.var_kind
```

Variable integrality kind ([`LpBridge.var_kind`](../../../math/polytope/sig/LP_BRIDGE.md#type-var_kind)).

### <a name="type-sense"></a>`sense`

```sml
type sense = LpBridge.sense
```

Optimization sense ([`LpBridge.sense`](../../../math/polytope/sig/LP_BRIDGE.md#type-sense)).

### <a name="type-status"></a>`status`

```sml
type status = LpBridge.status
```

Termination status ([`LpBridge.status`](../../../math/polytope/sig/LP_BRIDGE.md#type-status)).

### <a name="type-constraint_row"></a>`constraint_row`

```sml
type constraint_row = LpBridge.constraint_row
```

Single linear constraint row ([`LpBridge.constraint_row`](../../../math/polytope/sig/LP_BRIDGE.md#type-constraint_row)).

### <a name="type-solution"></a>`solution`

```sml
type solution = LpBridge.solution
```

Exact rational LP / MILP solution ([`LpBridge.solution`](../../../math/polytope/sig/LP_BRIDGE.md#type-solution)).

### <a name="type-float_solution"></a>`float_solution`

```sml
type float_solution = LpBridge.float_solution
```

Floating-point LP solution ([`LpBridge.float_solution`](../../../math/polytope/sig/LP_BRIDGE.md#type-float_solution)).

### <a name="type-budget"></a>`budget`

```sml
type budget = PolytopeBudget.t
```

Polytope / branch-and-bound budget ([`PolytopeBudget.t`](../../../math/polytope/sig/POLYTOPE_BUDGET.md#type-t)).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default LP / MILP budget ([`PolytopeBudget.default`](../../../math/polytope/sig/POLYTOPE_BUDGET.md#val-default)).

### <a name="val-strict16mibbudget"></a>`Strict16MiBBudget`

```sml
val Strict16MiBBudget : budget
```

Tight 16 MiB fixed-heap LP / MILP budget ([`PolytopeBudget.strict16MiB`](../../../math/polytope/sig/POLYTOPE_BUDGET.md#val-strict16mib)).

### <a name="val-lpprocess"></a>`LPProcess`

```sml
val LPProcess : int -> lp
```

`LPProcess n` constructs an immutable LP with `n` non-negative continuous variables.

### <a name="val-lpprocessunbounded"></a>`LPProcessUnbounded`

```sml
val LPProcessUnbounded : int -> lp
```

`LPProcessUnbounded n` constructs an immutable LP with `n` unbounded continuous variables.

### <a name="val-frommatrix"></a>`FromMatrix`

```sml
val FromMatrix : {
  lhs : RatMat.t,
  relations : rel vector,
  rhs : Rational.t vector,
  objective : Rational.t vector,
  nonNegative : bool
} -> lp
```

`FromMatrix spec` constructs an LP directly from matrix inequalities and objective.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frommatrix.lhs"></a>`lhs` | `RatMat.t` |  |
| <a name="fld-frommatrix.relations"></a>`relations` | `rel vector` |  |
| <a name="fld-frommatrix.rhs"></a>`rhs` | `Rational.t vector` |  |
| <a name="fld-frommatrix.objective"></a>`objective` | `Rational.t vector` |  |
| <a name="fld-frommatrix.nonnegative"></a>`nonNegative` | `bool` |  |

### <a name="val-numberofvariables"></a>`NumberOfVariables`

```sml
val NumberOfVariables : lp -> int
```

`NumberOfVariables p` returns the decision variable count.

### <a name="val-numberofconstraints"></a>`NumberOfConstraints`

```sml
val NumberOfConstraints : lp -> int
```

`NumberOfConstraints p` returns the explicit linear constraint count.

### <a name="val-objectivefunction"></a>`ObjectiveFunction`

```sml
val ObjectiveFunction : lp -> Rational.t vector
```

`ObjectiveFunction p` returns the linear objective vector.

### <a name="val-constraints"></a>`Constraints`

```sml
val Constraints : lp -> constraint_row list
```

`Constraints p` returns all explicit linear constraints in insertion order.

### <a name="val-lowerbounds"></a>`LowerBounds`

```sml
val LowerBounds : lp -> Rational.t option vector
```

`LowerBounds p` returns optional lower bounds per variable.

### <a name="val-upperbounds"></a>`UpperBounds`

```sml
val UpperBounds : lp -> Rational.t option vector
```

`UpperBounds p` returns optional upper bounds per variable.

### <a name="val-variablekinds"></a>`VariableKinds`

```sml
val VariableKinds : lp -> var_kind vector
```

`VariableKinds p` returns the integrality kind of each variable.

### <a name="val-addvariable"></a>`AddVariable`

```sml
val AddVariable : lp -> lp
```

`AddVariable p` appends a new non-negative continuous variable.

### <a name="val-addconstraint"></a>`AddConstraint`

```sml
val AddConstraint : lp * Rational.t vector * rel * Rational.t -> lp
```

`AddConstraint (p, coeffs, rel, rhs)` appends one linear constraint.

### <a name="val-addconstraints"></a>`AddConstraints`

```sml
val AddConstraints : lp * (Rational.t vector * rel * Rational.t) list -> lp
```

`AddConstraints (p, rows)` appends multiple linear constraints.

### <a name="val-setobjectivefunction"></a>`SetObjectiveFunction`

```sml
val SetObjectiveFunction : lp * Rational.t vector -> lp
```

`SetObjectiveFunction (p, c)` sets the linear objective vector to `c`.

### <a name="val-setobjectiveconstant"></a>`SetObjectiveConstant`

```sml
val SetObjectiveConstant : lp * Rational.t -> lp
```

`SetObjectiveConstant (p, c0)` sets the constant objective offset to `c0`.

### <a name="val-setlowerbound"></a>`SetLowerBound`

```sml
val SetLowerBound : lp * int * Rational.t option -> lp
```

`SetLowerBound (p, j, boundOpt)` sets or clears the lower bound of variable `j`.

### <a name="val-setupperbound"></a>`SetUpperBound`

```sml
val SetUpperBound : lp * int * Rational.t option -> lp
```

`SetUpperBound (p, j, boundOpt)` sets or clears the upper bound of variable `j`.

### <a name="val-unsetbounds"></a>`UnsetBounds`

```sml
val UnsetBounds : lp -> lp
```

`UnsetBounds p` removes all variable lower and upper bounds.

### <a name="val-setvariablekind"></a>`SetVariableKind`

```sml
val SetVariableKind : lp * int * var_kind -> lp
```

`SetVariableKind (p, j, k)` sets the integrality kind of variable `j`.

### <a name="val-setintegersolutionvariables"></a>`SetIntegerSolutionVariables`

```sml
val SetIntegerSolutionVariables : lp * int list -> lp
```

`SetIntegerSolutionVariables (p, vars)` marks variables `vars` as `Integer`.

### <a name="val-setbinarysolutionvariables"></a>`SetBinarySolutionVariables`

```sml
val SetBinarySolutionVariables : lp * int list -> lp
```

`SetBinarySolutionVariables (p, vars)` marks variables `vars` as `Binary`.

### <a name="val-solvewithbudget"></a>`SolveWithBudget`

```sml
val SolveWithBudget : budget -> sense * lp -> solution
```

`SolveWithBudget budget (sense, p)` solves `p` over `RationalSimplex` under `budget`.

### <a name="val-maximalsolution"></a>`MaximalSolution`

```sml
val MaximalSolution : lp -> solution
```

`MaximalSolution p` maximizes `p` over `RationalSimplex`.

### <a name="val-maximalsolutionwithbudget"></a>`MaximalSolutionWithBudget`

```sml
val MaximalSolutionWithBudget : budget -> lp -> solution
```

`MaximalSolutionWithBudget budget p` maximizes `p` under `budget`.

### <a name="val-minimalsolution"></a>`MinimalSolution`

```sml
val MinimalSolution : lp -> solution
```

`MinimalSolution p` minimizes `p` over `RationalSimplex`.

### <a name="val-minimalsolutionwithbudget"></a>`MinimalSolutionWithBudget`

```sml
val MinimalSolutionWithBudget : budget -> lp -> solution
```

`MinimalSolutionWithBudget budget p` minimizes `p` under `budget`.

### <a name="val-maximalfloatsolution"></a>`MaximalFloatSolution`

```sml
val MaximalFloatSolution : lp -> float_solution
```

`MaximalFloatSolution p` maximizes the continuous relaxation of `p` via `FloatSimplex`.

### <a name="val-maximalfloatsolutionwithbudget"></a>`MaximalFloatSolutionWithBudget`

```sml
val MaximalFloatSolutionWithBudget : budget -> lp -> float_solution
```

`MaximalFloatSolutionWithBudget budget p` maximizes via `FloatSimplex` under `budget`.

### <a name="val-minimalfloatsolution"></a>`MinimalFloatSolution`

```sml
val MinimalFloatSolution : lp -> float_solution
```

`MinimalFloatSolution p` minimizes the continuous relaxation of `p` via `FloatSimplex`.

### <a name="val-minimalfloatsolutionwithbudget"></a>`MinimalFloatSolutionWithBudget`

```sml
val MinimalFloatSolutionWithBudget : budget -> lp -> float_solution
```

`MinimalFloatSolutionWithBudget budget p` minimizes via `FloatSimplex` under `budget`.

### <a name="val-maximalintegersolution"></a>`MaximalIntegerSolution`

```sml
val MaximalIntegerSolution : lp -> solution
```

`MaximalIntegerSolution p` maximizes `p` with all variables constrained to integers.

### <a name="val-maximalintegersolutionwithbudget"></a>`MaximalIntegerSolutionWithBudget`

```sml
val MaximalIntegerSolutionWithBudget : budget -> lp -> solution
```

`MaximalIntegerSolutionWithBudget budget p` maximizes integer `p` under `budget`.

### <a name="val-minimalintegersolution"></a>`MinimalIntegerSolution`

```sml
val MinimalIntegerSolution : lp -> solution
```

`MinimalIntegerSolution p` minimizes `p` with all variables constrained to integers.

### <a name="val-minimalintegersolutionwithbudget"></a>`MinimalIntegerSolutionWithBudget`

```sml
val MinimalIntegerSolutionWithBudget : budget -> lp -> solution
```

`MinimalIntegerSolutionWithBudget budget p` minimizes integer `p` under `budget`.

### <a name="val-maximalzeroonesolution"></a>`MaximalZeroOneSolution`

```sml
val MaximalZeroOneSolution : lp -> solution
```

`MaximalZeroOneSolution p` maximizes `p` with all variables constrained to `{0, 1}`.

### <a name="val-maximalzeroonesolutionwithbudget"></a>`MaximalZeroOneSolutionWithBudget`

```sml
val MaximalZeroOneSolutionWithBudget : budget -> lp -> solution
```

`MaximalZeroOneSolutionWithBudget budget p` maximizes 0-1 `p` under `budget`.

### <a name="val-minimalzeroonesolution"></a>`MinimalZeroOneSolution`

```sml
val MinimalZeroOneSolution : lp -> solution
```

`MinimalZeroOneSolution p` minimizes `p` with all variables constrained to `{0, 1}`.

### <a name="val-minimalzeroonesolutionwithbudget"></a>`MinimalZeroOneSolutionWithBudget`

```sml
val MinimalZeroOneSolutionWithBudget : budget -> lp -> solution
```

`MinimalZeroOneSolutionWithBudget budget p` minimizes 0-1 `p` under `budget`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp\_sig.sml; do not edit.</sub>
