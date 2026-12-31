# signature QAP

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **QAP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/math/combopt/qap\_sig.sml](../../../../../lib/math/combopt/qap_sig.sml) |

## Synopsis

```sml
signature QAP
structure Qap :> QAP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Qap`](../str/Qap.md) | Quadratic Assignment Problem (QAP) exact linearizations and Robust Tabu Search. | [lib/math/combopt/qap.sml](../../../../../lib/math/combopt/qap.sml) |

Quadratic Assignment Problem (QAP) exact linearizations and Robust Tabu Search.

Solves QAPLIB instances minimizing `sum_{i,j} F[i,j] * D[p[i], p[j]]` over
permutations `p` via exact Kaufman-Broeckx linearizations over [`CpSolver`](../../cpsat/str/CpSolver.md)
or [`OptMilp`](../../opt/str/OptMilp.md), deterministic steepest-descent 2-opt, and Taillard's Robust
Tabu Search with exact O(n) swap delta evaluation and verification.

**Equivalents** Google OR-Tools v10.0 `ortools/util/qap_reader.h` (`QapProblem`);
QAPLIB benchmarks; Taillard Robust Tabu Search.

## Interface

<pre>
signature QAP =
sig
  datatype <a href="#type-status">status</a> =
      <a href="#con-optimal">Optimal</a>
    | <a href="#con-feasible">Feasible</a>
    | <a href="#con-infeasible">Infeasible</a>
    | <a href="#con-limitreached">LimitReached</a>
  datatype <a href="#type-algorithm">algorithm</a> =
      <a href="#con-exactcpsat">ExactCpSat</a>
    | <a href="#con-exactmilp">ExactMilp</a>
    | <a href="#con-robusttabu">RobustTabu</a>
    | <a href="#con-twoopt">TwoOpt</a>
    | <a href="#con-auto">Auto</a>
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.name">name</a> : string,
    <a href="#fld-problem.n">n</a> : int,
    <a href="#fld-problem.weights">weights</a> : IntInf.int vector vector,
    <a href="#fld-problem.distances">distances</a> : IntInf.int vector vector,
    <a href="#fld-problem.bestknown">bestKnown</a> : IntInf.int option
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.algorithm">algorithm</a> : algorithm,
    <a href="#fld-options.maxiterations">maxIterations</a> : int,
    <a href="#fld-options.tabumintenure">tabuMinTenure</a> : int,
    <a href="#fld-options.tabumaxtenure">tabuMaxTenure</a> : int,
    <a href="#fld-options.numrestarts">numRestarts</a> : int,
    <a href="#fld-options.limits">limits</a> : CombOptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.permutation">permutation</a> : int vector,
    <a href="#fld-solution.cost">cost</a> : IntInf.int,
    <a href="#fld-solution.lowerbound">lowerBound</a> : IntInf.int option,
    <a href="#fld-solution.algorithmused">algorithmUsed</a> : algorithm,
    <a href="#fld-solution.iterations">iterations</a> : int
  }
  type <a href="#type-check_report">check_report</a> = {
    <a href="#fld-check_report.feasible">feasible</a> : bool,
    <a href="#fld-check_report.cost">cost</a> : IntInf.int,
    <a href="#fld-check_report.violations">violations</a> : string list
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-statustostring">statusToString</a> : status -&gt; string
  val <a href="#val-algorithmtostring">algorithmToString</a> : algorithm -&gt; string
  val <a href="#val-validateproblem">validateProblem</a> : CombOptLimits.t -&gt; problem -&gt; unit
  val <a href="#val-evaluate">evaluate</a> : problem * int vector -&gt; IntInf.int
  val <a href="#val-checksolution">checkSolution</a> : problem * int vector -&gt; check_report
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-solvewithrng">solveWithRng</a> : options -&gt; Random.gen -&gt; problem -&gt; solution * Random.gen
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status =
    Optimal
  | Feasible
  | Infeasible
  | LimitReached
```

Termination status of a QAP solve.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-optimal"></a>`Optimal` |  | Proven optimal facility-to-location permutation found. |
| <a name="con-feasible"></a>`Feasible` |  | Valid permutation found without optimality proof. |
| <a name="con-infeasible"></a>`Infeasible` |  | Problem could not be solved validly. |
| <a name="con-limitreached"></a>`LimitReached` |  | Iteration or solver budget exhausted before proving optimality. |

### <a name="type-algorithm"></a>`algorithm`

```sml
datatype algorithm =
    ExactCpSat
  | ExactMilp
  | RobustTabu
  | TwoOpt
  | Auto
```

QAP exact or heuristic solver selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exactcpsat"></a>`ExactCpSat` |  | Exact Kaufman-Broeckx linearization solved via `CpSolver`. |
| <a name="con-exactmilp"></a>`ExactMilp` |  | Exact Kaufman-Broeckx linearization solved via `OptMilp`. |
| <a name="con-robusttabu"></a>`RobustTabu` |  | Taillard's deterministic Robust Tabu Search with 2-opt moves. |
| <a name="con-twoopt"></a>`TwoOpt` |  | Deterministic steepest-descent 2-opt local search. |
| <a name="con-auto"></a>`Auto` |  | Selects [`ExactCpSat`](#con-exactcpsat) for small `n <= 7` and [`RobustTabu`](#con-robusttabu) for larger `n`. |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  name : string,
  n : int,
  weights : IntInf.int vector vector,
  distances : IntInf.int vector vector,
  bestKnown : IntInf.int option
}
```

Exact arbitrary-precision QAP instance aligned with QAPLIB.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.name"></a>`name` | `string` | Instance name. |
| <a name="fld-problem.n"></a>`n` | `int` | Number of facilities and locations (`n >= 0`). |
| <a name="fld-problem.weights"></a>`weights` | `IntInf.int vector vector` | `n x n` flow/weight matrix `F`. |
| <a name="fld-problem.distances"></a>`distances` | `IntInf.int vector vector` | `n x n` distance matrix `D`. |
| <a name="fld-problem.bestknown"></a>`bestKnown` | `IntInf.int option` | Optional published best known cost from QAPLIB. |

### <a name="type-options"></a>`options`

```sml
type options = {
  algorithm : algorithm,
  maxIterations : int,
  tabuMinTenure : int,
  tabuMaxTenure : int,
  numRestarts : int,
  limits : CombOptLimits.t
}
```

Configuration options for [`solve`](#val-solve) and [`solveWithRng`](#val-solvewithrng).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.algorithm"></a>`algorithm` | `algorithm` | Concrete solver or [`Auto`](#con-auto). |
| <a name="fld-options.maxiterations"></a>`maxIterations` | `int` | Maximum Tabu/2-opt/B&amp;B iterations (capped by `limits.maxIterations`). |
| <a name="fld-options.tabumintenure"></a>`tabuMinTenure` | `int` | Minimum tabu tenure (`0` uses `max(2, floor(0.9 n))`). |
| <a name="fld-options.tabumaxtenure"></a>`tabuMaxTenure` | `int` | Maximum tabu tenure (`0` uses `max(3, ceil(1.1 n))`). |
| <a name="fld-options.numrestarts"></a>`numRestarts` | `int` | Number of deterministic multi-start runs for heuristic solvers (`>= 1`). |
| <a name="fld-options.limits"></a>`limits` | `CombOptLimits.t` | Resource bounds including `maxQapN` and `maxIterations`. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  permutation : int vector,
  cost : IntInf.int,
  lowerBound : IntInf.int option,
  algorithmUsed : algorithm,
  iterations : int
}
```

QAP solution record carrying exact permutation and objective value.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solution.permutation"></a>`permutation` | `int vector` | Bijection `p` mapping facility `i` to location `p[i]`. |
| <a name="fld-solution.cost"></a>`cost` | `IntInf.int` | Exact quadratic cost `sum_{i,j} F[i,j] * D[p[i], p[j]]`. |
| <a name="fld-solution.lowerbound"></a>`lowerBound` | `IntInf.int option` | Proven exact lower bound when available. |
| <a name="fld-solution.algorithmused"></a>`algorithmUsed` | `algorithm` | Concrete algorithm executed. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Total iterations or search steps performed. |

### <a name="type-check_report"></a>`check_report`

```sml
type check_report = {
  feasible : bool,
  cost : IntInf.int,
  violations : string list
}
```

Independent bijection and cost verification report returned by [`checkSolution`](#val-checksolution).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-check_report.feasible"></a>`feasible` | `bool` | `true` iff `permutation` is a valid bijection on `0..n-1`. |
| <a name="fld-check_report.cost"></a>`cost` | `IntInf.int` | Exact recomputed quadratic objective value. |
| <a name="fld-check_report.violations"></a>`violations` | `string list` | Human-readable diagnostic messages if invalid. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default QAP options ([`Auto`](#con-auto), `maxIterations = 5000`, `numRestarts = 3`, [`CombOptLimits.default`](../sig/COMBOPT_LIMITS.md#val-default)).

### <a name="val-statustostring"></a>`statusToString`

```sml
val statusToString : status -> string
```

`statusToString st` returns the canonical uppercase status name of `st`.

### <a name="val-algorithmtostring"></a>`algorithmToString`

```sml
val algorithmToString : algorithm -> string
```

`algorithmToString alg` returns the canonical ASCII name of `alg`.

### <a name="val-validateproblem"></a>`validateProblem`

```sml
val validateProblem : CombOptLimits.t -> problem -> unit
```

`validateProblem lim prob` checks matrix dimensions and `#maxQapN lim` on `prob`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) with `InvalidModel` or `LimitExceeded`.

### <a name="val-evaluate"></a>`evaluate`

```sml
val evaluate : problem * int vector -> IntInf.int
```

`evaluate (prob, perm)` computes exact `sum_{i,j} F[i,j] * D[perm[i], perm[j]]`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) with `InvalidIndex` if `perm` is not a valid bijection on `0..n-1`.

### <a name="val-checksolution"></a>`checkSolution`

```sml
val checkSolution : problem * int vector -> check_report
```

`checkSolution (prob, perm)` independently verifies bijection validity and exact quadratic cost.

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` solves QAP `prob` deterministically using a fixed default RNG seed.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid options, malformed models, or exceeded limits.

### <a name="val-solvewithrng"></a>`solveWithRng`

```sml
val solveWithRng : options -> Random.gen -> problem -> solution * Random.gen
```

`solveWithRng opts rng prob` solves QAP `prob` using explicit `rng`, returning `(solution, rng')`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid options, malformed models, or exceeded limits.

## See also

[`COMBOPT_ERROR`](../sig/COMBOPT_ERROR.md), [`COMBOPT_LIMITS`](../sig/COMBOPT_LIMITS.md), `CP_SOLVER`, `OPT_MILP`

---

<sub>Generated by runedoc from lib/math/combopt/qap\_sig.sml; do not edit.</sub>
