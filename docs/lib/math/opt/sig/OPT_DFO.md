# signature OPT_DFO

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_DFO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_dfo\_sig.sml](../../../../../lib/math/opt/opt_dfo_sig.sml) |

## Synopsis

```sml
signature OPT_DFO
structure OptDfo :> OPT_DFO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptDfo`](../str/OptDfo.md) | Derivative-free optimization (DFO) solvers: Powell NEWUOA, Powell BOBYQA (`e04jd`/`e04je`), Powell COBYLA, Cartis-Fiala-Marten-Roberts DFO-LS (`e04ff`/`e04fg`), and Nelder-Mead (`e04cb`). | [lib/math/opt/opt\_dfo.sml](../../../../../lib/math/opt/opt_dfo.sml) |

Derivative-free optimization (DFO) solvers requiring zero derivatives:
\- Powell [`newuoa`](#val-newuoa) (unconstrained quadratic-interpolation trust region),
\- Powell [`bobyqa`](#val-bobyqa) (`e04jd`/`e04je`, bound-constrained quadratic-interpolation
  trust region with TRSBOX active-set trust-region subproblem),
\- Powell [`cobyla`](#val-cobyla) (linear-interpolation trust region for nonlinearly
  constrained derivative-free optimization),
\- Cartis-Fiala-Marten-Roberts [`dfoLs`](#val-dfols) (`e04ff`/`e04fg`, derivative-free
  Gauss-Newton trust region for bound-constrained nonlinear least squares),
\- Nelder-Mead simplex search ([`nelderMead`](#val-neldermead), `e04cb`).

**Equivalents** NAG Mark 31.1 `E04` (`e04jd`/`e04je` BOBYQA, `e04ff`/`e04fg`
DFO-LS, `e04cb` Nelder-Mead); Powell `NEWUOA`, `BOBYQA`, `COBYLA`;
`DFO-LS`; SciPy `scipy.optimize.minimize` (`COBYLA`, `Nelder-Mead`).

## Interface

<pre>
signature OPT_DFO =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.rhobeg">rhoBeg</a> : real,
    <a href="#fld-options.rhoend">rhoEnd</a> : real,
    <a href="#fld-options.numinterp">numInterp</a> : int option,
    <a href="#fld-options.maxfuncevals">maxFuncEvals</a> : int,
    <a href="#fld-options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.objval">objVal</a> : real,
    <a href="#fld-solution.x">x</a> : RealVector.vector,
    <a href="#fld-solution.primalres">primalRes</a> : real,
    <a href="#fld-solution.funcevals">funcEvals</a> : int,
    <a href="#fld-solution.iterations">iterations</a> : int
  }
  type <a href="#type-ls_solution">ls_solution</a> = {
    <a href="#fld-ls_solution.status">status</a> : status,
    <a href="#fld-ls_solution.cost">cost</a> : real,
    <a href="#fld-ls_solution.x">x</a> : RealVector.vector,
    <a href="#fld-ls_solution.residuals">residuals</a> : RealVector.vector,
    <a href="#fld-ls_solution.primalres">primalRes</a> : real,
    <a href="#fld-ls_solution.funcevals">funcEvals</a> : int,
    <a href="#fld-ls_solution.iterations">iterations</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-newuoa">newuoa</a> : options -&gt; {
    <a href="#fld-newuoa.sense">sense</a> : sense,
    <a href="#fld-newuoa.x0">x0</a> : RealVector.vector,
    <a href="#fld-newuoa.evalobj">evalObj</a> : RealVector.vector -&gt; real
  } -&gt; solution
  val <a href="#val-bobyqa">bobyqa</a> : options -&gt; {
    <a href="#fld-bobyqa.sense">sense</a> : sense,
    <a href="#fld-bobyqa.x0">x0</a> : RealVector.vector,
    <a href="#fld-bobyqa.collower">colLower</a> : RealVector.vector,
    <a href="#fld-bobyqa.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-bobyqa.evalobj">evalObj</a> : RealVector.vector -&gt; real
  } -&gt; solution
  val <a href="#val-cobyla">cobyla</a> : options -&gt; {
    <a href="#fld-cobyla.sense">sense</a> : sense,
    <a href="#fld-cobyla.x0">x0</a> : RealVector.vector,
    <a href="#fld-cobyla.collower">colLower</a> : RealVector.vector,
    <a href="#fld-cobyla.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-cobyla.conlower">conLower</a> : RealVector.vector,
    <a href="#fld-cobyla.conupper">conUpper</a> : RealVector.vector,
    <a href="#fld-cobyla.evalobj">evalObj</a> : RealVector.vector -&gt; real,
    <a href="#fld-cobyla.evalcon">evalCon</a> : RealVector.vector -&gt; RealVector.vector
  } -&gt; solution
  val <a href="#val-dfols">dfoLs</a> : options -&gt; {
    <a href="#fld-dfols.x0">x0</a> : RealVector.vector,
    <a href="#fld-dfols.collower">colLower</a> : RealVector.vector,
    <a href="#fld-dfols.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-dfols.m">m</a> : int,
    <a href="#fld-dfols.evalres">evalRes</a> : RealVector.vector -&gt; RealVector.vector
  } -&gt; ls_solution
  val <a href="#val-neldermead">nelderMead</a> : options -&gt; {
    <a href="#fld-neldermead.sense">sense</a> : sense,
    <a href="#fld-neldermead.x0">x0</a> : RealVector.vector,
    <a href="#fld-neldermead.step">step</a> : RealVector.vector option,
    <a href="#fld-neldermead.evalobj">evalObj</a> : RealVector.vector -&gt; real
  } -&gt; solution
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status = datatype OptLp.status
```

Solver termination outcome shared with [`OptLp.status`](../sig/OPT_LP.md#type-status).

### <a name="type-sense"></a>`sense`

```sml
datatype sense = datatype OptLp.sense
```

Optimization direction shared with [`OptLp.sense`](../sig/OPT_LP.md#type-sense).

### <a name="type-options"></a>`options`

```sml
type options = {
  rhoBeg : real,
  rhoEnd : real,
  numInterp : int option,
  maxFuncEvals : int,
  limits : OptLimits.t
}
```

Configuration options shared across derivative-free trust-region and simplex solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.rhobeg"></a>`rhoBeg` | `real` | Initial trust-region radius or simplex step size (`> rhoEnd > 0.0`). |
| <a name="fld-options.rhoend"></a>`rhoEnd` | `real` | Final termination trust-region radius (`> 0.0`). |
| <a name="fld-options.numinterp"></a>`numInterp` | `int option` | Optional interpolation point count for [`newuoa`](#val-newuoa)/[`bobyqa`](#val-bobyqa) (defaults to `2*n + 1`). |
| <a name="fld-options.maxfuncevals"></a>`maxFuncEvals` | `int` | Maximum objective or residual evaluations (`> 0`). |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension and evaluation limits. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  objVal : real,
  x : RealVector.vector,
  primalRes : real,
  funcEvals : int,
  iterations : int
}
```

Solution record returned by [`newuoa`](#val-newuoa), [`bobyqa`](#val-bobyqa), [`cobyla`](#val-cobyla), and [`nelderMead`](#val-neldermead).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solution.objval"></a>`objVal` | `real` | Best objective value found at `x`. |
| <a name="fld-solution.x"></a>`x` | `RealVector.vector` | Best parameter vector of length `n`. |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Maximum bound or nonlinear constraint violation at `x`. |
| <a name="fld-solution.funcevals"></a>`funcEvals` | `int` | Total objective evaluations performed. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Total trust-region or simplex iterations performed. |

### <a name="type-ls_solution"></a>`ls_solution`

```sml
type ls_solution = {
  status : status,
  cost : real,
  x : RealVector.vector,
  residuals : RealVector.vector,
  primalRes : real,
  funcEvals : int,
  iterations : int
}
```

Solution record returned by derivative-free Gauss-Newton [`dfoLs`](#val-dfols).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ls_solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-ls_solution.cost"></a>`cost` | `real` | Final least-squares cost `0.5 * \|\|r(x)\|\|_2^2`. |
| <a name="fld-ls_solution.x"></a>`x` | `RealVector.vector` | Optimal parameter vector of length `n`. |
| <a name="fld-ls_solution.residuals"></a>`residuals` | `RealVector.vector` | Residual vector `r(x)` of length `m`. |
| <a name="fld-ls_solution.primalres"></a>`primalRes` | `real` | Maximum bound violation at `x`. |
| <a name="fld-ls_solution.funcevals"></a>`funcEvals` | `int` | Total residual vector evaluations performed. |
| <a name="fld-ls_solution.iterations"></a>`iterations` | `int` | Total trust-region iterations performed. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default DFO options (`rhoBeg = 0.5`, `rhoEnd = 1e~6`, `numInterp = NONE`, `maxFuncEvals = 5000`).

### <a name="val-newuoa"></a>`newuoa`

```sml
val newuoa : options -> {
  sense : sense,
  x0 : RealVector.vector,
  evalObj : RealVector.vector -> real
} -> solution
```

`newuoa opts prob` minimizes or maximizes smooth unconstrained `prob` via Powell's NEWUOA.

**Equivalents** Powell (2006) `NEWUOA`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newuoa.sense"></a>`sense` | `sense` |  |
| <a name="fld-newuoa.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-newuoa.evalobj"></a>`evalObj` | `RealVector.vector -> real` |  |

### <a name="val-bobyqa"></a>`bobyqa`

```sml
val bobyqa : options -> {
  sense : sense,
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  evalObj : RealVector.vector -> real
} -> solution
```

`bobyqa opts prob` solves bound-constrained derivative-free `prob` via Powell's BOBYQA.

**Equivalents** NAG `e04jd` / `e04je` (`nag_opt_handle_solve_dfno`); Powell (2009) `BOBYQA`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bobyqa.sense"></a>`sense` | `sense` |  |
| <a name="fld-bobyqa.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-bobyqa.collower"></a>`colLower` | `RealVector.vector` |  |
| <a name="fld-bobyqa.colupper"></a>`colUpper` | `RealVector.vector` |  |
| <a name="fld-bobyqa.evalobj"></a>`evalObj` | `RealVector.vector -> real` |  |

### <a name="val-cobyla"></a>`cobyla`

```sml
val cobyla : options -> {
  sense : sense,
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  conLower : RealVector.vector,
  conUpper : RealVector.vector,
  evalObj : RealVector.vector -> real,
  evalCon : RealVector.vector -> RealVector.vector
} -> solution
```

`cobyla opts prob` solves nonlinearly constrained derivative-free `prob` via Powell's COBYLA.

**Equivalents** Powell (1994) `COBYLA`; SciPy `scipy.optimize.minimize(method="COBYLA")`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cobyla.sense"></a>`sense` | `sense` |  |
| <a name="fld-cobyla.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-cobyla.collower"></a>`colLower` | `RealVector.vector` |  |
| <a name="fld-cobyla.colupper"></a>`colUpper` | `RealVector.vector` |  |
| <a name="fld-cobyla.conlower"></a>`conLower` | `RealVector.vector` |  |
| <a name="fld-cobyla.conupper"></a>`conUpper` | `RealVector.vector` |  |
| <a name="fld-cobyla.evalobj"></a>`evalObj` | `RealVector.vector -> real` |  |
| <a name="fld-cobyla.evalcon"></a>`evalCon` | `RealVector.vector -> RealVector.vector` |  |

### <a name="val-dfols"></a>`dfoLs`

```sml
val dfoLs : options -> {
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  m : int,
  evalRes : RealVector.vector -> RealVector.vector
} -> ls_solution
```

`dfoLs opts prob` solves bound-constrained derivative-free NLLS `min 0.5 ||r(x)||_2^2` via DFO-LS.

**Equivalents** NAG `e04ff` / `e04fg` (`nag_opt_handle_solve_dfo_ls`); Cartis et al. (2019) `DFO-LS`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dfols.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-dfols.collower"></a>`colLower` | `RealVector.vector` |  |
| <a name="fld-dfols.colupper"></a>`colUpper` | `RealVector.vector` |  |
| <a name="fld-dfols.m"></a>`m` | `int` |  |
| <a name="fld-dfols.evalres"></a>`evalRes` | `RealVector.vector -> RealVector.vector` |  |

### <a name="val-neldermead"></a>`nelderMead`

```sml
val nelderMead : options -> {
  sense : sense,
  x0 : RealVector.vector,
  step : RealVector.vector option,
  evalObj : RealVector.vector -> real
} -> solution
```

`nelderMead opts prob` solves unconstrained derivative-free `prob` via Nelder-Mead simplex search.

**Equivalents** NAG `e04cb` (`nag_opt_simplex`); SciPy `scipy.optimize.minimize(method="Nelder-Mead")`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-neldermead.sense"></a>`sense` | `sense` |  |
| <a name="fld-neldermead.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-neldermead.step"></a>`step` | `RealVector.vector option` |  |
| <a name="fld-neldermead.evalobj"></a>`evalObj` | `RealVector.vector -> real` |  |

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_NLS`](../sig/OPT_NLS.md), [`OPT_SOCP`](../sig/OPT_SOCP.md)

---

<sub>Generated by runedoc from lib/math/opt/opt\_dfo\_sig.sml; do not edit.</sub>
