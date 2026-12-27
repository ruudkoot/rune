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
              (* Weld boundary vertices within 1e-12 * max(1, diag) to seal trigonometric seams. *)
              val diag =
                case Mesh.bounds m of
                  Geom3d.EmptyBox3 => 1.0
                | Geom3d.Box3 b =>
                    Geom3d.norm3 {
                      dx = #maxX b - #minX b,
                      dy = #maxY b - #minY b,
                      dz = #maxZ b - #minZ b
                    }
              val tol = 1.0e~12 * Real.max (1.0, diag)
              val cellSize = Real.max (tol * 4.0, 1.0e~6)
              val bndPts = Vector.tabulate (DynArray.length bndVertList, fn i =>
                let val vid = DynArray.sub (bndVertList, i)
                in (vid, fptOf (vt, vid)) end)
              val grid = Geom3dSpatial.buildCellGrid cellSize bndPts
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
                        val near = Geom3dSpatial.queryRadius (grid, pt, tol)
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
          val diag = Geom3d.norm3 {
            dx = !maxX - !minX,
            dy = !maxY - !minY,
            dz = !maxZ - !minZ
          }
          val snapTol = if diag > 0.0 then 1.0e~12 * diag else 1.0e~12
          val areaEps = Real.max (1.0e~24, 1.0e~20 * diag * diag)

          (* Transitive Union-Find vertex clustering within snapTol *)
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
              val p = Array.sub (parent, i)
            in
              if p = i then i
              else
                let val r = findLocal p
                in Array.update (parent, i, r); r end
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

          val cellSize = Real.max (snapTol * 4.0, 1.0e~6)
          val gridPts = Vector.tabulate (nV, fn i =>
            (i, fptOf (vt, DynArray.sub (refVerts, i))))
          val grid = Geom3dSpatial.buildCellGrid cellSize gridPts
          val () =
            let
              fun scan i =
                if i >= nV then ()
                else
                  let
                    val (_, pt) = Vector.sub (gridPts, i)
                    val near = Geom3dSpatial.queryRadius (grid, pt, snapTol)
                  in
                    List.app (fn (j, _) => unionLocal (i, j)) near;
                    scan (i + 1)
                  end
            in scan 0 end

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

                  fun triAreaV (a, b, c) =
                    Geom3d.triangleArea3 (fptOf (vt, a), fptOf (vt, b), fptOf (vt, c))

                  fun distV (u, v) =
                    Geom3d.dist3 (fptOf (vt, u), fptOf (vt, v))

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
                              else if triAreaV (a, b, c) <= areaEps then SOME (i, a, b, c)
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
                                          andalso triAreaV (l1, opp, d) > areaEps
                                          andalso triAreaV (opp, l0, d) > areaEps then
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

  fun buildBvhFromVtabTris (vt : vtab, tris : (int * int * int) vector) : MeshBvh.t =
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
      MeshBvh.build MeshBvh.defaultMode m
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

  fun triPlaneSection (st : corefine_state,
                       v0 : int, v1 : int, v2 : int,
                       p0 : rpt, p1 : rpt, p2 : rpt,
                       d0 : Rational.t, d1 : Rational.t, d2 : Rational.t)
      : (int * rpt * int * rpt) option =
    let
      val s0 = Rational.sign d0
      val s1 = Rational.sign d1
      val s2 = Rational.sign d2
      fun crossPt (ua, ub, pa, pb, da, db) =
        let
          val t = Rational./ (da, Rational.- (da, db))
          val q = rlerp3 (pa, pb, t)
          val vid = internVtab (#vt st, q)
        in
          registerEdgeSplit (st, ua, ub, vid);
          (vid, q)
        end
    in
      if (s0 > 0 andalso s1 > 0 andalso s2 > 0) orelse
         (s0 < 0 andalso s1 < 0 andalso s2 < 0) then NONE
      else if s0 = 0 andalso s1 = 0 then SOME (v0, p0, v1, p1)
      else if s1 = 0 andalso s2 = 0 then SOME (v1, p1, v2, p2)
      else if s2 = 0 andalso s0 = 0 then SOME (v2, p2, v0, p0)
      else if s0 = 0 then
        if s1 * s2 > 0 then SOME (v0, p0, v0, p0)
        else
          let val (vq, q) = crossPt (v1, v2, p1, p2, d1, d2)
          in SOME (v0, p0, vq, q) end
      else if s1 = 0 then
        if s0 * s2 > 0 then SOME (v1, p1, v1, p1)
        else
          let val (vq, q) = crossPt (v2, v0, p2, p0, d2, d0)
          in SOME (v1, p1, vq, q) end
      else if s2 = 0 then
        if s0 * s1 > 0 then SOME (v2, p2, v2, p2)
        else
          let val (vq, q) = crossPt (v0, v1, p0, p1, d0, d1)
          in SOME (v2, p2, vq, q) end
      else if s0 * s1 < 0 andalso s0 * s2 < 0 then
        let
          val (vq1, q1) = crossPt (v0, v1, p0, p1, d0, d1)
          val (vq2, q2) = crossPt (v0, v2, p0, p2, d0, d2)
        in SOME (vq1, q1, vq2, q2) end
      else if s1 * s0 < 0 andalso s1 * s2 < 0 then
        let
          val (vq1, q1) = crossPt (v1, v0, p1, p0, d1, d0)
          val (vq2, q2) = crossPt (v1, v2, p1, p2, d1, d2)
        in SOME (vq1, q1, vq2, q2) end
      else
        let
          val (vq1, q1) = crossPt (v2, v0, p2, p0, d2, d0)
          val (vq2, q2) = crossPt (v2, v1, p2, p1, d2, d1)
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
        (* Non-coplanar intersection *)
        case (triPlaneSection (st, a0, a1, a2, pa0, pa1, pa2, dA0, dA1, dA2),
              triPlaneSection (st, b0, b1, b2, pb0, pb1, pb2, dB0, dB1, dB2)) of
          (SOME (va0, qA0, va1, qA1), SOME (vb0, qB0, vb1, qB1)) =>
            let
              val lineDir = rcross3 (nA, nB)
              val axis = rMaxAbsAxis3 lineDir
              fun orderPair ((v0, p0), (v1, p1)) =
                if Rational.<= (rCoord3 (p0, axis), rCoord3 (p1, axis)) then ((v0, p0), (v1, p1))
                else ((v1, p1), (v0, p0))
              val ((paLoV, paLoP), (paHiV, paHiP)) = orderPair ((va0, qA0), (va1, qA1))
              val ((pbLoV, pbLoP), (pbHiV, pbHiP)) = orderPair ((vb0, qB0), (vb1, qB1))
              val (oLoV, oLoP) =
                if Rational.>= (rCoord3 (paLoP, axis), rCoord3 (pbLoP, axis)) then (paLoV, paLoP)
                else (pbLoV, pbLoP)
              val (oHiV, oHiP) =
                if Rational.<= (rCoord3 (paHiP, axis), rCoord3 (pbHiP, axis)) then (paHiV, paHiP)
                else (pbHiV, pbHiP)
              val cmp = Rational.compare (rCoord3 (oLoP, axis), rCoord3 (oHiP, axis))
            in
              case cmp of
                GREATER => ()
              | EQUAL =>
                  (checkPointOnTriEdges (st, a0, a1, a2, oLoV);
                   checkPointOnTriEdges (st, b0, b1, b2, oLoV);
                   addTriPoint (#consA st, tA, oLoV);
                   addTriPoint (#consB st, tB, oLoV))
              | LESS =>
                  (checkPointOnTriEdges (st, a0, a1, a2, oLoV);
                   checkPointOnTriEdges (st, a0, a1, a2, oHiV);
                   checkPointOnTriEdges (st, b0, b1, b2, oLoV);
                   checkPointOnTriEdges (st, b0, b1, b2, oHiV);
                   addTriSeg (#consA st, tA, oLoV, oHiV);
                   addTriSeg (#consB st, tB, oLoV, oHiV);
                   let val ek = edgeKey (oLoV, oHiV)
                   in
                     if oLoV <> oHiV then #interSegs st := ek :: !(#interSegs st) else ()
                   end)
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
              val cur = DynArray.fromList (List.map edgeKey segs)
              fun addPair (u, v) =
                if u = v then ()
                else
                  let
                    val k = edgeKey (u, v)
                    val len = DynArray.length cur
                    fun exists i =
                      if i >= len then false
                      else if DynArray.sub (cur, i) = k then true
                      else exists (i + 1)
                  in
                    if exists 0 then () else DynArray.push (cur, k)
                  end
              fun splitPass iter =
                if iter > 8 then ()
                else
                  let
                    val n = DynArray.length cur
                    val changed = ref false
                    fun loopI i =
                      if i >= n then ()
                      else
                        let
                          val (u, v) = DynArray.sub (cur, i)
                          val pu = pt2 u
                          val pv = pt2 v
                          (* Check vertices strictly on (u, v) *)
                          val nV = DynArray.length allVerts
                          fun findOnSeg j =
                            if j >= nV then NONE
                            else
                              let val w = DynArray.sub (allVerts, j)
                              in
                                if w <> u andalso w <> v andalso rOnSegment2d (pt2 w, pu, pv) then SOME w
                                else findOnSeg (j + 1)
                              end
                        in
                          case findOnSeg 0 of
                            SOME w =>
                              (DynArray.update (cur, i, edgeKey (u, w));
                               addPair (w, v);
                               changed := true;
                               loopI (i + 1))
                          | NONE =>
                              (* Check proper crossings with later segments *)
                              let
                                fun loopJ j =
                                  if j >= n then ()
                                  else
                                    let
                                      val (a, b) = DynArray.sub (cur, j)
                                    in
                                      if a = u orelse a = v orelse b = u orelse b = v then
                                        loopJ (j + 1)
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
                                              DynArray.update (cur, i, edgeKey (u, w));
                                              DynArray.update (cur, j, edgeKey (a, w));
                                              addPair (w, v);
                                              addPair (w, b);
                                              changed := true
                                            end
                                          else loopJ (j + 1)
                                        end
                                    end
                              in
                                loopJ (i + 1);
                                loopI (i + 1)
                              end
                        end
                    val () = loopI 0
                  in
                    if !changed then splitPass (iter + 1) else ()
                  end
              val () = splitPass 0
            in
              DynArray.toList cur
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

  fun rayHitsBox (orig : Geom3d.point3, dir : Geom3d.vec3, box : Geom3d.box3) : bool =
    let
      val pad = 1.0e~7
      val pBox = Geom3d.padBox3 pad box
      val ray : Geom3d.ray3 = {origin = orig, dir = Geom3d.normalize3 dir}
    in
      isSome (Geom3d.rayBox3 (ray, pBox, (0.0, 1.0e30)))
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
            val nA = rcross3 (rsub3 (p1, p0), rsub3 (p2, p0))

            (* Check if centroid lies on any triangle of otherTris (coplanar fallback) *)
            val nearBox = {
              minX = #x cReal - 1.0e~6, minY = #y cReal - 1.0e~6, minZ = #z cReal - 1.0e~6,
              maxX = #x cReal + 1.0e~6, maxY = #y cReal + 1.0e~6, maxZ = #z cReal + 1.0e~6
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
                  val nOther = Vector.length otherTris
                  val triBounds = Array.tabulate (nOther, fn ti =>
                    let
                      val (b0, b1, b2) = Vector.sub (otherTris, ti)
                      val f0 = fptOf (vt, b0) val f1 = fptOf (vt, b1) val f2 = fptOf (vt, b2)
                    in {
                      minX = Real.min (#x f0, Real.min (#x f1, #x f2)),
                      minY = Real.min (#y f0, Real.min (#y f1, #y f2)),
                      minZ = Real.min (#z f0, Real.min (#z f1, #z f2)),
                      maxX = Real.max (#x f0, Real.max (#x f1, #x f2)),
                      maxY = Real.max (#y f0, Real.max (#y f1, #y f2)),
                      maxZ = Real.max (#z f0, Real.max (#z f1, #z f2))
                    } end)

                  fun tryDir (d : rpt) : int option =
                    let
                      val dReal : Geom3d.vec3 = {
                        dx = Rational.toReal (#1 d),
                        dy = Rational.toReal (#2 d),
                        dz = Rational.toReal (#3 d)
                      }
                      fun scan (ti, hits) =
                        if ti >= nOther then SOME hits
                        else if not (rayHitsBox (cReal, dReal, Array.sub (triBounds, ti))) then
                          scan (ti + 1, hits)
                        else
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
                                else if num * den > 0 then scan (ti + 1, hits + 1)
                                else scan (ti + 1, hits)
                              end
                            else if (u >= 0 andalso v >= 0 andalso w >= 0) orelse
                                    (u <= 0 andalso v <= 0 andalso w <= 0) then
                              (* Ray hits an edge or vertex of triangle: try another direction *)
                              NONE
                            else scan (ti + 1, hits)
                          end
                    in
                      scan (0, 0)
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
          val bvhA = buildBvhFromVtabTris (vt, trisA)
          val bvhB = buildBvhFromVtabTris (vt, trisB)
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
                retriB (i + 1)
              end
          val () = retriB 0
          val _ = limits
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

  fun classifyPatches (vt : vtab,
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
                 classifyTriangleExact (vt, Vector.sub (tris, i), otherTris, otherBvh, otherTriMap));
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
                val cls = classifyTriangleExact (vt, Vector.sub (tris, rep), otherTris, otherBvh, otherTriMap)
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
          val bvhA = buildBvhFromVtabTris (vt, trisA)
          val bvhB = buildBvhFromVtabTris (vt, trisB)
          val edgesA = buildEdgeSet trisA
          val edgesB = buildEdgeSet trisB
          val mapA = buildTriTripleMap trisA
          val mapB = buildTriTripleMap trisB

          val clsA = classifyPatches (vt, trisA, trisB, bvhB, edgesB, mapB)
          val clsB = classifyPatches (vt, trisB, trisA, bvhA, edgesA, mapA)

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
          val pad = Real.max (1.0e~3, 2.0 * span / Real.fromInt (resolution - 1))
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
    case expr of
      CsgMesh m =>
        (MeshLimits.checkTriangles (limits, Mesh.triangleCount m); m)
    | CsgTransform (xform, sub) =>
        Mesh.transform (xform, evaluate {mode = mode, limits = limits} sub)
    | CsgOp (_, []) => Mesh.empty
    | CsgOp (_, [e]) => evaluate {mode = mode, limits = limits} e
    | CsgOp (opKind, e0 :: es) =>
        let val init = evaluate {mode = mode, limits = limits} e0
        in
          List.foldl (fn (e, acc) =>
            boolean {operation = opKind, mode = mode, limits = limits}
              (acc, evaluate {mode = mode, limits = limits} e)) init es
        end

  (* ---- Watertight plane slicing and clipping ---- *)

  fun validatePlane ({normal, d} : Geom3d.plane3) : Geom3d.plane3 * rpt * Rational.t =
    let
      val len = Geom3d.norm3 normal
    in
      if not (Real.isFinite len) orelse not (Real.isFinite d) orelse len <= 1.0e~15 then
        MeshError.fail (MeshError.Degenerate, "CSG_INVALID_PLANE",
          "plane normal must be finite and non-zero, and d must be finite")
      else
        let
          val n = Geom3d.normalize3 normal
          val dNorm = d / len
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

                (* Extract closed loops of vertex IDs *)
                val loops = ref ([] : int list list)
                fun popNext u =
                  case IntTable.find (bndNext, u) of
                    NONE => NONE
                  | SOME r =>
                      case !r of
                        [] => NONE
                      | v :: rest => (r := rest; SOME v)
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
                                fun walk (cur, acc) =
                                  if cur = stV then List.rev acc
                                  else
                                    case popNext cur of
                                      NONE => List.rev (cur :: acc)
                                    | SOME nx => walk (nx, cur :: acc)
                                val loopVs = walk (nxt, [stV])
                              in
                                if List.length loopVs >= 3 then loops := loopVs :: !loops else ();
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
                            fun chain (curU, []) =
                                  (case edgeIdx of
                                     0 => [(curU, v, opp)]
                                   | 1 => [(opp, curU, v)]
                                   | _ => [(v, opp, curU)])
                              | chain (curU, w :: ws) =
                                  let
                                    val tri =
                                      case edgeIdx of
                                        0 => (curU, w, opp)
                                      | 1 => (opp, curU, w)
                                      | _ => (w, opp, curU)
                                  in
                                    tri :: chain (w, ws)
                                  end
                          in
                            chain (u, sp)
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

                      fun classifyLoop k =
                        if k >= nL then ()
                        else
                          let
                            val idx = Vector.sub (order, k)
                            val recK = Vector.sub (loopRecs, idx)
                            val probe = Vector.sub (#pts2d recK, 0)
                            fun findContainer j =
                              if j < 0 then (~1, 0)
                              else
                                let
                                  val pIdx = Vector.sub (order, j)
                                  val pRec = Vector.sub (loopRecs, pIdx)
                                  val pip = Geom2dMesh.pointInPolygonWithHoles (
                                    {exterior = #pts2d pRec, holes = Vector.fromList []}, probe)
                                in
                                  case pip of
                                    Geom2dMesh.Inside => (pIdx, Array.sub (depth, pIdx) + 1)
                                  | _ => findContainer (j - 1)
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
                          fun findVid (p : Geom2d.point) : int =
                            let
                              fun scan [] = ~1
                                | scan ((q, vid) :: rest) =
                                    if Real.== (#x p, #x q) andalso Real.== (#y p, #y q) then vid
                                    else scan rest
                            in
                              scan allAssoc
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
