# signature MESH_REPAIR

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH_REPAIR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/mesh/mesh\_repair\_sig.sml](../../../../lib/mesh/mesh_repair_sig.sml) |

## Synopsis

```sml
signature MESH_REPAIR
structure MeshRepair :> MESH_REPAIR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshRepair`](../str/MeshRepair.md) |  | [lib/mesh/mesh\_repair.sml](../../../../lib/mesh/mesh_repair.sml) |

Topological inspection, mesh repair, vertex welding, consistent winding
orientation, Liepa minimum-dihedral hole filling, and exact Mirtich/Eberly
polyhedral mass and inertia tensor properties.

## Contents

[Types](#types) &middot;
[Inspection and mass properties](#inspection-and-mass-properties) &middot;
[Repair operations](#repair-operations)

## Interface

<pre>
signature MESH_REPAIR =
sig
  type <a href="#type-mesh_report">mesh_report</a> = {
    <a href="#fld-mesh_report.vertexcount">vertexCount</a> : int,
    <a href="#fld-mesh_report.trianglecount">triangleCount</a> : int,
    <a href="#fld-mesh_report.edgecount">edgeCount</a> : int,
    <a href="#fld-mesh_report.connectedcomponents">connectedComponents</a> : int,
    <a href="#fld-mesh_report.boundaryedges">boundaryEdges</a> : int,
    <a href="#fld-mesh_report.boundaryloops">boundaryLoops</a> : int,
    <a href="#fld-mesh_report.nonmanifoldedges">nonManifoldEdges</a> : int,
    <a href="#fld-mesh_report.nonmanifoldvertices">nonManifoldVertices</a> : int,
    <a href="#fld-mesh_report.degeneratetriangles">degenerateTriangles</a> : int,
    <a href="#fld-mesh_report.duplicatetriangles">duplicateTriangles</a> : int,
    <a href="#fld-mesh_report.unreferencedvertices">unreferencedVertices</a> : int,
    <a href="#fld-mesh_report.selfintersections">selfIntersections</a> : int option,
    <a href="#fld-mesh_report.eulercharacteristic">eulerCharacteristic</a> : int,
    <a href="#fld-mesh_report.genus">genus</a> : int option,
    <a href="#fld-mesh_report.ismanifold">isManifold</a> : bool,
    <a href="#fld-mesh_report.iswatertight">isWatertight</a> : bool,
    <a href="#fld-mesh_report.isconsistentlyoriented">isConsistentlyOriented</a> : bool
  }
  type <a href="#type-mass_properties">mass_properties</a> = {
    <a href="#fld-mass_properties.surfacearea">surfaceArea</a> : real,
    <a href="#fld-mass_properties.signedvolume">signedVolume</a> : real,
    <a href="#fld-mass_properties.centerofmass">centerOfMass</a> : Geom3d.point3,
    <a href="#fld-mass_properties.inertiaorigin">inertiaOrigin</a> : Geom3d.mat3,
    <a href="#fld-mass_properties.inertiacentroid">inertiaCentroid</a> : Geom3d.mat3,
    <a href="#fld-mass_properties.principalmoments">principalMoments</a> : real * real * real,
    <a href="#fld-mass_properties.principalaxes">principalAxes</a> : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3
  }
  type <a href="#type-repair_options">repair_options</a> = {
    <a href="#fld-repair_options.weldtolerance">weldTolerance</a> : real option,
    <a href="#fld-repair_options.removedegenerates">removeDegenerates</a> : bool,
    <a href="#fld-repair_options.removeduplicates">removeDuplicates</a> : bool,
    <a href="#fld-repair_options.removeunreferenced">removeUnreferenced</a> : bool,
    <a href="#fld-repair_options.fixwinding">fixWinding</a> : bool,
    <a href="#fld-repair_options.orientoutward">orientOutward</a> : bool,
    <a href="#fld-repair_options.fillholesmaxedges">fillHolesMaxEdges</a> : int option,
    <a href="#fld-repair_options.fairfilledholes">fairFilledHoles</a> : bool
  }
  val <a href="#val-inspect">inspect</a> : {<a href="#fld-inspect.checkselfintersections">checkSelfIntersections</a> : bool} -&gt; Mesh.t -&gt; mesh_report
  val <a href="#val-surfacearea">surfaceArea</a> : Mesh.t -&gt; real
  val <a href="#val-signedvolume">signedVolume</a> : Mesh.t -&gt; real
  val <a href="#val-massproperties">massProperties</a> : {<a href="#fld-massproperties.density">density</a> : real} -&gt; Mesh.t -&gt; mass_properties
  val <a href="#val-defaultrepairoptions">defaultRepairOptions</a> : repair_options
  val <a href="#val-weldvertices">weldVertices</a> : {<a href="#fld-weldvertices.tolerance">tolerance</a> : real, <a href="#fld-weldvertices.preserveattributes">preserveAttributes</a> : bool} -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-removedegeneratefaces">removeDegenerateFaces</a> : {<a href="#fld-removedegeneratefaces.areaeps">areaEps</a> : real} -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-removeduplicatefaces">removeDuplicateFaces</a> : Mesh.t -&gt; Mesh.t
  val <a href="#val-removeunreferencedvertices">removeUnreferencedVertices</a> : Mesh.t -&gt; Mesh.t
  val <a href="#val-splitconnectedcomponents">splitConnectedComponents</a> : Mesh.t -&gt; Mesh.t list
  val <a href="#val-keeplargestcomponent">keepLargestComponent</a> : Mesh.t -&gt; Mesh.t
  val <a href="#val-fixwinding">fixWinding</a> : {<a href="#fld-fixwinding.orientoutward">orientOutward</a> : bool} -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-fillholes">fillHoles</a> : {<a href="#fld-fillholes.maxholeedges">maxHoleEdges</a> : int, <a href="#fld-fillholes.fair">fair</a> : bool} -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-repair">repair</a> : repair_options -&gt; Mesh.t -&gt; {<a href="#fld-repair.mesh">mesh</a> : Mesh.t, <a href="#fld-repair.report">report</a> : mesh_report}
end
</pre>

## Types

### <a name="type-mesh_report"></a>`mesh_report`

```sml
type mesh_report = {
  vertexCount : int,
  triangleCount : int,
  edgeCount : int,
  connectedComponents : int,
  boundaryEdges : int,
  boundaryLoops : int,
  nonManifoldEdges : int,
  nonManifoldVertices : int,
  degenerateTriangles : int,
  duplicateTriangles : int,
  unreferencedVertices : int,
  selfIntersections : int option,
  eulerCharacteristic : int,
  genus : int option,
  isManifold : bool,
  isWatertight : bool,
  isConsistentlyOriented : bool
}
```

Comprehensive topological and geometric health report produced by [`inspect`](#val-inspect).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mesh_report.vertexcount"></a>`vertexCount` | `int` |  |
| <a name="fld-mesh_report.trianglecount"></a>`triangleCount` | `int` |  |
| <a name="fld-mesh_report.edgecount"></a>`edgeCount` | `int` |  |
| <a name="fld-mesh_report.connectedcomponents"></a>`connectedComponents` | `int` |  |
| <a name="fld-mesh_report.boundaryedges"></a>`boundaryEdges` | `int` |  |
| <a name="fld-mesh_report.boundaryloops"></a>`boundaryLoops` | `int` |  |
| <a name="fld-mesh_report.nonmanifoldedges"></a>`nonManifoldEdges` | `int` |  |
| <a name="fld-mesh_report.nonmanifoldvertices"></a>`nonManifoldVertices` | `int` |  |
| <a name="fld-mesh_report.degeneratetriangles"></a>`degenerateTriangles` | `int` |  |
| <a name="fld-mesh_report.duplicatetriangles"></a>`duplicateTriangles` | `int` |  |
| <a name="fld-mesh_report.unreferencedvertices"></a>`unreferencedVertices` | `int` |  |
| <a name="fld-mesh_report.selfintersections"></a>`selfIntersections` | `int option` |  |
| <a name="fld-mesh_report.eulercharacteristic"></a>`eulerCharacteristic` | `int` |  |
| <a name="fld-mesh_report.genus"></a>`genus` | `int option` |  |
| <a name="fld-mesh_report.ismanifold"></a>`isManifold` | `bool` |  |
| <a name="fld-mesh_report.iswatertight"></a>`isWatertight` | `bool` |  |
| <a name="fld-mesh_report.isconsistentlyoriented"></a>`isConsistentlyOriented` | `bool` |  |

### <a name="type-mass_properties"></a>`mass_properties`

```sml
type mass_properties = {
  surfaceArea : real,
  signedVolume : real,
  centerOfMass : Geom3d.point3,
  inertiaOrigin : Geom3d.mat3,
  inertiaCentroid : Geom3d.mat3,
  principalMoments : real * real * real,
  principalAxes : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3
}
```

Exact closed-form polyhedral volume, centroid, and inertia tensor properties.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mass_properties.surfacearea"></a>`surfaceArea` | `real` |  |
| <a name="fld-mass_properties.signedvolume"></a>`signedVolume` | `real` |  |
| <a name="fld-mass_properties.centerofmass"></a>`centerOfMass` | `Geom3d.point3` |  |
| <a name="fld-mass_properties.inertiaorigin"></a>`inertiaOrigin` | `Geom3d.mat3` |  |
| <a name="fld-mass_properties.inertiacentroid"></a>`inertiaCentroid` | `Geom3d.mat3` |  |
| <a name="fld-mass_properties.principalmoments"></a>`principalMoments` | `real * real * real` |  |
| <a name="fld-mass_properties.principalaxes"></a>`principalAxes` | `Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3` |  |

### <a name="type-repair_options"></a>`repair_options`

```sml
type repair_options = {
  weldTolerance : real option,
  removeDegenerates : bool,
  removeDuplicates : bool,
  removeUnreferenced : bool,
  fixWinding : bool,
  orientOutward : bool,
  fillHolesMaxEdges : int option,
  fairFilledHoles : bool
}
```

Configuration for the one-shot [`repair`](#val-repair) pipeline.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-repair_options.weldtolerance"></a>`weldTolerance` | `real option` |  |
| <a name="fld-repair_options.removedegenerates"></a>`removeDegenerates` | `bool` |  |
| <a name="fld-repair_options.removeduplicates"></a>`removeDuplicates` | `bool` |  |
| <a name="fld-repair_options.removeunreferenced"></a>`removeUnreferenced` | `bool` |  |
| <a name="fld-repair_options.fixwinding"></a>`fixWinding` | `bool` |  |
| <a name="fld-repair_options.orientoutward"></a>`orientOutward` | `bool` |  |
| <a name="fld-repair_options.fillholesmaxedges"></a>`fillHolesMaxEdges` | `int option` |  |
| <a name="fld-repair_options.fairfilledholes"></a>`fairFilledHoles` | `bool` |  |

## Inspection and mass properties

### <a name="val-inspect"></a>`inspect`

```sml
val inspect : {checkSelfIntersections : bool} -> Mesh.t -> mesh_report
```

`inspect {checkSelfIntersections} m` analyzes topology, boundaries, manifoldness, degeneracies, and optional BVH self-intersections.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inspect.checkselfintersections"></a>`checkSelfIntersections` | `bool` |  |

### <a name="val-surfacearea"></a>`surfaceArea`

```sml
val surfaceArea : Mesh.t -> real
```

`surfaceArea m` returns the total non-negative surface area of all triangles in `m`.

### <a name="val-signedvolume"></a>`signedVolume`

```sml
val signedVolume : Mesh.t -> real
```

`signedVolume m` computes the signed enclosed volume of `m` via the divergence theorem (exact for watertight meshes).

### <a name="val-massproperties"></a>`massProperties`

```sml
val massProperties : {density : real} -> Mesh.t -> mass_properties
```

`massProperties {density} m` computes exact Mirtich/Eberly surface area, signed volume, center of mass, 3x3 inertia tensors, and principal axes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-massproperties.density"></a>`density` | `real` |  |

## Repair operations

### <a name="val-defaultrepairoptions"></a>`defaultRepairOptions`

```sml
val defaultRepairOptions : repair_options
```

Default repair configuration (weld `1e~9`, remove degenerates/duplicates/unreferenced, fix winding outward, fill holes up to 64 edges).

### <a name="val-weldvertices"></a>`weldVertices`

```sml
val weldVertices : {tolerance : real, preserveAttributes : bool} -> Mesh.t -> Mesh.t
```

`weldVertices {tolerance, preserveAttributes} m` merges coincident vertices within `tolerance` using [`Geom3dSpatial`](../../geom3d/str/Geom3dSpatial.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weldvertices.tolerance"></a>`tolerance` | `real` |  |
| <a name="fld-weldvertices.preserveattributes"></a>`preserveAttributes` | `bool` |  |

### <a name="val-removedegeneratefaces"></a>`removeDegenerateFaces`

```sml
val removeDegenerateFaces : {areaEps : real} -> Mesh.t -> Mesh.t
```

`removeDegenerateFaces {areaEps} m` drops triangles with repeated vertex indices or area `<= areaEps`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-removedegeneratefaces.areaeps"></a>`areaEps` | `real` |  |

### <a name="val-removeduplicatefaces"></a>`removeDuplicateFaces`

```sml
val removeDuplicateFaces : Mesh.t -> Mesh.t
```

`removeDuplicateFaces m` removes duplicate triangles sharing identical sorted vertex index triples.

### <a name="val-removeunreferencedvertices"></a>`removeUnreferencedVertices`

```sml
val removeUnreferencedVertices : Mesh.t -> Mesh.t
```

`removeUnreferencedVertices m` compacts `m` to retain only vertices referenced by at least one triangle.

### <a name="val-splitconnectedcomponents"></a>`splitConnectedComponents`

```sml
val splitConnectedComponents : Mesh.t -> Mesh.t list
```

`splitConnectedComponents m` decomposes `m` into face-connected component submeshes sorted by descending triangle count.

### <a name="val-keeplargestcomponent"></a>`keepLargestComponent`

```sml
val keepLargestComponent : Mesh.t -> Mesh.t
```

`keepLargestComponent m` returns the face-connected component with the most triangles (or [`Mesh.empty`](../sig/MESH.md#val-empty)).

### <a name="val-fixwinding"></a>`fixWinding`

```sml
val fixWinding : {orientOutward : bool} -> Mesh.t -> Mesh.t
```

`fixWinding {orientOutward} m` establishes consistent face winding per connected component and flips closed components outward when `orientOutward` is true.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fixwinding.orientoutward"></a>`orientOutward` | `bool` |  |

### <a name="val-fillholes"></a>`fillHoles`

```sml
val fillHoles : {maxHoleEdges : int, fair : bool} -> Mesh.t -> Mesh.t
```

`fillHoles {maxHoleEdges, fair} m` triangulates open boundary loops up to `maxHoleEdges` via Liepa minimum-dihedral DP with optional fairing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fillholes.maxholeedges"></a>`maxHoleEdges` | `int` |  |
| <a name="fld-fillholes.fair"></a>`fair` | `bool` |  |

### <a name="val-repair"></a>`repair`

```sml
val repair : repair_options -> Mesh.t -> {mesh : Mesh.t, report : mesh_report}
```

`repair opts m` executes the configured repair pipeline deterministically and returns the repaired mesh and post-repair report.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-repair.mesh"></a>`mesh` | `Mesh.t` |  |
| <a name="fld-repair.report"></a>`report` | `mesh_report` |  |

---

<sub>Generated by runedoc from lib/mesh/mesh\_repair\_sig.sml; do not edit.</sub>
