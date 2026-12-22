(* Combinatorial planar half-edge (DCEL) embedding with iterative face
   traversal, Euler verification, and dual graph construction.

   Area: Mathematics, time, and finance *)
signature GRAPH_EMBED =
sig
  (* Dense 0-based vertex identifier in `0 .. nodeCount e - 1`. *)
  type node_id = int

  (* Dense 0-based half-edge (dart) identifier in `0 .. dartCount e - 1`. *)
  type dart_id = int

  (* Dense 0-based face identifier in `0 .. faceCount e - 1`. *)
  type face_id = int

  (* Immutable combinatorial planar half-edge (DCEL) embedding. *)
  type t

  (* `fromDarts spec` constructs a DCEL embedding from validated half-edge permutations.

     Traces faces iteratively in O(D) time and selects `outerFace` (defaulting to face `0`).

     Raises: `GraphError.GraphError` with `InvalidArgument` or `NotPlanar` if DCEL invariants fail. *)
  val fromDarts : {
    nodeCount : int,
    darts : {origin : node_id, twin : dart_id, next : dart_id} list,
    outerFace : face_id option
  } -> t

  (* `fromRotationSystem spec` builds a DCEL embedding from CCW cyclic outgoing dart orders per vertex.

     Edge `e` corresponds to darts `2 * e` (`u -> v`) and `2 * e + 1` (`v -> u`).

     Raises: `GraphError.GraphError` if vertex indices, dart permutations, or endpoints are invalid.

     Example: `verifyEuler (fromRotationSystem {nodeCount = 3, edgeEndpoints = Vector.fromList [(0, 1), (1, 2), (2, 0)], dartOrder = Vector.fromList [[0, 5], [2, 1], [4, 3]], outerFaceDart = SOME 1})` *)
  val fromRotationSystem : {
    nodeCount : int,
    edgeEndpoints : (node_id * node_id) vector,
    dartOrder : dart_id list vector,
    outerFaceDart : dart_id option
  } -> t

  (* `nodeCount emb` returns the number of vertices in `emb`. *)
  val nodeCount : t -> int

  (* `edgeCount emb` returns the number of undirected edges (`dartCount emb div 2`). *)
  val edgeCount : t -> int

  (* `dartCount emb` returns the number of half-edges (darts) in `emb`. *)
  val dartCount : t -> int

  (* `faceCount emb` returns the number of faces in `emb`. *)
  val faceCount : t -> int

  (* `twin (emb, d)` returns the opposite half-edge of `d` in O(1) time.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `d` is out of range. *)
  val twin : t * dart_id -> dart_id

  (* `next (emb, d)` returns the next half-edge around `face (emb, d)` in O(1) time.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `d` is out of range. *)
  val next : t * dart_id -> dart_id

  (* `prev (emb, d)` returns the previous half-edge around `face (emb, d)` in O(1) time.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `d` is out of range. *)
  val prev : t * dart_id -> dart_id

  (* `origin (emb, d)` returns the origin vertex of half-edge `d` in O(1) time.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `d` is out of range. *)
  val origin : t * dart_id -> node_id

  (* `target (emb, d)` returns the target vertex of half-edge `d` (`origin (emb, twin (emb, d))`).

     Raises: `GraphError.GraphError` with `InvalidEdge` if `d` is out of range. *)
  val target : t * dart_id -> node_id

  (* `face (emb, d)` returns the face identifier to the left of half-edge `d` in O(1) time.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `d` is out of range. *)
  val face : t * dart_id -> face_id

  (* `outerFace emb` returns the designated exterior face identifier.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `faceCount emb = 0`. *)
  val outerFace : t -> face_id

  (* `withOuterFace (emb, f)` returns `emb` with designated outer face `f`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `f` is out of range. *)
  val withOuterFace : t * face_id -> t

  (* `faces emb` returns all face identifiers `0 .. faceCount emb - 1` in ascending order. *)
  val faces : t -> face_id list

  (* `faceBoundary (emb, f)` returns the cyclic list of darts bounding face `f` iteratively.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `f` is out of range. *)
  val faceBoundary : t * face_id -> dart_id list

  (* `faceVertices (emb, f)` returns the cyclic list of origin vertices along face `f`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `f` is out of range. *)
  val faceVertices : t * face_id -> node_id list

  (* `vertexDarts (emb, u)` returns the outgoing darts around vertex `u` in cyclic order.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of range. *)
  val vertexDarts : t * node_id -> dart_id list

  (* `verifyEuler emb` verifies DCEL involution/incidence invariants and planar Euler characteristic. *)
  val verifyEuler : t -> bool

  (* `dualGraph emb` builds the undirected planar dual multigraph over faces, labeling edges with dart ids. *)
  val dualGraph : t -> (face_id, dart_id) Graph.t
end
