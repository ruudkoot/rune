# signature SIMPLEX

[Simplex linear solver](../README.md) &rsaquo; Logic and solvers &rsaquo; **SIMPLEX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 3 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/simplex/simplex\_sig.sml](../../../../lib/simplex/simplex_sig.sml) |

## Synopsis

```sml
signature SIMPLEX
structure FloatSimplex :> SIMPLEX where type F.num = real
structure RationalSimplex :> SIMPLEX where type F.num = Rational.t
functor SimplexFn (...) :> SIMPLEX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FloatSimplex`](../str/FloatSimplex.md) | FloatSimplex: Simplex linear constraint solver over IEEE-754 `real` with tolerance `1e~9`. | [lib/simplex/float\_simplex.sml](../../../../lib/simplex/float_simplex.sml) |
| [`RationalSimplex`](../str/RationalSimplex.md) | RationalSimplex: exact Simplex linear constraint solver over rationals. | [lib/simplex/rational\_simplex.sml](../../../../lib/simplex/rational_simplex.sml) |
| `SimplexFn` | SimplexFn: incremental linear constraint solver parameterized by a field. | [lib/simplex/simplex\_fn.sml](../../../../lib/simplex/simplex_fn.sml) |

Incremental linear constraint solver using general Simplex with symbolic
infinitesimals, Bland's rule, backtracking trails, branch-and-bound MIP,
and Fourier-Motzkin variable projection.

