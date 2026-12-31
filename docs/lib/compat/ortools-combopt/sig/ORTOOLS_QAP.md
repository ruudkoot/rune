# signature ORTOOLS_QAP

[Google OR-Tools Combinatorial OR Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_QAP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/combopt/ortools\_qap\_sig.sml](../../../../../lib/compat/ortools/combopt/ortools_qap_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_QAP
structure OrToolsQap :> ORTOOLS_QAP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsQap`](../str/OrToolsQap.md) | Shallow vendor-isolated Google OR-Tools v10.0 QAPLIB and QAP facade. | [lib/compat/ortools/combopt/ortools\_qap.sml](../../../../../lib/compat/ortools/combopt/ortools_qap.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 QAPLIB and QAP facade.

Provides pure immutable adapters mirroring OR-Tools `ReadQapProblemOrDie`
paired with exact CP-SAT/MILP and Robust Tabu Search solvers, delegating
100% to [`Qap`](../../../math/combopt/str/Qap.md), [`CombOptCodec`](../../../math/combopt/str/CombOptCodec.md), and [`CombOptIo`](../../../math/combopt-io/str/CombOptIo.md).

**Equivalents** Google OR-Tools v10.0 `ortools/util/qap_reader.h` (`QapProblem`).

## Interface

<pre>
signature ORTOOLS_QAP =
sig
  datatype <a href="#type-status">status</a> = datatype Qap.status
  type <a href="#type-qap_problem">qap_problem</a> = Qap.problem
  type <a href="#type-qap_solution">qap_solution</a> = Qap.solution
  val <a href="#val-parseqap">parseQap</a> : string -&gt; qap_problem
  val <a href="#val-readqapfile">readQapFile</a> : string -&gt; qap_problem
  val <a href="#val-solveexact">solveExact</a> : qap_problem -&gt; qap_solution
  val <a href="#val-solveexactmilp">solveExactMilp</a> : qap_problem -&gt; qap_solution
  val <a href="#val-solvetabu">solveTabu</a> : int -&gt; qap_problem -&gt; qap_solution
  val <a href="#val-solvetabuwithrng">solveTabuWithRng</a> : int -&gt; Random.gen -&gt; qap_problem -&gt; qap_solution * Random.gen
  val <a href="#val-evaluate">evaluate</a> : qap_problem * int vector -&gt; IntInf.int
  val <a href="#val-checksolution">checkSolution</a> : qap_problem * qap_solution -&gt; Qap.check_report
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status = datatype Qap.status
```

Termination status replicated from [`Qap.status`](../../../math/combopt/sig/QAP.md#type-status).

### <a name="type-qap_problem"></a>`qap_problem`

```sml
type qap_problem = Qap.problem
```

QAPLIB problem aliasing [`Qap.problem`](../../../math/combopt/sig/QAP.md#type-problem).

### <a name="type-qap_solution"></a>`qap_solution`

```sml
type qap_solution = Qap.solution
```

QAP solution aliasing [`Qap.solution`](../../../math/combopt/sig/QAP.md#type-solution).

### <a name="val-parseqap"></a>`parseQap`

```sml
val parseQap : string -> qap_problem
```

`parseQap text` parses QAPLIB text format under [`CombOptLimits.default`](../../../math/combopt/sig/COMBOPT_LIMITS.md#val-default).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on malformed text or exceeded limits.

### <a name="val-readqapfile"></a>`readQapFile`

```sml
val readQapFile : string -> qap_problem
```

`readQapFile path` reads a plain or `.gz` QAPLIB file under [`CombOptLimits.default`](../../../math/combopt/sig/COMBOPT_LIMITS.md#val-default).

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on malformed text or exceeded limits.

### <a name="val-solveexact"></a>`solveExact`

```sml
val solveExact : qap_problem -> qap_solution
```

`solveExact prob` solves QAP `prob` to exact optimality via [`Qap.ExactCpSat`](../../../math/combopt/sig/QAP.md#con-exactcpsat).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid models or exceeded exact order limits.

### <a name="val-solveexactmilp"></a>`solveExactMilp`

```sml
val solveExactMilp : qap_problem -> qap_solution
```

`solveExactMilp prob` solves QAP `prob` to exact optimality via [`Qap.ExactMilp`](../../../math/combopt/sig/QAP.md#con-exactmilp).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid models or exceeded exact order limits.

### <a name="val-solvetabu"></a>`solveTabu`

```sml
val solveTabu : int -> qap_problem -> qap_solution
```

`solveTabu maxIters prob` runs deterministic Robust Tabu Search for up to `maxIters` iterations.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid options or models.

### <a name="val-solvetabuwithrng"></a>`solveTabuWithRng`

```sml
val solveTabuWithRng : int -> Random.gen -> qap_problem -> qap_solution * Random.gen
```

`solveTabuWithRng maxIters rng prob` runs Robust Tabu Search using explicit `rng`.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid options or models.

### <a name="val-evaluate"></a>`evaluate`

```sml
val evaluate : qap_problem * int vector -> IntInf.int
```

`evaluate (prob, perm)` computes the exact quadratic objective of `perm` on `prob`.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) with `InvalidIndex` if `perm` is not a valid bijection.

### <a name="val-checksolution"></a>`checkSolution`

```sml
val checkSolution : qap_problem * qap_solution -> Qap.check_report
```

`checkSolution (prob, sol)` independently verifies permutation validity and exact cost.

## See also

`QAP`, `COMBOPT_CODEC`, `COMBOPT_IO`

---

<sub>Generated by runedoc from lib/compat/ortools/combopt/ortools\_qap\_sig.sml; do not edit.</sub>
