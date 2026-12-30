# signature SPARSE_PRECOND

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **SPARSE_PRECOND**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_precond\_sig.sml](../../../../lib/sparse/sparse_precond_sig.sml) |

## Synopsis

```sml
signature SPARSE_PRECOND
structure SparsePrecond :> SPARSE_PRECOND
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparsePrecond`](../str/SparsePrecond.md) | Sparse matrix preconditioners including Jacobi, Block Jacobi, SOR/SSOR, IC(0)/MIC/ICT, ILU(0)/ILU(k)/ILUT/ILUTP, Chebyshev polynomials, SPAI approximate inverses, and Ruge-Stuben and Smoothed Aggregation AMG. | [lib/sparse/sparse\_precond.sml](../../../../lib/sparse/sparse_precond.sml) |

Sparse matrix preconditioners including Jacobi, Block Jacobi, SOR/SSOR,
IC(0)/MIC/ICT, ILU(0)/ILU(k)/ILUT/ILUTP, matrix-free Chebyshev polynomials,
SPAI approximate inverses, Ruge-Stuben and Smoothed Aggregation AMG, and
overlapping Additive / Restricted Additive Schwarz domain decomposition.

**Equivalents** NAG Mark 31.1 `F11` (`f11d*`), SciPy `scipy.sparse.linalg.spilu`,
PyAMG `ruge_stuben_solver` and `smoothed_aggregation_solver`, Hypre
`BoomerAMG`, Trilinos `Ifpack2` and `MueLu`, PETSc `PC` (`PCASM`, `PCRAS`).

## Contents

