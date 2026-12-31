# signature OPT_IIS

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_IIS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_iis\_sig.sml](../../../../../lib/math/opt/opt_iis_sig.sml) |

## Synopsis

```sml
signature OPT_IIS
structure OptIis :> OPT_IIS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptIis`](../str/OptIis.md) | Irreducible Infeasible Subsystem (IIS) extraction and independent verifier for LP and MILP [`OptModel.t`](../sig/OPT_MODEL.md#type-t) models. | [lib/math/opt/opt\_iis.sml](../../../../../lib/math/opt/opt_iis.sml) |

Irreducible Infeasible Subsystem (IIS) extraction and verification for LP
and MILP [`OptModel.t`](../sig/OPT_MODEL.md#type-t) models.

Uses Farkas infeasibility ray support pruning followed by deletion filtering
to isolate a provably minimal infeasible subset of variable bounds, linear
constraints, and indicator constraints, matching OR-Tools MathOpt
`ComputeInfeasibleSubsystem`.

**Equivalents** Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystem`,
`infeasible_subsystem.proto`); Gurobi `computeIIS`; CPLEX Conflict Refiner.

## Interface

<pre>
signature OPT_IIS =
sig
  datatype <a href="#type-bound_side">bound_side</a> =
      <a href="#con-lowerbound">LowerBound</a>
    | <a href="#con-upperbound">UpperBound</a>
    | <a href="#con-bothbounds">BothBounds</a>
  type <a href="#type-iis">iis</a> = {
    <a href="#fld-iis.isinfeasible">isInfeasible</a> : bool,
    <a href="#fld-iis.isminimal">isMinimal</a> : bool,
    <a href="#fld-iis.varbounds">varBounds</a> : (int * bound_side) list,
    <a href="#fld-iis.lincons">linCons</a> : int list,
    <a href="#fld-iis.indicatorcons">indicatorCons</a> : int list,
    <a href="#fld-iis.iterations">iterations</a> : int
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.maxiter">maxIter</a> : int,
    <a href="#fld-options.limits">limits</a> : OptLimits.t
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-compute">compute</a> : options -&gt; OptModel.t -&gt; iis
  val <a href="#val-verifyiis">verifyIis</a> : OptModel.t * iis -&gt; bool
end
</pre>

### <a name="type-bound_side"></a>`bound_side`

```sml
datatype bound_side =
    LowerBound
  | UpperBound
  | BothBounds
```

Bound side included in an infeasible subsystem for a decision variable.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lowerbound"></a>`LowerBound` |  | Only the finite lower bound `x_j >= lower_j` is in the IIS. |
| <a name="con-upperbound"></a>`UpperBound` |  | Only the finite upper bound `x_j <= upper_j` is in the IIS. |
| <a name="con-bothbounds"></a>`BothBounds` |  | Both lower and upper bounds `lower_j <= x_j <= upper_j` are in the IIS. |

### <a name="type-iis"></a>`iis`

```sml
type iis = {
  isInfeasible : bool,
  isMinimal : bool,
  varBounds : (int * bound_side) list,
  linCons : int list,
  indicatorCons : int list,
  iterations : int
}
```

Certified infeasible subsystem naming essential variable bounds, linear constraints, and indicators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iis.isinfeasible"></a>`isInfeasible` | `bool` | `true` iff the model was proven infeasible. |
| <a name="fld-iis.isminimal"></a>`isMinimal` | `bool` | `true` iff removing any single member yields a feasible subproblem. |
| <a name="fld-iis.varbounds"></a>`varBounds` | `(int * bound_side) list` | Sorted `(varIdx, side)` variable bounds belonging to the IIS. |
| <a name="fld-iis.lincons"></a>`linCons` | `int list` | Sorted linear constraint indices (`0..numLinCons-1`) in the IIS. |
| <a name="fld-iis.indicatorcons"></a>`indicatorCons` | `int list` | Sorted indicator constraint indices (`0..numInds-1`) in the IIS. |
| <a name="fld-iis.iterations"></a>`iterations` | `int` | Total LP/MILP feasibility checks performed during extraction. |

### <a name="type-options"></a>`options`

```sml
type options = {
  maxIter : int,
  limits : OptLimits.t
}
```

Configuration options and resource limits for IIS extraction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.maxiter"></a>`maxIter` | `int` | Maximum number of deletion-filter feasibility checks (`> 0`). |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation and solver resource bounds enforced on subproblems. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default IIS options (`maxIter = 500`, `limits = OptLimits.default`).

### <a name="val-compute"></a>`compute`

```sml
val compute : options -> OptModel.t -> iis
```

`compute opts m` computes a certified infeasible subsystem for LP or MILP model `m`.

For LP models, Farkas ray support from [`OptLp`](../str/OptLp.md) immediately prunes the active
set before deletion filtering verifies minimality. For MILP models, deletion
filtering over [`OptMilp`](../str/OptMilp.md) isolates a minimal infeasible set of bounds, linear
constraints, and indicator constraints. Returns `isInfeasible = false` with
empty lists when `m` is feasible.

**Equivalents** Google OR-Tools `MathOpt.ComputeInfeasibleSubsystem`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `UnsupportedProblemClass`, or `LimitExceeded`).

### <a name="val-verifyiis"></a>`verifyIis`

```sml
val verifyIis : OptModel.t * iis -> bool
```

`verifyIis (m, iis)` independently checks that `iis` is infeasible and minimal if claimed.

When `isInfeasible = false`, verifies that `m` is feasible and `iis` lists are
empty. When `isInfeasible = true`, verifies that the named subset is infeasible
and, if `isMinimal = true`, that removing any single constraint or variable
bound side restores feasibility.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass`) if `m` is neither LP nor MILP.

## See also

[`OPT_MODEL`](../sig/OPT_MODEL.md), [`OPT_LP`](../sig/OPT_LP.md), [`OPT_MILP`](../sig/OPT_MILP.md), [`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md)

---

<sub>Generated by runedoc from lib/math/opt/opt\_iis\_sig.sml; do not edit.</sub>
