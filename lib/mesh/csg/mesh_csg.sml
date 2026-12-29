(* Exact corefinement and mesh-arrangement CSG boolean operations (Zhou/Cherchi/CGAL
   style using adaptive-exact `orient3d`, `Rational.t` exact intersection points,
   2D CDT coplanar retriangulation, and generalized winding-number classification),
   watertight plane slicing/clipping, and optional SDF/voxel CSG for non-manifold soups. *)

(* Implements: MESH_CSG *)
structure MeshCsg :> MESH_CSG =
struct
  datatype bool_op =
      Union
    | Intersection
    | Difference
    | Xor

  datatype csg_mode =
      ExactCorefine
    | VoxelSdf of {resolution : int, dualContour : bool}

  datatype csg_expr =
      CsgMesh of Mesh.t
    | CsgTransform of Geom3d.mat4 * csg_expr
    | CsgOp of bool_op * csg_expr list

  type corefine_result = {
    meshA : Mesh.t,
    meshB : Mesh.t,
    intersectionPolylines : Geom3d.point3 vector list
  }

  type slice_result = {
    front : Mesh.t,
    back : Mesh.t,
    sectionContours : Geom3d.point3 vector list
  }

  (* ---- Exact Rational 3D and 2D vector arithmetic ---- *)

  type rpt = Rational.t * Rational.t * Rational.t
  type rpt2 = Rational.t * Rational.t

  val rZero = Rational.zero
  val rOne = Rational.one
  val rZero3 : rpt = (rZero, rZero, rZero)

  fun radd3 ((ax, ay, az) : rpt, (bx, by, bz) : rpt) : rpt =
    (Rational.+ (ax, bx), Rational.+ (ay, by), Rational.+ (az, bz))

  fun rsub3 ((ax, ay, az) : rpt, (bx, by, bz) : rpt) : rpt =
    (Rational.- (ax, bx), Rational.- (ay, by), Rational.- (az, bz))

  fun rscale3 (s : Rational.t, (ax, ay, az) : rpt) : rpt =
    (Rational.* (s, ax), Rational.* (s, ay), Rational.* (s, az))

  fun rlerp3 (p : rpt, q : rpt, t : Rational.t) : rpt =
    radd3 (p, rscale3 (t, rsub3 (q, p)))

  fun rdot3 ((ax, ay, az) : rpt, (bx, by, bz) : rpt) : Rational.t =
    Rational.+ (Rational.* (ax, bx), Rational.+ (Rational.* (ay, by), Rational.* (az, bz)))

  fun rcross3 ((ax, ay, az) : rpt, (bx, by, bz) : rpt) : rpt =
    (Rational.- (Rational.* (ay, bz), Rational.* (az, by)),
     Rational.- (Rational.* (az, bx), Rational.* (ax, bz)),
     Rational.- (Rational.* (ax, by), Rational.* (ay, bx)))

  fun rIsZero3 ((x, y, z) : rpt) : bool =
    Rational.isZero x andalso Rational.isZero y andalso Rational.isZero z

  fun rCoord3 ((x, y, z) : rpt, axis : int) : Rational.t =
    case axis of 0 => x | 1 => y | _ => z

  fun rMaxAbsAxis3 ((x, y, z) : rpt) : int =
    let
      val ax = Rational.abs x
      val ay = Rational.abs y
      val az = Rational.abs z
    in
      if Rational.>= (ax, ay) andalso Rational.>= (ax, az) then 0
      else if Rational.>= (ay, az) then 1
      else 2
    end

  fun rorient3d (a : rpt, b : rpt, c : rpt, d : rpt) : Rational.t =
    rdot3 (rsub3 (a, d), rcross3 (rsub3 (b, d), rsub3 (c, d)))

  fun rorient2d ((ax, ay) : rpt2, (bx, by) : rpt2, (cx, cy) : rpt2) : Rational.t =
    Rational.- (Rational.* (Rational.- (bx, ax), Rational.- (cy, ay)),
                Rational.* (Rational.- (by, ay), Rational.- (cx, ax)))

  fun rincircle2d ((ax, ay) : rpt2, (bx, by) : rpt2, (cx, cy) : rpt2, (dx, dy) : rpt2) : Rational.t =
    let
      val dax = Rational.- (ax, dx) val day = Rational.- (ay, dy)
      val dbx = Rational.- (bx, dx) val dby = Rational.- (by, dy)
      val dcx = Rational.- (cx, dx) val dcy = Rational.- (cy, dy)
      val da2 = Rational.+ (Rational.* (dax, dax), Rational.* (day, day))
      val db2 = Rational.+ (Rational.* (dbx, dbx), Rational.* (dby, dby))
      val dc2 = Rational.+ (Rational.* (dcx, dcx), Rational.* (dcy, dcy))
      val m0 = Rational.* (da2, Rational.- (Rational.* (dbx, dcy), Rational.* (dby, dcx)))
      val m1 = Rational.* (db2, Rational.- (Rational.* (dax, dcy), Rational.* (day, dcx)))
      val m2 = Rational.* (dc2, Rational.- (Rational.* (dax, dby), Rational.* (day, dbx)))
    in
      Rational.+ (Rational.- (m0, m1), m2)
    end

  fun rOnSegment2d (p as (px, py) : rpt2, a as (ax, ay) : rpt2, b as (bx, by) : rpt2) : bool =
    Rational.isZero (rorient2d (a, b, p))
    andalso Rational.>= (px, Rational.min (ax, bx))
    andalso Rational.<= (px, Rational.max (ax, bx))
    andalso Rational.>= (py, Rational.min (ay, by))
    andalso Rational.<= (py, Rational.max (ay, by))

  fun rOnSegment3d (p as (px, py, pz) : rpt, a as (ax, ay, az) : rpt, b as (bx, by, bz) : rpt) : bool =
    rIsZero3 (rcross3 (rsub3 (p, a), rsub3 (b, a)))
    andalso Rational.>= (px, Rational.min (ax, bx))
    andalso Rational.<= (px, Rational.max (ax, bx))
    andalso Rational.>= (py, Rational.min (ay, by))
    andalso Rational.<= (py, Rational.max (ay, by))
    andalso Rational.>= (pz, Rational.min (az, bz))
    andalso Rational.<= (pz, Rational.max (az, bz))

  fun rSegParam2d ((px, py) : rpt2, (ax, ay) : rpt2, (bx, by) : rpt2) : Rational.t =
    let
      val dx = Rational.- (bx, ax)
      val dy = Rational.- (by, ay)
    in
      if Rational.>= (Rational.abs dx, Rational.abs dy) then
        if Rational.isZero dx then rZero else Rational./ (Rational.- (px, ax), dx)
      else
        if Rational.isZero dy then rZero else Rational./ (Rational.- (py, ay), dy)
    end

  fun safeDiag3 (dx : real, dy : real, dz : real) : real =
    let
      val ax = Real.abs dx
      val ay = Real.abs dy
      val az = Real.abs dz
      val m = Real.max (ax, Real.max (ay, az))
    in
      if not (Real.isFinite m) orelse m <= 0.0 then 0.0
      else
        let
          val sx = dx / m
          val sy = dy / m
          val sz = dz / m
        in
          m * Math.sqrt (sx * sx + sy * sy + sz * sz)
        end
    end

  fun safeBoxDiag (b : Geom3d.box3) : real =
    safeDiag3 (#maxX b - #minX b, #maxY b - #minY b, #maxZ b - #minZ b)

  fun rSegParam3d (p : rpt, a : rpt, b : rpt) : Rational.t =
    let
      val d as (dx, dy, dz) = rsub3 (b, a)
      val ax = Rational.abs dx
      val ay = Rational.abs dy
      val az = Rational.abs dz
    in
      if Rational.>= (ax, ay) andalso Rational.>= (ax, az) then
        if Rational.isZero ax then rZero else Rational./ (Rational.- (#1 p, #1 a), dx)
      else if Rational.>= (ay, az) then
        if Rational.isZero ay then rZero else Rational./ (Rational.- (#2 p, #2 a), dy)
      else
        if Rational.isZero az then rZero else Rational./ (Rational.- (#3 p, #3 a), dz)
    end

  fun fromRealPt ({x, y, z} : Geom3d.point3) : rpt =
    case (Rational.fromRealExact x, Rational.fromRealExact y, Rational.fromRealExact z) of
      (SOME rx, SOME ry, SOME rz) => (rx, ry, rz)
    | _ => MeshError.fail (MeshError.Degenerate, "CSG_NONFINITE_PT",
             "CSG input mesh contains non-finite vertex coordinates")

  fun toRealPt ((rx, ry, rz) : rpt) : Geom3d.point3 =
    {x = Rational.toReal rx, y = Rational.toReal ry, z = Rational.toReal rz}

  (* ---- Canonical hash tables & keys ---- *)

  fun hashRational (r : Rational.t) : Word32.word =
    let
      val n = Word32.fromLargeInt (IntInf.toLarge (Rational.num r))
      val d = Word32.fromLargeInt (IntInf.toLarge (Rational.den r))
    in
      Hash.combine (Hash.word32 n, Hash.word32 d)
    end

  structure RptTable = HashTableFn (
    struct
      type hash_key = rpt
      fun hash (x, y, z) = Hash.triple (hashRational, hashRational, hashRational) (x, y, z)
      fun same ((x1, y1, z1), (x2, y2, z2)) = x1 = x2 andalso y1 = y2 andalso z1 = z2
    end
  )

  structure IntPairTable = HashTableFn (
    struct
      type hash_key = int * int
      fun hash (a, b) = Hash.pair (Hash.int, Hash.int) (a, b)
      fun same ((a1, b1), (a2, b2)) = a1 = a2 andalso b1 = b2
    end
  )

  structure IntTripleTable = HashTableFn (
    struct
      type hash_key = int * int * int
      fun hash (a, b, c) = Hash.triple (Hash.int, Hash.int, Hash.int) (a, b, c)
      fun same ((a1, b1, c1), (a2, b2, c2)) = a1 = a2 andalso b1 = b2 andalso c1 = c2
    end
  )

  fun edgeKey (a : int, b : int) : int * int =
    if a < b then (a, b) else (b, a)

  fun sortTriple (a : int, b : int, c : int) : int * int * int =
    let
      val (a1, b1) = if a <= b then (a, b) else (b, a)
      val (b2, c2) = if b1 <= c then (b1, c) else (c, b1)
      val (a2, b3) = if a1 <= b2 then (a1, b2) else (b2, a1)
    in
      (a2, b3, c2)
    end

  fun samePermutationOrientation ((a0, a1, a2) : int * int * int,
                                  (b0, b1, b2) : int * int * int) : bool =
    (a0 = b0 andalso a1 = b1 andalso a2 = b2)
    orelse (a0 = b1 andalso a1 = b2 andalso a2 = b0)
    orelse (a0 = b2 andalso a1 = b0 andalso a2 = b1)

  (* ---- Global exact rational vertex table ---- *)

  type vtab = {
    map : int RptTable.table,
    rpts : rpt DynArray.t,
    fpts : Geom3d.point3 DynArray.t
  }

  fun newVtab (cap : int) : vtab = {
    map = RptTable.new (Int.max (32, cap)),
    rpts = DynArray.new (Int.max (32, cap), rZero3),
    fpts = DynArray.new (Int.max (32, cap), Geom3d.origin3)
  }

  fun internVtab (vt : vtab, p : rpt) : int =
    case RptTable.find (#map vt, p) of
      SOME id => id
    | NONE =>
        let val id = DynArray.length (#rpts vt)
        in
          DynArray.push (#rpts vt, p);
          DynArray.push (#fpts vt, toRealPt p);
          RptTable.insert (#map vt, p, id);
          id
        end

  fun rptOf (vt : vtab, vid : int) : rpt = DynArray.sub (#rpts vt, vid)
  fun fptOf (vt : vtab, vid : int) : Geom3d.point3 = DynArray.sub (#fpts vt, vid)

  (* ---- Limits check ---- *)

  fun checkCsgLimits (limits : MeshLimits.limits, triA : int, triB : int) : unit =
    let
      val () = MeshLimits.validate limits
      val maxCsg = #maxCsgTriangles limits
    in
      if maxCsg < 0 then
        MeshError.fail (MeshError.LimitExceeded, "LIMIT_CSG_TRIANGLES",
          "maxCsgTriangles (" ^ Int.toString maxCsg ^ ") is negative")
      else
        let
          val total = IntInf.+ (IntInf.fromInt triA, IntInf.fromInt triB)
          val cap = IntInf.fromInt maxCsg
        in
          if total > cap then
            MeshError.fail (MeshError.LimitExceeded, "LIMIT_CSG_TRIANGLES",
              "CSG input triangles (" ^ IntInf.toString total ^ ") exceeds limit ("
              ^ IntInf.toString cap ^ ")")
          else ()
        end
    end

  (* ---- Input mesh canonicalization and seam welding ---- *)

  fun prepareTris (vt : vtab, m : Mesh.t) : (int * int * int) vector =
    let
      val vCount = Mesh.vertexCount m
      val tCount = Mesh.triangleCount m
      val pos = Mesh.positions m
      val idxs = Mesh.indices m
      val vmap = Array.tabulate (vCount, fn i =>
        let
          val p = {
            x = RealVector.sub (pos, 3 * i),
            y = RealVector.sub (pos, 3 * i + 1),
            z = RealVector.sub (pos, 3 * i + 2)
          }
        in
          internVtab (vt, fromRealPt p)
        end)

      val rawTris = DynArray.new (Int.max (16, tCount), (0, 0, 0))
      fun collectT f =
        if f >= tCount then ()
        else
          let
            val a = Array.sub (vmap, Vector.sub (idxs, 3 * f))
            val b = Array.sub (vmap, Vector.sub (idxs, 3 * f + 1))
            val c = Array.sub (vmap, Vector.sub (idxs, 3 * f + 2))
          in
            if a <> b andalso b <> c andalso c <> a then
              let
                val n = rcross3 (rsub3 (rptOf (vt, b), rptOf (vt, a)),
                                 rsub3 (rptOf (vt, c), rptOf (vt, a)))
              in
                if not (rIsZero3 n) then DynArray.push (rawTris, (a, b, c))
                else ()
              end
            else ();
            collectT (f + 1)
          end
      val () = collectT 0

      val nTris = DynArray.length rawTris
    in
      if nTris = 0 then Vector.fromList []
      else
        let
          (* Check for boundary edges (e.g., cylinder/sphere UV seams where sin(2*pi) <> 0). *)
          val dirEdgeMap : int ref IntPairTable.table = IntPairTable.new (Int.max (16, 3 * nTris))
          val dirKeys = DynArray.new (Int.max (16, 3 * nTris), (0, 0))
          fun addDir (u, v) =
            case IntPairTable.find (dirEdgeMap, (u, v)) of
              NONE =>
                let val r = ref 1
                in IntPairTable.insert (dirEdgeMap, (u, v), r); DynArray.push (dirKeys, (u, v)) end
            | SOME r => r := !r + 1
          fun countEdges i =
            if i >= nTris then ()
            else
              let val (a, b, c) = DynArray.sub (rawTris, i)
              in addDir (a, b); addDir (b, c); addDir (c, a); countEdges (i + 1) end
          val () = countEdges 0

          val bndVertSet : unit IntTable.table = IntTable.new 64
          val bndVertList = DynArray.new (64, 0)
          fun addBndV v =
            if IntTable.member (bndVertSet, v) then ()
            else (IntTable.insert (bndVertSet, v, ()); DynArray.push (bndVertList, v))
          val nKeys = DynArray.length dirKeys
          fun findBnd i =
            if i >= nKeys then ()
            else
              let
                val (u, v) = DynArray.sub (dirKeys, i)
                val fwd = !(IntPairTable.lookup (dirEdgeMap, (u, v)))
                val bwd =
                  case IntPairTable.find (dirEdgeMap, (v, u)) of
                    NONE => 0
                  | SOME r => !r
              in
                if fwd <> bwd then (addBndV u; addBndV v) else ();
                findBnd (i + 1)
              end
          val () = findBnd 0
        in
          if DynArray.length bndVertList <= 1 then
            DynArray.toVector rawTris
          else
            let
              (* Weld boundary vertices within 1e-12 * diag to seal trigonometric seams
                 in a fully scale-invariant way without cell-grid overflow. *)
              val diag =
                case Mesh.bounds m of
                  Geom3d.EmptyBox3 => 0.0
                | Geom3d.Box3 b => safeBoxDiag b
              val tol = 1.0e~12 * diag
            in
              if not (Real.isFinite tol) orelse tol <= 0.0 then
                DynArray.toVector rawTris
              else
                let
                  val bndPts = Vector.tabulate (DynArray.length bndVertList, fn i =>
                    let val vid = DynArray.sub (bndVertList, i)
                    in (vid, fptOf (vt, vid)) end)
                  val kd = Geom3dSpatial.buildKdTree bndPts
                  val remap : int IntTable.table = IntTable.new (DynArray.length bndVertList * 2)

                  fun buildWeld i =
                    if i >= Vector.length bndPts then ()
                    else
                      let
                        val (vid, pt) = Vector.sub (bndPts, i)
                      in
                        if IntTable.member (remap, vid) then buildWeld (i + 1)
                        else
                          let
                            val near = Geom3dSpatial.kdQueryRadius (kd, pt, tol)
                            val canon = List.foldl (fn ((j, _), best) =>
                              if IntTable.member (remap, j) then best
                              else if j < best then j else best) vid near
                            val () = List.app (fn (j, _) =>
                              if IntTable.member (remap, j) then ()
                              else IntTable.insert (remap, j, canon)) near
                          in
                            buildWeld (i + 1)
                          end
                      end
                  val () = buildWeld 0

                  fun mapV v =
                    case IntTable.find (remap, v) of
                      SOME c => c
                    | NONE => v

                  val out = DynArray.new (nTris, (0, 0, 0))
                  fun filterOut i =
                    if i >= nTris then ()
                    else
                      let
                        val (a0, b0, c0) = DynArray.sub (rawTris, i)
                        val a = mapV a0
                        val b = mapV b0
                        val c = mapV c0
                      in
                        if a <> b andalso b <> c andalso c <> a then
                          let
                            val n = rcross3 (rsub3 (rptOf (vt, b), rptOf (vt, a)),
                                             rsub3 (rptOf (vt, c), rptOf (vt, a)))
                          in
                            if not (rIsZero3 n) then DynArray.push (out, (a, b, c))
                            else ()
                          end
                        else ();
                        filterOut (i + 1)
                      end
                  val () = filterOut 0
                in
                  DynArray.toVector out
                end
            end
        end
    end

  fun snapAndRepairTrisList (vt : vtab, trisList : (int * int * int) vector list) : Mesh.t list =
    let
      val anyNonEmpty = List.exists (fn v => Vector.length v > 0) trisList
    in
      if not anyNonEmpty then List.map (fn _ => Mesh.empty) trisList
      else
        let
          (* Collect all unique referenced vertex IDs across all meshes in trisList *)
          val refSet : unit IntTable.table = IntTable.new 256
          val refVerts = DynArray.new (256, 0)
          fun regV v =
            if IntTable.member (refSet, v) then ()
            else (IntTable.insert (refSet, v, ()); DynArray.push (refVerts, v))
          val () = List.app (fn tris =>
            Vector.app (fn (a, b, c) => (regV a; regV b; regV c)) tris) trisList
          val nV = DynArray.length refVerts
          val () =
            if nV = 0 then () else ()

          (* Compute bounding box diagonal *)
          val p0 = fptOf (vt, DynArray.sub (refVerts, 0))
          val minX = ref (#x p0) val maxX = ref (#x p0)
          val minY = ref (#y p0) val maxY = ref (#y p0)
          val minZ = ref (#z p0) val maxZ = ref (#z p0)
          val () = DynArray.app (fn v =>
            let val p = fptOf (vt, v)
            in
              if #x p < !minX then minX := #x p else ();
              if #x p > !maxX then maxX := #x p else ();
              if #y p < !minY then minY := #y p else ();
              if #y p > !maxY then maxY := #y p else ();
              if #z p < !minZ then minZ := #z p else ();
              if #z p > !maxZ then maxZ := #z p else ()
            end) refVerts
          val diag = safeDiag3 (!maxX - !minX, !maxY - !minY, !maxZ - !minZ)
          val snapTol = if diag > 0.0 then 1.0e~12 * diag else 0.0

          (* Iterative transitive Union-Find vertex clustering within snapTol *)
          val vidToLocal : int IntTable.table = IntTable.new (Int.max (32, nV * 2))
          val () =
            let
              fun fill i =
                if i >= nV then ()
                else (IntTable.insert (vidToLocal, DynArray.sub (refVerts, i), i); fill (i + 1))
            in fill 0 end
          val parent = Array.tabulate (nV, fn i => i)
          val repVid = Array.tabulate (nV, fn i => DynArray.sub (refVerts, i))
          fun findLocal i =
            let
              fun findRoot cur =
                let val p = Array.sub (parent, cur)
                in if p = cur then cur else findRoot p end
              val r = findRoot i
              fun compress cur =
                let val p = Array.sub (parent, cur)
                in
                  if p = r then ()
                  else (Array.update (parent, cur, r); compress p)
                end
            in
              compress i;
              r
            end
          fun unionLocal (i, j) =
            let
              val ri = findLocal i
              val rj = findLocal j
            in
              if ri = rj then ()
              else if Array.sub (repVid, ri) <= Array.sub (repVid, rj) then
                Array.update (parent, rj, ri)
              else
                Array.update (parent, ri, rj)
            end

          val () =
            if snapTol > 0.0 andalso Real.isFinite snapTol then
              let
                val gridPts = Vector.tabulate (nV, fn i =>
                  (i, fptOf (vt, DynArray.sub (refVerts, i))))
                val kd = Geom3dSpatial.buildKdTree gridPts
                fun scan i =
                  if i >= nV then ()
                  else
                    let
                      val (_, pt) = Vector.sub (gridPts, i)
                      val near = Geom3dSpatial.kdQueryRadius (kd, pt, snapTol)
                    in
                      List.app (fn (j, _) => unionLocal (i, j)) near;
                      scan (i + 1)
                    end
              in scan 0 end
            else ()

          fun snapVid (vid : int) : int =
            case IntTable.find (vidToLocal, vid) of
              NONE => vid
            | SOME li => Array.sub (repVid, findLocal li)

          fun repairOne (tris : (int * int * int) vector) : Mesh.t =
            let
              val nT0 = Vector.length tris
            in
              if nT0 = 0 then Mesh.empty
              else
                let
                  type tri_slot = {a : int, b : int, c : int, alive : bool}
                  val slots = DynArray.new (nT0 + 32, {a = 0, b = 0, c = 0, alive = false})
                  val () = Vector.app (fn (a0, b0, c0) =>
                    let
                      val a = snapVid a0
                      val b = snapVid b0
                      val c = snapVid c0
                    in
                      if a <> b andalso b <> c andalso c <> a then
                        DynArray.push (slots, {a = a, b = b, c = c, alive = true})
                      else ()
                    end) tris

                  (* Cancel back-to-back opposite folded pairs and exact duplicates *)
                  fun cancelOppositeAndDups () : unit =
                    let
                      val n = DynArray.length slots
                      val seen : (int * int * int * int) list ref IntTripleTable.table =
                        IntTripleTable.new (Int.max (16, n))
                      fun scan i =
                        if i >= n then ()
                        else
                          let val {a, b, c, alive} = DynArray.sub (slots, i)
                          in
                            if not alive then scan (i + 1)
                            else if a = b orelse b = c orelse c = a then
                              (DynArray.update (slots, i, {a = a, b = b, c = c, alive = false});
                               scan (i + 1))
                            else
                              let val sk = sortTriple (a, b, c)
                              in
                                case IntTripleTable.find (seen, sk) of
                                  NONE =>
                                    (IntTripleTable.insert (seen, sk, ref [(i, a, b, c)]);
                                     scan (i + 1))
                                | SOME r =>
                                    let
                                      fun findMatch ([], acc) = (NONE, List.rev acc)
                                        | findMatch ((j, x, y, z) :: rest, acc) =
                                            if samePermutationOrientation ((a, b, c), (x, y, z)) then
                                              (* Exact duplicate *)
                                              (SOME (~1), List.rev acc @ ((j, x, y, z) :: rest))
                                            else
                                              (* Opposite folded pair: cancel both *)
                                              (SOME j, List.rev acc @ rest)
                                    in
                                      case findMatch (!r, []) of
                                        (NONE, lst) =>
                                          (r := (i, a, b, c) :: lst; scan (i + 1))
                                      | (SOME (~1), _) =>
                                          (DynArray.update (slots, i, {a = a, b = b, c = c, alive = false});
                                           scan (i + 1))
                                      | (SOME j, lst) =>
                                          (r := lst;
                                           DynArray.update (slots, i, {a = a, b = b, c = c, alive = false});
                                           let val {a = x, b = y, c = z, ...} = DynArray.sub (slots, j)
                                           in DynArray.update (slots, j, {a = x, b = y, c = z, alive = false}) end;
                                           scan (i + 1))
                                    end
                              end
                          end
                    in
                      scan 0
                    end

                  val () = cancelOppositeAndDups ()

                  fun isDegenerateTri (a, b, c) =
                    if diag <= 0.0 then true
                    else
                      let
                        val pa = fptOf (vt, a)
                        val pb = fptOf (vt, b)
                        val pc = fptOf (vt, c)
                        val ux = (#x pb - #x pa) / diag
                        val uy = (#y pb - #y pa) / diag
                        val uz = (#z pb - #z pa) / diag
                        val vx = (#x pc - #x pa) / diag
                        val vy = (#y pc - #y pa) / diag
                        val vz = (#z pc - #z pa) / diag
                        val cx = uy * vz - uz * vy
                        val cy = uz * vx - ux * vz
                        val cz = ux * vy - uy * vx
                        val area2Scaled = 0.25 * (cx * cx + cy * cy + cz * cz)
                      in
                        not (Real.isFinite area2Scaled) orelse area2Scaled <= 1.0e~40
                      end

                  fun distV (u, v) =
                    let
                      val pu = fptOf (vt, u)
                      val pv = fptOf (vt, v)
                    in
                      safeDiag3 (#x pv - #x pu, #y pv - #y pu, #z pv - #z pu)
                    end

                  fun hasAliveEdge (u, v) =
                    let
                      val ek = edgeKey (u, v)
                      val n = DynArray.length slots
                      fun scan i =
                        if i >= n then false
                        else
                          let val {a, b, c, alive} = DynArray.sub (slots, i)
                          in
                            if not alive then scan (i + 1)
                            else if edgeKey (a, b) = ek orelse edgeKey (b, c) = ek orelse edgeKey (c, a) = ek then
                              true
                            else scan (i + 1)
                          end
                    in
                      scan 0
                    end

                  fun collapseEdge (uKeep : int, vDrop : int) : unit =
                    let
                      val n = DynArray.length slots
                      fun loop i =
                        if i >= n then ()
                        else
                          let val {a, b, c, alive} = DynArray.sub (slots, i)
                          in
                            if not alive then loop (i + 1)
                            else
                              let
                                val a' = if a = vDrop then uKeep else a
                                val b' = if b = vDrop then uKeep else b
                                val c' = if c = vDrop then uKeep else c
                              in
                                if a' <> a orelse b' <> b orelse c' <> c then
                                  if a' = b' orelse b' = c' orelse c' = a' then
                                    DynArray.update (slots, i, {a = a', b = b', c = c', alive = false})
                                  else
                                    DynArray.update (slots, i, {a = a', b = b', c = c', alive = true})
                                else ();
                                loop (i + 1)
                              end
                          end
                    in
                      loop 0;
                      cancelOppositeAndDups ()
                    end

                  fun repairDegens iters =
                    if iters > nT0 * 4 + 32 then ()
                    else
                      let
                        val n = DynArray.length slots
                        fun findDegen i =
                          if i >= n then NONE
                          else
                            let val {a, b, c, alive} = DynArray.sub (slots, i)
                            in
                              if not alive then findDegen (i + 1)
                              else if isDegenerateTri (a, b, c) then SOME (i, a, b, c)
                              else findDegen (i + 1)
                            end
                      in
                        case findDegen 0 of
                          NONE => ()
                        | SOME (tid, a, b, c) =>
                            let
                              val dab = distV (a, b)
                              val dbc = distV (b, c)
                              val dca = distV (c, a)
                              val (l0, l1, opp) =
                                if dab >= dbc andalso dab >= dca then (a, b, c)
                                else if dbc >= dca then (b, c, a)
                                else (c, a, b)
                              val (s0, s1) =
                                if dab <= dbc andalso dab <= dca then (a, b)
                                else if dbc <= dca then (b, c)
                                else (c, a)

                              (* Find neighbor sharing opposite directed edge (l1, l0) *)
                              fun findOppNeighbor i =
                                if i >= n then NONE
                                else if i = tid then findOppNeighbor (i + 1)
                                else
                                  let val {a = x, b = y, c = z, alive} = DynArray.sub (slots, i)
                                  in
                                    if not alive then findOppNeighbor (i + 1)
                                    else if x = l1 andalso y = l0 then SOME (i, z)
                                    else if y = l1 andalso z = l0 then SOME (i, x)
                                    else if z = l1 andalso x = l0 then SOME (i, y)
                                    else findOppNeighbor (i + 1)
                                  end
                            in
                              case findOppNeighbor 0 of
                                SOME (tid2, d) =>
                                  if d = opp then
                                    (DynArray.update (slots, tid, {a = a, b = b, c = c, alive = false});
                                     let val {a = x, b = y, c = z, ...} = DynArray.sub (slots, tid2)
                                     in DynArray.update (slots, tid2, {a = x, b = y, c = z, alive = false}) end;
                                     repairDegens (iters + 1))
                                  else if d <> l0 andalso d <> l1
                                          andalso not (hasAliveEdge (opp, d))
                                          andalso not (isDegenerateTri (l1, opp, d))
                                          andalso not (isDegenerateTri (opp, l0, d)) then
                                    (DynArray.update (slots, tid, {a = l1, b = opp, c = d, alive = true});
                                     DynArray.update (slots, tid2, {a = opp, b = l0, c = d, alive = true});
                                     repairDegens (iters + 1))
                                  else
                                    (collapseEdge (Int.min (s0, s1), Int.max (s0, s1));
                                     repairDegens (iters + 1))
                              | NONE =>
                                  (collapseEdge (Int.min (s0, s1), Int.max (s0, s1));
                                   repairDegens (iters + 1))
                            end
                      end

                  val () = repairDegens 0

                  (* Emit surviving triangles into compact Mesh.t *)
                  val vertMap : int IntTable.table = IntTable.new (Int.max (32, nV))
                  val posList = DynArray.new (Int.max (32, nV * 3), 0.0)
                  val idxList = DynArray.new (Int.max (32, DynArray.length slots * 3), 0)
                  fun getLocal vid =
                    case IntTable.find (vertMap, vid) of
                      SOME lid => lid
                    | NONE =>
                        let
                          val lid = DynArray.length posList div 3
                          val {x, y, z} = fptOf (vt, vid)
                        in
                          DynArray.push (posList, x);
                          DynArray.push (posList, y);
                          DynArray.push (posList, z);
                          IntTable.insert (vertMap, vid, lid);
                          lid
                        end
                  val () = DynArray.app (fn {a, b, c, alive} =>
                    if alive andalso a <> b andalso b <> c andalso c <> a then
                      (DynArray.push (idxList, getLocal a);
                       DynArray.push (idxList, getLocal b);
                       DynArray.push (idxList, getLocal c))
                    else ()) slots
                  val nPos = DynArray.length posList
                  val nIdx = DynArray.length idxList
                in
                  if nIdx = 0 then Mesh.empty
                  else
                    Mesh.fromRaw {
                      name = NONE,
                      positions = RealVector.tabulate (nPos, fn k => DynArray.sub (posList, k)),
                      indices = Vector.tabulate (nIdx, fn k => DynArray.sub (idxList, k)),
                      normals = NONE,
                      tangents = NONE,
                      texcoords0 = NONE,
                      texcoords1 = NONE,
                      colors = NONE,
                      joints = NONE,
                      weights = NONE,
                      materialIds = NONE,
                      morphTargets = Vector.fromList [],
                      customVertexAttrs = [],
                      customFaceAttrs = []
                    }
                end
            end
        in
          List.map repairOne trisList
        end
    end

  fun buildMeshFromVtabTris (vt : vtab, tris : (int * int * int) vector) : Mesh.t =
    case snapAndRepairTrisList (vt, [tris]) of
      [m] => m
    | _ => Mesh.empty

  fun buildBvhFromVtabTris (limits : MeshLimits.limits, vt : vtab, tris : (int * int * int) vector) : MeshBvh.t =
    let
      val nT = Vector.length tris
      val vertMap : int IntTable.table = IntTable.new (Int.max (32, nT * 2))
      val posList = DynArray.new (Int.max (32, nT * 2), 0.0)
      val idxArr = Array.array (3 * nT, 0)
      fun getLocal vid =
        case IntTable.find (vertMap, vid) of
          SOME lid => lid
        | NONE =>
            let
              val lid = DynArray.length posList div 3
              val {x, y, z} = fptOf (vt, vid)
            in
              DynArray.push (posList, x);
              DynArray.push (posList, y);
              DynArray.push (posList, z);
              IntTable.insert (vertMap, vid, lid);
              lid
            end
      fun fill i =
        if i >= nT then ()
        else
          let val (a, b, c) = Vector.sub (tris, i)
          in
            Array.update (idxArr, 3 * i, getLocal a);
            Array.update (idxArr, 3 * i + 1, getLocal b);
            Array.update (idxArr, 3 * i + 2, getLocal c);
            fill (i + 1)
          end
      val () = fill 0
      val m = Mesh.fromRaw {
        name = NONE,
        positions = RealVector.tabulate (DynArray.length posList, fn k => DynArray.sub (posList, k)),
        indices = Array.vector idxArr,
        normals = NONE,
        tangents = NONE,
        texcoords0 = NONE,
        texcoords1 = NONE,
        colors = NONE,
        joints = NONE,
        weights = NONE,
        materialIds = NONE,
        morphTargets = Vector.fromList [],
        customVertexAttrs = [],
        customFaceAttrs = []
      }
    in
      MeshBvh.buildWithLimits limits MeshBvh.defaultMode m
    end

  (* ---- 2D Projection & Lifting on a Triangle's Plane ---- *)

  type proj_frame = {
    p0 : rpt,
    normal : rpt,
    drop : int,
    swapUV : bool
  }

  fun makeProjFrame (p0 : rpt, p1 : rpt, p2 : rpt) : proj_frame =
    let
      val n = rcross3 (rsub3 (p1, p0), rsub3 (p2, p0))
      val drop = rMaxAbsAxis3 n
      val nd = rCoord3 (n, drop)
    in {
      p0 = p0,
      normal = n,
      drop = drop,
      swapUV = Rational.sign nd < 0
    } end

  fun projectTo2d ({drop, swapUV, ...} : proj_frame) ((x, y, z) : rpt) : rpt2 =
    let
      val (u, v) =
        case drop of
          0 => (y, z)
        | 1 => (z, x)
        | _ => (x, y)
    in
      if swapUV then (v, u) else (u, v)
    end

  fun liftTo3d ({p0 = (x0, y0, z0), normal = (nx, ny, nz), drop, swapUV} : proj_frame)
               ((u0, v0) : rpt2) : rpt =
    let
      val (u, v) = if swapUV then (v0, u0) else (u0, v0)
    in
      case drop of
        0 =>
          let
            val rhs = Rational.+ (Rational.* (ny, Rational.- (u, y0)),
                                  Rational.* (nz, Rational.- (v, z0)))
            val x = Rational.- (x0, Rational./ (rhs, nx))
          in (x, u, v) end
      | 1 =>
          let
            val rhs = Rational.+ (Rational.* (nz, Rational.- (u, z0)),
                                  Rational.* (nx, Rational.- (v, x0)))
            val y = Rational.- (y0, Rational./ (rhs, ny))
          in (v, y, u) end
      | _ =>
          let
            val rhs = Rational.+ (Rational.* (nx, Rational.- (u, x0)),
                                  Rational.* (ny, Rational.- (v, y0)))
            val z = Rational.- (z0, Rational./ (rhs, nz))
          in (u, v, z) end
    end

  (* ---- Edge-split table & per-triangle constraints ---- *)

  type tri_constraints = {
    pts : int list ref,
    segs : (int * int) list ref
  }

  type corefine_state = {
    vt : vtab,
    edgeSplits : int list ref IntPairTable.table,
    consA : tri_constraints array,
    consB : tri_constraints array,
    interSegs : (int * int) list ref
  }

  fun registerEdgeSplit (st : corefine_state, u : int, v : int, w : int) : unit =
    if w = u orelse w = v then ()
    else
      let val k = edgeKey (u, v)
      in
        case IntPairTable.find (#edgeSplits st, k) of
          NONE => IntPairTable.insert (#edgeSplits st, k, ref [w])
        | SOME r =>
            if List.exists (fn x => x = w) (!r) then ()
            else r := w :: !r
      end

  fun addTriPoint (cons : tri_constraints array, tIdx : int, vid : int) : unit =
    let val r = #pts (Array.sub (cons, tIdx))
    in
      if List.exists (fn x => x = vid) (!r) then ()
      else r := vid :: !r
    end

  fun addTriSeg (cons : tri_constraints array, tIdx : int, u : int, v : int) : unit =
    if u = v then addTriPoint (cons, tIdx, u)
    else
      let
        val r = #segs (Array.sub (cons, tIdx))
        val k = edgeKey (u, v)
      in
        if List.exists (fn x => edgeKey x = k) (!r) then ()
        else r := k :: !r
      end

  fun checkPointOnTriEdges (st : corefine_state, v0 : int, v1 : int, v2 : int, vid : int) : unit =
    let
      val vt = #vt st
      val p = rptOf (vt, vid)
      val p0 = rptOf (vt, v0)
      val p1 = rptOf (vt, v1)
      val p2 = rptOf (vt, v2)
    in
      if vid <> v0 andalso vid <> v1 andalso rOnSegment3d (p, p0, p1) then
        registerEdgeSplit (st, v0, v1, vid)
      else ();
      if vid <> v1 andalso vid <> v2 andalso rOnSegment3d (p, p1, p2) then
        registerEdgeSplit (st, v1, v2, vid)
      else ();
      if vid <> v2 andalso vid <> v0 andalso rOnSegment3d (p, p2, p0) then
        registerEdgeSplit (st, v2, v0, vid)
      else ()
    end

  (* Clip 2D segment (q0, q1) to closed CCW 2D triangle (t0, t1, t2) *)
  fun clipSeg2dToTri (t0 : rpt2, t1 : rpt2, t2 : rpt2, q0 : rpt2, q1 : rpt2) : (rpt2 * rpt2) option =
    let
      val dq = (Rational.- (#1 q1, #1 q0), Rational.- (#2 q1, #2 q0))
      fun clipEdge (a : rpt2, b : rpt2, tLo : Rational.t, tHi : Rational.t) : (Rational.t * Rational.t) option =
        let
          val d0 = rorient2d (a, b, q0)
          val d1 = rorient2d (a, b, q1)
          val s0 = Rational.sign d0
          val s1 = Rational.sign d1
        in
          if s0 < 0 andalso s1 < 0 then NONE
          else if s0 >= 0 andalso s1 >= 0 then SOME (tLo, tHi)
          else
            let val t = Rational./ (d0, Rational.- (d0, d1))
            in
              if s0 < 0 then
                let val tLo' = Rational.max (tLo, t)
                in if Rational.> (tLo', tHi) then NONE else SOME (tLo', tHi) end
              else
                let val tHi' = Rational.min (tHi, t)
                in if Rational.> (tLo, tHi') then NONE else SOME (tLo, tHi') end
            end
        end
    in
      case clipEdge (t0, t1, rZero, rOne) of
        NONE => NONE
      | SOME (l1, h1) =>
          (case clipEdge (t1, t2, l1, h1) of
             NONE => NONE
           | SOME (l2, h2) =>
               (case clipEdge (t2, t0, l2, h2) of
                  NONE => NONE
                | SOME (l3, h3) =>
                    let
                      fun ptAt t : rpt2 =
                        (Rational.+ (#1 q0, Rational.* (t, #1 dq)),
                         Rational.+ (#2 q0, Rational.* (t, #2 dq)))
                    in
                      SOME (ptAt l3, ptAt h3)
                    end))
    end

  fun triPlaneSection (v0 : int, v1 : int, v2 : int,
                       p0 : rpt, p1 : rpt, p2 : rpt,
                       d0 : Rational.t, d1 : Rational.t, d2 : Rational.t)
      : (int option * rpt * int option * rpt) option =
    let
      val s0 = Rational.sign d0
      val s1 = Rational.sign d1
      val s2 = Rational.sign d2
      fun crossPt (pa, pb, da, db) : int option * rpt =
        let
          val t = Rational./ (da, Rational.- (da, db))
          val q = rlerp3 (pa, pb, t)
        in
          (NONE, q)
        end
    in
      if (s0 > 0 andalso s1 > 0 andalso s2 > 0) orelse
         (s0 < 0 andalso s1 < 0 andalso s2 < 0) then NONE
      else if s0 = 0 andalso s1 = 0 then SOME (SOME v0, p0, SOME v1, p1)
      else if s1 = 0 andalso s2 = 0 then SOME (SOME v1, p1, SOME v2, p2)
      else if s2 = 0 andalso s0 = 0 then SOME (SOME v2, p2, SOME v0, p0)
      else if s0 = 0 then
        if s1 * s2 > 0 then SOME (SOME v0, p0, SOME v0, p0)
        else
          let val (vq, q) = crossPt (p1, p2, d1, d2)
          in SOME (SOME v0, p0, vq, q) end
      else if s1 = 0 then
        if s0 * s2 > 0 then SOME (SOME v1, p1, SOME v1, p1)
        else
          let val (vq, q) = crossPt (p2, p0, d2, d0)
          in SOME (SOME v1, p1, vq, q) end
      else if s2 = 0 then
        if s0 * s1 > 0 then SOME (SOME v2, p2, SOME v2, p2)
        else
          let val (vq, q) = crossPt (p0, p1, d0, d1)
          in SOME (SOME v2, p2, vq, q) end
      else if s0 * s1 < 0 andalso s0 * s2 < 0 then
        let
          val (vq1, q1) = crossPt (p0, p1, d0, d1)
          val (vq2, q2) = crossPt (p0, p2, d0, d2)
        in SOME (vq1, q1, vq2, q2) end
      else if s1 * s0 < 0 andalso s1 * s2 < 0 then
        let
          val (vq1, q1) = crossPt (p1, p0, d1, d0)
          val (vq2, q2) = crossPt (p1, p2, d1, d2)
        in SOME (vq1, q1, vq2, q2) end
      else
        let
          val (vq1, q1) = crossPt (p2, p0, d2, d0)
          val (vq2, q2) = crossPt (p2, p1, d2, d1)
        in SOME (vq1, q1, vq2, q2) end
    end

  fun intersectTriPair (st : corefine_state,
                        tA : int, (a0, a1, a2) : int * int * int,
                        tB : int, (b0, b1, b2) : int * int * int) : unit =
    let
      val vt = #vt st
      val pa0 = rptOf (vt, a0) val pa1 = rptOf (vt, a1) val pa2 = rptOf (vt, a2)
      val pb0 = rptOf (vt, b0) val pb1 = rptOf (vt, b1) val pb2 = rptOf (vt, b2)
      val nA = rcross3 (rsub3 (pa1, pa0), rsub3 (pa2, pa0))
      val nB = rcross3 (rsub3 (pb1, pb0), rsub3 (pb2, pb0))
      val dA0 = rdot3 (rsub3 (pa0, pb0), nB)
      val dA1 = rdot3 (rsub3 (pa1, pb0), nB)
      val dA2 = rdot3 (rsub3 (pa2, pb0), nB)
      val sA0 = Rational.sign dA0
      val sA1 = Rational.sign dA1
      val sA2 = Rational.sign dA2
      val dB0 = rdot3 (rsub3 (pb0, pa0), nA)
      val dB1 = rdot3 (rsub3 (pb1, pa0), nA)
      val dB2 = rdot3 (rsub3 (pb2, pa0), nA)
      val sB0 = Rational.sign dB0
      val sB1 = Rational.sign dB1
      val sB2 = Rational.sign dB2
    in
      if (sA0 > 0 andalso sA1 > 0 andalso sA2 > 0) orelse
         (sA0 < 0 andalso sA1 < 0 andalso sA2 < 0) orelse
         (sB0 > 0 andalso sB1 > 0 andalso sB2 > 0) orelse
         (sB0 < 0 andalso sB1 < 0 andalso sB2 < 0) then ()
      else if sA0 = 0 andalso sA1 = 0 andalso sA2 = 0 then
        (* Coplanar triangles *)
        let
          val frame = makeProjFrame (pa0, pa1, pa2)
          val qa0 = projectTo2d frame pa0
          val qa1 = projectTo2d frame pa1
          val qa2 = projectTo2d frame pa2
          val qb0 = projectTo2d frame pb0
          val qb1 = projectTo2d frame pb1
          val qb2 = projectTo2d frame pb2
          val (sb0, sb1, sb2) =
            if Rational.sign (rorient2d (qb0, qb1, qb2)) > 0 then (qb0, qb1, qb2)
            else (qb0, qb2, qb1)

          val edgesA = [((a0, a1), (qa0, qa1), (pa0, pa1)),
                        ((a1, a2), (qa1, qa2), (pa1, pa2)),
                        ((a2, a0), (qa2, qa0), (pa2, pa0))]
          val edgesB = [((b0, b1), (qb0, qb1), (pb0, pb1)),
                        ((b1, b2), (qb1, qb2), (pb1, pb2)),
                        ((b2, b0), (qb2, qb0), (pb2, pb0))]

          (* 2D edge-edge intersection points *)
          val () = List.app (fn ((ua, va), (qa, qb), (pa, pb)) =>
            List.app (fn ((ub, vb), (qc, qd), (pc, pd)) =>
              let
                val o1 = rorient2d (qc, qd, qa)
                val o2 = rorient2d (qc, qd, qb)
                val o3 = rorient2d (qa, qb, qc)
                val o4 = rorient2d (qa, qb, qd)
                val s1 = Rational.sign o1 val s2 = Rational.sign o2
                val s3 = Rational.sign o3 val s4 = Rational.sign o4
              in
                if s1 * s2 <= 0 andalso s3 * s4 <= 0 andalso
                   not (s1 = 0 andalso s2 = 0 andalso s3 = 0 andalso s4 = 0) then
                  let
                    val denom = Rational.- (o1, o2)
                  in
                    if not (Rational.isZero denom) then
                      let
                        val t = Rational./ (o1, denom)
                        val p = rlerp3 (pa, pb, t)
                        val vid = internVtab (vt, p)
                      in
                        checkPointOnTriEdges (st, a0, a1, a2, vid);
                        checkPointOnTriEdges (st, b0, b1, b2, vid);
                        addTriPoint (#consA st, tA, vid);
                        addTriPoint (#consB st, tB, vid)
                      end
                    else ()
                  end
                else if s1 = 0 andalso s2 = 0 andalso s3 = 0 andalso s4 = 0 then
                  (* Collinear overlapping edges *)
                  (if rOnSegment2d (qc, qa, qb) then registerEdgeSplit (st, ua, va, ub) else ();
                   if rOnSegment2d (qd, qa, qb) then registerEdgeSplit (st, ua, va, vb) else ();
                   if rOnSegment2d (qa, qc, qd) then registerEdgeSplit (st, ub, vb, ua) else ();
                   if rOnSegment2d (qb, qc, qd) then registerEdgeSplit (st, ub, vb, va) else ())
                else ()
              end) edgesB) edgesA

          (* Clip B's edges into A *)
          val () = List.app (fn (_, (qc, qd), _) =>
            case clipSeg2dToTri (qa0, qa1, qa2, qc, qd) of
              NONE => ()
            | SOME (w0, w1) =>
                let
                  val v0 = internVtab (vt, liftTo3d frame w0)
                  val v1 = internVtab (vt, liftTo3d frame w1)
                in
                  checkPointOnTriEdges (st, a0, a1, a2, v0);
                  checkPointOnTriEdges (st, a0, a1, a2, v1);
                  checkPointOnTriEdges (st, b0, b1, b2, v0);
                  checkPointOnTriEdges (st, b0, b1, b2, v1);
                  addTriSeg (#consA st, tA, v0, v1)
                end) edgesB

          (* Clip A's edges into B *)
          val () = List.app (fn (_, (qa, qb), _) =>
            case clipSeg2dToTri (sb0, sb1, sb2, qa, qb) of
              NONE => ()
            | SOME (w0, w1) =>
                let
                  val v0 = internVtab (vt, liftTo3d frame w0)
                  val v1 = internVtab (vt, liftTo3d frame w1)
                in
                  checkPointOnTriEdges (st, a0, a1, a2, v0);
                  checkPointOnTriEdges (st, a0, a1, a2, v1);
                  checkPointOnTriEdges (st, b0, b1, b2, v0);
                  checkPointOnTriEdges (st, b0, b1, b2, v1);
                  addTriSeg (#consB st, tB, v0, v1)
                end) edgesA
        in
          ()
        end
      else
        (* Non-coplanar intersection: only intern vertices & register edge splits
           when the two triangle-plane segments actually overlap. *)
        case (triPlaneSection (a0, a1, a2, pa0, pa1, pa2, dA0, dA1, dA2),
              triPlaneSection (b0, b1, b2, pb0, pb1, pb2, dB0, dB1, dB2)) of
          (SOME (va0, qA0, va1, qA1), SOME (vb0, qB0, vb1, qB1)) =>
            let
              val lineDir = rcross3 (nA, nB)
              val axis = rMaxAbsAxis3 lineDir
              fun orderPair ((v0, p0), (v1, p1)) =
                if Rational.<= (rCoord3 (p0, axis), rCoord3 (p1, axis)) then ((v0, p0), (v1, p1))
                else ((v1, p1), (v0, p0))
              val ((paLoV, paLoP), (paHiV, paHiP)) = orderPair ((va0, qA0), (va1, qA1))
              val ((pbLoV, pbLoP), (pbHiV, pbHiP)) = orderPair ((vb0, qB0), (vb1, qB1))
              val (oLoVO, oLoP) =
                if Rational.>= (rCoord3 (paLoP, axis), rCoord3 (pbLoP, axis)) then (paLoV, paLoP)
                else (pbLoV, pbLoP)
              val (oHiVO, oHiP) =
                if Rational.<= (rCoord3 (paHiP, axis), rCoord3 (pbHiP, axis)) then (paHiV, paHiP)
                else (pbHiV, pbHiP)
              val cmp = Rational.compare (rCoord3 (oLoP, axis), rCoord3 (oHiP, axis))
              fun resolveV (SOME v, _) = v
                | resolveV (NONE, p) = internVtab (vt, p)
            in
              case cmp of
                GREATER => ()
              | EQUAL =>
                  let val oLoV = resolveV (oLoVO, oLoP)
                  in
                    checkPointOnTriEdges (st, a0, a1, a2, oLoV);
                    checkPointOnTriEdges (st, b0, b1, b2, oLoV);
                    addTriPoint (#consA st, tA, oLoV);
                    addTriPoint (#consB st, tB, oLoV)
                  end
              | LESS =>
                  let
                    val oLoV = resolveV (oLoVO, oLoP)
                    val oHiV = resolveV (oHiVO, oHiP)
                  in
                    checkPointOnTriEdges (st, a0, a1, a2, oLoV);
                    checkPointOnTriEdges (st, a0, a1, a2, oHiV);
                    checkPointOnTriEdges (st, b0, b1, b2, oLoV);
                    checkPointOnTriEdges (st, b0, b1, b2, oHiV);
                    addTriSeg (#consA st, tA, oLoV, oHiV);
                    addTriSeg (#consB st, tB, oLoV, oHiV);
                    let val ek = edgeKey (oLoV, oHiV)
                    in
                      if oLoV <> oHiV then #interSegs st := ek :: !(#interSegs st) else ()
                    end
                  end
            end
        | _ => ()
    end

  (* ---- Exact 2D Constrained Delaunay Retriangulation of a Triangle ---- *)

  fun retriangulateTriangle (vt : vtab,
                             edgeSplits : int list ref IntPairTable.table,
                             v0 : int, v1 : int, v2 : int,
                             extraPts : int list,
                             rawSegs : (int * int) list) : (int * int * int) list =
    let
      fun edgeSplitsSorted (u : int, v : int) : int list =
        case IntPairTable.find (edgeSplits, edgeKey (u, v)) of
          NONE => []
        | SOME r =>
            let
              val pu = rptOf (vt, u)
              val pv = rptOf (vt, v)
              val keyed = List.map (fn w => (w, rSegParam3d (rptOf (vt, w), pu, pv))) (!r)
              val filtered = List.filter (fn (w, t) =>
                w <> u andalso w <> v andalso Rational.> (t, rZero) andalso Rational.< (t, rOne)) keyed
              val sorted = ListSort.sort (fn ((_, t1), (_, t2)) => Rational.compare (t1, t2)) filtered
              fun dedup ([], acc) = List.rev acc
                | dedup ((w, _) :: rest, []) = dedup (rest, [w])
                | dedup ((w, _) :: rest, prev :: acc) =
                    if w = prev then dedup (rest, prev :: acc) else dedup (rest, w :: prev :: acc)
            in
              dedup (sorted, [])
            end

      val sp01 = edgeSplitsSorted (v0, v1)
      val sp12 = edgeSplitsSorted (v1, v2)
      val sp20 = edgeSplitsSorted (v2, v0)

      val bndSet : unit IntTable.table = IntTable.new 16
      val () = List.app (fn w => IntTable.insert (bndSet, w, ())) (v0 :: v1 :: v2 :: sp01 @ sp12 @ sp20)

      val hasNonBndPt = List.exists (fn w => not (IntTable.member (bndSet, w))) extraPts
      val hasNonBndSeg = List.exists (fn (u, v) =>
        u <> v andalso not (
          (IntTable.member (bndSet, u) andalso IntTable.member (bndSet, v) andalso
           ((rOnSegment3d (rptOf (vt, u), rptOf (vt, v0), rptOf (vt, v1)) andalso
             rOnSegment3d (rptOf (vt, v), rptOf (vt, v0), rptOf (vt, v1))) orelse
            (rOnSegment3d (rptOf (vt, u), rptOf (vt, v1), rptOf (vt, v2)) andalso
             rOnSegment3d (rptOf (vt, v), rptOf (vt, v1), rptOf (vt, v2))) orelse
            (rOnSegment3d (rptOf (vt, u), rptOf (vt, v2), rptOf (vt, v0)) andalso
             rOnSegment3d (rptOf (vt, v), rptOf (vt, v2), rptOf (vt, v0))))))) rawSegs
    in
      if List.null sp01 andalso List.null sp12 andalso List.null sp20
         andalso not hasNonBndPt andalso not hasNonBndSeg then
        [(v0, v1, v2)]
      else
        let
          val p0 = rptOf (vt, v0)
          val p1 = rptOf (vt, v1)
          val p2 = rptOf (vt, v2)
          val frame = makeProjFrame (p0, p1, p2)

          val pt2Cache : rpt2 IntTable.table = IntTable.new 32
          fun pt2 vid =
            case IntTable.find (pt2Cache, vid) of
              SOME q => q
            | NONE =>
                let val q = projectTo2d frame (rptOf (vt, vid))
                in IntTable.insert (pt2Cache, vid, q); q end

          val q0 = pt2 v0 val q1 = pt2 v1 val q2 = pt2 v2
          fun inTri2d vid =
            let val q = pt2 vid
            in
              Rational.sign (rorient2d (q0, q1, q)) >= 0
              andalso Rational.sign (rorient2d (q1, q2, q)) >= 0
              andalso Rational.sign (rorient2d (q2, q0, q)) >= 0
            end

          (* Gather all unique vertices inside or on T *)
          val allVertsSet : unit IntTable.table = IntTable.new 32
          val allVerts = DynArray.new (32, 0)
          fun addVert vid =
            if IntTable.member (allVertsSet, vid) then ()
            else if inTri2d vid then
              (IntTable.insert (allVertsSet, vid, ()); DynArray.push (allVerts, vid))
            else ()
          val () = List.app addVert (v0 :: v1 :: v2 :: sp01 @ sp12 @ sp20 @ extraPts)
          val () = List.app (fn (u, v) => (addVert u; addVert v)) rawSegs

          (* Clean and split crossing / collinear-vertex constrained segments *)
          val initSegs =
            List.filter (fn (u, v) =>
              u <> v andalso IntTable.member (allVertsSet, u) andalso IntTable.member (allVertsSet, v))
              rawSegs

          fun splitSegCrossings (segs : (int * int) list) : (int * int) list =
            let
              fun dedupSegs (xs : (int * int) list) : (int * int) DynArray.t =
                let
                  val seen : unit IntPairTable.table = IntPairTable.new (Int.max (16, List.length xs * 2))
                  val out = DynArray.new (Int.max (16, List.length xs), (0, 0))
                in
                  List.app (fn (u, v) =>
                    if u = v then ()
                    else
                      let val k = edgeKey (u, v)
                      in
                        if IntPairTable.member (seen, k) then ()
                        else (IntPairTable.insert (seen, k, ()); DynArray.push (out, k))
                      end) xs;
                  out
                end

              val maxPasses = 256
              fun splitPass (iter : int, cur : (int * int) DynArray.t) : (int * int) list =
                if iter >= maxPasses then DynArray.toList cur
                else
                  let
                    val n = DynArray.length cur
                    val nV = DynArray.length allVerts
                    val nextSet : unit IntPairTable.table = IntPairTable.new (Int.max (16, n * 2))
                    val nextSegs = DynArray.new (Int.max (16, n), (0, 0))
                    val splitAny = ref false

                    fun emitSeg (a, b) =
                      if a = b then ()
                      else
                        let val k = edgeKey (a, b)
                        in
                          if IntPairTable.member (nextSet, k) then ()
                          else (IntPairTable.insert (nextSet, k, ()); DynArray.push (nextSegs, k))
                        end

                    (* Step A: split every segment at ALL interior collinear vertices in sorted order *)
                    fun splitAllVerts i =
                      if i >= n then ()
                      else
                        let
                          val (u, v) = DynArray.sub (cur, i)
                          val pu = pt2 u
                          val pv = pt2 v
                          fun collectOn (j, acc) =
                            if j >= nV then acc
                            else
                              let val w = DynArray.sub (allVerts, j)
                              in
                                if w <> u andalso w <> v andalso rOnSegment2d (pt2 w, pu, pv) then
                                  collectOn (j + 1, (w, rSegParam2d (pt2 w, pu, pv)) :: acc)
                                else collectOn (j + 1, acc)
                              end
                          val onPts = collectOn (0, [])
                        in
                          case onPts of
                            [] => emitSeg (u, v)
                          | _ =>
                              let
                                val sorted = ListSort.sort (fn ((_, t1), (_, t2)) => Rational.compare (t1, t2)) onPts
                                fun chain (prev, []) = emitSeg (prev, v)
                                  | chain (prev, (w, _) :: rest) =
                                      if w = prev then chain (prev, rest)
                                      else (emitSeg (prev, w); chain (w, rest))
                              in
                                splitAny := true;
                                chain (u, sorted)
                              end;
                          splitAllVerts (i + 1)
                        end
                    val () = splitAllVerts 0

                    (* Step B: discover all proper segment-segment crossings and add them to allVerts *)
                    val m = DynArray.length nextSegs
                    val foundCrossing = ref false
                    fun findCrossI i =
                      if i >= m then ()
                      else
                        let
                          val (u, v) = DynArray.sub (nextSegs, i)
                          val pu = pt2 u val pv = pt2 v
                          fun findCrossJ j =
                            if j >= m then ()
                            else
                              let val (a, b) = DynArray.sub (nextSegs, j)
                              in
                                if a = u orelse a = v orelse b = u orelse b = v then
                                  findCrossJ (j + 1)
                                else
                                  let
                                    val pa = pt2 a val pb = pt2 b
                                    val o1 = rorient2d (pa, pb, pu)
                                    val o2 = rorient2d (pa, pb, pv)
                                    val o3 = rorient2d (pu, pv, pa)
                                    val o4 = rorient2d (pu, pv, pb)
                                  in
                                    if Rational.sign o1 * Rational.sign o2 < 0
                                       andalso Rational.sign o3 * Rational.sign o4 < 0 then
                                      let
                                        val t = Rational./ (o1, Rational.- (o1, o2))
                                        val ix = (Rational.+ (#1 pu, Rational.* (t, Rational.- (#1 pv, #1 pu))),
                                                  Rational.+ (#2 pu, Rational.* (t, Rational.- (#2 pv, #2 pu))))
                                        val w = internVtab (vt, liftTo3d frame ix)
                                      in
                                        addVert w;
                                        foundCrossing := true;
                                        findCrossJ (j + 1)
                                      end
                                    else findCrossJ (j + 1)
                                  end
                              end
                        in
                          findCrossJ (i + 1);
                          findCrossI (i + 1)
                        end
                    val () = findCrossI 0
                  in
                    if !splitAny orelse !foundCrossing then
                      splitPass (iter + 1, nextSegs)
                    else
                      DynArray.toList nextSegs
                  end
            in
              splitPass (0, dedupSegs segs)
            end

          val finalSegs = splitSegCrossings initSegs

          (* Incremental Triangulation state *)
          type tri_rec = {a : int, b : int, c : int, alive : bool}
          val tris = DynArray.new (32, {a = 0, b = 0, c = 0, alive = false})
          val heMap : int IntPairTable.table = IntPairTable.new 64

          fun addTri (a, b, c) =
            if a = b orelse b = c orelse c = a then ~1
            else if Rational.sign (rorient2d (pt2 a, pt2 b, pt2 c)) <= 0 then ~1
            else
              let val tid = DynArray.length tris
              in
                DynArray.push (tris, {a = a, b = b, c = c, alive = true});
                IntPairTable.insert (heMap, (a, b), tid);
                IntPairTable.insert (heMap, (b, c), tid);
                IntPairTable.insert (heMap, (c, a), tid);
                tid
              end

          fun killTri tid =
            let val {a, b, c, alive} = DynArray.sub (tris, tid)
            in
              if not alive then ()
              else
                (DynArray.update (tris, tid, {a = a, b = b, c = c, alive = false});
                 ignore (IntPairTable.remove (heMap, (a, b)));
                 ignore (IntPairTable.remove (heMap, (b, c)));
                 ignore (IntPairTable.remove (heMap, (c, a))))
            end

          fun oppVertex ({a, b, c, ...} : tri_rec, u : int, v : int) : int =
            if a = u andalso b = v then c
            else if b = u andalso c = v then a
            else b

          val _ = addTri (v0, v1, v2)

          (* 1. Split boundary edges in sorted order *)
          fun splitBndChain (u : int, v : int, splits : int list) : unit =
            let
              fun step (_, []) = ()
                | step (curU, w :: rest) =
                    (case IntPairTable.find (heMap, (curU, v)) of
                       NONE => step (curU, rest)
                     | SOME tid =>
                         let
                           val tr = DynArray.sub (tris, tid)
                           val opp = oppVertex (tr, curU, v)
                         in
                           killTri tid;
                           ignore (addTri (curU, w, opp));
                           ignore (addTri (w, v, opp));
                           step (w, rest)
                         end)
            in
              step (u, splits)
            end

          val () = splitBndChain (v0, v1, sp01)
          val () = splitBndChain (v1, v2, sp12)
          val () = splitBndChain (v2, v0, sp20)

          (* Track vertices already inserted into the triangulation *)
          val inserted : unit IntTable.table = IntTable.new 32
          val () = List.app (fn w => IntTable.insert (inserted, w, ()))
                     (v0 :: v1 :: v2 :: sp01 @ sp12 @ sp20)

          (* 2. Insert interior points *)
          fun insertPoint vid =
            if IntTable.member (inserted, vid) then ()
            else
              let
                val qp = pt2 vid
                val nT = DynArray.length tris
                fun findContaining i =
                  if i >= nT then NONE
                  else
                    let val {a, b, c, alive} = DynArray.sub (tris, i)
                    in
                      if not alive then findContaining (i + 1)
                      else
                        let
                          val sa = Rational.sign (rorient2d (pt2 a, pt2 b, qp))
                          val sb = Rational.sign (rorient2d (pt2 b, pt2 c, qp))
                          val sc = Rational.sign (rorient2d (pt2 c, pt2 a, qp))
                        in
                          if sa >= 0 andalso sb >= 0 andalso sc >= 0 then
                            SOME (i, a, b, c, sa, sb, sc)
                          else findContaining (i + 1)
                        end
                    end
              in
                case findContaining 0 of
                  NONE => ()
                | SOME (tid, a, b, c, sa, sb, sc) =>
                    let
                      val () = IntTable.insert (inserted, vid, ())
                      fun splitOnEdge (u, v, opp) =
                        case IntPairTable.find (heMap, (v, u)) of
                          NONE =>
                            (killTri tid;
                             ignore (addTri (u, vid, opp));
                             ignore (addTri (vid, v, opp)))
                        | SOME tid2 =>
                            let
                              val tr2 = DynArray.sub (tris, tid2)
                              val opp2 = oppVertex (tr2, v, u)
                            in
                              killTri tid;
                              killTri tid2;
                              ignore (addTri (u, vid, opp));
                              ignore (addTri (vid, v, opp));
                              ignore (addTri (v, vid, opp2));
                              ignore (addTri (vid, u, opp2))
                            end
                    in
                      if sa = 0 then splitOnEdge (a, b, c)
                      else if sb = 0 then splitOnEdge (b, c, a)
                      else if sc = 0 then splitOnEdge (c, a, b)
                      else
                        (killTri tid;
                         ignore (addTri (a, b, vid));
                         ignore (addTri (b, c, vid));
                         ignore (addTri (c, a, vid)))
                    end
              end

          val () = DynArray.app insertPoint allVerts

          (* 3. Enforce constrained segments via Sloan edge-flipping *)
          fun segsProperCross (s, t, p, q) =
            let
              val ps = pt2 s val pt_ = pt2 t
              val pp = pt2 p val pq = pt2 q
            in
              Rational.sign (rorient2d (ps, pt_, pp)) * Rational.sign (rorient2d (ps, pt_, pq)) < 0
              andalso Rational.sign (rorient2d (pp, pq, ps)) * Rational.sign (rorient2d (pp, pq, pt_)) < 0
            end

          fun enforceSegment (s, t) =
            if s = t then ()
            else if isSome (IntPairTable.find (heMap, (s, t)))
                    orelse isSome (IntPairTable.find (heMap, (t, s))) then ()
            else
              let
                val q : (int * int) Queue.t ref = ref Queue.empty
                val nT = DynArray.length tris
                val seen : unit IntPairTable.table = IntPairTable.new 32
                fun collectCrossing i =
                  if i >= nT then ()
                  else
                    let val {a, b, c, alive} = DynArray.sub (tris, i)
                    in
                      if not alive then collectCrossing (i + 1)
                      else
                        (List.app (fn (u, v) =>
                          let val k = edgeKey (u, v)
                          in
                            if not (IntPairTable.member (seen, k))
                               andalso isSome (IntPairTable.find (heMap, (v, u)))
                               andalso segsProperCross (s, t, u, v)
                            then (IntPairTable.insert (seen, k, ()); q := Queue.enqueue (!q, k))
                            else ()
                          end) [(a, b), (b, c), (c, a)];
                         collectCrossing (i + 1))
                    end
                val () = collectCrossing 0
                val maxFlips = nT * nT + 64
                fun flipLoop iters =
                  if iters >= maxFlips then ()
                  else
                    case Queue.dequeue (!q) of
                      NONE => ()
                    | SOME ((p, qv), qRest) =>
                        (q := qRest;
                         case (IntPairTable.find (heMap, (p, qv)),
                               IntPairTable.find (heMap, (qv, p))) of
                           (SOME t1, SOME t2) =>
                             if not (segsProperCross (s, t, p, qv)) then
                               flipLoop (iters + 1)
                             else
                               let
                                 val a = oppVertex (DynArray.sub (tris, t1), p, qv)
                                 val b = oppVertex (DynArray.sub (tris, t2), qv, p)
                                 val pa = pt2 a val pb = pt2 b
                                 val convex =
                                   Rational.sign (rorient2d (pa, pb, pt2 p)) < 0
                                   andalso Rational.sign (rorient2d (pa, pb, pt2 qv)) > 0
                               in
                                 if convex then
                                   (killTri t1;
                                    killTri t2;
                                    ignore (addTri (a, p, b));
                                    ignore (addTri (b, qv, a));
                                    if a <> s andalso a <> t andalso b <> s andalso b <> t
                                       andalso segsProperCross (s, t, a, b) then
                                      q := Queue.enqueue (!q, edgeKey (a, b))
                                    else ();
                                    flipLoop (iters + 1))
                                 else
                                   (q := Queue.enqueue (!q, (p, qv));
                                    flipLoop (iters + 1))
                               end
                         | _ => flipLoop (iters + 1))
              in
                flipLoop 0
              end

          val () = List.app enforceSegment finalSegs

          (* 4. Constrained Delaunay edge-flipping with canonical tie-breaking *)
          val consSet : unit IntPairTable.table = IntPairTable.new (Int.max (16, List.length finalSegs * 2))
          val () = List.app (fn (u, v) => IntPairTable.insert (consSet, edgeKey (u, v), ())) finalSegs

          val dq : (int * int) Queue.t ref = ref Queue.empty
          val inDq : unit IntPairTable.table = IntPairTable.new 64
          fun enqueueInterior (u, v) =
            let val k = edgeKey (u, v)
            in
              if IntPairTable.member (consSet, k) orelse IntPairTable.member (inDq, k) then ()
              else if isSome (IntPairTable.find (heMap, (u, v)))
                      andalso isSome (IntPairTable.find (heMap, (v, u))) then
                (IntPairTable.insert (inDq, k, ()); dq := Queue.enqueue (!dq, k))
              else ()
            end

          val () =
            let val nT = DynArray.length tris
                fun scan i =
                  if i >= nT then ()
                  else
                    let val {a, b, c, alive} = DynArray.sub (tris, i)
                    in
                      if alive then (enqueueInterior (a, b); enqueueInterior (b, c); enqueueInterior (c, a)) else ();
                      scan (i + 1)
                    end
            in scan 0 end

          fun edgePairLt ((a1, b1) : int * int, (a2, b2) : int * int) : bool =
            a1 < a2 orelse (a1 = a2 andalso b1 < b2)

          val maxDelaunayFlips = DynArray.length tris * DynArray.length tris + 64
          fun delaunayLoop iters =
            if iters >= maxDelaunayFlips then ()
            else
              case Queue.dequeue (!dq) of
                NONE => ()
              | SOME (k as (p, qv), dqRest) =>
                  (dq := dqRest;
                   ignore (IntPairTable.remove (inDq, k));
                   if IntPairTable.member (consSet, k) then delaunayLoop (iters + 1)
                   else
                     case (IntPairTable.find (heMap, (p, qv)),
                           IntPairTable.find (heMap, (qv, p))) of
                       (SOME t1, SOME t2) =>
                         let
                           val a = oppVertex (DynArray.sub (tris, t1), p, qv)
                           val b = oppVertex (DynArray.sub (tris, t2), qv, p)
                           val pa = pt2 a val pb = pt2 b
                           val pp = pt2 p val pq = pt2 qv
                           val convex =
                             Rational.sign (rorient2d (pa, pb, pp)) < 0
                             andalso Rational.sign (rorient2d (pa, pb, pq)) > 0
                         in
                           if not convex then delaunayLoop (iters + 1)
                           else
                             let
                               val inc = Rational.sign (rincircle2d (pp, pq, pa, pb))
                               val shouldFlip =
                                 inc > 0 orelse (inc = 0 andalso edgePairLt (edgeKey (a, b), k))
                             in
                               if shouldFlip then
                                 (killTri t1;
                                  killTri t2;
                                  ignore (addTri (a, p, b));
                                  ignore (addTri (b, qv, a));
                                  enqueueInterior (a, p);
                                  enqueueInterior (p, b);
                                  enqueueInterior (b, qv);
                                  enqueueInterior (qv, a);
                                  delaunayLoop (iters + 1))
                               else delaunayLoop (iters + 1)
                             end
                         end
                     | _ => delaunayLoop (iters + 1))

          val () = delaunayLoop 0

          val out = ref ([] : (int * int * int) list)
          val nT = DynArray.length tris
          fun gather i =
            if i >= nT then List.rev (!out)
            else
              let val {a, b, c, alive} = DynArray.sub (tris, i)
              in
                if alive then out := (a, b, c) :: !out else ();
                gather (i + 1)
              end
        in
          gather 0
        end
    end

  (* ---- Polyline extraction from segment list ---- *)

  fun extractPolylines (vt : vtab, segs : (int * int) list) : Geom3d.point3 vector list =
    if List.null segs then []
    else
      let
        val adj : (int * int) list ref IntTable.table = IntTable.new 64
        val edgeList = DynArray.new (List.length segs, (0, 0))
        val usedEdge = DynArray.new (List.length segs, false)
        val uniqueSet : unit IntPairTable.table = IntPairTable.new (Int.max (16, List.length segs))
        val vertsDyn = DynArray.new (64, 0)
        val seenVert : unit IntTable.table = IntTable.new 64

        fun regVert v =
          if IntTable.member (seenVert, v) then ()
          else (IntTable.insert (seenVert, v, ()); DynArray.push (vertsDyn, v))

        fun addAdj (u, v, eid) =
          case IntTable.find (adj, u) of
            NONE => IntTable.insert (adj, u, ref [(v, eid)])
          | SOME r => r := (v, eid) :: !r

        val () = List.app (fn (u, v) =>
          if u = v then ()
          else
            let val k = edgeKey (u, v)
            in
              if IntPairTable.member (uniqueSet, k) then ()
              else
                let val eid = DynArray.length edgeList
                in
                  IntPairTable.insert (uniqueSet, k, ());
                  DynArray.push (edgeList, k);
                  DynArray.push (usedEdge, false);
                  regVert u; regVert v;
                  addAdj (u, v, eid);
                  addAdj (v, u, eid)
                end
            end) segs

        fun deg v =
          case IntTable.find (adj, v) of
            NONE => 0
          | SOME r => List.foldl (fn ((_, eid), acc) =>
                        if DynArray.sub (usedEdge, eid) then acc else acc + 1) 0 (!r)

        fun nextUnused v =
          case IntTable.find (adj, v) of
            NONE => NONE
          | SOME r =>
              let
                fun scan [] = NONE
                  | scan ((nbr, eid) :: rest) =
                      if not (DynArray.sub (usedEdge, eid)) then SOME (nbr, eid)
                      else scan rest
              in scan (!r) end

        fun walkFrom (startV : int) : Geom3d.point3 vector =
          let
            fun step (cur, acc) =
              case nextUnused cur of
                NONE =>
                  let val pts = List.rev (fptOf (vt, cur) :: acc)
                  in Vector.fromList pts end
              | SOME (nxt, eid) =>
                  (DynArray.update (usedEdge, eid, true);
                   step (nxt, fptOf (vt, cur) :: acc))
          in
            step (startV, [])
          end

        val chains = ref ([] : Geom3d.point3 vector list)
        val nV = DynArray.length vertsDyn
        (* 1. Open chains starting at odd-degree vertices *)
        fun passOdd i =
          if i >= nV then ()
          else
            let val v = DynArray.sub (vertsDyn, i)
            in
              if deg v mod 2 = 1 then
                (while deg v > 0 do chains := walkFrom v :: !chains;
                 passOdd (i + 1))
              else passOdd (i + 1)
            end
        val () = passOdd 0
        (* 2. Remaining closed loops *)
        fun passLoops i =
          if i >= nV then ()
          else
            let val v = DynArray.sub (vertsDyn, i)
            in
              while deg v > 0 do chains := walkFrom v :: !chains;
              passLoops (i + 1)
            end
        val () = passLoops 0
      in
        List.rev (!chains)
      end

  (* ---- Exact Rational Ray-Parity and Coplanar Patch Classifier ---- *)

  datatype patch_class =
      ClassOut
    | ClassIn
    | ClassSame
    | ClassOpp

  val rayDirs : rpt list = [
    (rOne, rZero, rZero),
    (rOne, Rational.make (IntInf.fromInt 1, IntInf.fromInt 17), Rational.make (IntInf.fromInt 1, IntInf.fromInt 31)),
    (rOne, Rational.make (IntInf.fromInt ~1, IntInf.fromInt 23), Rational.make (IntInf.fromInt 1, IntInf.fromInt 37)),
    (rOne, Rational.make (IntInf.fromInt 1, IntInf.fromInt 41), Rational.make (IntInf.fromInt ~1, IntInf.fromInt 43)),
    (Rational.make (IntInf.fromInt 1, IntInf.fromInt 13), rOne, Rational.make (IntInf.fromInt 1, IntInf.fromInt 29)),
    (Rational.make (IntInf.fromInt 1, IntInf.fromInt 19), Rational.make (IntInf.fromInt 1, IntInf.fromInt 31), rOne),
    (Rational.make (IntInf.fromInt ~1, IntInf.fromInt 47), Rational.make (IntInf.fromInt 1, IntInf.fromInt 53), Rational.make (IntInf.fromInt 1, IntInf.fromInt 59))
  ]

  fun safeBoxPad (diag : real, b : Geom3d.box3) : Geom3d.box3 =
    let
      val maxAbs =
        Real.max (Real.max (Real.abs (#minX b), Real.abs (#maxX b)),
        Real.max (Real.max (Real.abs (#minY b), Real.abs (#maxY b)),
                  Real.max (Real.abs (#minZ b), Real.abs (#maxZ b))))
      val p = Real.max (1.0e~7 * diag, 64.0 * 2.220446049250313e~16 * maxAbs)
      val pad = if Real.isFinite p andalso p > 0.0 then p else 0.0
      fun subLo v = let val r = v - pad in if Real.isFinite r then r else v end
      fun addHi v = let val r = v + pad in if Real.isFinite r then r else v end
    in {
      minX = subLo (#minX b), minY = subLo (#minY b), minZ = subLo (#minZ b),
      maxX = addHi (#maxX b), maxY = addHi (#maxY b), maxZ = addHi (#maxZ b)
    } end

  fun buildTriOctree (limits : MeshLimits.limits, vt : vtab, tris : (int * int * int) vector)
      : Geom3dSpatial.octree * real =
    let
      val n = Vector.length tris
      val maxD = Int.max (1, Int.min (12, #maxOctreeDepth limits))
    in
      if n = 0 then
        (Geom3dSpatial.buildOctree {maxDepth = maxD, maxLeafItems = 8} (Vector.fromList []), 0.0)
      else
        let
          val rawBoxes = Vector.tabulate (n, fn ti =>
            let
              val (b0, b1, b2) = Vector.sub (tris, ti)
              val f0 = fptOf (vt, b0) val f1 = fptOf (vt, b1) val f2 = fptOf (vt, b2)
            in {
              minX = Real.min (#x f0, Real.min (#x f1, #x f2)),
              minY = Real.min (#y f0, Real.min (#y f1, #y f2)),
              minZ = Real.min (#z f0, Real.min (#z f1, #z f2)),
              maxX = Real.max (#x f0, Real.max (#x f1, #x f2)),
              maxY = Real.max (#y f0, Real.max (#y f1, #y f2)),
              maxZ = Real.max (#z f0, Real.max (#z f1, #z f2))
            } end)
          val b0 = Vector.sub (rawBoxes, 0)
          val minX = ref (#minX b0) val maxX = ref (#maxX b0)
          val minY = ref (#minY b0) val maxY = ref (#maxY b0)
          val minZ = ref (#minZ b0) val maxZ = ref (#maxZ b0)
          val () = Vector.app (fn b =>
            (if #minX b < !minX then minX := #minX b else ();
             if #maxX b > !maxX then maxX := #maxX b else ();
             if #minY b < !minY then minY := #minY b else ();
             if #maxY b > !maxY then maxY := #maxY b else ();
             if #minZ b < !minZ then minZ := #minZ b else ();
             if #maxZ b > !maxZ then maxZ := #maxZ b else ())) rawBoxes
          val diag = safeDiag3 (!maxX - !minX, !maxY - !minY, !maxZ - !minZ)
          val items = Vector.tabulate (n, fn ti =>
            (ti, safeBoxPad (diag, Vector.sub (rawBoxes, ti))))
        in
          (Geom3dSpatial.buildOctree {maxDepth = maxD, maxLeafItems = 8} items, diag)
        end
    end

  fun pointOnTri3dExact (p : rpt, p0 : rpt, p1 : rpt, p2 : rpt) : bool =
    let
      val n = rcross3 (rsub3 (p1, p0), rsub3 (p2, p0))
    in
      if not (Rational.isZero (rdot3 (rsub3 (p, p0), n))) then false
      else
        let
          val frame = makeProjFrame (p0, p1, p2)
          val q = projectTo2d frame p
          val q0 = projectTo2d frame p0
          val q1 = projectTo2d frame p1
          val q2 = projectTo2d frame p2
        in
          Rational.sign (rorient2d (q0, q1, q)) >= 0
          andalso Rational.sign (rorient2d (q1, q2, q)) >= 0
          andalso Rational.sign (rorient2d (q2, q0, q)) >= 0
        end
    end

  fun classifyTriangleExact (vt : vtab,
                             tVerts as (a0, a1, a2) : int * int * int,
                             otherTris : (int * int * int) vector,
                             otherBvh : MeshBvh.t,
                             otherOctree : Geom3dSpatial.octree,
                             otherDiag : real,
                             otherTriMap : (int * int * int) IntTripleTable.table) : patch_class =
    let
      val sk = sortTriple tVerts
    in
      case IntTripleTable.find (otherTriMap, sk) of
        SOME ob =>
          if samePermutationOrientation (tVerts, ob) then ClassSame
          else ClassOpp
      | NONE =>
          let
            val p0 = rptOf (vt, a0)
            val p1 = rptOf (vt, a1)
            val p2 = rptOf (vt, a2)
            val third = Rational.make (IntInf.fromInt 1, IntInf.fromInt 3)
            val centroid = rscale3 (third, radd3 (p0, radd3 (p1, p2)))
            val cReal = toRealPt centroid
            val outsideRoot =
              case Geom3dSpatial.octreeBounds otherOctree of
                NONE => true
              | SOME b =>
                  #x cReal < #minX b orelse #x cReal > #maxX b orelse
                  #y cReal < #minY b orelse #y cReal > #maxY b orelse
                  #z cReal < #minZ b orelse #z cReal > #maxZ b
          in
            if outsideRoot then ClassOut
            else
              let
                val nA = rcross3 (rsub3 (p1, p0), rsub3 (p2, p0))
                (* Check if centroid lies on any triangle of otherTris (scale-aware coplanar fallback) *)
                val cMax = Real.max (Real.abs (#x cReal), Real.max (Real.abs (#y cReal), Real.abs (#z cReal)))
                val nearEps0 = Real.max (1.0e~9 * otherDiag, 64.0 * 2.220446049250313e~16 * cMax)
                val nearEps = if Real.isFinite nearEps0 andalso nearEps0 > 0.0 then nearEps0 else 1.0e~300
                val nearBox = {
                  minX = #x cReal - nearEps, minY = #y cReal - nearEps, minZ = #z cReal - nearEps,
                  maxX = #x cReal + nearEps, maxY = #y cReal + nearEps, maxZ = #z cReal + nearEps
                }
                val candCoplanar = MeshBvh.queryBox (otherBvh, nearBox)
                fun findCoplanar [] = NONE
                  | findCoplanar (ti :: rest) =
                      let
                        val (b0, b1, b2) = Vector.sub (otherTris, ti)
                        val qb0 = rptOf (vt, b0) val qb1 = rptOf (vt, b1) val qb2 = rptOf (vt, b2)
                      in
                        if pointOnTri3dExact (centroid, qb0, qb1, qb2) then
                          let val nB = rcross3 (rsub3 (qb1, qb0), rsub3 (qb2, qb0))
                          in
                            if Rational.sign (rdot3 (nA, nB)) >= 0 then SOME ClassSame
                            else SOME ClassOpp
                          end
                        else findCoplanar rest
                      end
              in
                case findCoplanar candCoplanar of
                  SOME c => c
                | NONE =>
                    let
                      fun tryDir (d : rpt) : int option =
                        let
                          val dReal : Geom3d.vec3 = Geom3d.normalize3 {
                            dx = Rational.toReal (#1 d),
                            dy = Rational.toReal (#2 d),
                            dz = Rational.toReal (#3 d)
                          }
                          val cands = Geom3dSpatial.octreeQueryRay (otherOctree, cReal, dReal, Real.posInf)
                          fun scan ([], hits) = SOME hits
                            | scan (ti :: rest, hits) =
                                let
                                  val (b0, b1, b2) = Vector.sub (otherTris, ti)
                                  val va = rsub3 (rptOf (vt, b0), centroid)
                                  val vb = rsub3 (rptOf (vt, b1), centroid)
                                  val vc = rsub3 (rptOf (vt, b2), centroid)
                                  val u = Rational.sign (rdot3 (d, rcross3 (vb, vc)))
                                  val v = Rational.sign (rdot3 (d, rcross3 (vc, va)))
                                  val w = Rational.sign (rdot3 (d, rcross3 (va, vb)))
                                in
                                  if (u > 0 andalso v > 0 andalso w > 0) orelse
                                     (u < 0 andalso v < 0 andalso w < 0) then
                                    let
                                      val n = rcross3 (rsub3 (vb, va), rsub3 (vc, va))
                                      val num = Rational.sign (rdot3 (va, n))
                                      val den = Rational.sign (rdot3 (d, n))
                                    in
                                      if den = 0 then NONE
                                      else if num * den > 0 then scan (rest, hits + 1)
                                      else scan (rest, hits)
                                    end
                                  else if (u >= 0 andalso v >= 0 andalso w >= 0) orelse
                                          (u <= 0 andalso v <= 0 andalso w <= 0) then
                                    (* Ray hits an edge or vertex of triangle: try another direction *)
                                    NONE
                                  else scan (rest, hits)
                                end
                        in
                          scan (cands, 0)
                        end

                      fun tryDirs [] =
                            if MeshBvh.pointInMesh (otherBvh, cReal) then ClassIn else ClassOut
                        | tryDirs (d :: rest) =
                            case tryDir d of
                              SOME hits => if hits mod 2 = 1 then ClassIn else ClassOut
                            | NONE => tryDirs rest
                    in
                      tryDirs rayDirs
                    end
              end
          end
    end

  (* ---- Patch Decomposition & Boolean Assembly ---- *)

  fun corefinePair (limits : MeshLimits.limits, a : Mesh.t, b : Mesh.t)
      : vtab * (int * int * int) vector * (int * int * int) vector * (int * int) list =
    let
      val vt = newVtab (Mesh.vertexCount a + Mesh.vertexCount b + 64)
      val trisA = prepareTris (vt, a)
      val trisB = prepareTris (vt, b)
      val nA = Vector.length trisA
      val nB = Vector.length trisB
    in
      if nA = 0 orelse nB = 0 then (vt, trisA, trisB, [])
      else
        let
          val bvhA = buildBvhFromVtabTris (limits, vt, trisA)
          val bvhB = buildBvhFromVtabTris (limits, vt, trisB)
          val pairs = MeshBvh.intersectBvh {bvhA = bvhA, bvhB = bvhB, bToA = Geom3d.identity4}

          val st : corefine_state = {
            vt = vt,
            edgeSplits = IntPairTable.new (Int.max (32, List.length pairs * 4)),
            consA = Array.tabulate (nA, fn _ => {pts = ref [], segs = ref []}),
            consB = Array.tabulate (nB, fn _ => {pts = ref [], segs = ref []}),
            interSegs = ref []
          }

          val () = List.app (fn (tA, tB) =>
            intersectTriPair (st, tA, Vector.sub (trisA, tA), tB, Vector.sub (trisB, tB))) pairs

          val outA = DynArray.new (nA + List.length pairs * 2, (0, 0, 0))
          fun retriA i =
            if i >= nA then ()
            else
              let
                val (v0, v1, v2) = Vector.sub (trisA, i)
                val c = Array.sub (#consA st, i)
                val subTris = retriangulateTriangle (vt, #edgeSplits st, v0, v1, v2, !(#pts c), !(#segs c))
              in
                List.app (fn t => DynArray.push (outA, t)) subTris;
                MeshLimits.checkTriangles (limits, DynArray.length outA);
                retriA (i + 1)
              end
          val () = retriA 0

          val outB = DynArray.new (nB + List.length pairs * 2, (0, 0, 0))
          fun retriB i =
            if i >= nB then ()
            else
              let
                val (v0, v1, v2) = Vector.sub (trisB, i)
                val c = Array.sub (#consB st, i)
                val subTris = retriangulateTriangle (vt, #edgeSplits st, v0, v1, v2, !(#pts c), !(#segs c))
              in
                List.app (fn t => DynArray.push (outB, t)) subTris;
                MeshLimits.checkTriangles (limits, DynArray.length outB);
                retriB (i + 1)
              end
          val () = retriB 0
          val () = MeshLimits.checkVertices (limits, DynArray.length (#rpts vt))
        in
          (vt, DynArray.toVector outA, DynArray.toVector outB, !(#interSegs st))
        end
    end

  fun buildEdgeSet (tris : (int * int * int) vector) : unit IntPairTable.table =
    let
      val n = Vector.length tris
      val tbl : unit IntPairTable.table = IntPairTable.new (Int.max (16, 3 * n))
      fun addE (u, v) = IntPairTable.insert (tbl, edgeKey (u, v), ())
      fun loop i =
        if i >= n then tbl
        else
          let val (a, b, c) = Vector.sub (tris, i)
          in addE (a, b); addE (b, c); addE (c, a); loop (i + 1) end
    in
      loop 0
    end

  fun buildTriTripleMap (tris : (int * int * int) vector) : (int * int * int) IntTripleTable.table =
    let
      val n = Vector.length tris
      val tbl : (int * int * int) IntTripleTable.table = IntTripleTable.new (Int.max (16, n))
      fun loop i =
        if i >= n then tbl
        else
          let val t as (a, b, c) = Vector.sub (tris, i)
          in IntTripleTable.insert (tbl, sortTriple (a, b, c), t); loop (i + 1) end
    in
      loop 0
    end

  fun classifyPatches (limits : MeshLimits.limits,
                       vt : vtab,
                       tris : (int * int * int) vector,
                       otherTris : (int * int * int) vector,
                       otherBvh : MeshBvh.t,
                       otherEdges : unit IntPairTable.table,
                       otherTriMap : (int * int * int) IntTripleTable.table) : patch_class array =
    let
      val n = Vector.length tris
      val classes = Array.array (n, ClassOut)
    in
      if n = 0 then classes
      else
        let
          val (otherOctree, otherDiag) = buildTriOctree (limits, vt, otherTris)

          (* Build undirected edge -> incident triangle list *)
          val edgeToTris : int list ref IntPairTable.table = IntPairTable.new (Int.max (16, 3 * n))
          fun addInc (u, v, tid) =
            let val k = edgeKey (u, v)
            in
              case IntPairTable.find (edgeToTris, k) of
                NONE => IntPairTable.insert (edgeToTris, k, ref [tid])
              | SOME r => r := tid :: !r
            end
          fun buildAdj i =
            if i >= n then ()
            else
              let val (a, b, c) = Vector.sub (tris, i)
              in addInc (a, b, i); addInc (b, c, i); addInc (c, a, i); buildAdj (i + 1) end
          val () = buildAdj 0

          (* Coplanar triangles matched directly in otherTriMap are classified individually *)
          val isCoplanarExact = Array.tabulate (n, fn i =>
            IntTripleTable.member (otherTriMap, sortTriple (Vector.sub (tris, i))))

          val visited = Array.array (n, false)

          fun triAreaApprox tid =
            let val (a, b, c) = Vector.sub (tris, tid)
            in Geom3d.triangleArea3 (fptOf (vt, a), fptOf (vt, b), fptOf (vt, c)) end

          fun flood i =
            if i >= n then ()
            else if Array.sub (visited, i) then flood (i + 1)
            else if Array.sub (isCoplanarExact, i) then
              (Array.update (visited, i, true);
               Array.update (classes, i,
                 classifyTriangleExact (vt, Vector.sub (tris, i), otherTris, otherBvh, otherOctree, otherDiag, otherTriMap));
               flood (i + 1))
            else
              let
                val q : int Queue.t ref = ref (Queue.enqueue (Queue.empty, i))
                val patch = ref ([] : int list)
                val () = Array.update (visited, i, true)
                fun drain () =
                  case Queue.dequeue (!q) of
                    NONE => ()
                  | SOME (cur, qRest) =>
                      (q := qRest;
                       patch := cur :: !patch;
                       let
                         val (a, b, c) = Vector.sub (tris, cur)
                         fun tryNbr (u, v) =
                           let val k = edgeKey (u, v)
                           in
                             if IntPairTable.member (otherEdges, k) then ()
                             else
                               case IntPairTable.find (edgeToTris, k) of
                                 NONE => ()
                               | SOME r =>
                                   if List.length (!r) <> 2 then ()
                                   else
                                     List.app (fn nb =>
                                       if not (Array.sub (visited, nb)) andalso not (Array.sub (isCoplanarExact, nb)) then
                                         (Array.update (visited, nb, true); q := Queue.enqueue (!q, nb))
                                       else ()) (!r)
                           end
                       in
                         tryNbr (a, b); tryNbr (b, c); tryNbr (c, a)
                       end;
                       drain ())
                val () = drain ()
                (* Pick largest triangle in patch for maximally stable interior point *)
                val rep =
                  case !patch of
                    [] => i
                  | t0 :: rest =>
                      #1 (List.foldl (fn (t, (bt, ba)) =>
                        let val ar = triAreaApprox t
                        in if ar > ba then (t, ar) else (bt, ba) end) (t0, triAreaApprox t0) rest)
                val cls = classifyTriangleExact (vt, Vector.sub (tris, rep), otherTris, otherBvh, otherOctree, otherDiag, otherTriMap)
              in
                List.app (fn tid => Array.update (classes, tid, cls)) (!patch);
                flood (i + 1)
              end
          val () = flood 0
        in
          classes
        end
    end

  fun booleanExact (opKind : bool_op, limits : MeshLimits.limits, a : Mesh.t, b : Mesh.t) : Mesh.t =
    let
      val (vt, trisA, trisB, _) = corefinePair (limits, a, b)
      val nA = Vector.length trisA
      val nB = Vector.length trisB
    in
      if nA = 0 andalso nB = 0 then Mesh.empty
      else if nA = 0 then
        (case opKind of
           Union => buildMeshFromVtabTris (vt, trisB)
         | Intersection => Mesh.empty
         | Difference => Mesh.empty
         | Xor => buildMeshFromVtabTris (vt, trisB))
      else if nB = 0 then
        (case opKind of
           Union => buildMeshFromVtabTris (vt, trisA)
         | Intersection => Mesh.empty
         | Difference => buildMeshFromVtabTris (vt, trisA)
         | Xor => buildMeshFromVtabTris (vt, trisA))
      else
        let
          val bvhA = buildBvhFromVtabTris (limits, vt, trisA)
          val bvhB = buildBvhFromVtabTris (limits, vt, trisB)
          val edgesA = buildEdgeSet trisA
          val edgesB = buildEdgeSet trisB
          val mapA = buildTriTripleMap trisA
          val mapB = buildTriTripleMap trisB

          val clsA = classifyPatches (limits, vt, trisA, trisB, bvhB, edgesB, mapB)
          val clsB = classifyPatches (limits, vt, trisB, trisA, bvhA, edgesA, mapA)

          val out = DynArray.new (nA + nB, (0, 0, 0))
          fun flip (u, v, w) = (u, w, v)

          fun emitA i =
            if i >= nA then ()
            else
              let
                val t = Vector.sub (trisA, i)
                val c = Array.sub (clsA, i)
              in
                (case (opKind, c) of
                   (Union, ClassOut) => DynArray.push (out, t)
                 | (Union, ClassSame) => DynArray.push (out, t)
                 | (Intersection, ClassIn) => DynArray.push (out, t)
                 | (Intersection, ClassSame) => DynArray.push (out, t)
                 | (Difference, ClassOut) => DynArray.push (out, t)
                 | (Difference, ClassOpp) => DynArray.push (out, t)
                 | (Xor, ClassOut) => DynArray.push (out, t)
                 | (Xor, ClassIn) => DynArray.push (out, flip t)
                 | _ => ());
                emitA (i + 1)
              end

          fun emitB i =
            if i >= nB then ()
            else
              let
                val t = Vector.sub (trisB, i)
                val c = Array.sub (clsB, i)
              in
                (case (opKind, c) of
                   (Union, ClassOut) => DynArray.push (out, t)
                 | (Intersection, ClassIn) => DynArray.push (out, t)
                 | (Difference, ClassIn) => DynArray.push (out, flip t)
                 | (Xor, ClassOut) => DynArray.push (out, t)
                 | (Xor, ClassIn) => DynArray.push (out, flip t)
                 | _ => ());
                emitB (i + 1)
              end

          val () = (emitA 0; emitB 0)
        in
          buildMeshFromVtabTris (vt, DynArray.toVector out)
        end
    end

  (* ---- VoxelSdf CSG backend ---- *)

  fun booleanVoxelSdf (opKind : bool_op, resolution : int, dualContour : bool,
                       limits : MeshLimits.limits, a : Mesh.t, b : Mesh.t) : Mesh.t =
    let
      val () =
        if resolution < 2 then
          MeshError.fail (MeshError.Degenerate, "CSG_BAD_RESOLUTION",
            "VoxelSdf resolution must be >= 2")
        else ()
      val () = MeshLimits.checkVoxelCells (limits, resolution, resolution, resolution)
      val emptyA = Mesh.isEmpty a
      val emptyB = Mesh.isEmpty b
    in
      if emptyA andalso emptyB then Mesh.empty
      else if emptyA then
        (case opKind of
           Union => b
         | Intersection => Mesh.empty
         | Difference => Mesh.empty
         | Xor => b)
      else if emptyB then
        (case opKind of
           Union => a
         | Intersection => Mesh.empty
         | Difference => a
         | Xor => a)
      else
        let
          val ub =
            case Geom3d.unionBox3 (Mesh.bounds a, Mesh.bounds b) of
              Geom3d.Box3 bx => bx
            | Geom3d.EmptyBox3 => {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0}
          val span = Real.max (#maxX ub - #minX ub,
                     Real.max (#maxY ub - #minY ub, #maxZ ub - #minZ ub))
          val pad = if span > 0.0 andalso Real.isFinite span then
                      2.0 * span / Real.fromInt (resolution - 1)
                    else 1.0e~3
          val box = Geom3d.padBox3 pad ub
          val bvhA = MeshBvh.buildWithLimits limits MeshBvh.defaultMode a
          val bvhB = MeshBvh.buildWithLimits limits MeshBvh.defaultMode b
          val gA = MeshImplicit.meshToSdf {limits = limits, resolution = resolution, padding = 0.0, bounds = SOME box} bvhA
          val gB = MeshImplicit.meshToSdf {limits = limits, resolution = resolution, padding = 0.0, bounds = SOME box} bvhB
          val valsA = #values gA
          val valsB = #values gB
          val n = RealVector.length valsA
          val combined = RealVector.tabulate (n, fn i =>
            let
              val da = RealVector.sub (valsA, i)
              val db = RealVector.sub (valsB, i)
            in
              case opKind of
                Union => Real.min (da, db)
              | Intersection => Real.max (da, db)
              | Difference => Real.max (da, ~db)
              | Xor => Real.min (Real.max (da, ~db), Real.max (~da, db))
            end)
          val grid : MeshImplicit.sdf_grid = {
            bounds = box,
            nx = #nx gA,
            ny = #ny gA,
            nz = #nz gA,
            values = combined
          }
        in
          if dualContour then
            MeshImplicit.dualContouringGrid {isoLevel = 0.0, svdThreshold = 0.1} grid
          else
            MeshImplicit.marchingCubes {isoLevel = 0.0} grid
        end
    end

  (* ---- Public boolean, corefine, and evaluate ---- *)

  fun boolean {operation, mode, limits} (a, b) =
    let
      val () = checkCsgLimits (limits, Mesh.triangleCount a, Mesh.triangleCount b)
    in
      case mode of
        ExactCorefine => booleanExact (operation, limits, a, b)
      | VoxelSdf {resolution, dualContour} =>
          booleanVoxelSdf (operation, resolution, dualContour, limits, a, b)
    end

  fun union (a, b) =
    boolean {operation = Union, mode = ExactCorefine, limits = MeshLimits.default} (a, b)

  fun intersect (a, b) =
    boolean {operation = Intersection, mode = ExactCorefine, limits = MeshLimits.default} (a, b)

  fun difference (a, b) =
    boolean {operation = Difference, mode = ExactCorefine, limits = MeshLimits.default} (a, b)

  fun xor (a, b) =
    boolean {operation = Xor, mode = ExactCorefine, limits = MeshLimits.default} (a, b)

  fun corefine (limits : MeshLimits.limits) (a : Mesh.t, b : Mesh.t) : corefine_result =
    let
      val () = checkCsgLimits (limits, Mesh.triangleCount a, Mesh.triangleCount b)
      val (vt, trisA, trisB, segs) = corefinePair (limits, a, b)
      val (mA, mB) =
        case snapAndRepairTrisList (vt, [trisA, trisB]) of
          [x, y] => (x, y)
        | _ => (Mesh.empty, Mesh.empty)
    in {
      meshA = mA,
      meshB = mB,
      intersectionPolylines = extractPolylines (vt, segs)
    } end

  fun evaluate {mode, limits} expr =
    let
      val () = MeshLimits.validate limits
      fun evalAt (depth : int, e : csg_expr) : Mesh.t =
        let
          val () = MeshLimits.checkSceneDepth (limits, depth)
        in
          case e of
            CsgMesh m =>
              (MeshLimits.checkTriangles (limits, Mesh.triangleCount m); m)
          | CsgTransform (xform, sub) =>
              Mesh.transform (xform, evalAt (depth + 1, sub))
          | CsgOp (_, []) => Mesh.empty
          | CsgOp (_, [sub]) => evalAt (depth + 1, sub)
          | CsgOp (opKind, e0 :: es) =>
              let val init = evalAt (depth + 1, e0)
              in
                List.foldl (fn (child, acc) =>
                  boolean {operation = opKind, mode = mode, limits = limits}
                    (acc, evalAt (depth + 1, child))) init es
              end
        end
    in
      evalAt (0, expr)
    end

  (* ---- Watertight plane slicing and clipping ---- *)

  fun validatePlane ({normal, d} : Geom3d.plane3) : Geom3d.plane3 * rpt * Rational.t =
    let
      val nx = #dx normal val ny = #dy normal val nz = #dz normal
      val m = Real.max (Real.abs nx, Real.max (Real.abs ny, Real.abs nz))
    in
      if not (Real.isFinite nx andalso Real.isFinite ny andalso Real.isFinite nz
              andalso Real.isFinite d)
         orelse not (Real.isFinite m) orelse m <= 0.0 then
        MeshError.fail (MeshError.Degenerate, "CSG_INVALID_PLANE",
          "plane normal must be finite and non-zero, and d must be finite")
      else
        let
          val sx = nx / m val sy = ny / m val sz = nz / m
          val sLen = Math.sqrt (sx * sx + sy * sy + sz * sz)
          val n = {dx = sx / sLen, dy = sy / sLen, dz = sz / sLen}
          val dNorm = (d / m) / sLen
          val () =
            if Real.isFinite (#dx n) andalso Real.isFinite (#dy n)
               andalso Real.isFinite (#dz n) andalso Real.isFinite dNorm then ()
            else
              MeshError.fail (MeshError.Degenerate, "CSG_INVALID_PLANE",
                "plane normalization produced non-finite coefficients")
          val rn = fromRealPt {x = #dx n, y = #dy n, z = #dz n}
          val rd =
            case Rational.fromRealExact dNorm of
              SOME r => r
            | NONE => MeshError.fail (MeshError.Degenerate, "CSG_INVALID_PLANE",
                        "plane offset d is non-finite")
        in
          ({normal = n, d = dNorm}, rn, rd)
        end
    end

  fun makePlaneBasis (n : Geom3d.vec3) : Geom3d.vec3 * Geom3d.vec3 =
    let
      val ax = Real.abs (#dx n)
      val ay = Real.abs (#dy n)
      val az = Real.abs (#dz n)
      val up =
        if ax <= ay andalso ax <= az then Geom3d.unitX
        else if ay <= az then Geom3d.unitY
        else Geom3d.unitZ
      val u = Geom3d.normalize3 (Geom3d.cross3 (up, n))
      val v = Geom3d.normalize3 (Geom3d.cross3 (n, u))
    in
      (u, v)
    end

  fun ringSignedArea2d (ring : Geom2d.point vector) : real =
    let
      val n = Vector.length ring
      fun loop (i, acc) =
        if i >= n then 0.5 * acc
        else
          let
            val p0 = Vector.sub (ring, i)
            val p1 = Vector.sub (ring, (i + 1) mod n)
          in
            loop (i + 1, acc + (#x p0 * #y p1 - #x p1 * #y p0))
          end
    in
      loop (0, 0.0)
    end

  fun splitByPlaneImpl (plane : Geom3d.plane3, cap : bool, m : Mesh.t) : slice_result =
    let
      val (normPlane, rNorm, rD) = validatePlane plane
    in
      if Mesh.triangleCount m = 0 then
        {front = Mesh.empty, back = Mesh.empty, sectionContours = []}
      else
        let
          val vt = newVtab (Mesh.vertexCount m + 64)
          val tris = prepareTris (vt, m)
          val nT = Vector.length tris

          val sdCache : Rational.t IntTable.table = IntTable.new (Int.max (32, Mesh.vertexCount m))
          fun planeDist vid =
            case IntTable.find (sdCache, vid) of
              SOME d => d
            | NONE =>
                let val d = Rational.+ (rdot3 (rptOf (vt, vid), rNorm), rD)
                in IntTable.insert (sdCache, vid, d); d end

          val edgeCrossMap : int IntPairTable.table = IntPairTable.new (Int.max (32, nT))
          fun crossEdge (u, v) =
            let val k = edgeKey (u, v)
            in
              case IntPairTable.find (edgeCrossMap, k) of
                SOME w => w
              | NONE =>
                  let
                    val du = planeDist u
                    val dv = planeDist v
                    val t = Rational./ (du, Rational.- (du, dv))
                    val q = rlerp3 (rptOf (vt, u), rptOf (vt, v), t)
                    val w = internVtab (vt, q)
                  in
                    IntTable.insert (sdCache, w, rZero);
                    IntPairTable.insert (edgeCrossMap, k, w);
                    w
                  end
            end

          val frontTris = DynArray.new (nT, (0, 0, 0))
          val backTris = DynArray.new (nT, (0, 0, 0))
          val sliceSegs = ref ([] : (int * int) list)

          fun addSliceSeg (u, v) =
            if u <> v then sliceSegs := edgeKey (u, v) :: !sliceSegs else ()

          fun splitOne i =
            if i >= nT then ()
            else
              let
                val (v0, v1, v2) = Vector.sub (tris, i)
                val s0 = Rational.sign (planeDist v0)
                val s1 = Rational.sign (planeDist v1)
                val s2 = Rational.sign (planeDist v2)
              in
                if s0 = 0 andalso s1 = 0 andalso s2 = 0 then
                  let
                    val nt = rcross3 (rsub3 (rptOf (vt, v1), rptOf (vt, v0)),
                                      rsub3 (rptOf (vt, v2), rptOf (vt, v0)))
                  in
                    if Rational.sign (rdot3 (nt, rNorm)) <= 0 then
                      DynArray.push (frontTris, (v0, v1, v2))
                    else
                      DynArray.push (backTris, (v0, v1, v2))
                  end
                else if s0 >= 0 andalso s1 >= 0 andalso s2 >= 0 then
                  (DynArray.push (frontTris, (v0, v1, v2));
                   if s0 = 0 andalso s1 = 0 then addSliceSeg (v0, v1)
                   else if s1 = 0 andalso s2 = 0 then addSliceSeg (v1, v2)
                   else if s2 = 0 andalso s0 = 0 then addSliceSeg (v2, v0)
                   else ())
                else if s0 <= 0 andalso s1 <= 0 andalso s2 <= 0 then
                  (DynArray.push (backTris, (v0, v1, v2));
                   if s0 = 0 andalso s1 = 0 then addSliceSeg (v0, v1)
                   else if s1 = 0 andalso s2 = 0 then addSliceSeg (v1, v2)
                   else if s2 = 0 andalso s0 = 0 then addSliceSeg (v2, v0)
                   else ())
                else if s0 = 0 andalso s1 * s2 < 0 then
                  let val q = crossEdge (v1, v2)
                  in
                    addSliceSeg (v0, q);
                    if s1 > 0 then
                      (DynArray.push (frontTris, (v0, v1, q));
                       DynArray.push (backTris, (v0, q, v2)))
                    else
                      (DynArray.push (backTris, (v0, v1, q));
                       DynArray.push (frontTris, (v0, q, v2)))
                  end
                else if s1 = 0 andalso s0 * s2 < 0 then
                  let val q = crossEdge (v2, v0)
                  in
                    addSliceSeg (v1, q);
                    if s2 > 0 then
                      (DynArray.push (frontTris, (v1, v2, q));
                       DynArray.push (backTris, (v1, q, v0)))
                    else
                      (DynArray.push (backTris, (v1, v2, q));
                       DynArray.push (frontTris, (v1, q, v0)))
                  end
                else if s2 = 0 andalso s0 * s1 < 0 then
                  let val q = crossEdge (v0, v1)
                  in
                    addSliceSeg (v2, q);
                    if s0 > 0 then
                      (DynArray.push (frontTris, (v2, v0, q));
                       DynArray.push (backTris, (v2, q, v1)))
                    else
                      (DynArray.push (backTris, (v2, v0, q));
                       DynArray.push (frontTris, (v2, q, v1)))
                  end
                else
                  (* Strictly straddling: rotate so lone vertex is first *)
                  let
                    val (va, vb, vc, sa) =
                      if s0 * s1 < 0 andalso s0 * s2 < 0 then (v0, v1, v2, s0)
                      else if s1 * s0 < 0 andalso s1 * s2 < 0 then (v1, v2, v0, s1)
                      else (v2, v0, v1, s2)
                    val q1 = crossEdge (va, vb)
                    val q2 = crossEdge (va, vc)
                  in
                    addSliceSeg (q1, q2);
                    if sa > 0 then
                      (DynArray.push (frontTris, (va, q1, q2));
                       DynArray.push (backTris, (q1, vb, vc));
                       DynArray.push (backTris, (q1, vc, q2)))
                    else
                      (DynArray.push (backTris, (va, q1, q2));
                       DynArray.push (frontTris, (q1, vb, vc));
                       DynArray.push (frontTris, (q1, vc, q2)))
                  end;
                splitOne (i + 1)
              end
          val () = splitOne 0

          fun capHalfSpace (triArr : (int * int * int) DynArray.t, capNormal : Geom3d.vec3) : unit =
            if not cap orelse DynArray.length triArr = 0 then ()
            else
              let
                val n = DynArray.length triArr
                val dirSet : int ref IntPairTable.table = IntPairTable.new (Int.max (16, 3 * n))
                val dirList = DynArray.new (Int.max (16, 3 * n), (0, 0))
                fun addH (u, v) =
                  case IntPairTable.find (dirSet, (u, v)) of
                    NONE => (IntPairTable.insert (dirSet, (u, v), ref 1); DynArray.push (dirList, (u, v)))
                  | SOME r => r := !r + 1
                fun scanH i =
                  if i >= n then ()
                  else
                    let val (a, b, c) = DynArray.sub (triArr, i)
                    in addH (a, b); addH (b, c); addH (c, a); scanH (i + 1) end
                val () = scanH 0

                (* Boundary edges on the cut plane, reversed for outward cap winding *)
                val bndNext : int list ref IntTable.table = IntTable.new 64
                val bndStarts = DynArray.new (64, 0)
                val bndVertSet : unit IntTable.table = IntTable.new 64
                fun addCapEdge (u, v) =
                  (if not (IntTable.member (bndVertSet, u)) then
                     (IntTable.insert (bndVertSet, u, ()); DynArray.push (bndStarts, u))
                   else ();
                   case IntTable.find (bndNext, u) of
                     NONE => IntTable.insert (bndNext, u, ref [v])
                   | SOME r => r := v :: !r)

                val nDirs = DynArray.length dirList
                fun gatherBnd i =
                  if i >= nDirs then ()
                  else
                    let
                      val (u, v) = DynArray.sub (dirList, i)
                      val fwd = !(IntPairTable.lookup (dirSet, (u, v)))
                      val bwd = case IntPairTable.find (dirSet, (v, u)) of NONE => 0 | SOME r => !r
                    in
                      if fwd > bwd andalso Rational.isZero (planeDist u) andalso Rational.isZero (planeDist v) then
                        let fun rep k = if k <= 0 then () else (addCapEdge (v, u); rep (k - 1))
                        in rep (fwd - bwd) end
                      else ();
                      gatherBnd (i + 1)
                    end
                val () = gatherBnd 0

                val (uAxis, vAxis) = makePlaneBasis capNormal
                val origin = Geom3d.add3 (Geom3d.origin3, Geom3d.scale3 (~(#d normPlane), #normal normPlane))
                fun projPt vid : Geom2d.point =
                  let val d = Geom3d.diff3 (fptOf (vt, vid), origin)
                  in Geom2d.pt (Geom3d.dot3 (d, uAxis), Geom3d.dot3 (d, vAxis)) end

                (* Extract simple closed loops of vertex IDs, splitting figure-8 pinch vertices *)
                val loops = ref ([] : int list list)
                fun popNext u =
                  case IntTable.find (bndNext, u) of
                    NONE => NONE
                  | SOME r =>
                      case !r of
                        [] => NONE
                      | v :: rest => (r := rest; SOME v)
                fun emitLoop vs =
                  if List.length vs >= 3 then loops := vs :: !loops else ()
                fun traceLoops i =
                  if i >= DynArray.length bndStarts then ()
                  else
                    let val stV = DynArray.sub (bndStarts, i)
                    in
                      let
                        fun drain () =
                          case popNext stV of
                            NONE => ()
                          | SOME nxt =>
                              let
                                val onPath : unit IntTable.table = IntTable.new 32
                                val () = IntTable.insert (onPath, stV, ())
                                fun splitAtPinch (target, path) =
                                  let
                                    fun go ([], subAcc) = (subAcc, [])
                                      | go (x :: xs, subAcc) =
                                          if x = target then (x :: subAcc, x :: xs)
                                          else (ignore (IntTable.remove (onPath, x));
                                                go (xs, x :: subAcc))
                                  in
                                    go (path, [])
                                  end
                                fun walk (cur, path) =
                                  if cur = stV then
                                    emitLoop (List.rev path)
                                  else if IntTable.member (onPath, cur) then
                                    let
                                      val (subLoop, prefixFromCur) = splitAtPinch (cur, path)
                                    in
                                      emitLoop subLoop;
                                      case popNext cur of
                                        NONE => emitLoop (List.rev prefixFromCur)
                                      | SOME nx => walk (nx, prefixFromCur)
                                    end
                                  else
                                    (IntTable.insert (onPath, cur, ());
                                     case popNext cur of
                                       NONE => emitLoop (List.rev (cur :: path))
                                     | SOME nx => walk (nx, cur :: path))
                              in
                                walk (nxt, [stV]);
                                drain ()
                              end
                      in drain () end;
                      traceLoops (i + 1)
                    end
                val () = traceLoops 0
                (* Simplify collinear vertices in loops (recording exact splits so cap triangles match 1-to-1) *)
                val capEdgeSplits : int list ref IntPairTable.table = IntPairTable.new 32
                fun regCapSplit (u, v, w) =
                  let val k = edgeKey (u, v)
                  in
                    case IntPairTable.find (capEdgeSplits, k) of
                      NONE => IntPairTable.insert (capEdgeSplits, k, ref [w])
                    | SOME r => if List.exists (fn x => x = w) (!r) then () else r := w :: !r
                  end

                fun simplifyLoopCollinear (vs : int list) : int list =
                  let
                    fun pass (cur : int list) =
                      let
                        val vArr = Vector.fromList cur
                        val m = Vector.length vArr
                      in
                        if m < 3 then cur
                        else
                          let
                            fun findCollinearIdx i =
                              if i >= m then NONE
                              else
                                let
                                  val pPrev = Vector.sub (vArr, (i + m - 1) mod m)
                                  val pCur = Vector.sub (vArr, i)
                                  val pNext = Vector.sub (vArr, (i + 1) mod m)
                                  val rPrev = rptOf (vt, pPrev)
                                  val rCur = rptOf (vt, pCur)
                                  val rNext = rptOf (vt, pNext)
                                in
                                  if pPrev <> pNext andalso rOnSegment3d (rCur, rPrev, rNext) then
                                    SOME (i, pPrev, pCur, pNext)
                                  else findCollinearIdx (i + 1)
                                end
                          in
                            case findCollinearIdx 0 of
                              NONE => cur
                            | SOME (idx, pPrev, pCur, pNext) =>
                                (regCapSplit (pPrev, pNext, pCur);
                                 (* Transfer any splits previously on (pPrev,pCur) or (pCur,pNext) onto (pPrev,pNext) *)
                                 List.app (fn (a, b) =>
                                   case IntPairTable.find (capEdgeSplits, edgeKey (a, b)) of
                                     NONE => ()
                                   | SOME r => List.app (fn w => regCapSplit (pPrev, pNext, w)) (!r))
                                   [(pPrev, pCur), (pCur, pNext)];
                                 let
                                   val nextList =
                                     List.rev (List.foldl (fn ((j, v), acc) =>
                                       if j = idx then acc else v :: acc) []
                                       (ListPair.zip (List.tabulate (m, fn k => k), cur)))
                                 in
                                   pass nextList
                                 end)
                          end
                      end
                  in
                    pass vs
                  end

                fun splitCapTri (a : int, b : int, c : int) : (int * int * int) list =
                  let
                    fun splitsAlong (u, v) =
                      case IntPairTable.find (capEdgeSplits, edgeKey (u, v)) of
                        NONE => []
                      | SOME r =>
                          let
                            val pu = rptOf (vt, u)
                            val pv = rptOf (vt, v)
                            val keyed = List.map (fn w => (w, rSegParam3d (rptOf (vt, w), pu, pv))) (!r)
                            val valid = List.filter (fn (w, t) =>
                              w <> u andalso w <> v andalso Rational.> (t, rZero) andalso Rational.< (t, rOne)) keyed
                            val sorted = ListSort.sort (fn ((_, t1), (_, t2)) => Rational.compare (t1, t2)) valid
                          in
                            List.map #1 sorted
                          end
                    fun splitOneEdge ((tA, tB, tC), edgeIdx) : (int * int * int) list =
                      let
                        val (u, v, opp) =
                          case edgeIdx of
                            0 => (tA, tB, tC)
                          | 1 => (tB, tC, tA)
                          | _ => (tC, tA, tB)
                        val sp = splitsAlong (u, v)
                      in
                        if List.null sp then [(tA, tB, tC)]
                        else
                          let
                            fun chain (curU, [], acc) =
                                  let
                                    val lastTri =
                                      case edgeIdx of
                                        0 => (curU, v, opp)
                                      | 1 => (opp, curU, v)
                                      | _ => (v, opp, curU)
                                  in
                                    List.rev (lastTri :: acc)
                                  end
                              | chain (curU, w :: ws, acc) =
                                  let
                                    val tri =
                                      case edgeIdx of
                                        0 => (curU, w, opp)
                                      | 1 => (opp, curU, w)
                                      | _ => (w, opp, curU)
                                  in
                                    chain (w, ws, tri :: acc)
                                  end
                          in
                            chain (u, sp, [])
                          end
                      end
                    val s0 = splitOneEdge ((a, b, c), 0)
                    val s1 = List.concat (List.map (fn t => splitOneEdge (t, 1)) s0)
                    val s2 = List.concat (List.map (fn t => splitOneEdge (t, 2)) s1)
                  in
                    s2
                  end
              in
                case !loops of
                  [] => ()
                | rawLoops =>
                    let
                      val simpLoops = List.filter (fn vs => List.length vs >= 3)
                                        (List.map simplifyLoopCollinear rawLoops)
                      val loopRecs = Vector.fromList (List.map (fn vs =>
                        let
                          val pts2d = Vector.fromList (List.map projPt vs)
                          val area = ringSignedArea2d pts2d
                        in {vs = vs, pts2d = pts2d, area = area, absArea = Real.abs area} end) simpLoops)
                      val nL = Vector.length loopRecs
                      (* Sort by descending |area| so outer rings always precede holes *)
                      val order = VectorSort.sort (fn (i, j) =>
                        Real.compare (#absArea (Vector.sub (loopRecs, j)),
                                      #absArea (Vector.sub (loopRecs, i))))
                        (Vector.tabulate (nL, fn i => i))
                      val exts = Array.array (nL, false)
                      val parent = Array.array (nL, ~1)
                      val depth = Array.array (nL, 0)

                      fun loopInsidePoly (innerPts : Geom2d.point vector, outerPts : Geom2d.point vector) : bool =
                        let
                          val outerPoly = {exterior = outerPts, holes = Vector.fromList []}
                          val m = Vector.length innerPts
                          fun testVerts i =
                            if i >= m then NONE
                            else
                              case Geom2dMesh.pointInPolygonWithHoles (outerPoly, Vector.sub (innerPts, i)) of
                                Geom2dMesh.Inside => SOME true
                              | Geom2dMesh.Outside => SOME false
                              | Geom2dMesh.Boundary => testVerts (i + 1)
                          fun testMids i =
                            if i >= m then false
                            else
                              let
                                val p0 = Vector.sub (innerPts, i)
                                val p1 = Vector.sub (innerPts, (i + 1) mod m)
                                val mid = Geom2d.pt (0.5 * (#x p0 + #x p1), 0.5 * (#y p0 + #y p1))
                              in
                                case Geom2dMesh.pointInPolygonWithHoles (outerPoly, mid) of
                                  Geom2dMesh.Inside => true
                                | Geom2dMesh.Outside => false
                                | Geom2dMesh.Boundary => testMids (i + 1)
                              end
                        in
                          case testVerts 0 of
                            SOME b => b
                          | NONE => testMids 0
                        end

                      fun classifyLoop k =
                        if k >= nL then ()
                        else
                          let
                            val idx = Vector.sub (order, k)
                            val recK = Vector.sub (loopRecs, idx)
                            fun findContainer j =
                              if j < 0 then (~1, 0)
                              else
                                let
                                  val pIdx = Vector.sub (order, j)
                                  val pRec = Vector.sub (loopRecs, pIdx)
                                in
                                  if loopInsidePoly (#pts2d recK, #pts2d pRec) then
                                    (pIdx, Array.sub (depth, pIdx) + 1)
                                  else findContainer (j - 1)
                                end
                            val (par, d) = findContainer (k - 1)
                          in
                            Array.update (parent, idx, par);
                            Array.update (depth, idx, d);
                            Array.update (exts, idx, d mod 2 = 0);
                            classifyLoop (k + 1)
                          end
                      val () = classifyLoop 0

                      fun triangulateExt extIdx =
                        let
                          val extRec = Vector.sub (loopRecs, extIdx)
                          val holeRecs =
                            List.foldr (fn (k, acc) =>
                              let val idx = Vector.sub (order, k)
                              in
                                if not (Array.sub (exts, idx)) andalso Array.sub (parent, idx) = extIdx then
                                  Vector.sub (loopRecs, idx) :: acc
                                else acc
                              end) [] (List.tabulate (nL, fn k => k))
                          val poly : Geom2dMesh.polygon_with_holes = {
                            exterior = #pts2d extRec,
                            holes = Vector.fromList (List.map #pts2d holeRecs)
                          }
                          val {points = triPts, triangles} = Geom2dMesh.triangulatePolygon poly
                          val allAssoc =
                            ListPair.zip (Vector.foldr (op ::) [] (#pts2d extRec), #vs extRec)
                            @ List.concat (List.map (fn hr =>
                                ListPair.zip (Vector.foldr (op ::) [] (#pts2d hr), #vs hr)) holeRecs)
                          fun cmpPt2 ((a : Geom2d.point, _), (b : Geom2d.point, _)) : order =
                            case Real.compare (#x a, #x b) of
                              EQUAL => Real.compare (#y a, #y b)
                            | ord => ord
                          val sortedAssoc = VectorSort.sort cmpPt2 (Vector.fromList allAssoc)
                          val nAssoc = Vector.length sortedAssoc
                          fun findVid (p : Geom2d.point) : int =
                            let
                              fun bsearch (lo, hi) =
                                if lo >= hi then ~1
                                else
                                  let
                                    val mid = lo + (hi - lo) div 2
                                    val (q, vid) = Vector.sub (sortedAssoc, mid)
                                  in
                                    case Real.compare (#x p, #x q) of
                                      LESS => bsearch (lo, mid)
                                    | GREATER => bsearch (mid + 1, hi)
                                    | EQUAL =>
                                        (case Real.compare (#y p, #y q) of
                                           LESS => bsearch (lo, mid)
                                         | GREATER => bsearch (mid + 1, hi)
                                         | EQUAL => vid)
                                  end
                            in
                              bsearch (0, nAssoc)
                            end
                          val ptVids = Vector.map findVid triPts
                        in
                          Vector.app (fn (i0, i1, i2) =>
                            let
                              val v0 = Vector.sub (ptVids, i0)
                              val v1 = Vector.sub (ptVids, i1)
                              val v2 = Vector.sub (ptVids, i2)
                            in
                              if v0 >= 0 andalso v1 >= 0 andalso v2 >= 0
                                 andalso v0 <> v1 andalso v1 <> v2 andalso v2 <> v0 then
                                List.app (fn tri => DynArray.push (triArr, tri)) (splitCapTri (v0, v1, v2))
                              else ()
                            end) triangles
                        end
                    in
                      List.app (fn idx =>
                        if Array.sub (exts, idx) then triangulateExt idx else ())
                        (List.tabulate (nL, fn i => i))
                    end
              end

          val () = capHalfSpace (frontTris, Geom3d.negVec3 (#normal normPlane))
          val () = capHalfSpace (backTris, #normal normPlane)

          val contours = extractPolylines (vt, !sliceSegs)
        in {
          front = buildMeshFromVtabTris (vt, DynArray.toVector frontTris),
          back = buildMeshFromVtabTris (vt, DynArray.toVector backTris),
          sectionContours = contours
        } end
    end

  fun slicePlane (plane : Geom3d.plane3, m : Mesh.t) : Geom3d.point3 vector list =
    #sectionContours (splitByPlaneImpl (plane, false, m))

  fun splitByPlane {plane, cap} (m : Mesh.t) : slice_result =
    splitByPlaneImpl (plane, cap, m)

  fun clipPlane {plane, cap} (m : Mesh.t) : Mesh.t =
    #front (splitByPlaneImpl (plane, cap, m))
end
