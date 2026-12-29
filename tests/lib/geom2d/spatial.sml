(* libraries: test/unit *)
(* Geom2dSpatial: Barnes-Hut 2D quadtree (monopole/quadrupole, depth cap,
   box/k-NN queries), STR & dynamic 2D R-tree (bulk-load, insert, delete,
   box/point/k-NN queries), and 31-bit-safe uniform spatial hash. *)
structure Geom2dSpatialTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure S = Geom2dSpatial

  fun approx (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun sortInts (xs : int list) : int list =
    let
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: r, a, b) = split (r, x :: a, y :: b)
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge (x :: xs', y :: ys', acc) =
            if x <= y then merge (xs', y :: ys', x :: acc)
            else merge (x :: xs', ys', y :: acc)
      fun go [] = []
        | go [x] = [x]
        | go ys = let val (l, r) = split (ys, [], []) in merge (go l, go r, []) end
    in
      go xs
    end

  fun boxesOverlap (a : G.box, b : G.box) : bool =
    #maxX a >= #minX b andalso #minX a <= #maxX b
    andalso #maxY a >= #minY b andalso #minY a <= #maxY b

  fun boxDistSq ({x, y} : G.point, {minX, minY, maxX, maxY} : G.box) : real =
    let
      val dx = if x < minX then minX - x else if x > maxX then x - maxX else 0.0
      val dy = if y < minY then minY - y else if y > maxY then y - maxY else 0.0
    in
      dx * dx + dy * dy
    end

  (* Deterministic LCG using Word32 (31-bit Int safe). *)
  fun makeRng (seed : Word32.word) =
    let
      val st = ref seed
      fun next01 () =
        let
          val s = Word32.+ (Word32.* (!st, 0wx1664525), 0wx3C6EF35F)
          val () = st := s
          val hi = Word32.>> (s, 0w8)
        in
          Real.fromInt (Word32.toInt hi) / 16777216.0
        end
    in
      next01
    end

  fun quadtreeBasicAndCoincident () =
    let
      val emptyQt = S.buildQuadtree {quadrupole = true} (Vector.fromList [])
      val emptyBox = G.boxFromRect {x = 0.0, y = 0.0, width = 10.0, height = 10.0}
      val coinc = Vector.tabulate (12, fn i => {
        id = i,
        pos = G.pt (3.0 + (if i = 0 then 0.0 else 1.0e~16 * Real.fromInt i), ~4.0),
        mass = 1.5
      })
      val coincQt = S.buildQuadtree {quadrupole = true} coinc
      val totalMass =
        S.foldForces {theta = 0.7, softening = 0.25} coincQt (G.pt (3.0, ~4.0))
          (fn (node, acc) =>
             if #distSq node >= 0.0625 - 1.0e~12 then acc + #mass node else ~999.0)
          0.0
      val inBox = S.queryQuadBox (coincQt, G.boxFromRect {x = 2.5, y = ~4.5, width = 1.0, height = 1.0})
      val nn = S.nearestKQuad (coincQt, G.pt (3.0, ~4.0), 5)
    in
      check ("empty quadtree size=0", S.quadSize emptyQt = 0);
      check ("empty quadtree bounds=EmptyBox",
             case S.quadBounds emptyQt of G.EmptyBox => true | G.Box _ => false);
      check ("empty quadtree queries",
             List.null (S.queryQuadBox (emptyQt, emptyBox))
             andalso List.null (S.nearestKQuad (emptyQt, G.origin, 3))
             andalso approx 1.0e~12 (S.foldForces {theta = 0.5, softening = 0.1} emptyQt G.origin (fn (_, a) => a + 1.0) 7.0, 7.0));
      check ("coincident depth-cap preserves all 12 bodies",
             S.quadSize coincQt = 12 andalso List.length inBox = 12);
      check ("coincident softening & total mass", approx 1.0e~9 (totalMass, 18.0));
      check ("coincident nearestK=5 returns 5", List.length nn = 5)
    end

  fun quadtreeMultipoleAndQueries () =
    let
      val rand = makeRng 0wx12345678
      val bodies = Vector.tabulate (80, fn i => {
        id = i,
        pos = G.pt (rand () * 20.0 - 10.0, rand () * 20.0 - 10.0),
        mass = 0.5 + rand () * 2.0
      })
      val qtMono = S.buildQuadtree {quadrupole = false} bodies
      val qtQuad = S.buildQuadtree {quadrupole = true} bodies
      val target = G.pt (45.0, 30.0)

      (* Compute 2D 1/r repulsion force Fx with exact, monopole BH, and quadrupole BH. *)
      fun forceExact () =
        Vector.foldl (fn (b : S.body, fx) =>
          let
            val dx = #x target - #x (#pos b)
            val dy = #y target - #y (#pos b)
            val d2 = dx * dx + dy * dy + 0.01
          in
            fx + #mass b * dx / d2
          end) 0.0 bodies

      fun forceBh (qt, theta) =
        S.foldForces {theta = theta, softening = 0.1} qt target (fn (n, fx) =>
          let
            val rx = #x target - #x (#pos n)
            val ry = #y target - #y (#pos n)
            val d2 = #distSq n
            val mono = #mass n * rx / d2
            val quadCorr =
              case #quadrupole n of
                NONE => 0.0
              | SOME {qxx, qxy, qyy} =>
                  (* Re(((qxx - qyy) + 2 i qxy) / (rx + i ry)^3) *)
                  let
                    val r2 = rx * rx + ry * ry
                    val r6 = r2 * r2 * r2
                    val zr3 = rx * (rx * rx - 3.0 * ry * ry)
                    val zi3 = ry * (3.0 * rx * rx - ry * ry)
                    val qre = qxx - qyy
                    val qim = 2.0 * qxy
                  in
                    (qre * zr3 + qim * zi3) / r6
                  end
          in
            fx + mono + quadCorr
          end) 0.0

      val fxExact = forceExact ()
      val fxTheta0 = forceBh (qtMono, 0.0)
      val fxMono = forceBh (qtMono, 0.7)
      val fxQuad = forceBh (qtQuad, 0.7)
      val errMono = Real.abs (fxMono - fxExact)
      val errQuad = Real.abs (fxQuad - fxExact)

      val qbox = G.boxFromRect {x = ~4.0, y = ~3.0, width = 9.0, height = 8.0}
      val gotBox = sortInts (List.map #id (S.queryQuadBox (qtQuad, qbox)))
      val refBox =
        sortInts (Vector.foldl (fn (b : S.body, acc) =>
          if G.containsPoint (qbox, #pos b) then #id b :: acc else acc) [] bodies)

      val qp = G.pt (1.25, ~2.5)
      val gotNN = S.nearestKQuad (qtQuad, qp, 7)
      val sortedAll =
        let
          fun ins (x as (_, d), []) = [x]
            | ins (x as (_, d), (y as (_, dy)) :: ys) = if d <= dy then x :: y :: ys else y :: ins (x, ys)
        in
          Vector.foldl (fn (b : S.body, acc) => ins ((#id b, G.dist (qp, #pos b)), acc)) [] bodies
        end
      val refNN7 = List.take (sortedAll, 7)
      val nnMatch =
        List.length gotNN = 7 andalso
        ListPair.all (fn ((b, d), (rid, rd)) => #id b = rid andalso approx 1.0e~12 (d, rd)) (gotNN, refNN7)
    in
      check ("quadtree theta=0 matches exact force", approx 1.0e~12 (fxTheta0, fxExact));
      check ("quadtree quadrupole improves BH accuracy", errQuad < 0.25 * errMono);
      check ("quadtree queryQuadBox matches brute force", gotBox = refBox);
      check ("quadtree nearestKQuad(7) matches brute force", nnMatch);
      check ("quadtree nearestKQuad(0) is empty", List.null (S.nearestKQuad (qtQuad, qp, 0)))
    end

  fun rtreeBulkDynamicAndQueries () =
    let
      val rand = makeRng 0wx87654321
      val entries = Vector.tabulate (180, fn i =>
        let
          val x = rand () * 100.0 - 50.0
          val y = rand () * 100.0 - 50.0
          val w = 0.5 + rand () * 8.0
          val h = 0.5 + rand () * 8.0
        in
          (i, G.boxFromRect {x = x, y = y, width = w, height = h})
        end)
      val strTree = S.bulkLoadRtree entries

      val q1 = G.boxFromRect {x = ~15.0, y = ~10.0, width = 30.0, height = 25.0}
      val gotQ1 = sortInts (S.queryRtreeBox (strTree, q1))
      val refQ1 =
        sortInts (Vector.foldl (fn ((id, b), acc) =>
          if boxesOverlap (b, q1) then id :: acc else acc) [] entries)

      val qp = G.pt (5.0, ~3.0)
      val gotPt = sortInts (S.queryRtreePoint (strTree, qp, 12.0))
      val refPt =
        sortInts (Vector.foldl (fn ((id, b), acc) =>
          if boxDistSq (qp, b) <= 144.0 then id :: acc else acc) [] entries)

      val gotNN = S.nearestKRtree (strTree, qp, 10)
      val refSorted =
        let
          fun ins (x as (_, d), []) = [x]
            | ins (x as (_, d), (y as (_, dy)) :: ys) = if d <= dy then x :: y :: ys else y :: ins (x, ys)
        in
          Vector.foldl (fn ((id, b), acc) => ins ((id, Math.sqrt (boxDistSq (qp, b))), acc)) [] entries
        end
      val nnMatch =
        List.length gotNN = 10 andalso
        ListPair.all (fn ((id1, d1), (id2, d2)) => approx 1.0e~12 (d1, d2) andalso (id1 = id2 orelse approx 1.0e~12 (d1, d2)))
                     (gotNN, List.take (refSorted, 10))

      (* Dynamic insert + delete stress (forcing splits, underfull condense, and root collapse). *)
      val dynEntries = Vector.tabulate (70, fn i => Vector.sub (entries, i))
      val dynTree0 = Vector.foldl (fn ((id, b), t) => S.insertRtree (t, id, b)) S.emptyRtree dynEntries
      val dynTree1 =
        let
          fun delLoop (i, t) =
            if i >= 55 then t
            else
              let val (id, b) = Vector.sub (dynEntries, i)
              in delLoop (i + 1, S.deleteRtree (t, id, b)) end
        in
          delLoop (0, dynTree0)
        end
      val gotDynQ1 = sortInts (S.queryRtreeBox (dynTree1, q1))
      val refDynQ1 =
        let
          fun loop (i, acc) =
            if i >= 70 then sortInts acc
            else
              let val (id, b) = Vector.sub (dynEntries, i)
              in loop (i + 1, if boxesOverlap (b, q1) then id :: acc else acc) end
        in
          loop (55, [])
        end
      val dynTreeEmpty =
        let
          fun delLoop (i, t) =
            if i >= 70 then t
            else
              let val (id, b) = Vector.sub (dynEntries, i)
              in delLoop (i + 1, S.deleteRtree (t, id, b)) end
        in
          delLoop (55, dynTree1)
        end
    in
      check ("STR R-tree size=180", S.rtreeSize strTree = 180);
      check ("STR R-tree queryRtreeBox matches brute force", gotQ1 = refQ1);
      check ("STR R-tree queryRtreePoint matches brute force", gotPt = refPt);
      check ("STR R-tree negative radius returns []", S.queryRtreePoint (strTree, qp, ~1.0) = []);
      check ("STR R-tree nearestKRtree(10) matches brute force", nnMatch);
      check ("dynamic R-tree insert/delete preserves count=15", S.rtreeSize dynTree1 = 15);
      check ("dynamic R-tree after 55 deletes matches brute force", gotDynQ1 = refDynQ1);
      check ("dynamic R-tree deletes down to empty",
             S.rtreeSize dynTreeEmpty = 0
             andalso (case S.rtreeBounds dynTreeEmpty of G.EmptyBox => true | G.Box _ => false))
    end

  fun spatialHashTests () =
    let
      val badRaised =
        (ignore (S.buildHash 0.0 (Vector.fromList [])); false) handle Domain => true
      val negRaised =
        (ignore (S.buildHash ~2.0 (Vector.fromList [])); false) handle Domain => true
      val rand = makeRng 0wxCAFEBABE
      val base = List.tabulate (120, fn i =>
        let
          val x = rand () * 80.0 - 40.0
          val y = rand () * 80.0 - 40.0
          val w = 0.5 + rand () * 12.0
          val h = 0.5 + rand () * 12.0
        in
          (i, G.boxFromRect {x = x, y = y, width = w, height = h})
        end)
      (* Add huge spanning box & extreme 31-bit-overflow coordinates to exercise overflow path. *)
      val extras = [
        (900, G.boxFromRect {x = ~5000.0, y = ~5000.0, width = 10000.0, height = 10000.0}),
        (901, G.boxFromRect {x = 1.0e10, y = 1.0e10, width = 5.0, height = 5.0}),
        (902, G.boxFromRect {x = ~1.0e10, y = ~1.0e10, width = 5.0, height = 5.0})
      ]
      val allEntries = Vector.fromList (base @ extras)
      val h = S.buildHash 4.0 allEntries
      val q1 = G.boxFromRect {x = ~12.0, y = ~8.0, width = 20.0, height = 18.0}
      val qBig = G.boxFromRect {x = ~20000.0, y = ~20000.0, width = 40000.0, height = 40000.0}
      val got1 = S.queryHashBox (h, q1)
      val got1Sorted = sortInts got1
      val ref1 =
        sortInts (Vector.foldl (fn ((id, b), acc) =>
          if boxesOverlap (b, q1) then id :: acc else acc) [] allEntries)
      val gotBig = sortInts (S.queryHashBox (h, qBig))
      val refBig =
        sortInts (Vector.foldl (fn ((id, b), acc) =>
          if boxesOverlap (b, qBig) then id :: acc else acc) [] allEntries)
      (* Subnormal positive cellSize causes 1.0/cellSize = +inf; origin box (0*inf = NaN) must overflow safely. *)
      val hSubnormal = S.buildHash 1.0e~310 (Vector.fromList [
        (42, G.boxFromRect {x = 0.0, y = 0.0, width = 0.0, height = 0.0})
      ])
      val subHits = S.queryHashBox (hSubnormal, G.boxFromRect {x = ~1.0, y = ~1.0, width = 2.0, height = 2.0})
    in
      check ("buildHash rejects zero cellSize", badRaised);
      check ("buildHash rejects negative cellSize", negRaised);
      check ("spatial_hash size=123", S.hashSize h = 123);
      check ("spatial_hash deduplicates multi-cell hits", List.length got1 = List.length ref1);
      check ("spatial_hash queryHashBox matches brute force", got1Sorted = ref1);
      check ("spatial_hash large query matches brute force", gotBig = refBig);
      check ("spatial_hash subnormal cellSize with origin box overflows safely", subHits = [42])
    end

  fun extremeScaleAndRegressionTests () =
    let
      (* Extreme +-1e300 quadtree: overflow-safe midpoints & bounds. *)
      val hugeBodies = Vector.fromList [
        {id = 0, pos = G.pt (~1.0e300, ~1.0e300), mass = 1.0},
        {id = 1, pos = G.pt (1.0e300, ~1.0e300), mass = 1.0},
        {id = 2, pos = G.pt (1.0e300, 1.0e300), mass = 1.0},
        {id = 3, pos = G.pt (~1.0e300, 1.0e300), mass = 1.0}
      ]
      val hugeQt = S.buildQuadtree {quadrupole = false} hugeBodies
      val hugeInBox = S.queryQuadBox (hugeQt, {minX = ~2.0e300, minY = ~2.0e300, maxX = 2.0e300, maxY = 2.0e300})
      val hugeCnt = S.foldForces {theta = 0.5, softening = 0.0} hugeQt (G.pt (0.0, 0.0)) (fn (_, c) => c + 1) 0

      (* Mixed signed masses summing to 0 exercise computeMoments fallback in buildQNode. *)
      val signedBodies = Vector.fromList [
        {id = 0, pos = G.pt (~1.0, 0.0), mass = 1.0},
        {id = 1, pos = G.pt (1.0, 0.0), mass = ~1.0},
        {id = 2, pos = G.pt (0.0, 2.0), mass = 2.0},
        {id = 3, pos = G.pt (0.0, ~2.0), mass = ~2.0}
      ]
      val signedQt = S.buildQuadtree {quadrupole = true} signedBodies
      val signedSum = S.foldForces {theta = 0.0, softening = 0.1} signedQt (G.pt (5.0, 5.0)) (fn (n, a) => a + #mass n) 0.0

      (* 1e160 and 1e-160 nearest-k and radius queries (previously overflowed/underflowed squared distances). *)
      val bigScaleBodies = Vector.fromList [
        {id = 10, pos = G.pt (1.0e160, 0.0), mass = 1.0},
        {id = 11, pos = G.pt (3.0e160, 0.0), mass = 1.0},
        {id = 12, pos = G.pt (2.0e160, 0.0), mass = 1.0}
      ]
      val bigScaleQt = S.buildQuadtree {quadrupole = false} bigScaleBodies
      val bigQtNN = S.nearestKQuad (bigScaleQt, G.origin, 3)

      val tinyScaleBodies = Vector.fromList [
        {id = 20, pos = G.pt (3.0e~160, 0.0), mass = 1.0},
        {id = 21, pos = G.pt (1.0e~160, 0.0), mass = 1.0},
        {id = 22, pos = G.pt (2.0e~160, 0.0), mass = 1.0}
      ]
      val tinyScaleQt = S.buildQuadtree {quadrupole = false} tinyScaleBodies
      val tinyQtNN = S.nearestKQuad (tinyScaleQt, G.origin, 3)

      val bigRtree = S.bulkLoadRtree (Vector.fromList [
        (10, G.boxFromRect {x = 1.0e160, y = 0.0, width = 1.0e159, height = 1.0e159}),
        (11, G.boxFromRect {x = 3.0e160, y = 0.0, width = 1.0e159, height = 1.0e159}),
        (12, G.boxFromRect {x = 2.0e160, y = 0.0, width = 1.0e159, height = 1.0e159})
      ])
      val bigRtreePt = sortInts (S.queryRtreePoint (bigRtree, G.origin, 2.5e160))
      val bigRtreeNN = S.nearestKRtree (bigRtree, G.origin, 3)

      val tinyRtree = S.bulkLoadRtree (Vector.fromList [
        (20, G.boxFromRect {x = 3.0e~160, y = 0.0, width = 1.0e~161, height = 1.0e~161}),
        (21, G.boxFromRect {x = 1.0e~160, y = 0.0, width = 1.0e~161, height = 1.0e~161}),
        (22, G.boxFromRect {x = 2.0e~160, y = 0.0, width = 1.0e~161, height = 1.0e~161})
      ])
      val tinyRtreePt = sortInts (S.queryRtreePoint (tinyRtree, G.origin, 2.5e~160))
      val tinyRtreeNN = S.nearestKRtree (tinyRtree, G.origin, 3)

      (* 24 identical large boxes inserted dynamically into R-tree: every pair's waste is -10000 < -1. *)
      val overlapTree =
        let
          val b = G.boxFromRect {x = 0.0, y = 0.0, width = 100.0, height = 100.0}
          fun ins (i, t) = if i >= 24 then t else ins (i + 1, S.insertRtree (t, i, b))
        in
          ins (0, S.emptyRtree)
        end
      val overlapHits = sortInts (S.queryRtreeBox (overlapTree, G.boxFromRect {x = 10.0, y = 10.0, width = 5.0, height = 5.0}))

      (* Repeated spatial_hash queries verify epoch-stamped seenStamp reuse across calls. *)
      val hashBoxes = Vector.tabulate (30, fn i =>
        (i, G.boxFromRect {x = Real.fromInt i * 2.0, y = 0.0, width = 3.5, height = 3.5}))
      val hRep = S.buildHash 1.0 hashBoxes
      val repOk =
        List.all (fn qIdx =>
          let
            val q = G.boxFromRect {x = Real.fromInt qIdx * 1.3, y = ~1.0, width = 4.0, height = 5.0}
            val got = sortInts (S.queryHashBox (hRep, q))
            val refIds =
              sortInts (Vector.foldl (fn ((id, b), acc) =>
                if boxesOverlap (b, q) then id :: acc else acc) [] hashBoxes)
          in
            got = refIds
          end) (List.tabulate (50, fn i => i))
    in
      check ("1e300 quadtree preserves all 4 bodies & finite force fold",
             S.quadSize hugeQt = 4 andalso List.length hugeInBox = 4 andalso hugeCnt >= 1);
      check ("signed zero-sum mass quadtree builds & sums to 0",
             S.quadSize signedQt = 4 andalso approx 1.0e~12 (signedSum, 0.0));
      check ("nearestKQuad at 1e160 returns exact distance order",
             List.map (fn (b, _) => #id b) bigQtNN = [10, 12, 11]);
      check ("nearestKQuad at 1e-160 returns exact distance order",
             List.map (fn (b, _) => #id b) tinyQtNN = [21, 22, 20]);
      check ("queryRtreePoint & nearestKRtree at 1e160 no overflow",
             bigRtreePt = [10, 12] andalso List.map #1 bigRtreeNN = [10, 12, 11]);
      check ("queryRtreePoint & nearestKRtree at 1e-160 no underflow",
             tinyRtreePt = [21, 22] andalso List.map #1 tinyRtreeNN = [21, 22, 20]);
      check ("dynamic R-tree split handles 24 heavily overlapping large boxes",
             S.rtreeSize overlapTree = 24 andalso overlapHits = List.tabulate (24, fn i => i));
      check ("spatial_hash epoch stamp reuse matches brute force across 50 queries", repOk)
    end

  val tests =
    Test.describe "geom2d/spatial"
      [Test.it "quadtree-basic-and-coincident" quadtreeBasicAndCoincident,
       Test.it "quadtree-multipole-and-queries" quadtreeMultipoleAndQueries,
       Test.it "rtree-bulk-dynamic-and-queries" rtreeBulkDynamicAndQueries,
       Test.it "spatial-hash-31bit-safe" spatialHashTests,
       Test.it "extreme-scale-and-regressions" extremeScaleAndRegressionTests]
end

structure Geom2dSpatialTestsMain = Main (struct val name = "geom2d/spatial" val tests = Geom2dSpatialTests.tests end)
val () = Geom2dSpatialTestsMain.main ()
