# signature OPT_DISPATCH

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_DISPATCH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/combopt/opt\_dispatch\_sig.sml](../../../../../lib/math/combopt/opt_dispatch_sig.sml) |

## Synopsis

```sml
signature OPT_DISPATCH
structure OptDispatch :> OPT_DISPATCH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptDispatch`](../str/OptDispatch.md) | Multi-backend optimization dispatcher ([`OptDispatch`](../str/OptDispatch.md)) uniting all pure-SML solvers over `OptModel.t` with automatic backend routing, network-flow LP detection, IIS extraction, and immutable incremental warm-start sessions. | [lib/math/combopt/opt\_dispatch.sml](../../../../../lib/math/combopt/opt_dispatch.sml) |

Multi-backend optimization dispatcher ([`OptDispatch`](../str/OptDispatch.md)) uniting all pure-SML
solvers over [`OptModel.t`](../../opt/sig/OPT_MODEL.md#type-t) with automatic routing, IIS, and warm sessions.

Sits cleanly above `lib/math/opt`, `lib/math/cpsat`, and `lib/graph` to
dispatch [`OptModel.t`](../../opt/sig/OPT_MODEL.md#type-t) across Glop simplex, PDLP, IPM, branch-and-cut MILP,
CP-SAT, BOP, exact min-cost flow, QP, SOCP, SDP, NLP, and MINLP without
introducing cyclic dependencies or mutable handle state.

**Equivalents** Google OR-Tools v10.0 `ortools/math_opt/solvers`
(`glop_solver`, `pdlp_solver`, `cp_sat_solver`, `min_cost_flow_solver`).

## Contents

[Backend Selectors &amp; Configuration](#backend-selectors--configuration) &middot;
[Backend Introspection &amp; Classification](#backend-introspection--classification) &middot;
[Solving, Pluggable Backend &amp; IIS](#solving-pluggable-backend--iis) &middot;
[Immutable Incremental Sessions](#immutable-incremental-sessions)

## Interface

<pre>
signature OPT_DISPATCH =
sig
  datatype <a href="#type-backend">backend</a> =
      <a href="#con-backendauto">BackendAuto</a>
    | <a href="#con-backendglop">BackendGlop</a>
    | <a href="#con-backendpdlp">BackendPdlp</a>
    | <a href="#con-backendipm">BackendIpm</a>
    | <a href="#con-backendmilp">BackendMilp</a>
    | <a href="#con-backendcpsat">BackendCpSat</a>
    | <a href="#con-backendbop">BackendBop</a>
    | <a href="#con-backendmincostflow">BackendMinCostFlow</a>
    | <a href="#con-backendqp">BackendQp</a>
    | <a href="#con-backendsocp">BackendSocp</a>
    | <a href="#con-backendsdp">BackendSdp</a>
    | <a href="#con-backendnlp">BackendNlp</a>
    | <a href="#con-backendminlp">BackendMinlp</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.backend">backend</a> : backend,
    <a href="#fld-options.limits">limits</a> : OptLimits.t,
    <a href="#fld-options.cplimits">cpLimits</a> : CpSatLimits.t,
    <a href="#fld-options.maxtimesteps">maxTimeSteps</a> : int,
    <a href="#fld-options.maxconflicts">maxConflicts</a> : int,
    <a href="#fld-options.scalefactor">scaleFactor</a> : int,
    <a href="#fld-options.enablenetworkdetection">enableNetworkDetection</a> : bool,
    <a href="#fld-options.callback">callback</a> : (OptModel.callback_event -&gt; OptModel.callback_action) option
  }
  type <a href="#type-session">session</a>
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-backendname">backendName</a> : backend -&gt; string
  val <a href="#val-isnetworkflowlp">isNetworkFlowLp</a> : OptModel.t -&gt; bool
  val <a href="#val-selectbackend">selectBackend</a> : OptModel.t -&gt; backend
  val <a href="#val-solve">solve</a> : options -&gt; OptModel.t -&gt; OptModel.solution
  val <a href="#val-asbackend">asBackend</a> : options -&gt; OptModel.backend
  val <a href="#val-computeiis">computeIis</a> : options -&gt; OptModel.t -&gt; OptIis.iis
  val <a href="#val-newsession">newSession</a> : options -&gt; OptModel.t -&gt; session
  val <a href="#val-sessionmodel">sessionModel</a> : session -&gt; OptModel.t
  val <a href="#val-sessionbackend">sessionBackend</a> : session -&gt; backend
  val <a href="#val-solvesession">solveSession</a> : session -&gt; OptModel.solution * session
  val <a href="#val-updateandsolve">updateAndSolve</a> : OptModel.model_edit list * session -&gt; OptModel.solution * session
end
</pre>

## Backend Selectors &amp; Configuration

### <a name="type-backend"></a>`backend`

```sml
datatype backend =
    BackendAuto
  | BackendGlop
  | BackendPdlp
  | BackendIpm
  | BackendMilp
  | BackendCpSat
  | BackendBop
  | BackendMinCostFlow
  | BackendQp
  | BackendSocp
  | BackendSdp
  | BackendNlp
  | BackendMinlp
```

Pure-SML optimization solver backend selector for [`OptModel.t`](../../opt/sig/OPT_MODEL.md#type-t).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-backendauto"></a>`BackendAuto` |  | Automatically classify `OptModel.t` and pick the tightest solver backend. |
| <a name="con-backendglop"></a>`BackendGlop` |  | Revised dual/primal simplex LP solver (`OptLp`) with basis warm-start. |
| <a name="con-backendpdlp"></a>`BackendPdlp` |  | Matrix-free first-order PDHG solver (`OptPdlp`) for sparse LPs and diagonal QPs. |
| <a name="con-backendipm"></a>`BackendIpm` |  | Mehrotra predictor-corrector interior-point LP solver (`OptLp.Ipm`). |
| <a name="con-backendmilp"></a>`BackendMilp` |  | Branch-and-cut MILP solver (`OptMilp`) with indicators, SOS1/2, and callbacks. |
| <a name="con-backendcpsat"></a>`BackendCpSat` |  | LCG CP-SAT solver (`CpSolver`) with native indicator enforcement and SOS encodings. |
| <a name="con-backendbop"></a>`BackendBop` |  | Pure 0-1 linear integer portfolio optimizer (`Bop`). |
| <a name="con-backendmincostflow"></a>`BackendMinCostFlow` |  | Exact `IntInf.int` network-flow LP solver over `GraphFlowInt.minCostFlow`. |
| <a name="con-backendqp"></a>`BackendQp` |  | Sparse/dense quadratic programming solver (`OptQp`). |
| <a name="con-backendsocp"></a>`BackendSocp` |  | Second-order cone and convex QCQP solver (`OptSocp`). |
| <a name="con-backendsdp"></a>`BackendSdp` |  | Semidefinite and BMI-SDP solver (`OptSdp`). |
| <a name="con-backendnlp"></a>`BackendNlp` |  | Smooth nonlinear programming solver (`OptNlp`). |
| <a name="con-backendminlp"></a>`BackendMinlp` |  | Mixed-integer nonlinear and MIQP solver (`OptMinlp`). |

### <a name="type-options"></a>`options`

```sml
type options = {
  backend : backend,
  limits : OptLimits.t,
  cpLimits : CpSatLimits.t,
  maxTimeSteps : int,
  maxConflicts : int,
  scaleFactor : int,
  enableNetworkDetection : bool,
  callback : (OptModel.callback_event -> OptModel.callback_action) option
}
```

Configuration options and resource ceilings for multi-backend dispatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.backend"></a>`backend` | `backend` | Requested backend or [`BackendAuto`](#con-backendauto). |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation and iteration bounds for `lib/math/opt`. |
| <a name="fld-options.cplimits"></a>`cpLimits` | `CpSatLimits.t` | Resource and search ceilings for `CpSolver` and `Bop`. |
| <a name="fld-options.maxtimesteps"></a>`maxTimeSteps` | `int` | Maximum solver iterations or IIS checks (`> 0`). |
| <a name="fld-options.maxconflicts"></a>`maxConflicts` | `int` | Maximum CDCL/LCG conflicts for CP-SAT and BOP (`> 0`). |
| <a name="fld-options.scalefactor"></a>`scaleFactor` | `int` | Integer scaling factor for fractional CP-SAT/MCF terms (`> 0`). |
| <a name="fld-options.enablenetworkdetection"></a>`enableNetworkDetection` | `bool` | Allow [`BackendAuto`](#con-backendauto) to route pure network LPs to [`BackendMinCostFlow`](#con-backendmincostflow). |
| <a name="fld-options.callback"></a>`callback` | `(OptModel.callback_event -> OptModel.callback_action) option` | Optional pure functional MIP/LP solver callback. |

### <a name="type-session"></a>`session`

```sml
type session
```

Immutable incremental solve session caching model state and warm-start basis/primal hints.

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default dispatch options ([`BackendAuto`](#con-backendauto), network detection enabled, `scaleFactor = 1000`).

## Backend Introspection &amp; Classification

### <a name="val-backendname"></a>`backendName`

```sml
val backendName : backend -> string
```

`backendName b` returns the canonical lowercase identifier string for backend `b`.

### <a name="val-isnetworkflowlp"></a>`isNetworkFlowLp`

```sml
val isNetworkFlowLp : OptModel.t -> bool
```

`isNetworkFlowLp m` returns `true` iff `m` is a pure network-flow incidence LP with finite integral capacities.

Detects sign-normalizable incidence matrices where each column has at most
one `+1` and one `-1` after row sign normalization, linear objective, and
finite integral variable bounds and RHS values.

### <a name="val-selectbackend"></a>`selectBackend`

```sml
val selectBackend : OptModel.t -> backend
```

`selectBackend m` automatically classifies `m` and selects the recommended pure-SML backend.

Routes pure network-flow LPs to [`BackendMinCostFlow`](#con-backendmincostflow), huge sparse LPs to
[`BackendPdlp`](#con-backendpdlp), general LPs to [`BackendGlop`](#con-backendglop), pure 0-1 MIPs to [`BackendBop`](#con-backendbop),
pure integer/indicator/SOS models to [`BackendCpSat`](#con-backendcpsat), mixed continuous MILPs
to [`BackendMilp`](#con-backendmilp), and conic/nonlinear models to their matching engines.

## Solving, Pluggable Backend &amp; IIS

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> OptModel.t -> OptModel.solution
```

`solve opts m` validates `opts` and solves `m` using the configured or auto-selected backend.

**Equivalents** Google OR-Tools `MathOpt` (`Solve`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `UnsupportedProblemClass`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-asbackend"></a>`asBackend`

```sml
val asBackend : options -> OptModel.backend
```

`asBackend opts` constructs an acyclic [`OptModel.backend`](../../opt/sig/OPT_MODEL.md#type-backend) adapter record for [`OptModel.solveWithBackend`](../../opt/sig/OPT_MODEL.md#val-solvewithbackend).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig` or `LimitExceeded`) if `opts` is invalid.

### <a name="val-computeiis"></a>`computeIis`

```sml
val computeIis : options -> OptModel.t -> OptIis.iis
```

`computeIis opts m` extracts a verified minimal or bounded infeasible subsystem for `m`.

Uses [`OptIis.compute`](../../opt/sig/OPT_IIS.md#val-compute) for LP and mixed continuous MILP models, and CP-SAT
assumption-based UNSAT core extraction with minimality filtering for pure
integer and CP-SAT models.

**Equivalents** Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystem`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `UnsupportedProblemClass`, or `LimitExceeded`).

## Immutable Incremental Sessions

### <a name="val-newsession"></a>`newSession`

```sml
val newSession : options -> OptModel.t -> session
```

`newSession opts m` validates `opts` and creates an immutable incremental session for `m`.

**Equivalents** Google OR-Tools `MathOpt` (`NewIncrementalSolver`).

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig` or `LimitExceeded`) if `opts` is invalid.

### <a name="val-sessionmodel"></a>`sessionModel`

```sml
val sessionModel : session -> OptModel.t
```

`sessionModel sess` returns the current immutable [`OptModel.t`](../../opt/sig/OPT_MODEL.md#type-t) held by `sess`.

### <a name="val-sessionbackend"></a>`sessionBackend`

```sml
val sessionBackend : session -> backend
```

`sessionBackend sess` returns the resolved concrete backend currently active for `sess`.

### <a name="val-solvesession"></a>`solveSession`

```sml
val solveSession : session -> OptModel.solution * session
```

`solveSession sess` solves the session's model reusing cached warm-start state, returning `(sol, sess')`.

Updates the cached simplex basis, primal solution, and dual vector inside
the returned immutable `sess'` with zero exposed mutable references.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on model validation, class mismatch, or limit failures.

### <a name="val-updateandsolve"></a>`updateAndSolve`

```sml
val updateAndSolve : OptModel.model_edit list * session -> OptModel.solution * session
```

`updateAndSolve (edits, sess)` applies `edits` via [`OptModel.applyEdits`](../../opt/sig/OPT_MODEL.md#val-applyedits) and re-solves with warm-start reuse.

Preserves compatible simplex basis and primal/dual warm hints across
variable/constraint additions, bound updates, and objective edits.

**Equivalents** Google OR-Tools `MathOpt` incremental `Update` and `Solve`.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on invalid edits, model validation, class mismatch, or limit failures.

## See also

`OPT_MODEL`, `OPT_IIS`, `OPT_LP`, `OPT_PDLP`, `OPT_MILP`, `CP_SOLVER`, `BOP`, `GRAPH_FLOW_INT`

---

<sub>Generated by runedoc from lib/math/combopt/opt\_dispatch\_sig.sml; do not edit.</sub>
