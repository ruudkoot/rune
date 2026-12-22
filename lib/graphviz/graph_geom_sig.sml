(* Pure immutable 2D and 3D resolved graph layout geometry, coordinate
   transforms, bounding boxes, and incremental layout diffing.

   Area: Graphics *)
signature GRAPH_GEOM =
sig
  (* ---- Types ---- *)

  (* Resolved 2D geometry for a single node. *)
  type node_geom = {
    node : Graph.node_id,
    box : Geom2d.box,
    center : Geom2d.point,
    shape : GraphShape.t
  }

  (* Resolved 2D attachment geometry for a single node port. *)
  type port_geom = {
    node : Graph.node_id,
    port : GraphPort.port_id,
    side : GraphPort.port_side,
    pos : Geom2d.point
  }

  (* Resolved 2D container geometry for a compound cluster. *)
  type cluster_geom = {
    cluster : GraphHierarchy.cluster_id,
    box : Geom2d.box,
    labelPos : Geom2d.point option
  }

  (* Resolved 2D routed geometry for a single edge. *)
  type edge_geom = {
    edge : Graph.edge_id,
    segments : Geom2d.segment list,
    bendPoints : Geom2d.point list,
    junctionPoints : Geom2d.point list,
    srcPort : GraphPort.port_id option,
    dstPort : GraphPort.port_id option
  }

  (* Graph element owning a placed label. *)
  datatype label_owner =
      LabelNode of Graph.node_id
    | LabelEdge of Graph.edge_id
    | LabelPort of Graph.node_id * GraphPort.port_id
    | LabelCluster of GraphHierarchy.cluster_id

  (* Resolved 2D geometry for a placed node, edge, port, or cluster label. *)
  type label_geom = {
    owner : label_owner,
    text : string,
    box : Geom2d.box,
    anchor : Geom2d.point,
    angleRad : real,
    followPath : Geom2d.segment list option
  }

  (* Complete immutable 2D resolved graph layout. *)
  type layout = {
    widthPt : real,
    heightPt : real,
    nodes : node_geom vector,
    ports : port_geom vector,
    clusters : cluster_geom vector,
    edges : edge_geom vector,
    labels : label_geom vector,
    bounds : Geom2d.bbox
  }

  (* Resolved 3D geometry for a single node. *)
  type node_geom3d = {
    node : Graph.node_id,
    pos : Geom3d.point3,
    radius : real,
    shape : GraphShape.t
  }

  (* Resolved 3D polyline geometry for a single edge. *)
  type edge_geom3d = {
    edge : Graph.edge_id,
    points : Geom3d.point3 list
  }

  (* Resolved 3D anchor geometry for a placed label. *)
  type label_geom3d = {
    owner : label_owner,
    text : string,
    pos : Geom3d.point3
  }

  (* Complete immutable 3D resolved graph layout. *)
  type layout3d = {
    nodes : node_geom3d vector,
    edges : edge_geom3d vector,
    labels : label_geom3d vector,
    bounds : Geom3d.bbox3
  }

  (* ---- Constructors and bounds ---- *)

  (* Empty 2D layout with zero dimensions and `Geom2d.EmptyBox` bounds.

     Example: `Vector.length (#nodes emptyLayout) = 0 andalso (case #bounds emptyLayout of Geom2d.EmptyBox => true | _ => false)` *)
  val emptyLayout : layout

  (* Empty 3D layout with `Geom3d.EmptyBox3` bounds.

     Example: `Vector.length (#nodes emptyLayout3d) = 0 andalso (case #bounds emptyLayout3d of Geom3d.EmptyBox3 => true | _ => false)` *)
  val emptyLayout3d : layout3d

  (* `makeLayout spec` builds a 2D `layout` and computes its tight `bounds`, `widthPt`, and `heightPt`.

     Example: `let val ng = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}, center = Geom2d.pt (10.0, 5.0), shape = GraphShape.Box} val l = makeLayout {nodes = Vector.fromList [ng], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} in Real.== (#widthPt l, 20.0) andalso Real.== (#heightPt l, 10.0) end` *)
  val makeLayout : {
    nodes : node_geom vector,
    ports : port_geom vector,
    clusters : cluster_geom vector,
    edges : edge_geom vector,
    labels : label_geom vector
  } -> layout

  (* `makeLayout3d spec` builds a 3D `layout3d` and computes its tight 3D bounding box.

     Example: `let val ng = {node = 0, pos = Geom3d.pt3 (1.0, 2.0, 3.0), radius = 0.5, shape = GraphShape.Circle} val l = makeLayout3d {nodes = Vector.fromList [ng], edges = Vector.fromList [], labels = Vector.fromList []} in case #bounds l of Geom3d.Box3 _ => true | Geom3d.EmptyBox3 => false end` *)
  val makeLayout3d : {
    nodes : node_geom3d vector,
    edges : edge_geom3d vector,
    labels : label_geom3d vector
  } -> layout3d

  (* `computeBounds lay` computes the tight 2D bounding box across all nodes, ports, clusters, edges, and labels.

     Example: `case computeBounds emptyLayout of Geom2d.EmptyBox => true | _ => false` *)
  val computeBounds : layout -> Geom2d.bbox

  (* `computeBounds3d lay` computes the tight 3D bounding box across all nodes, edges, and labels.

     Example: `case computeBounds3d emptyLayout3d of Geom3d.EmptyBox3 => true | _ => false` *)
  val computeBounds3d : layout3d -> Geom3d.bbox3

  (* ---- Coordinate transforms and queries ---- *)

  (* `transformLayout m lay` applies 2D affine matrix `m` to every geometric element in `lay`.

     Example: `let val ng = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, center = Geom2d.pt (5.0, 5.0), shape = GraphShape.Box} val l = transformLayout (Geom2d.translate (10.0, 20.0)) (makeLayout {nodes = Vector.fromList [ng], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []}) in case findNode (l, 0) of SOME n => Real.== (#x (#center n), 15.0) | NONE => false end` *)
  val transformLayout : Geom2d.matrix -> layout -> layout

  (* `translateLayout (dx, dy) lay` translates every element in `lay` by `(dx, dy)`.

     Example: `let val ng = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, center = Geom2d.pt (5.0, 5.0), shape = GraphShape.Box} val l = translateLayout (3.0, 4.0) (makeLayout {nodes = Vector.fromList [ng], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []}) in case findNode (l, 0) of SOME n => Real.== (#y (#center n), 9.0) | NONE => false end` *)
  val translateLayout : real * real -> layout -> layout

  (* `fitToBox (targetBox, opts) lay` scales and centers `lay` to fit inside `targetBox` with `#marginPt opts`.

     Example: `let val ng = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 50.0}, center = Geom2d.pt (50.0, 25.0), shape = GraphShape.Box} val l = fitToBox ({minX = 0.0, minY = 0.0, maxX = 200.0, maxY = 200.0}, {marginPt = 0.0, preserveAspect = true}) (makeLayout {nodes = Vector.fromList [ng], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []}) in Real.abs (#widthPt l - 200.0) < 1.0e~9 end` *)
  val fitToBox : Geom2d.box * {marginPt : real, preserveAspect : bool} -> layout -> layout

  (* `transformLayout3d m lay` applies 4x4 homogeneous transform `m` to every node, edge, and label in `lay`.

     Example: `let val ng = {node = 0, pos = Geom3d.origin3, radius = 1.0, shape = GraphShape.Circle} val l = transformLayout3d (Geom3d.translate4 (1.0, 2.0, 3.0)) (makeLayout3d {nodes = Vector.fromList [ng], edges = Vector.fromList [], labels = Vector.fromList []}) in Real.== (#z (#pos (Vector.sub (#nodes l, 0))), 3.0) end` *)
  val transformLayout3d : Geom3d.mat4 -> layout3d -> layout3d

  (* `findNode (lay, u)` returns the `node_geom` for vertex `u`, or `NONE` if absent.

     Example: `not (Option.isSome (findNode (emptyLayout, 0)))` *)
  val findNode : layout * Graph.node_id -> node_geom option

  (* `findEdge (lay, e)` returns the `edge_geom` for edge `e`, or `NONE` if absent.

     Example: `not (Option.isSome (findEdge (emptyLayout, 0)))` *)
  val findEdge : layout * Graph.edge_id -> edge_geom option

  (* `findCluster (lay, c)` returns the `cluster_geom` for cluster `c`, or `NONE` if absent.

     Example: `not (Option.isSome (findCluster (emptyLayout, 0)))` *)
  val findCluster : layout * GraphHierarchy.cluster_id -> cluster_geom option

  (* `findPort (lay, u, pid)` returns the `port_geom` for `(u, pid)`, or `NONE` if absent.

     Example: `not (Option.isSome (findPort (emptyLayout, 0, "p")))` *)
  val findPort : layout * Graph.node_id * GraphPort.port_id -> port_geom option

  (* `layoutDiff (l1, l2)` computes the tight bounding box enclosing all elements that moved, resized, appeared, or disappeared between `l1` and `l2`.

     Example: `case layoutDiff (emptyLayout, emptyLayout) of Geom2d.EmptyBox => true | _ => false` *)
  val layoutDiff : layout * layout -> Geom2d.bbox
end
