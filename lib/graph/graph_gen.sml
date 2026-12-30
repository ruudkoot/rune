(* Classic, tree/DAG/planar, and huge-network random graph generators
   producing compact `GraphCsr.t` topologies via deterministic `Random.gen`.

   Implements: GRAPH_GEN *)
structure GraphGen :> GRAPH_GEN =
struct
  datatype platonic_solid =
      Tetrahedron
    | Cube
    | Octahedron
    | Dodecahedron
    | Icosahedron

  (* ---- Direct CSR builder from flat vertex/edge arrays ---- *)

  fun buildFromVectors (dir : GraphCsr.direction,
                        n : int,
                        edgeSrc : int vector,
                        edgeDst : int vector) : GraphCsr.t =
    let
      val lim = GraphLimits.defaultLimits
      val () = GraphLimits.checkNodes (lim, n)
      val m = Vector.length edgeSrc
      val () = GraphLimits.checkEdges (lim, m)
    in
      if n = 0 andalso m = 0 then GraphCsr.empty dir
      else
        let
          val counts = Array.array (n, 0)
          val undir = (dir = GraphCsr.Undirected)
          fun countLoop e =
            if e >= m then ()
            else
              let
                val u = Vector.sub (edgeSrc, e)
                val v = Vector.sub (edgeDst, e)
              in
                Array.update (counts, u, Array.sub (counts, u) + 1);
                if undir andalso u <> v then
                  Array.update (counts, v, Array.sub (counts, v) + 1)
                else ();
                countLoop (e + 1)
              end
          val () = countLoop 0

          val outPtrArr = Array.array (n + 1, 0)
          fun prefix (i, acc) =
            if i >= n then Array.update (outPtrArr, n, acc)
            else
              let val c = Array.sub (counts, i)
              in Array.update (outPtrArr, i, acc); prefix (i + 1, acc + c) end
          val () = prefix (0, 0)
          val totalAdj = Array.sub (outPtrArr, n)
          val cursor = Array.tabulate (n, fn i => Array.sub (outPtrArr, i))
          val outDstArr = Array.array (totalAdj, 0)
          val outEdgeArr = Array.array (totalAdj, 0)
          fun fillLoop e =
            if e >= m then ()
            else
              let
                val u = Vector.sub (edgeSrc, e)
                val v = Vector.sub (edgeDst, e)
                val pu = Array.sub (cursor, u)
              in
                Array.update (cursor, u, pu + 1);
                Array.update (outDstArr, pu, v);
                Array.update (outEdgeArr, pu, e);
                if undir andalso u <> v then
                  let val pv = Array.sub (cursor, v)
                  in
                    Array.update (cursor, v, pv + 1);
                    Array.update (outDstArr, pv, u);
                    Array.update (outEdgeArr, pv, e)
                  end
                else ();
                fillLoop (e + 1)
              end
          val () = fillLoop 0
          val edgeDir =
            case dir of
              GraphCsr.Mixed => SOME (Vector.tabulate (m, fn _ => true))
            | _ => NONE
        in
          GraphCsr.fromCsr {
            direction = dir,
            nodeCount = n,
            outPtr = Array.vector outPtrArr,
            outDst = Array.vector outDstArr,
            outEdge = Array.vector outEdgeArr,
            edgeSrc = edgeSrc,
            edgeDst = edgeDst,
            edgeWeights = NONE,
            edgeDirected = edgeDir
          }
        end
    end

  fun buildFromDyn (dir : GraphCsr.direction, n : int, srcDyn : int DynArray.t, dstDyn : int DynArray.t) : GraphCsr.t =
    let
      val m = DynArray.length srcDyn
      val edgeSrc = Vector.tabulate (m, fn i => DynArray.sub (srcDyn, i))
      val edgeDst = Vector.tabulate (m, fn i => DynArray.sub (dstDyn, i))
    in
      buildFromVectors (dir, n, edgeSrc, edgeDst)
    end

  fun buildFromPairs (dir : GraphCsr.direction, n : int, pairs : (int * int) list) : GraphCsr.t =
    let
      val m = length pairs
      val srcArr = Array.array (m, 0)
      val dstArr = Array.array (m, 0)
      fun load (_, []) = ()
        | load (i, (u, v) :: rest) =
            (Array.update (srcArr, i, u);
             Array.update (dstArr, i, v);
             load (i + 1, rest))
      val () = load (0, pairs)
    in
      buildFromVectors (dir, n, Array.vector srcArr, Array.vector dstArr)
    end

  fun addUndirOrDir (dir : GraphCsr.direction, u : int, v : int, srcDyn : int DynArray.t, dstDyn : int DynArray.t) =
    if dir = GraphCsr.Undirected then
      (DynArray.push (srcDyn, u); DynArray.push (dstDyn, v))
    else
      (DynArray.push (srcDyn, u); DynArray.push (dstDyn, v);
       DynArray.push (srcDyn, v); DynArray.push (dstDyn, u))

  fun checkNonNeg (name : string, x : int) =
    if x < 0 then
      GraphError.fail (GraphError.InvalidArgument, name ^ " must be non-negative")
    else ()

  fun checkProb (name : string, p : real) =
    if not (Real.isFinite p) orelse p < 0.0 orelse p > 1.0 then
      GraphError.fail (GraphError.InvalidArgument, name ^ " must be in [0, 1]")
    else ()

  fun checkLimNodes (n : int) =
    GraphLimits.checkNodes (GraphLimits.defaultLimits, n)

  fun checkLimEdges (m : int) =
    GraphLimits.checkEdges (GraphLimits.defaultLimits, m)

  fun checkLimNodesInf (nInf : IntInf.int) =
    let val maxN = #maxNodes GraphLimits.defaultLimits
    in
      if IntInf.< (nInf, 0) then
        GraphError.fail (GraphError.InvalidArgument, "negative node count")
      else if IntInf.> (nInf, IntInf.fromInt maxN) then
        GraphError.fail (GraphError.LimitExceeded, "node count exceeds defaultLimits.maxNodes")
      else ()
    end

  fun checkLimEdgesInf (mInf : IntInf.int) =
    let val maxE = #maxEdges GraphLimits.defaultLimits
    in
      if IntInf.< (mInf, 0) then
        GraphError.fail (GraphError.InvalidArgument, "negative edge count")
      else if IntInf.> (mInf, IntInf.fromInt maxE) then
        GraphError.fail (GraphError.LimitExceeded, "edge count exceeds defaultLimits.maxEdges")
      else ()
    end

  (* ---- Classic deterministic generators ---- *)

  fun complete (dir : GraphCsr.direction, n : int) : GraphCsr.t =
    let
      val () = checkNonNeg ("complete n", n)
      val () = checkLimNodes n
      val nInf = IntInf.fromInt n
      val pairsInf = IntInf.div (IntInf.* (nInf, IntInf.- (nInf, 1)), 2)
      val mInf = if dir = GraphCsr.Undirected then pairsInf else IntInf.* (pairsInf, 2)
      val () = checkLimEdgesInf mInf
      val srcDyn = DynArray.new (Int.max (8, n), 0)
      val dstDyn = DynArray.new (Int.max (8, n), 0)
      fun loopI i =
        if i >= n then ()
        else
          let
            fun loopJ j =
              if j >= n then ()
              else (addUndirOrDir (dir, i, j, srcDyn, dstDyn); loopJ (j + 1))
          in
            loopJ (i + 1);
            loopI (i + 1)
          end
      val () = loopI 0
    in
      buildFromDyn (dir, n, srcDyn, dstDyn)
    end

  fun cycle (dir : GraphCsr.direction, n : int) : GraphCsr.t =
    let
      val () = checkNonNeg ("cycle n", n)
      val () = checkLimNodes n
      val () = checkLimEdges (if n <= 1 then 0 else if n = 2 andalso dir <> GraphCsr.Undirected then 2 else n)
      val srcDyn = DynArray.new (Int.max (4, n), 0)
      val dstDyn = DynArray.new (Int.max (4, n), 0)
      val () =
        if n <= 1 then ()
        else if n = 2 then
          addUndirOrDir (dir, 0, 1, srcDyn, dstDyn)
        else
          let
            fun loop i =
              if i >= n then ()
              else
                (DynArray.push (srcDyn, i);
                 DynArray.push (dstDyn, (i + 1) mod n);
                 loop (i + 1))
          in loop 0 end
    in
      buildFromDyn (dir, n, srcDyn, dstDyn)
    end

  fun path (dir : GraphCsr.direction, n : int) : GraphCsr.t =
    let
      val () = checkNonNeg ("path n", n)
      val () = checkLimNodes n
      val m = if n <= 1 then 0 else n - 1
      val () = checkLimEdges m
      val srcVec = Vector.tabulate (m, fn i => i)
      val dstVec = Vector.tabulate (m, fn i => i + 1)
    in
      buildFromVectors (dir, n, srcVec, dstVec)
    end

  fun wheel (dir : GraphCsr.direction, n : int) : GraphCsr.t =
    let
      val () = checkNonNeg ("wheel n", n)
      val () = checkLimNodes n
    in
      if n <= 3 then complete (dir, n)
      else
        let
          val mult = if dir = GraphCsr.Undirected then 2 else 4
          val () = checkLimEdgesInf (IntInf.* (IntInf.fromInt mult, IntInf.fromInt (n - 1)))
          val srcDyn = DynArray.new (2 * n, 0)
          val dstDyn = DynArray.new (2 * n, 0)
          fun addSpokes i =
            if i >= n then ()
            else (addUndirOrDir (dir, 0, i, srcDyn, dstDyn); addSpokes (i + 1))
          fun addRim i =
            if i >= n then ()
            else
              let val nxt = if i + 1 >= n then 1 else i + 1
              in
                addUndirOrDir (dir, i, nxt, srcDyn, dstDyn);
                addRim (i + 1)
              end
          val () = addSpokes 1
          val () = addRim 1
        in
          buildFromDyn (dir, n, srcDyn, dstDyn)
        end
    end

  fun star (dir : GraphCsr.direction, n : int) : GraphCsr.t =
    let
      val () = checkNonNeg ("star n", n)
      val () = checkLimNodes n
      val m = if n <= 1 then 0 else n - 1
      val () = checkLimEdges m
      val srcVec = Vector.tabulate (m, fn _ => 0)
      val dstVec = Vector.tabulate (m, fn i => i + 1)
    in
      buildFromVectors (dir, n, srcVec, dstVec)
    end

  fun completeBipartite (dir : GraphCsr.direction, n1 : int, n2 : int) : GraphCsr.t =
    let
      val () = checkNonNeg ("completeBipartite n1", n1)
      val () = checkNonNeg ("completeBipartite n2", n2)
      val n1Inf = IntInf.fromInt n1
      val n2Inf = IntInf.fromInt n2
      val () = checkLimNodesInf (IntInf.+ (n1Inf, n2Inf))
      val mult = if dir = GraphCsr.Undirected then 1 else 2
      val () = checkLimEdgesInf (IntInf.* (IntInf.fromInt mult, IntInf.* (n1Inf, n2Inf)))
      val n = n1 + n2
      val srcDyn = DynArray.new (Int.max (8, n1 * n2), 0)
      val dstDyn = DynArray.new (Int.max (8, n1 * n2), 0)
      fun loopI i =
        if i >= n1 then ()
        else
          let
            fun loopJ j =
              if j >= n2 then ()
              else (addUndirOrDir (dir, i, n1 + j, srcDyn, dstDyn); loopJ (j + 1))
          in
            loopJ 0;
            loopI (i + 1)
          end
      val () = loopI 0
    in
      buildFromDyn (dir, n, srcDyn, dstDyn)
    end

  fun grid (dir : GraphCsr.direction, {rows : int, cols : int}) : GraphCsr.t =
    let
      val () = checkNonNeg ("grid rows", rows)
      val () = checkNonNeg ("grid cols", cols)
      val rInf = IntInf.fromInt rows
      val cInf = IntInf.fromInt cols
      val () = checkLimNodesInf (IntInf.* (rInf, cInf))
      val mInf =
        if rows = 0 orelse cols = 0 then 0
        else IntInf.+ (IntInf.* (rInf, IntInf.fromInt (cols - 1)),
                       IntInf.* (cInf, IntInf.fromInt (rows - 1)))
      val () = checkLimEdgesInf mInf
      val n = rows * cols
      val srcDyn = DynArray.new (Int.max (8, 2 * n), 0)
      val dstDyn = DynArray.new (Int.max (8, 2 * n), 0)
      fun loopR r =
        if r >= rows then ()
        else
          let
            fun loopC c =
              if c >= cols then ()
              else
                let val u = r * cols + c
                in
                  if c + 1 < cols then (DynArray.push (srcDyn, u); DynArray.push (dstDyn, u + 1)) else ();
                  if r + 1 < rows then (DynArray.push (srcDyn, u); DynArray.push (dstDyn, u + cols)) else ();
                  loopC (c + 1)
                end
          in
            loopC 0;
            loopR (r + 1)
          end
      val () = loopR 0
    in
      buildFromDyn (dir, n, srcDyn, dstDyn)
    end

  fun torus (dir : GraphCsr.direction, {rows : int, cols : int}) : GraphCsr.t =
    let
      val () = checkNonNeg ("torus rows", rows)
      val () = checkNonNeg ("torus cols", cols)
      val rInf = IntInf.fromInt rows
      val cInf = IntInf.fromInt cols
      val nInf = IntInf.* (rInf, cInf)
      val () = checkLimNodesInf nInf
      val hInf =
        if rows = 0 then 0
        else if cols >= 3 then nInf
        else if cols = 2 then (if dir = GraphCsr.Undirected then rInf else IntInf.* (2, rInf))
        else 0
      val vInf =
        if cols = 0 then 0
        else if rows >= 3 then nInf
        else if rows = 2 then (if dir = GraphCsr.Undirected then cInf else IntInf.* (2, cInf))
        else 0
      val () = checkLimEdgesInf (IntInf.+ (hInf, vInf))
      val n = rows * cols
      val srcDyn = DynArray.new (Int.max (8, 2 * n), 0)
      val dstDyn = DynArray.new (Int.max (8, 2 * n), 0)
      fun loopR r =
        if r >= rows then ()
        else
          let
            fun loopC c =
              if c >= cols then ()
              else
                let val u = r * cols + c
                in
                  if cols >= 3 orelse (cols = 2 andalso (c = 0 orelse dir <> GraphCsr.Undirected)) then
                    (DynArray.push (srcDyn, u);
                     DynArray.push (dstDyn, r * cols + ((c + 1) mod cols)))
                  else ();
                  if rows >= 3 orelse (rows = 2 andalso (r = 0 orelse dir <> GraphCsr.Undirected)) then
                    (DynArray.push (srcDyn, u);
                     DynArray.push (dstDyn, ((r + 1) mod rows) * cols + c))
                  else ();
                  loopC (c + 1)
                end
          in
            loopC 0;
            loopR (r + 1)
          end
      val () = loopR 0
    in
      buildFromDyn (dir, n, srcDyn, dstDyn)
    end

  fun hypercube (dir : GraphCsr.direction, d : int) : GraphCsr.t =
    let
      val () =
        if d < 0 orelse d > 20 then
          GraphError.fail (GraphError.InvalidArgument, "hypercube dimension must be in 0..20")
        else ()
      val n = Word.toInt (Word.<< (0w1, Word.fromInt d))
      val () = checkLimNodes n
      val ndInf = IntInf.* (IntInf.fromInt n, IntInf.fromInt d)
      val () = checkLimEdgesInf (if dir = GraphCsr.Undirected then IntInf.div (ndInf, 2) else ndInf)
      val srcDyn = DynArray.new (Int.max (8, n * Int.max (1, d)), 0)
      val dstDyn = DynArray.new (Int.max (8, n * Int.max (1, d)), 0)
      val undir = (dir = GraphCsr.Undirected)
      fun loopU u =
        if u >= n then ()
        else
          let
            fun loopB b =
              if b >= d then ()
              else
                let
                  val v = Word.toInt (Word.xorb (Word.fromInt u, Word.<< (0w1, Word.fromInt b)))
                in
                  if not undir orelse u < v then
                    (DynArray.push (srcDyn, u); DynArray.push (dstDyn, v))
                  else ();
                  loopB (b + 1)
                end
          in
            loopB 0;
            loopU (u + 1)
          end
      val () = loopU 0
    in
      buildFromDyn (dir, n, srcDyn, dstDyn)
    end

  fun petersen (dir : GraphCsr.direction) : GraphCsr.t =
    let
      val base = [
        (0, 1), (1, 2), (2, 3), (3, 4), (4, 0),
        (0, 5), (1, 6), (2, 7), (3, 8), (4, 9),
        (5, 7), (7, 9), (9, 6), (6, 8), (8, 5)
      ]
      val pairs =
        if dir = GraphCsr.Undirected then base
        else List.foldr (fn ((u, v), acc) => (u, v) :: (v, u) :: acc) [] base
    in
      buildFromPairs (dir, 10, pairs)
    end

  fun platonic (dir : GraphCsr.direction, solid : platonic_solid) : GraphCsr.t =
    let
      val (n, base) =
        case solid of
          Tetrahedron =>
            (4, [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)])
        | Cube =>
            (8, [(0, 1), (0, 2), (0, 4), (1, 3), (1, 5), (2, 3),
                 (2, 6), (3, 7), (4, 5), (4, 6), (5, 7), (6, 7)])
        | Octahedron =>
            (6, [(0, 1), (0, 2), (0, 3), (0, 4), (5, 1), (5, 2),
                 (5, 3), (5, 4), (1, 2), (2, 3), (3, 4), (4, 1)])
        | Dodecahedron =>
            (20, [
              (0, 1), (1, 2), (2, 3), (3, 4), (4, 0),
              (0, 5), (1, 6), (2, 7), (3, 8), (4, 9),
              (5, 10), (10, 6), (6, 11), (11, 7), (7, 12),
              (12, 8), (8, 13), (13, 9), (9, 14), (14, 5),
              (10, 15), (11, 16), (12, 17), (13, 18), (14, 19),
              (15, 16), (16, 17), (17, 18), (18, 19), (19, 15)
            ])
        | Icosahedron =>
            (12, [
              (0, 1), (0, 2), (0, 3), (0, 4), (0, 5),
              (1, 2), (2, 3), (3, 4), (4, 5), (5, 1),
              (1, 6), (2, 6), (2, 7), (3, 7), (3, 8),
              (4, 8), (4, 9), (5, 9), (5, 10), (1, 10),
              (6, 7), (7, 8), (8, 9), (9, 10), (10, 6),
              (11, 6), (11, 7), (11, 8), (11, 9), (11, 10)
            ])
      val pairs =
        if dir = GraphCsr.Undirected then base
        else List.foldr (fn ((u, v), acc) => (u, v) :: (v, u) :: acc) [] base
    in
      buildFromPairs (dir, n, pairs)
    end

  (* ---- Trees, DAGs, series-parallel, and planar graphs ---- *)

  fun randomTree (dir : GraphCsr.direction, n : int) (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val () = checkNonNeg ("randomTree n", n)
      val () = checkLimNodes n
      val () = checkLimEdges (if n <= 1 then 0 else n - 1)
    in
      if n <= 1 then (buildFromPairs (dir, n, []), rng0)
      else if n = 2 then (buildFromPairs (dir, 2, [(0, 1)]), rng0)
      else
        let
          val prufer = Array.array (n - 2, 0)
          val deg = Array.array (n, 1)
          fun genSeq (i, g) =
            if i >= n - 2 then g
            else
              let val (v, g') = Random.int (0, n - 1) g
              in
                Array.update (prufer, i, v);
                Array.update (deg, v, Array.sub (deg, v) + 1);
                genSeq (i + 1, g')
              end
          val rng1 = genSeq (0, rng0)

          val srcArr = Array.array (n - 1, 0)
          val dstArr = Array.array (n - 1, 0)

          fun firstLeaf p =
            if p >= n then p
            else if Array.sub (deg, p) = 1 then p
            else firstLeaf (p + 1)

          val ptr0 = firstLeaf 0
          fun build (i, ptr, leaf) =
            if i >= n - 2 then
              let
                fun findTwo (u, fst) =
                  if u >= n then (fst, 0)
                  else if Array.sub (deg, u) = 1 then
                    if fst < 0 then findTwo (u + 1, u) else (fst, u)
                  else findTwo (u + 1, fst)
                val (u, v) = findTwo (0, ~1)
              in
                Array.update (srcArr, n - 2, u);
                Array.update (dstArr, n - 2, v)
              end
            else
              let
                val v = Array.sub (prufer, i)
                val () = Array.update (srcArr, i, leaf)
                val () = Array.update (dstArr, i, v)
                val dv = Array.sub (deg, v) - 1
                val () = Array.update (deg, leaf, 0)
                val () = Array.update (deg, v, dv)
              in
                if dv = 1 andalso v < ptr then
                  build (i + 1, ptr, v)
                else
                  let
                    val nextPtr = firstLeaf (ptr + 1)
                  in
                    build (i + 1, nextPtr, nextPtr)
                  end
              end
          val () = build (0, ptr0, ptr0)
        in
          (buildFromVectors (dir, n, Array.vector srcArr, Array.vector dstArr), rng1)
        end
    end

  fun shuffleArray (arr : int array, g0 : Random.gen) : Random.gen =
    let
      val n = Array.length arr
      fun loop (i, g) =
        if i <= 0 then g
        else
          let
            val (j, g') = Random.int (0, i) g
            val tmp = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, tmp);
            loop (i - 1, g')
          end
    in
      loop (n - 1, g0)
    end

  val maxGeoSkip : int = Option.getOpt (Int.maxInt, 1073741823) div 4

  fun drawGeoSkip (p : real, g : Random.gen) : int * Random.gen =
    if p >= 1.0 then (0, g)
    else if p <= 0.0 then (maxGeoSkip, g)
    else
      let
        val (u, g') = Random.real g
        val r = if u <= 0.0 then 1.0e~16 else if u >= 1.0 then 1.0 - 1.0e~16 else u
        val ln1mP =
          if p < 1.0e~4 then ~(p * (1.0 + p * (0.5 + p / 3.0)))
          else Math.ln (1.0 - p)
      in
        if ln1mP >= 0.0 then (maxGeoSkip, g')
        else
          let
            val q = Math.ln (1.0 - r) / ln1mP
            val skip =
              if not (Real.isFinite q) orelse q >= Real.fromInt maxGeoSkip then maxGeoSkip
              else (Real.floor q handle Overflow => maxGeoSkip)
          in
            (if skip < 0 then 0 else skip, g')
          end
      end

  fun randomDag {n : int, edgeProb : real, permute : bool} (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val () = checkNonNeg ("randomDag n", n)
      val () = checkLimNodes n
      val () = checkProb ("randomDag edgeProb", edgeProb)
      val () =
        if edgeProb >= 1.0 then
          let val nInf = IntInf.fromInt n
          in checkLimEdgesInf (IntInf.div (IntInf.* (nInf, IntInf.- (nInf, 1)), 2)) end
        else ()
    in
      if n <= 1 orelse Real.== (edgeProb, 0.0) then (buildFromPairs (GraphCsr.Directed, n, []), rng0)
      else
        let
          val perm = Array.tabulate (n, fn i => i)
          val rng1 = if permute then shuffleArray (perm, rng0) else rng0
          val srcDyn = DynArray.new (Int.max (8, n), 0)
          val dstDyn = DynArray.new (Int.max (8, n), 0)

          fun step (i, j, g) =
            if i >= n - 1 then g
            else if edgeProb >= 1.0 then
              let
                fun addAll jj =
                  if jj >= n then ()
                  else
                    (DynArray.push (srcDyn, Array.sub (perm, i));
                     DynArray.push (dstDyn, Array.sub (perm, jj));
                     addAll (jj + 1))
              in
                addAll (i + 1);
                step (i + 1, i + 2, g)
              end
            else
              let
                val (skip, g') = drawGeoSkip (edgeProb, g)
                fun advance (ii, jj, rem) =
                  if ii >= n - 1 then (ii, jj)
                  else if jj + rem < n then (ii, jj + rem)
                  else advance (ii + 1, ii + 2, rem - (n - jj))
                val (ni, nj) = advance (i, j, skip)
              in
                if ni >= n - 1 then g'
                else
                  (DynArray.push (srcDyn, Array.sub (perm, ni));
                   DynArray.push (dstDyn, Array.sub (perm, nj));
                   if nj + 1 < n then step (ni, nj + 1, g')
                   else step (ni + 1, ni + 2, g'))
              end

          val rng2 = step (0, 1, rng1)
        in
          (buildFromDyn (GraphCsr.Directed, n, srcDyn, dstDyn), rng2)
        end
    end

  fun seriesParallel (dir : GraphCsr.direction, n : int) (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val () = checkNonNeg ("seriesParallel n", n)
      val () = checkLimNodes n
    in
      if n <= 1 then (buildFromPairs (dir, n, []), rng0)
      else if n = 2 then (buildFromPairs (dir, 2, [(0, 1)]), rng0)
      else
        let
          (* Grow a 2-terminal SP graph by picking an existing edge (u, v) and
             either subdividing it in series (u -> w -> v) or attaching a degree-2 vertex
             in parallel (u - w - v) -- both preserve series-parallel structure *)
          val edges = DynArray.new (2 * n, (0, 1))
          val () = DynArray.push (edges, (0, 1))
          fun grow (nextV, g) =
            if nextV >= n then g
            else
              let
                val mCur = DynArray.length edges
                val (ei, g1) = Random.int (0, mCur - 1) g
                val (u, v) = DynArray.sub (edges, ei)
                val (isSeries, g2) = Random.bool g1
              in
                if isSeries then
                  (* Replace (u, v) with (u, nextV) and (nextV, v) *)
                  (DynArray.update (edges, ei, (u, nextV));
                   DynArray.push (edges, (nextV, v)))
                else
                  (* Keep (u, v) and add parallel path u - nextV - v *)
                  (DynArray.push (edges, (u, nextV));
                   DynArray.push (edges, (nextV, v)));
                grow (nextV + 1, g2)
              end
          val rng1 = grow (2, rng0)
          val m = DynArray.length edges
          val srcVec = Vector.tabulate (m, fn i => #1 (DynArray.sub (edges, i)))
          val dstVec = Vector.tabulate (m, fn i => #2 (DynArray.sub (edges, i)))
        in
          (buildFromVectors (dir, n, srcVec, dstVec), rng1)
        end
    end

  fun maximalPlanar (dir : GraphCsr.direction, n : int) (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val () = checkNonNeg ("maximalPlanar n", n)
      val () = checkLimNodes n
      val () = if n > 3 then checkLimEdgesInf (IntInf.- (IntInf.* (3, IntInf.fromInt n), 6)) else ()
    in
      if n <= 3 then (complete (dir, n), rng0)
      else
        let
          val srcDyn = DynArray.new (3 * n, 0)
          val dstDyn = DynArray.new (3 * n, 0)
          val () =
            (DynArray.push (srcDyn, 0); DynArray.push (dstDyn, 1);
             DynArray.push (srcDyn, 1); DynArray.push (dstDyn, 2);
             DynArray.push (srcDyn, 2); DynArray.push (dstDyn, 0))
          val faces = DynArray.new (2 * n, (0, 1, 2))
          val () = DynArray.push (faces, (0, 1, 2))
          fun grow (v, g) =
            if v >= n then g
            else
              let
                val nf = DynArray.length faces
                val (fi, g1) = Random.int (0, nf - 1) g
                val (a, b, c) = DynArray.sub (faces, fi)
              in
                DynArray.push (srcDyn, v); DynArray.push (dstDyn, a);
                DynArray.push (srcDyn, v); DynArray.push (dstDyn, b);
                DynArray.push (srcDyn, v); DynArray.push (dstDyn, c);
                DynArray.update (faces, fi, (v, a, b));
                DynArray.push (faces, (v, b, c));
                DynArray.push (faces, (v, c, a));
                grow (v + 1, g1)
              end
          val rng1 = grow (3, rng0)
        in
          (buildFromDyn (dir, n, srcDyn, dstDyn), rng1)
        end
    end

  (* ---- Random and huge-network models ---- *)

  fun erdosRenyiGnp {direction : GraphCsr.direction, n : int, p : real, selfLoops : bool}
                    (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val () = checkNonNeg ("erdosRenyiGnp n", n)
      val () = checkLimNodes n
      val () = checkProb ("erdosRenyiGnp p", p)
      val () =
        if p >= 1.0 then
          let
            val nInf = IntInf.fromInt n
            val base =
              if direction = GraphCsr.Undirected then IntInf.div (IntInf.* (nInf, IntInf.- (nInf, 1)), 2)
              else IntInf.* (nInf, IntInf.- (nInf, 1))
          in
            checkLimEdgesInf (if selfLoops then IntInf.+ (base, nInf) else base)
          end
        else ()
    in
      if n = 0 orelse Real.== (p, 0.0) then (buildFromPairs (direction, n, []), rng0)
      else
        let
          val srcDyn = DynArray.new (Int.max (16, n), 0)
          val dstDyn = DynArray.new (Int.max (16, n), 0)
          val undir = (direction = GraphCsr.Undirected)
          val rng1 =
            if undir then
              let
                val vInit = if selfLoops then 0 else 1
                fun loop (v, w, g) =
                  if v >= n then g
                  else
                    let
                      val (skip, g') = drawGeoSkip (p, g)
                      fun step (vv, ww, rem) =
                        if vv >= n then (vv, ww)
                        else
                          let val limitW = if selfLoops then vv else vv - 1
                          in
                            if ww + rem <= limitW then (vv, ww + rem)
                            else step (vv + 1, 0, rem - (limitW - ww + 1))
                          end
                      val (nv, nw) = step (v, w, skip)
                    in
                      if nv >= n then g'
                      else
                        (DynArray.push (srcDyn, nw);
                         DynArray.push (dstDyn, nv);
                         loop (nv, nw + 1, g'))
                    end
              in
                loop (vInit, 0, rng0)
              end
            else
              let
                fun loop (u, v, g) =
                  if u >= n then g
                  else
                    let
                      val (skip, g') = drawGeoSkip (p, g)
                      fun step (uu, vv, rem) =
                        if uu >= n then (uu, vv)
                        else if vv + rem < n then (uu, vv + rem)
                        else step (uu + 1, 0, rem - (n - vv))
                      val (nu, nv) = step (u, v, skip)
                    in
                      if nu >= n then g'
                      else
                        (if selfLoops orelse nu <> nv then
                           (DynArray.push (srcDyn, nu); DynArray.push (dstDyn, nv))
                         else ();
                         if nv + 1 < n then loop (nu, nv + 1, g')
                         else loop (nu + 1, 0, g'))
                    end
              in
                loop (0, 0, rng0)
              end
        in
          (buildFromDyn (direction, n, srcDyn, dstDyn), rng1)
        end
    end

  structure Word64Key =
  struct
    type hash_key = Word64.word
    fun hash w =
      let
        val x1 = Word64.xorb (w, Word64.>> (w, 0w30))
        val x2 = Word64.* (x1, 0wxbf58476d1ce4e5b9)
        val x3 = Word64.xorb (x2, Word64.>> (x2, 0w27))
      in
        Word32.fromLarge (Word64.toLarge x3)
      end
    fun same (a, b) = (a = b)
  end

  structure PairTable = HashTableFn (Word64Key)

  fun packPair (u : int, v : int) : Word64.word =
    Word64.orb (Word64.<< (Word64.fromInt u, 0w32), Word64.fromInt v)

  fun erdosRenyiGnm {direction : GraphCsr.direction, n : int, m : int, selfLoops : bool}
                    (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val () = checkNonNeg ("erdosRenyiGnm n", n)
      val () = checkNonNeg ("erdosRenyiGnm m", m)
      val () = checkLimNodes n
      val () = checkLimEdges m
      val undir = (direction = GraphCsr.Undirected)
      val nInf = IntInf.fromInt n
      val cap : IntInf.int =
        if undir then
          let val noLoop = IntInf.div (IntInf.* (nInf, IntInf.- (nInf, 1)), 2)
          in if selfLoops then IntInf.+ (noLoop, nInf) else noLoop end
        else
          let val noLoop = IntInf.* (nInf, IntInf.- (nInf, 1))
          in if selfLoops then IntInf.+ (noLoop, nInf) else noLoop end
      val mInf = IntInf.fromInt m
      val () =
        if IntInf.> (mInf, cap) then
          GraphError.fail (GraphError.InvalidArgument, "erdosRenyiGnm m exceeds graph capacity")
        else ()
    in
      if m = 0 then (buildFromPairs (direction, n, []), rng0)
      else if IntInf.<= (IntInf.* (mInf, 4), cap) then
        (* Sparse rejection sampling with O(m) hash table *)
        let
          val tbl : unit PairTable.table = PairTable.new (Int.max (16, 2 * m))
          val srcArr = Array.array (m, 0)
          val dstArr = Array.array (m, 0)
          fun loop (cnt, g) =
            if cnt >= m then g
            else
              let
                val (u0, g1) = Random.int (0, n - 1) g
                val (v0, g2) = Random.int (0, n - 1) g1
              in
                if not selfLoops andalso u0 = v0 then loop (cnt, g2)
                else
                  let
                    val (u, v) = if undir andalso u0 > v0 then (v0, u0) else (u0, v0)
                    val key = packPair (u, v)
                  in
                    case PairTable.find (tbl, key) of
                      SOME () => loop (cnt, g2)
                    | NONE =>
                        (PairTable.insert (tbl, key, ());
                         Array.update (srcArr, cnt, u);
                         Array.update (dstArr, cnt, v);
                         loop (cnt + 1, g2))
                  end
              end
          val rng1 = loop (0, rng0)
        in
          (buildFromVectors (direction, n, Array.vector srcArr, Array.vector dstArr), rng1)
        end
      else
        (* Dense case: cap is small enough to sample via Fisher-Yates / enumeration *)
        let
          val capInt = IntInf.toInt cap
          val poolU = Array.array (capInt, 0)
          val poolV = Array.array (capInt, 0)
          val idxRef = ref 0
          fun fillU u =
            if u >= n then ()
            else
              let
                val startV = if undir then u else 0
                fun fillV v =
                  if v >= n then ()
                  else
                    (if selfLoops orelse u <> v then
                       let val i = !idxRef
                       in
                         Array.update (poolU, i, u);
                         Array.update (poolV, i, v);
                         idxRef := i + 1
                       end
                     else ();
                     fillV (v + 1))
              in
                fillV startV;
                fillU (u + 1)
              end
          val () = fillU 0
          val srcArr = Array.array (m, 0)
          val dstArr = Array.array (m, 0)
          fun select (i, g) =
            if i >= m then g
            else
              let
                val (j, g') = Random.int (i, capInt - 1) g
                val ui = Array.sub (poolU, i)
                val vi = Array.sub (poolV, i)
                val uj = Array.sub (poolU, j)
                val vj = Array.sub (poolV, j)
              in
                Array.update (poolU, j, ui);
                Array.update (poolV, j, vi);
                Array.update (srcArr, i, uj);
                Array.update (dstArr, i, vj);
                select (i + 1, g')
              end
          val rng1 = select (0, rng0)
        in
          (buildFromVectors (direction, n, Array.vector srcArr, Array.vector dstArr), rng1)
        end
    end

  fun wattsStrogatz {direction : GraphCsr.direction, n : int, k : int, beta : real}
                    (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val () = checkNonNeg ("wattsStrogatz n", n)
      val () = checkProb ("wattsStrogatz beta", beta)
      val () =
        if k < 0 orelse k mod 2 <> 0 orelse (n = 0 andalso k > 0) orelse (n > 0 andalso k >= n) then
          GraphError.fail (GraphError.InvalidArgument, "wattsStrogatz requires even 0 <= k < n")
        else ()
      val () = checkLimNodes n
      val mInf =
        if direction = GraphCsr.Undirected then
          IntInf.* (IntInf.fromInt n, IntInf.fromInt (k div 2))
        else
          IntInf.* (IntInf.fromInt n, IntInf.fromInt k)
      val () = checkLimEdgesInf mInf
    in
      if n = 0 orelse k = 0 then (buildFromPairs (direction, n, []), rng0)
      else
        let
          val halfK = k div 2
          val adj = Array.array (n, IntSet.empty)
          fun addRing (u, j) =
            if j > halfK then ()
            else
              let val v = (u + j) mod n
              in
                Array.update (adj, u, IntSet.add (Array.sub (adj, u), v));
                Array.update (adj, v, IntSet.add (Array.sub (adj, v), u));
                addRing (u, j + 1)
              end
          val () =
            let fun lp u = if u >= n then () else (addRing (u, 1); lp (u + 1))
            in lp 0 end

          fun rewireStep (j, u, g) =
            if j > halfK then g
            else if u >= n then rewireStep (j + 1, 0, g)
            else
              let
                val v = (u + j) mod n
                val (p, g1) = Random.real g
              in
                if p < beta andalso IntSet.size (Array.sub (adj, u)) < n - 1 then
                  let
                    fun pickNew gCur =
                      let val (cand, gNext) = Random.int (0, n - 1) gCur
                      in
                        if cand = u orelse IntSet.member (Array.sub (adj, u), cand) then
                          pickNew gNext
                        else (cand, gNext)
                      end
                    val (w, g2) = pickNew g1
                  in
                    Array.update (adj, u, IntSet.add (IntSet.remove (Array.sub (adj, u), v), w));
                    Array.update (adj, v, IntSet.remove (Array.sub (adj, v), u));
                    Array.update (adj, w, IntSet.add (Array.sub (adj, w), u));
                    rewireStep (j, u + 1, g2)
                  end
                else
                  rewireStep (j, u + 1, g1)
              end
          val rng1 = rewireStep (1, 0, rng0)

          val srcDyn = DynArray.new (n * halfK, 0)
          val dstDyn = DynArray.new (n * halfK, 0)
          val undir = (direction = GraphCsr.Undirected)
          val () =
            let
              fun lp u =
                if u >= n then ()
                else
                  (IntSet.app (fn v =>
                    if not undir orelse u < v then
                      (DynArray.push (srcDyn, u); DynArray.push (dstDyn, v))
                    else ()) (Array.sub (adj, u));
                   lp (u + 1))
            in lp 0 end
        in
          (buildFromDyn (direction, n, srcDyn, dstDyn), rng1)
        end
    end

  fun barabasiAlbert {direction : GraphCsr.direction, n : int, m : int}
                     (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val () = checkNonNeg ("barabasiAlbert n", n)
      val () = checkNonNeg ("barabasiAlbert m", m)
      val () =
        if n > 0 andalso m >= n then
          GraphError.fail (GraphError.InvalidArgument, "barabasiAlbert requires m < n")
        else ()
      val () = checkLimNodes n
      val () =
        if n > 1 andalso m > 0 then
          checkLimEdgesInf (IntInf.* (IntInf.fromInt (n - m), IntInf.fromInt m))
        else ()
    in
      if n <= 1 orelse m = 0 then (buildFromPairs (direction, n, []), rng0)
      else
        let
          val numEdges = (n - m) * m
          val srcArr = Array.array (numEdges, 0)
          val dstArr = Array.array (numEdges, 0)
          val stubs = Array.array (2 * numEdges, 0)
          val edgeIdx = ref 0
          val stubLen = ref 0

          fun emitEdge (u, v) =
            let
              val ei = !edgeIdx
              val sl = !stubLen
            in
              Array.update (srcArr, ei, u);
              Array.update (dstArr, ei, v);
              Array.update (stubs, sl, u);
              Array.update (stubs, sl + 1, v);
              edgeIdx := ei + 1;
              stubLen := sl + 2
            end

          (* Seed star: node m connects to 0 .. m - 1 *)
          val () =
            let fun lp i = if i >= m then () else (emitEdge (m, i); lp (i + 1))
            in lp 0 end

          val chosen = Array.array (m, 0)
          fun step (source, g) =
            if source >= n then g
            else
              let
                val curStubs = !stubLen
                fun pickTargets (cnt, gCur) =
                  if cnt >= m then gCur
                  else
                    let
                      val (idx, gNext) = Random.int (0, curStubs - 1) gCur
                      val target = Array.sub (stubs, idx)
                      fun dup i =
                        if i >= cnt then false
                        else if Array.sub (chosen, i) = target then true
                        else dup (i + 1)
                    in
                      if dup 0 then pickTargets (cnt, gNext)
                      else (Array.update (chosen, cnt, target); pickTargets (cnt + 1, gNext))
                    end
                val g1 = pickTargets (0, g)
                fun addChosen i =
                  if i >= m then ()
                  else (emitEdge (source, Array.sub (chosen, i)); addChosen (i + 1))
                val () = addChosen 0
              in
                step (source + 1, g1)
              end
          val rng1 = step (m + 1, rng0)
        in
          (buildFromVectors (direction, n, Array.vector srcArr, Array.vector dstArr), rng1)
        end
    end

  fun sbmWithTruth {direction : GraphCsr.direction, sizes : int list, probs : real vector vector}
                   (rng0 : Random.gen) : {graph : GraphCsr.t, communities : int vector} * Random.gen =
    let
      val k = length sizes
      val () = List.app (fn s => checkNonNeg ("sbm block size", s)) sizes
      val () =
        if Vector.length probs <> k then
          GraphError.fail (GraphError.InvalidArgument, "sbm probs row count mismatch")
        else
          Vector.app (fn row =>
            if Vector.length row <> k then
              GraphError.fail (GraphError.InvalidArgument, "sbm probs col count mismatch")
            else Vector.app (fn p => checkProb ("sbm prob", p)) row) probs
      val sizeVec = Vector.fromList sizes
      val nInf = Vector.foldl (fn (s, acc) => IntInf.+ (acc, IntInf.fromInt s)) 0 sizeVec
      val () = checkLimNodesInf nInf
      val offsets = Array.array (k + 1, 0)
      val n = Vector.foldli (fn (i, s, acc) => (Array.update (offsets, i, acc); acc + s)) 0 sizeVec
      val () = Array.update (offsets, k, n)
      val commArr = Array.array (n, 0)
      val () =
        let
          fun fillB b =
            if b >= k then ()
            else
              let
                val lo = Array.sub (offsets, b)
                val hi = Array.sub (offsets, b + 1)
                fun fillU u = if u >= hi then () else (Array.update (commArr, u, b); fillU (u + 1))
              in fillU lo; fillB (b + 1) end
        in fillB 0 end

      val srcDyn = DynArray.new (Int.max (16, n), 0)
      val dstDyn = DynArray.new (Int.max (16, n), 0)
      val undir = (direction = GraphCsr.Undirected)

      fun genDiagBlock (b, g) =
        let
          val lo = Array.sub (offsets, b)
          val sz = Vector.sub (sizeVec, b)
          val p = Vector.sub (Vector.sub (probs, b), b)
        in
          if sz <= 1 orelse Real.== (p, 0.0) then g
          else if undir then
            let
              fun lp (v, w, gCur) =
                if v >= sz then gCur
                else
                  let
                    val (skip, g') = drawGeoSkip (p, gCur)
                    fun adv (vv, ww, rem) =
                      if vv >= sz then (vv, ww)
                      else if ww + rem < vv then (vv, ww + rem)
                      else adv (vv + 1, 0, rem - (vv - ww))
                    val (nv, nw) = adv (v, w, skip)
                  in
                    if nv >= sz then g'
                    else
                      (DynArray.push (srcDyn, lo + nw);
                       DynArray.push (dstDyn, lo + nv);
                       lp (nv, nw + 1, g'))
                  end
            in lp (1, 0, g) end
          else
            let
              fun lp (u, v, gCur) =
                if u >= sz then gCur
                else
                  let
                    val (skip, g') = drawGeoSkip (p, gCur)
                    fun adv (uu, vv, rem) =
                      if uu >= sz then (uu, vv)
                      else if vv + rem < sz then (uu, vv + rem)
                      else adv (uu + 1, 0, rem - (sz - vv))
                    val (nu, nv) = adv (u, v, skip)
                  in
                    if nu >= sz then g'
                    else
                      (if nu <> nv then
                         (DynArray.push (srcDyn, lo + nu); DynArray.push (dstDyn, lo + nv))
                       else ();
                       if nv + 1 < sz then lp (nu, nv + 1, g') else lp (nu + 1, 0, g'))
                  end
            in lp (0, 0, g) end
        end

      fun genOffBlock (b1, b2, g) =
        let
          val lo1 = Array.sub (offsets, b1)
          val sz1 = Vector.sub (sizeVec, b1)
          val lo2 = Array.sub (offsets, b2)
          val sz2 = Vector.sub (sizeVec, b2)
          val p = Vector.sub (Vector.sub (probs, b1), b2)
        in
          if sz1 = 0 orelse sz2 = 0 orelse Real.== (p, 0.0) then g
          else
            let
              fun lp (u, v, gCur) =
                if u >= sz1 then gCur
                else
                  let
                    val (skip, g') = drawGeoSkip (p, gCur)
                    fun adv (uu, vv, rem) =
                      if uu >= sz1 then (uu, vv)
                      else if vv + rem < sz2 then (uu, vv + rem)
                      else adv (uu + 1, 0, rem - (sz2 - vv))
                    val (nu, nv) = adv (u, v, skip)
                  in
                    if nu >= sz1 then g'
                    else
                      (DynArray.push (srcDyn, lo1 + nu);
                       DynArray.push (dstDyn, lo2 + nv);
                       if nv + 1 < sz2 then lp (nu, nv + 1, g') else lp (nu + 1, 0, g'))
                  end
            in lp (0, 0, g) end
        end

      fun loopB1 (b1, g) =
        if b1 >= k then g
        else
          let
            val g1 = genDiagBlock (b1, g)
            val startB2 = if undir then b1 + 1 else 0
            fun loopB2 (b2, gCur) =
              if b2 >= k then gCur
              else if b2 = b1 then loopB2 (b2 + 1, gCur)
              else loopB2 (b2 + 1, genOffBlock (b1, b2, gCur))
            val g2 = loopB2 (startB2, g1)
          in
            loopB1 (b1 + 1, g2)
          end

      val rng1 = loopB1 (0, rng0)
      val csr = buildFromDyn (direction, n, srcDyn, dstDyn)
    in
      ({graph = csr, communities = Array.vector commArr}, rng1)
    end

  fun sbm opts rng =
    let val ({graph, ...}, rng') = sbmWithTruth opts rng
    in (graph, rng') end

  fun lfrWithTruth {n : int, tau1 : real, tau2 : real, mu : real, avgDegree : real,
                    maxDegree : int, minComm : int, maxComm : int}
                   (rng0 : Random.gen) : {graph : GraphCsr.t, communities : int vector} * Random.gen =
    let
      val () = checkNonNeg ("lfr n", n)
      val () = checkProb ("lfr mu", mu)
      val () =
        if not (Real.isFinite tau1) orelse tau1 <= 1.0
           orelse not (Real.isFinite tau2) orelse tau2 <= 1.0
           orelse not (Real.isFinite avgDegree) orelse avgDegree < 0.0
           orelse maxDegree < 1 orelse minComm < 1 orelse maxComm < minComm
        then
          GraphError.fail (GraphError.InvalidArgument, "invalid LFR parameters")
        else ()
      val () = checkLimNodes n
    in
      if n = 0 then
        ({graph = GraphCsr.empty GraphCsr.Undirected, communities = Vector.fromList []}, rng0)
      else
        let
          (* Power-law discrete sampler in [lo, hi] with exponent tau *)
          fun buildCdf (lo, hi, tau) =
            let
              val len = hi - lo + 1
              val weights = Array.tabulate (len, fn i => Math.pow (Real.fromInt (lo + i), ~tau))
              val tot = Array.foldl (op +) 0.0 weights
              val cdf = Array.array (len, 0.0)
              fun fill (i, acc) =
                if i >= len then ()
                else
                  let val nxt = acc + Array.sub (weights, i) / tot
                  in Array.update (cdf, i, nxt); fill (i + 1, nxt) end
              val () = fill (0, 0.0)
              val () = Array.update (cdf, len - 1, 1.0)
            in
              cdf
            end

          fun sampleFromCdf (lo, cdf, g) =
            let
              val (r, g') = Random.real g
              val len = Array.length cdf
              fun bs (a, b) =
                if a >= b then a
                else
                  let val mid = (a + b) div 2
                  in if Array.sub (cdf, mid) >= r then bs (a, mid) else bs (mid + 1, b) end
            in
              (lo + bs (0, len - 1), g')
            end

          (* Calibrate minDegree on [1, effMaxDeg] so discrete truncated power-law mean matches avgDegree *)
          val effMaxDeg = Int.min (maxDegree, Int.max (1, n - 1))
          val (degArr, rng1) =
            if Real.== (avgDegree, 0.0) then
              (Array.array (n, 0), rng0)
            else
              let
                val minDeg =
                  let
                    fun meanFor kMin =
                      let
                        fun lp (k, wSum, wkSum) =
                          if k > effMaxDeg then
                            if wSum > 0.0 then wkSum / wSum else Real.fromInt kMin
                          else
                            let val w = Math.pow (Real.fromInt k, ~tau1)
                            in lp (k + 1, wSum + w, wkSum + w * Real.fromInt k) end
                      in lp (kMin, 0.0, 0.0) end
                    fun pick (kMin, bestK, bestErr) =
                      if kMin > effMaxDeg then bestK
                      else
                        let val err = Real.abs (meanFor kMin - avgDegree)
                        in
                          if err < bestErr then pick (kMin + 1, kMin, err)
                          else pick (kMin + 1, bestK, bestErr)
                        end
                  in
                    pick (1, 1, Real.posInf)
                  end
                val degCdf = buildCdf (minDeg, effMaxDeg, tau1)
                val arr = Array.array (n, 1)
                fun sampleDegs (u, g) =
                  if u >= n then g
                  else
                    let val (d, g') = sampleFromCdf (minDeg, degCdf, g)
                    in Array.update (arr, u, d); sampleDegs (u + 1, g') end
              in
                (arr, sampleDegs (0, rng0))
              end

          (* Partition n nodes into communities with sizes drawn from power law *)
          val effMinC = Int.min (minComm, n)
          val effMaxC = Int.min (maxComm, n)
          val commCdf = buildCdf (effMinC, Int.max (effMinC, effMaxC), tau2)
          val commSizesDyn = DynArray.new (16, 0)
          fun sampleComms (rem, g) =
            if rem <= 0 then g
            else if rem <= effMaxC then (DynArray.push (commSizesDyn, rem); g)
            else
              let
                val (s0, g') = sampleFromCdf (effMinC, commCdf, g)
                val s = if rem - s0 < effMinC then rem else s0
              in
                DynArray.push (commSizesDyn, s);
                sampleComms (rem - s, g')
              end
          val rng2 = sampleComms (n, rng1)
          val numComms = DynArray.length commSizesDyn
          val commOf = Array.array (n, 0)
          val commOffsets = Array.array (numComms + 1, 0)
          val () =
            let
              fun assignC (c, pos) =
                if c >= numComms then Array.update (commOffsets, numComms, pos)
                else
                  let
                    val sz = DynArray.sub (commSizesDyn, c)
                    val () = Array.update (commOffsets, c, pos)
                    fun fill i =
                      if i >= sz then ()
                      else (Array.update (commOf, pos + i, c); fill (i + 1))
                  in fill 0; assignC (c + 1, pos + sz) end
            in assignC (0, 0) end

          (* Build edges with intra/inter stub pairing *)
          val adj = Array.array (n, IntSet.empty)
          val intraStubs = Array.array (numComms, [] : int list)
          val interStubs = ref ([] : int list)
          val () =
            let
              fun prep u =
                if u >= n then ()
                else
                  let
                    val c = Array.sub (commOf, u)
                    val cSz = DynArray.sub (commSizesDyn, c)
                    val d = Array.sub (degArr, u)
                    val dIn = Int.min (cSz - 1, Real.round ((1.0 - mu) * Real.fromInt d))
                    val dOut = Int.max (0, d - dIn)
                    fun pushK (0, acc) = acc
                      | pushK (k, acc) = pushK (k - 1, u :: acc)
                  in
                    Array.update (intraStubs, c, pushK (dIn, Array.sub (intraStubs, c)));
                    interStubs := pushK (dOut, !interStubs);
                    prep (u + 1)
                  end
            in prep 0 end

          fun pairStubList (lst : int list, g : Random.gen) : Random.gen =
            let
              val arr = Array.fromList lst
              val m = Array.length arr
              val g1 = shuffleArray (arr, g)
              fun addPair i =
                if i + 1 >= m then ()
                else
                  let
                    val u = Array.sub (arr, i)
                    val v = Array.sub (arr, i + 1)
                  in
                    if u <> v andalso not (IntSet.member (Array.sub (adj, u), v)) then
                      (Array.update (adj, u, IntSet.add (Array.sub (adj, u), v));
                       Array.update (adj, v, IntSet.add (Array.sub (adj, v), u)))
                    else ();
                    addPair (i + 2)
                  end
            in
              addPair 0; g1
            end

          fun pairInterStubs (lst : int list, g : Random.gen) : Random.gen =
            let
              val arr = Array.fromList lst
              val m = Array.length arr
              val g1 = shuffleArray (arr, g)
              fun findPartner (u, cu, j) =
                if j >= m then ~1
                else
                  let val cand = Array.sub (arr, j)
                  in
                    if Array.sub (commOf, cand) <> cu
                       andalso not (IntSet.member (Array.sub (adj, u), cand))
                    then j
                    else findPartner (u, cu, j + 1)
                  end
              fun addPair i =
                if i + 1 >= m then ()
                else
                  let
                    val u = Array.sub (arr, i)
                    val cu = Array.sub (commOf, u)
                    val v0 = Array.sub (arr, i + 1)
                    val v =
                      if Array.sub (commOf, v0) <> cu
                         andalso not (IntSet.member (Array.sub (adj, u), v0))
                      then v0
                      else
                        let val j = findPartner (u, cu, i + 2)
                        in
                          if j >= 0 then
                            let val vj = Array.sub (arr, j)
                            in
                              Array.update (arr, j, v0);
                              Array.update (arr, i + 1, vj);
                              vj
                            end
                          else v0
                        end
                  in
                    if u <> v andalso Array.sub (commOf, v) <> cu
                       andalso not (IntSet.member (Array.sub (adj, u), v))
                    then
                      (Array.update (adj, u, IntSet.add (Array.sub (adj, u), v));
                       Array.update (adj, v, IntSet.add (Array.sub (adj, v), u)))
                    else ();
                    addPair (i + 2)
                  end
            in
              addPair 0; g1
            end

          fun loopIntra (c, g) =
            if c >= numComms then g
            else loopIntra (c + 1, pairStubList (Array.sub (intraStubs, c), g))
          val rng3 = loopIntra (0, rng2)
          val rng4 = pairInterStubs (!interStubs, rng3)

          val srcDyn = DynArray.new (Int.max (16, n * 4), 0)
          val dstDyn = DynArray.new (Int.max (16, n * 4), 0)
          val () =
            let
              fun lp u =
                if u >= n then ()
                else
                  (IntSet.app (fn v =>
                    if u < v then
                      (DynArray.push (srcDyn, u); DynArray.push (dstDyn, v))
                    else ()) (Array.sub (adj, u));
                   lp (u + 1))
            in lp 0 end
        in
          ({graph = buildFromDyn (GraphCsr.Undirected, n, srcDyn, dstDyn),
            communities = Array.vector commOf},
           rng4)
        end
    end

  fun lfr opts rng =
    let val ({graph, ...}, rng') = lfrWithTruth opts rng
    in (graph, rng') end

  fun chungLu {direction : GraphCsr.direction, expectedDegrees : real vector}
              (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val n = Vector.length expectedDegrees
      val () = checkLimNodes n
      val () = Vector.app (fn w =>
        if not (Real.isFinite w) orelse w < 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "chungLu expected degrees must be finite and >= 0")
        else ()) expectedDegrees
      val totalW = Vector.foldl (op +) 0.0 expectedDegrees
    in
      if n <= 1 orelse totalW <= 0.0 then (buildFromPairs (direction, n, []), rng0)
      else
        let
          (* Sort vertices by descending expected degree *)
          val order = Array.tabulate (n, fn i => i)
          val () = ArraySort.sort (fn (a, b) =>
            Real.compare (Vector.sub (expectedDegrees, b), Vector.sub (expectedDegrees, a))) order
          val wSorted = Array.tabulate (n, fn i => Vector.sub (expectedDegrees, Array.sub (order, i)))
          val undir = (direction = GraphCsr.Undirected)
          val srcDyn = DynArray.new (Int.max (16, n), 0)
          val dstDyn = DynArray.new (Int.max (16, n), 0)

          fun stepU (iu, g) =
            if iu >= n then g
            else
              let
                val wu = Array.sub (wSorted, iu)
              in
                if wu <= 0.0 then g
                else
                  let
                    val uOrig = Array.sub (order, iu)
                    val startV = if undir then iu + 1 else 0
                    fun stepV (iv, gCur) =
                      if iv >= n then gCur
                      else
                        let
                          val wv = Array.sub (wSorted, iv)
                        in
                          if wv <= 0.0 then gCur
                          else
                            let
                              val pMax = Real.min (1.0, wu * wv / totalW)
                              val (skip, g1) = drawGeoSkip (pMax, gCur)
                              val nv = iv + skip
                            in
                              if nv >= n then g1
                              else
                                let
                                  val wnv = Array.sub (wSorted, nv)
                                in
                                  if wnv <= 0.0 then g1
                                  else
                                    let
                                      val pReal = Real.min (1.0, wu * wnv / totalW)
                                      val (q, g2) = Random.real g1
                                      val vOrig = Array.sub (order, nv)
                                    in
                                      if (not undir orelse uOrig <> vOrig)
                                         andalso (not (not undir andalso iu = nv))
                                         andalso q * pMax < pReal
                                      then
                                        (DynArray.push (srcDyn, uOrig);
                                         DynArray.push (dstDyn, vOrig))
                                      else ();
                                      stepV (nv + 1, g2)
                                    end
                                end
                            end
                        end
                  in
                    stepU (iu + 1, stepV (startV, g))
                  end
              end
          val rng1 = stepU (0, rng0)
        in
          (buildFromDyn (direction, n, srcDyn, dstDyn), rng1)
        end
    end

  fun rgg {n : int, radius : real, torus : bool} (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val () = checkNonNeg ("rgg n", n)
      val () = checkLimNodes n
      val () =
        if not (Real.isFinite radius) orelse radius < 0.0 then
          GraphError.fail (GraphError.InvalidArgument, "rgg radius must be finite and >= 0")
        else ()
    in
      if n <= 1 then (buildFromPairs (GraphCsr.Undirected, n, []), rng0)
      else
        let
          val xs = Array.array (n, 0.0)
          val ys = Array.array (n, 0.0)
          fun genPts (i, g) =
            if i >= n then g
            else
              let
                val (x, g1) = Random.real g
                val (y, g2) = Random.real g1
              in
                Array.update (xs, i, x);
                Array.update (ys, i, y);
                genPts (i + 1, g2)
              end
          val rng1 = genPts (0, rng0)
          val r2 = radius * radius
          val srcDyn = DynArray.new (Int.max (16, n), 0)
          val dstDyn = DynArray.new (Int.max (16, n), 0)
        in
          if Real.== (radius, 0.0) then (buildFromDyn (GraphCsr.Undirected, n, srcDyn, dstDyn), rng1)
          else if radius >= 1.0 / 3.0 then
            let
              fun loopI i =
                if i >= n then ()
                else
                  let
                    val xi = Array.sub (xs, i)
                    val yi = Array.sub (ys, i)
                    fun loopJ j =
                      if j >= n then ()
                      else
                        let
                          val dx0 = Real.abs (xi - Array.sub (xs, j))
                          val dy0 = Real.abs (yi - Array.sub (ys, j))
                          val dx = if torus andalso dx0 > 0.5 then 1.0 - dx0 else dx0
                          val dy = if torus andalso dy0 > 0.5 then 1.0 - dy0 else dy0
                        in
                          if dx * dx + dy * dy <= r2 then
                            (DynArray.push (srcDyn, i); DynArray.push (dstDyn, j))
                          else ();
                          loopJ (j + 1)
                        end
                  in loopJ (i + 1); loopI (i + 1) end
              val () = loopI 0
            in
              (buildFromDyn (GraphCsr.Undirected, n, srcDyn, dstDyn), rng1)
            end
          else
            let
              val gDim = Int.max (1, Int.min (10000, Real.floor (1.0 / radius)))
              val cells : int list PairTable.table = PairTable.new (Int.max (16, 2 * n))
              fun cellOf v =
                let val c = Real.floor (v * Real.fromInt gDim)
                in if c < 0 then 0 else if c >= gDim then gDim - 1 else c end
              val () =
                let
                  fun insertU u =
                    if u >= n then ()
                    else
                      let
                        val key = packPair (cellOf (Array.sub (xs, u)), cellOf (Array.sub (ys, u)))
                        val cur = case PairTable.find (cells, key) of SOME ls => ls | NONE => []
                      in
                        PairTable.insert (cells, key, u :: cur);
                        insertU (u + 1)
                      end
                in insertU 0 end

              fun scanU u =
                if u >= n then ()
                else
                  let
                    val xu = Array.sub (xs, u)
                    val yu = Array.sub (ys, u)
                    val cx = cellOf xu
                    val cy = cellOf yu
                    fun checkCell (nx, ny) =
                      case PairTable.find (cells, packPair (nx, ny)) of
                        NONE => ()
                      | SOME lst =>
                          List.app (fn v =>
                            if u < v then
                              let
                                val dx0 = Real.abs (xu - Array.sub (xs, v))
                                val dy0 = Real.abs (yu - Array.sub (ys, v))
                                val dx = if torus andalso dx0 > 0.5 then 1.0 - dx0 else dx0
                                val dy = if torus andalso dy0 > 0.5 then 1.0 - dy0 else dy0
                              in
                                if dx * dx + dy * dy <= r2 then
                                  (DynArray.push (srcDyn, u); DynArray.push (dstDyn, v))
                                else ()
                              end
                            else ()) lst
                    fun loopDx dx =
                      if dx > 1 then ()
                      else
                        let
                          val nx0 = cx + dx
                          val validX = torus orelse (nx0 >= 0 andalso nx0 < gDim)
                        in
                          if validX then
                            let
                              val nx = (nx0 + gDim) mod gDim
                              fun loopDy dy =
                                if dy > 1 then ()
                                else
                                  let
                                    val ny0 = cy + dy
                                    val validY = torus orelse (ny0 >= 0 andalso ny0 < gDim)
                                  in
                                    if validY then
                                      let val ny = (ny0 + gDim) mod gDim
                                      in
                                        (* Deduplicate wrapped neighbor cells if gDim <= 2 *)
                                        if (dx = 0 orelse nx <> cx) andalso (dy = 0 orelse ny <> cy) then
                                          checkCell (nx, ny)
                                        else ()
                                      end
                                    else ();
                                    loopDy (dy + 1)
                                  end
                            in loopDy ~1 end
                          else ();
                          loopDx (dx + 1)
                        end
                  in
                    loopDx ~1;
                    scanU (u + 1)
                  end
              val () = scanU 0
            in
              (buildFromDyn (GraphCsr.Undirected, n, srcDyn, dstDyn), rng1)
            end
        end
    end

  fun hyperbolic {n : int, avgDegree : real, gamma : real, temp : real}
                 (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val () = checkNonNeg ("hyperbolic n", n)
      val () = checkLimNodes n
      val () =
        if not (Real.isFinite avgDegree) orelse avgDegree < 0.0
           orelse not (Real.isFinite gamma) orelse gamma <= 2.0
           orelse not (Real.isFinite temp) orelse temp < 0.0
        then
          GraphError.fail (GraphError.InvalidArgument, "invalid hyperbolic parameters")
        else ()
    in
      if n <= 1 orelse Real.== (avgDegree, 0.0) then (buildFromPairs (GraphCsr.Undirected, n, []), rng0)
      else
        let
          val pi = Math.pi
          val twoPi = 2.0 * pi
          val alpha = 0.5 * (gamma - 1.0)
          val factor = alpha / Real.max (1.0e~6, alpha - 0.5)
          val arg = (2.0 * Real.fromInt n * factor * factor) / (pi * avgDegree)
          val rMax = Real.max (1.0, 2.0 * Math.ln (Real.max (1.5, arg)))

          val thetas = Array.array (n, 0.0)
          val radii = Array.array (n, 0.0)
          val alphaRMax = alpha * rMax
          val useLargeAlpha = alphaRMax > 40.0
          val maxExp = if useLargeAlpha then 0.0 else Math.exp alphaRMax
          fun acosh x = Math.ln (x + Math.sqrt (Real.max (0.0, x * x - 1.0)))

          fun samplePts (i, g) =
            if i >= n then g
            else
              let
                val (uT, g1) = Random.real g
                val (uR, g2) = Random.real g1
                val theta = uT * twoPi
                (* r ~ alpha * sinh(alpha * r) on [0, rMax]; use log-space asymptote when alpha*rMax > 40 *)
                val r =
                  if useLargeAlpha then
                    Real.max (0.0, rMax + Math.ln (Real.max (1.0e~300, uR)) / alpha)
                  else
                    let val coshAlphaR = 1.0 + uR * (0.5 * (maxExp + 1.0 / maxExp) - 1.0)
                    in acosh (Real.max (1.0, coshAlphaR)) / alpha end
              in
                Array.update (thetas, i, theta);
                Array.update (radii, i, r);
                samplePts (i + 1, g2)
              end
          val rng1 = samplePts (0, rng0)

          val order = Array.tabulate (n, fn i => i)
          val () = ArraySort.sort (fn (a, b) => Real.compare (Array.sub (thetas, a), Array.sub (thetas, b))) order
          val coshR = Math.cosh rMax
          val effR = if Real.== (temp, 0.0) then rMax else rMax + 12.0 * temp
          val coshEffR = Math.cosh effR

          val srcDyn = DynArray.new (Int.max (16, n * 4), 0)
          val dstDyn = DynArray.new (Int.max (16, n * 4), 0)

          fun acosClamped x =
            if x >= 1.0 then 0.0
            else if x <= ~1.0 then pi
            else Math.acos x

          fun scanOrder (iu, g) =
            if iu >= n then g
            else
              let
                val u = Array.sub (order, iu)
                val tu = Array.sub (thetas, u)
                val ru = Array.sub (radii, u)
                val cu = Math.cosh ru
                val su = Math.sinh ru
                val maxDTheta =
                  if 2.0 * ru <= effR orelse su <= 1.0e~12 then pi
                  else acosClamped ((cu * cu - coshEffR) / (su * su))
                val maxSteps = n div 2

                fun checkCandidate (v, gCur) =
                  let
                    val rv = Array.sub (radii, v)
                  in
                    if rv > ru orelse (Real.== (rv, ru) andalso u < v) then
                      let
                        val tv = Array.sub (thetas, v)
                        val dT0 = Real.abs (tv - tu)
                        val dT = if dT0 > pi then twoPi - dT0 else dT0
                        val coshD = cu * Math.cosh rv - su * Math.sinh rv * Math.cos dT
                      in
                        if Real.== (temp, 0.0) then
                          (if coshD <= coshR then
                             (DynArray.push (srcDyn, u); DynArray.push (dstDyn, v))
                           else ();
                           gCur)
                        else if coshD <= coshEffR then
                          let
                            val dist = acosh (Real.max (1.0, coshD))
                            val expo = (dist - rMax) / (2.0 * temp)
                            val prob =
                              if expo > 40.0 then 0.0
                              else if expo < ~40.0 then 1.0
                              else 1.0 / (1.0 + Math.exp expo)
                            val (q, gNext) = Random.real gCur
                          in
                            if q < prob then
                              (DynArray.push (srcDyn, u); DynArray.push (dstDyn, v))
                            else ();
                            gNext
                          end
                        else gCur
                      end
                    else gCur
                  end

                fun scanDir (stepSign, step, limitSteps, gCur) =
                  if step > limitSteps then gCur
                  else
                    let
                      val iv = ((iu + stepSign * step) mod n + n) mod n
                      val v = Array.sub (order, iv)
                      val tv = Array.sub (thetas, v)
                      val dT0 = Real.abs (tv - tu)
                      val dT = if dT0 > pi then twoPi - dT0 else dT0
                    in
                      if dT > maxDTheta + 1.0e~12 then gCur
                      else scanDir (stepSign, step + 1, limitSteps, checkCandidate (v, gCur))
                    end

                val cwSteps = maxSteps
                val ccwSteps = n - 1 - maxSteps
                val g1 = scanDir (1, 1, cwSteps, g)
                val g2 = scanDir (~1, 1, ccwSteps, g1)
              in
                scanOrder (iu + 1, g2)
              end
          val rng2 = scanOrder (0, rng1)
        in
          (buildFromDyn (GraphCsr.Undirected, n, srcDyn, dstDyn), rng2)
        end
    end

  fun kroneckerRmat {direction : GraphCsr.direction, log2Nodes : int, edgeCount : int,
                     a : real, b : real, c : real, d : real, scramble : bool}
                    (rng0 : Random.gen) : GraphCsr.t * Random.gen =
    let
      val () =
        if log2Nodes < 0 orelse log2Nodes > 20 then
          GraphError.fail (GraphError.InvalidArgument, "kroneckerRmat log2Nodes must be in 0..20")
        else if edgeCount < 0 then
          GraphError.fail (GraphError.InvalidArgument, "kroneckerRmat edgeCount must be non-negative")
        else if not (Real.isFinite a andalso Real.isFinite b andalso Real.isFinite c andalso Real.isFinite d)
                orelse a < 0.0 orelse b < 0.0 orelse c < 0.0 orelse d < 0.0
                orelse Real.abs ((a + b + c + d) - 1.0) > 1.0e~6
        then
          GraphError.fail (GraphError.InvalidArgument, "kroneckerRmat probabilities must be non-negative and sum to 1.0")
        else ()
      val n = Word.toInt (Word.<< (0w1, Word.fromInt log2Nodes))
      val () = checkLimNodes n
      val () = checkLimEdges edgeCount
    in
      if edgeCount = 0 then (buildFromPairs (direction, n, []), rng0)
      else
        let
          val permOpt =
            if scramble then
              let
                val arr = Array.tabulate (n, fn i => i)
                val rngP = shuffleArray (arr, rng0)
              in
                SOME (arr, rngP)
              end
            else NONE
          val rng1 = case permOpt of SOME (_, g) => g | NONE => rng0
          val ab = a + b
          val abc = ab + c
          val srcArr = Array.array (edgeCount, 0)
          val dstArr = Array.array (edgeCount, 0)

          fun drawEdge (ei, g) =
            if ei >= edgeCount then g
            else
              let
                fun descend (lvl, u, v, gCur) =
                  if lvl >= log2Nodes then (u, v, gCur)
                  else
                    let
                      val (r, gNext) = Random.real gCur
                      val bit = Word.toInt (Word.<< (0w1, Word.fromInt (log2Nodes - 1 - lvl)))
                    in
                      if r < a then descend (lvl + 1, u, v, gNext)
                      else if r < ab then descend (lvl + 1, u, v + bit, gNext)
                      else if r < abc then descend (lvl + 1, u + bit, v, gNext)
                      else descend (lvl + 1, u + bit, v + bit, gNext)
                    end
                val (u0, v0, g') = descend (0, 0, 0, g)
                val (u, v) =
                  case permOpt of
                    SOME (pArr, _) => (Array.sub (pArr, u0), Array.sub (pArr, v0))
                  | NONE => (u0, v0)
              in
                Array.update (srcArr, ei, u);
                Array.update (dstArr, ei, v);
                drawEdge (ei + 1, g')
              end
          val rng2 = drawEdge (0, rng1)
        in
          (buildFromVectors (direction, n, Array.vector srcArr, Array.vector dstArr), rng2)
        end
    end
end
