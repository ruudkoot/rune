(* Dense array-indexed topological half-edge surface mesh supporting O(1)
   1-ring adjacency circulation, boundary-loop traversal, manifold validation,
   and link-condition-guarded Euler operators.

   Area: Graphics *)
signature HALF_EDGE =
sig
  (* ---- Types ---- *)

  (* Dense topological half-edge mesh with explicit boundary half-edges (`face = ~1`). *)
  type t

  (* Opaque 0-based vertex identifier. *)
  type vert_id = int

  (* Opaque 0-based half-edge identifier. *)
  type halfedge_id = int

  (* Opaque 0-based undirected edge identifier. *)
  type edge_id = int

  (* Opaque 0-based face identifier (`~1` marks exterior boundary half-edges). *)
  type face_id = int

  (* Report returned when converting an arbitrary polygon soup to a manifold half-edge mesh. *)
  type build_report = {
    mesh : t,
    nonManifoldEdges : (int * int) list,
    nonManifoldVertices : int list,
    flippedFaces : int
  }

  (* ---- Construction and conversion ---- *)

  (* `fromMesh m` builds a half-edge mesh from oriented manifold triangle mesh `m`.

     Raises: `MeshError.NonManifold` or `MeshError.Topology` if `m` contains non-manifold edges/vertices or incompatible winding. *)
  val fromMesh : Mesh.t -> t

  (* `fromPolyMesh pm` builds a half-edge mesh from an oriented manifold general polygon mesh `pm`. *)
  val fromPolyMesh : PolyMesh.t -> t

  (* `fromMeshRepair m` constructs a manifold half-edge mesh by splitting non-manifold edges/vertices and re-orienting faces, returning diagnostics. *)
  val fromMeshRepair : Mesh.t -> build_report

  (* `toMesh he` exports `he` to an indexed triangle `Mesh.t` (triangulating non-triangle faces via earcut). *)
  val toMesh : t -> Mesh.t

  (* `toPolyMesh he` exports `he` losslessly to a `PolyMesh.t` preserving all quad and N-gon faces. *)
  val toPolyMesh : t -> PolyMesh.t

  (* ---- Counts and O(1) navigation ---- *)

  (* `vertexCount he` returns the number of live vertices. *)
  val vertexCount : t -> int

  (* `halfEdgeCount he` returns the number of live directed half-edges (including boundary half-edges). *)
  val halfEdgeCount : t -> int

  (* `edgeCount he` returns the number of live undirected edges. *)
  val edgeCount : t -> int

  (* `faceCount he` returns the number of live interior faces. *)
  val faceCount : t -> int

  (* `position (he, v)` returns the 3D position of vertex `v`. *)
  val position : t * vert_id -> Geom3d.point3

  (* `setPosition (he, v, p)` returns an updated `t` with vertex `v` moved to `p`. *)
  val setPosition : t * vert_id * Geom3d.point3 -> t

  (* `origin (he, h)` returns the source vertex of half-edge `h`. *)
  val origin : t * halfedge_id -> vert_id

  (* `target (he, h)` returns the destination vertex of half-edge `h`. *)
  val target : t * halfedge_id -> vert_id

  (* `next (he, h)` returns the next half-edge around the face or boundary loop of `h`. *)
  val next : t * halfedge_id -> halfedge_id

  (* `prev (he, h)` returns the previous half-edge around the face or boundary loop of `h`. *)
  val prev : t * halfedge_id -> halfedge_id

  (* `twin (he, h)` returns the oppositely oriented mate half-edge of `h`. *)
  val twin : t * halfedge_id -> halfedge_id

  (* `face (he, h)` returns `SOME f` for an interior half-edge or `NONE` for a boundary half-edge. *)
  val face : t * halfedge_id -> face_id option

  (* `edge (he, h)` returns the undirected edge owning half-edge `h`. *)
  val edge : t * halfedge_id -> edge_id

  (* `vertexHalfEdge (he, v)` returns an outgoing half-edge from `v` (boundary outgoing if `v` lies on a boundary), or `NONE` if isolated. *)
  val vertexHalfEdge : t * vert_id -> halfedge_id option

  (* `faceHalfEdge (he, f)` returns one half-edge on the boundary of face `f`. *)
  val faceHalfEdge : t * face_id -> halfedge_id

  (* `edgeHalfEdges (he, e)` returns the twin pair `(h0, h1)` of undirected edge `e`. *)
  val edgeHalfEdges : t * edge_id -> halfedge_id * halfedge_id

  (* ---- 1-ring circulation and topological invariants ---- *)

  (* `isBoundaryHalfEdge (he, h)` is `true` iff `face (he, h) = NONE`. *)
  val isBoundaryHalfEdge : t * halfedge_id -> bool

  (* `isBoundaryEdge (he, e)` is `true` iff either half-edge of `e` is on the boundary. *)
  val isBoundaryEdge : t * edge_id -> bool

  (* `isBoundaryVertex (he, v)` is `true` iff `v` lies on at least one boundary edge. *)
  val isBoundaryVertex : t * vert_id -> bool

  (* `vertexOutgoing (he, v)` returns all outgoing half-edges of `v` in counter-clockwise fan order. *)
  val vertexOutgoing : t * vert_id -> halfedge_id list

  (* `vertexNeighbors (he, v)` returns all 1-ring neighbor vertices of `v` in counter-clockwise order. *)
  val vertexNeighbors : t * vert_id -> vert_id list

  (* `vertexFaces (he, v)` returns all incident interior faces around `v` in counter-clockwise order. *)
  val vertexFaces : t * vert_id -> face_id list

  (* `vertexValence (he, v)` returns the degree (number of incident edges) of `v`. *)
  val vertexValence : t * vert_id -> int

  (* `faceHalfEdges (he, f)` returns the ordered cycle of half-edges around face `f`. *)
  val faceHalfEdges : t * face_id -> halfedge_id list

  (* `faceVertices (he, f)` returns the ordered cycle of vertices around face `f`. *)
  val faceVertices : t * face_id -> vert_id list

  (* `boundaryLoops he` returns every closed boundary loop as an ordered list of boundary half-edges. *)
  val boundaryLoops : t -> halfedge_id list list

  (* `isClosed he` is `true` iff `he` has zero boundary edges. *)
  val isClosed : t -> bool

  (* `eulerCharacteristic he` returns `V - E + F`. *)
  val eulerCharacteristic : t -> int

  (* `genus he` returns the topological genus of a single closed connected orientable surface, or `NONE` if open or multi-component. *)
  val genus : t -> int option

  (* `verifyInvariants he` checks twin involution, `next`/`prev` inverse, face cycle closure, and vertex fan consistency. *)
  val verifyInvariants : t -> unit

  (* ---- Link-condition-guarded Euler operators ---- *)

  (* `canFlipEdge (he, e)` is `true` iff `e` is an interior edge between two triangles whose opposite vertices are not already connected. *)
  val canFlipEdge : t * edge_id -> bool

  (* `flipEdge (he, e)` performs a counter-clockwise diagonal flip on triangle-pair edge `e`. *)
  val flipEdge : t * edge_id -> t

  (* `splitEdge (he, e, pos)` inserts a new vertex at `pos` splitting edge `e` and its adjacent triangles, returning `(he', newVert)`. *)
  val splitEdge : t * edge_id * Geom3d.point3 -> t * vert_id

  (* `canCollapseEdge (he, e)` tests the manifold link condition for safely collapsing triangle edge `e`. *)
  val canCollapseEdge : t * edge_id -> bool

  (* `collapseEdge (he, e, newPos)` collapses edge `e` to a single vertex at `newPos`, returning `(he', keptVert)`. *)
  val collapseEdge : t * edge_id * Geom3d.point3 -> t * vert_id

  (* `splitFace (he, f, pos)` inserts a center vertex at `pos` splitting face `f` into triangles, returning `(he', newVert)`. *)
  val splitFace : t * face_id * Geom3d.point3 -> t * vert_id
end
