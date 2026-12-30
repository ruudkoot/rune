(* Pure immutable 2D and 3D resolved graph layout geometry, coordinate
   transforms, bounding boxes, and incremental layout diffing.

   Implements: GRAPH_GEOM *)
structure GraphGeom :> GRAPH_GEOM =
struct
  structure G = Geom2d
  structure G3 = Geom3d

  type node_geom = {
    node : Graph.node_id,
    box : G.box,
    center : G.point,
    shape : GraphShape.t
  }

  type port_geom = {
    node : Graph.node_id,
    port : GraphPort.port_id,
    side : GraphPort.port_side,
    pos : G.point
  }

  type cluster_geom = {
    cluster : GraphHierarchy.cluster_id,
    box : G.box,
    labelPos : G.point option
  }

  type edge_geom = {
    edge : Graph.edge_id,
    segments : G.segment list,
    bendPoints : G.point list,
    junctionPoints : G.point list,
    srcPort : GraphPort.port_id option,
    dstPort : GraphPort.port_id option
  }

  datatype label_owner =
      LabelNode of Graph.node_id
    | LabelEdge of Graph.edge_id
    | LabelPort of Graph.node_id * GraphPort.port_id
    | LabelCluster of GraphHierarchy.cluster_id

  type label_geom = {
    owner : label_owner,
    text : string,
    box : G.box,
    anchor : G.point,
    angleRad : real,
    followPath : G.segment list option
  }

  type layout = {
    widthPt : real,
    heightPt : real,
    nodes : node_geom vector,
    ports : port_geom vector,
    clusters : cluster_geom vector,
    edges : edge_geom vector,
    labels : label_geom vector,
    bounds : G.bbox
  }

  type node_geom3d = {
    node : Graph.node_id,
    pos : G3.point3,
    radius : real,
    shape : GraphShape.t
  }

  type edge_geom3d = {
    edge : Graph.edge_id,
    points : G3.point3 list
  }

  type label_geom3d = {
    owner : label_owner,
    text : string,
    pos : G3.point3
  }

  type layout3d = {
    nodes : node_geom3d vector,
    edges : edge_geom3d vector,
    labels : label_geom3d vector,
    bounds : G3.bbox3
  }

  val emptyLayout : layout = {
    widthPt = 0.0,
    heightPt = 0.0,
    nodes = Vector.fromList [],
    ports = Vector.fromList [],
    clusters = Vector.fromList [],
    edges = Vector.fromList [],
    labels = Vector.fromList [],
    bounds = G.EmptyBox
  }

  val emptyLayout3d : layout3d = {
    nodes = Vector.fromList [],
    edges = Vector.fromList [],
    labels = Vector.fromList [],
    bounds = G3.EmptyBox3
  }

  fun boxToBBox (b : G.box) : G.bbox =
    if Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
       andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
    then G.Box {
      minX = Real.min (#minX b, #maxX b),
      minY = Real.min (#minY b, #maxY b),
      maxX = Real.max (#minX b, #maxX b),
      maxY = Real.max (#minY b, #maxY b)
    }
    else G.EmptyBox

  fun edgeBBox (e : edge_geom) : G.bbox =
    let
      val b0 = List.foldl (fn (seg, acc) =>
        if G.isFiniteSegment seg then G.unionBBox (acc, G.Box (G.segmentBounds seg))
        else acc) G.EmptyBox (#segments e)
      val b1 = List.foldl (fn (p, acc) =>
        if G.isFinitePoint p then G.expandBBox (acc, p) else acc) b0 (#bendPoints e)
    in
      List.foldl (fn (p, acc) =>
        if G.isFinitePoint p then G.expandBBox (acc, p) else acc) b1 (#junctionPoints e)
    end

  fun computeBounds (lay : layout) : G.bbox =
    let
      val bNodes = Vector.foldl (fn (ng : node_geom, acc) =>
        let val bb = boxToBBox (#box ng)
            val bb' = if G.isFinitePoint (#center ng) then G.expandBBox (bb, #center ng) else bb
        in G.unionBBox (acc, bb') end) G.EmptyBox (#nodes lay)
      val bPorts = Vector.foldl (fn (pg : port_geom, acc) =>
        if G.isFinitePoint (#pos pg) then G.expandBBox (acc, #pos pg) else acc) bNodes (#ports lay)
      val bClusters = Vector.foldl (fn (cg : cluster_geom, acc) =>
        let val bb = boxToBBox (#box cg)
            val bb' =
              case #labelPos cg of
                SOME p => if G.isFinitePoint p then G.expandBBox (bb, p) else bb
              | NONE => bb
        in G.unionBBox (acc, bb') end) bPorts (#clusters lay)
      val bEdges = Vector.foldl (fn (eg : edge_geom, acc) =>
        G.unionBBox (acc, edgeBBox eg)) bClusters (#edges lay)
    in
      Vector.foldl (fn (lg : label_geom, acc) =>
        let val bb = boxToBBox (#box lg)
            val bb' = if G.isFinitePoint (#anchor lg) then G.expandBBox (bb, #anchor lg) else bb
        in G.unionBBox (acc, bb') end) bEdges (#labels lay)
    end

  fun isFinitePt3 (p : G3.point3) : bool =
    Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p)

  fun computeBounds3d (lay : layout3d) : G3.bbox3 =
    let
      val bNodes = Vector.foldl (fn (ng : node_geom3d, acc) =>
        let
          val p = #pos ng
        in
          if isFinitePt3 p then
            let
              val r = if Real.isFinite (#radius ng) andalso #radius ng > 0.0 then #radius ng else 0.0
              val nb = G3.padBBox3 r (G3.pointBox3 p)
            in
              G3.unionBox3 (acc, nb)
            end
          else acc
        end) G3.EmptyBox3 (#nodes lay)
      val bEdges = Vector.foldl (fn (eg : edge_geom3d, acc) =>
        List.foldl (fn (p, a) =>
          if isFinitePt3 p then G3.expandBox3 (a, p) else a) acc (#points eg)) bNodes (#edges lay)
    in
      Vector.foldl (fn (lg : label_geom3d, acc) =>
        if isFinitePt3 (#pos lg) then G3.expandBox3 (acc, #pos lg) else acc) bEdges (#labels lay)
    end

  fun dimsFromBBox (bb : G.bbox) : real * real =
    case bb of
      G.EmptyBox => (0.0, 0.0)
    | G.Box b => (Real.max (0.0, #maxX b - #minX b), Real.max (0.0, #maxY b - #minY b))

  fun makeLayout {nodes, ports, clusters, edges, labels} : layout =
    let
      val lay0 : layout = {
        widthPt = 0.0,
        heightPt = 0.0,
        nodes = nodes,
        ports = ports,
        clusters = clusters,
        edges = edges,
        labels = labels,
        bounds = G.EmptyBox
      }
      val bb = computeBounds lay0
      val (w, h) = dimsFromBBox bb
    in
      {
        widthPt = w,
        heightPt = h,
        nodes = nodes,
        ports = ports,
        clusters = clusters,
        edges = edges,
        labels = labels,
        bounds = bb
      }
    end

  fun makeLayout3d {nodes, edges, labels} : layout3d =
    let
      val lay0 : layout3d = {
        nodes = nodes,
        edges = edges,
        labels = labels,
        bounds = G3.EmptyBox3
      }
    in
      {
        nodes = nodes,
        edges = edges,
        labels = labels,
        bounds = computeBounds3d lay0
      }
    end

  fun transformAngle (m : G.matrix, ang : real) : real =
    let
      val v = G.vec (Math.cos ang, Math.sin ang)
      val v' = G.applyVec (m, v)
    in
      if G.normSq v' > 1.0e~20 then Math.atan2 (#dy v', #dx v') else ang
    end

  fun transformLayout (m : G.matrix) (lay : layout) : layout =
    if not (G.isFiniteMatrix m) then lay
    else
      let
        val nodes' = Vector.map (fn ng : node_geom => {
          node = #node ng,
          box = G.applyBox (m, #box ng),
          center = G.applyPoint (m, #center ng),
          shape = #shape ng
        }) (#nodes lay)
        val ports' = Vector.map (fn pg : port_geom => {
          node = #node pg,
          port = #port pg,
          side = #side pg,
          pos = G.applyPoint (m, #pos pg)
        }) (#ports lay)
        val clusters' = Vector.map (fn cg : cluster_geom => {
          cluster = #cluster cg,
          box = G.applyBox (m, #box cg),
          labelPos = Option.map (fn p => G.applyPoint (m, p)) (#labelPos cg)
        }) (#clusters lay)
        val edges' = Vector.map (fn eg : edge_geom => {
          edge = #edge eg,
          segments = List.map (fn s => G.transformSegment (m, s)) (#segments eg),
          bendPoints = List.map (fn p => G.applyPoint (m, p)) (#bendPoints eg),
          junctionPoints = List.map (fn p => G.applyPoint (m, p)) (#junctionPoints eg),
          srcPort = #srcPort eg,
          dstPort = #dstPort eg
        }) (#edges lay)
        val labels' = Vector.map (fn lg : label_geom => {
          owner = #owner lg,
          text = #text lg,
          box = G.applyBox (m, #box lg),
          anchor = G.applyPoint (m, #anchor lg),
          angleRad = transformAngle (m, #angleRad lg),
          followPath = Option.map (List.map (fn s => G.transformSegment (m, s))) (#followPath lg)
        }) (#labels lay)
      in
        makeLayout {
          nodes = nodes',
          ports = ports',
          clusters = clusters',
          edges = edges',
          labels = labels'
        }
      end

  fun translateLayout (dx : real, dy : real) (lay : layout) : layout =
    transformLayout (G.translate (dx, dy)) lay

  fun fitToBox (targetBox : G.box, {marginPt, preserveAspect}) (lay : layout) : layout =
    if not (Real.isFinite (#minX targetBox) andalso Real.isFinite (#minY targetBox)
            andalso Real.isFinite (#maxX targetBox) andalso Real.isFinite (#maxY targetBox)) then
      lay
    else
      let
        val tb = {
          minX = Real.min (#minX targetBox, #maxX targetBox),
          minY = Real.min (#minY targetBox, #maxY targetBox),
          maxX = Real.max (#minX targetBox, #maxX targetBox),
          maxY = Real.max (#minY targetBox, #maxY targetBox)
        }
        val tw = Real.max (0.0, #maxX tb - #minX tb)
        val th = Real.max (0.0, #maxY tb - #minY tb)
        val m = if Real.isFinite marginPt andalso marginPt > 0.0 then marginPt else 0.0
        val inner = G.padBox (~m) tb
      in
        case #bounds lay of
          G.EmptyBox =>
            {
              widthPt = tw,
              heightPt = th,
              nodes = #nodes lay,
              ports = #ports lay,
              clusters = #clusters lay,
              edges = #edges lay,
              labels = #labels lay,
              bounds = G.EmptyBox
            }
        | G.Box sb =>
            let
              val sw = #maxX sb - #minX sb
              val sh = #maxY sb - #minY sb
              val mat =
                if sw <= 1.0e~9 andalso sh <= 1.0e~9 then
                  let
                    val sc = G.boxCenter sb
                    val tc = G.boxCenter inner
                  in
                    G.translate (#x tc - #x sc, #y tc - #y sc)
                  end
                else
                  let
                    val (vbMinX, vbMaxX) =
                      if sw <= 1.0e~9 then (#minX sb - 0.5, #minX sb + 0.5)
                      else (#minX sb, #maxX sb)
                    val (vbMinY, vbMaxY) =
                      if sh <= 1.0e~9 then (#minY sb - 0.5, #minY sb + 0.5)
                      else (#minY sb, #maxY sb)
                    val vb = {minX = vbMinX, minY = vbMinY, maxX = vbMaxX, maxY = vbMaxY}
                  in
                    if preserveAspect then
                      G.viewBoxMatrix {
                        viewBox = vb,
                        viewport = inner,
                        align = G.XMidYMid,
                        meetOrSlice = G.Meet
                      }
                    else
                      G.viewBoxMatrix {
                        viewBox = vb,
                        viewport = inner,
                        align = G.AlignNone,
                        meetOrSlice = G.Meet
                      }
                  end
              val fitted = transformLayout mat lay
            in
              {
                widthPt = tw,
                heightPt = th,
                nodes = #nodes fitted,
                ports = #ports fitted,
                clusters = #clusters fitted,
                edges = #edges fitted,
                labels = #labels fitted,
                bounds = #bounds fitted
              }
            end
      end

  fun transformLayout3d (m : G3.mat4) (lay : layout3d) : layout3d =
    if not (Vector.all Real.isFinite (G3.toCols4 m)) then lay
    else
      let
        val nodes' = Vector.map (fn ng : node_geom3d => {
          node = #node ng,
          pos = G3.transformPoint4 (m, #pos ng),
          radius = #radius ng,
          shape = #shape ng
        }) (#nodes lay)
        val edges' = Vector.map (fn eg : edge_geom3d => {
          edge = #edge eg,
          points = List.map (fn p => G3.transformPoint4 (m, p)) (#points eg)
        }) (#edges lay)
        val labels' = Vector.map (fn lg : label_geom3d => {
          owner = #owner lg,
          text = #text lg,
          pos = G3.transformPoint4 (m, #pos lg)
        }) (#labels lay)
      in
        makeLayout3d {nodes = nodes', edges = edges', labels = labels'}
      end

  fun findNode (lay : layout, u : Graph.node_id) : node_geom option =
    Vector.find (fn ng : node_geom => #node ng = u) (#nodes lay)

  fun findEdge (lay : layout, e : Graph.edge_id) : edge_geom option =
    Vector.find (fn eg : edge_geom => #edge eg = e) (#edges lay)

  fun findCluster (lay : layout, c : GraphHierarchy.cluster_id) : cluster_geom option =
    Vector.find (fn cg : cluster_geom => #cluster cg = c) (#clusters lay)

  fun findPort (lay : layout, u : Graph.node_id, pid : GraphPort.port_id) : port_geom option =
    Vector.find (fn pg : port_geom => #node pg = u andalso #port pg = pid) (#ports lay)

  (* ---- Layout diffing ---- *)

  val diffEps = 1.0e~6

  fun realSame (a : real, b : real) : bool =
    Real.abs (a - b) <= diffEps

  fun ptSame (a : G.point, b : G.point) : bool =
    realSame (#x a, #x b) andalso realSame (#y a, #y b)

  fun boxSame (a : G.box, b : G.box) : bool =
    realSame (#minX a, #minX b) andalso realSame (#minY a, #minY b)
    andalso realSame (#maxX a, #maxX b) andalso realSame (#maxY a, #maxY b)

  fun segSame (s1 : G.segment, s2 : G.segment) : bool =
    case (s1, s2) of
      (G.SegLine (a1, b1), G.SegLine (a2, b2)) => ptSame (a1, a2) andalso ptSame (b1, b2)
    | (G.SegQuad (a1, b1, c1), G.SegQuad (a2, b2, c2)) =>
        ptSame (a1, a2) andalso ptSame (b1, b2) andalso ptSame (c1, c2)
    | (G.SegCubic (a1, b1, c1, d1), G.SegCubic (a2, b2, c2, d2)) =>
        ptSame (a1, a2) andalso ptSame (b1, b2) andalso ptSame (c1, c2) andalso ptSame (d1, d2)
    | (G.SegArc a1, G.SegArc a2) =>
        ptSame (#from a1, #from a2) andalso ptSame (#to a1, #to a2)
        andalso realSame (#rx a1, #rx a2) andalso realSame (#ry a1, #ry a2)
        andalso realSame (#xAxisRotationDeg a1, #xAxisRotationDeg a2)
        andalso #largeArc a1 = #largeArc a2 andalso #sweep a1 = #sweep a2
    | _ => false

  fun listEq eq ([], []) = true
    | listEq eq (x :: xs, y :: ys) = eq (x, y) andalso listEq eq (xs, ys)
    | listEq _ _ = false

  fun optEq eq (NONE, NONE) = true
    | optEq eq (SOME a, SOME b) = eq (a, b)
    | optEq _ _ = false

  fun shapeSame (s1 : GraphShape.t, s2 : GraphShape.t) : bool =
    case (s1, s2) of
      (GraphShape.Polygon p1, GraphShape.Polygon p2) =>
        #sides p1 = #sides p2
        andalso #peripheries p1 = #peripheries p2
        andalso realSame (#skew p1, #skew p2)
        andalso realSame (#distortion p1, #distortion p2)
        andalso realSame (#orientationDeg p1, #orientationDeg p2)
    | (GraphShape.CustomContours c1, GraphShape.CustomContours c2) =>
        listEq (listEq segSame) (c1, c2)
    | (GraphShape.CustomDraw d1, GraphShape.CustomDraw d2) =>
        boxSame (#bounds d1, #bounds d2)
        andalso listEq (listEq segSame) (#contours d1, #contours d2)
    | (GraphShape.CustomContours _, GraphShape.CustomDraw _) => false
    | (GraphShape.CustomDraw _, GraphShape.CustomContours _) => false
    | _ => GraphShape.toName s1 = GraphShape.toName s2

  fun nodeSame (a : node_geom, b : node_geom) : bool =
    #node a = #node b
    andalso boxSame (#box a, #box b)
    andalso ptSame (#center a, #center b)
    andalso shapeSame (#shape a, #shape b)

  fun portSame (a : port_geom, b : port_geom) : bool =
    #node a = #node b andalso #port a = #port b andalso #side a = #side b
    andalso ptSame (#pos a, #pos b)

  fun clusterSame (a : cluster_geom, b : cluster_geom) : bool =
    #cluster a = #cluster b
    andalso boxSame (#box a, #box b)
    andalso optEq ptSame (#labelPos a, #labelPos b)

  fun edgeSame (a : edge_geom, b : edge_geom) : bool =
    #edge a = #edge b
    andalso listEq segSame (#segments a, #segments b)
    andalso listEq ptSame (#bendPoints a, #bendPoints b)
    andalso listEq ptSame (#junctionPoints a, #junctionPoints b)
    andalso #srcPort a = #srcPort b
    andalso #dstPort a = #dstPort b

  fun ownerKey (o1 : label_owner) : int * int * string =
    case o1 of
      LabelNode u => (0, u, "")
    | LabelEdge e => (1, e, "")
    | LabelPort (u, p) => (2, u, p)
    | LabelCluster c => (3, c, "")

  fun labelSame (a : label_geom, b : label_geom) : bool =
    #owner a = #owner b
    andalso #text a = #text b
    andalso boxSame (#box a, #box b)
    andalso ptSame (#anchor a, #anchor b)
    andalso realSame (#angleRad a, #angleRad b)
    andalso optEq (listEq segSame) (#followPath a, #followPath b)

  fun diffIndexed (toKey : 'a -> 'k, cmpKey : 'k * 'k -> order,
                   sameItem : 'a * 'a -> bool, itemBBox : 'a -> G.bbox,
                   v1 : 'a vector, v2 : 'a vector, acc0 : G.bbox) : G.bbox =
    let
      fun sortVec v =
        ListSort.sort (fn (x, y) => cmpKey (toKey x, toKey y))
          (List.tabulate (Vector.length v, fn i => Vector.sub (v, i)))
      val s1 = sortVec v1
      val s2 = sortVec v2
      fun walk ([], [], acc) = acc
        | walk (x :: xs, [], acc) = walk (xs, [], G.unionBBox (acc, itemBBox x))
        | walk ([], y :: ys, acc) = walk ([], ys, G.unionBBox (acc, itemBBox y))
        | walk (x :: xs, y :: ys, acc) =
            case cmpKey (toKey x, toKey y) of
              LESS => walk (xs, y :: ys, G.unionBBox (acc, itemBBox x))
            | GREATER => walk (x :: xs, ys, G.unionBBox (acc, itemBBox y))
            | EQUAL =>
                if sameItem (x, y) then walk (xs, ys, acc)
                else walk (xs, ys, G.unionBBox (acc, G.unionBBox (itemBBox x, itemBBox y)))
    in
      walk (s1, s2, acc0)
    end

  fun cmpPortKey ((u1, p1), (u2, p2)) =
    case Int.compare (u1, u2) of EQUAL => String.compare (p1, p2) | ord => ord

  fun cmpOwnerKey ((k1, id1, s1), (k2, id2, s2)) =
    case Int.compare (k1, k2) of
      EQUAL => (case Int.compare (id1, id2) of EQUAL => String.compare (s1, s2) | ord => ord)
    | ord => ord

  fun cmpLabelKey (((k1, id1, s1), t1), ((k2, id2, s2), t2)) =
    case cmpOwnerKey ((k1, id1, s1), (k2, id2, s2)) of
      EQUAL => String.compare (t1, t2)
    | ord => ord

  fun clusterItemBBox (c : cluster_geom) : G.bbox =
    let
      val bb = boxToBBox (#box c)
    in
      case #labelPos c of
        SOME p => if G.isFinitePoint p then G.expandBBox (bb, p) else bb
      | NONE => bb
    end

  fun labelItemBBox (l : label_geom) : G.bbox =
    let
      val b0 = boxToBBox (#box l)
      val b1 = if G.isFinitePoint (#anchor l) then G.expandBBox (b0, #anchor l) else b0
    in
      case #followPath l of
        NONE => b1
      | SOME segs =>
          List.foldl (fn (seg, acc) =>
            if G.isFiniteSegment seg then G.unionBBox (acc, G.Box (G.segmentBounds seg))
            else acc) b1 segs
    end

  fun layoutDiff (l1 : layout, l2 : layout) : G.bbox =
    let
      val b1 = diffIndexed (fn n : node_geom => #node n, Int.compare, nodeSame,
                            fn n => boxToBBox (#box n), #nodes l1, #nodes l2, G.EmptyBox)
      val b2 = diffIndexed (fn p : port_geom => (#node p, #port p), cmpPortKey, portSame,
                            fn p => if G.isFinitePoint (#pos p) then G.pointBBox (#pos p) else G.EmptyBox,
                            #ports l1, #ports l2, b1)
      val b3 = diffIndexed (fn c : cluster_geom => #cluster c, Int.compare, clusterSame,
                            clusterItemBBox, #clusters l1, #clusters l2, b2)
      val b4 = diffIndexed (fn e : edge_geom => #edge e, Int.compare, edgeSame,
                            edgeBBox, #edges l1, #edges l2, b3)
    in
      diffIndexed (fn l : label_geom => (ownerKey (#owner l), #text l), cmpLabelKey, labelSame,
                   labelItemBBox, #labels l1, #labels l2, b4)
    end
end
