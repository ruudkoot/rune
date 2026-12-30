# signature PDE_2D_MOL

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **PDE_2D_MOL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/math/pde/pde\_2d\_mol\_sig.sml](../../../../../lib/math/pde/pde_2d_mol_sig.sml) |

## Synopsis

```sml
signature PDE_2D_MOL
structure Pde2dMol :> PDE_2D_MOL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Pde2dMol`](../str/Pde2dMol.md) | 2D time-dependent parabolic and convection-diffusion Method of Lines solver with Trompert-Verwer Adaptive Local Uniform Grid Refinement (ALUGR) nested patches coupled to implicit BDF2 and Rosenbrock2 time stepping over `SparseLu`. | [lib/math/pde/pde\_2d\_mol.sml](../../../../../lib/math/pde/pde_2d_mol.sml) |

2D time-dependent parabolic and convection-diffusion Method of Lines solver
with Trompert-Verwer Adaptive Local Uniform Grid Refinement (ALUGR) nested
patches coupled to implicit BDF2 and Rosenbrock time stepping over [`SparseLu`](../../../sparse/str/SparseLu.md).

**Equivalents** NAG Mark 31.1 `D03` (`d03ra`, `d03rb`).

## Contents

[Boundary, time-stepper, and patch types](#boundary-time-stepper-and-patch-types)

## Interface

<pre>
signature PDE_2D_MOL =
sig
  datatype <a href="#type-bc_2d">bc_2d</a> =
      <a href="#con-dirichlet2d">Dirichlet2d</a> of real * real * real -&gt; RealVector.vector
    | <a href="#con-neumann2d">Neumann2d</a> of real * real * real -&gt; RealVector.vector
    | <a href="#con-robin2d">Robin2d</a> of real * real * real -&gt; {
        alpha : RealVector.vector,
        beta : RealVector.vector,
        gamma : RealVector.vector
      }
  datatype <a href="#type-time_method">time_method</a> =
      <a href="#con-bdf2">Bdf2</a>
    | <a href="#con-rosenbrock2">Rosenbrock2</a>
  type <a href="#type-grid_patch">grid_patch</a> = {
    <a href="#fld-grid_patch.level">level</a> : int,
    <a href="#fld-grid_patch.xmin">xMin</a> : real,
    <a href="#fld-grid_patch.xmax">xMax</a> : real,
    <a href="#fld-grid_patch.ymin">yMin</a> : real,
    <a href="#fld-grid_patch.ymax">yMax</a> : real,
    <a href="#fld-grid_patch.nx">nx</a> : int,
    <a href="#fld-grid_patch.ny">ny</a> : int,
    <a href="#fld-grid_patch.hx">hx</a> : real,
    <a href="#fld-grid_patch.hy">hy</a> : real,
    <a href="#fld-grid_patch.values">values</a> : Tensor.f64
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.method">method</a> : time_method,
    <a href="#fld-options.numsteps">numSteps</a> : int,
    <a href="#fld-options.maxlevels">maxLevels</a> : int,
    <a href="#fld-options.spacetol">spaceTol</a> : real,
    <a href="#fld-options.newtontol">newtonTol</a> : real,
    <a href="#fld-options.maxnewtoniter">maxNewtonIter</a> : int,
    <a href="#fld-options.limits">limits</a> : PdeLimits.t option
  }
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.numpde">numPde</a> : int,
    <a href="#fld-problem.xmin">xMin</a> : real,
    <a href="#fld-problem.xmax">xMax</a> : real,
    <a href="#fld-problem.ymin">yMin</a> : real,
    <a href="#fld-problem.ymax">yMax</a> : real,
    <a href="#fld-problem.nx">nx</a> : int,
    <a href="#fld-problem.ny">ny</a> : int,
    <a href="#fld-problem.t0">t0</a> : real,
    <a href="#fld-problem.t1">t1</a> : real,
    <a href="#fld-problem.pde">pde</a> : {
      x : real,
      y : real,
      t : real,
      u : RealVector.vector,
      ux : RealVector.vector,
      uy : RealVector.vector,
      uxx : RealVector.vector,
      uyy : RealVector.vector
    } -&gt; RealVector.vector,
    <a href="#fld-problem.u0">u0</a> : real * real -&gt; RealVector.vector,
    <a href="#fld-problem.leftbc">leftBc</a> : bc_2d,
    <a href="#fld-problem.rightbc">rightBc</a> : bc_2d,
    <a href="#fld-problem.bottombc">bottomBc</a> : bc_2d,
    <a href="#fld-problem.topbc">topBc</a> : bc_2d
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.method">method</a> : time_method,
    <a href="#fld-solution.t0">t0</a> : real,
    <a href="#fld-solution.tend">tEnd</a> : real,
    <a href="#fld-solution.numpde">numPde</a> : int,
    <a href="#fld-solution.basegrid">baseGrid</a> : grid_patch,
    <a href="#fld-solution.patches">patches</a> : grid_patch vector,
    <a href="#fld-solution.maxlevelused">maxLevelUsed</a> : int,
    <a href="#fld-solution.steps">steps</a> : int,
    <a href="#fld-solution.evalat">evalAt</a> : real * real -&gt; RealVector.vector
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-continue">continue</a> : options -&gt; solution -&gt; {<a href="#fld-continue.t1">t1</a> : real, <a href="#fld-continue.prob">prob</a> : problem} -&gt; solution
end
</pre>

## Boundary, time-stepper, and patch types

### <a name="type-bc_2d"></a>`bc_2d`

```sml
datatype bc_2d =
    Dirichlet2d of real * real * real -> RealVector.vector
  | Neumann2d of real * real * real -> RealVector.vector
  | Robin2d of real * real * real -> {
      alpha : RealVector.vector,
      beta : RealVector.vector,
      gamma : RealVector.vector
    }
```

Boundary condition on one edge of the 2D rectangular domain `[xMin, xMax] x [yMin, yMax]`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dirichlet2d"></a>`Dirichlet2d` | `real * real * real -> RealVector.vector` |  |
| <a name="con-neumann2d"></a>`Neumann2d` | `real * real * real -> RealVector.vector` | Essential boundary condition `u(x, y, t) = g(x, y, t)`. |
| <a name="con-robin2d"></a>`Robin2d` | `real * real * real -> { alpha : RealVector.vector, beta : RealVector.vector, gamma : RealVector.vector }` | Outward normal derivative `du/dn(x, y, t) = g(x, y, t)`. |

Robin boundary condition `alpha * u + beta * du/dn = gamma`.

### <a name="type-time_method"></a>`time_method`

```sml
datatype time_method =
    Bdf2
  | Rosenbrock2
```

Implicit time-integration scheme for 2D parabolic MOL steps.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bdf2"></a>`Bdf2` |  | Second-order L-stable BDF2 with BDF1 startup and sparse Newton-LU solves. |
| <a name="con-rosenbrock2"></a>`Rosenbrock2` |  | Two-stage L-stable linearly implicit ROS2 with one `SparseLu` factor per step. |

### <a name="type-grid_patch"></a>`grid_patch`

```sml
type grid_patch = {
  level : int,
  xMin : real,
  xMax : real,
  yMin : real,
  yMax : real,
  nx : int,
  ny : int,
  hx : real,
  hy : real,
  values : Tensor.f64
}
```

A single nested uniform grid patch at refinement level `level` (`0` is base grid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grid_patch.level"></a>`level` | `int` |  |
| <a name="fld-grid_patch.xmin"></a>`xMin` | `real` |  |
| <a name="fld-grid_patch.xmax"></a>`xMax` | `real` |  |
| <a name="fld-grid_patch.ymin"></a>`yMin` | `real` |  |
| <a name="fld-grid_patch.ymax"></a>`yMax` | `real` |  |
| <a name="fld-grid_patch.nx"></a>`nx` | `int` |  |
| <a name="fld-grid_patch.ny"></a>`ny` | `int` |  |
| <a name="fld-grid_patch.hx"></a>`hx` | `real` |  |
| <a name="fld-grid_patch.hy"></a>`hy` | `real` |  |
| <a name="fld-grid_patch.values"></a>`values` | `Tensor.f64` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  method : time_method,
  numSteps : int,
  maxLevels : int,
  spaceTol : real,
  newtonTol : real,
  maxNewtonIter : int,
  limits : PdeLimits.t option
}
```

Configuration options for 2D parabolic MOL with ALUGR patch refinement.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.method"></a>`method` | `time_method` |  |
| <a name="fld-options.numsteps"></a>`numSteps` | `int` |  |
| <a name="fld-options.maxlevels"></a>`maxLevels` | `int` |  |
| <a name="fld-options.spacetol"></a>`spaceTol` | `real` |  |
| <a name="fld-options.newtontol"></a>`newtonTol` | `real` |  |
| <a name="fld-options.maxnewtoniter"></a>`maxNewtonIter` | `int` |  |
| <a name="fld-options.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  numPde : int,
  xMin : real,
  xMax : real,
  yMin : real,
  yMax : real,
  nx : int,
  ny : int,
  t0 : real,
  t1 : real,
  pde : {
    x : real,
    y : real,
    t : real,
    u : RealVector.vector,
    ux : RealVector.vector,
    uy : RealVector.vector,
    uxx : RealVector.vector,
    uyy : RealVector.vector
  } -> RealVector.vector,
  u0 : real * real -> RealVector.vector,
  leftBc : bc_2d,
  rightBc : bc_2d,
  bottomBc : bc_2d,
  topBc : bc_2d
}
```

2D parabolic PDE `u_t = pde {x, y, t, u, ux, uy, uxx, uyy}` on a rectangular domain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.numpde"></a>`numPde` | `int` |  |
| <a name="fld-problem.xmin"></a>`xMin` | `real` |  |
| <a name="fld-problem.xmax"></a>`xMax` | `real` |  |
| <a name="fld-problem.ymin"></a>`yMin` | `real` |  |
| <a name="fld-problem.ymax"></a>`yMax` | `real` |  |
| <a name="fld-problem.nx"></a>`nx` | `int` |  |
| <a name="fld-problem.ny"></a>`ny` | `int` |  |
| <a name="fld-problem.t0"></a>`t0` | `real` |  |
| <a name="fld-problem.t1"></a>`t1` | `real` |  |
| <a name="fld-problem.pde"></a>`pde` | `{ x : real, y : real, t : real, u : RealVector.vector, ux : RealVector.vector, uy : RealVector.vector, uxx : RealVector.vector, uyy : RealVector.vector } -> RealVector.vector` |  |
| <a name="fld-problem.u0"></a>`u0` | `real * real -> RealVector.vector` |  |
| <a name="fld-problem.leftbc"></a>`leftBc` | `bc_2d` |  |
| <a name="fld-problem.rightbc"></a>`rightBc` | `bc_2d` |  |
| <a name="fld-problem.bottombc"></a>`bottomBc` | `bc_2d` |  |
| <a name="fld-problem.topbc"></a>`topBc` | `bc_2d` |  |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  method : time_method,
  t0 : real,
  tEnd : real,
  numPde : int,
  baseGrid : grid_patch,
  patches : grid_patch vector,
  maxLevelUsed : int,
  steps : int,
  evalAt : real * real -> RealVector.vector
}
```

Immutable 2D ALUGR solution containing base grid, refined patches, and point evaluator.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.method"></a>`method` | `time_method` |  |
| <a name="fld-solution.t0"></a>`t0` | `real` |  |
| <a name="fld-solution.tend"></a>`tEnd` | `real` |  |
| <a name="fld-solution.numpde"></a>`numPde` | `int` |  |
| <a name="fld-solution.basegrid"></a>`baseGrid` | `grid_patch` |  |
| <a name="fld-solution.patches"></a>`patches` | `grid_patch vector` |  |
| <a name="fld-solution.maxlevelused"></a>`maxLevelUsed` | `int` |  |
| <a name="fld-solution.steps"></a>`steps` | `int` |  |
| <a name="fld-solution.evalat"></a>`evalAt` | `real * real -> RealVector.vector` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default 2D ALUGR MOL options ([`Bdf2`](#con-bdf2), `numSteps = 40`, `maxLevels = 2`, `spaceTol = 1e-2`).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` integrates 2D parabolic PDE `prob` from `t0` to `t1` with ALUGR refinement.

Advances the base grid with implicit [`SparseLu`](../../../sparse/str/SparseLu.md) steps, monitors spatial curvature
`hx^2 |u_xx| + hy^2 |u_yy|` to spawn nested refined patches up to `maxLevels`,
and injects refined patch values onto coarser grids at each time step.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid domain, configuration, singularity, convergence failure, or limits.

**Equivalents** NAG Mark 31.1 `d03ra`.

### <a name="val-continue"></a>`continue`

```sml
val continue : options -> solution -> {t1 : real, prob : problem} -> solution
```

`continue opts prev {t1, prob}` continues an existing 2D ALUGR solution `prev` from `#tEnd prev` to `t1`.

Uses the finest available solution field from `prev` as initial condition for the
continuation interval `[#tEnd prev, t1]` (`d03rb`).

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid continuation time, mismatched dimensions, or solver failure.

**Equivalents** NAG Mark 31.1 `d03rb`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-continue.t1"></a>`t1` | `real` |  |
| <a name="fld-continue.prob"></a>`prob` | `problem` |  |

---

<sub>Generated by runedoc from lib/math/pde/pde\_2d\_mol\_sig.sml; do not edit.</sub>
