(* Surface Area Heuristic (SAH) and Morton LBVH Bounding Volume Hierarchy for
   watertight ray-triangle intersection, closest-point queries, generalized
   winding-number signed distance, frustum culling, and BVH-vs-BVH overlap. *)

(* Implements: MESH_BVH *)
structure MeshBvh :> MESH_BVH =
struct
  datatype build_mode =
      BinnedSah of {buckets : int, maxLeafSize : int}
    | LbvhMorton of {maxLeafSize : int}

  type bvh_stats = {
    triangleCount : int,
    nodeCount : int,
    leafCount : int,
    maxDepth : int,
    sahCost : real
  }

  type ray_hit = {
    triIndex : int,
    t : real,
    u : real,
    v : real,
    point : Geom3d.point3,
    geometricNormal : Geom3d.vec3,
    shadingNormal : Geom3d.vec3,
    frontFace : bool
  }

  type closest_hit = {
    triIndex : int,
    point : Geom3d.point3,
    bary : real * real * real,
    dist : real,
    normal : Geom3d.vec3
  }

  datatype node_data =
      NodeLeaf of int * int
    | NodeInternal of int * int

  type bvh_node = {
    box : Geom3d.box3,
    depth : int,
    areaNormal : Geom3d.vec3,
    totalArea : real,
    centroid : Geom3d.point3,
    maxRadius : real,
    data : node_data
  }

  type t = {
    mesh : Mesh.t,
    triCount : int,
    triBounds : Geom3d.box3 vector,
    triOrder : int vector,
    nodes : bvh_node vector,
    rootBounds : Geom3d.bbox3,
    stats : bvh_stats
  }

  val defaultMode : build_mode = BinnedSah {buckets = 16, maxLeafSize = 4}

  (* ---- Numeric and geometric helpers ---- *)

  fun isFinitePt3 ({x, y, z} : Geom3d.point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun isFiniteBox3 ({minX, minY, minZ, maxX, maxY, maxZ} : Geom3d.box3) : bool =
    Real.isFinite minX andalso Real.isFinite minY andalso Real.isFinite minZ
    andalso Real.isFinite maxX andalso Real.isFinite maxY andalso Real.isFinite maxZ
    andalso minX <= maxX andalso minY <= maxY andalso minZ <= maxZ

  fun isFiniteMat4 (m : Geom3d.mat4) : bool =
    let
      val cols = Geom3d.toCols4 m
      fun loop i =
        if i >= 16 then true
        else if Real.isFinite (Vector.sub (cols, i)) then loop (i + 1)
        else false
    in
      loop 0
    end

  fun unionBoxPair (a : Geom3d.box3, b : Geom3d.box3) : Geom3d.box3 = {
    minX = Real.min (#minX a, #minX b),
    minY = Real.min (#minY a, #minY b),
    minZ = Real.min (#minZ a, #minZ b),
    maxX = Real.max (#maxX a, #maxX b),
    maxY = Real.max (#maxY a, #maxY b),
    maxZ = Real.max (#maxZ a, #maxZ b)
  }

  fun boxOverlaps (a : Geom3d.box3, b : Geom3d.box3) : bool =
    #minX a <= #maxX b andalso #maxX a >= #minX b
    andalso #minY a <= #maxY b andalso #maxY a >= #minY b
    andalso #minZ a <= #maxZ b andalso #maxZ a >= #minZ b

  fun boxDistSq ({x, y, z} : Geom3d.point3, b : Geom3d.box3) : real =
    let
      val dx = if x < #minX b then #minX b - x else if x > #maxX b then x - #maxX b else 0.0
      val dy = if y < #minY b then #minY b - y else if y > #maxY b then y - #maxY b else 0.0
      val dz = if z < #minZ b then #minZ b - z else if z > #maxZ b then z - #maxZ b else 0.0
    in
      dx * dx + dy * dy + dz * dz
    end

  fun boxRadius (b : Geom3d.box3) : real =
    let
      val dx = #maxX b - #minX b
      val dy = #maxY b - #minY b
      val dz = #maxZ b - #minZ b
    in
      0.5 * Geom3d.norm3 {dx = dx, dy = dy, dz = dz}
    end

  fun triBoxOf (p0 : Geom3d.point3, p1 : Geom3d.point3, p2 : Geom3d.point3) : Geom3d.box3 = {
    minX = Real.min (#x p0, Real.min (#x p1, #x p2)),
    minY = Real.min (#y p0, Real.min (#y p1, #y p2)),
    minZ = Real.min (#z p0, Real.min (#z p1, #z p2)),
    maxX = Real.max (#x p0, Real.max (#x p1, #x p2)),
    maxY = Real.max (#y p0, Real.max (#y p1, #y p2)),
    maxZ = Real.max (#z p0, Real.max (#z p1, #z p2))
  }

  fun triCentroidOf (p0 : Geom3d.point3, p1 : Geom3d.point3, p2 : Geom3d.point3) : Geom3d.point3 =
    let val k = 1.0 / 3.0
    in {
      x = (#x p0 + #x p1 + #x p2) * k,
      y = (#y p0 + #y p1 + #y p2) * k,
      z = (#z p0 + #z p1 + #z p2) * k
    }
    end

  fun coordPt (p : Geom3d.point3, axis : int) : real =
    case axis of
      0 => #x p
    | 1 => #y p
    | _ => #z p

  fun boxAxisSpan (b : Geom3d.box3, axis : int) : real * real =
    case axis of
      0 => (#minX b, #maxX b)
    | 1 => (#minY b, #maxY b)
    | _ => (#minZ b, #maxZ b)

  fun interpBaryPt (p0 : Geom3d.point3, p1 : Geom3d.point3, p2 : Geom3d.point3,
                    w : real, u : real, v : real) : Geom3d.point3 = {
    x = w * #x p0 + u * #x p1 + v * #x p2,
    y = w * #y p0 + u * #y p1 + v * #y p2,
    z = w * #z p0 + u * #z p1 + v * #z p2
  }

  fun isZeroVec3 (v : Geom3d.vec3) : bool =
    Real.== (#dx v, 0.0) andalso Real.== (#dy v, 0.0) andalso Real.== (#dz v, 0.0)

  fun safeUnitTriNormal (p0 : Geom3d.point3, p1 : Geom3d.point3, p2 : Geom3d.point3) : Geom3d.vec3 =
    let
      val e1 = Geom3d.normalize3 (Geom3d.diff3 (p1, p0))
      val e2 = Geom3d.normalize3 (Geom3d.diff3 (p2, p0))
    in
      Geom3d.normalize3 (Geom3d.cross3 (e1, e2))
    end

  fun interpShadingNormal (nsOpt : RealVector.vector option,
                           i0 : int, i1 : int, i2 : int,
                           w : real, u : real, v : real,
                           fallback : Geom3d.vec3) : Geom3d.vec3 =
    case nsOpt of
      NONE => fallback
    | SOME ns =>
        let
          val b0 = 3 * i0
          val b1 = 3 * i1
          val b2 = 3 * i2
          val nx = w * RealVector.sub (ns, b0) + u * RealVector.sub (ns, b1) + v * RealVector.sub (ns, b2)
          val ny = w * RealVector.sub (ns, b0 + 1) + u * RealVector.sub (ns, b1 + 1) + v * RealVector.sub (ns, b2 + 1)
          val nz = w * RealVector.sub (ns, b0 + 2) + u * RealVector.sub (ns, b1 + 2) + v * RealVector.sub (ns, b2 + 2)
          val n = Geom3d.normalize3 {dx = nx, dy = ny, dz = nz}
        in
          if isZeroVec3 n then fallback else n
        end

  (* ---- Morton 30-bit encoding ---- *)

  fun expandBits10 (x : int) : Word32.word =
    let
      val v = Word32.andb (Word32.fromInt x, 0wx3FF)
      val v = Word32.andb (Word32.orb (v, Word32.<< (v, 0w16)), 0wx030000FF)
      val v = Word32.andb (Word32.orb (v, Word32.<< (v, 0w8)),  0wx0300F00F)
      val v = Word32.andb (Word32.orb (v, Word32.<< (v, 0w4)),  0wx030C30C3)
      val v = Word32.andb (Word32.orb (v, Word32.<< (v, 0w2)),  0wx09249249)
    in
      v
    end

  fun clampInt (lo : int, hi : int, x : int) : int =
    if x < lo then lo else if x > hi then hi else x

  fun safeFrac (v : real, lo : real, hi : real) : real =
    let val span = hi - lo
    in
      if Real.isFinite span then
        if span <= 0.0 then 0.5
        else
          let val r = (v - lo) / span
          in if Real.isFinite r then r else 0.5 end
      else
        let val halfSpan = hi * 0.5 - lo * 0.5
        in
          if halfSpan <= 0.0 orelse not (Real.isFinite halfSpan) then 0.5
          else
            let val r = (v * 0.5 - lo * 0.5) / halfSpan
            in if Real.isFinite r then r else 0.5 end
        end
    end

  fun safeBinIndex (t : real, maxBin : int) : int =
    if not (Real.isFinite t) orelse t <= 0.0 then 0
    else if t >= Real.fromInt maxBin then maxBin
    else clampInt (0, maxBin, Real.floor t)

  fun morton30 (c : Geom3d.point3, cBox : Geom3d.box3) : Word32.word =
    let
      val nx = safeFrac (#x c, #minX cBox, #maxX cBox)
      val ny = safeFrac (#y c, #minY cBox, #maxY cBox)
      val nz = safeFrac (#z c, #minZ cBox, #maxZ cBox)
      val ix = safeBinIndex (nx * 1023.0, 1023)
      val iy = safeBinIndex (ny * 1023.0, 1023)
      val iz = safeBinIndex (nz * 1023.0, 1023)
    in
      Word32.orb (Word32.<< (expandBits10 ix, 0w2),
        Word32.orb (Word32.<< (expandBits10 iy, 0w1), expandBits10 iz))
    end

  (* ---- Build ---- *)

  fun buildWithLimits (limits : MeshLimits.limits) (mode : build_mode) (m : Mesh.t) : t =
    let
      val () = MeshLimits.validate limits
      val triCount = Mesh.triangleCount m
      val maxDepthRaw = #maxBvhDepth limits
      val () = MeshLimits.checkTriangles (limits, triCount)
      val () =
        if maxDepthRaw < 0 then
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_BVH_DEPTH",
            "maxBvhDepth (" ^ Int.toString maxDepthRaw ^ ") must be non-negative")
        else ()
      val maxDepth = Int.min (maxDepthRaw, 256)
    in
      if triCount = 0 then
        {
          mesh = m,
          triCount = 0,
          triBounds = Vector.fromList [],
          triOrder = Vector.fromList [],
          nodes = Vector.fromList [],
          rootBounds = Geom3d.EmptyBox3,
          stats = {
            triangleCount = 0,
            nodeCount = 0,
            leafCount = 0,
            maxDepth = 0,
            sahCost = 0.0
          }
        }
      else
        let
          val pos = Mesh.positions m
          val idxs = Mesh.indices m
          fun getPt v =
            let val b = 3 * v
            in {
              x = RealVector.sub (pos, b),
              y = RealVector.sub (pos, b + 1),
              z = RealVector.sub (pos, b + 2)
            }
            end
          val triBoundsArr = Array.tabulate (triCount, fn t =>
            let
              val b = 3 * t
              val p0 = getPt (Vector.sub (idxs, b))
              val p1 = getPt (Vector.sub (idxs, b + 1))
              val p2 = getPt (Vector.sub (idxs, b + 2))
            in
              triBoxOf (p0, p1, p2)
            end)
          val triCentroidsArr = Array.tabulate (triCount, fn t =>
            let
              val b = 3 * t
              val p0 = getPt (Vector.sub (idxs, b))
              val p1 = getPt (Vector.sub (idxs, b + 1))
              val p2 = getPt (Vector.sub (idxs, b + 2))
            in
              triCentroidOf (p0, p1, p2)
            end)
          val triAreaVecArr = Array.tabulate (triCount, fn t =>
            let
              val b = 3 * t
              val p0 = getPt (Vector.sub (idxs, b))
              val p1 = getPt (Vector.sub (idxs, b + 1))
              val p2 = getPt (Vector.sub (idxs, b + 2))
            in
              Geom3d.scale3 (0.5, Geom3d.triangleNormal3 (p0, p1, p2))
            end)
          val triAreaArr = Array.tabulate (triCount, fn t =>
            Geom3d.norm3 (Array.sub (triAreaVecArr, t)))

          val orderArr = Array.tabulate (triCount, fn i => i)

          fun dummyNode () : bvh_node = {
            box = Array.sub (triBoundsArr, 0),
            depth = 0,
            areaNormal = Geom3d.zeroVec3,
            totalArea = 0.0,
            centroid = Geom3d.origin3,
            maxRadius = 0.0,
            data = NodeLeaf (0, 0)
          }

          val nodesDyn : bvh_node DynArray.t = DynArray.new (Int.max (16, triCount), dummyNode ())

          fun computeRangeBounds (startIdx : int, endIdx : int) : Geom3d.box3 * Geom3d.box3 =
            let
              val t0 = Array.sub (orderArr, startIdx)
              val b0 = Array.sub (triBoundsArr, t0)
              val c0 = Array.sub (triCentroidsArr, t0)
              val cb0 : Geom3d.box3 = {
                minX = #x c0, minY = #y c0, minZ = #z c0,
                maxX = #x c0, maxY = #y c0, maxZ = #z c0
              }
              fun loop (i, bAcc, cbAcc : Geom3d.box3) =
                if i >= endIdx then (bAcc, cbAcc)
                else
                  let
                    val t = Array.sub (orderArr, i)
                    val tb = Array.sub (triBoundsArr, t)
                    val tc = Array.sub (triCentroidsArr, t)
                    val cbNext = {
                      minX = Real.min (#minX cbAcc, #x tc),
                      minY = Real.min (#minY cbAcc, #y tc),
                      minZ = Real.min (#minZ cbAcc, #z tc),
                      maxX = Real.max (#maxX cbAcc, #x tc),
                      maxY = Real.max (#maxY cbAcc, #y tc),
                      maxZ = Real.max (#maxZ cbAcc, #z tc)
                    }
                  in
                    loop (i + 1, unionBoxPair (bAcc, tb), cbNext)
                  end
            in
              loop (startIdx + 1, b0, cb0)
            end

          fun leafSummary (startIdx : int, endIdx : int, box : Geom3d.box3) =
            let
              fun loop (i, ax, ay, az, areaSum) =
                if i >= endIdx then ({dx = ax, dy = ay, dz = az}, areaSum)
                else
                  let
                    val t = Array.sub (orderArr, i)
                    val av = Array.sub (triAreaVecArr, t)
                    val ar = Array.sub (triAreaArr, t)
                  in
                    loop (i + 1, ax + #dx av, ay + #dy av, az + #dz av, areaSum + ar)
                  end
              val (areaN, totalA) = loop (startIdx, 0.0, 0.0, 0.0, 0.0)
            in
              (areaN, totalA, Geom3d.boxCenter3 box, boxRadius box)
            end

          fun longestCentroidAxis (cBox : Geom3d.box3) : int =
            let
              val dx = #maxX cBox - #minX cBox
              val dy = #maxY cBox - #minY cBox
              val dz = #maxZ cBox - #minZ cBox
            in
              if dx >= dy andalso dx >= dz then 0
              else if dy >= dz then 1
              else 2
            end

          fun partitionMedian (startIdx : int, endIdx : int, axis : int) : int =
            let
              val cnt = endIdx - startIdx
            in
              ArraySort.sortSlice (fn (a, b) =>
                Real.compare (coordPt (Array.sub (triCentroidsArr, a), axis),
                              coordPt (Array.sub (triCentroidsArr, b), axis)))
                (orderArr, startIdx, cnt);
              startIdx + cnt div 2
            end

          val leafCountRef = ref 0
          val maxDepthRef = ref 0

          fun buildSah (buckets : int, maxLeafSize : int) : unit =
            let
              val numBuckets = Int.max (2, Int.min (64, buckets))
              val leafCap = Int.max (1, maxLeafSize)
              val bCounts = Array.array (numBuckets, 0)
              val dummyBox = Array.sub (triBoundsArr, 0)
              val bBoxes = Array.array (numBuckets, dummyBox)
              val bHasBox = Array.array (numBuckets, false)
              val leftBoxes = Array.array (numBuckets - 1, dummyBox)
              val leftCounts = Array.array (numBuckets - 1, 0)
              val rightBoxes = Array.array (numBuckets - 1, dummyBox)
              val rightCounts = Array.array (numBuckets - 1, 0)

              fun partitionPivot (startIdx : int, endIdx : int, axis : int,
                                  cMin : real, scale : real, splitBin : int) : int =
                let
                  fun swap (i, j) =
                    if i = j then ()
                    else
                      let val tmp = Array.sub (orderArr, i)
                      in
                        Array.update (orderArr, i, Array.sub (orderArr, j));
                        Array.update (orderArr, j, tmp)
                      end
                  fun go (l, r) =
                    if l > r then l
                    else
                      let
                        val t = Array.sub (orderArr, l)
                        val v = coordPt (Array.sub (triCentroidsArr, t), axis)
                        val b = safeBinIndex ((v - cMin) * scale, numBuckets - 1)
                      in
                        if b <= splitBin then go (l + 1, r)
                        else (swap (l, r); go (l, r - 1))
                      end
                in
                  go (startIdx, endIdx - 1)
                end

              fun evalAxis (startIdx : int, endIdx : int, axis : int,
                            cBox : Geom3d.box3, nodeArea : real)
                  : (real * int * real * real) option =
                let
                  val (cMin, cMax) = boxAxisSpan (cBox, axis)
                  val span = cMax - cMin
                  val scale = if span > 0.0 then Real.fromInt numBuckets / span else 0.0
                  val invNodeArea = if nodeArea > 0.0 then 1.0 / nodeArea else 0.0
                in
                  if span <= 0.0 orelse not (Real.isFinite span)
                     orelse not (Real.isFinite scale) orelse scale <= 0.0
                     orelse nodeArea <= 0.0 orelse not (Real.isFinite nodeArea)
                     orelse not (Real.isFinite invNodeArea) orelse invNodeArea <= 0.0
                  then NONE
                  else
                    let
                      fun clearBuckets k =
                        if k >= numBuckets then ()
                        else (
                          Array.update (bCounts, k, 0);
                          Array.update (bHasBox, k, false);
                          clearBuckets (k + 1)
                        )
                      val () = clearBuckets 0
                      fun fill i =
                        if i >= endIdx then ()
                        else
                          let
                            val t = Array.sub (orderArr, i)
                            val v = coordPt (Array.sub (triCentroidsArr, t), axis)
                            val b = safeBinIndex ((v - cMin) * scale, numBuckets - 1)
                            val tb = Array.sub (triBoundsArr, t)
                            val c = Array.sub (bCounts, b)
                          in
                            Array.update (bCounts, b, c + 1);
                            if Array.sub (bHasBox, b) then
                              Array.update (bBoxes, b, unionBoxPair (Array.sub (bBoxes, b), tb))
                            else (
                              Array.update (bBoxes, b, tb);
                              Array.update (bHasBox, b, true)
                            );
                            fill (i + 1)
                          end
                      val () = fill startIdx

                      fun scanLeft (k, cntAcc, hasAcc, boxAcc) =
                        if k >= numBuckets - 1 then ()
                        else
                          let
                            val c = Array.sub (bCounts, k)
                            val cnt' = cntAcc + c
                            val (has', box') =
                              if not (Array.sub (bHasBox, k)) then (hasAcc, boxAcc)
                              else if hasAcc then (true, unionBoxPair (boxAcc, Array.sub (bBoxes, k)))
                              else (true, Array.sub (bBoxes, k))
                          in
                            Array.update (leftCounts, k, cnt');
                            Array.update (leftBoxes, k, box');
                            scanLeft (k + 1, cnt', has', box')
                          end
                      val () = scanLeft (0, 0, false, dummyBox)

                      fun scanRight (k, cntAcc, hasAcc, boxAcc) =
                        if k < 0 then ()
                        else
                          let
                            val bk = k + 1
                            val c = Array.sub (bCounts, bk)
                            val cnt' = cntAcc + c
                            val (has', box') =
                              if not (Array.sub (bHasBox, bk)) then (hasAcc, boxAcc)
                              else if hasAcc then (true, unionBoxPair (boxAcc, Array.sub (bBoxes, bk)))
                              else (true, Array.sub (bBoxes, bk))
                          in
                            Array.update (rightCounts, k, cnt');
                            Array.update (rightBoxes, k, box');
                            scanRight (k - 1, cnt', has', box')
                          end
                      val () = scanRight (numBuckets - 2, 0, false, dummyBox)

                      fun findBest (k, bestCost, bestBin) =
                        if k >= numBuckets - 1 then (bestCost, bestBin)
                        else
                          let
                            val lc = Array.sub (leftCounts, k)
                            val rc = Array.sub (rightCounts, k)
                          in
                            if lc = 0 orelse rc = 0 then
                              findBest (k + 1, bestCost, bestBin)
                            else
                              let
                                val la = Geom3d.boxSurfaceArea3 (Array.sub (leftBoxes, k))
                                val ra = Geom3d.boxSurfaceArea3 (Array.sub (rightBoxes, k))
                                val cost = 0.125 + (Real.fromInt lc * la + Real.fromInt rc * ra) * invNodeArea
                              in
                                if cost < bestCost then findBest (k + 1, cost, k)
                                else findBest (k + 1, bestCost, bestBin)
                              end
                          end
                      val (bestCost, bestBin) = findBest (0, Real.posInf, ~1)
                    in
                      if bestBin < 0 then NONE
                      else SOME (bestCost, bestBin, cMin, scale)
                    end
                end

              fun buildNode (startIdx : int, endIdx : int, depth : int) : int =
                let
                  val nodeIdx = DynArray.length nodesDyn
                  val () = DynArray.push (nodesDyn, dummyNode ())
                  val () = if depth > !maxDepthRef then maxDepthRef := depth else ()
                  val count = endIdx - startIdx
                  val (box, cBox) = computeRangeBounds (startIdx, endIdx)
                in
                  if count <= leafCap orelse depth >= maxDepth then
                    let
                      val (areaN, totalA, cent, rad) = leafSummary (startIdx, endIdx, box)
                    in
                      leafCountRef := !leafCountRef + 1;
                      DynArray.update (nodesDyn, nodeIdx, {
                        box = box,
                        depth = depth,
                        areaNormal = areaN,
                        totalArea = totalA,
                        centroid = cent,
                        maxRadius = rad,
                        data = NodeLeaf (startIdx, count)
                      });
                      nodeIdx
                    end
                  else
                    let
                      val nodeArea = Geom3d.boxSurfaceArea3 box
                      fun pickBest (ax, best) =
                        if ax >= 3 then best
                        else
                          case evalAxis (startIdx, endIdx, ax, cBox, nodeArea) of
                            NONE => pickBest (ax + 1, best)
                          | SOME (c, bin, cMin, scale) =>
                              case best of
                                NONE => pickBest (ax + 1, SOME (ax, c, bin, cMin, scale))
                              | SOME (_, bc, _, _, _) =>
                                  if c < bc then pickBest (ax + 1, SOME (ax, c, bin, cMin, scale))
                                  else pickBest (ax + 1, best)
                      val bestSah = pickBest (0, NONE)
                      val leafCost = Real.fromInt count
                      val splitOpt =
                        case bestSah of
                          SOME (ax, cost, bin, cMin, scale) =>
                            if cost < leafCost orelse count > leafCap then
                              let val mid = partitionPivot (startIdx, endIdx, ax, cMin, scale, bin)
                              in
                                if mid > startIdx andalso mid < endIdx then SOME mid
                                else SOME (partitionMedian (startIdx, endIdx, longestCentroidAxis cBox))
                              end
                            else NONE
                        | NONE =>
                            if count > leafCap then
                              SOME (partitionMedian (startIdx, endIdx, longestCentroidAxis cBox))
                            else NONE
                    in
                      case splitOpt of
                        NONE =>
                          let
                            val (areaN, totalA, cent, rad) = leafSummary (startIdx, endIdx, box)
                          in
                            leafCountRef := !leafCountRef + 1;
                            DynArray.update (nodesDyn, nodeIdx, {
                              box = box,
                              depth = depth,
                              areaNormal = areaN,
                              totalArea = totalA,
                              centroid = cent,
                              maxRadius = rad,
                              data = NodeLeaf (startIdx, count)
                            });
                            nodeIdx
                          end
                      | SOME mid =>
                          let
                            val leftIdx = buildNode (startIdx, mid, depth + 1)
                            val rightIdx = buildNode (mid, endIdx, depth + 1)
                            val leftN = DynArray.sub (nodesDyn, leftIdx)
                            val rightN = DynArray.sub (nodesDyn, rightIdx)
                            val areaN = Geom3d.addVec3 (#areaNormal leftN, #areaNormal rightN)
                            val totalA = #totalArea leftN + #totalArea rightN
                          in
                            DynArray.update (nodesDyn, nodeIdx, {
                              box = box,
                              depth = depth,
                              areaNormal = areaN,
                              totalArea = totalA,
                              centroid = Geom3d.boxCenter3 box,
                              maxRadius = boxRadius box,
                              data = NodeInternal (leftIdx, rightIdx)
                            });
                            nodeIdx
                          end
                    end
                end
            in
              ignore (buildNode (0, triCount, 0))
            end

          fun buildMorton (maxLeafSize : int) : unit =
            let
              val leafCap = Int.max (1, maxLeafSize)
              val (_, cBox) = computeRangeBounds (0, triCount)
              val pairs = Array.tabulate (triCount, fn t =>
                (morton30 (Array.sub (triCentroidsArr, t), cBox), t))
              val () = ArraySort.sort (fn ((m1, t1), (m2, t2)) =>
                case Word32.compare (m1, m2) of
                  EQUAL => Int.compare (t1, t2)
                | ord => ord) pairs
              val codesArr = Array.tabulate (triCount, fn i =>
                let val (mc, t) = Array.sub (pairs, i)
                in Array.update (orderArr, i, t); mc end)

              fun findHighestDiffBit (a : Word32.word, b : Word32.word) : int =
                let
                  val diff = Word32.xorb (a, b)
                  fun loop bit =
                    if bit < 0 then ~1
                    else if Word32.andb (diff, Word32.<< (0wx1, Word.fromInt bit)) <> 0wx0 then bit
                    else loop (bit - 1)
                in
                  loop 29
                end

              fun findSplit (startIdx : int, endIdx : int) : int =
                let
                  val c0 = Array.sub (codesArr, startIdx)
                  val c1 = Array.sub (codesArr, endIdx - 1)
                in
                  if c0 = c1 then startIdx + (endIdx - startIdx) div 2
                  else
                    let
                      val bit = findHighestDiffBit (c0, c1)
                    in
                      if bit < 0 then startIdx + (endIdx - startIdx) div 2
                      else
                        let
                          val mask = Word32.<< (0wx1, Word.fromInt bit)
                          fun bsearch (lo, hi) =
                            if lo >= hi then lo
                            else
                              let
                                val mid = lo + (hi - lo) div 2
                                val cm = Array.sub (codesArr, mid)
                              in
                                if Word32.andb (cm, mask) = 0wx0 then bsearch (mid + 1, hi)
                                else bsearch (lo, mid)
                              end
                          val s = bsearch (startIdx, endIdx - 1)
                        in
                          if s > startIdx andalso s < endIdx then s
                          else startIdx + (endIdx - startIdx) div 2
                        end
                    end
                end

              fun buildNode (startIdx : int, endIdx : int, depth : int) : int =
                let
                  val nodeIdx = DynArray.length nodesDyn
                  val () = DynArray.push (nodesDyn, dummyNode ())
                  val () = if depth > !maxDepthRef then maxDepthRef := depth else ()
                  val count = endIdx - startIdx
                  val (box, _) = computeRangeBounds (startIdx, endIdx)
                in
                  if count <= leafCap orelse depth >= maxDepth then
                    let
                      val (areaN, totalA, cent, rad) = leafSummary (startIdx, endIdx, box)
                    in
                      leafCountRef := !leafCountRef + 1;
                      DynArray.update (nodesDyn, nodeIdx, {
                        box = box,
                        depth = depth,
                        areaNormal = areaN,
                        totalArea = totalA,
                        centroid = cent,
                        maxRadius = rad,
                        data = NodeLeaf (startIdx, count)
                      });
                      nodeIdx
                    end
                  else
                    let
                      val mid = findSplit (startIdx, endIdx)
                      val leftIdx = buildNode (startIdx, mid, depth + 1)
                      val rightIdx = buildNode (mid, endIdx, depth + 1)
                      val leftN = DynArray.sub (nodesDyn, leftIdx)
                      val rightN = DynArray.sub (nodesDyn, rightIdx)
                      val areaN = Geom3d.addVec3 (#areaNormal leftN, #areaNormal rightN)
                      val totalA = #totalArea leftN + #totalArea rightN
                    in
                      DynArray.update (nodesDyn, nodeIdx, {
                        box = box,
                        depth = depth,
                        areaNormal = areaN,
                        totalArea = totalA,
                        centroid = Geom3d.boxCenter3 box,
                        maxRadius = boxRadius box,
                        data = NodeInternal (leftIdx, rightIdx)
                      });
                      nodeIdx
                    end
                end
            in
              ignore (buildNode (0, triCount, 0))
            end

          val () =
            case mode of
              BinnedSah {buckets, maxLeafSize} => buildSah (buckets, maxLeafSize)
            | LbvhMorton {maxLeafSize} => buildMorton maxLeafSize

          val nodesVec = DynArray.toVector nodesDyn
          val nodeCount = Vector.length nodesVec
          val rootBox = #box (Vector.sub (nodesVec, 0))
          val rootArea = Geom3d.boxSurfaceArea3 rootBox
          val sahCost =
            if rootArea <= 0.0 then Real.fromInt triCount
            else
              let
                val invRootArea = 1.0 / rootArea
                fun sumCost (i, acc) =
                  if i >= nodeCount then acc
                  else
                    let
                      val nd = Vector.sub (nodesVec, i)
                      val relArea = Geom3d.boxSurfaceArea3 (#box nd) * invRootArea
                      val term =
                        case #data nd of
                          NodeLeaf (_, cnt) => relArea * Real.fromInt cnt
                        | NodeInternal _ => 0.125 * relArea
                    in
                      sumCost (i + 1, acc + term)
                    end
              in
                sumCost (0, 0.0)
              end
        in
          {
            mesh = m,
            triCount = triCount,
            triBounds = Array.vector triBoundsArr,
            triOrder = Array.vector orderArr,
            nodes = nodesVec,
            rootBounds = Geom3d.Box3 rootBox,
            stats = {
              triangleCount = triCount,
              nodeCount = nodeCount,
              leafCount = !leafCountRef,
              maxDepth = !maxDepthRef,
              sahCost = sahCost
            }
          }
        end
    end

  fun build (mode : build_mode) (m : Mesh.t) : t =
    buildWithLimits MeshLimits.default mode m

  fun mesh (bvh : t) : Mesh.t = #mesh bvh
  fun bounds (bvh : t) : Geom3d.bbox3 = #rootBounds bvh
  fun stats (bvh : t) : bvh_stats = #stats bvh

  fun nodeBoxes ({maxDepth} : {maxDepth : int}) (bvh : t) : (int * Geom3d.box3) list =
    if maxDepth < 0 orelse #triCount bvh = 0 then []
    else
      let
        val nodes = #nodes bvh
        fun go (idx, acc) =
          let
            val nd = Vector.sub (nodes, idx)
            val d = #depth nd
          in
            if d > maxDepth then acc
            else
              let val acc' = (d, #box nd) :: acc
              in
                case #data nd of
                  NodeLeaf _ => acc'
                | NodeInternal (l, r) => go (r, go (l, acc'))
              end
          end
      in
        List.rev (go (0, []))
      end

  (* ---- Watertight ray queries ---- *)

  fun triVerts (pos : RealVector.vector, idxs : int vector, t : int) =
    let
      val b = 3 * t
      val i0 = Vector.sub (idxs, b)
      val i1 = Vector.sub (idxs, b + 1)
      val i2 = Vector.sub (idxs, b + 2)
      fun pt v =
        let val k = 3 * v
        in {
          x = RealVector.sub (pos, k),
          y = RealVector.sub (pos, k + 1),
          z = RealVector.sub (pos, k + 2)
        }
        end
    in
      (i0, i1, i2, pt i0, pt i1, pt i2)
    end

  fun rayCast ({ray, tMin, tMax, cullBackface} : {
        ray : Geom3d.ray3,
        tMin : real,
        tMax : real,
        cullBackface : bool
      }) (bvh : t) : ray_hit option =
    if #triCount bvh = 0 orelse isZeroVec3 (#dir ray)
       orelse Real.isNan tMin orelse Real.isNan tMax orelse tMin > tMax then
      NONE
    else
      let
        val nodes = #nodes bvh
        val order = #triOrder bvh
        val m = #mesh bvh
        val pos = Mesh.positions m
        val idxs = Mesh.indices m
        val nsOpt = Mesh.normals m
        val rootBox = #box (Vector.sub (nodes, 0))
      in
        case Geom3d.rayBox3 (ray, rootBox, (tMin, tMax)) of
          NONE => NONE
        | SOME _ =>
            let
              fun visit (idx : int, bestT : real, bestHit : (int * real * real * real * bool) option) =
                let
                  val nd = Vector.sub (nodes, idx)
                in
                  case #data nd of
                    NodeLeaf (first, count) =>
                      let
                        val stop = first + count
                        fun scan (k, bt, bh) =
                          if k >= stop then (bt, bh)
                          else
                            let
                              val tIdx = Vector.sub (order, k)
                              val (_, _, _, p0, p1, p2) = triVerts (pos, idxs, tIdx)
                            in
                              case Geom3d.rayTriangle3 {
                                     ray = ray,
                                     v0 = p0, v1 = p1, v2 = p2,
                                     tMin = tMin, tMax = bt,
                                     cullBackface = cullBackface
                                   } of
                                NONE => scan (k + 1, bt, bh)
                              | SOME {t, u, v, frontFace} =>
                                  if t < bt orelse not (isSome bh) then
                                    scan (k + 1, t, SOME (tIdx, t, u, v, frontFace))
                                  else
                                    scan (k + 1, bt, bh)
                            end
                      in
                        scan (first, bestT, bestHit)
                      end
                  | NodeInternal (l, r) =>
                      let
                        val hitL = Geom3d.rayBox3 (ray, #box (Vector.sub (nodes, l)), (tMin, bestT))
                        val hitR = Geom3d.rayBox3 (ray, #box (Vector.sub (nodes, r)), (tMin, bestT))
                      in
                        case (hitL, hitR) of
                          (NONE, NONE) => (bestT, bestHit)
                        | (SOME _, NONE) => visit (l, bestT, bestHit)
                        | (NONE, SOME _) => visit (r, bestT, bestHit)
                        | (SOME (tL, _), SOME (tR, _)) =>
                            let
                              val (firstC, secondC, tSecond) =
                                if tL <= tR then (l, r, tR) else (r, l, tL)
                              val (bt1, bh1) = visit (firstC, bestT, bestHit)
                            in
                              if tSecond <= bt1 then visit (secondC, bt1, bh1)
                              else (bt1, bh1)
                            end
                      end
                end
              val (_, resOpt) = visit (0, tMax, NONE)
            in
              case resOpt of
                NONE => NONE
              | SOME (tIdx, t, u, v, frontFace) =>
                  let
                    val (i0, i1, i2, p0, p1, p2) = triVerts (pos, idxs, tIdx)
                    val w = 1.0 - u - v
                    val gNorm = safeUnitTriNormal (p0, p1, p2)
                    val sNorm = interpShadingNormal (nsOpt, i0, i1, i2, w, u, v, gNorm)
                    val pt = interpBaryPt (p0, p1, p2, w, u, v)
                  in
                    SOME {
                      triIndex = tIdx,
                      t = t,
                      u = u,
                      v = v,
                      point = pt,
                      geometricNormal = gNorm,
                      shadingNormal = sNorm,
                      frontFace = frontFace
                    }
                  end
            end
      end

  fun rayAnyHit ({ray, tMin, tMax, cullBackface} : {
        ray : Geom3d.ray3,
        tMin : real,
        tMax : real,
        cullBackface : bool
      }) (bvh : t) : bool =
    if #triCount bvh = 0 orelse isZeroVec3 (#dir ray)
       orelse Real.isNan tMin orelse Real.isNan tMax orelse tMin > tMax then
      false
    else
      let
        val nodes = #nodes bvh
        val order = #triOrder bvh
        val m = #mesh bvh
        val pos = Mesh.positions m
        val idxs = Mesh.indices m
        fun visit idx =
          let
            val nd = Vector.sub (nodes, idx)
          in
            case Geom3d.rayBox3 (ray, #box nd, (tMin, tMax)) of
              NONE => false
            | SOME _ =>
                case #data nd of
                  NodeLeaf (first, count) =>
                    let
                      val stop = first + count
                      fun scan k =
                        if k >= stop then false
                        else
                          let
                            val tIdx = Vector.sub (order, k)
                            val (_, _, _, p0, p1, p2) = triVerts (pos, idxs, tIdx)
                          in
                            case Geom3d.rayTriangle3 {
                                   ray = ray,
                                   v0 = p0, v1 = p1, v2 = p2,
                                   tMin = tMin, tMax = tMax,
                                   cullBackface = cullBackface
                                 } of
                              SOME _ => true
                            | NONE => scan (k + 1)
                          end
                    in
                      scan first
                    end
                | NodeInternal (l, r) => visit l orelse visit r
          end
      in
        visit 0
      end

  fun rayAllHits ({ray, tMin, tMax, cullBackface} : {
        ray : Geom3d.ray3,
        tMin : real,
        tMax : real,
        cullBackface : bool
      }) (bvh : t) : ray_hit list =
    if #triCount bvh = 0 orelse isZeroVec3 (#dir ray)
       orelse Real.isNan tMin orelse Real.isNan tMax orelse tMin > tMax then
      []
    else
      let
        val nodes = #nodes bvh
        val order = #triOrder bvh
        val m = #mesh bvh
        val pos = Mesh.positions m
        val idxs = Mesh.indices m
        val nsOpt = Mesh.normals m
        fun visit (idx, acc) =
          let
            val nd = Vector.sub (nodes, idx)
          in
            case Geom3d.rayBox3 (ray, #box nd, (tMin, tMax)) of
              NONE => acc
            | SOME _ =>
                case #data nd of
                  NodeLeaf (first, count) =>
                    let
                      val stop = first + count
                      fun scan (k, cur) =
                        if k >= stop then cur
                        else
                          let
                            val tIdx = Vector.sub (order, k)
                            val (i0, i1, i2, p0, p1, p2) = triVerts (pos, idxs, tIdx)
                          in
                            case Geom3d.rayTriangle3 {
                                   ray = ray,
                                   v0 = p0, v1 = p1, v2 = p2,
                                   tMin = tMin, tMax = tMax,
                                   cullBackface = cullBackface
                                 } of
                              NONE => scan (k + 1, cur)
                            | SOME {t, u, v, frontFace} =>
                                let
                                  val w = 1.0 - u - v
                                  val gNorm = safeUnitTriNormal (p0, p1, p2)
                                  val sNorm = interpShadingNormal (nsOpt, i0, i1, i2, w, u, v, gNorm)
                                  val pt = interpBaryPt (p0, p1, p2, w, u, v)
                                  val hit : ray_hit = {
                                    triIndex = tIdx,
                                    t = t,
                                    u = u,
                                    v = v,
                                    point = pt,
                                    geometricNormal = gNorm,
                                    shadingNormal = sNorm,
                                    frontFace = frontFace
                                  }
                                in
                                  scan (k + 1, hit :: cur)
                                end
                          end
                    in
                      scan (first, acc)
                    end
                | NodeInternal (l, r) => visit (r, visit (l, acc))
          end
        val raw = visit (0, [])
      in
        ListSort.sort (fn (a, b) =>
          case Real.compare (#t a, #t b) of
            EQUAL => Int.compare (#triIndex a, #triIndex b)
          | ord => ord) raw
      end

  (* ---- Closest point, generalized winding number, and signed distance ---- *)

  fun closestPointWithin (bvh : t, p : Geom3d.point3, maxDist : real) : closest_hit option =
    if #triCount bvh = 0 orelse not (isFinitePt3 p) orelse Real.isNan maxDist orelse maxDist < 0.0 then
      NONE
    else
      let
        val nodes = #nodes bvh
        val order = #triOrder bvh
        val m = #mesh bvh
        val pos = Mesh.positions m
        val idxs = Mesh.indices m
        val nsOpt = Mesh.normals m
        val maxDistSq = maxDist * maxDist
        val rootBox = #box (Vector.sub (nodes, 0))
      in
        if boxDistSq (p, rootBox) > maxDistSq then NONE
        else
          let
            fun visit (idx, bestDistSq, bestHit) =
              let
                val nd = Vector.sub (nodes, idx)
              in
                case #data nd of
                  NodeLeaf (first, count) =>
                    let
                      val stop = first + count
                      fun scan (k, bd2, bh) =
                        if k >= stop then (bd2, bh)
                        else
                          let
                            val tIdx = Vector.sub (order, k)
                            val (_, _, _, p0, p1, p2) = triVerts (pos, idxs, tIdx)
                            val {point, bary, distSq} = Geom3d.closestPointTriangle3 ((p0, p1, p2), p)
                          in
                            if distSq < bd2 orelse (not (isSome bh) andalso distSq <= bd2) then
                              scan (k + 1, distSq, SOME (tIdx, point, bary, distSq))
                            else
                              scan (k + 1, bd2, bh)
                          end
                    in
                      scan (first, bestDistSq, bestHit)
                    end
                | NodeInternal (l, r) =>
                    let
                      val d2L = boxDistSq (p, #box (Vector.sub (nodes, l)))
                      val d2R = boxDistSq (p, #box (Vector.sub (nodes, r)))
                      val (c1, d1, c2, d2) =
                        if d2L <= d2R then (l, d2L, r, d2R) else (r, d2R, l, d2L)
                      val (bd1, bh1) =
                        if d1 < bestDistSq orelse (not (isSome bestHit) andalso d1 <= bestDistSq) then
                          visit (c1, bestDistSq, bestHit)
                        else
                          (bestDistSq, bestHit)
                    in
                      if d2 < bd1 orelse (not (isSome bh1) andalso d2 <= bd1) then
                        visit (c2, bd1, bh1)
                      else
                        (bd1, bh1)
                    end
              end
            val (_, resOpt) = visit (0, maxDistSq, NONE)
          in
            case resOpt of
              NONE => NONE
            | SOME (tIdx, pt, bary as (u, v, w), distSq) =>
                let
                  val (i0, i1, i2, p0, p1, p2) = triVerts (pos, idxs, tIdx)
                  val gNorm = safeUnitTriNormal (p0, p1, p2)
                  val n = interpShadingNormal (nsOpt, i0, i1, i2, u, v, w, gNorm)
                in
                  SOME {
                    triIndex = tIdx,
                    point = pt,
                    bary = bary,
                    dist = Math.sqrt distSq,
                    normal = n
                  }
                end
          end
      end

  fun closestPoint (bvh : t, p : Geom3d.point3) : closest_hit option =
    closestPointWithin (bvh, p, Real.posInf)

  fun triSolidAngle (px : real, py : real, pz : real,
                     pos : RealVector.vector, idxs : int vector, t : int) : real =
    let
      val b = 3 * t
      val k0 = 3 * Vector.sub (idxs, b)
      val k1 = 3 * Vector.sub (idxs, b + 1)
      val k2 = 3 * Vector.sub (idxs, b + 2)
      val a = Geom3d.normalize3 {
        dx = RealVector.sub (pos, k0) - px,
        dy = RealVector.sub (pos, k0 + 1) - py,
        dz = RealVector.sub (pos, k0 + 2) - pz
      }
      val bv = Geom3d.normalize3 {
        dx = RealVector.sub (pos, k1) - px,
        dy = RealVector.sub (pos, k1 + 1) - py,
        dz = RealVector.sub (pos, k1 + 2) - pz
      }
      val c = Geom3d.normalize3 {
        dx = RealVector.sub (pos, k2) - px,
        dy = RealVector.sub (pos, k2 + 1) - py,
        dz = RealVector.sub (pos, k2 + 2) - pz
      }
    in
      if isZeroVec3 a orelse isZeroVec3 bv orelse isZeroVec3 c then 0.0
      else
        let
          val ax = #dx a val ay = #dy a val az = #dz a
          val bx = #dx bv val by = #dy bv val bz = #dz bv
          val cx = #dx c val cy = #dy c val cz = #dz c
          val det = ax * (by * cz - bz * cy) - ay * (bx * cz - bz * cx) + az * (bx * cy - by * cx)
          val ab = ax * bx + ay * by + az * bz
          val bc = bx * cx + by * cy + bz * cz
          val ca = cx * ax + cy * ay + cz * az
          val denom = 1.0 + ab + bc + ca
        in
          if Real.== (det, 0.0) andalso Real.== (denom, 0.0) then 0.0
          else 2.0 * Math.atan2 (det, denom)
        end
    end

  fun windingNumber (bvh : t, p : Geom3d.point3) : real =
    if #triCount bvh = 0 orelse not (isFinitePt3 p) then 0.0
    else
      let
        val nodes = #nodes bvh
        val order = #triOrder bvh
        val m = #mesh bvh
        val pos = Mesh.positions m
        val idxs = Mesh.indices m
        val px = #x p
        val py = #y p
        val pz = #z p
        fun visit (idx : int) : real =
          let
            val nd = Vector.sub (nodes, idx)
            val c = #centroid nd
            val dx = #x c - px
            val dy = #y c - py
            val dz = #z c - pz
            val d = Geom3d.norm3 {dx = dx, dy = dy, dz = dz}
            val d3 = d * d * d
            val r = #maxRadius nd
            val ta = #totalArea nd
            val an = #areaNormal nd
          in
            if d > 0.0 andalso Real.isFinite d3 andalso d3 > 0.0
               andalso Real.isFinite r andalso Real.isFinite ta
               andalso Real.isFinite (#dx an) andalso Real.isFinite (#dy an) andalso Real.isFinite (#dz an)
               andalso r < 1.0e~5 * d
               andalso (ta * r) < 1.0e~14 * Math.pi * d3
            then
              let val num = dx * #dx an + dy * #dy an + dz * #dz an
              in
                if Real.isFinite num then num / d3
                else
                  case #data nd of
                    NodeLeaf (first, count) =>
                      let
                        val stop = first + count
                        fun scan (k, acc) =
                          if k >= stop then acc
                          else scan (k + 1, acc + triSolidAngle (px, py, pz, pos, idxs, Vector.sub (order, k)))
                      in
                        scan (first, 0.0)
                      end
                  | NodeInternal (l, rChild) => visit l + visit rChild
              end
            else
              case #data nd of
                NodeLeaf (first, count) =>
                  let
                    val stop = first + count
                    fun scan (k, acc) =
                      if k >= stop then acc
                      else scan (k + 1, acc + triSolidAngle (px, py, pz, pos, idxs, Vector.sub (order, k)))
                  in
                    scan (first, 0.0)
                  end
              | NodeInternal (l, rChild) => visit l + visit rChild
          end
      in
        visit 0 / (4.0 * Math.pi)
      end

  fun signedDistance (bvh : t, p : Geom3d.point3) : real =
    case closestPoint (bvh, p) of
      NONE => Real.posInf
    | SOME {dist, ...} =>
        if Real.== (dist, 0.0) then 0.0
        else if windingNumber (bvh, p) >= 0.5 then ~dist
        else dist

  fun pointInMesh (bvh : t, p : Geom3d.point3) : bool =
    windingNumber (bvh, p) >= 0.5

  (* ---- Spatial range queries ---- *)

  fun queryBox (bvh : t, box : Geom3d.box3) : int list =
    if #triCount bvh = 0 orelse not (isFiniteBox3 box) then []
    else
      let
        val nodes = #nodes bvh
        val order = #triOrder bvh
        val tBounds = #triBounds bvh
        fun visit (idx, acc) =
          let
            val nd = Vector.sub (nodes, idx)
          in
            if not (boxOverlaps (#box nd, box)) then acc
            else
              case #data nd of
                NodeLeaf (first, count) =>
                  let
                    val stop = first + count
                    fun scan (k, cur) =
                      if k >= stop then cur
                      else
                        let val tIdx = Vector.sub (order, k)
                        in
                          if boxOverlaps (Vector.sub (tBounds, tIdx), box) then
                            scan (k + 1, tIdx :: cur)
                          else
                            scan (k + 1, cur)
                        end
                  in
                    scan (first, acc)
                  end
              | NodeInternal (l, r) => visit (r, visit (l, acc))
          end
      in
        ListSort.sort Int.compare (visit (0, []))
      end

  fun querySphere (bvh : t, center : Geom3d.point3, radius : real) : int list =
    if #triCount bvh = 0 orelse not (isFinitePt3 center)
       orelse Real.isNan radius orelse radius < 0.0
    then []
    else
      let
        val nodes = #nodes bvh
        val order = #triOrder bvh
        val m = #mesh bvh
        val pos = Mesh.positions m
        val idxs = Mesh.indices m
        val r2 = radius * radius
        fun visit (idx, acc) =
          let
            val nd = Vector.sub (nodes, idx)
          in
            if boxDistSq (center, #box nd) > r2 then acc
            else
              case #data nd of
                NodeLeaf (first, count) =>
                  let
                    val stop = first + count
                    fun scan (k, cur) =
                      if k >= stop then cur
                      else
                        let
                          val tIdx = Vector.sub (order, k)
                          val (_, _, _, p0, p1, p2) = triVerts (pos, idxs, tIdx)
                          val {distSq, ...} = Geom3d.closestPointTriangle3 ((p0, p1, p2), center)
                        in
                          if distSq <= r2 then scan (k + 1, tIdx :: cur)
                          else scan (k + 1, cur)
                        end
                  in
                    scan (first, acc)
                  end
              | NodeInternal (l, r) => visit (r, visit (l, acc))
          end
      in
        ListSort.sort Int.compare (visit (0, []))
      end

  fun extractFrustumPlanes (vp : Geom3d.mat4) : (real * real * real * real) list =
    let
      val c = Geom3d.toCols4 vp
      fun sub i = Vector.sub (c, i)
      val r0a = sub 0 val r0b = sub 4 val r0c = sub 8  val r0d = sub 12
      val r1a = sub 1 val r1b = sub 5 val r1c = sub 9  val r1d = sub 13
      val r2a = sub 2 val r2b = sub 6 val r2c = sub 10 val r2d = sub 14
      val r3a = sub 3 val r3b = sub 7 val r3c = sub 11 val r3d = sub 15
    in
      [
        (r3a + r0a, r3b + r0b, r3c + r0c, r3d + r0d),
        (r3a - r0a, r3b - r0b, r3c - r0c, r3d - r0d),
        (r3a + r1a, r3b + r1b, r3c + r1c, r3d + r1d),
        (r3a - r1a, r3b - r1b, r3c - r1c, r3d - r1d),
        (r3a + r2a, r3b + r2b, r3c + r2c, r3d + r2d),
        (r3a - r2a, r3b - r2b, r3c - r2c, r3d - r2d)
      ]
    end

  fun boxInFrustum (planes : (real * real * real * real) list, box : Geom3d.box3) : bool =
    let
      fun testPlane [] = true
        | testPlane ((a, b, c, d) :: rest) =
            let
              val px = if a >= 0.0 then #maxX box else #minX box
              val py = if b >= 0.0 then #maxY box else #minY box
              val pz = if c >= 0.0 then #maxZ box else #minZ box
            in
              if a * px + b * py + c * pz + d < ~1.0e~12 then false
              else testPlane rest
            end
    in
      testPlane planes
    end

  fun queryFrustum (bvh : t, viewProj : Geom3d.mat4) : int list =
    if #triCount bvh = 0 orelse not (isFiniteMat4 viewProj) then []
    else
      let
        val planes = extractFrustumPlanes viewProj
        val nodes = #nodes bvh
        val order = #triOrder bvh
        val tBounds = #triBounds bvh
        fun visit (idx, acc) =
          let
            val nd = Vector.sub (nodes, idx)
          in
            if not (boxInFrustum (planes, #box nd)) then acc
            else
              case #data nd of
                NodeLeaf (first, count) =>
                  let
                    val stop = first + count
                    fun scan (k, cur) =
                      if k >= stop then cur
                      else
                        let val tIdx = Vector.sub (order, k)
                        in
                          if boxInFrustum (planes, Vector.sub (tBounds, tIdx)) then
                            scan (k + 1, tIdx :: cur)
                          else
                            scan (k + 1, cur)
                        end
                  in
                    scan (first, acc)
                  end
              | NodeInternal (l, r) => visit (r, visit (l, acc))
          end
      in
        ListSort.sort Int.compare (visit (0, []))
      end

  (* ---- Exact triangle-triangle intersection ---- *)

  fun samePt (a : Geom3d.point3, b : Geom3d.point3) : bool =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b) andalso Real.== (#z a, #z b)

  fun triDegenerate (p0 : Geom3d.point3, p1 : Geom3d.point3, p2 : Geom3d.point3) : bool =
    samePt (p0, p1) orelse samePt (p1, p2) orelse samePt (p2, p0)
    orelse isZeroVec3 (safeUnitTriNormal (p0, p1, p2))

  fun projectDropAxis (p : Geom3d.point3, drop : int) : Geom2d.point =
    case drop of
      0 => Geom2d.pt (#y p, #z p)
    | 1 => Geom2d.pt (#z p, #x p)
    | _ => Geom2d.pt (#x p, #y p)

  fun dominantDropAxis (p0 : Geom3d.point3, p1 : Geom3d.point3, p2 : Geom3d.point3) : int =
    let
      val n = safeUnitTriNormal (p0, p1, p2)
      val ax = Real.abs (#dx n)
      val ay = Real.abs (#dy n)
      val az = Real.abs (#dz n)
    in
      if ax >= ay andalso ax >= az then 0
      else if ay >= az then 1
      else 2
    end

  fun ccw2d (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) =
    if Geom2dMesh.orient2d (a, b, c) >= 0.0 then (a, b, c) else (a, c, b)

  fun pointInTri2d (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : bool =
    let
      val (u, v, w) = ccw2d (a, b, c)
    in
      Geom2dMesh.orient2d (u, v, p) >= 0.0
      andalso Geom2dMesh.orient2d (v, w, p) >= 0.0
      andalso Geom2dMesh.orient2d (w, u, p) >= 0.0
    end

  fun triTri2dOverlap (a0, a1, a2, b0, b1, b2) : bool =
    let
      val (p0, p1, p2) = ccw2d (a0, a1, a2)
      val (q0, q1, q2) = ccw2d (b0, b1, b2)
      fun separatedByEdge (e0, e1, v0, v1, v2) =
        Geom2dMesh.orient2d (e0, e1, v0) < 0.0
        andalso Geom2dMesh.orient2d (e0, e1, v1) < 0.0
        andalso Geom2dMesh.orient2d (e0, e1, v2) < 0.0
    in
      not (separatedByEdge (p0, p1, q0, q1, q2)
           orelse separatedByEdge (p1, p2, q0, q1, q2)
           orelse separatedByEdge (p2, p0, q0, q1, q2)
           orelse separatedByEdge (q0, q1, p0, p1, p2)
           orelse separatedByEdge (q1, q2, p0, p1, p2)
           orelse separatedByEdge (q2, q0, p0, p1, p2))
    end

  datatype plane_class =
      AllPos
    | AllNeg
    | AllZero
    | TouchZero of Geom3d.point3
    | EdgeTouch of Geom3d.point3 * Geom3d.point3 * Geom3d.point3 * real
    | Straddle of Geom3d.point3 * Geom3d.point3 * Geom3d.point3 * real

  fun classifyTriAgainstPlane (p : Geom3d.point3, q : Geom3d.point3, r : Geom3d.point3,
                               a : Geom3d.point3, b : Geom3d.point3, c : Geom3d.point3) : plane_class =
    let
      val d0 = Geom3d.orient3d (p, q, r, a)
      val d1 = Geom3d.orient3d (p, q, r, b)
      val d2 = Geom3d.orient3d (p, q, r, c)
    in
      if d0 > 0.0 andalso d1 > 0.0 andalso d2 > 0.0 then AllPos
      else if d0 < 0.0 andalso d1 < 0.0 andalso d2 < 0.0 then AllNeg
      else if Real.== (d0, 0.0) andalso Real.== (d1, 0.0) andalso Real.== (d2, 0.0) then AllZero
      else if Real.== (d0, 0.0) andalso ((d1 > 0.0 andalso d2 > 0.0) orelse (d1 < 0.0 andalso d2 < 0.0)) then
        TouchZero a
      else if Real.== (d1, 0.0) andalso ((d0 > 0.0 andalso d2 > 0.0) orelse (d0 < 0.0 andalso d2 < 0.0)) then
        TouchZero b
      else if Real.== (d2, 0.0) andalso ((d0 > 0.0 andalso d1 > 0.0) orelse (d0 < 0.0 andalso d1 < 0.0)) then
        TouchZero c
      else if Real.== (d1, 0.0) andalso Real.== (d2, 0.0) then
        EdgeTouch (a, b, c, d0)
      else if Real.== (d0, 0.0) andalso Real.== (d2, 0.0) then
        EdgeTouch (b, c, a, d1)
      else if Real.== (d0, 0.0) andalso Real.== (d1, 0.0) then
        EdgeTouch (c, a, b, d2)
      else if (d0 > 0.0 andalso d1 <= 0.0 andalso d2 <= 0.0) orelse (d0 < 0.0 andalso d1 >= 0.0 andalso d2 >= 0.0) then
        Straddle (a, b, c, d0)
      else if (d1 > 0.0 andalso d0 <= 0.0 andalso d2 <= 0.0) orelse (d1 < 0.0 andalso d0 >= 0.0 andalso d2 >= 0.0) then
        Straddle (b, c, a, d1)
      else
        Straddle (c, a, b, d2)
    end

  fun triTriIntersect (a0, a1, a2, b0, b1, b2) : bool =
    if triDegenerate (a0, a1, a2) orelse triDegenerate (b0, b1, b2) then false
    else
      let
        fun straddleCheck (p1, q1, r1, dp1) =
          case classifyTriAgainstPlane (a0, a1, a2, b0, b1, b2) of
            AllPos => false
          | AllNeg => false
          | AllZero => false
          | TouchZero ptB =>
              let val drop = dominantDropAxis (a0, a1, a2)
              in
                pointInTri2d (projectDropAxis (ptB, drop),
                  projectDropAxis (a0, drop), projectDropAxis (a1, drop), projectDropAxis (a2, drop))
              end
          | EdgeTouch (p2, q2, r2, dp2) =>
              let
                val (q1', r1') = if dp2 > 0.0 then (r1, q1) else (q1, r1)
                val (q2', r2') = if dp1 > 0.0 then (r2, q2) else (q2, r2)
              in
                Geom3d.orient3d (p1, q1', p2, q2') >= 0.0
                andalso Geom3d.orient3d (p1, r1', r2', p2) >= 0.0
              end
          | Straddle (p2, q2, r2, dp2) =>
              let
                val (q1', r1') = if dp2 > 0.0 then (r1, q1) else (q1, r1)
                val (q2', r2') = if dp1 > 0.0 then (r2, q2) else (q2, r2)
              in
                Geom3d.orient3d (p1, q1', p2, q2') >= 0.0
                andalso Geom3d.orient3d (p1, r1', r2', p2) >= 0.0
              end
      in
        case classifyTriAgainstPlane (b0, b1, b2, a0, a1, a2) of
          AllPos => false
        | AllNeg => false
        | AllZero =>
            let val drop = dominantDropAxis (b0, b1, b2)
            in
              triTri2dOverlap (
                projectDropAxis (a0, drop), projectDropAxis (a1, drop), projectDropAxis (a2, drop),
                projectDropAxis (b0, drop), projectDropAxis (b1, drop), projectDropAxis (b2, drop)
              )
            end
        | TouchZero ptA =>
            let val drop = dominantDropAxis (b0, b1, b2)
            in
              pointInTri2d (projectDropAxis (ptA, drop),
                projectDropAxis (b0, drop), projectDropAxis (b1, drop), projectDropAxis (b2, drop))
            end
        | EdgeTouch (p1, q1, r1, dp1) => straddleCheck (p1, q1, r1, dp1)
        | Straddle (p1, q1, r1, dp1) => straddleCheck (p1, q1, r1, dp1)
      end

  fun transformBoxCols (c : real vector, isAffine : bool, xform : Geom3d.mat4, b : Geom3d.box3) : Geom3d.box3 =
    if isAffine then
      let
        fun axisRange (m0, m1, m2, t) =
          let
            val x0 = m0 * #minX b val x1 = m0 * #maxX b
            val y0 = m1 * #minY b val y1 = m1 * #maxY b
            val z0 = m2 * #minZ b val z1 = m2 * #maxZ b
          in
            (t + Real.min (x0, x1) + Real.min (y0, y1) + Real.min (z0, z1),
             t + Real.max (x0, x1) + Real.max (y0, y1) + Real.max (z0, z1))
          end
        val (minX, maxX) = axisRange (Vector.sub (c, 0), Vector.sub (c, 4), Vector.sub (c, 8), Vector.sub (c, 12))
        val (minY, maxY) = axisRange (Vector.sub (c, 1), Vector.sub (c, 5), Vector.sub (c, 9), Vector.sub (c, 13))
        val (minZ, maxZ) = axisRange (Vector.sub (c, 2), Vector.sub (c, 6), Vector.sub (c, 10), Vector.sub (c, 14))
      in
        {minX = minX, minY = minY, minZ = minZ, maxX = maxX, maxY = maxY, maxZ = maxZ}
      end
    else
      let
        val p0 = Geom3d.transformPoint4 (xform, {x = #minX b, y = #minY b, z = #minZ b})
        fun step (mask, minX, minY, minZ, maxX, maxY, maxZ) =
          if mask >= 8 then
            {minX = minX, minY = minY, minZ = minZ, maxX = maxX, maxY = maxY, maxZ = maxZ}
          else
            let
              val x = if mask mod 2 = 0 then #minX b else #maxX b
              val y = if (mask div 2) mod 2 = 0 then #minY b else #maxY b
              val z = if (mask div 4) mod 2 = 0 then #minZ b else #maxZ b
              val p = Geom3d.transformPoint4 (xform, {x = x, y = y, z = z})
            in
              step (mask + 1,
                Real.min (minX, #x p), Real.min (minY, #y p), Real.min (minZ, #z p),
                Real.max (maxX, #x p), Real.max (maxY, #y p), Real.max (maxZ, #z p))
            end
      in
        step (1, #x p0, #y p0, #z p0, #x p0, #y p0, #z p0)
      end

  fun intersectBvh ({bvhA, bvhB, bToA} : {bvhA : t, bvhB : t, bToA : Geom3d.mat4})
      : (int * int) list =
    if #triCount bvhA = 0 orelse #triCount bvhB = 0 orelse not (isFiniteMat4 bToA) then []
    else
      let
        val nodesA = #nodes bvhA
        val nodesB = #nodes bvhB
        val orderA = #triOrder bvhA
        val orderB = #triOrder bvhB
        val posA = Mesh.positions (#mesh bvhA)
        val idxA = Mesh.indices (#mesh bvhA)
        val posB = Mesh.positions (#mesh bvhB)
        val idxB = Mesh.indices (#mesh bvhB)
        val tBoundsA = #triBounds bvhA
        val cols = Geom3d.toCols4 bToA
        val isAffine =
          Real.== (Vector.sub (cols, 3), 0.0)
          andalso Real.== (Vector.sub (cols, 7), 0.0)
          andalso Real.== (Vector.sub (cols, 11), 0.0)
          andalso Real.== (Vector.sub (cols, 15), 1.0)
        fun xformBox b = transformBoxCols (cols, isAffine, bToA, b)

        fun triVertsXformB tB =
          let
            val (_, _, _, q0, q1, q2) = triVerts (posB, idxB, tB)
            val b0 = Geom3d.transformPoint4 (bToA, q0)
            val b1 = Geom3d.transformPoint4 (bToA, q1)
            val b2 = Geom3d.transformPoint4 (bToA, q2)
          in
            (tB, b0, b1, b2, triBoxOf (b0, b1, b2))
          end

        fun traverse (nA : int, nB : int, boxB_inA : Geom3d.box3, acc : (int * int) list) =
          let
            val ndA = Vector.sub (nodesA, nA)
            val ndB = Vector.sub (nodesB, nB)
          in
            if not (boxOverlaps (#box ndA, boxB_inA)) then acc
            else
              case (#data ndA, #data ndB) of
                (NodeLeaf (fA, cA), NodeLeaf (fB, cB)) =>
                  let
                    val stopA = fA + cA
                    val leafB = Vector.tabulate (cB, fn k => triVertsXformB (Vector.sub (orderB, fB + k)))
                    fun loopA (ia, cur) =
                      if ia >= stopA then cur
                      else
                        let
                          val tA = Vector.sub (orderA, ia)
                          val bA = Vector.sub (tBoundsA, tA)
                          val (_, _, _, a0, a1, a2) = triVerts (posA, idxA, tA)
                          fun loopB (ib, cur2) =
                            if ib >= cB then cur2
                            else
                              let
                                val (tB, b0, b1, b2, bB) = Vector.sub (leafB, ib)
                              in
                                if boxOverlaps (bA, bB) andalso triTriIntersect (a0, a1, a2, b0, b1, b2) then
                                  loopB (ib + 1, (tA, tB) :: cur2)
                                else
                                  loopB (ib + 1, cur2)
                              end
                        in
                          loopA (ia + 1, loopB (0, cur))
                        end
                  in
                    loopA (fA, acc)
                  end
              | (NodeLeaf _, NodeInternal (lB, rB)) =>
                  let
                    val boxL = xformBox (#box (Vector.sub (nodesB, lB)))
                    val boxR = xformBox (#box (Vector.sub (nodesB, rB)))
                    val acc1 = traverse (nA, lB, boxL, acc)
                  in
                    traverse (nA, rB, boxR, acc1)
                  end
              | (NodeInternal (lA, rA), NodeLeaf _) =>
                  let
                    val acc1 = traverse (lA, nB, boxB_inA, acc)
                  in
                    traverse (rA, nB, boxB_inA, acc1)
                  end
              | (NodeInternal (lA, rA), NodeInternal (lB, rB)) =>
                  if Geom3d.boxSurfaceArea3 (#box ndA) >= Geom3d.boxSurfaceArea3 boxB_inA then
                    traverse (rA, nB, boxB_inA, traverse (lA, nB, boxB_inA, acc))
                  else
                    let
                      val boxL = xformBox (#box (Vector.sub (nodesB, lB)))
                      val boxR = xformBox (#box (Vector.sub (nodesB, rB)))
                    in
                      traverse (nA, rB, boxR, traverse (nA, lB, boxL, acc))
                    end
          end

        val rootB_inA = xformBox (#box (Vector.sub (nodesB, 0)))
        val raw = traverse (0, 0, rootB_inA, [])
      in
        ListSort.sortUnique (fn ((a1, b1), (a2, b2)) =>
          case Int.compare (a1, a2) of
            EQUAL => Int.compare (b1, b2)
          | ord => ord) raw
      end

  fun sharesVertex (idxs : int vector, tA : int, tB : int) : bool =
    let
      val ba = 3 * tA
      val bb = 3 * tB
      val a0 = Vector.sub (idxs, ba)
      val a1 = Vector.sub (idxs, ba + 1)
      val a2 = Vector.sub (idxs, ba + 2)
      val b0 = Vector.sub (idxs, bb)
      val b1 = Vector.sub (idxs, bb + 1)
      val b2 = Vector.sub (idxs, bb + 2)
    in
      a0 = b0 orelse a0 = b1 orelse a0 = b2
      orelse a1 = b0 orelse a1 = b1 orelse a1 = b2
      orelse a2 = b0 orelse a2 = b1 orelse a2 = b2
    end

  fun sharesVertexPos (a0, a1, a2, b0, b1, b2) : bool =
    samePt (a0, b0) orelse samePt (a0, b1) orelse samePt (a0, b2)
    orelse samePt (a1, b0) orelse samePt (a1, b1) orelse samePt (a1, b2)
    orelse samePt (a2, b0) orelse samePt (a2, b1) orelse samePt (a2, b2)

  fun pointStrictlyInTri2d (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : bool =
    let
      val (u, v, w) = ccw2d (a, b, c)
    in
      Geom2dMesh.orient2d (u, v, p) > 0.0
      andalso Geom2dMesh.orient2d (v, w, p) > 0.0
      andalso Geom2dMesh.orient2d (w, u, p) > 0.0
    end

  fun segCrossStrict2d (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point, d : Geom2d.point) : bool =
    let
      val o1 = Geom2dMesh.orient2d (a, b, c)
      val o2 = Geom2dMesh.orient2d (a, b, d)
      val o3 = Geom2dMesh.orient2d (c, d, a)
      val o4 = Geom2dMesh.orient2d (c, d, b)
    in
      ((o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0))
      andalso ((o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0))
    end

  fun triTri2dStrictOverlap (a0, a1, a2, b0, b1, b2) : bool =
    let
      fun mid2 (u : Geom2d.point, v : Geom2d.point) =
        Geom2d.pt (0.5 * (#x u + #x v), 0.5 * (#y u + #y v))
      fun centroid2 (u : Geom2d.point, v : Geom2d.point, w : Geom2d.point) =
        Geom2d.pt ((#x u + #x v + #x w) / 3.0, (#y u + #y v + #y w) / 3.0)
      val edgesA = [(a0, a1), (a1, a2), (a2, a0)]
      val edgesB = [(b0, b1), (b1, b2), (b2, b0)]
      val anyEdgeCross =
        List.exists (fn (u0, u1) =>
          List.exists (fn (v0, v1) => segCrossStrict2d (u0, u1, v0, v1)) edgesB) edgesA
    in
      anyEdgeCross
      orelse pointStrictlyInTri2d (centroid2 (a0, a1, a2), b0, b1, b2)
      orelse pointStrictlyInTri2d (centroid2 (b0, b1, b2), a0, a1, a2)
      orelse pointStrictlyInTri2d (a0, b0, b1, b2)
      orelse pointStrictlyInTri2d (a1, b0, b1, b2)
      orelse pointStrictlyInTri2d (a2, b0, b1, b2)
      orelse pointStrictlyInTri2d (b0, a0, a1, a2)
      orelse pointStrictlyInTri2d (b1, a0, a1, a2)
      orelse pointStrictlyInTri2d (b2, a0, a1, a2)
      orelse pointStrictlyInTri2d (mid2 (a0, a1), b0, b1, b2)
      orelse pointStrictlyInTri2d (mid2 (a1, a2), b0, b1, b2)
      orelse pointStrictlyInTri2d (mid2 (a2, a0), b0, b1, b2)
      orelse pointStrictlyInTri2d (mid2 (b0, b1), a0, a1, a2)
      orelse pointStrictlyInTri2d (mid2 (b1, b2), a0, a1, a2)
      orelse pointStrictlyInTri2d (mid2 (b2, b0), a0, a1, a2)
    end

  fun strictTriTriIntersect (a0, a1, a2, b0, b1, b2) : bool =
    if triDegenerate (a0, a1, a2) orelse triDegenerate (b0, b1, b2) then false
    else
      let
        fun isVertOfB p = samePt (p, b0) orelse samePt (p, b1) orelse samePt (p, b2)
        fun isVertOfA p = samePt (p, a0) orelse samePt (p, a1) orelse samePt (p, a2)
        fun strictCheck (isEdge1, p1, q1, r1, dp1) =
          case classifyTriAgainstPlane (a0, a1, a2, b0, b1, b2) of
            AllPos => false
          | AllNeg => false
          | AllZero => false
          | TouchZero ptB =>
              if isVertOfA ptB then false
              else
                let val drop = dominantDropAxis (a0, a1, a2)
                in
                  pointStrictlyInTri2d (projectDropAxis (ptB, drop),
                    projectDropAxis (a0, drop), projectDropAxis (a1, drop), projectDropAxis (a2, drop))
                end
          | EdgeTouch (p2, q2, r2, dp2) =>
              if isEdge1 orelse (isVertOfA q2 andalso isVertOfA r2) then false
              else
                let
                  val (q1', r1') = if dp2 > 0.0 then (r1, q1) else (q1, r1)
                  val (q2', r2') = if dp1 > 0.0 then (r2, q2) else (q2, r2)
                in
                  Geom3d.orient3d (p1, q1', p2, q2') > 0.0
                  andalso Geom3d.orient3d (p1, r1', r2', p2) > 0.0
                end
          | Straddle (p2, q2, r2, dp2) =>
              let
                val (q1', r1') = if dp2 > 0.0 then (r1, q1) else (q1, r1)
                val (q2', r2') = if dp1 > 0.0 then (r2, q2) else (q2, r2)
              in
                Geom3d.orient3d (p1, q1', p2, q2') > 0.0
                andalso Geom3d.orient3d (p1, r1', r2', p2) > 0.0
              end
      in
        case classifyTriAgainstPlane (b0, b1, b2, a0, a1, a2) of
          AllPos => false
        | AllNeg => false
        | AllZero =>
            let val drop = dominantDropAxis (b0, b1, b2)
            in
              triTri2dStrictOverlap (
                projectDropAxis (a0, drop), projectDropAxis (a1, drop), projectDropAxis (a2, drop),
                projectDropAxis (b0, drop), projectDropAxis (b1, drop), projectDropAxis (b2, drop)
              )
            end
        | TouchZero ptA =>
            if isVertOfB ptA then false
            else
              let val drop = dominantDropAxis (b0, b1, b2)
              in
                pointStrictlyInTri2d (projectDropAxis (ptA, drop),
                  projectDropAxis (b0, drop), projectDropAxis (b1, drop), projectDropAxis (b2, drop))
              end
        | EdgeTouch (p1, q1, r1, dp1) =>
            if isVertOfB q1 andalso isVertOfB r1 then false
            else strictCheck (true, p1, q1, r1, dp1)
        | Straddle (p1, q1, r1, dp1) =>
            strictCheck (false, p1, q1, r1, dp1)
      end

  fun selfIntersections (bvh : t) : (int * int) list =
    if #triCount bvh < 2 then []
    else
      let
        val nodes = #nodes bvh
        val order = #triOrder bvh
        val tBounds = #triBounds bvh
        val m = #mesh bvh
        val pos = Mesh.positions m
        val idxs = Mesh.indices m

        fun testPair (tA : int, tB : int, acc : (int * int) list) : (int * int) list =
          let
            val (i, j) = if tA < tB then (tA, tB) else (tB, tA)
          in
            if i = j orelse sharesVertex (idxs, i, j) then acc
            else if not (boxOverlaps (Vector.sub (tBounds, i), Vector.sub (tBounds, j))) then acc
            else
              let
                val (_, _, _, a0, a1, a2) = triVerts (pos, idxs, i)
                val (_, _, _, b0, b1, b2) = triVerts (pos, idxs, j)
                val hit =
                  if sharesVertexPos (a0, a1, a2, b0, b1, b2) then
                    strictTriTriIntersect (a0, a1, a2, b0, b1, b2)
                  else
                    triTriIntersect (a0, a1, a2, b0, b1, b2)
              in
                if hit then (i, j) :: acc
                else acc
              end
          end

        fun traverse (nA : int, nB : int, acc : (int * int) list) : (int * int) list =
          let
            val ndA = Vector.sub (nodes, nA)
            val ndB = Vector.sub (nodes, nB)
          in
            if nA = nB then
              case #data ndA of
                NodeLeaf (f, c) =>
                  let
                    val stop = f + c
                    fun loopI (i, cur) =
                      if i >= stop then cur
                      else
                        let
                          val tA = Vector.sub (order, i)
                          fun loopJ (j, cur2) =
                            if j >= stop then cur2
                            else loopJ (j + 1, testPair (tA, Vector.sub (order, j), cur2))
                        in
                          loopI (i + 1, loopJ (i + 1, cur))
                        end
                  in
                    loopI (f, acc)
                  end
              | NodeInternal (l, r) =>
                  let
                    val a1 = traverse (l, l, acc)
                    val a2 = traverse (r, r, a1)
                  in
                    traverse (l, r, a2)
                  end
            else if not (boxOverlaps (#box ndA, #box ndB)) then acc
            else
              case (#data ndA, #data ndB) of
                (NodeLeaf (fA, cA), NodeLeaf (fB, cB)) =>
                  let
                    val stopA = fA + cA
                    val stopB = fB + cB
                    fun loopA (ia, cur) =
                      if ia >= stopA then cur
                      else
                        let
                          val tA = Vector.sub (order, ia)
                          fun loopB (ib, cur2) =
                            if ib >= stopB then cur2
                            else loopB (ib + 1, testPair (tA, Vector.sub (order, ib), cur2))
                        in
                          loopA (ia + 1, loopB (fB, cur))
                        end
                  in
                    loopA (fA, acc)
                  end
              | (NodeLeaf _, NodeInternal (lB, rB)) =>
                  traverse (nA, rB, traverse (nA, lB, acc))
              | (NodeInternal (lA, rA), NodeLeaf _) =>
                  traverse (rA, nB, traverse (lA, nB, acc))
              | (NodeInternal (lA, rA), NodeInternal (lB, rB)) =>
                  if Geom3d.boxSurfaceArea3 (#box ndA) >= Geom3d.boxSurfaceArea3 (#box ndB) then
                    traverse (rA, nB, traverse (lA, nB, acc))
                  else
                    traverse (nA, rB, traverse (nA, lB, acc))
          end

        val raw = traverse (0, 0, [])
      in
        ListSort.sortUnique (fn ((a1, b1), (a2, b2)) =>
          case Int.compare (a1, a2) of
            EQUAL => Int.compare (b1, b2)
          | ord => ord) raw
      end
end