[AMG Hierarchy Construction, Inspection &amp; Application](#amg-hierarchy-construction-inspection--application) &middot;
[Overlapping Additive / Restricted Additive Schwarz (\`F11\`)](#overlapping-additive--restricted-additive-schwarz-f11) &middot;
[General Preconditioner Builders](#general-preconditioner-builders)

## Interface

<pre>
signature SPARSE_PRECOND =
sig
  datatype <a href="#type-amg_method">amg_method</a> =
      <a href="#con-amgclassical">AmgClassical</a>
    | <a href="#con-amgsmoothedaggregation">AmgSmoothedAggregation</a>
  datatype <a href="#type-amg_cycle">amg_cycle</a> =
      <a href="#con-vcycle">VCycle</a>
    | <a href="#con-wcycle">WCycle</a>
    | <a href="#con-fcycle">FCycle</a>
  datatype <a href="#type-amg_smoother">amg_smoother</a> =
      <a href="#con-smoothjacobi">SmoothJacobi</a>
    | <a href="#con-smoothgaussseidel">SmoothGaussSeidel</a>
    | <a href="#con-smoothssor">SmoothSsor</a> of real
    | <a href="#con-smoothchebyshev">SmoothChebyshev</a> of int
  type <a href="#type-amg_options">amg_options</a> = {
    <a href="#fld-amg_options.method">method</a> : amg_method,
    <a href="#fld-amg_options.cycle">cycle</a> : amg_cycle,
    <a href="#fld-amg_options.theta">theta</a> : real,
    <a href="#fld-amg_options.omega">omega</a> : real,
    <a href="#fld-amg_options.smoother">smoother</a> : amg_smoother,
    <a href="#fld-amg_options.presmooth">preSmooth</a> : int,
    <a href="#fld-amg_options.postsmooth">postSmooth</a> : int,
    <a href="#fld-amg_options.maxlevels">maxLevels</a> : int,
    <a href="#fld-amg_options.coarsesize">coarseSize</a> : int
  }
  val <a href="#val-defaultamgoptions">defaultAmgOptions</a> : amg_options
  datatype <a href="#type-schwarz_variant">schwarz_variant</a> =
      <a href="#con-schwarzadditive">SchwarzAdditive</a>
    | <a href="#con-schwarzrestricted">SchwarzRestricted</a>
    | <a href="#con-schwarzmultiplicative">SchwarzMultiplicative</a>
  datatype <a href="#type-schwarz_local_solver">schwarz_local_solver</a> =
      <a href="#con-schwarzlu">SchwarzLu</a>
    | <a href="#con-schwarzchol">SchwarzChol</a>
    | <a href="#con-schwarzilu0">SchwarzIlu0</a>
  type <a href="#type-schwarz_options">schwarz_options</a> = {
    <a href="#fld-schwarz_options.numsubdomains">numSubdomains</a> : int,
    <a href="#fld-schwarz_options.overlap">overlap</a> : int,
    <a href="#fld-schwarz_options.variant">variant</a> : schwarz_variant,
    <a href="#fld-schwarz_options.localsolver">localSolver</a> : schwarz_local_solver,
    <a href="#fld-schwarz_options.coarsecorrection">coarseCorrection</a> : bool,
    <a href="#fld-schwarz_options.limits">limits</a> : SparseLimits.t
  }
  val <a href="#val-defaultschwarzoptions">defaultSchwarzOptions</a> : schwarz_options
  datatype <a href="#type-precond_spec">precond_spec</a> =
      <a href="#con-precondnone">PrecondNone</a>
    | <a href="#con-precondjacobi">PrecondJacobi</a>
    | <a href="#con-precondblockjacobi">PrecondBlockJacobi</a> of int
    | <a href="#con-precondsor">PrecondSor</a> of real
    | <a href="#con-precondssor">PrecondSsor</a> of real
    | <a href="#con-precondic0">PrecondIc0</a>
    | <a href="#con-precondmic">PrecondMic</a> of {<a href="#fld-precondmic.diagshift">diagShift</a> : real}
    | <a href="#con-precondict">PrecondIct</a> of {<a href="#fld-precondict.droptol">dropTol</a> : real, <a href="#fld-precondict.fillfactor">fillFactor</a> : real, <a href="#fld-precondict.diagshift">diagShift</a> : real}
    | <a href="#con-precondilu0">PrecondIlu0</a>
    | <a href="#con-precondiluk">PrecondIluk</a> of {<a href="#fld-precondiluk.level">level</a> : int}
    | <a href="#con-precondilut">PrecondIlut</a> of {<a href="#fld-precondilut.droptol">dropTol</a> : real, <a href="#fld-precondilut.fillfactor">fillFactor</a> : real}
    | <a href="#con-precondilutp">PrecondIlutp</a> of {<a href="#fld-precondilutp.droptol">dropTol</a> : real, <a href="#fld-precondilutp.fillfactor">fillFactor</a> : real, <a href="#fld-precondilutp.pivtol">pivTol</a> : real}
    | <a href="#con-precondchebyshev">PrecondChebyshev</a> of {<a href="#fld-precondchebyshev.degree">degree</a> : int, <a href="#fld-precondchebyshev.eigmin">eigMin</a> : real option, <a href="#fld-precondchebyshev.eigmax">eigMax</a> : real option}
    | <a href="#con-precondspai">PrecondSpai</a> of {<a href="#fld-precondspai.maxfill">maxFill</a> : int, <a href="#fld-precondspai.eps">eps</a> : real}
    | <a href="#con-precondamg">PrecondAmg</a> of amg_options
    | <a href="#con-precondschwarz">PrecondSchwarz</a> of schwarz_options
  type 'a <a href="#type-amg_hierarchy">amg_hierarchy</a>
  type 'a <a href="#type-schwarz_precond">schwarz_precond</a>
  val <a href="#val-setupamg">setupAmg</a> : amg_options -&gt; 'a SparseMat.t -&gt; 'a amg_hierarchy
  val <a href="#val-amglevels">amgLevels</a> : 'a amg_hierarchy -&gt; int
  val <a href="#val-gridcomplexity">gridComplexity</a> : 'a amg_hierarchy -&gt; real
  val <a href="#val-operatorcomplexity">operatorComplexity</a> : 'a amg_hierarchy -&gt; real
  val <a href="#val-amglevelsizes">amgLevelSizes</a> : 'a amg_hierarchy -&gt; {<a href="#fld-amglevelsizes.rows">rows</a> : int, <a href="#fld-amglevelsizes.nnz">nnz</a> : int} list
  val <a href="#val-amgaslinearop">amgAsLinearOp</a> : 'a amg_hierarchy -&gt; 'a LinearOp.t
  val <a href="#val-amgsolve">amgSolve</a> : 'a amg_hierarchy * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-setupschwarz">setupSchwarz</a> : schwarz_options -&gt; 'a SparseMat.t -&gt; 'a schwarz_precond
  val <a href="#val-schwarzsubdomains">schwarzSubdomains</a> : 'a schwarz_precond -&gt; int
  val <a href="#val-schwarzsubdomainsizes">schwarzSubdomainSizes</a> : 'a schwarz_precond -&gt; {<a href="#fld-schwarzsubdomainsizes.owned">owned</a> : int, <a href="#fld-schwarzsubdomainsizes.extended">extended</a> : int} list
  val <a href="#val-schwarzaslinearop">schwarzAsLinearOp</a> : 'a schwarz_precond -&gt; 'a LinearOp.t
  val <a href="#val-schwarzsolve">schwarzSolve</a> : 'a schwarz_precond * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-build">build</a> : precond_spec -&gt; 'a SparseMat.t -&gt; 'a LinearOp.t
  val <a href="#val-buildchebyshev">buildChebyshev</a> : {<a href="#fld-buildchebyshev.degree">degree</a> : int, <a href="#fld-buildchebyshev.eigmin">eigMin</a> : real option, <a href="#fld-buildchebyshev.eigmax">eigMax</a> : real option} -&gt; 'a LinearOp.t -&gt; 'a LinearOp.t
end
</pre>

### <a name="type-amg_method"></a>`amg_method`

```sml
datatype amg_method =
    AmgClassical
  | AmgSmoothedAggregation
```

Algebraic multigrid coarsening and prolongation strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-amgclassical"></a>`AmgClassical` |  | Ruge-Stuben two-pass C/F splitting and classical interpolation. |
| <a name="con-amgsmoothedaggregation"></a>`AmgSmoothedAggregation` |  | Vanek-Mandel-Brezina greedy aggregates and Jacobi-smoothed prolongator. |

### <a name="type-amg_cycle"></a>`amg_cycle`

```sml
datatype amg_cycle =
    VCycle
  | WCycle
  | FCycle
```

Algebraic multigrid cycling schedule.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vcycle"></a>`VCycle` |  | Standard V(pre, post)-cycle recursion down to the coarsest level. |
| <a name="con-wcycle"></a>`WCycle` |  | W-cycle performing two coarse-grid recursive visits per level. |
| <a name="con-fcycle"></a>`FCycle` |  | Full multigrid F-cycle visiting coarser grids before each V-cycle. |

### <a name="type-amg_smoother"></a>`amg_smoother`

```sml
datatype amg_smoother =
    SmoothJacobi
  | SmoothGaussSeidel
  | SmoothSsor of real
  | SmoothChebyshev of int
```

Level relaxation smoother used in AMG pre- and post-smoothing steps.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-smoothjacobi"></a>`SmoothJacobi` |  | Damped Jacobi relaxation using the diagonal inverse. |
| <a name="con-smoothgaussseidel"></a>`SmoothGaussSeidel` |  | Forward pre-smoothing and backward post-smoothing Gauss-Seidel sweeps. |
| <a name="con-smoothssor"></a>`SmoothSsor` | `real` | Symmetric successive over-relaxation sweep with damping factor omega. |
| <a name="con-smoothchebyshev"></a>`SmoothChebyshev` | `int` | Matrix-free degree-d Chebyshev polynomial smoother. |

### <a name="type-amg_options"></a>`amg_options`

```sml
type amg_options = {
  method : amg_method,
  cycle : amg_cycle,
  theta : real,
  omega : real,
  smoother : amg_smoother,
  preSmooth : int,
  postSmooth : int,
  maxLevels : int,
  coarseSize : int
}
```

Configuration parameters governing AMG setup and cycling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-amg_options.method"></a>`method` | `amg_method` | Coarsening and prolongation scheme ([`AmgClassical`](#con-amgclassical) or [`AmgSmoothedAggregation`](#con-amgsmoothedaggregation)). |
| <a name="fld-amg_options.cycle"></a>`cycle` | `amg_cycle` | Multigrid cycle schedule ([`VCycle`](#con-vcycle), [`WCycle`](#con-wcycle), or [`FCycle`](#con-fcycle)). |
| <a name="fld-amg_options.theta"></a>`theta` | `real` | Strength-of-connection threshold in `(0.0, 1.0)`. |
| <a name="fld-amg_options.omega"></a>`omega` | `real` | Damping weight for Jacobi smoothing and prolongator smoothing. |
| <a name="fld-amg_options.smoother"></a>`smoother` | `amg_smoother` | Level smoother choice. |
| <a name="fld-amg_options.presmooth"></a>`preSmooth` | `int` | Number of pre-smoothing sweeps per level (`>= 0`). |
| <a name="fld-amg_options.postsmooth"></a>`postSmooth` | `int` | Number of post-smoothing sweeps per level (`>= 0`). |
| <a name="fld-amg_options.maxlevels"></a>`maxLevels` | `int` | Maximum number of hierarchy levels (`>= 1`). |
| <a name="fld-amg_options.coarsesize"></a>`coarseSize` | `int` | Direct-solve coarsest grid size threshold (`>= 1`). |

### <a name="val-defaultamgoptions"></a>`defaultAmgOptions`

```sml
val defaultAmgOptions : amg_options
```

Default AMG configuration ([`AmgSmoothedAggregation`](#con-amgsmoothedaggregation), [`VCycle`](#con-vcycle), `theta = 0.25`, `omega = 4.0 / 3.0`).

### <a name="type-schwarz_variant"></a>`schwarz_variant`

```sml
datatype schwarz_variant =
    SchwarzAdditive
  | SchwarzRestricted
  | SchwarzMultiplicative
```

Subdomain combination scheme for overlapping Schwarz domain decomposition (`f11d*`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-schwarzadditive"></a>`SchwarzAdditive` |  | Additive Schwarz `sum_k R_k^T A_k^-1 R_k` (symmetric for SPD `A`). |
| <a name="con-schwarzrestricted"></a>`SchwarzRestricted` |  | Restricted Additive Schwarz (RAS) `sum_k R_{k,0}^T A_k^-1 R_k`. |
| <a name="con-schwarzmultiplicative"></a>`SchwarzMultiplicative` |  | Multiplicative Schwarz updating residuals sequentially across subdomains. |

### <a name="type-schwarz_local_solver"></a>`schwarz_local_solver`

```sml
datatype schwarz_local_solver =
    SchwarzLu
  | SchwarzChol
  | SchwarzIlu0
```

Local subdomain solver used inside Additive / Restricted / Multiplicative Schwarz.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-schwarzlu"></a>`SchwarzLu` |  | Direct sparse LU factorization ([`SparseLu`](../str/SparseLu.md)) on each local subdomain block. |
| <a name="con-schwarzchol"></a>`SchwarzChol` |  | Direct sparse Cholesky ([`SparseChol`](../str/SparseChol.md)) with [`SparseLu`](../str/SparseLu.md) fallback if non-SPD. |
| <a name="con-schwarzilu0"></a>`SchwarzIlu0` |  | Zero-fill incomplete LU ([`PrecondIlu0`](#con-precondilu0)) on each local subdomain block. |

### <a name="type-schwarz_options"></a>`schwarz_options`

```sml
type schwarz_options = {
  numSubdomains : int,
  overlap : int,
  variant : schwarz_variant,
  localSolver : schwarz_local_solver,
  coarseCorrection : bool,
  limits : SparseLimits.t
}
```

Configuration parameters governing overlapping Schwarz domain decomposition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schwarz_options.numsubdomains"></a>`numSubdomains` | `int` | Target number of disjoint base subdomains `p >= 1`. |
| <a name="fld-schwarz_options.overlap"></a>`overlap` | `int` | Algebraic graph-distance overlap layers `delta >= 0`. |
| <a name="fld-schwarz_options.variant"></a>`variant` | `schwarz_variant` | Subdomain update scheme ([`SchwarzAdditive`](#con-schwarzadditive), [`SchwarzRestricted`](#con-schwarzrestricted), or [`SchwarzMultiplicative`](#con-schwarzmultiplicative)). |
| <a name="fld-schwarz_options.localsolver"></a>`localSolver` | `schwarz_local_solver` | Local subdomain solver ([`SchwarzLu`](#con-schwarzlu), [`SchwarzChol`](#con-schwarzchol), or [`SchwarzIlu0`](#con-schwarzilu0)). |
| <a name="fld-schwarz_options.coarsecorrection"></a>`coarseCorrection` | `bool` | Enable two-level Nicolaides/Galerkin coarse-grid correction. |
| <a name="fld-schwarz_options.limits"></a>`limits` | `SparseLimits.t` | Resource limits bounding overlap growth and local factor fill. |

### <a name="val-defaultschwarzoptions"></a>`defaultSchwarzOptions`

```sml
val defaultSchwarzOptions : schwarz_options
```

Default Schwarz configuration (`numSubdomains = 4`, `overlap = 1`, [`SchwarzRestricted`](#con-schwarzrestricted), [`SchwarzLu`](#con-schwarzlu), `coarseCorrection = false`).

### <a name="type-precond_spec"></a>`precond_spec`

```sml
datatype precond_spec =
    PrecondNone
  | PrecondJacobi
  | PrecondBlockJacobi of int
  | PrecondSor of real
  | PrecondSsor of real
  | PrecondIc0
  | PrecondMic of {diagShift : real}
  | PrecondIct of {dropTol : real, fillFactor : real, diagShift : real}
  | PrecondIlu0
  | PrecondIluk of {level : int}
  | PrecondIlut of {dropTol : real, fillFactor : real}
  | PrecondIlutp of {dropTol : real, fillFactor : real, pivTol : real}
  | PrecondChebyshev of {degree : int, eigMin : real option, eigMax : real option}
  | PrecondSpai of {maxFill : int, eps : real}
  | PrecondAmg of amg_options
  | PrecondSchwarz of schwarz_options
```

Preconditioner specification covering stationary, incomplete, polynomial, SPAI, AMG, and Schwarz methods.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-precondnone"></a>`PrecondNone` |  | Identity no-op preconditioner. |
| <a name="con-precondjacobi"></a>`PrecondJacobi` |  | Point diagonal Jacobi preconditioner `D^-1`. |
| <a name="con-precondblockjacobi"></a>`PrecondBlockJacobi` | `int` | Contiguous dense block-diagonal Jacobi with given block size. |
| <a name="con-precondsor"></a>`PrecondSor` | `real` | Forward successive over-relaxation with parameter omega in `(0, 2)`. |
| <a name="con-precondssor"></a>`PrecondSsor` | `real` | Symmetric successive over-relaxation with parameter omega in `(0, 2)`. |
| <a name="con-precondic0"></a>`PrecondIc0` |  | Zero-fill incomplete Cholesky `IC(0)` with diagonal shift fallback. |
| <a name="con-precondmic"></a>`PrecondMic` | `{diagShift : real}` | Modified incomplete Cholesky preserving row sums. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondmic.diagshift"></a>`diagShift` | `real` |  |
| <a name="con-precondict"></a>`PrecondIct` | `{dropTol : real, fillFactor : real, diagShift : real}` | Dual-threshold incomplete Cholesky `ICT`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondict.droptol"></a>`dropTol` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondict.fillfactor"></a>`fillFactor` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondict.diagshift"></a>`diagShift` | `real` |  |
| <a name="con-precondilu0"></a>`PrecondIlu0` |  | Zero-fill incomplete LU `ILU(0)` on CSR sparsity pattern. |
| <a name="con-precondiluk"></a>`PrecondIluk` | `{level : int}` | Level-of-fill incomplete LU `ILU(k)` for `level >= 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondiluk.level"></a>`level` | `int` |  |
| <a name="con-precondilut"></a>`PrecondIlut` | `{dropTol : real, fillFactor : real}` | Dual-threshold incomplete LU `ILUT`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondilut.droptol"></a>`dropTol` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondilut.fillfactor"></a>`fillFactor` | `real` |  |
| <a name="con-precondilutp"></a>`PrecondIlutp` | `{dropTol : real, fillFactor : real, pivTol : real}` | Dual-threshold incomplete LU with column pivoting `ILUTP`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondilutp.droptol"></a>`dropTol` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondilutp.fillfactor"></a>`fillFactor` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondilutp.pivtol"></a>`pivTol` | `real` |  |
| <a name="con-precondchebyshev"></a>`PrecondChebyshev` | `{degree : int, eigMin : real option, eigMax : real option}` | Polynomial Chebyshev preconditioner. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondchebyshev.degree"></a>`degree` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondchebyshev.eigmin"></a>`eigMin` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondchebyshev.eigmax"></a>`eigMax` | `real option` |  |
| <a name="con-precondspai"></a>`PrecondSpai` | `{maxFill : int, eps : real}` | Sparse approximate inverse minimizing Frobenius residual via QR/least-squares. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondspai.maxfill"></a>`maxFill` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-precondspai.eps"></a>`eps` | `real` |  |
| <a name="con-precondamg"></a>`PrecondAmg` | `amg_options` | Algebraic multigrid V/W/F-cycle preconditioner. |
| <a name="con-precondschwarz"></a>`PrecondSchwarz` | `schwarz_options` | Overlapping Additive, Restricted, or Multiplicative Schwarz preconditioner. |

### <a name="type-amg_hierarchy"></a>`amg_hierarchy`

```sml
type 'a amg_hierarchy
```

Opaque algebraic multigrid hierarchy storing level operators, transfers, smoothers, and coarse solver.

### <a name="type-schwarz_precond"></a>`schwarz_precond`

```sml
type 'a schwarz_precond
```

Opaque overlapping Schwarz preconditioner storing subdomains, local solvers, and optional coarse operator.

## AMG Hierarchy Construction, Inspection &amp; Application

### <a name="val-setupamg"></a>`setupAmg`

```sml
val setupAmg : amg_options -> 'a SparseMat.t -> 'a amg_hierarchy
```

`setupAmg opts a` constructs an algebraic multigrid hierarchy for square matrix `a`.

Supports `F64`, `F32`, `C128`, and `C64` matrices and factors the coarsest
grid with [`SparseDirect.factorize`](../sig/SPARSE_DIRECT.md#val-factorize).

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `NonFiniteInput`, or `InvalidOption`).

### <a name="val-amglevels"></a>`amgLevels`

```sml
val amgLevels : 'a amg_hierarchy -> int
```

`amgLevels h` returns the number of grid levels in hierarchy `h`.

### <a name="val-gridcomplexity"></a>`gridComplexity`

```sml
val gridComplexity : 'a amg_hierarchy -> real
```

`gridComplexity h` returns the sum of unknowns across all levels divided by fine-level unknowns.

### <a name="val-operatorcomplexity"></a>`operatorComplexity`

```sml
val operatorComplexity : 'a amg_hierarchy -> real
```

`operatorComplexity h` returns the sum of matrix non-zeros across all levels divided by fine-level non-zeros.

### <a name="val-amglevelsizes"></a>`amgLevelSizes`

```sml
val amgLevelSizes : 'a amg_hierarchy -> {rows : int, nnz : int} list
```

`amgLevelSizes h` returns `{rows, nnz}` for each level from finest to coarsest.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-amglevelsizes.rows"></a>`rows` | `int` |  |
| <a name="fld-amglevelsizes.nnz"></a>`nnz` | `int` |  |

### <a name="val-amgaslinearop"></a>`amgAsLinearOp`

```sml
val amgAsLinearOp : 'a amg_hierarchy -> 'a LinearOp.t
```

`amgAsLinearOp h` wraps AMG cycle application `h` as a `'a LinearOp.t` preconditioner.

### <a name="val-amgsolve"></a>`amgSolve`

```sml
val amgSolve : 'a amg_hierarchy * 'a Tensor.t -> 'a Tensor.t
```

`amgSolve (h, b)` applies one AMG cycle to right-hand side vector `b` starting from zero initial guess.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

## Overlapping Additive / Restricted Additive Schwarz (\`F11\`)

### <a name="val-setupschwarz"></a>`setupSchwarz`

```sml
val setupSchwarz : schwarz_options -> 'a SparseMat.t -> 'a schwarz_precond
```

`setupSchwarz opts a` builds an overlapping Additive, Restricted, or Multiplicative Schwarz preconditioner for `a`.

Partitions the symmetrized graph via [`SparseOrder`](../str/SparseOrder.md), expands algebraic overlap
layers, factors subdomain blocks, and optionally builds a Nicolaides coarse solver.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `NonFiniteInput`,
`InvalidOption`, `LimitExceeded`, `FillLimitExceeded`, or `SingularMatrix`).

### <a name="val-schwarzsubdomains"></a>`schwarzSubdomains`

```sml
val schwarzSubdomains : 'a schwarz_precond -> int
```

`schwarzSubdomains sp` returns the number of non-empty subdomains in `sp`.

### <a name="val-schwarzsubdomainsizes"></a>`schwarzSubdomainSizes`

```sml
val schwarzSubdomainSizes : 'a schwarz_precond -> {owned : int, extended : int} list
```

`schwarzSubdomainSizes sp` returns `{owned, extended}` vertex counts for each subdomain in `sp`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schwarzsubdomainsizes.owned"></a>`owned` | `int` |  |
| <a name="fld-schwarzsubdomainsizes.extended"></a>`extended` | `int` |  |

### <a name="val-schwarzaslinearop"></a>`schwarzAsLinearOp`

```sml
val schwarzAsLinearOp : 'a schwarz_precond -> 'a LinearOp.t
```

`schwarzAsLinearOp sp` wraps Schwarz preconditioner `sp` as a `'a LinearOp.t`.

### <a name="val-schwarzsolve"></a>`schwarzSolve`

```sml
val schwarzSolve : 'a schwarz_precond * 'a Tensor.t -> 'a Tensor.t
```

`schwarzSolve (sp, b)` applies overlapping Schwarz preconditioner `sp` to vector `b`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

## General Preconditioner Builders

### <a name="val-build"></a>`build`

```sml
val build : precond_spec -> 'a SparseMat.t -> 'a LinearOp.t
```

`build spec a` constructs preconditioner `M^-1` for square matrix `a` as a `'a LinearOp.t`.

Supports `F64`, `F32`, `C128`, and `C64` matrices and fast-fails on non-finite entries.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `NonFiniteInput`,
`InvalidOption`, or `Breakdown`).

### <a name="val-buildchebyshev"></a>`buildChebyshev`

```sml
val buildChebyshev : {degree : int, eigMin : real option, eigMax : real option} -> 'a LinearOp.t -> 'a LinearOp.t
```

`buildChebyshev opts linOp` constructs a matrix-free degree-`d` Chebyshev preconditioner for square `linOp`.

Estimates `[eigMin, eigMax]` via Lanczos/power iteration when omitted.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildchebyshev.degree"></a>`degree` | `int` |  |
| <a name="fld-buildchebyshev.eigmin"></a>`eigMin` | `real option` |  |
| <a name="fld-buildchebyshev.eigmax"></a>`eigMax` | `real option` |  |

---

<sub>Generated by runedoc from lib/sparse/sparse\_precond\_sig.sml; do not edit.</sub>
