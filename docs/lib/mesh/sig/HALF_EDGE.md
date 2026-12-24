# signature HALF_EDGE

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **HALF_EDGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 47 of 47 entries documented |
| Tests | not listed |
| Source | [lib/mesh/half\_edge\_sig.sml](../../../../lib/mesh/half_edge_sig.sml) |

## Synopsis

```sml
signature HALF_EDGE
structure HalfEdge :> HALF_EDGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HalfEdge`](../str/HalfEdge.md) |  | [lib/mesh/half\_edge.sml](../../../../lib/mesh/half_edge.sml) |

Dense array-indexed topological half-edge surface mesh supporting O(1)
1-ring adjacency circulation, boundary-loop traversal, manifold validation,
and link-condition-guarded Euler operators.

## Contents

[Types](#types) &middot;
[Construction and conversion](#construction-and-conversion) &middot;
[Counts and O(1) navigation](#counts-and-o1-navigation) &middot;
[1-ring circulation and topological invariants](#1-ring-circulation-and-topological-invariants) &middot;
[Link-condition-guarded Euler operators](#link-condition-guarded-euler-operators)

## Interface

<pre>
signature HALF_EDGE =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-vert_id">vert_id</a> = int
  type <a href="#type-halfedge_id">halfedge_id</a> = int
  type <a href="#type-edge_id">edge_id</a> = int
  type <a href="#type-face_id">face_id</a> = int
  type <a href="#type-build_report">build_report</a> = {
    <a href="#fld-build_report.mesh">mesh</a> : t,
    <a href="#fld-build_report.nonmanifoldedges">nonManifoldEdges</a> : (int * int) list,
    <a href="#fld-build_report.nonmanifoldvertices">nonManifoldVertices</a> : int list,
    <a href="#fld-build_report.flippedfaces">flippedFaces</a> : int
  }
  val <a href="#val-frommesh">fromMesh</a> : Mesh.t -&gt; t
  val <a href="#val-frompolymesh">fromPolyMesh</a> : PolyMesh.t -&gt; t
  val <a href="#val-frommeshrepair">fromMeshRepair</a> : Mesh.t -&gt; build_report
  val <a href="#val-tomesh">toMesh</a> : t -&gt; Mesh.t
  val <a href="#val-topolymesh">toPolyMesh</a> : t -&gt; PolyMesh.t
  val <a href="#val-vertexcount">vertexCount</a> : t -&gt; int
  val <a href="#val-halfedgecount">halfEdgeCount</a> : t -&gt; int
  val <a href="#val-edgecount">edgeCount</a> : t -&gt; int
  val <a href="#val-facecount">faceCount</a> : t -&gt; int
  val <a href="#val-position">position</a> : t * vert_id -&gt; Geom3d.point3
  val <a href="#val-setposition">setPosition</a> : t * vert_id * Geom3d.point3 -&gt; t
  val <a href="#val-origin">origin</a> : t * halfedge_id -&gt; vert_id
  val <a href="#val-target">target</a> : t * halfedge_id -&gt; vert_id
  val <a href="#val-next">next</a> : t * halfedge_id -&gt; halfedge_id
  val <a href="#val-prev">prev</a> : t * halfedge_id -&gt; halfedge_id
  val <a href="#val-twin">twin</a> : t * halfedge_id -&gt; halfedge_id
  val <a href="#val-face">face</a> : t * halfedge_id -&gt; face_id option
  val <a href="#val-edge">edge</a> : t * halfedge_id -&gt; edge_id
  val <a href="#val-vertexhalfedge">vertexHalfEdge</a> : t * vert_id -&gt; halfedge_id option
  val <a href="#val-facehalfedge">faceHalfEdge</a> : t * face_id -&gt; halfedge_id
  val <a href="#val-edgehalfedges">edgeHalfEdges</a> : t * edge_id -&gt; halfedge_id * halfedge_id
  val <a href="#val-isboundaryhalfedge">isBoundaryHalfEdge</a> : t * halfedge_id -&gt; bool
  val <a href="#val-isboundaryedge">isBoundaryEdge</a> : t * edge_id -&gt; bool
  val <a href="#val-isboundaryvertex">isBoundaryVertex</a> : t * vert_id -&gt; bool
  val <a href="#val-vertexoutgoing">vertexOutgoing</a> : t * vert_id -&gt; halfedge_id list
  val <a href="#val-vertexneighbors">vertexNeighbors</a> : t * vert_id -&gt; vert_id list
  val <a href="#val-vertexfaces">vertexFaces</a> : t * vert_id -&gt; face_id list
  val <a href="#val-vertexvalence">vertexValence</a> : t * vert_id -&gt; int
  val <a href="#val-facehalfedges">faceHalfEdges</a> : t * face_id -&gt; halfedge_id list
  val <a href="#val-facevertices">faceVertices</a> : t * face_id -&gt; vert_id list
  val <a href="#val-boundaryloops">boundaryLoops</a> : t -&gt; halfedge_id list list
  val <a href="#val-isclosed">isClosed</a> : t -&gt; bool
  val <a href="#val-eulercharacteristic">eulerCharacteristic</a> : t -&gt; int
  val <a href="#val-genus">genus</a> : t -&gt; int option
  val <a href="#val-verifyinvariants">verifyInvariants</a> : t -&gt; unit
  val <a href="#val-canflipedge">canFlipEdge</a> : t * edge_id -&gt; bool
  val <a href="#val-flipedge">flipEdge</a> : t * edge_id -&gt; t
  val <a href="#val-splitedge">splitEdge</a> : t * edge_id * Geom3d.point3 -&gt; t * vert_id
  val <a href="#val-cancollapseedge">canCollapseEdge</a> : t * edge_id -&gt; bool
  val <a href="#val-collapseedge">collapseEdge</a> : t * edge_id * Geom3d.point3 -&gt; t * vert_id
  val <a href="#val-splitface">splitFace</a> : t * face_id * Geom3d.point3 -&gt; t * vert_id
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Dense topological half-edge mesh with explicit boundary half-edges (`face = ~1`).

### <a name="type-vert_id"></a>`vert_id`

```sml
type vert_id = int
```

Opaque 0-based vertex identifier.

### <a name="type-halfedge_id"></a>`halfedge_id`

```sml
type halfedge_id = int
```

Opaque 0-based half-edge identifier.

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = int
```

Opaque 0-based undirected edge identifier.

### <a name="type-face_id"></a>`face_id`

```sml
type face_id = int
```

Opaque 0-based face identifier (`~1` marks exterior boundary half-edges).

### <a name="type-build_report"></a>`build_report`

```sml
type build_report = {
  mesh : t,
  nonManifoldEdges : (int * int) list,
  nonManifoldVertices : int list,
  flippedFaces : int
}
```

Report returned when converting an arbitrary polygon soup to a manifold half-edge mesh.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build_report.mesh"></a>`mesh` | `t` |  |
| <a name="fld-build_report.nonmanifoldedges"></a>`nonManifoldEdges` | `(int * int) list` |  |
| <a name="fld-build_report.nonmanifoldvertices"></a>`nonManifoldVertices` | `int list` |  |
| <a name="fld-build_report.flippedfaces"></a>`flippedFaces` | `int` |  |

## Construction and conversion

### <a name="val-frommesh"></a>`fromMesh`

```sml
val fromMesh : Mesh.t -> t
```

`fromMesh m` builds a half-edge mesh from oriented manifold triangle mesh `m`.

**Raises** [`MeshError.NonManifold`](../sig/MESH_ERROR.md#con-nonmanifold) or [`MeshError.Topology`](../sig/MESH_ERROR.md#con-topology) if `m` contains non-manifold edges/vertices or incompatible winding.

### <a name="val-frompolymesh"></a>`fromPolyMesh`

```sml
val fromPolyMesh : PolyMesh.t -> t
```

`fromPolyMesh pm` builds a half-edge mesh from an oriented manifold general polygon mesh `pm`.

### <a name="val-frommeshrepair"></a>`fromMeshRepair`

```sml
val fromMeshRepair : Mesh.t -> build_report
```

`fromMeshRepair m` constructs a manifold half-edge mesh by splitting non-manifold edges/vertices and re-orienting faces, returning diagnostics.

### <a name="val-tomesh"></a>`toMesh`

```sml
val toMesh : t -> Mesh.t
```

`toMesh he` exports `he` to an indexed triangle [`Mesh.t`](../sig/MESH.md#type-t) (triangulating non-triangle faces via earcut).

### <a name="val-topolymesh"></a>`toPolyMesh`

```sml
val toPolyMesh : t -> PolyMesh.t
```

`toPolyMesh he` exports `he` losslessly to a [`PolyMesh.t`](../sig/POLY_MESH.md#type-t) preserving all quad and N-gon faces.

## Counts and O(1) navigation

### <a name="val-vertexcount"></a>`vertexCount`

```sml
val vertexCount : t -> int
```

`vertexCount he` returns the number of live vertices.

### <a name="val-halfedgecount"></a>`halfEdgeCount`

```sml
val halfEdgeCount : t -> int
```

`halfEdgeCount he` returns the number of live directed half-edges (including boundary half-edges).

### <a name="val-edgecount"></a>`edgeCount`

```sml
val edgeCount : t -> int
```

`edgeCount he` returns the number of live undirected edges.

### <a name="val-facecount"></a>`faceCount`

```sml
val faceCount : t -> int
```

`faceCount he` returns the number of live interior faces.

### <a name="val-position"></a>`position`

```sml
val position : t * vert_id -> Geom3d.point3
```

`position (he, v)` returns the 3D position of vertex `v`.

### <a name="val-setposition"></a>`setPosition`

```sml
val setPosition : t * vert_id * Geom3d.point3 -> t
```

`setPosition (he, v, p)` returns an updated [`t`](#type-t) with vertex `v` moved to `p`.

### <a name="val-origin"></a>`origin`

```sml
val origin : t * halfedge_id -> vert_id
```

`origin (he, h)` returns the source vertex of half-edge `h`.

### <a name="val-target"></a>`target`

```sml
val target : t * halfedge_id -> vert_id
```

`target (he, h)` returns the destination vertex of half-edge `h`.

### <a name="val-next"></a>`next`

```sml
val next : t * halfedge_id -> halfedge_id
```

`next (he, h)` returns the next half-edge around the face or boundary loop of `h`.

### <a name="val-prev"></a>`prev`

```sml
val prev : t * halfedge_id -> halfedge_id
```

`prev (he, h)` returns the previous half-edge around the face or boundary loop of `h`.

### <a name="val-twin"></a>`twin`

```sml
val twin : t * halfedge_id -> halfedge_id
```

`twin (he, h)` returns the oppositely oriented mate half-edge of `h`.

### <a name="val-face"></a>`face`

```sml
val face : t * halfedge_id -> face_id option
```

`face (he, h)` returns `SOME f` for an interior half-edge or `NONE` for a boundary half-edge.

### <a name="val-edge"></a>`edge`

```sml
val edge : t * halfedge_id -> edge_id
```

`edge (he, h)` returns the undirected edge owning half-edge `h`.

### <a name="val-vertexhalfedge"></a>`vertexHalfEdge`

```sml
val vertexHalfEdge : t * vert_id -> halfedge_id option
```

`vertexHalfEdge (he, v)` returns an outgoing half-edge from `v` (boundary outgoing if `v` lies on a boundary), or `NONE` if isolated.

### <a name="val-facehalfedge"></a>`faceHalfEdge`

```sml
val faceHalfEdge : t * face_id -> halfedge_id
```

`faceHalfEdge (he, f)` returns one half-edge on the boundary of face `f`.

### <a name="val-edgehalfedges"></a>`edgeHalfEdges`

```sml
val edgeHalfEdges : t * edge_id -> halfedge_id * halfedge_id
```

`edgeHalfEdges (he, e)` returns the twin pair `(h0, h1)` of undirected edge `e`.

## 1-ring circulation and topological invariants

### <a name="val-isboundaryhalfedge"></a>`isBoundaryHalfEdge`

```sml
val isBoundaryHalfEdge : t * halfedge_id -> bool
```

`isBoundaryHalfEdge (he, h)` is `true` iff `face (he, h) = NONE`.

### <a name="val-isboundaryedge"></a>`isBoundaryEdge`

```sml
val isBoundaryEdge : t * edge_id -> bool
```

`isBoundaryEdge (he, e)` is `true` iff either half-edge of `e` is on the boundary.

### <a name="val-isboundaryvertex"></a>`isBoundaryVertex`

```sml
val isBoundaryVertex : t * vert_id -> bool
```

`isBoundaryVertex (he, v)` is `true` iff `v` lies on at least one boundary edge.

### <a name="val-vertexoutgoing"></a>`vertexOutgoing`

```sml
val vertexOutgoing : t * vert_id -> halfedge_id list
```

`vertexOutgoing (he, v)` returns all outgoing half-edges of `v` in counter-clockwise fan order.

### <a name="val-vertexneighbors"></a>`vertexNeighbors`

```sml
val vertexNeighbors : t * vert_id -> vert_id list
```

`vertexNeighbors (he, v)` returns all 1-ring neighbor vertices of `v` in counter-clockwise order.

### <a name="val-vertexfaces"></a>`vertexFaces`

```sml
val vertexFaces : t * vert_id -> face_id list
```

`vertexFaces (he, v)` returns all incident interior faces around `v` in counter-clockwise order.

### <a name="val-vertexvalence"></a>`vertexValence`

```sml
val vertexValence : t * vert_id -> int
```

`vertexValence (he, v)` returns the degree (number of incident edges) of `v`.

### <a name="val-facehalfedges"></a>`faceHalfEdges`

```sml
val faceHalfEdges : t * face_id -> halfedge_id list
```

`faceHalfEdges (he, f)` returns the ordered cycle of half-edges around face `f`.

### <a name="val-facevertices"></a>`faceVertices`

```sml
val faceVertices : t * face_id -> vert_id list
```

`faceVertices (he, f)` returns the ordered cycle of vertices around face `f`.

### <a name="val-boundaryloops"></a>`boundaryLoops`

```sml
val boundaryLoops : t -> halfedge_id list list
```

`boundaryLoops he` returns every closed boundary loop as an ordered list of boundary half-edges.

### <a name="val-isclosed"></a>`isClosed`

```sml
val isClosed : t -> bool
```

`isClosed he` is `true` iff `he` has zero boundary edges.

### <a name="val-eulercharacteristic"></a>`eulerCharacteristic`

```sml
val eulerCharacteristic : t -> int
```

`eulerCharacteristic he` returns `V - E + F`.

### <a name="val-genus"></a>`genus`

```sml
val genus : t -> int option
```

`genus he` returns the topological genus of a single closed connected orientable surface, or `NONE` if open or multi-component.

### <a name="val-verifyinvariants"></a>`verifyInvariants`

```sml
val verifyInvariants : t -> unit
```

`verifyInvariants he` checks twin involution, [`next`](#val-next)/[`prev`](#val-prev) inverse, face cycle closure, and vertex fan consistency.

## Link-condition-guarded Euler operators

### <a name="val-canflipedge"></a>`canFlipEdge`

```sml
val canFlipEdge : t * edge_id -> bool
```

`canFlipEdge (he, e)` is `true` iff `e` is an interior edge between two triangles whose opposite vertices are not already connected.

### <a name="val-flipedge"></a>`flipEdge`

```sml
val flipEdge : t * edge_id -> t
```

`flipEdge (he, e)` performs a counter-clockwise diagonal flip on triangle-pair edge `e`.

### <a name="val-splitedge"></a>`splitEdge`

```sml
val splitEdge : t * edge_id * Geom3d.point3 -> t * vert_id
```

`splitEdge (he, e, pos)` inserts a new vertex at `pos` splitting edge `e` and its adjacent triangles, returning `(he', newVert)`.

### <a name="val-cancollapseedge"></a>`canCollapseEdge`

```sml
val canCollapseEdge : t * edge_id -> bool
```

`canCollapseEdge (he, e)` tests the manifold link condition for safely collapsing triangle edge `e`.

### <a name="val-collapseedge"></a>`collapseEdge`

```sml
val collapseEdge : t * edge_id * Geom3d.point3 -> t * vert_id
```

`collapseEdge (he, e, newPos)` collapses edge `e` to a single vertex at `newPos`, returning `(he', keptVert)`.

### <a name="val-splitface"></a>`splitFace`

```sml
val splitFace : t * face_id * Geom3d.point3 -> t * vert_id
```

`splitFace (he, f, pos)` inserts a center vertex at `pos` splitting face `f` into triangles, returning `(he', newVert)`.

---

<sub>Generated by runedoc from lib/mesh/half\_edge\_sig.sml; do not edit.</sub>
