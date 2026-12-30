# signature NAG_D06

[NAG Compatibility: Partial Differential Equations &amp; Mesh Generation (D03, D06)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_D06**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/pde/nag\_d06\_sig.sml](../../../../../lib/compat/nag/pde/nag_d06_sig.sml) |

## Synopsis

```sml
signature NAG_D06
structure NagD06 :> NAG_D06
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagD06`](../str/NagD06.md) | NAG Mark 31.1 Chapter D06 compatibility facade delegating to `Geom2dFemMesh`. | [lib/compat/nag/pde/nag\_d06.sml](../../../../../lib/compat/nag/pde/nag_d06.sml) |

NAG Mark 31.1 Chapter `D06` compatibility facade covering 2D boundary
discretization, Constrained Delaunay triangulation, Ruppert/Chew quality
refinement, Advancing-Front mesh generation, inversion-free smoothing,
P1/P2 FEM CSR sparsity pattern extraction, affine transforms, and mesh
joining via shallow delegation to [`Geom2dFemMesh`](../../../geom2d/str/Geom2dFemMesh.md).

**Equivalents** NAG Mark 31.1 `D06` ([`d06aa`](#val-d06aa), [`d06ab`](#val-d06ab), [`d06ac`](#val-d06ac), [`d06ba`](#val-d06ba),
[`d06ca`](#val-d06ca), [`d06cb`](#val-d06cb), [`d06da`](#val-d06da), [`d06db`](#val-d06db)); [`Geom2dFemMesh`](../../../geom2d/str/Geom2dFemMesh.md).

## Contents

[2D Boundary Discretization (\`D06BA\`)](#2d-boundary-discretization-d06ba) &middot;
[2D Triangulation &amp; Quality Refinement (\`D06AA\`, \`D06AB\`, \`D06AC\`)](#2d-triangulation--quality-refinement-d06aa-d06ab-d06ac) &middot;
[Smoothing, FEM Sparsity Pattern, Transform &amp; Join (\`D06CA\`, \`D06CB\`, \`D06DA\`, \`D06DB\`)](#smoothing-fem-sparsity-pattern-transform--join-d06ca-d06cb-d06da-d06db)

## Interface

<pre>
signature NAG_D06 =
sig
  val <a href="#val-d06ba">d06ba</a> : Geom2dFemMesh.boundary_config -&gt; Geom2dFemMesh.pslg
  val <a href="#val-nag_mesh2d_bound">nag_mesh2d_bound</a> : Geom2dFemMesh.boundary_config -&gt; Geom2dFemMesh.pslg
  val <a href="#val-d06aa">d06aa</a> : Geom2dFemMesh.pslg -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-nag_mesh2d_inc">nag_mesh2d_inc</a> : Geom2dFemMesh.pslg -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-d06ab">d06ab</a> : Geom2dFemMesh.refine_options -&gt; Geom2dFemMesh.pslg -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-nag_mesh2d_delaunay">nag_mesh2d_delaunay</a> : Geom2dFemMesh.refine_options -&gt; Geom2dFemMesh.pslg -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-d06ac">d06ac</a> : Geom2dFemMesh.advancing_front_options -&gt; Geom2dFemMesh.pslg -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-nag_mesh2d_front">nag_mesh2d_front</a> : Geom2dFemMesh.advancing_front_options -&gt; Geom2dFemMesh.pslg -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-d06ca">d06ca</a> : Geom2dFemMesh.smooth_options -&gt; Geom2dFemMesh.fem_mesh -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-nag_mesh2d_smooth">nag_mesh2d_smooth</a> : Geom2dFemMesh.smooth_options -&gt; Geom2dFemMesh.fem_mesh -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-d06cb">d06cb</a> : Geom2dFemMesh.fem_element_order -&gt; Geom2dFemMesh.fem_mesh -&gt; Geom2dFemMesh.sparsity_pattern
  val <a href="#val-nag_mesh2d_sparsity">nag_mesh2d_sparsity</a> : Geom2dFemMesh.fem_element_order -&gt; Geom2dFemMesh.fem_mesh -&gt; Geom2dFemMesh.sparsity_pattern
  val <a href="#val-d06da">d06da</a> : Geom2d.matrix -&gt; Geom2dFemMesh.fem_mesh -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-nag_mesh2d_trans">nag_mesh2d_trans</a> : Geom2d.matrix -&gt; Geom2dFemMesh.fem_mesh -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-d06db">d06db</a> : {<a href="#fld-d06db.tolerance">tolerance</a> : real} -&gt; Geom2dFemMesh.fem_mesh * Geom2dFemMesh.fem_mesh -&gt; Geom2dFemMesh.fem_mesh
  val <a href="#val-nag_mesh2d_join">nag_mesh2d_join</a> : {<a href="#fld-nag_mesh2d_join.tolerance">tolerance</a> : real} -&gt; Geom2dFemMesh.fem_mesh * Geom2dFemMesh.fem_mesh -&gt; Geom2dFemMesh.fem_mesh
end
</pre>

## 2D Boundary Discretization (\`D06BA\`)

### <a name="val-d06ba"></a>`d06ba`

```sml
val d06ba : Geom2dFemMesh.boundary_config -> Geom2dFemMesh.pslg
```

`d06ba cfg` discretizes 2D exterior and hole boundary curves into a validated PSLG.

**Equivalents** NAG [`d06ba`](#val-d06ba) ([`nag_mesh2d_bound`](#val-nag_mesh2d_bound)); [`Geom2dFemMesh.discretizeBoundary`](../../../geom2d/sig/GEOM2D_FEM_MESH.md#val-discretizeboundary).

### <a name="val-nag_mesh2d_bound"></a>`nag_mesh2d_bound`

```sml
val nag_mesh2d_bound : Geom2dFemMesh.boundary_config -> Geom2dFemMesh.pslg
```

`nag_mesh2d_bound cfg` discretizes 2D boundary curves into a validated PSLG ([`d06ba`](#val-d06ba)).

## 2D Triangulation &amp; Quality Refinement (\`D06AA\`, \`D06AB\`, \`D06AC\`)

### <a name="val-d06aa"></a>`d06aa`

```sml
val d06aa : Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh
```

`d06aa pslg` builds the exact 2D Constrained Delaunay Triangulation of `pslg`.

**Equivalents** NAG [`d06aa`](#val-d06aa) ([`nag_mesh2d_inc`](#val-nag_mesh2d_inc)); [`Geom2dFemMesh.constrainedDelaunay`](../../../geom2d/sig/GEOM2D_FEM_MESH.md#val-constraineddelaunay).

### <a name="val-nag_mesh2d_inc"></a>`nag_mesh2d_inc`

```sml
val nag_mesh2d_inc : Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh
```

`nag_mesh2d_inc pslg` builds a 2D Constrained Delaunay mesh ([`d06aa`](#val-d06aa)).

### <a name="val-d06ab"></a>`d06ab`

```sml
val d06ab : Geom2dFemMesh.refine_options -> Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh
```

`d06ab opts pslg` builds a Ruppert/Chew quality-refined 2D Delaunay-Voronoi mesh of `pslg`.

**Equivalents** NAG [`d06ab`](#val-d06ab) ([`nag_mesh2d_delaunay`](#val-nag_mesh2d_delaunay)); [`Geom2dFemMesh.refineRuppert`](../../../geom2d/sig/GEOM2D_FEM_MESH.md#val-refineruppert).

### <a name="val-nag_mesh2d_delaunay"></a>`nag_mesh2d_delaunay`

```sml
val nag_mesh2d_delaunay : Geom2dFemMesh.refine_options -> Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh
```

`nag_mesh2d_delaunay opts pslg` builds a quality-refined 2D Delaunay mesh ([`d06ab`](#val-d06ab)).

### <a name="val-d06ac"></a>`d06ac`

```sml
val d06ac : Geom2dFemMesh.advancing_front_options -> Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh
```

`d06ac opts pslg` builds a 2D triangular mesh of `pslg` via the Advancing-Front method.

**Equivalents** NAG [`d06ac`](#val-d06ac) ([`nag_mesh2d_front`](#val-nag_mesh2d_front)); [`Geom2dFemMesh.advancingFront`](../../../geom2d/sig/GEOM2D_FEM_MESH.md#val-advancingfront).

### <a name="val-nag_mesh2d_front"></a>`nag_mesh2d_front`

```sml
val nag_mesh2d_front : Geom2dFemMesh.advancing_front_options -> Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh
```

`nag_mesh2d_front opts pslg` builds a 2D Advancing-Front triangular mesh ([`d06ac`](#val-d06ac)).

## Smoothing, FEM Sparsity Pattern, Transform &amp; Join (\`D06CA\`, \`D06CB\`, \`D06DA\`, \`D06DB\`)

### <a name="val-d06ca"></a>`d06ca`

```sml
val d06ca : Geom2dFemMesh.smooth_options -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh
```

`d06ca opts mesh` smooths interior vertices of `mesh` while guaranteeing positive triangle orientation.

**Equivalents** NAG [`d06ca`](#val-d06ca) ([`nag_mesh2d_smooth`](#val-nag_mesh2d_smooth)); [`Geom2dFemMesh.smoothMesh`](../../../geom2d/sig/GEOM2D_FEM_MESH.md#val-smoothmesh).

### <a name="val-nag_mesh2d_smooth"></a>`nag_mesh2d_smooth`

```sml
val nag_mesh2d_smooth : Geom2dFemMesh.smooth_options -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh
```

`nag_mesh2d_smooth opts mesh` smooths interior vertices of a 2D mesh ([`d06ca`](#val-d06ca)).

### <a name="val-d06cb"></a>`d06cb`

```sml
val d06cb : Geom2dFemMesh.fem_element_order -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.sparsity_pattern
```

`d06cb order mesh` extracts the symmetric CSR node-to-node FEM sparsity pattern of `mesh`.

**Equivalents** NAG [`d06cb`](#val-d06cb) ([`nag_mesh2d_sparsity`](#val-nag_mesh2d_sparsity)); [`Geom2dFemMesh.femSparsityPattern`](../../../geom2d/sig/GEOM2D_FEM_MESH.md#val-femsparsitypattern).

### <a name="val-nag_mesh2d_sparsity"></a>`nag_mesh2d_sparsity`

```sml
val nag_mesh2d_sparsity : Geom2dFemMesh.fem_element_order -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.sparsity_pattern
```

`nag_mesh2d_sparsity order mesh` extracts the symmetric CSR FEM sparsity pattern ([`d06cb`](#val-d06cb)).

### <a name="val-d06da"></a>`d06da`

```sml
val d06da : Geom2d.matrix -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh
```

`d06da mat mesh` applies invertible 2D affine transform `mat` to `mesh` preserving CCW orientation.

**Equivalents** NAG [`d06da`](#val-d06da) ([`nag_mesh2d_trans`](#val-nag_mesh2d_trans)); [`Geom2dFemMesh.transformMesh`](../../../geom2d/sig/GEOM2D_FEM_MESH.md#val-transformmesh).

### <a name="val-nag_mesh2d_trans"></a>`nag_mesh2d_trans`

```sml
val nag_mesh2d_trans : Geom2d.matrix -> Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh
```

`nag_mesh2d_trans mat mesh` applies a 2D affine transformation to `mesh` ([`d06da`](#val-d06da)).

### <a name="val-d06db"></a>`d06db`

```sml
val d06db : {tolerance : real} -> Geom2dFemMesh.fem_mesh * Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh
```

`d06db {tolerance} (m1, m2)` conformally joins two 2D meshes `m1` and `m2` along matching boundaries.

**Equivalents** NAG [`d06db`](#val-d06db) ([`nag_mesh2d_join`](#val-nag_mesh2d_join)); [`Geom2dFemMesh.joinMeshes`](../../../geom2d/sig/GEOM2D_FEM_MESH.md#val-joinmeshes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d06db.tolerance"></a>`tolerance` | `real` |  |

### <a name="val-nag_mesh2d_join"></a>`nag_mesh2d_join`

```sml
val nag_mesh2d_join : {tolerance : real} -> Geom2dFemMesh.fem_mesh * Geom2dFemMesh.fem_mesh -> Geom2dFemMesh.fem_mesh
```

`nag_mesh2d_join {tolerance} (m1, m2)` conformally joins two 2D meshes ([`d06db`](#val-d06db)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mesh2d_join.tolerance"></a>`tolerance` | `real` |  |

---

<sub>Generated by runedoc from lib/compat/nag/pde/nag\_d06\_sig.sml; do not edit.</sub>