Constraints are affine forms `sum (c_i * x_i) + const` related to zero by
[`Eq`](#con-eq), [`Le`](#con-le), [`Lt`](#con-lt), [`Ge`](#con-ge), or [`Gt`](#con-gt). Strict inequalities are handled exactly
using symbolic infinitesimals `(v, k)` representing `v + k * eps`.

## Interface

<pre>
signature SIMPLEX =
sig
  structure <a href="#str-f">F</a> : SIMPLEX_FIELD
  type <a href="#type-state">state</a>
  type <a href="#type-var">var</a> = int
  type <a href="#type-lin">lin</a> = (F.num * var) list * F.num
  datatype <a href="#type-rel">rel</a> =
      <a href="#con-eq">Eq</a>
    | <a href="#con-le">Le</a>
    | <a href="#con-lt">Lt</a>
    | <a href="#con-ge">Ge</a>
    | <a href="#con-gt">Gt</a>
  datatype <a href="#type-opt_result">opt_result</a> =
      <a href="#con-unbounded">Unbounded</a>
    | <a href="#con-infeasible">Infeasible</a>
    | <a href="#con-optimal">Optimal</a> of F.num * bool
  type <a href="#type-budget">budget</a> = {<a href="#fld-budget.maxpivots">maxPivots</a> : int, <a href="#fld-budget.maxnodes">maxNodes</a> : int, <a href="#fld-budget.maxineqs">maxIneqs</a> : int}
  val <a href="#val-defaultbudget">defaultBudget</a> : budget
  exception <a href="#exn-budgetexceeded">BudgetExceeded</a> of string
  val <a href="#val-create">create</a> : unit -&gt; state
  val <a href="#val-checkpoint">checkpoint</a> : state -&gt; int
  val <a href="#val-restore">restore</a> : state * int -&gt; unit
  val <a href="#val-freshvar">freshVar</a> : state -&gt; var
  val <a href="#val-addconstraint">addConstraint</a> : state * lin * rel -&gt; bool
  val <a href="#val-addconstraintwithbudget">addConstraintWithBudget</a> : budget -&gt; state * lin * rel -&gt; bool
  val <a href="#val-entailed">entailed</a> : state * lin * rel -&gt; bool
  val <a href="#val-fixedvalue">fixedValue</a> : state * var -&gt; F.num option
  val <a href="#val-inf">inf</a> : state * lin -&gt; opt_result
  val <a href="#val-infwithbudget">infWithBudget</a> : budget -&gt; state * lin -&gt; opt_result
  val <a href="#val-sup">sup</a> : state * lin -&gt; opt_result
  val <a href="#val-supwithbudget">supWithBudget</a> : budget -&gt; state * lin -&gt; opt_result
  val <a href="#val-minimize">minimize</a> : state * lin -&gt; bool
  val <a href="#val-maximize">maximize</a> : state * lin -&gt; bool
  val <a href="#val-bbinf">bbInf</a> : state * var list * lin * F.num -&gt; (F.num * (var * F.num) list) option
  val <a href="#val-bbinfwithbudget">bbInfWithBudget</a> : budget -&gt; state * var list * lin * F.num -&gt; (F.num * (var * F.num) list) option
  val <a href="#val-project">project</a> : state * var list -&gt; (lin * rel) list
  val <a href="#val-projectwithbudget">projectWithBudget</a> : budget -&gt; state * var list -&gt; (lin * rel) list
end
</pre>

### <a name="str-f"></a>`F`

```sml
structure F : SIMPLEX_FIELD
```

A substructure: its members are described on the page of [`SIMPLEX_FIELD`](../sig/SIMPLEX_FIELD.md).

The scalar field used for coefficients, bounds, and solutions.

### <a name="type-state"></a>`state`

```sml
type state
```

Mutable, trail-checkpointable Simplex tableau and constraint store.

### <a name="type-var"></a>`var`

```sml
type var = int
```

Variable identifier allocated by [`freshVar`](#val-freshvar).

### <a name="type-lin"></a>`lin`

```sml
type lin = (F.num * var) list * F.num
```

Affine linear expression `(terms, const)` representing `sum (c_i * x_i) + const` with `(coeff, var)` pairs.

### <a name="type-rel"></a>`rel`

```sml
datatype rel =
    Eq
  | Le
  | Lt
  | Ge
  | Gt
```

Comparison relation between an affine linear expression and zero.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-eq"></a>`Eq` |  | equal to zero |
| <a name="con-le"></a>`Le` |  | less than or equal to zero |
| <a name="con-lt"></a>`Lt` |  | strictly less than zero |
| <a name="con-ge"></a>`Ge` |  | greater than or equal to zero |
| <a name="con-gt"></a>`Gt` |  | strictly greater than zero |

### <a name="type-opt_result"></a>`opt_result`

```sml
datatype opt_result =
    Unbounded
  | Infeasible
  | Optimal of F.num * bool
```

Outcome of optimizing an affine linear expression over the current store.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unbounded"></a>`Unbounded` |  | objective is unbounded in the requested direction |
| <a name="con-infeasible"></a>`Infeasible` |  | current constraint store has no solution |
| <a name="con-optimal"></a>`Optimal` | `F.num * bool` | finite extremum `(v, strict)` where `strict` is `true` iff unattained |

### <a name="type-budget"></a>`budget`

```sml
type budget = {maxPivots : int, maxNodes : int, maxIneqs : int}
```

Resource limits on pivots, branch-and-bound nodes, and Fourier-Motzkin
inequalities.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.maxpivots"></a>`maxPivots` | `int` |  |
| <a name="fld-budget.maxnodes"></a>`maxNodes` | `int` |  |
| <a name="fld-budget.maxineqs"></a>`maxIneqs` | `int` |  |

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : budget
```

Default resource limits `(100000, 100000, 50000)`.

### <a name="exn-budgetexceeded"></a>`BudgetExceeded`

```sml
exception BudgetExceeded of string
```

Raised when an operation exceeds a configured resource limit.

### <a name="val-create"></a>`create`

```sml
val create : unit -> state
```

`create ()` is a new empty feasible solver state with no variables.

### <a name="val-checkpoint"></a>`checkpoint`

```sml
val checkpoint : state -> int
```

`checkpoint st` returns a trail mark capturing the current logical state of `st`.

### <a name="val-restore"></a>`restore`

```sml
val restore : state * int -> unit
```

`restore (st, mark)` reverts all variables, bounds, and constraints added after `mark`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `mark` is negative or beyond the current trail depth.

### <a name="val-freshvar"></a>`freshVar`

```sml
val freshVar : state -> var
```

`freshVar st` allocates and returns a new unconstrained variable in `st`.

### <a name="val-addconstraint"></a>`addConstraint`

```sml
val addConstraint : state * lin * rel -> bool
```

`addConstraint (st, lin, rel)` asserts `lin rel 0`, returning `true` iff `st` remains satisfiable.

If the constraint makes `st` unsatisfiable, `st` becomes infeasible until
restored to an earlier feasible checkpoint via [`restore`](#val-restore).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if a coefficient or constant is non-finite, [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if
a variable is out of range, or [`BudgetExceeded`](#exn-budgetexceeded) if [`defaultBudget`](#val-defaultbudget) is exceeded.

### <a name="val-addconstraintwithbudget"></a>`addConstraintWithBudget`

```sml
val addConstraintWithBudget : budget -> state * lin * rel -> bool
```

`addConstraintWithBudget budget (st, lin, rel)` asserts `lin rel 0` under `budget`.

Behaves like [`addConstraint`](#val-addconstraint) under explicit resource bounds `budget`,
restoring `st` before raising [`BudgetExceeded`](#exn-budgetexceeded) if feasibility checking
exhausts `maxPivots`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `budget` has negative fields or a coefficient/constant
is non-finite, [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) on out-of-range variable, or [`BudgetExceeded`](#exn-budgetexceeded).

### <a name="val-entailed"></a>`entailed`

```sml
val entailed : state * lin * rel -> bool
```

`entailed (st, lin, rel)` is `true` iff every solution of `st` satisfies `lin rel 0`.

Tests unsatisfiability of the negated constraint under an internal
checkpoint and restores `st` before returning.

### <a name="val-fixedvalue"></a>`fixedValue`

```sml
val fixedValue : state * var -> F.num option
```

`fixedValue (st, v)` is `SOME c` iff `st` is feasible and implies `v = c`, and `NONE` otherwise.

### <a name="val-inf"></a>`inf`

```sml
val inf : state * lin -> opt_result
```

`inf (st, lin)` computes the infimum of `lin` over the current feasible region of `st`.

Returns `Optimal (v, true)` when `v` is a strict (unattained) infimum and
`Optimal (v, false)` when `v` is attained.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if a coefficient or constant is non-finite, [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if
a variable is out of range, or [`BudgetExceeded`](#exn-budgetexceeded) if [`defaultBudget`](#val-defaultbudget) is exceeded.

### <a name="val-infwithbudget"></a>`infWithBudget`

```sml
val infWithBudget : budget -> state * lin -> opt_result
```

`infWithBudget budget (st, lin)` computes the infimum of `lin` under
explicit pivot limit `budget`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `budget` has negative fields or an input is non-finite,
[`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) on out-of-range variable, or [`BudgetExceeded`](#exn-budgetexceeded).

### <a name="val-sup"></a>`sup`

```sml
val sup : state * lin -> opt_result
```

`sup (st, lin)` computes the supremum of `lin` over the current feasible region of `st`.

Returns `Optimal (v, true)` when `v` is a strict (unattained) supremum and
`Optimal (v, false)` when `v` is attained.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if a coefficient or constant is non-finite, [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if
a variable is out of range, or [`BudgetExceeded`](#exn-budgetexceeded) if [`defaultBudget`](#val-defaultbudget) is exceeded.

### <a name="val-supwithbudget"></a>`supWithBudget`

```sml
val supWithBudget : budget -> state * lin -> opt_result
```

`supWithBudget budget (st, lin)` computes the supremum of `lin` under
explicit pivot limit `budget`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `budget` has negative fields or an input is non-finite,
[`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) on out-of-range variable, or [`BudgetExceeded`](#exn-budgetexceeded).

### <a name="val-minimize"></a>`minimize`

```sml
val minimize : state * lin -> bool
```

`minimize (st, lin)` constrains `lin` to its infimum when finite and attained, returning `true` iff attained.

### <a name="val-maximize"></a>`maximize`

```sml
val maximize : state * lin -> bool
```

`maximize (st, lin)` constrains `lin` to its supremum when finite and attained, returning `true` iff attained.

### <a name="val-bbinf"></a>`bbInf`

```sml
val bbInf : state * var list * lin * F.num -> (F.num * (var * F.num) list) option
```

`bbInf (st, intVars, lin, eps)` minimizes `lin` with `intVars` constrained to integers by branch-and-bound.

Prunes branches whose LP lower bound is within `eps` of the current
incumbent. Returns `SOME (bestVal, assignment)` with integer values for
`intVars`, or `NONE` if the mixed-integer problem is infeasible or
unbounded. Restores `st` before returning.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if an input or `eps` is non-finite, [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) on
out-of-range variable, or [`BudgetExceeded`](#exn-budgetexceeded) if [`defaultBudget`](#val-defaultbudget) is exceeded.

### <a name="val-bbinfwithbudget"></a>`bbInfWithBudget`

```sml
val bbInfWithBudget : budget -> state * var list * lin * F.num -> (F.num * (var * F.num) list) option
```

`bbInfWithBudget budget (st, intVars, lin, eps)` minimizes `lin` under `budget`.

Behaves like [`bbInf`](#val-bbinf) under explicit resource limits `budget`, restoring
`st` before returning or raising [`BudgetExceeded`](#exn-budgetexceeded).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `budget` has negative fields or an input is non-finite,
[`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) on out-of-range variable, or [`BudgetExceeded`](#exn-budgetexceeded).

### <a name="val-project"></a>`project`

```sml
val project : state * var list -> (lin * rel) list
```

`project (st, keepVars)` eliminates all variables outside `keepVars` and removes redundant constraints.

Uses Gaussian elimination for equalities, Fourier-Motzkin elimination for
inequalities, implicit-equality detection, and entailment-based redundancy
removal. Does not modify `st`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) on out-of-range variable, or [`BudgetExceeded`](#exn-budgetexceeded) if
[`defaultBudget`](#val-defaultbudget) is exceeded.

### <a name="val-projectwithbudget"></a>`projectWithBudget`

```sml
val projectWithBudget : budget -> state * var list -> (lin * rel) list
```

`projectWithBudget budget (st, keepVars)` projects `st` onto `keepVars`
under explicit resource limits `budget` without modifying `st`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `budget` has negative fields, [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) on
out-of-range variable, or [`BudgetExceeded`](#exn-budgetexceeded).

---

<sub>Generated by runedoc from lib/simplex/simplex\_sig.sml; do not edit.</sub>
