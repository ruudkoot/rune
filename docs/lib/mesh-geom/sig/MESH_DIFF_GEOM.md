# signature MESH_DIFF_GEOM

[3D Geometry Processing, Parameterization, and Point Clouds](../README.md) &rsaquo; Graphics &rsaquo; **MESH_DIFF_GEOM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/mesh/geom/mesh\_diff\_geom\_sig.sml](../../../../lib/mesh/geom/mesh_diff_geom_sig.sml) |

## Synopsis

```sml
signature MESH_DIFF_GEOM
structure MeshDiffGeom :> MESH_DIFF_GEOM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshDiffGeom`](../str/MeshDiffGeom.md) |  | [lib/mesh/geom/mesh\_diff\_geom.sml](../../../../lib/mesh/geom/mesh_diff_geom.sml) |

Discrete differential geometry over `lib/sparse`: cotangent Laplace-Beltrami
operator, discrete Gaussian/mean/principal curvatures, Crane et al. Heat Method
geodesics, graph Dijkstra geodesics, Laplace-Beltrami spectral eigenmodes, and
Dirichlet harmonic scalar fields.

## Contents

[Types](#types) &middot;
[Operators and curvature](#operators-and-curvature) &middot;
[Geodesic distances and paths](#geodesic-distances-and-paths) &middot;
[Spectral modes and harmonic fields](#spectral-modes-and-harmonic-fields)

## Interface

<pre>
signature MESH_DIFF_GEOM =
sig
  type <a href="#type-laplacian_system">laplacian_system</a> = {
    <a href="#fld-laplacian_system.stiffness">stiffness</a> : SparseMat.f64,
    <a href="#fld-laplacian_system.massdiag">massDiag</a> : RealVector.vector
  }
  type <a href="#type-curvature_result">curvature_result</a> = {
    <a href="#fld-curvature_result.gaussian">gaussian</a> : RealVector.vector,
    <a href="#fld-curvature_result.mean">mean</a> : RealVector.vector,
    <a href="#fld-curvature_result.kmin">kMin</a> : RealVector.vector,
    <a href="#fld-curvature_result.kmax">kMax</a> : RealVector.vector,
    <a href="#fld-curvature_result.dirmin">dirMin</a> : Geom3d.vec3 vector,
    <a href="#fld-curvature_result.dirmax">dirMax</a> : Geom3d.vec3 vector,
    <a href="#fld-curvature_result.vertexarea">vertexArea</a> : RealVector.vector
  }
  type <a href="#type-heat_solver">heat_solver</a>
  type <a href="#type-geodesic_path">geodesic_path</a> = {
    <a href="#fld-geodesic_path.vertices">vertices</a> : int vector,
    <a href="#fld-geodesic_path.length">length</a> : real
  }
  val <a href="#val-cotangentlaplacian">cotangentLaplacian</a> : Mesh.t -&gt; laplacian_system
  val <a href="#val-curvature">curvature</a> : Mesh.t -&gt; curvature_result
  val <a href="#val-totalgaussiancurvature">totalGaussianCurvature</a> : Mesh.t -&gt; real
  val <a href="#val-prepareheatsolver">prepareHeatSolver</a> : {<a href="#fld-prepareheatsolver.timefactor">timeFactor</a> : real} -&gt; Mesh.t -&gt; heat_solver
  val <a href="#val-heatdistances">heatDistances</a> : heat_solver * int list -&gt; RealVector.vector
  val <a href="#val-dijkstradistances">dijkstraDistances</a> : Mesh.t * int list -&gt; RealVector.vector
  val <a href="#val-dijkstrapath">dijkstraPath</a> : Mesh.t * int * int -&gt; geodesic_path option
  val <a href="#val-spectralmodes">spectralModes</a> : {
    <a href="#fld-spectralmodes.k">k</a> : int,
    <a href="#fld-spectralmodes.tol">tol</a> : real,
    <a href="#fld-spectralmodes.maxiter">maxIter</a> : int,
    <a href="#fld-spectralmodes.seed">seed</a> : Word64.word
  } -&gt; Mesh.t -&gt; {
    eigenvalues : real vector,
    eigenfunctions : RealVector.vector vector,
    converged : bool
  }
  val <a href="#val-harmonicfield">harmonicField</a> : {<a href="#fld-harmonicfield.constraints">constraints</a> : (int * real) list} -&gt; Mesh.t -&gt; RealVector.vector
end
</pre>

## Types

### <a name="type-laplacian_system"></a>`laplacian_system`

```sml
type laplacian_system = {
  stiffness : SparseMat.f64,
  massDiag : RealVector.vector
}
```

Discrete cotangent stiffness matrix `L` and lumped Voronoi/mixed mass vector `M`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-laplacian_system.stiffness"></a>`stiffness` | `SparseMat.f64` |  |
| <a name="fld-laplacian_system.massdiag"></a>`massDiag` | `RealVector.vector` |  |

### <a name="type-curvature_result"></a>`curvature_result`

```sml
type curvature_result = {
  gaussian : RealVector.vector,
  mean : RealVector.vector,
  kMin : RealVector.vector,
  kMax : RealVector.vector,
  dirMin : Geom3d.vec3 vector,
  dirMax : Geom3d.vec3 vector,
  vertexArea : RealVector.vector
}
```

Per-vertex discrete curvature tensors and Voronoi areas.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-curvature_result.gaussian"></a>`gaussian` | `RealVector.vector` |  |
| <a name="fld-curvature_result.mean"></a>`mean` | `RealVector.vector` |  |
| <a name="fld-curvature_result.kmin"></a>`kMin` | `RealVector.vector` |  |
| <a name="fld-curvature_result.kmax"></a>`kMax` | `RealVector.vector` |  |
| <a name="fld-curvature_result.dirmin"></a>`dirMin` | `Geom3d.vec3 vector` |  |
| <a name="fld-curvature_result.dirmax"></a>`dirMax` | `Geom3d.vec3 vector` |  |
| <a name="fld-curvature_result.vertexarea"></a>`vertexArea` | `RealVector.vector` |  |

### <a name="type-heat_solver"></a>`heat_solver`

```sml
type heat_solver
```

Pre-factored Crane et al. (2013) Heat Method geodesic solver handle.

### <a name="type-geodesic_path"></a>`geodesic_path`

```sml
type geodesic_path = {
  vertices : int vector,
  length : real
}
```

Shortest-path edge geodesic result between two vertices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geodesic_path.vertices"></a>`vertices` | `int vector` |  |
| <a name="fld-geodesic_path.length"></a>`length` | `real` |  |

## Operators and curvature

### <a name="val-cotangentlaplacian"></a>`cotangentLaplacian`

```sml
val cotangentLaplacian : Mesh.t -> laplacian_system
```

`cotangentLaplacian m` assembles the symmetric positive-semidefinite cotangent stiffness matrix `L` and mixed Voronoi vertex areas `M`.

### <a name="val-curvature"></a>`curvature`

```sml
val curvature : Mesh.t -> curvature_result
```

`curvature m` computes per-vertex Gaussian curvature (angle defect), mean curvature, and principal curvatures/directions.

### <a name="val-totalgaussiancurvature"></a>`totalGaussianCurvature`

```sml
val totalGaussianCurvature : Mesh.t -> real
```

`totalGaussianCurvature m` returns the discrete Gauss-Bonnet integral `sum_i K_i * A_i` (equals `2 * pi * chi` on closed surfaces).

## Geodesic distances and paths

### <a name="val-prepareheatsolver"></a>`prepareHeatSolver`

```sml
val prepareHeatSolver : {timeFactor : real} -> Mesh.t -> heat_solver
```

`prepareHeatSolver {timeFactor} m` builds and pre-validates the Heat Method solver with time step `t = timeFactor * meanEdgeLength^2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prepareheatsolver.timefactor"></a>`timeFactor` | `real` |  |

### <a name="val-heatdistances"></a>`heatDistances`

```sml
val heatDistances : heat_solver * int list -> RealVector.vector
```

`heatDistances (solver, sourceVertices)` computes smooth geodesic distances from `sourceVertices` to every vertex in `O(n)` per solve.

### <a name="val-dijkstradistances"></a>`dijkstraDistances`

```sml
val dijkstraDistances : Mesh.t * int list -> RealVector.vector
```

`dijkstraDistances (m, sourceVertices)` computes exact edge-graph shortest-path distances from `sourceVertices` via `lib/graph`.

### <a name="val-dijkstrapath"></a>`dijkstraPath`

```sml
val dijkstraPath : Mesh.t * int * int -> geodesic_path option
```

`dijkstraPath (m, src, dst)` computes the shortest edge-graph path between `src` and `dst`, or `NONE` if disconnected.

## Spectral modes and harmonic fields

### <a name="val-spectralmodes"></a>`spectralModes`

```sml
val spectralModes : {
  k : int,
  tol : real,
  maxIter : int,
  seed : Word64.word
} -> Mesh.t -> {
  eigenvalues : real vector,
  eigenfunctions : RealVector.vector vector,
  converged : bool
}
```

`spectralModes {k, tol, maxIter, seed} m` computes the `k` smallest nontrivial Laplace-Beltrami eigenpairs via [`SparseEigen.lobpcg`](../../sparse/sig/SPARSE_EIGEN.md#val-lobpcg).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectralmodes.k"></a>`k` | `int` |  |
| <a name="fld-spectralmodes.tol"></a>`tol` | `real` |  |
| <a name="fld-spectralmodes.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-spectralmodes.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-harmonicfield"></a>`harmonicField`

```sml
val harmonicField : {constraints : (int * real) list} -> Mesh.t -> RealVector.vector
```

`harmonicField {constraints} m` solves `L * u = 0` subject to Dirichlet vertex constraints `(vertexIdx, value)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-harmonicfield.constraints"></a>`constraints` | `(int * real) list` |  |

---

<sub>Generated by runedoc from lib/mesh/geom/mesh\_diff\_geom\_sig.sml; do not edit.</sub>
