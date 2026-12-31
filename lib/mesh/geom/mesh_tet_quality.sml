(* 3D tetrahedral mesh quality metrics, sliver detection, inversion-free
   interior vertex smoothing, and Chew/Si-style 3D Delaunay circumcenter
   Steiner refinement over `MeshHull.tet_mesh`. *)

(* Implements: MESH_TET_QUALITY *)
structure MeshTetQuality :> MESH_TET_QUALITY =
struct
  type tet_metrics = {
    volume : real,
    circumradius : real,
    inradius : real,
    minEdgeLength : real,
    maxEdgeLength : real,
    radiusEdgeRatio : real,
    aspectRatio : real,
    minDihedralDeg : real,
    maxDihedralDeg : real,
    isSliver : bool
  }

  type quality_report = {
    numVertices : int,
    numTetrahedra : int,
    numBoundaryTriangles : int,
    totalVolume : real,
    minVolume : real,
    maxVolume : real,
    minRadiusEdgeRatio : real,
    maxRadiusEdgeRatio : real,
    meanRadiusEdgeRatio : real,
    minAspectRatio : real,
    maxAspectRatio : real,
    minDihedralDeg : real,
    maxDihedralDeg : real,
    invertedCount : int,
    sliverCount : int,
    sliverIndices : int vector,
    allPositiveOrientation : bool,
    isDelaunay : bool
  }

  datatype smooth_mode =
      Laplacian
    | SmartLaplacian
    | SliverOpt

  type smooth_options = {
    mode : smooth_mode,
    iterations : int,
    relaxation : real,
    freezeBoundary : bool
  }

  type refine3d_options = {
    maxRadiusEdgeRatio : real,
    maxVolume : real option,
    maxEdgeLength : real option,
    minDihedralDeg : real option,
    maxVertices : int,
    maxTetrahedra : int,
    smoothIterations : int
  }

  val pi = Math.pi
  val radToDeg = 180.0 / pi

  val defaultSmoothOptions : smooth_options = {
    mode = SmartLaplacian,
    iterations = 5,
    relaxation = 0.5,
    freezeBoundary = true
  }

  val defaultRefine3dOptions : refine3d_options = {
    maxRadiusEdgeRatio = 2.0,
    maxVolume = NONE,
    maxEdgeLength = NONE,
    minDihedralDeg = NONE,
    maxVertices = 20000,
    maxTetrahedra = 120000,
    smoothIterations = 0
  }

  (* ---- Hash table structures ---- *)

  structure EdgeKey =
  struct
    type hash_key = int * int
    fun hash (a, b) = Hash.pair (Hash.int, Hash.int) (a, b)
    fun same ((a1, b1), (a2, b2)) = a1 = a2 andalso b1 = b2
  end

  structure EdgeTable = HashTableFn (EdgeKey)

  structure FaceKey =
  struct
    type hash_key = int * int * int
    fun hash (a, b, c) = Hash.triple (Hash.int, Hash.int, Hash.int) (a, b, c)
    fun same ((a1, b1, c1), (a2, b2, c2)) =
      a1 = a2 andalso b1 = b2 andalso c1 = c2
  end

  structure FaceTable = HashTableFn (FaceKey)

  fun sortPair (a : int, b : int) : int * int =
    if a <= b then (a, b) else (b, a)

  fun sortTriple (a : int, b : int, c : int) : int * int * int =
    let val (x, y) = if a <= b then (a, b) else (b, a)
    in
      if c <= x then (c, x, y)
      else if c <= y then (x, c, y)
      else (x, y, c)
    end

  fun isFinitePt ({x, y, z} : Geom3d.point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun checkFinitePt (code : string, label : string, p : Geom3d.point3) : unit =
    if isFinitePt p then ()
    else MeshError.fail (MeshError.Degenerate, code, label ^ " contains non-finite coordinates")

  fun checkFiniteReal (code : string, label : string, r : real) : unit =
    if Real.isFinite r then ()
    else MeshError.fail (MeshError.Degenerate, code, label ^ " must be finite")

  fun validateTetMesh (code : string, mesh : MeshHull.tet_mesh) : unit =
    let
      val pts = #points mesh
      val tets = #tetrahedra mesh
      val bnds = #boundaryTriangles mesh
      val nv = Vector.length pts
      val () = Vector.appi (fn (i, p) =>
        checkFinitePt (code, "point " ^ Int.toString i, p)) pts
      val () = Vector.appi (fn (i, (a, b, c, d)) =>
        if a < 0 orelse a >= nv orelse b < 0 orelse b >= nv
           orelse c < 0 orelse c >= nv orelse d < 0 orelse d >= nv then
          MeshError.fail (MeshError.InvalidIndex, code,
            "tetrahedron " ^ Int.toString i ^ " has out-of-range vertex index")
        else ()) tets
      val () = Vector.appi (fn (i, (a, b, c)) =>
        if a < 0 orelse a >= nv orelse b < 0 orelse b >= nv orelse c < 0 orelse c >= nv then
          MeshError.fail (MeshError.InvalidIndex, code,
            "boundary triangle " ^ Int.toString i ^ " has out-of-range vertex index")
        else ()) bnds
    in
      ()
    end

  fun midpoint3 (a : Geom3d.point3, b : Geom3d.point3) : Geom3d.point3 =
    Geom3d.pt3 (0.5 * (#x a + #x b), 0.5 * (#y a + #y b), 0.5 * (#z a + #z b))

  fun tetCentroid3 (a : Geom3d.point3, b : Geom3d.point3,
                    c : Geom3d.point3, d : Geom3d.point3) : Geom3d.point3 =
    Geom3d.pt3 (0.25 * (#x a + #x b + #x c + #x d),
                0.25 * (#y a + #y b + #y c + #y d),
                0.25 * (#z a + #z b + #z c + #z d))

  (* Exact closed-form circumsphere of tetrahedron (a, b, c, d). *)
  fun tetCircumsphere (a : Geom3d.point3, b : Geom3d.point3,
                       c : Geom3d.point3, d : Geom3d.point3) : (Geom3d.point3 * real) option =
    let
      val u = Geom3d.diff3 (b, a)
      val v = Geom3d.diff3 (c, a)
      val w = Geom3d.diff3 (d, a)
      val vxw = Geom3d.cross3 (v, w)
      val denom = 2.0 * Geom3d.dot3 (u, vxw)
    in
      if not (Real.isFinite denom) orelse Real.abs denom <= 1.0e~30 then NONE
      else
        let
          val u2 = Geom3d.normSq3 u
          val v2 = Geom3d.normSq3 v
          val w2 = Geom3d.normSq3 w
          val t1 = Geom3d.scale3 (w2, Geom3d.cross3 (u, v))
          val t2 = Geom3d.scale3 (v2, Geom3d.cross3 (w, u))
          val t3 = Geom3d.scale3 (u2, vxw)
          val offset = Geom3d.scale3 (1.0 / denom, Geom3d.addVec3 (t1, Geom3d.addVec3 (t2, t3)))
          val center = Geom3d.add3 (a, offset)
          val radius = Geom3d.norm3 offset
        in
          if isFinitePt center andalso Real.isFinite radius then SOME (center, radius)
          else NONE
        end
    end

  (* Outward unit normal of face (p, q, r) pointing away from opposite vertex s. *)
  fun outwardFaceNormal (p : Geom3d.point3, q : Geom3d.point3,
                         r : Geom3d.point3, s : Geom3d.point3) : Geom3d.vec3 =
    let
      val n0 = Geom3d.normalize3 (Geom3d.cross3 (Geom3d.diff3 (q, p), Geom3d.diff3 (r, p)))
    in
      if Geom3d.dot3 (n0, Geom3d.diff3 (s, p)) > 0.0 then Geom3d.negVec3 n0
      else n0
    end

  fun internalDihedralDeg (n1 : Geom3d.vec3, n2 : Geom3d.vec3) : real =
    let
      val cr = Geom3d.norm3 (Geom3d.cross3 (n1, n2))
      val dt = ~(Geom3d.dot3 (n1, n2))
    in
      if Real.== (cr, 0.0) andalso Real.== (dt, 0.0) then 0.0
      else Math.atan2 (cr, dt) * radToDeg
    end

  fun tetDihedralsMinMaxDeg (a : Geom3d.point3, b : Geom3d.point3,
                             c : Geom3d.point3, d : Geom3d.point3) : real * real =
    let
      val n0 = outwardFaceNormal (b, c, d, a)
      val n1 = outwardFaceNormal (a, c, d, b)
      val n2 = outwardFaceNormal (a, b, d, c)
      val n3 = outwardFaceNormal (a, b, c, d)
      val d01 = internalDihedralDeg (n0, n1)
      val d02 = internalDihedralDeg (n0, n2)
      val d03 = internalDihedralDeg (n0, n3)
      val d12 = internalDihedralDeg (n1, n2)
      val d13 = internalDihedralDeg (n1, n3)
      val d23 = internalDihedralDeg (n2, n3)
      val mn = Real.min (d01, Real.min (d02, Real.min (d03, Real.min (d12, Real.min (d13, d23)))))
      val mx = Real.max (d01, Real.max (d02, Real.max (d03, Real.max (d12, Real.max (d13, d23)))))
    in
      (mn, mx)
    end

  fun tetMetrics ({sliverDihedralDeg} : {sliverDihedralDeg : real})
                 (a : Geom3d.point3, b : Geom3d.point3,
                  c : Geom3d.point3, d : Geom3d.point3) : tet_metrics =
    let
      val () = checkFiniteReal ("TET_METRICS", "sliverDihedralDeg", sliverDihedralDeg)
      val () =
        if sliverDihedralDeg < 0.0 orelse sliverDihedralDeg > 70.0 then
          MeshError.fail (MeshError.Degenerate, "TET_METRICS",
            "sliverDihedralDeg must lie in [0.0, 70.0]")
        else ()
      val () = checkFinitePt ("TET_METRICS", "vertex a", a)
      val () = checkFinitePt ("TET_METRICS", "vertex b", b)
      val () = checkFinitePt ("TET_METRICS", "vertex c", c)
      val () = checkFinitePt ("TET_METRICS", "vertex d", d)

      val o3 = Geom3d.orient3d (a, b, c, d)
      val vol = o3 / 6.0
      val e0 = Geom3d.dist3 (a, b)
      val e1 = Geom3d.dist3 (a, c)
      val e2 = Geom3d.dist3 (a, d)
      val e3 = Geom3d.dist3 (b, c)
      val e4 = Geom3d.dist3 (b, d)
      val e5 = Geom3d.dist3 (c, d)
      val minE = Real.min (e0, Real.min (e1, Real.min (e2, Real.min (e3, Real.min (e4, e5)))))
      val maxE = Real.max (e0, Real.max (e1, Real.max (e2, Real.max (e3, Real.max (e4, e5)))))
      val surf =
        Geom3d.triangleArea3 (b, c, d)
        + Geom3d.triangleArea3 (a, c, d)
        + Geom3d.triangleArea3 (a, b, d)
        + Geom3d.triangleArea3 (a, b, c)
      val rIn =
        if vol > 0.0 andalso surf > 0.0 then 3.0 * vol / surf
        else 0.0
      val rCirc =
        case tetCircumsphere (a, b, c, d) of
          SOME (_, r) => r
        | NONE => Real.posInf
      val reRatio =
        if minE > 0.0 andalso Real.isFinite rCirc then rCirc / minE
        else Real.posInf
      val ar =
        if rIn > 0.0 andalso Real.isFinite rCirc then rCirc / (3.0 * rIn)
        else Real.posInf
      val (minD, maxD) =
        if vol <= 0.0 then (0.0, 180.0)
        else tetDihedralsMinMaxDeg (a, b, c, d)
      val sliver =
        vol <= 0.0
        orelse minD < sliverDihedralDeg
        orelse maxD > 180.0 - sliverDihedralDeg
    in
      {
        volume = vol,
        circumradius = rCirc,
        inradius = rIn,
        minEdgeLength = minE,
        maxEdgeLength = maxE,
        radiusEdgeRatio = reRatio,
        aspectRatio = ar,
        minDihedralDeg = minD,
        maxDihedralDeg = maxD,
        isSliver = sliver
      }
    end

  fun detectSlivers ({minDihedralDeg, maxDihedralDeg} : {minDihedralDeg : real, maxDihedralDeg : real})
                    (mesh : MeshHull.tet_mesh) : int vector =
    let
      val () = checkFiniteReal ("DETECT_SLIVERS", "minDihedralDeg", minDihedralDeg)
      val () = checkFiniteReal ("DETECT_SLIVERS", "maxDihedralDeg", maxDihedralDeg)
      val () =
        if minDihedralDeg < 0.0 orelse maxDihedralDeg > 180.0 orelse minDihedralDeg >= maxDihedralDeg then
          MeshError.fail (MeshError.Degenerate, "DETECT_SLIVERS",
            "dihedral thresholds must satisfy 0.0 <= minDihedralDeg < maxDihedralDeg <= 180.0")
        else ()
      val () = validateTetMesh ("DETECT_SLIVERS", mesh)
      val pts = #points mesh
      val tets = #tetrahedra mesh
      val nt = Vector.length tets
      val out = DynArray.new (16, 0)
      fun scan i =
        if i >= nt then ()
        else
          let
            val (ia, ib, ic, id) = Vector.sub (tets, i)
            val a = Vector.sub (pts, ia)
            val b = Vector.sub (pts, ib)
            val c = Vector.sub (pts, ic)
            val d = Vector.sub (pts, id)
            val o3 = Geom3d.orient3d (a, b, c, d)
            val isSliv =
              if o3 <= 0.0 then true
              else
                let val (mn, mx) = tetDihedralsMinMaxDeg (a, b, c, d)
                in mn < minDihedralDeg orelse mx > maxDihedralDeg end
          in
            if isSliv then DynArray.push (out, i) else ();
            scan (i + 1)
          end
      val () = scan 0
    in
      DynArray.toVector out
    end

  fun verifyTetDelaunay (mesh : MeshHull.tet_mesh) : bool =
    let
      val pts = #points mesh
      val tets = #tetrahedra mesh
      val nv = Vector.length pts
      val nt = Vector.length tets
    in
      if nt = 0 then true
      else if nv * nt <= 250000 then
        (* Exact global empty-circumsphere test across all (tet, point) pairs *)
        let
          fun checkTet t =
            if t >= nt then true
            else
              let
                val (i, j, k, l) = Vector.sub (tets, t)
                val a = Vector.sub (pts, i)
                val b = Vector.sub (pts, j)
                val c = Vector.sub (pts, k)
                val d = Vector.sub (pts, l)
                fun checkPt p =
                  if p >= nv then true
                  else if p = i orelse p = j orelse p = k orelse p = l then checkPt (p + 1)
                  else Geom3d.insphere (a, b, c, d, Vector.sub (pts, p)) <= 0.0
                       andalso checkPt (p + 1)
              in
                Geom3d.orient3d (a, b, c, d) > 0.0
                andalso checkPt 0
                andalso checkTet (t + 1)
              end
        in
          checkTet 0
        end
      else
        (* Local Delaunay check across every interior shared triangular face (O(nt)) *)
        let
          val faceMap : (int * int) list FaceTable.table = FaceTable.new (nt * 2 + 16)
          val faceKeys : (int * int * int) DynArray.t = DynArray.new (nt * 2 + 16, (0, 0, 0))
          fun addFace (fKey, tIdx, oppV) =
            case FaceTable.find (faceMap, fKey) of
              NONE => (
                DynArray.push (faceKeys, fKey);
                FaceTable.insert (faceMap, fKey, [(tIdx, oppV)])
              )
            | SOME xs => FaceTable.insert (faceMap, fKey, (tIdx, oppV) :: xs)
          val () = Vector.appi (fn (tIdx, (a, b, c, d)) => (
            addFace (sortTriple (b, c, d), tIdx, a);
            addFace (sortTriple (a, c, d), tIdx, b);
            addFace (sortTriple (a, b, d), tIdx, c);
            addFace (sortTriple (a, b, c), tIdx, d)
          )) tets
          val nKeys = DynArray.length faceKeys
          fun checkKeys k =
            if k >= nKeys then true
            else
              let val fKey = DynArray.sub (faceKeys, k)
              in
                case FaceTable.find (faceMap, fKey) of
                  SOME [(t1, _), (_, opp2)] =>
                    let
                      val (i, j, k0, l) = Vector.sub (tets, t1)
                      val s = Geom3d.insphere (Vector.sub (pts, i), Vector.sub (pts, j),
                                               Vector.sub (pts, k0), Vector.sub (pts, l),
                                               Vector.sub (pts, opp2))
                    in
                      if s > 0.0 then false else checkKeys (k + 1)
                    end
                | _ => checkKeys (k + 1)
              end
        in
          checkKeys 0
        end
    end

  fun meshQuality ({sliverDihedralDeg, checkDelaunay} : {sliverDihedralDeg : real, checkDelaunay : bool})
                  (mesh : MeshHull.tet_mesh) : quality_report =
    let
      val () = checkFiniteReal ("TET_QUALITY", "sliverDihedralDeg", sliverDihedralDeg)
      val () =
        if sliverDihedralDeg < 0.0 orelse sliverDihedralDeg > 70.0 then
          MeshError.fail (MeshError.Degenerate, "TET_QUALITY",
            "sliverDihedralDeg must lie in [0.0, 70.0]")
        else ()
      val () = validateTetMesh ("TET_QUALITY", mesh)
      val pts = #points mesh
      val tets = #tetrahedra mesh
      val bnds = #boundaryTriangles mesh
      val nv = Vector.length pts
      val nt = Vector.length tets
      val nb = Vector.length bnds
    in
      if nt = 0 then
        {
          numVertices = nv,
          numTetrahedra = 0,
          numBoundaryTriangles = nb,
          totalVolume = 0.0,
          minVolume = 0.0,
          maxVolume = 0.0,
          minRadiusEdgeRatio = 0.0,
          maxRadiusEdgeRatio = 0.0,
          meanRadiusEdgeRatio = 0.0,
          minAspectRatio = 0.0,
          maxAspectRatio = 0.0,
          minDihedralDeg = 0.0,
          maxDihedralDeg = 0.0,
          invertedCount = 0,
          sliverCount = 0,
          sliverIndices = Vector.fromList [],
          allPositiveOrientation = true,
          isDelaunay = true
        }
      else
        let
          val totVol = ref 0.0
          val minVol = ref Real.posInf
          val maxVol = ref Real.negInf
          val minRE = ref Real.posInf
          val maxRE = ref 0.0
          val sumRE = ref 0.0
          val minAR = ref Real.posInf
          val maxAR = ref 0.0
          val minD = ref 180.0
          val maxD = ref 0.0
          val invCnt = ref 0
          val slivDyn = DynArray.new (16, 0)

          val () = Vector.appi (fn (i, (ia, ib, ic, id)) =>
            let
              val m = tetMetrics {sliverDihedralDeg = sliverDihedralDeg}
                        (Vector.sub (pts, ia), Vector.sub (pts, ib),
                         Vector.sub (pts, ic), Vector.sub (pts, id))
            in
              totVol := !totVol + #volume m;
              minVol := Real.min (!minVol, #volume m);
              maxVol := Real.max (!maxVol, #volume m);
              minRE := Real.min (!minRE, #radiusEdgeRatio m);
              maxRE := Real.max (!maxRE, #radiusEdgeRatio m);
              sumRE := !sumRE + (if Real.isFinite (#radiusEdgeRatio m) then #radiusEdgeRatio m else 0.0);
              minAR := Real.min (!minAR, #aspectRatio m);
              maxAR := Real.max (!maxAR, #aspectRatio m);
              minD := Real.min (!minD, #minDihedralDeg m);
              maxD := Real.max (!maxD, #maxDihedralDeg m);
              if #volume m <= 0.0 then invCnt := !invCnt + 1 else ();
              if #isSliver m then DynArray.push (slivDyn, i) else ()
            end) tets

          val allPos = (!invCnt = 0)
          val delOk = if checkDelaunay then allPos andalso verifyTetDelaunay mesh else false
        in
          {
            numVertices = nv,
            numTetrahedra = nt,
            numBoundaryTriangles = nb,
            totalVolume = !totVol,
            minVolume = !minVol,
            maxVolume = !maxVol,
            minRadiusEdgeRatio = !minRE,
            maxRadiusEdgeRatio = !maxRE,
            meanRadiusEdgeRatio = !sumRE / Real.fromInt nt,
            minAspectRatio = !minAR,
            maxAspectRatio = !maxAR,
            minDihedralDeg = !minD,
            maxDihedralDeg = !maxD,
            invertedCount = !invCnt,
            sliverCount = DynArray.length slivDyn,
            sliverIndices = DynArray.toVector slivDyn,
            allPositiveOrientation = allPos,
            isDelaunay = delOk
          }
        end
    end

  (* ---- Inversion-Free 3D Interior Vertex Smoothing ---- *)

  fun smoothTetMesh (opts : smooth_options) (mesh : MeshHull.tet_mesh) : MeshHull.tet_mesh =
    let
      val iters = #iterations opts
      val omega = #relaxation opts
      val () =
        if iters < 0 then
          MeshError.fail (MeshError.Degenerate, "TET_SMOOTH", "iterations must be non-negative")
        else ()
      val () = checkFiniteReal ("TET_SMOOTH", "relaxation", omega)
      val () =
        if omega <= 0.0 orelse omega > 1.0 then
          MeshError.fail (MeshError.Degenerate, "TET_SMOOTH", "relaxation must lie in (0.0, 1.0]")
        else ()
      val () = validateTetMesh ("TET_SMOOTH", mesh)
      val pts = #points mesh
      val tets = #tetrahedra mesh
      val bnds = #boundaryTriangles mesh
      val nv = Vector.length pts
      val nt = Vector.length tets
    in
      if iters = 0 orelse nv = 0 orelse nt = 0 then mesh
      else
        let
          val posArr = Array.tabulate (nv, fn i => Vector.sub (pts, i))
          val isFixed = Array.array (nv, false)

          (* Even-permutation oriented triples opposite each vertex in a tet:
             (a,b,c,d) -> a:(b,c,d), b:(a,d,c), c:(a,b,d), d:(a,c,b) *)
          val starTriples = Array.array (nv, [] : (int * int * int) list)
          val faceCount : int FaceTable.table = FaceTable.new (nt * 2 + 16)
          val faceKeys : (int * int * int) DynArray.t = DynArray.new (nt * 2 + 16, (0, 0, 0))

          fun incFace f =
            case FaceTable.find (faceCount, f) of
              NONE => (DynArray.push (faceKeys, f); FaceTable.insert (faceCount, f, 1))
            | SOME x => FaceTable.insert (faceCount, f, x + 1)

          val () = Vector.app (fn (a, b, c, d) => (
            Array.update (starTriples, a, (b, c, d) :: Array.sub (starTriples, a));
            Array.update (starTriples, b, (a, d, c) :: Array.sub (starTriples, b));
            Array.update (starTriples, c, (a, b, d) :: Array.sub (starTriples, c));
            Array.update (starTriples, d, (a, c, b) :: Array.sub (starTriples, d));
            incFace (sortTriple (b, c, d));
            incFace (sortTriple (a, c, d));
            incFace (sortTriple (a, b, d));
            incFace (sortTriple (a, b, c))
          )) tets

          val () =
            if #freezeBoundary opts then (
              Vector.app (fn (a, b, c) => (
                Array.update (isFixed, a, true);
                Array.update (isFixed, b, true);
                Array.update (isFixed, c, true)
              )) bnds;
              let
                val nk = DynArray.length faceKeys
                fun markBnd i =
                  if i >= nk then ()
                  else
                    let val f as (a, b, c) = DynArray.sub (faceKeys, i)
                    in
                      case FaceTable.find (faceCount, f) of
                        SOME 1 => (
                          Array.update (isFixed, a, true);
                          Array.update (isFixed, b, true);
                          Array.update (isFixed, c, true)
                        )
                      | _ => ();
                      markBnd (i + 1)
                    end
              in markBnd 0 end
            ) else ()

          fun starValidAndMinDihedral (cand : Geom3d.point3, triples : (int * int * int) list) : real option =
            let
              fun go ([], minD) = SOME minD
                | go ((i1, i2, i3) :: rest, minD) =
                    let
                      val p1 = Array.sub (posArr, i1)
                      val p2 = Array.sub (posArr, i2)
                      val p3 = Array.sub (posArr, i3)
                    in
                      if Geom3d.orient3d (cand, p1, p2, p3) <= 0.0 then NONE
                      else
                        let val (dMin, dMax) = tetDihedralsMinMaxDeg (cand, p1, p2, p3)
                            val score = Real.min (dMin, 180.0 - dMax)
                        in go (rest, Real.min (minD, score)) end
                    end
            in
              go (triples, 180.0)
            end

          fun neighborMean (v : int, triples : (int * int * int) list) : Geom3d.point3 =
            let
              val seen = ref ([] : int list)
              fun addU u =
                if List.exists (fn x => x = u) (!seen) then ()
                else seen := u :: !seen
              val () = List.app (fn (a, b, c) => (addU a; addU b; addU c)) triples
              val nbs = !seen
              val k = List.length nbs
            in
              if k = 0 then Array.sub (posArr, v)
              else
                let
                  val (sx, sy, sz) =
                    List.foldl (fn (u, (ax, ay, az)) =>
                      let val p = Array.sub (posArr, u)
                      in (ax + #x p, ay + #y p, az + #z p) end) (0.0, 0.0, 0.0) nbs
                  val inv = 1.0 / Real.fromInt k
                in
                  Geom3d.pt3 (sx * inv, sy * inv, sz * inv)
                end
            end

          fun backtrack3 (oldP : Geom3d.point3, tgtP : Geom3d.point3,
                          triples : (int * int * int) list,
                          requireImprove : bool, oldScore : real) : Geom3d.point3 =
            let
              fun tryStep (alpha, depth) =
                if depth > 12 then oldP
                else
                  let val cand = Geom3d.lerp3 (oldP, tgtP, alpha)
                  in
                    case starValidAndMinDihedral (cand, triples) of
                      NONE => tryStep (0.5 * alpha, depth + 1)
                    | SOME newSc =>
                        if not requireImprove orelse newSc >= oldScore - 1.0e~10 then cand
                        else tryStep (0.5 * alpha, depth + 1)
                  end
            in
              tryStep (omega, 0)
            end

          val dirs3 = [
            (1.0, 0.0, 0.0), (~1.0, 0.0, 0.0),
            (0.0, 1.0, 0.0), (0.0, ~1.0, 0.0),
            (0.0, 0.0, 1.0), (0.0, 0.0, ~1.0),
            (0.57735027, 0.57735027, 0.57735027),
            (~0.57735027, 0.57735027, 0.57735027),
            (0.57735027, ~0.57735027, 0.57735027),
            (0.57735027, 0.57735027, ~0.57735027),
            (~0.57735027, ~0.57735027, 0.57735027),
            (~0.57735027, 0.57735027, ~0.57735027),
            (0.57735027, ~0.57735027, ~0.57735027),
            (~0.57735027, ~0.57735027, ~0.57735027)
          ]

          fun sliverOptVertex (v : int, triples : (int * int * int) list) : Geom3d.point3 =
            let
              val p0 = Array.sub (posArr, v)
              val baseSc = case starValidAndMinDihedral (p0, triples) of SOME s => s | NONE => 0.0
              val meanP = neighborMean (v, triples)
              val pStart = backtrack3 (p0, meanP, triples, true, baseSc)
              val startSc = case starValidAndMinDihedral (pStart, triples) of SOME s => s | NONE => baseSc
              val avgLen =
                let
                  val (s, k) =
                    List.foldl (fn ((a, _, _), (acc, n)) =>
                      (acc + Geom3d.dist3 (p0, Array.sub (posArr, a)), n + 1)) (0.0, 0) triples
                in
                  if k = 0 then 0.0 else s / Real.fromInt k
                end
              fun search (curP, curSc, step, rounds) =
                if rounds <= 0 orelse step <= 1.0e~10 then curP
                else
                  let
                    val (bp, bsc, imp) =
                      List.foldl (fn ((dx, dy, dz), (bestP, bestSc, improved)) =>
                        let val c = Geom3d.pt3 (#x curP + step * dx,
                                                #y curP + step * dy,
                                                #z curP + step * dz)
                        in
                          case starValidAndMinDihedral (c, triples) of
                            SOME sc =>
                              if sc > bestSc + 1.0e~10 then (c, sc, true)
                              else (bestP, bestSc, improved)
                          | NONE => (bestP, bestSc, improved)
                        end) (curP, curSc, false) dirs3
                  in
                    if imp then search (bp, bsc, step, rounds - 1)
                    else search (curP, curSc, 0.5 * step, rounds - 1)
                  end
            in
              search (pStart, startSc, 0.2 * avgLen, 8)
            end

          fun runIter it =
            if it >= iters then ()
            else
              let
                fun visitV v =
                  if v >= nv then ()
                  else (
                    if not (Array.sub (isFixed, v)) then
                      let val triples = Array.sub (starTriples, v)
                      in
                        if List.null triples then ()
                        else
                          let
                            val oldP = Array.sub (posArr, v)
                            val oldSc = case starValidAndMinDihedral (oldP, triples) of SOME s => s | NONE => 0.0
                            val newP =
                              case #mode opts of
                                Laplacian => backtrack3 (oldP, neighborMean (v, triples), triples, false, oldSc)
                              | SmartLaplacian => backtrack3 (oldP, neighborMean (v, triples), triples, true, oldSc)
                              | SliverOpt => sliverOptVertex (v, triples)
                          in
                            Array.update (posArr, v, newP)
                          end
                      end
                    else ();
                    visitV (v + 1)
                  )
              in
                visitV 0;
                runIter (it + 1)
              end
          val () = runIter 0
        in
          {
            points = Array.vector posArr,
            tetrahedra = tets,
            boundaryTriangles = bnds
          }
        end
    end

  (* ---- Chew / Si-Style 3D Delaunay Circumcenter Steiner Refinement ---- *)

  (* 3D circumcenter and circumradius of triangle (a, b, c) in its own plane. *)
  fun triCircumsphere3 (a : Geom3d.point3, b : Geom3d.point3, c : Geom3d.point3)
      : (Geom3d.point3 * real) option =
    let
      val ab = Geom3d.diff3 (b, a)
      val ac = Geom3d.diff3 (c, a)
      val cr = Geom3d.cross3 (ab, ac)
      val denom = 2.0 * Geom3d.normSq3 cr
    in
      if denom <= 1.0e~30 then NONE
      else
        let
          val ab2 = Geom3d.normSq3 ab
          val ac2 = Geom3d.normSq3 ac
          val t1 = Geom3d.scale3 (ac2, Geom3d.cross3 (cr, ab))
          val t2 = Geom3d.scale3 (ab2, Geom3d.cross3 (ac, cr))
          val offset = Geom3d.scale3 (1.0 / denom, Geom3d.addVec3 (t1, t2))
          val center = Geom3d.add3 (a, offset)
          val radius = Geom3d.norm3 offset
        in
          if isFinitePt center andalso Real.isFinite radius then SOME (center, radius)
          else NONE
        end
    end

  fun refineDelaunay3d (opts : refine3d_options) (mesh : MeshHull.tet_mesh) : MeshHull.tet_mesh =
    let
      val maxRE = #maxRadiusEdgeRatio opts
      val maxVolOpt = #maxVolume opts
      val maxEdgeOpt = #maxEdgeLength opts
      val minDihOpt = #minDihedralDeg opts
      val maxVerts = #maxVertices opts
      val maxTets = #maxTetrahedra opts
      val smoothIters = #smoothIterations opts

      val () = checkFiniteReal ("TET_REFINE", "maxRadiusEdgeRatio", maxRE)
      val () =
        if maxRE <= 0.65 then
          MeshError.fail (MeshError.Degenerate, "TET_REFINE",
            "maxRadiusEdgeRatio must exceed 0.65 (regular tetrahedron is ~0.6124)")
        else ()
      val () =
        case maxVolOpt of
          NONE => ()
        | SOME v => (
            checkFiniteReal ("TET_REFINE", "maxVolume", v);
            if v <= 0.0 then MeshError.fail (MeshError.Degenerate, "TET_REFINE", "maxVolume must be positive")
            else ()
          )
      val () =
        case maxEdgeOpt of
          NONE => ()
        | SOME l => (
            checkFiniteReal ("TET_REFINE", "maxEdgeLength", l);
            if l <= 0.0 then MeshError.fail (MeshError.Degenerate, "TET_REFINE", "maxEdgeLength must be positive")
            else ()
          )
      val () =
        case minDihOpt of
          NONE => ()
        | SOME d => (
            checkFiniteReal ("TET_REFINE", "minDihedralDeg", d);
            if d < 0.0 orelse d > 45.0 then
              MeshError.fail (MeshError.Degenerate, "TET_REFINE", "minDihedralDeg must lie in [0.0, 45.0]")
            else ()
          )
      val () =
        if maxVerts < 4 orelse maxTets < 1 then
          MeshError.fail (MeshError.LimitExceeded, "TET_REFINE", "maxVertices >= 4 and maxTetrahedra >= 1 required")
        else if smoothIters < 0 then
          MeshError.fail (MeshError.Degenerate, "TET_REFINE", "smoothIterations must be non-negative")
        else ()
      val () = validateTetMesh ("TET_REFINE", mesh)
      val initNv = Vector.length (#points mesh)
      val initNt = Vector.length (#tetrahedra mesh)
      val () =
        if initNv < 4 orelse initNt < 1 then
          MeshError.fail (MeshError.Degenerate, "TET_REFINE", "input tet_mesh must have at least 4 vertices and 1 tetrahedron")
        else if initNv > maxVerts then
          MeshError.fail (MeshError.LimitExceeded, "TET_REFINE", "initial vertex count exceeds maxVertices")
        else if initNt > maxTets then
          MeshError.fail (MeshError.LimitExceeded, "TET_REFINE", "initial tetrahedron count exceeds maxTetrahedra")
        else ()

      (* Ensure initial mesh is a valid Delaunay tetrahedralization *)
      val startMesh = MeshHull.delaunay3d (#points mesh)
      val startPts = #points startMesh
      val domCenter = Geom3d.centroid3 startPts
      val domDiam =
        let
          val p0 = Vector.sub (startPts, 0)
          val (x0, x1, y0, y1, z0, z1) =
            Vector.foldl (fn (p, (ax0, ax1, ay0, ay1, az0, az1)) =>
              (Real.min (ax0, #x p), Real.max (ax1, #x p),
               Real.min (ay0, #y p), Real.max (ay1, #y p),
               Real.min (az0, #z p), Real.max (az1, #z p)))
              (#x p0, #x p0, #y p0, #y p0, #z p0, #z p0) startPts
        in
          Math.sqrt ((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0) + (z1 - z0) * (z1 - z0))
        end
      val planeEps = 1.0e~9 * Real.max (1.0, domDiam)
      val minEdgeFloor = 1.0e~7 * Real.max (1.0, domDiam)

      (* Extract exact outward half-space planes of the original convex hull boundary *)
      val hullPlanes : {normal : Geom3d.vec3, d : real} list =
        let
          val bnds = #boundaryTriangles startMesh
          fun gather (i, acc) =
            if i >= Vector.length bnds then acc
            else
              let
                val (a, b, c) = Vector.sub (bnds, i)
                val pa = Vector.sub (startPts, a)
                val pb = Vector.sub (startPts, b)
                val pc = Vector.sub (startPts, c)
                val n = outwardFaceNormal (pa, pb, pc, domCenter)
                val d = ~(Geom3d.dot3 (n, Geom3d.diff3 (pa, Geom3d.origin3)))
              in
                if Geom3d.norm3 n > 0.5 then
                  gather (i + 1, {normal = n, d = d} :: acc)
                else gather (i + 1, acc)
              end
        in
          gather (0, [])
        end

      fun insideDomain (p : Geom3d.point3) : bool =
        List.all (fn pl => Geom3d.signedPlaneDist (pl, p) <= planeEps) hullPlanes

      (* Collect unique crease edges on the current boundary mesh (edges where adjacent boundary
         faces form a non-coplanar dihedral, plus all boundary edges). *)
      fun buildBoundaryCreases (m : MeshHull.tet_mesh) : (int * int) list * (int * int * int) vector =
        let
          val pts = #points m
          val bnds = #boundaryTriangles m
          val nb = Vector.length bnds
          val eNormals : Geom3d.vec3 list EdgeTable.table = EdgeTable.new (nb * 2 + 16)
          val eKeys : (int * int) DynArray.t = DynArray.new (nb * 2 + 16, (0, 0))
          val () = Vector.app (fn (a, b, c) =>
            let
              val n = outwardFaceNormal (Vector.sub (pts, a), Vector.sub (pts, b),
                                         Vector.sub (pts, c), domCenter)
              fun addE (u, v) =
                let val k = sortPair (u, v)
                in
                  case EdgeTable.find (eNormals, k) of
                    NONE => (DynArray.push (eKeys, k); EdgeTable.insert (eNormals, k, [n]))
                  | SOME ns => EdgeTable.insert (eNormals, k, n :: ns)
                end
            in
              addE (a, b); addE (b, c); addE (c, a)
            end) bnds
          val nKeys = DynArray.length eKeys
          fun collectCreases (i, acc) =
            if i >= nKeys then List.rev acc
            else
              let val k = DynArray.sub (eKeys, i)
              in
                case EdgeTable.find (eNormals, k) of
                  SOME [n1, n2] =>
                    if Geom3d.dot3 (n1, n2) < 1.0 - 1.0e~4 then collectCreases (i + 1, k :: acc)
                    else collectCreases (i + 1, acc)
                | _ => collectCreases (i + 1, k :: acc)
              end
        in
          (collectCreases (0, []), bnds)
        end

      fun dot3Pt (a : Geom3d.point3, b : Geom3d.point3, p : Geom3d.point3) : real =
        Geom3d.dot3 (Geom3d.diff3 (a, p), Geom3d.diff3 (b, p))

      (* Point-in-triangle check for a point lying in the plane of triangle (a, b, c). *)
      fun inTri3 (p : Geom3d.point3, a : Geom3d.point3, b : Geom3d.point3, c : Geom3d.point3) : bool =
        let val (u, v, w) = Geom3d.barycentric3 ((a, b, c), p)
        in u >= ~1.0e~6 andalso v >= ~1.0e~6 andalso w >= ~1.0e~6 end

      (* Check whether a candidate point is well-separated from existing points and batch points *)
      fun farEnough (cand : Geom3d.point3, minDist : real,
                     pts : Geom3d.point3 vector, batch : (Geom3d.point3 * real) list) : bool =
        let
          val minD2 = minDist * minDist
          val nv = Vector.length pts
          fun checkExisting i =
            if i >= nv then true
            else
              let val d = Geom3d.diff3 (cand, Vector.sub (pts, i))
              in
                if Geom3d.normSq3 d < minD2 then false
                else checkExisting (i + 1)
              end
          fun checkBatch [] = true
            | checkBatch ((bp, br) :: rest) =
                let
                  val sep = Real.max (minDist, 0.45 * br)
                  val d = Geom3d.diff3 (cand, bp)
                in
                  if Geom3d.normSq3 d < sep * sep then false
                  else checkBatch rest
                end
        in
          isFinitePt cand andalso insideDomain cand
          andalso checkExisting 0 andalso checkBatch batch
        end

      (* Main batched Chew/Si refinement loop *)
      fun refineLoop (curMesh : MeshHull.tet_mesh, pass : int) : MeshHull.tet_mesh =
        if pass >= 200 then curMesh
        else
          let
            val pts = #points curMesh
            val tets = #tetrahedra curMesh
            val nv = Vector.length pts
            val nt = Vector.length tets
            val () =
              if nt > maxTets then
                MeshError.fail (MeshError.LimitExceeded, "TET_REFINE",
                  "3D Delaunay refinement exceeded maxTetrahedra")
              else ()

            (* Find all bad tetrahedra *)
            val badDyn = DynArray.new (64, (0.0, 0, Geom3d.origin3, 0.0, 0.0))
            fun scanT i =
              if i >= nt then ()
              else
                let
                  val (ia, ib, ic, id) = Vector.sub (tets, i)
                  val a = Vector.sub (pts, ia)
                  val b = Vector.sub (pts, ib)
                  val c = Vector.sub (pts, ic)
                  val d = Vector.sub (pts, id)
                  val m = tetMetrics {sliverDihedralDeg = 0.0} (a, b, c, d)
                  val badRE = #radiusEdgeRatio m > maxRE * (1.0 + 1.0e~6)
                  val badVol =
                    case maxVolOpt of
                      NONE => false
                    | SOME vm => #volume m > vm * (1.0 + 1.0e~6)
                  val badEdge =
                    case maxEdgeOpt of
                      NONE => false
                    | SOME lm => #maxEdgeLength m > lm * (1.0 + 1.0e~6)
                in
                  if (badRE orelse badVol orelse badEdge) andalso #maxEdgeLength m > 2.0 * minEdgeFloor then
                    let
                      val ccAndR =
                        case tetCircumsphere (a, b, c, d) of
                          SOME x => x
                        | NONE => (tetCentroid3 (a, b, c, d), 0.5 * #maxEdgeLength m)
                      val sc =
                        (if badRE then #radiusEdgeRatio m / maxRE else 0.0)
                        + (case maxVolOpt of SOME vm => if badVol then #volume m / vm else 0.0 | NONE => 0.0)
                        + (case maxEdgeOpt of SOME lm => if badEdge then #maxEdgeLength m / lm else 0.0 | NONE => 0.0)
                    in
                      DynArray.push (badDyn, (sc, i, #1 ccAndR, #2 ccAndR, #minEdgeLength m))
                    end
                  else ();
                  scanT (i + 1)
                end
            val () = scanT 0
            val nBad = DynArray.length badDyn
          in
            if nBad = 0 then curMesh
            else
              let
                val badArr = Array.tabulate (nBad, fn i => DynArray.sub (badDyn, i))
                val () = ArraySort.sort (fn ((s1, _, _, _, _), (s2, _, _, _, _)) => Real.compare (s2, s1)) badArr
                val (creases, bndTris) = buildBoundaryCreases curMesh
                val nb = Vector.length bndTris

                (* Given a bad tet's circumcenter cc, resolve boundary edge/face encroachment per Chew/Si *)
                fun resolveCandidate (tid : int, cc : Geom3d.point3, r : real, lMin : real)
                    : Geom3d.point3 * real =
                  let
                    (* 1. Check crease edge encroachment *)
                    fun findEncCrease [] = NONE
                      | findEncCrease ((u, v) :: rest) =
                          let
                            val pu = Vector.sub (pts, u)
                            val pv = Vector.sub (pts, v)
                            val el = Geom3d.dist3 (pu, pv)
                          in
                            if el > 2.0 * minEdgeFloor andalso dot3Pt (pu, pv, cc) < ~1.0e~10 * el * el then
                              SOME (midpoint3 (pu, pv), 0.5 * el)
                            else findEncCrease rest
                          end
                  in
                    case findEncCrease creases of
                      SOME res => res
                    | NONE =>
                        (* 2. Check boundary triangle equatorial-sphere encroachment *)
                        let
                          fun findEncFace i =
                            if i >= nb then NONE
                            else
                              let
                                val (u, v, w) = Vector.sub (bndTris, i)
                                val pu = Vector.sub (pts, u)
                                val pv = Vector.sub (pts, v)
                                val pw = Vector.sub (pts, w)
                              in
                                case triCircumsphere3 (pu, pv, pw) of
                                  NONE => findEncFace (i + 1)
                                | SOME (fc, fr) =>
                                    if fr > minEdgeFloor andalso Geom3d.dist3 (cc, fc) < fr * (1.0 - 1.0e~9) then
                                      if inTri3 (fc, pu, pv, pw) then SOME (fc, fr)
                                      else
                                        (* Obtuse boundary triangle: split its longest edge *)
                                        let
                                          val luv = Geom3d.dist3 (pu, pv)
                                          val lvw = Geom3d.dist3 (pv, pw)
                                          val lwu = Geom3d.dist3 (pw, pu)
                                        in
                                          if luv >= lvw andalso luv >= lwu then SOME (midpoint3 (pu, pv), 0.5 * luv)
                                          else if lvw >= lwu then SOME (midpoint3 (pv, pw), 0.5 * lvw)
                                          else SOME (midpoint3 (pw, pu), 0.5 * lwu)
                                        end
                                    else findEncFace (i + 1)
                              end
                        in
                          case findEncFace 0 of
                            SOME res => res
                          | NONE =>
                              if insideDomain cc then (cc, r)
                              else
                                (* Fallback: split longest edge of the bad tet *)
                                let
                                  val (ia, ib, ic, id) = Vector.sub (tets, tid)
                                  val pa = Vector.sub (pts, ia)
                                  val pb = Vector.sub (pts, ib)
                                  val pc = Vector.sub (pts, ic)
                                  val pd = Vector.sub (pts, id)
                                  val edges = [
                                    (pa, pb), (pa, pc), (pa, pd),
                                    (pb, pc), (pb, pd), (pc, pd)
                                  ]
                                  val (bestP, bestQ, bestL) =
                                    List.foldl (fn ((p, q), (bp, bq, bl)) =>
                                      let val l = Geom3d.dist3 (p, q)
                                      in if l > bl then (p, q, l) else (bp, bq, bl) end)
                                      (pa, pb, 0.0) edges
                                  val _ = lMin
                                in
                                  (midpoint3 (bestP, bestQ), 0.5 * bestL)
                                end
                        end
                  end

                val batchCap = 12
                fun pickBatch (idx, acc, accLen) =
                  if idx >= nBad orelse accLen >= batchCap then acc
                  else
                    let
                      val (_, tid, cc, r, lMin) = Array.sub (badArr, idx)
                      val (cand, cRad) = resolveCandidate (tid, cc, r, lMin)
                      val minSep = Real.max (minEdgeFloor, Real.min (0.35 * lMin, 0.35 * cRad))
                    in
                      if farEnough (cand, minSep, pts, acc) then
                        if nv + accLen >= maxVerts then
                          if accLen = 0 then
                            MeshError.fail (MeshError.LimitExceeded, "TET_REFINE",
                              "3D Delaunay refinement exceeded maxVertices")
                          else acc
                        else pickBatch (idx + 1, (cand, cRad) :: acc, accLen + 1)
                      else pickBatch (idx + 1, acc, accLen)
                    end

                val batch0 = pickBatch (0, [], 0)
                val batch =
                  if not (List.null batch0) then batch0
                  else
                    (* Fallback: insert centroid or longest-edge midpoint of worst bad tet *)
                    let
                      val (_, tid, _, _, _) = Array.sub (badArr, 0)
                      val (ia, ib, ic, id) = Vector.sub (tets, tid)
                      val pa = Vector.sub (pts, ia)
                      val pb = Vector.sub (pts, ib)
                      val pc = Vector.sub (pts, ic)
                      val pd = Vector.sub (pts, id)
                      val c = tetCentroid3 (pa, pb, pc, pd)
                      val () =
                        if nv >= maxVerts then
                          MeshError.fail (MeshError.LimitExceeded, "TET_REFINE",
                            "3D Delaunay refinement exceeded maxVertices")
                        else ()
                    in
                      if farEnough (c, minEdgeFloor, pts, []) then [(c, minEdgeFloor)]
                      else []
                    end
              in
                if List.null batch then curMesh
                else
                  let
                    val batchVec = Vector.fromList (List.map #1 batch)
                    val newPts = Vector.concat [pts, batchVec]
                    val nextMesh = MeshHull.delaunay3d newPts
                  in
                    refineLoop (nextMesh, pass + 1)
                  end
              end
          end

      val refined = refineLoop (startMesh, 0)
      val () =
        if Vector.length (#tetrahedra refined) > maxTets then
          MeshError.fail (MeshError.LimitExceeded, "TET_REFINE",
            "3D Delaunay refinement exceeded maxTetrahedra")
        else ()
    in
      if smoothIters > 0 then
        smoothTetMesh {
          mode = SliverOpt,
          iterations = smoothIters,
          relaxation = 0.5,
          freezeBoundary = true
        } refined
      else
        case minDihOpt of
          NONE => refined
        | SOME minD =>
            let
              val slivs = detectSlivers {minDihedralDeg = minD, maxDihedralDeg = 180.0 - minD} refined
            in
              if Vector.length slivs = 0 then refined
              else
                smoothTetMesh {
                  mode = SliverOpt,
                  iterations = 3,
                  relaxation = 0.5,
                  freezeBoundary = true
                } refined
            end
    end
end
