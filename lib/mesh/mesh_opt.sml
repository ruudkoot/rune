(* GPU-ready and storage mesh optimization algorithms: attribute-aware vertex
   reindexing, Forsyth post-transform vertex-cache optimization, overdraw
   reduction, linear vertex-fetch reordering, and spatial meshlet generation. *)

(* Implements: MESH_OPT *)
structure MeshOpt :> MESH_OPT =
struct
  type cache_stats = {
    cacheSize : int,
    verticesTransformed : int,
    acmr : real,
    atvr : real,
    fetchBytesRatio : real
  }

  type meshlet = {
    vertexIndices : int vector,
    localTriangles : (int * int * int) vector,
    boundCenter : Geom3d.point3,
    boundRadius : real,
    coneApex : Geom3d.point3,
    coneAxis : Geom3d.vec3,
    coneCutoff : real
  }

  (* ---- Helpers for permuting triangles and remapping vertices ---- *)

  fun permuteTriangles (m : Mesh.t, triOrder : int vector) : Mesh.t =
    let
      val tCount = Mesh.triangleCount m
      val raw = Mesh.toRaw m
      val idxs = #indices raw
      val newIdx = Vector.tabulate (3 * tCount, fn k =>
        Vector.sub (idxs, 3 * Vector.sub (triOrder, k div 3) + k mod 3))
      val newMatIds =
        Option.map (fn mids =>
          Vector.tabulate (tCount, fn i => Vector.sub (mids, Vector.sub (triOrder, i))))
          (#materialIds raw)
      val newFaceAttrs =
        List.map (fn (k, attr) =>
          case attr of
            Mesh.CustomReal {components, data} =>
              (k, Mesh.CustomReal {
                components = components,
                data = RealVector.tabulate (tCount * components, fn i =>
                  RealVector.sub (data, Vector.sub (triOrder, i div components) * components + i mod components))
              })
          | Mesh.CustomInt {components, data} =>
              (k, Mesh.CustomInt {
                components = components,
                data = Vector.tabulate (tCount * components, fn i =>
                  Vector.sub (data, Vector.sub (triOrder, i div components) * components + i mod components))
              }))
          (#customFaceAttrs raw)
    in
      Mesh.fromRaw {
        name = #name raw,
        positions = #positions raw,
        indices = newIdx,
        normals = #normals raw,
        tangents = #tangents raw,
        texcoords0 = #texcoords0 raw,
        texcoords1 = #texcoords1 raw,
        colors = #colors raw,
        joints = #joints raw,
        weights = #weights raw,
        materialIds = newMatIds,
        morphTargets = #morphTargets raw,
        customVertexAttrs = #customVertexAttrs raw,
        customFaceAttrs = newFaceAttrs
      }
    end

  fun remapVertices (m : Mesh.t, newToOld : int vector, oldToNew : int vector) : Mesh.t =
    let
      val newV = Vector.length newToOld
      val raw = Mesh.toRaw m
      val idxs = #indices raw
      val newIdx = Vector.tabulate (Vector.length idxs, fn i =>
        Vector.sub (oldToNew, Vector.sub (idxs, i)))
      fun gatherReal (stride, rv) =
        RealVector.tabulate (newV * stride, fn i =>
          RealVector.sub (rv, Vector.sub (newToOld, i div stride) * stride + i mod stride))
      fun gatherInt (stride, iv) =
        Vector.tabulate (newV * stride, fn i =>
          Vector.sub (iv, Vector.sub (newToOld, i div stride) * stride + i mod stride))
    in
      Mesh.fromRaw {
        name = #name raw,
        positions = gatherReal (3, #positions raw),
        indices = newIdx,
        normals = Option.map (fn rv => gatherReal (3, rv)) (#normals raw),
        tangents = Option.map (fn rv => gatherReal (4, rv)) (#tangents raw),
        texcoords0 = Option.map (fn rv => gatherReal (2, rv)) (#texcoords0 raw),
        texcoords1 = Option.map (fn rv => gatherReal (2, rv)) (#texcoords1 raw),
        colors = Option.map (fn rv => gatherReal (4, rv)) (#colors raw),
        joints = Option.map (fn iv => gatherInt (4, iv)) (#joints raw),
        weights = Option.map (fn rv => gatherReal (4, rv)) (#weights raw),
        materialIds = #materialIds raw,
        morphTargets = Vector.map (fn mt => {
          name = #name mt,
          positionDeltas = gatherReal (3, #positionDeltas mt),
          normalDeltas = Option.map (fn rv => gatherReal (3, rv)) (#normalDeltas mt),
          tangentDeltas = Option.map (fn rv => gatherReal (3, rv)) (#tangentDeltas mt)
        }) (#morphTargets raw),
        customVertexAttrs = List.map (fn (k, attr) =>
          case attr of
            Mesh.CustomReal {components, data} =>
              (k, Mesh.CustomReal {components = components, data = gatherReal (components, data)})
          | Mesh.CustomInt {components, data} =>
              (k, Mesh.CustomInt {components = components, data = gatherInt (components, data)}))
          (#customVertexAttrs raw),
        customFaceAttrs = #customFaceAttrs raw
      }
    end

  (* ---- Bit-identical vertex reindexing ---- *)

  structure BytesTable = HashTableFn (
    struct
      type hash_key = Word8Vector.vector
      fun hash v = Hash.bytes v
      fun same (a, b) = Word8Vector.collate Word8.compare (a, b) = EQUAL
    end
  )

  fun reindex (m : Mesh.t) : Mesh.t =
    let
      val vCount = Mesh.vertexCount m
    in
      if vCount <= 1 then m
      else
        let
          val raw = Mesh.toRaw m
          val pos = #positions raw
          val realsList : (int * RealVector.vector) list =
            (3, pos)
            :: (case #normals raw of SOME r => [(3, r)] | NONE => [])
            @ (case #tangents raw of SOME r => [(4, r)] | NONE => [])
            @ (case #texcoords0 raw of SOME r => [(2, r)] | NONE => [])
            @ (case #texcoords1 raw of SOME r => [(2, r)] | NONE => [])
            @ (case #colors raw of SOME r => [(4, r)] | NONE => [])
            @ (case #weights raw of SOME r => [(4, r)] | NONE => [])
            @ (Vector.foldr (fn (mt, acc) =>
                (3, #positionDeltas mt)
                :: (case #normalDeltas mt of SOME r => [(3, r)] | NONE => [])
                @ (case #tangentDeltas mt of SOME r => [(3, r)] | NONE => [])
                @ acc) [] (#morphTargets raw))
            @ List.mapPartial (fn (_, attr) =>
                case attr of
                  Mesh.CustomReal {components, data} => SOME (components, data)
                | Mesh.CustomInt _ => NONE) (#customVertexAttrs raw)

          val intsList : (int * int vector) list =
            (case #joints raw of SOME iv => [(4, iv)] | NONE => [])
            @ List.mapPartial (fn (_, attr) =>
                case attr of
                  Mesh.CustomInt {components, data} => SOME (components, data)
                | Mesh.CustomReal _ => NONE) (#customVertexAttrs raw)

          val totalRealComps = List.foldl (fn ((s, _), acc) => acc + s) 0 realsList
          val totalIntComps = List.foldl (fn ((s, _), acc) => acc + s) 0 intsList
          val byteLen = 8 * (totalRealComps + totalIntComps)
          val scratch = Word8Array.array (byteLen, 0w0)

          fun encodeVertex (v : int) : Word8Vector.vector =
            let
              val slot = ref 0
              val () = List.app (fn (stride, rv) =>
                let
                  val base = v * stride
                  fun loop k =
                    if k >= stride then ()
                    else
                      (PackRealLittle.update (scratch, !slot, RealVector.sub (rv, base + k));
                       slot := !slot + 1;
                       loop (k + 1))
                in
                  loop 0
                end) realsList
              val () = List.app (fn (stride, iv) =>
                let
                  val base = v * stride
                  fun loop k =
                    if k >= stride then ()
                    else
                      (PackWord64Little.update (scratch, !slot, LargeWord.fromInt (Vector.sub (iv, base + k)));
                       slot := !slot + 1;
                       loop (k + 1))
                in
                  loop 0
                end) intsList
            in
              Word8Array.vector scratch
            end

          val table : int BytesTable.table = BytesTable.new (Int.max (16, vCount * 2))
          val oldToNew = Array.array (vCount, 0)
          val newToOld = DynArray.new (vCount, 0)
          fun loop v =
            if v >= vCount then ()
            else
              let
                val key = encodeVertex v
              in
                (case BytesTable.find (table, key) of
                   SOME nid => Array.update (oldToNew, v, nid)
                 | NONE =>
                     let val nid = DynArray.length newToOld
                     in
                       BytesTable.insert (table, key, nid);
                       DynArray.push (newToOld, v);
                       Array.update (oldToNew, v, nid)
                     end);
                loop (v + 1)
              end
          val () = loop 0
        in
          if DynArray.length newToOld = vCount then m
          else remapVertices (m, DynArray.toVector newToOld, Array.vector oldToNew)
        end
    end

  (* ---- FIFO post-transform cache simulation & fetch stats ---- *)

  fun simulateFifoCache (cacheSize : int, vCount : int, idxs : int vector) : int =
    let
      val nIdx = Vector.length idxs
      val lastMiss = Array.array (vCount, ~1)
      val misses = ref 0
      fun loop k =
        if k >= nIdx then !misses
        else
          let
            val v = Vector.sub (idxs, k)
            val m = !misses
            val lm = Array.sub (lastMiss, v)
          in
            if lm < 0 orelse (m - lm) > cacheSize then
              (Array.update (lastMiss, v, m);
               misses := m + 1)
            else ();
            loop (k + 1)
          end
    in
      loop 0
    end

  fun simulateVertexFetchRatio (vCount : int, idxs : int vector) : real =
    let
      val nIdx = Vector.length idxs
    in
      if vCount = 0 orelse nIdx = 0 then 0.0
      else
        let
          (* Simulate 64-byte cache lines with 32-byte vertices (2 vertices/line) and 512-line (32 KiB) FIFO *)
          val strideBytes = 32
          val lineBytes = 64
          val numLinesInCache = 512
          val maxLine = ((vCount - 1) * strideBytes) div lineBytes + 1
          val lastMiss = Array.array (maxLine, ~1)
          val lineMisses = ref 0
          val bytesFetched = ref 0
          val refVerts = Array.array (vCount, false)
          val uniqueRefCount = ref 0
          fun loop k =
            if k >= nIdx then ()
            else
              let
                val v = Vector.sub (idxs, k)
                val () =
                  if not (Array.sub (refVerts, v)) then
                    (Array.update (refVerts, v, true);
                     uniqueRefCount := !uniqueRefCount + 1)
                  else ()
                val ln = (v * strideBytes) div lineBytes
                val m = !lineMisses
                val lm = Array.sub (lastMiss, ln)
              in
                if lm < 0 orelse (m - lm) > numLinesInCache then
                  (bytesFetched := !bytesFetched + lineBytes;
                   Array.update (lastMiss, ln, m);
                   lineMisses := m + 1)
                else ();
                loop (k + 1)
              end
          val () = loop 0
          val idealBytes = Real.fromInt (Int.max (1, !uniqueRefCount) * strideBytes)
        in
          Real.fromInt (!bytesFetched) / idealBytes
        end
    end

  fun computeCacheStats {cacheSize : int} (m : Mesh.t) : cache_stats =
    let
      val () =
        if cacheSize < 1 then
          MeshError.fail (MeshError.InvalidAttribute, "OPT_CACHE_SIZE",
            "computeCacheStats cacheSize must be >= 1")
        else ()
      val vCount = Mesh.vertexCount m
      val tCount = Mesh.triangleCount m
      val idxs = Mesh.indices m
    in
      if tCount = 0 orelse vCount = 0 then
        {
          cacheSize = cacheSize,
          verticesTransformed = 0,
          acmr = 0.0,
          atvr = 0.0,
          fetchBytesRatio = 0.0
        }
      else
        let
          val xformed = simulateFifoCache (cacheSize, vCount, idxs)
          val acmr = Real.fromInt xformed / Real.fromInt tCount
          val atvr = Real.fromInt xformed / Real.fromInt vCount
          val fetchRatio = simulateVertexFetchRatio (vCount, idxs)
        in
          {
            cacheSize = cacheSize,
            verticesTransformed = xformed,
            acmr = acmr,
            atvr = atvr,
            fetchBytesRatio = fetchRatio
          }
        end
    end

  (* ---- Forsyth linear-speed vertex-cache optimization ---- *)

  fun optimizeVertexCache {cacheSize : int} (m : Mesh.t) : Mesh.t =
    let
      val () =
        if cacheSize < 1 then
          MeshError.fail (MeshError.InvalidAttribute, "OPT_CACHE_SIZE",
            "optimizeVertexCache cacheSize must be >= 1")
        else ()
      val vCount = Mesh.vertexCount m
      val tCount = Mesh.triangleCount m
    in
      if tCount <= 1 orelse vCount = 0 then m
      else
        let
          val effCache = Int.max (3, cacheSize)
          val idxs = Mesh.indices m

          (* Constants from Forsyth (2006) *)
          val cacheDecayPower = 1.5
          val lastTriScore = 0.75
          val valenceBoostScale = 2.0
          val valenceBoostPower = 0.5

          (* Precompute valence boost table for common valences *)
          val valenceTableSize = 32
          val valenceTable = RealVector.tabulate (valenceTableSize, fn n =>
            if n = 0 then 0.0
            else valenceBoostScale * Math.pow (Real.fromInt n, ~valenceBoostPower))

          val cacheScoreTable = RealVector.tabulate (effCache, fn pos =>
            if pos < 3 then lastTriScore
            else if effCache <= 3 then lastTriScore
            else
              let
                val scaler = 1.0 / Real.fromInt (effCache - 3)
                val x = Real.max (0.0, 1.0 - Real.fromInt (pos - 3) * scaler)
              in
                Math.pow (x, cacheDecayPower)
              end)

          val liveTris = Array.array (vCount, 0)
          fun countLive k =
            if k >= 3 * tCount then ()
            else
              let val v = Vector.sub (idxs, k)
              in Array.update (liveTris, v, Array.sub (liveTris, v) + 1); countLive (k + 1) end
          val () = countLive 0

          (* CSR vertex -> incident triangle list *)
          val vOff = Array.array (vCount + 1, 0)
          val () =
            let
              fun prefix (v, acc) =
                if v >= vCount then Array.update (vOff, vCount, acc)
                else (Array.update (vOff, v, acc); prefix (v + 1, acc + Array.sub (liveTris, v)))
            in
              prefix (0, 0)
            end
          val vFill = Array.tabulate (vCount, fn v => Array.sub (vOff, v))
          val adjTris = Array.array (3 * tCount, 0)
          val () =
            let
              fun fill f =
                if f >= tCount then ()
                else
                  let
                    fun addV v =
                      let val p = Array.sub (vFill, v)
                      in Array.update (adjTris, p, f); Array.update (vFill, v, p + 1) end
                  in
                    addV (Vector.sub (idxs, 3 * f));
                    addV (Vector.sub (idxs, 3 * f + 1));
                    addV (Vector.sub (idxs, 3 * f + 2));
                    fill (f + 1)
                  end
            in
              fill 0
            end

          val cachePos = Array.array (vCount, ~1)
          val vertScore = RealArray.array (vCount, 0.0)
          fun computeVertScore v =
            let
              val rem = Array.sub (liveTris, v)
            in
              if rem <= 0 then ~1.0
              else
                let
                  val cp = Array.sub (cachePos, v)
                  val cs = if cp < 0 then 0.0 else RealVector.sub (cacheScoreTable, cp)
                  val vs =
                    if rem < valenceTableSize then RealVector.sub (valenceTable, rem)
                    else valenceBoostScale * Math.pow (Real.fromInt rem, ~valenceBoostPower)
                in
                  cs + vs
                end
            end
          val () =
            let
              fun initScore v =
                if v >= vCount then ()
                else (RealArray.update (vertScore, v, computeVertScore v); initScore (v + 1))
            in
              initScore 0
            end

          val triEmitted = Array.array (tCount, false)
          val triScore = RealArray.tabulate (tCount, fn f =>
            RealArray.sub (vertScore, Vector.sub (idxs, 3 * f))
            + RealArray.sub (vertScore, Vector.sub (idxs, 3 * f + 1))
            + RealArray.sub (vertScore, Vector.sub (idxs, 3 * f + 2)))

          (* LRU cache of size up to effCache + 3 *)
          val cacheBuf = Array.array (effCache + 3, ~1)
          val cacheLen = ref 0

          val outOrder = Array.array (tCount, 0)
          val outCursor = ref 0
          val scanCursor = ref 0

          fun insertToFront (v : int) : unit =
            let
              val oldPos = Array.sub (cachePos, v)
              val len = !cacheLen
              val startShift =
                if oldPos >= 0 then oldPos
                else (if len < effCache + 3 then cacheLen := len + 1 else (); Int.min (len, effCache + 2))
              fun shift i =
                if i <= 0 then ()
                else
                  let val prevV = Array.sub (cacheBuf, i - 1)
                  in
                    Array.update (cacheBuf, i, prevV);
                    Array.update (cachePos, prevV, i);
                    shift (i - 1)
                  end
            in
              shift startShift;
              Array.update (cacheBuf, 0, v);
              Array.update (cachePos, v, 0)
            end

          fun findBestFallback () : int =
            let
              fun advance () =
                let val c = !scanCursor
                in
                  if c >= tCount then ~1
                  else if Array.sub (triEmitted, c) then (scanCursor := c + 1; advance ())
                  else c
                end
              val start = advance ()
            in
              if start < 0 then ~1
              else
                let
                  (* Scan bounded window or remaining highest-valence seed for O(T) behavior *)
                  val limit = Int.min (tCount, start + 256)
                  fun scan (f, bestF, bestS) =
                    if f >= limit then bestF
                    else if Array.sub (triEmitted, f) then scan (f + 1, bestF, bestS)
                    else
                      let val s = RealArray.sub (triScore, f)
                      in if s > bestS then scan (f + 1, f, s) else scan (f + 1, bestF, bestS) end
                in
                  scan (start + 1, start, RealArray.sub (triScore, start))
                end
            end

          fun step bestTri =
            if !outCursor >= tCount then ()
            else
              let
                val chosen = if bestTri >= 0 then bestTri else findBestFallback ()
              in
                if chosen < 0 then ()
                else
                  let
                    val i0 = Vector.sub (idxs, 3 * chosen)
                    val i1 = Vector.sub (idxs, 3 * chosen + 1)
                    val i2 = Vector.sub (idxs, 3 * chosen + 2)
                    val () = Array.update (triEmitted, chosen, true)
                    val () = Array.update (outOrder, !outCursor, chosen)
                    val () = outCursor := !outCursor + 1
                    fun decLive v =
                      Array.update (liveTris, v, Int.max (0, Array.sub (liveTris, v) - 1))
                    val () = (decLive i0; decLive i1; decLive i2)
                    val () = (insertToFront i0; insertToFront i1; insertToFront i2)

                    (* Evict entries beyond effCache and update scores of active cache entries *)
                    val curLen = !cacheLen
                    val () =
                      let
                        fun evict i =
                          if i >= curLen then ()
                          else
                            let val v = Array.sub (cacheBuf, i)
                            in
                              if v >= 0 then Array.update (cachePos, v, ~1) else ();
                              evict (i + 1)
                            end
                      in
                        evict effCache;
                        if curLen > effCache then cacheLen := effCache else ()
                      end

                    val activeLen = !cacheLen
                    val bestNext = ref ~1
                    val bestNextScore = ref ~1.0e30

                    fun updateVertexAndTris v =
                      let
                        val oldS = RealArray.sub (vertScore, v)
                        val newS = computeVertScore v
                        val delta = newS - oldS
                      in
                        RealArray.update (vertScore, v, newS);
                        let
                          val a = Array.sub (vOff, v)
                          val b = Array.sub (vOff, v + 1)
                          fun loopAdj p =
                            if p >= b then ()
                            else
                              let val tf = Array.sub (adjTris, p)
                              in
                                if not (Array.sub (triEmitted, tf)) then
                                  let
                                    val s' = RealArray.sub (triScore, tf) + delta
                                  in
                                    RealArray.update (triScore, tf, s');
                                    if s' > !bestNextScore then
                                      (bestNextScore := s'; bestNext := tf)
                                    else ()
                                  end
                                else ();
                                loopAdj (p + 1)
                              end
                        in
                          loopAdj a
                        end
                      end

                    (* Also update evicted vertices' scores if any *)
                    fun updateEvicted i =
                      if i >= curLen then ()
                      else
                        let val v = Array.sub (cacheBuf, i)
                        in
                          if v >= 0 then updateVertexAndTris v else ();
                          updateEvicted (i + 1)
                        end
                    val () = updateEvicted effCache

                    fun updateActive i =
                      if i >= activeLen then ()
                      else
                        let val v = Array.sub (cacheBuf, i)
                        in
                          if v >= 0 then updateVertexAndTris v else ();
                          updateActive (i + 1)
                        end
                    val () = updateActive 0
                  in
                    step (!bestNext)
                  end
              end
          val () = step (findBestFallback ())
        in
          permuteTriangles (m, Array.vector outOrder)
        end
    end

  (* ---- Overdraw optimization ---- *)

  fun optimizeOverdraw {threshold : real} (m : Mesh.t) : Mesh.t =
    let
      val () =
        if not (Real.isFinite threshold) orelse threshold < 1.0 then
          MeshError.fail (MeshError.InvalidAttribute, "OPT_OVERDRAW_THRESHOLD",
            "optimizeOverdraw threshold must be finite and >= 1.0")
        else ()
      val tCount = Mesh.triangleCount m
      val vCount = Mesh.vertexCount m
    in
      if tCount <= 2 orelse vCount = 0 then m
      else
        let
          val pos = Mesh.positions m
          val idxs = Mesh.indices m
          val baseMisses = simulateFifoCache (16, vCount, idxs)
          val baseAcmr = Real.fromInt baseMisses / Real.fromInt tCount
          val maxAcmr = threshold * baseAcmr

          (* Compute mesh centroid without overflow *)
          val (mx, my, mz) =
            let
              val x0 = RealVector.sub (pos, 0)
              val y0 = RealVector.sub (pos, 1)
              val z0 = RealVector.sub (pos, 2)
              fun sumV (v, ax, ay, az) =
                if v >= vCount then
                  let val k = Real.fromInt vCount
                  in (x0 + ax / k, y0 + ay / k, z0 + az / k) end
                else
                  sumV (v + 1,
                    ax + (RealVector.sub (pos, 3 * v) - x0),
                    ay + (RealVector.sub (pos, 3 * v + 1) - y0),
                    az + (RealVector.sub (pos, 3 * v + 2) - z0))
            in
              sumV (1, 0.0, 0.0, 0.0)
            end

          fun safeUnitTriNormal (p0 : Geom3d.point3, p1 : Geom3d.point3, p2 : Geom3d.point3) : Geom3d.vec3 =
            let
              val e1 = Geom3d.normalize3 (Geom3d.diff3 (p1, p0))
              val e2 = Geom3d.normalize3 (Geom3d.diff3 (p2, p0))
            in
              Geom3d.normalize3 (Geom3d.cross3 (e1, e2))
            end

          (* Try cluster granularities from fine to coarse, keeping first within ACMR threshold *)
          fun tryClusterMax (maxClusterTris : int) : Mesh.t =
            if maxClusterTris >= tCount then m
            else
              let
                (* Partition triangle sequence into cache-coherent clusters *)
                val cache = Array.array (16, ~1)
                val cHead = ref 0
                val cCount = ref 0
                fun inC (v, i, lim) =
                  if i >= lim then false
                  else if Array.sub (cache, i) = v then true
                  else inC (v, i + 1, lim)
                fun pushC v =
                  if inC (v, 0, !cCount) then false
                  else
                    (Array.update (cache, !cHead, v);
                     cHead := (!cHead + 1) mod 16;
                     if !cCount < 16 then cCount := !cCount + 1 else ();
                     true)

                val clusters = DynArray.new (Int.max (4, tCount div 16), (0, 0))
                val curStart = ref 0
                fun splitScan f =
                  if f >= tCount then
                    (if !curStart < tCount then DynArray.push (clusters, (!curStart, tCount)) else ())
                  else
                    let
                      val i0 = Vector.sub (idxs, 3 * f)
                      val i1 = Vector.sub (idxs, 3 * f + 1)
                      val i2 = Vector.sub (idxs, 3 * f + 2)
                      val m0 = pushC i0
                      val m1 = pushC i1
                      val m2 = pushC i2
                      val allMiss = m0 andalso m1 andalso m2
                      val curLen = f - !curStart
                    in
                      if (curLen >= 1 andalso allMiss) orelse curLen >= maxClusterTris then
                        (DynArray.push (clusters, (!curStart, f));
                         curStart := f;
                         cHead := 0; cCount := 0;
                         ignore (pushC i0); ignore (pushC i1); ignore (pushC i2))
                      else ();
                      splitScan (f + 1)
                    end
                val () = splitScan 0
                val numC = DynArray.length clusters
              in
                if numC <= 1 then m
                else
                  let
                    fun clusterScore (s, e) : real =
                      let
                        fun acc (f, ax, ay, az, nx, ny, nz, cnt) =
                          if f >= e then
                            let
                              val k = Real.max (1.0, Real.fromInt cnt)
                              val cx = ax / k
                              val cy = ay / k
                              val cz = az / k
                              val n = Geom3d.normalize3 {dx = nx, dy = ny, dz = nz}
                              val sc = cx * #dx n + cy * #dy n + cz * #dz n
                            in
                              if Real.isFinite sc then sc else 0.0
                            end
                          else
                            let
                              val i0 = Vector.sub (idxs, 3 * f)
                              val i1 = Vector.sub (idxs, 3 * f + 1)
                              val i2 = Vector.sub (idxs, 3 * f + 2)
                              fun pt i = {
                                x = RealVector.sub (pos, 3 * i),
                                y = RealVector.sub (pos, 3 * i + 1),
                                z = RealVector.sub (pos, 3 * i + 2)
                              }
                              val p0 = pt i0
                              val p1 = pt i1
                              val p2 = pt i2
                              val n = safeUnitTriNormal (p0, p1, p2)
                            in
                              acc (f + 1,
                                ax + ((#x p0 - mx) + (#x p1 - mx) + (#x p2 - mx)) / 3.0,
                                ay + ((#y p0 - my) + (#y p1 - my) + (#y p2 - my)) / 3.0,
                                az + ((#z p0 - mz) + (#z p1 - mz) + (#z p2 - mz)) / 3.0,
                                nx + #dx n, ny + #dy n, nz + #dz n,
                                cnt + 1)
                            end
                      in
                        acc (s, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0)
                      end
                    val scored = List.tabulate (numC, fn i =>
                      let val rng = DynArray.sub (clusters, i)
                      in (i, rng, clusterScore rng) end)
                    (* Front-to-back: descending dot(clusterCenter - meshCenter, clusterNormal) *)
                    val sorted = ListSort.sort (fn ((i1, _, s1), (i2, _, s2)) =>
                      case Real.compare (s2, s1) of
                        EQUAL => Int.compare (i1, i2)
                      | ord => ord) scored
                    val orderArr = Array.array (tCount, 0)
                    val cursor = ref 0
                    val () = List.app (fn (_, (s, e), _) =>
                      let
                        fun cp f =
                          if f >= e then ()
                          else (Array.update (orderArr, !cursor, f); cursor := !cursor + 1; cp (f + 1))
                      in
                        cp s
                      end) sorted
                    val candMesh = permuteTriangles (m, Array.vector orderArr)
                    val candAcmr = Real.fromInt (simulateFifoCache (16, vCount, Mesh.indices candMesh)) / Real.fromInt tCount
                  in
                    if candAcmr <= maxAcmr + 1.0e~12 then candMesh
                    else tryClusterMax (maxClusterTris * 2)
                  end
              end
        in
          tryClusterMax 16
        end
    end

  (* ---- Linear vertex fetch optimization ---- *)

  fun optimizeVertexFetch (m : Mesh.t) : Mesh.t =
    let
      val vCount = Mesh.vertexCount m
      val idxs = Mesh.indices m
      val nIdx = Vector.length idxs
    in
      if vCount <= 1 orelse nIdx = 0 then m
      else
        let
          val oldToNew = Array.array (vCount, ~1)
          val newToOld = Array.array (vCount, 0)
          val cursor = ref 0
          fun scanIdx k =
            if k >= nIdx then ()
            else
              let val v = Vector.sub (idxs, k)
              in
                if Array.sub (oldToNew, v) < 0 then
                  (Array.update (oldToNew, v, !cursor);
                   Array.update (newToOld, !cursor, v);
                   cursor := !cursor + 1)
                else ();
                scanIdx (k + 1)
              end
          val () = scanIdx 0
          (* Append any unreferenced vertices deterministically *)
          fun appendUnref v =
            if v >= vCount then ()
            else
              (if Array.sub (oldToNew, v) < 0 then
                 (Array.update (oldToNew, v, !cursor);
                  Array.update (newToOld, !cursor, v);
                  cursor := !cursor + 1)
               else ();
               appendUnref (v + 1))
          val () = appendUnref 0
          val identityOrder =
            let
              fun chk v =
                if v >= vCount then true
                else if Array.sub (oldToNew, v) = v then chk (v + 1)
                else false
            in
              chk 0
            end
        in
          if identityOrder then m
          else remapVertices (m, Array.vector newToOld, Array.vector oldToNew)
        end
    end

  fun optimizeAll {cacheSize : int, overdrawThreshold : real} (m : Mesh.t) : Mesh.t =
    optimizeVertexFetch
      (optimizeOverdraw {threshold = overdrawThreshold}
        (optimizeVertexCache {cacheSize = cacheSize} (reindex m)))

  (* ---- Spatial GPU meshlets ---- *)

  fun boundingSphereFromPoints (pts : Geom3d.point3 vector) : Geom3d.point3 * real =
    let
      val n = Vector.length pts
    in
      if n = 0 then (Geom3d.origin3, 0.0)
      else if n = 1 then (Vector.sub (pts, 0), 0.0)
      else
        let
          (* Ritter's bounding sphere using scale-safe dist3 *)
          val p0 = Vector.sub (pts, 0)
          fun farthestFrom (target : Geom3d.point3) : Geom3d.point3 * real =
            let
              fun loop (i, bestP, bestD) =
                if i >= n then (bestP, bestD)
                else
                  let
                    val p = Vector.sub (pts, i)
                    val d = Geom3d.dist3 (p, target)
                  in
                    if d > bestD then loop (i + 1, p, d)
                    else loop (i + 1, bestP, bestD)
                  end
            in
              loop (0, target, 0.0)
            end
          val (pa, _) = farthestFrom p0
          val (pb, dab) = farthestFrom pa
          val initC = Geom3d.lerp3 (pa, pb, 0.5)
          val initR = 0.5 * dab
          fun refine (i, c, r) =
            if i >= n then (c, r)
            else
              let
                val p = Vector.sub (pts, i)
                val diff = Geom3d.diff3 (p, c)
                val d = Geom3d.norm3 diff
              in
                if d <= r then refine (i + 1, c, r)
                else
                  let
                    val r' = 0.5 * (r + d)
                    val shift = (r' - r) / d
                    val c' = Geom3d.add3 (c, Geom3d.scale3 (shift, diff))
                  in
                    refine (i + 1, c', r')
                  end
              end
          val (cFinal, rFinal) = refine (0, initC, initR)
          (* Ensure exact containment against rounding *)
          val (_, maxD) = farthestFrom cFinal
          val rSafe = Real.max (rFinal, maxD)
        in
          (cFinal, rSafe)
        end
    end

  fun buildMeshlets {maxVertices : int, maxTriangles : int, coneWeight : real} (m : Mesh.t) : meshlet vector =
    let
      val () =
        if maxVertices < 3 then
          MeshError.fail (MeshError.InvalidAttribute, "OPT_MESHLET_VERTS",
            "buildMeshlets maxVertices must be >= 3")
        else if maxTriangles < 1 then
          MeshError.fail (MeshError.InvalidAttribute, "OPT_MESHLET_TRIS",
            "buildMeshlets maxTriangles must be >= 1")
        else if not (Real.isFinite coneWeight) orelse coneWeight < 0.0 orelse coneWeight > 1.0 then
          MeshError.fail (MeshError.InvalidAttribute, "OPT_MESHLET_CONEWEIGHT",
            "buildMeshlets coneWeight must be in [0.0, 1.0]")
        else ()
      val tCount = Mesh.triangleCount m
      val vCount = Mesh.vertexCount m
    in
      if tCount = 0 orelse vCount = 0 then Vector.fromList []
      else
        let
          val pos = Mesh.positions m
          val idxs = Mesh.indices m
          fun getPt v = {
            x = RealVector.sub (pos, 3 * v),
            y = RealVector.sub (pos, 3 * v + 1),
            z = RealVector.sub (pos, 3 * v + 2)
          }

          val triCentroids = Vector.tabulate (tCount, fn f =>
            let
              val p0 = getPt (Vector.sub (idxs, 3 * f))
              val p1 = getPt (Vector.sub (idxs, 3 * f + 1))
              val p2 = getPt (Vector.sub (idxs, 3 * f + 2))
            in
              {x = #x p0 + ((#x p1 - #x p0) + (#x p2 - #x p0)) / 3.0,
               y = #y p0 + ((#y p1 - #y p0) + (#y p2 - #y p0)) / 3.0,
               z = #z p0 + ((#z p1 - #z p0) + (#z p2 - #z p0)) / 3.0}
            end)
          val triNormals = Vector.tabulate (tCount, fn f =>
            let
              val p0 = getPt (Vector.sub (idxs, 3 * f))
              val p1 = getPt (Vector.sub (idxs, 3 * f + 1))
              val p2 = getPt (Vector.sub (idxs, 3 * f + 2))
              val e1 = Geom3d.normalize3 (Geom3d.diff3 (p1, p0))
              val e2 = Geom3d.normalize3 (Geom3d.diff3 (p2, p0))
            in
              Geom3d.normalize3 (Geom3d.cross3 (e1, e2))
            end)

          (* Build vertex -> incident triangles adjacency *)
          val vDeg = Array.array (vCount, 0)
          fun cntDeg k =
            if k >= 3 * tCount then ()
            else
              let val v = Vector.sub (idxs, k)
              in Array.update (vDeg, v, Array.sub (vDeg, v) + 1); cntDeg (k + 1) end
          val () = cntDeg 0
          val vOff = Array.array (vCount + 1, 0)
          val () =
            let
              fun pref (v, acc) =
                if v >= vCount then Array.update (vOff, vCount, acc)
                else (Array.update (vOff, v, acc); pref (v + 1, acc + Array.sub (vDeg, v)))
            in
              pref (0, 0)
            end
          val vFill = Array.tabulate (vCount, fn v => Array.sub (vOff, v))
          val adjTris = Array.array (3 * tCount, 0)
          val () =
            let
              fun fill f =
                if f >= tCount then ()
                else
                  let
                    fun addV v =
                      let val p = Array.sub (vFill, v)
                      in Array.update (adjTris, p, f); Array.update (vFill, v, p + 1) end
                  in
                    addV (Vector.sub (idxs, 3 * f));
                    addV (Vector.sub (idxs, 3 * f + 1));
                    addV (Vector.sub (idxs, 3 * f + 2));
                    fill (f + 1)
                  end
            in
              fill 0
            end

          (* Sort triangles spatially by Morton-like / coordinate order for seed selection *)
          val bbox =
            case Mesh.bounds m of
              Geom3d.EmptyBox3 => {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0}
            | Geom3d.Box3 b => b
          val spanX = #maxX bbox - #minX bbox
          val spanY = #maxY bbox - #minY bbox
          val spanZ = #maxZ bbox - #minZ bbox
          val meshScale = Real.max (spanX, Real.max (spanY, spanZ))
          fun safeQuant (v : real, lo : real, hi : real) : int =
            let
              val span = hi - lo
              val frac =
                if Real.isFinite span then
                  if span <= 0.0 then 0.5
                  else
                    let val r = (v - lo) / span
                    in if Real.isFinite r then r else 0.5 end
                else
                  let val hs = hi * 0.5 - lo * 0.5
                  in
                    if hs <= 0.0 orelse not (Real.isFinite hs) then 0.5
                    else
                      let val r = (v * 0.5 - lo * 0.5) / hs
                      in if Real.isFinite r then r else 0.5 end
                  end
              val t = frac * 1023.0
            in
              if not (Real.isFinite t) orelse t <= 0.0 then 0
              else if t >= 1023.0 then 1023
              else Int.max (0, Int.min (1023, Real.floor t))
            end
          fun quantCoord (c : Geom3d.point3) : int =
            let
              val cx = safeQuant (#x c, #minX bbox, #maxX bbox)
              val cy = safeQuant (#y c, #minY bbox, #maxY bbox)
              val cz = safeQuant (#z c, #minZ bbox, #maxZ bbox)
            in
              cx * 1048576 + cy * 1024 + cz
            end
          val seedOrder = Array.tabulate (tCount, fn i => i)
          val () = ArraySort.sort (fn (a, b) =>
            Int.compare (quantCoord (Vector.sub (triCentroids, a)),
                         quantCoord (Vector.sub (triCentroids, b)))) seedOrder

          val emitted = Array.array (tCount, false)
          val vertLocal = Array.array (vCount, ~1)
          val candMark = Array.array (tCount, 0)
          val candStamp = ref 1
          val seedIdx = ref 0

          val meshletsDyn = DynArray.new (Int.max (4, tCount div maxTriangles + 1), {
            vertexIndices = Vector.fromList [],
            localTriangles = Vector.fromList [],
            boundCenter = Geom3d.origin3,
            boundRadius = 0.0,
            coneApex = Geom3d.origin3,
            coneAxis = Geom3d.unitZ,
            coneCutoff = 1.0
          })

          fun nextSeed () : int =
            if !seedIdx >= tCount then ~1
            else
              let val f = Array.sub (seedOrder, !seedIdx)
              in
                if Array.sub (emitted, f) then (seedIdx := !seedIdx + 1; nextSeed ())
                else f
              end

          fun finalizeMeshlet (mVerts : int DynArray.t, mTris : int DynArray.t) : meshlet =
            let
              val vc = DynArray.length mVerts
              val tc = DynArray.length mTris
              val vVec = DynArray.toVector mVerts
              val tVec = Vector.tabulate (tc, fn i =>
                let
                  val f = DynArray.sub (mTris, i)
                  val l0 = Array.sub (vertLocal, Vector.sub (idxs, 3 * f))
                  val l1 = Array.sub (vertLocal, Vector.sub (idxs, 3 * f + 1))
                  val l2 = Array.sub (vertLocal, Vector.sub (idxs, 3 * f + 2))
                in
                  (l0, l1, l2)
                end)
              val pts = Vector.tabulate (vc, fn i => getPt (Vector.sub (vVec, i)))
              val (bCenter, bRadius) = boundingSphereFromPoints pts

              (* Compute cone axis as average triangle normal *)
              val (axSum, nonDegen) =
                let
                  fun loop (i, acc, cnt) =
                    if i >= tc then (acc, cnt)
                    else
                      let val n = Vector.sub (triNormals, DynArray.sub (mTris, i))
                      in
                        if Real.== (Geom3d.normSq3 n, 0.0) then loop (i + 1, acc, cnt)
                        else loop (i + 1, Geom3d.addVec3 (acc, n), cnt + 1)
                      end
                in
                  loop (0, Geom3d.zeroVec3, 0)
                end
              val axisLenSq = Geom3d.normSq3 axSum
              val (coneApex, coneAxis, coneCutoff) =
                if nonDegen = 0 orelse axisLenSq <= 1.0e~24 then
                  (bCenter, Geom3d.unitZ, 1.0)
                else
                  let
                    val axis = Geom3d.normalize3 axSum
                    fun findMinDot (i, md) =
                      if i >= tc then md
                      else
                        let val n = Vector.sub (triNormals, DynArray.sub (mTris, i))
                        in
                          if Real.== (Geom3d.normSq3 n, 0.0) then findMinDot (i + 1, md)
                          else findMinDot (i + 1, Real.min (md, Geom3d.dot3 (n, axis)))
                        end
                    val minDot = findMinDot (0, 1.0)
                  in
                    if minDot <= 0.0 then (bCenter, axis, 1.0)
                    else
                      let
                        val cutoff = Math.sqrt (Real.max (0.0, 1.0 - minDot * minDot))
                        fun findMinDist (i, minD) =
                          if i >= tc then minD
                          else
                            let
                              val f = DynArray.sub (mTris, i)
                              val n = Vector.sub (triNormals, f)
                            in
                              if Real.== (Geom3d.normSq3 n, 0.0) then findMinDist (i + 1, minD)
                              else
                                let
                                  val denom = Geom3d.dot3 (axis, n)
                                in
                                  if denom <= 1.0e~12 then findMinDist (i + 1, minD)
                                  else
                                    let
                                      val p0 = getPt (Vector.sub (idxs, 3 * f))
                                      val p1 = getPt (Vector.sub (idxs, 3 * f + 1))
                                      val p2 = getPt (Vector.sub (idxs, 3 * f + 2))
                                      val d0 = Geom3d.dot3 (Geom3d.diff3 (p0, bCenter), n)
                                      val d1 = Geom3d.dot3 (Geom3d.diff3 (p1, bCenter), n)
                                      val d2 = Geom3d.dot3 (Geom3d.diff3 (p2, bCenter), n)
                                      val dMin = Real.min (d0, Real.min (d1, d2)) / denom
                                    in
                                      findMinDist (i + 1, Real.min (minD, dMin))
                                    end
                                end
                            end
                        val apexShift = findMinDist (0, 0.0)
                        val apex = Geom3d.add3 (bCenter, Geom3d.scale3 (apexShift, axis))
                      in
                        (apex, axis, cutoff)
                      end
                  end

              (* Clear vertLocal marks *)
              val () = DynArray.app (fn v => Array.update (vertLocal, v, ~1)) mVerts
            in
              {
                vertexIndices = vVec,
                localTriangles = tVec,
                boundCenter = bCenter,
                boundRadius = bRadius,
                coneApex = coneApex,
                coneAxis = coneAxis,
                coneCutoff = coneCutoff
              }
            end

          fun buildLoop () =
            let val s = nextSeed ()
            in
              if s < 0 then ()
              else
                let
                  val mVerts = DynArray.new (maxVertices, 0)
                  val mTris = DynArray.new (maxTriangles, 0)
                  val seedC = Vector.sub (triCentroids, s)
                  val sumCOff = ref Geom3d.zeroVec3
                  val sumN = ref Geom3d.zeroVec3

                  fun addTriToMeshlet f =
                    let
                      val i0 = Vector.sub (idxs, 3 * f)
                      val i1 = Vector.sub (idxs, 3 * f + 1)
                      val i2 = Vector.sub (idxs, 3 * f + 2)
                      fun ensureV v =
                        if Array.sub (vertLocal, v) >= 0 then ()
                        else
                          (Array.update (vertLocal, v, DynArray.length mVerts);
                           DynArray.push (mVerts, v))
                      val c = Vector.sub (triCentroids, f)
                      val n = Vector.sub (triNormals, f)
                    in
                      Array.update (emitted, f, true);
                      ensureV i0; ensureV i1; ensureV i2;
                      DynArray.push (mTris, f);
                      sumCOff := Geom3d.addVec3 (!sumCOff, Geom3d.diff3 (c, seedC));
                      sumN := Geom3d.addVec3 (!sumN, n)
                    end

                  fun newVertsNeeded f =
                    let
                      val i0 = Vector.sub (idxs, 3 * f)
                      val i1 = Vector.sub (idxs, 3 * f + 1)
                      val i2 = Vector.sub (idxs, 3 * f + 2)
                      val n0 = if Array.sub (vertLocal, i0) < 0 then 1 else 0
                      val n1 = if Array.sub (vertLocal, i1) < 0 andalso i1 <> i0 then 1 else 0
                      val n2 = if Array.sub (vertLocal, i2) < 0 andalso i2 <> i0 andalso i2 <> i1 then 1 else 0
                    in
                      n0 + n1 + n2
                    end

                  fun grow () =
                    if DynArray.length mTris >= maxTriangles then ()
                    else
                      let
                        val curV = DynArray.length mVerts
                        val curT = Real.fromInt (DynArray.length mTris)
                        val cent : Geom3d.point3 =
                          Geom3d.add3 (seedC, Geom3d.scale3 (1.0 / curT, !sumCOff))
                        val avgN = Geom3d.normalize3 (!sumN)
                        val stamp = !candStamp + 1
                        val () = candStamp := stamp

                        val bestF = ref ~1
                        val bestScore = ref Real.posInf

                        fun evalCand f =
                          if Array.sub (emitted, f) orelse Array.sub (candMark, f) = stamp then ()
                          else
                            (Array.update (candMark, f, stamp);
                             let val addV = newVertsNeeded f
                             in
                               if curV + addV <= maxVertices then
                                 let
                                   val distNorm =
                                     if meshScale > 0.0 andalso Real.isFinite meshScale then
                                       let val r = Geom3d.dist3 (Vector.sub (triCentroids, f), cent) / meshScale
                                       in if Real.isFinite r then r else 0.0 end
                                     else 0.0
                                   val n = Vector.sub (triNormals, f)
                                   val conePen =
                                     if Real.== (Geom3d.normSq3 avgN, 0.0) orelse Real.== (Geom3d.normSq3 n, 0.0) then 0.0
                                     else 0.5 * (1.0 - Geom3d.dot3 (n, avgN))
                                   val score = Real.fromInt addV + distNorm + coneWeight * conePen
                                 in
                                   if !bestF < 0 orelse score < !bestScore then
                                     (bestScore := score; bestF := f)
                                   else ()
                                 end
                               else ()
                             end)

                        val () = DynArray.app (fn v =>
                          let
                            val a = Array.sub (vOff, v)
                            val b = Array.sub (vOff, v + 1)
                            fun loopA p =
                              if p >= b then ()
                              else (evalCand (Array.sub (adjTris, p)); loopA (p + 1))
                          in
                            loopA a
                          end) mVerts
                      in
                        if !bestF >= 0 then
                          (addTriToMeshlet (!bestF); grow ())
                        else ()
                      end
                in
                  addTriToMeshlet s;
                  grow ();
                  DynArray.push (meshletsDyn, finalizeMeshlet (mVerts, mTris));
                  buildLoop ()
                end
            end
          val () = buildLoop ()
        in
          DynArray.toVector meshletsDyn
        end
    end
end
