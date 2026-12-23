(* libraries: test/unit geom2d *)
(* Geom3dSpatial: 3D uniform spatial hash grid, KD-tree nearest-K queries,
   radius/box/pair queries, and periodic triclinic neighbor queries including
   self-image canonical half-pair deduplication. *)
structure Geom3dSpatialTests =
struct
  val check = Expect.that
  structure G = Geom3d
  structure S = Geom3dSpatial

  fun approx (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun mergeSort (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: r, a, b) = split (r, x :: a, y :: b)
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge (x :: xs', y :: ys', acc) =
            case cmp (x, y) of
              GREATER => merge (x :: xs', ys', y :: acc)
            | _ => merge (xs', y :: ys', x :: acc)
      fun go [] = []
        | go [x] = [x]
        | go ys = let val (l, r) = split (ys, [], []) in merge (go l, go r, []) end
    in
      go xs
    end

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

  fun bruteRadius (pts : (int * G.point3) vector, center : G.point3, radius : real) =
    let
      val raw =
        Vector.foldl (fn ((id, p), acc) =>
          let val d = G.dist3 (center, p)
          in if d <= radius then (id, d) :: acc else acc end) [] pts
    in
      mergeSort (fn ((id1, d1), (id2, d2)) =>
        case Real.compare (d1, d2) of
          EQUAL => Int.compare (id1, id2)
        | ord => ord) raw
    end

  fun bruteBox (pts : (int * G.point3) vector, box : G.box3) =
    let
      val raw =
        Vector.foldl (fn ((id, p), acc) =>
          if G.containsPoint3 (box, p) then id :: acc else acc) [] pts
    in
      mergeSort Int.compare raw
    end

  fun brutePairs (pts : (int * G.point3) vector, cutoff : real) =
    let
      val n = Vector.length pts
      fun outer (a, acc) =
        if a >= n - 1 then acc
        else
          let
            val (idA, pA) = Vector.sub (pts, a)
            fun inner (b, acc2) =
              if b >= n then outer (a + 1, acc2)
              else
                let
                  val (idB, pB) = Vector.sub (pts, b)
                  val d = G.dist3 (pA, pB)
                in
                  if d <= cutoff then inner (b + 1, (idA, idB, d) :: acc2)
                  else inner (b + 1, acc2)
                end
          in
            inner (a + 1, acc)
          end
    in
      mergeSort (fn ((i1, j1, d1), (i2, j2, d2)) =>
        case Int.compare (i1, i2) of
          EQUAL => (case Int.compare (j1, j2) of EQUAL => Real.compare (d1, d2) | o2 => o2)
        | o1 => o1) (outer (0, []))
    end

  fun bruteNearestK (pts : (int * G.point3) vector, center : G.point3, k : int) =
    let
      val all =
        Vector.foldl (fn ((id, p), acc) => (id, G.dist3 (center, p)) :: acc) [] pts
      val sorted =
        mergeSort (fn ((id1, d1), (id2, d2)) =>
          case Real.compare (d1, d2) of
            EQUAL => Int.compare (id1, id2)
          | ord => ord) all
      fun take (0, _) = []
        | take (_, []) = []
        | take (m, x :: xs) = x :: take (m - 1, xs)
    in
      take (k, sorted)
    end

  fun sameIdDistList (eps : real) (xs : (int * real) list, ys : (int * real) list) =
    List.length xs = List.length ys
    andalso ListPair.all (fn ((i1, d1), (i2, d2)) => i1 = i2 andalso approx eps (d1, d2)) (xs, ys)

  fun samePairList (eps : real) (xs : (int * int * real) list, ys : (int * int * real) list) =
    List.length xs = List.length ys
    andalso ListPair.all (fn ((a1, b1, d1), (a2, b2, d2)) =>
      a1 = a2 andalso b1 = b2 andalso approx eps (d1, d2)) (xs, ys)

  fun lexPos (sx : int, sy : int, sz : int) : bool =
    sx > 0 orelse (sx = 0 andalso (sy > 0 orelse (sy = 0 andalso sz > 0)))

  fun brutePeriodicPairs (box : S.cell_box, pts : (int * G.point3) vector, cutoff : real, shell : int) =
    let
      val n = Vector.length pts
      val (pa, pb, pc) = #periodic box
      val ma = if pa then shell else 0
      val mb = if pb then shell else 0
      val mc = if pc then shell else 0
      val out = ref ([] : {i : int, j : int, shift : int * int * int, dist : real} list)
      fun loopA a =
        if a >= n then ()
        else
          let
            val (idA, posA) = Vector.sub (pts, a)
            fun loopB b =
              if b >= n then ()
              else
                let
                  val (idB, posB) = Vector.sub (pts, b)
                  fun loopSx sx =
                    if sx > ma then ()
                    else
                      let
                        fun loopSy sy =
                          if sy > mb then ()
                          else
                            let
                              fun loopSz sz =
                                if sz > mc then ()
                                else (
                                  if a < b orelse (a = b andalso lexPos (sx, sy, sz)) then
                                    let
                                      val sv =
                                        G.addVec3 (
                                          G.scale3 (Real.fromInt sx, #a box),
                                          G.addVec3 (
                                            G.scale3 (Real.fromInt sy, #b box),
                                            G.scale3 (Real.fromInt sz, #c box)))
                                      val d = G.dist3 (G.add3 (posB, sv), posA)
                                    in
                                      if d <= cutoff then
                                        out := {i = idA, j = idB, shift = (sx, sy, sz), dist = d} :: !out
                                      else ()
                                    end
                                  else ();
                                  loopSz (sz + 1)
                                )
                            in
                              loopSz (~mc);
                              loopSy (sy + 1)
                            end
                      in
                        loopSy (~mb);
                        loopSx (sx + 1)
                      end
                in
                  loopSx (~ma);
                  loopB (b + 1)
                end
          in
            loopB a;
            loopA (a + 1)
          end
      val () = loopA 0
    in
      mergeSort (fn (p1, p2) =>
        case Int.compare (#i p1, #i p2) of
          EQUAL =>
            (case Int.compare (#j p1, #j p2) of
               EQUAL =>
                 let
                   val (x1, y1, z1) = #shift p1
                   val (x2, y2, z2) = #shift p2
                 in
                   case Int.compare (x1, x2) of
                     EQUAL =>
                       (case Int.compare (y1, y2) of
                          EQUAL =>
                            (case Int.compare (z1, z2) of
                               EQUAL => Real.compare (#dist p1, #dist p2)
                             | o3 => o3)
                        | o2 => o2)
                   | o1 => o1
                 end
             | oj => oj)
        | oi => oi) (!out)
    end

  fun samePeriodicPairs (eps : real)
      (xs : {i : int, j : int, shift : int * int * int, dist : real} list,
       ys : {i : int, j : int, shift : int * int * int, dist : real} list) =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) =>
      #i a = #i b andalso #j a = #j b andalso #shift a = #shift b
      andalso approx eps (#dist a, #dist b)) (xs, ys)

  fun validationAndEdgeCases () =
    let
      val validPts = Vector.fromList [(10, G.origin3), (20, G.pt3 (1.0, 0.0, 0.0))]
      val g = S.buildCellGrid 1.0 validPts
      val emptyG = S.buildCellGrid 2.0 (Vector.fromList [])
      val singularBox1 : S.cell_box = {
        a = G.vec3 (2.0, 0.0, 0.0),
        b = G.vec3 (4.0, 0.0, 0.0),
        c = G.vec3 (0.0, 0.0, 2.0),
        periodic = (true, true, true)
      }
      val singularBox2 : S.cell_box = {
        a = G.vec3 (1.0, 0.0, 0.0),
        b = G.vec3 (0.0, 1.0, 0.0),
        c = G.vec3 (0.0, 0.0, 1.0e~13),
        periodic = (true, true, true)
      }
      val goodBox : S.cell_box = {
        a = G.vec3 (5.0, 0.0, 0.0),
        b = G.vec3 (0.0, 5.0, 0.0),
        c = G.vec3 (0.0, 0.0, 5.0),
        periodic = (true, true, true)
      }
      val emptyPG = S.buildPeriodicGrid (goodBox, 1.0) (Vector.fromList [])

      fun raisesDomain f = (ignore (f ()); false) handle Domain => true
    in
      check ("buildCellGrid rejects zero cellSize",
        raisesDomain (fn () => S.buildCellGrid 0.0 validPts));
      check ("buildCellGrid rejects negative cellSize",
        raisesDomain (fn () => S.buildCellGrid ~1.0 validPts));
      check ("buildCellGrid rejects NaN cellSize",
        raisesDomain (fn () => S.buildCellGrid (0.0 / 0.0) validPts));
      check ("buildCellGrid rejects non-finite point",
        raisesDomain (fn () => S.buildCellGrid 1.0 (Vector.fromList [(1, G.pt3 (1.0, 0.0 / 0.0, 0.0))])));
      check ("queryRadius rejects negative radius",
        raisesDomain (fn () => S.queryRadius (g, G.origin3, ~0.1)));
      check ("queryRadius rejects non-finite center",
        raisesDomain (fn () => S.queryRadius (g, G.pt3 (1.0 / 0.0, 0.0, 0.0), 1.0)));
      check ("queryPairsWithin rejects negative cutoff",
        raisesDomain (fn () => S.queryPairsWithin (g, ~0.5)));
      check ("nearestK rejects k < 0",
        raisesDomain (fn () => S.nearestK (g, G.origin3, ~1)));
      check ("buildPeriodicGrid rejects singular coplanar cell_box",
        raisesDomain (fn () => S.buildPeriodicGrid (singularBox1, 1.0) validPts));
      check ("buildPeriodicGrid rejects volume <= 1e-12",
        raisesDomain (fn () => S.buildPeriodicGrid (singularBox2, 1.0) validPts));
      check ("buildPeriodicGrid rejects non-positive cellSize",
        raisesDomain (fn () => S.buildPeriodicGrid (goodBox, 0.0) validPts));
      check ("queryPeriodicPairs rejects negative cutoff",
        raisesDomain (fn () => S.queryPeriodicPairs (emptyPG, ~1.0)));
      check ("empty cell_grid queries return []",
        List.null (S.queryRadius (emptyG, G.origin3, 10.0))
        andalso List.null (S.queryBox (emptyG, {minX = ~5.0, minY = ~5.0, minZ = ~5.0, maxX = 5.0, maxY = 5.0, maxZ = 5.0}))
        andalso List.null (S.queryPairsWithin (emptyG, 5.0))
        andalso List.null (S.nearestK (emptyG, G.origin3, 5)));
      check ("empty periodic_grid returns []",
        List.null (S.queryPeriodicPairs (emptyPG, 5.0)));
      check ("nearestK k=0 returns []",
        List.null (S.nearestK (g, G.origin3, 0)));
      check ("inverted queryBox returns []",
        List.null (S.queryBox (g, {minX = 5.0, minY = 0.0, minZ = 0.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0})))
    end

  fun cellGridQueriesVsOracle () =
    let
      val rand = makeRng 0wxA1B2C3D4
      val cloud = Vector.tabulate (120, fn idx =>
        let
          val cid = if idx mod 7 = 0 then ~(idx + 100) else idx * 3 + 7
        in
          (cid, G.pt3 (rand () * 30.0 - 15.0, rand () * 30.0 - 15.0, rand () * 30.0 - 15.0))
        end)
      val g = S.buildCellGrid 2.5 cloud
      val center = G.pt3 (2.25, ~3.5, 1.75)
      val farCenter = G.pt3 (500.0, ~500.0, 500.0)
      val box1 : G.box3 = {minX = ~6.0, minY = ~4.0, minZ = ~8.0, maxX = 7.0, maxY = 9.0, maxZ = 3.5}
      val hugeBox : G.box3 = {minX = ~1.0e5, minY = ~1.0e5, minZ = ~1.0e5, maxX = 1.0e5, maxY = 1.0e5, maxZ = 1.0e5}

      (* Coincident + duplicate caller IDs + overflow coordinates *)
      val edgePts = Vector.fromList [
        (5, G.pt3 (1.0, 2.0, 3.0)),
        (5, G.pt3 (1.0, 2.0, 3.0)),
        (9, G.pt3 (1.0, 2.0, 3.0)),
        (99, G.pt3 (1.0e10, 1.0e10, 1.0e10))
      ]
      val edgeG = S.buildCellGrid 1.0 edgePts
    in
      check ("queryRadius(6.5) matches brute force",
        sameIdDistList 1.0e~12 (S.queryRadius (g, center, 6.5), bruteRadius (cloud, center, 6.5)));
      check ("queryRadius huge(1e6) linear fallback matches brute force",
        sameIdDistList 1.0e~12 (S.queryRadius (g, center, 1.0e6), bruteRadius (cloud, center, 1.0e6)));
      check ("queryBox matches brute force",
        S.queryBox (g, box1) = bruteBox (cloud, box1));
      check ("queryBox huge linear fallback matches brute force",
        S.queryBox (g, hugeBox) = bruteBox (cloud, hugeBox));
      check ("queryPairsWithin(4.0) matches brute force",
        samePairList 1.0e~12 (S.queryPairsWithin (g, 4.0), brutePairs (cloud, 4.0)));
      check ("nearestK(15) matches brute force",
        sameIdDistList 1.0e~12 (S.nearestK (g, center, 15), bruteNearestK (cloud, center, 15)));
      check ("nearestK(10) from far center matches brute force",
        sameIdDistList 1.0e~12 (S.nearestK (g, farCenter, 10), bruteNearestK (cloud, farCenter, 10)));
      check ("nearestK(200) > n returns all sorted",
        sameIdDistList 1.0e~12 (S.nearestK (g, center, 200), bruteNearestK (cloud, center, 200)));
      check ("duplicate IDs, coincident cutoff=0, and overflow point",
        samePairList 1.0e~12 (S.queryPairsWithin (edgeG, 0.0), brutePairs (edgePts, 0.0))
        andalso sameIdDistList 1.0e~12 (S.nearestK (edgeG, G.pt3 (1.0, 2.0, 3.0), 4), bruteNearestK (edgePts, G.pt3 (1.0, 2.0, 3.0), 4))
        andalso S.queryBox (edgeG, {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 2.0e10, maxY = 2.0e10, maxZ = 2.0e10}) = [5, 5, 9, 99])
    end

  fun periodicSelfImagesAndTriclinic () =
    let
      (* 1. Self-images when cutoff >= cell_length / 2 *)
      val smallCubic : S.cell_box = {
        a = G.vec3 (3.0, 0.0, 0.0),
        b = G.vec3 (0.0, 3.0, 0.0),
        c = G.vec3 (0.0, 0.0, 3.0),
        periodic = (true, true, true)
      }
      val singleAtom = Vector.fromList [(42, G.pt3 (0.5, 1.0, 1.5))]
      val pgSelf = S.buildPeriodicGrid (smallCubic, 1.5) singleAtom
      val gotSelf1 = S.queryPeriodicPairs (pgSelf, 3.2)
      val refSelf1 = brutePeriodicPairs (smallCubic, singleAtom, 3.2, 2)
      (* Cutoff reaches diagonal (sqrt(18) ~ 4.2426) and 2*cell = 6.0 *)
      val gotSelf2 = S.queryPeriodicPairs (pgSelf, 6.1)
      val refSelf2 = brutePeriodicPairs (smallCubic, singleAtom, 6.1, 3)

      (* 2. Skewed triclinic cell with unwrapped coordinates outside [0,1)^3 and cutoff > cell_length / 2 *)
      val triclinic : S.cell_box = {
        a = G.vec3 (4.2, 0.0, 0.0),
        b = G.vec3 (1.6, 3.8, 0.0),
        c = G.vec3 (~1.1, 1.3, 3.6),
        periodic = (true, true, true)
      }
      val rand = makeRng 0wx55AA7799
      val triPts = Vector.tabulate (18, fn idx =>
        let
          (* Deliberately place some atoms in shifted cells (-2..+3) *)
          val u = rand () * 4.0 - 1.5
          val v = rand () * 4.0 - 1.5
          val w = rand () * 4.0 - 1.5
          val pos = G.add3 (G.origin3,
            G.addVec3 (G.scale3 (u, #a triclinic),
              G.addVec3 (G.scale3 (v, #b triclinic), G.scale3 (w, #c triclinic))))
        in
          (100 + idx * 5, pos)
        end)
      val pgTri = S.buildPeriodicGrid (triclinic, 1.8) triPts
      val gotTri = S.queryPeriodicPairs (pgTri, 3.2)
      val refTri = brutePeriodicPairs (triclinic, triPts, 3.2, 6)

      (* 3. Mixed periodicity: slab (true, true, false) *)
      val slab : S.cell_box = {
        a = G.vec3 (4.0, 0.0, 0.0),
        b = G.vec3 (1.0, 4.0, 0.0),
        c = G.vec3 (0.0, 0.0, 20.0),
        periodic = (true, true, false)
      }
      val slabPts = Vector.fromList [
        (1, G.pt3 (0.2, 0.2, 0.5)),
        (2, G.pt3 (3.8, 0.2, 19.5)),
        (3, G.pt3 (0.2, 0.2, 1.2))
      ]
      val pgSlab = S.buildPeriodicGrid (slab, 2.0) slabPts
      val gotSlab = S.queryPeriodicPairs (pgSlab, 2.5)
      val refSlab = brutePeriodicPairs (slab, slabPts, 2.5, 2)
    in
      check ("self-image pairs (3 face images) canonical half-pairs",
        List.length gotSelf1 = 3 andalso samePeriodicPairs 1.0e~12 (gotSelf1, refSelf1));
      check ("self-image pairs multi-shell (cutoff 6.1) match brute force",
        samePeriodicPairs 1.0e~12 (gotSelf2, refSelf2));
      check ("triclinic unwrapped points match brute force",
        samePeriodicPairs 1.0e~12 (gotTri, refTri));
      check ("slab (true, true, false) suppresses Z wrapping",
        samePeriodicPairs 1.0e~12 (gotSlab, refSlab) andalso List.length gotSlab = 1)
    end

  val tests =
    Test.describe "geom3d/spatial"
      [Test.it "validation-and-edge-cases" validationAndEdgeCases,
       Test.it "cell-grid-queries-vs-oracle" cellGridQueriesVsOracle,
       Test.it "periodic-self-images-and-triclinic" periodicSelfImagesAndTriclinic]
end

structure Geom3dSpatialTestsMain =
  Main (struct val name = "geom3d/spatial" val tests = Geom3dSpatialTests.tests end)
val () = Geom3dSpatialTestsMain.main ()
