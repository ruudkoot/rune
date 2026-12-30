(* Lossless general polygonal mesh representation preserving triangles, quads,
   and arbitrary N-gons with split per-corner attribute indices (OBJ, PLY, OFF,
   Catmull-Clark subdivision) and deterministic earcut/fan triangulation. *)

(* Implements: POLY_MESH *)
structure PolyMesh :> POLY_MESH =
struct
  datatype triangulate_mode =
      Earcut
    | Fan
    | MinArea

  type raw_poly = {
    name : string option,
    positions : RealVector.vector,
    normals : RealVector.vector option,
    texcoords : RealVector.vector option,
    colors : RealVector.vector option,
    faceOffsets : int vector,
    facePositions : int vector,
    faceNormals : int vector option,
    faceTexcoords : int vector option,
    faceColors : int vector option,
    faceMaterialIds : int vector option,
    faceSmoothingGroups : int vector option
  }

  type t = raw_poly

  val emptyRealVec = RealVector.fromList []
  val emptyIntVec = Vector.fromList []

  val empty : t = {
    name = NONE,
    positions = emptyRealVec,
    normals = NONE,
    texcoords = NONE,
    colors = NONE,
    faceOffsets = Vector.fromList [0],
    facePositions = emptyIntVec,
    faceNormals = NONE,
    faceTexcoords = NONE,
    faceColors = NONE,
    faceMaterialIds = NONE,
    faceSmoothingGroups = NONE
  }

  fun checkFinite (code, label, v : RealVector.vector) =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else
          MeshError.fail (MeshError.Degenerate, code,
            label ^ " contains non-finite value at index " ^ Int.toString i)
    in
      loop 0
    end

  fun checkIndexVec (code, label, cornerCount, elemCount, opt : int vector option) =
    case opt of
      NONE => ()
    | SOME iv =>
        if Vector.length iv <> cornerCount then
          MeshError.fail (MeshError.InvalidAttribute, "POLY_CORNER_LEN",
            label ^ " length " ^ Int.toString (Vector.length iv)
            ^ " does not match cornerCount " ^ Int.toString cornerCount)
        else
          let
            fun loop i =
              if i >= cornerCount then ()
              else
                let val idx = Vector.sub (iv, i)
                in
                  if idx < 0 orelse idx >= elemCount then
                    MeshError.fail (MeshError.InvalidIndex, code,
                      label ^ " index " ^ Int.toString idx ^ " out of bounds [0, "
                      ^ Int.toString elemCount ^ ")")
                  else loop (i + 1)
                end
          in
            loop 0
          end

  fun validateRaw (raw : raw_poly) : unit =
    let
      val posLen = RealVector.length (#positions raw)
      val offLen = Vector.length (#faceOffsets raw)
      val cornerCount = Vector.length (#facePositions raw)
    in
      if posLen mod 3 <> 0 then
        MeshError.fail (MeshError.InvalidAttribute, "POLY_POS_LEN",
          "positions length is not a multiple of 3")
      else if offLen < 1 then
        MeshError.fail (MeshError.Format, "POLY_EMPTY_OFFSETS",
          "faceOffsets must have at least 1 entry [0]")
      else if Vector.sub (#faceOffsets raw, 0) <> 0 then
        MeshError.fail (MeshError.Format, "POLY_BAD_OFFSET0",
          "faceOffsets[0] must be 0")
      else
        let
          val vCount = posLen div 3
          val fCount = offLen - 1
          val () = checkFinite ("POLY_NONFINITE_POS", "positions", #positions raw)
          val nCount =
            case #normals raw of
              NONE => 0
            | SOME ns =>
                if RealVector.length ns mod 3 <> 0 then
                  MeshError.fail (MeshError.InvalidAttribute, "POLY_NORM_LEN",
                    "normals length is not a multiple of 3")
                else (checkFinite ("POLY_NONFINITE_NORM", "normals", ns);
                      RealVector.length ns div 3)
          val uvCount =
            case #texcoords raw of
              NONE => 0
            | SOME uvs =>
                if RealVector.length uvs mod 2 <> 0 then
                  MeshError.fail (MeshError.InvalidAttribute, "POLY_UV_LEN",
                    "texcoords length is not a multiple of 2")
                else (checkFinite ("POLY_NONFINITE_UV", "texcoords", uvs);
                      RealVector.length uvs div 2)
          val colCount =
            case #colors raw of
              NONE => 0
            | SOME cs =>
                if RealVector.length cs mod 4 <> 0 then
                  MeshError.fail (MeshError.InvalidAttribute, "POLY_COL_LEN",
                    "colors length is not a multiple of 4")
                else (checkFinite ("POLY_NONFINITE_COL", "colors", cs);
                      RealVector.length cs div 4)
          val offs = #faceOffsets raw
          fun checkFaces f =
            if f >= fCount then ()
            else
              let
                val a = Vector.sub (offs, f)
                val b = Vector.sub (offs, f + 1)
              in
                if b < a orelse b > cornerCount orelse b - a < 3 then
                  MeshError.fail (MeshError.Topology, "POLY_ARITY",
                    "face " ^ Int.toString f ^ " has invalid offset range ["
                    ^ Int.toString a ^ ", " ^ Int.toString b ^ ")")
                else checkFaces (f + 1)
              end
          val () = checkFaces 0
          val () =
            if Vector.sub (offs, fCount) <> cornerCount then
              MeshError.fail (MeshError.Format, "POLY_OFFSET_END",
                "faceOffsets[faceCount] does not equal cornerCount")
            else ()
          val () = checkIndexVec ("POLY_POS_OOB", "facePositions", cornerCount, vCount, SOME (#facePositions raw))
          val () =
            case (#normals raw, #faceNormals raw) of
              (NONE, SOME _) =>
                MeshError.fail (MeshError.InvalidAttribute, "POLY_MISSING_NORM",
                  "faceNormals provided without normals array")
            | _ => checkIndexVec ("POLY_NORM_OOB", "faceNormals", cornerCount, nCount, #faceNormals raw)
          val () =
            case (#texcoords raw, #faceTexcoords raw) of
              (NONE, SOME _) =>
                MeshError.fail (MeshError.InvalidAttribute, "POLY_MISSING_UV",
                  "faceTexcoords provided without texcoords array")
            | _ => checkIndexVec ("POLY_UV_OOB", "faceTexcoords", cornerCount, uvCount, #faceTexcoords raw)
          val () =
            case (#colors raw, #faceColors raw) of
              (NONE, SOME _) =>
                MeshError.fail (MeshError.InvalidAttribute, "POLY_MISSING_COL",
                  "faceColors provided without colors array")
            | _ => checkIndexVec ("POLY_COL_OOB", "faceColors", cornerCount, colCount, #faceColors raw)
          val () =
            case #faceMaterialIds raw of
              NONE => ()
            | SOME fm =>
                if Vector.length fm <> fCount then
                  MeshError.fail (MeshError.InvalidAttribute, "POLY_MAT_LEN",
                    "faceMaterialIds length does not match faceCount")
                else ()
          val () =
            case #faceSmoothingGroups raw of
              NONE => ()
            | SOME fs =>
                if Vector.length fs <> fCount then
                  MeshError.fail (MeshError.InvalidAttribute, "POLY_SMOOTH_LEN",
                    "faceSmoothingGroups length does not match faceCount")
                else ()
        in
          ()
        end
    end

  fun fromRaw raw = (validateRaw raw; raw)
  fun toRaw (pm : t) = pm

  fun fromMesh (m : Mesh.t) : t =
    let
      val tCount = Mesh.triangleCount m
      val idxs = Mesh.indices m
    in
      fromRaw {
        name = Mesh.name m,
        positions = Mesh.positions m,
        normals = Mesh.normals m,
        texcoords = Mesh.texcoords0 m,
        colors = Mesh.colors m,
        faceOffsets = Vector.tabulate (tCount + 1, fn i => 3 * i),
        facePositions = idxs,
        faceNormals = Option.map (fn _ => idxs) (Mesh.normals m),
        faceTexcoords = Option.map (fn _ => idxs) (Mesh.texcoords0 m),
        faceColors = Option.map (fn _ => idxs) (Mesh.colors m),
        faceMaterialIds = Mesh.materialIds m,
        faceSmoothingGroups = NONE
      }
    end

  fun vertexCount (pm : t) = RealVector.length (#positions pm) div 3
  fun faceCount (pm : t) = Vector.length (#faceOffsets pm) - 1
  fun cornerCount (pm : t) = Vector.length (#facePositions pm)

  fun checkFace (pm : t, f : int) =
    let val fc = faceCount pm
    in
      if f < 0 orelse f >= fc then
        MeshError.fail (MeshError.InvalidIndex, "POLY_FACE_OOB",
          "face index " ^ Int.toString f ^ " out of bounds")
      else
        (Vector.sub (#faceOffsets pm, f), Vector.sub (#faceOffsets pm, f + 1))
    end

  fun faceArity (pm : t, f : int) =
    let val (a, b) = checkFace (pm, f)
    in b - a end

  fun faceVertexIndices (pm : t, f : int) : int vector =
    let
      val (a, b) = checkFace (pm, f)
      val fp = #facePositions pm
    in
      Vector.tabulate (b - a, fn i => Vector.sub (fp, a + i))
    end

  fun posAt (pm : t, vi : int) : Geom3d.point3 =
    let val ps = #positions pm
    in
      {x = RealVector.sub (ps, 3 * vi),
       y = RealVector.sub (ps, 3 * vi + 1),
       z = RealVector.sub (ps, 3 * vi + 2)}
    end

  fun faceNormal (pm : t, f : int) : Geom3d.vec3 =
    let
      val (a, b) = checkFace (pm, f)
      val k = b - a
      val fp = #facePositions pm
      val p0 = posAt (pm, Vector.sub (fp, a))
      fun findScale (half : bool) =
        let
          fun loop (i, m) =
            if i >= k then m
            else
              let
                val p = posAt (pm, Vector.sub (fp, a + i))
                val dx = if half then #x p * 0.5 - #x p0 * 0.5 else #x p - #x p0
                val dy = if half then #y p * 0.5 - #y p0 * 0.5 else #y p - #y p0
                val dz = if half then #z p * 0.5 - #z p0 * 0.5 else #z p - #z p0
                val m1 = Real.max (m, Real.abs dx)
                val m2 = Real.max (m1, Real.abs dy)
                val m3 = Real.max (m2, Real.abs dz)
              in
                loop (i + 1, m3)
              end
        in
          loop (1, 0.0)
        end
      val rawScale = findScale false
      val (useHalf, scale) =
        if Real.isFinite rawScale then (false, rawScale)
        else (true, findScale true)
    in
      if scale <= 0.0 orelse not (Real.isFinite scale) then Geom3d.zeroVec3
      else
        let
          val invS = 1.0 / scale
          val useInv = Real.isFinite invS andalso invS > 0.0
          fun rel i =
            let
              val p = posAt (pm, Vector.sub (fp, a + i))
              val dx = if useHalf then #x p * 0.5 - #x p0 * 0.5 else #x p - #x p0
              val dy = if useHalf then #y p * 0.5 - #y p0 * 0.5 else #y p - #y p0
              val dz = if useHalf then #z p * 0.5 - #z p0 * 0.5 else #z p - #z p0
            in
              if useInv then (dx * invS, dy * invS, dz * invS)
              else (dx / scale, dy / scale, dz / scale)
            end
          fun step (i, nx, ny, nz) =
            if i >= k then Geom3d.normalize3 {dx = nx, dy = ny, dz = nz}
            else
              let
                val (x1, y1, z1) = rel i
                val (x2, y2, z2) = rel ((i + 1) mod k)
              in
                step (i + 1,
                  nx + (y1 - y2) * (z1 + z2),
                  ny + (z1 - z2) * (x1 + x2),
                  nz + (x1 - x2) * (y1 + y2))
              end
        in
          step (0, 0.0, 0.0, 0.0)
        end
    end

  fun isPureTriangles (pm : t) =
    let
      val fc = faceCount pm
      val offs = #faceOffsets pm
      fun loop f =
        if f >= fc then true
        else if Vector.sub (offs, f + 1) - Vector.sub (offs, f) = 3 then loop (f + 1)
        else false
    in
      loop 0
    end

  fun isPureQuads (pm : t) =
    let
      val fc = faceCount pm
      val offs = #faceOffsets pm
      fun loop f =
        if f >= fc then true
        else if Vector.sub (offs, f + 1) - Vector.sub (offs, f) = 4 then loop (f + 1)
        else false
    in
      loop 0
    end

  fun bounds (pm : t) : Geom3d.bbox3 =
    let
      val ps = #positions pm
      val n = RealVector.length ps
    in
      if n = 0 then Geom3d.EmptyBox3
      else
        let
          fun loop (i, minX, minY, minZ, maxX, maxY, maxZ) =
            if i >= n then
              Geom3d.Box3 {
                minX = minX, minY = minY, minZ = minZ,
                maxX = maxX, maxY = maxY, maxZ = maxZ
              }
            else
              let
                val x = RealVector.sub (ps, i)
                val y = RealVector.sub (ps, i + 1)
                val z = RealVector.sub (ps, i + 2)
              in
                loop (i + 3,
                  Real.min (minX, x), Real.min (minY, y), Real.min (minZ, z),
                  Real.max (maxX, x), Real.max (maxY, y), Real.max (maxZ, z))
              end
          val x0 = RealVector.sub (ps, 0)
          val y0 = RealVector.sub (ps, 1)
          val z0 = RealVector.sub (ps, 2)
        in
          loop (3, x0, y0, z0, x0, y0, z0)
        end
    end

  fun transform (xform : Geom3d.mat4, pm : t) : t =
    let
      val vCount = vertexCount pm
      val ps = #positions pm
      val posArr = RealArray.array (3 * vCount, 0.0)
      fun fillV i =
        if i >= vCount then ()
        else
          let
            val p = {x = RealVector.sub (ps, 3 * i),
                     y = RealVector.sub (ps, 3 * i + 1),
                     z = RealVector.sub (ps, 3 * i + 2)}
            val p' = Geom3d.transformPoint4 (xform, p)
          in
            RealArray.update (posArr, 3 * i, #x p');
            RealArray.update (posArr, 3 * i + 1, #y p');
            RealArray.update (posArr, 3 * i + 2, #z p');
            fillV (i + 1)
          end
      val () = fillV 0
      val nmOpt = Geom3d.normalMatrix4 xform
      val normals' =
        Option.map (fn ns =>
          let
            val nCount = RealVector.length ns div 3
            val arr = RealArray.array (3 * nCount, 0.0)
            fun fillN i =
              if i >= nCount then ()
              else
                let
                  val n = {dx = RealVector.sub (ns, 3 * i),
                           dy = RealVector.sub (ns, 3 * i + 1),
                           dz = RealVector.sub (ns, 3 * i + 2)}
                  val n' =
                    case nmOpt of
                      NONE => Geom3d.zeroVec3
                    | SOME nm =>
                        if Real.== (Geom3d.normSq3 n, 0.0) then Geom3d.zeroVec3
                        else Geom3d.normalize3 (Geom3d.transformVec4 (nm, n))
                in
                  RealArray.update (arr, 3 * i, #dx n');
                  RealArray.update (arr, 3 * i + 1, #dy n');
                  RealArray.update (arr, 3 * i + 2, #dz n');
                  fillN (i + 1)
                end
            val () = fillN 0
          in
            RealArray.vector arr
          end) (#normals pm)
      val flip = Geom3d.det4 xform < 0.0
      fun reverseCorners (iv : int vector) : int vector =
        let
          val fc = faceCount pm
          val offs = #faceOffsets pm
          val arr = Array.array (Vector.length iv, 0)
          fun loopF f =
            if f >= fc then ()
            else
              let
                val a = Vector.sub (offs, f)
                val b = Vector.sub (offs, f + 1)
                val k = b - a
                fun loopC j =
                  if j >= k then ()
                  else
                    let
                      val srcIdx = if j = 0 then a else b - j
                    in
                      Array.update (arr, a + j, Vector.sub (iv, srcIdx));
                      loopC (j + 1)
                    end
              in
                loopC 0;
                loopF (f + 1)
              end
          val () = loopF 0
        in
          Array.vector arr
        end
    in
      fromRaw {
        name = #name pm,
        positions = RealArray.vector posArr,
        normals = normals',
        texcoords = #texcoords pm,
        colors = #colors pm,
        faceOffsets = #faceOffsets pm,
        facePositions = if flip then reverseCorners (#facePositions pm) else #facePositions pm,
        faceNormals = if flip then Option.map reverseCorners (#faceNormals pm) else #faceNormals pm,
        faceTexcoords = if flip then Option.map reverseCorners (#faceTexcoords pm) else #faceTexcoords pm,
        faceColors = if flip then Option.map reverseCorners (#faceColors pm) else #faceColors pm,
        faceMaterialIds = #faceMaterialIds pm,
        faceSmoothingGroups = #faceSmoothingGroups pm
      }
    end

  (* ---- Triangulation to Mesh.t ---- *)

  structure CornerTable = HashTableFn (
    struct
      type hash_key = int * int * int * int
      fun hash (a, b, c, d) =
        Hash.combine (Hash.combine (Hash.int a, Hash.int b), Hash.combine (Hash.int c, Hash.int d))
      fun same ((a1, b1, c1, d1), (a2, b2, c2, d2)) =
        a1 = a2 andalso b1 = b2 andalso c1 = c2 andalso d1 = d2
    end
  )

  fun projectToNewellPlane (pm : t, f : int, startC : int, k : int) : Geom2d.point vector * bool =
    let
      val n = faceNormal (pm, f)
      val n' = if Real.== (Geom3d.normSq3 n, 0.0) then Geom3d.unitZ else n
      val axis = if Real.abs (#dx n') < 0.9 then Geom3d.unitX else Geom3d.unitY
      val u = Geom3d.normalize3 (Geom3d.cross3 (axis, n'))
      val v = Geom3d.cross3 (n', u)
      val fp = #facePositions pm
      val p0 = posAt (pm, Vector.sub (fp, startC))
      val pts2d = Vector.tabulate (k, fn i =>
        let val d = Geom3d.diff3 (posAt (pm, Vector.sub (fp, startC + i)), p0)
        in Geom2d.pt (Geom3d.dot3 (d, u), Geom3d.dot3 (d, v)) end)
      fun signedArea2 (i, acc) =
        if i >= k then acc
        else
          let
            val a = Vector.sub (pts2d, i)
            val b = Vector.sub (pts2d, (i + 1) mod k)
          in
            signedArea2 (i + 1, acc + (#x a * #y b - #x b * #y a))
          end
      val a2 = signedArea2 (0, 0.0)
    in
      (pts2d, a2 < 0.0)
    end

  structure Point2Table = HashTableFn (
    struct
      type hash_key = Word8Vector.vector
      fun hash v = Hash.bytes v
      fun same (a, b) = Word8Vector.collate Word8.compare (a, b) = EQUAL
    end
  )

  fun pt2Key (p : Geom2d.point) : Word8Vector.vector =
    let
      val buf = Word8Array.array (16, 0w0)
      val x = if Real.== (#x p, 0.0) then 0.0 else #x p
      val y = if Real.== (#y p, 0.0) then 0.0 else #y p
    in
      PackRealLittle.update (buf, 0, x);
      PackRealLittle.update (buf, 1, y);
      Word8Array.vector buf
    end

  fun earcutFace (pm : t, f : int, startC : int, k : int) : (int * int * int) list =
    let
      val (pts2d, flipped) = projectToNewellPlane (pm, f, startC, k)
      val res = Geom2dMesh.triangulatePolygon {
        exterior = pts2d,
        holes = Vector.fromList []
      }
      val rPts = #points res
      val rTris = #triangles res
      val nResPts = Vector.length rPts
      val nTris = Vector.length rTris
    in
      if nTris = 0 then
        (* Degenerate fallback: triangle fan. *)
        List.tabulate (k - 2, fn i => (0, i + 1, i + 2))
      else
        let
          fun samePt (p : Geom2d.point, q : Geom2d.point) =
            Real.== (#x p, #x q) andalso Real.== (#y p, #y q)
          val mapArr = Array.array (nResPts, 0)
          fun checkId i =
            if i >= nResPts then true
            else if samePt (Vector.sub (rPts, i), Vector.sub (pts2d, i)) then checkId (i + 1)
            else false
          fun checkRev i =
            if i >= nResPts then true
            else if samePt (Vector.sub (rPts, i), Vector.sub (pts2d, k - 1 - i)) then checkRev (i + 1)
            else false
          val () =
            if nResPts = k andalso checkId 0 then
              let
                fun fill i = if i >= k then () else (Array.update (mapArr, i, i); fill (i + 1))
              in fill 0 end
            else if nResPts = k andalso checkRev 0 then
              let
                fun fill i = if i >= k then () else (Array.update (mapArr, i, k - 1 - i); fill (i + 1))
              in fill 0 end
            else
              let
                val tbl : int list ref Point2Table.table = Point2Table.new (Int.max (8, k))
                fun insertPts j =
                  if j < 0 then ()
                  else
                    let val key = pt2Key (Vector.sub (pts2d, j))
                    in
                      (case Point2Table.find (tbl, key) of
                         SOME r => r := j :: (!r)
                       | NONE => Point2Table.insert (tbl, key, ref [j]));
                      insertPts (j - 1)
                    end
                val () = insertPts (k - 1)
                fun mapPt i =
                  if i >= nResPts then ()
                  else
                    let
                      val rp = Vector.sub (rPts, i)
                      val key = pt2Key rp
                      val chosen =
                        case Point2Table.find (tbl, key) of
                          SOME (r as ref (j :: rest)) => (r := rest; j)
                        | _ =>
                            let
                              fun findNearest (j, bestJ, bestD) =
                                if j >= k then bestJ
                                else
                                  let
                                    val qp = Vector.sub (pts2d, j)
                                    val dx = #x rp - #x qp
                                    val dy = #y rp - #y qp
                                    val d = dx * dx + dy * dy
                                  in
                                    if d < bestD then findNearest (j + 1, j, d)
                                    else findNearest (j + 1, bestJ, bestD)
                                  end
                            in
                              findNearest (1, 0,
                                let val qp = Vector.sub (pts2d, 0)
                                    val dx = #x rp - #x qp
                                    val dy = #y rp - #y qp
                                in dx * dx + dy * dy end)
                            end
                    in
                      Array.update (mapArr, i, chosen);
                      mapPt (i + 1)
                    end
              in
                mapPt 0
              end
        in
          List.tabulate (nTris, fn t =>
            let
              val (a, b, c) = Vector.sub (rTris, t)
              val ma = Array.sub (mapArr, a)
              val mb = Array.sub (mapArr, b)
              val mc = Array.sub (mapArr, c)
            in
              if flipped then (ma, mc, mb) else (ma, mb, mc)
            end)
        end
    end

  fun minAreaFace (pm : t, f : int, startC : int, k : int) : (int * int * int) list =
    if k > 64 then earcutFace (pm, f, startC, k)
    else
      let
        val (pts2d, flipped) = projectToNewellPlane (pm, f, startC, k)
      in
        if flipped then earcutFace (pm, f, startC, k)
        else
          let
            val fp = #facePositions pm
            val pts3d = Vector.tabulate (k, fn i => posAt (pm, Vector.sub (fp, startC + i)))
            fun inCone2 (prevP : Geom2d.point, p : Geom2d.point, nextP : Geom2d.point, q : Geom2d.point) =
              let val turn = Geom2dMesh.orient2d (prevP, p, nextP)
              in
                if turn > 0.0 then
                  Geom2dMesh.orient2d (prevP, p, q) > 0.0 andalso Geom2dMesh.orient2d (p, nextP, q) > 0.0
                else if turn < 0.0 then
                  Geom2dMesh.orient2d (prevP, p, q) > 0.0 orelse Geom2dMesh.orient2d (p, nextP, q) > 0.0
                else
                  let
                    val d1x = #x p - #x prevP
                    val d1y = #y p - #y prevP
                    val d2x = #x nextP - #x p
                    val d2y = #y nextP - #y p
                  in
                    d1x * d2x + d1y * d2y > 0.0
                    andalso Geom2dMesh.orient2d (prevP, nextP, q) > 0.0
                  end
              end
            fun segsCross (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point, d : Geom2d.point) =
              let
                val o1 = Geom2dMesh.orient2d (a, b, c)
                val o2 = Geom2dMesh.orient2d (a, b, d)
                val o3 = Geom2dMesh.orient2d (c, d, a)
                val o4 = Geom2dMesh.orient2d (c, d, b)
              in
                ((o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0))
                andalso ((o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0))
              end
            fun pointOnSeg2d (q : Geom2d.point, a : Geom2d.point, b : Geom2d.point) =
              Real.== (Geom2dMesh.orient2d (a, b, q), 0.0)
              andalso Real.min (#x a, #x b) <= #x q andalso #x q <= Real.max (#x a, #x b)
              andalso Real.min (#y a, #y b) <= #y q andalso #y q <= Real.max (#y a, #y b)
            fun diagValid (i, j) =
              if j = i + 1 orelse (i = 0 andalso j = k - 1) then true
              else
                let
                  val pi = Vector.sub (pts2d, i)
                  val pj = Vector.sub (pts2d, j)
                  val piPrev = Vector.sub (pts2d, (i + k - 1) mod k)
                  val piNext = Vector.sub (pts2d, (i + 1) mod k)
                  val pjPrev = Vector.sub (pts2d, (j + k - 1) mod k)
                  val pjNext = Vector.sub (pts2d, (j + 1) mod k)
                in
                  if not (inCone2 (piPrev, pi, piNext, pj)) then false
                  else if not (inCone2 (pjPrev, pj, pjNext, pi)) then false
                  else
                    let
                      fun checkVerts r =
                        if r >= k then true
                        else if r = i orelse r = j then checkVerts (r + 1)
                        else if pointOnSeg2d (Vector.sub (pts2d, r), pi, pj) then false
                        else checkVerts (r + 1)
                      fun checkEdge e =
                        if e >= k then true
                        else
                          let val e2 = (e + 1) mod k
                          in
                            if e = i orelse e = j orelse e2 = i orelse e2 = j then checkEdge (e + 1)
                            else if segsCross (pi, pj, Vector.sub (pts2d, e), Vector.sub (pts2d, e2)) then false
                            else checkEdge (e + 1)
                          end
                    in
                      checkVerts 0 andalso checkEdge 0
                    end
                end
            val inf = Real.posInf
            val cost = Array.array (k * k, inf)
            val mid = Array.array (k * k, ~1)
            fun idx (i, j) = i * k + j
            val () =
              let
                fun init i =
                  if i >= k - 1 then ()
                  else (Array.update (cost, idx (i, i + 1), 0.0); init (i + 1))
              in
                init 0
              end
            fun runLen len =
              if len >= k then ()
              else
                let
                  fun runI i =
                    if i + len >= k then ()
                    else
                      let val j = i + len
                      in
                        if diagValid (i, j) then
                          let
                            val pi = Vector.sub (pts3d, i)
                            val pj = Vector.sub (pts3d, j)
                            val qi = Vector.sub (pts2d, i)
                            val qj = Vector.sub (pts2d, j)
                            fun tryM (m, bestC, bestM) =
                              if m >= j then (bestC, bestM)
                              else
                                let
                                  val c1 = Array.sub (cost, idx (i, m))
                                  val c2 = Array.sub (cost, idx (m, j))
                                in
                                  if Real.isFinite c1 andalso Real.isFinite c2
                                     andalso Geom2dMesh.orient2d (qi, Vector.sub (pts2d, m), qj) >= 0.0 then
                                    let
                                      val triA = Geom3d.triangleArea3 (pi, Vector.sub (pts3d, m), pj)
                                      val c = c1 + c2 + triA
                                    in
                                      if c < bestC then tryM (m + 1, c, m)
                                      else tryM (m + 1, bestC, bestM)
                                    end
                                  else tryM (m + 1, bestC, bestM)
                                end
                            val (bestC, bestM) = tryM (i + 1, inf, ~1)
                          in
                            Array.update (cost, idx (i, j), bestC);
                            Array.update (mid, idx (i, j), bestM)
                          end
                        else ();
                        runI (i + 1)
                      end
                in
                  runI 0;
                  runLen (len + 1)
                end
            val () = runLen 2
          in
            if Real.isFinite (Array.sub (cost, idx (0, k - 1))) andalso Array.sub (mid, idx (0, k - 1)) >= 0 then
              let
                fun emit (i, j, acc) =
                  if j - i < 2 then acc
                  else
                    let
                      val m = Array.sub (mid, idx (i, j))
                      val acc1 = if m - i >= 2 then emit (i, m, acc) else acc
                      val acc2 = (i, m, j) :: acc1
                    in
                      if j - m >= 2 then emit (m, j, acc2) else acc2
                    end
              in
                List.rev (emit (0, k - 1, []))
              end
            else earcutFace (pm, f, startC, k)
          end
      end

  fun toMesh (mode : triangulate_mode) (pm : t) : Mesh.t =
    let
      val fc = faceCount pm
    in
      if fc = 0 then Mesh.withName (Mesh.empty, #name pm)
      else
        let
          val table = CornerTable.new (cornerCount pm)
          val outPos = DynArray.new (Int.max (64, vertexCount pm * 3), 0.0)
          val outNorm =
            case (#normals pm, #faceNormals pm) of
              (SOME _, SOME _) => SOME (DynArray.new (Int.max (64, vertexCount pm * 3), 0.0))
            | _ => NONE
          val outUv =
            case (#texcoords pm, #faceTexcoords pm) of
              (SOME _, SOME _) => SOME (DynArray.new (Int.max (64, vertexCount pm * 2), 0.0))
            | _ => NONE
          val outCol =
            case (#colors pm, #faceColors pm) of
              (SOME _, SOME _) => SOME (DynArray.new (Int.max (64, vertexCount pm * 4), 0.0))
            | _ => NONE
          val outIdx = DynArray.new (fc * 3, 0)
          val outMat = Option.map (fn _ => DynArray.new (fc, 0)) (#faceMaterialIds pm)
          val nextVert = ref 0

          val ps = #positions pm
          val fp = #facePositions pm
          fun getOrAddCorner c =
            let
              val pi = Vector.sub (fp, c)
              val ni = case #faceNormals pm of SOME fnv => Vector.sub (fnv, c) | NONE => ~1
              val ui = case #faceTexcoords pm of SOME ftv => Vector.sub (ftv, c) | NONE => ~1
              val ci = case #faceColors pm of SOME fcv => Vector.sub (fcv, c) | NONE => ~1
              val key = (pi, ni, ui, ci)
            in
              case CornerTable.find (table, key) of
                SOME v => v
              | NONE =>
                  let
                    val v = !nextVert
                  in
                    nextVert := v + 1;
                    CornerTable.insert (table, key, v);
                    DynArray.push (outPos, RealVector.sub (ps, 3 * pi));
                    DynArray.push (outPos, RealVector.sub (ps, 3 * pi + 1));
                    DynArray.push (outPos, RealVector.sub (ps, 3 * pi + 2));
                    (case (outNorm, #normals pm) of
                       (SOME dst, SOME src) =>
                         (DynArray.push (dst, RealVector.sub (src, 3 * ni));
                          DynArray.push (dst, RealVector.sub (src, 3 * ni + 1));
                          DynArray.push (dst, RealVector.sub (src, 3 * ni + 2)))
                     | _ => ());
                    (case (outUv, #texcoords pm) of
                       (SOME dst, SOME src) =>
                         (DynArray.push (dst, RealVector.sub (src, 2 * ui));
                          DynArray.push (dst, RealVector.sub (src, 2 * ui + 1)))
                     | _ => ());
                    (case (outCol, #colors pm) of
                       (SOME dst, SOME src) =>
                         (DynArray.push (dst, RealVector.sub (src, 4 * ci));
                          DynArray.push (dst, RealVector.sub (src, 4 * ci + 1));
                          DynArray.push (dst, RealVector.sub (src, 4 * ci + 2));
                          DynArray.push (dst, RealVector.sub (src, 4 * ci + 3)))
                     | _ => ());
                    v
                  end
            end

          val offs = #faceOffsets pm
          fun loopF f =
            if f >= fc then ()
            else
              let
                val a = Vector.sub (offs, f)
                val b = Vector.sub (offs, f + 1)
                val k = b - a
                val tris =
                  if k = 3 then [(0, 1, 2)]
                  else
                    case mode of
                      Fan => List.tabulate (k - 2, fn i => (0, i + 1, i + 2))
                    | Earcut => earcutFace (pm, f, a, k)
                    | MinArea => minAreaFace (pm, f, a, k)
                val matId = case #faceMaterialIds pm of SOME fm => Vector.sub (fm, f) | NONE => 0
              in
                List.app (fn (c0, c1, c2) =>
                  (DynArray.push (outIdx, getOrAddCorner (a + c0));
                   DynArray.push (outIdx, getOrAddCorner (a + c1));
                   DynArray.push (outIdx, getOrAddCorner (a + c2));
                   case outMat of SOME mArr => DynArray.push (mArr, matId) | NONE => ())) tris;
                loopF (f + 1)
              end
          val () = loopF 0
          fun toRV d = RealVector.tabulate (DynArray.length d, fn i => DynArray.sub (d, i))
        in
          Mesh.fromRaw {
            name = #name pm,
            positions = toRV outPos,
            indices = DynArray.toVector outIdx,
            normals = Option.map toRV outNorm,
            tangents = NONE,
            texcoords0 = Option.map toRV outUv,
            texcoords1 = NONE,
            colors = Option.map toRV outCol,
            joints = NONE,
            weights = NONE,
            materialIds = Option.map DynArray.toVector outMat,
            morphTargets = Vector.fromList [],
            customVertexAttrs = [],
            customFaceAttrs = []
          }
        end
    end
end
