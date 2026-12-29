(* libraries: test/unit random geom2d viz *)
(* Unit tests for VizLabel: greedy placement, obstacles, viewport bounds,
   paddingPt spacing, allowDrop suppression, simulated annealing determinism,
   and #id-sorted output. *)
structure VizLabelTests =
struct
  val check = Expect.that
  structure G2 = Geom2d

  fun makeCand (x : real, y : real, w : real, h : real, pen : real) : VizLabel.candidate = {
    origin = G2.pt (x, y),
    bbox = {minX = x, minY = y, maxX = x + w, maxY = y + h},
    penalty = pen
  }

  fun overlapStrict (a : G2.box, b : G2.box) : bool =
    #minX a < #maxX b andalso #maxX a > #minX b
    andalso #minY a < #maxY b andalso #maxY a > #minY b

  fun allPairwiseClear (pad : real, pls : VizLabel.placement list) : bool =
    let
      fun checkRest (_, []) = true
        | checkRest (p : VizLabel.placement, q :: qs) =
            not (overlapStrict (G2.padBox (0.5 * pad) (#bbox p), G2.padBox (0.5 * pad) (#bbox q)))
            andalso checkRest (p, qs)
      fun walk [] = true
        | walk (p :: ps) = checkRest (p, ps) andalso walk ps
    in
      walk pls
    end

  fun isSortedById ([] : VizLabel.placement list) = true
    | isSortedById [_] = true
    | isSortedById (a :: (rest as (b :: _))) =
        #id a <= #id b andalso isSortedById rest

  fun testGreedyObstaclesAndBounds () =
    let
      val obs = Vector.fromList [{minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 12.0}]
      val bounds = SOME {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 60.0}
      val opts : VizLabel.options = {
        obstacles = obs,
        bounds = bounds,
        paddingPt = 2.0,
        annealIterations = 0,
        seed = 0w1,
        allowDrop = true
      }
      (* Item 10 has slot 0 overlapping obstacle, slot 1 out of bounds, slot 2 clean *)
      val item10 : VizLabel.item = {
        id = 10,
        priority = 5.0,
        candidates = Vector.fromList [
          makeCand (2.0, 2.0, 15.0, 10.0, 0.0),
          makeCand (92.0, 10.0, 15.0, 10.0, 0.5),
          makeCand (30.0, 10.0, 15.0, 10.0, 1.0)
        ]
      }
      (* Item 3 (higher priority) wants (30, 30); Item 1 wants (30, 30) or (55, 30) *)
      val item3 : VizLabel.item = {
        id = 3,
        priority = 10.0,
        candidates = Vector.fromList [
          makeCand (30.0, 30.0, 20.0, 10.0, 0.0)
        ]
      }
      val item1 : VizLabel.item = {
        id = 1,
        priority = 2.0,
        candidates = Vector.fromList [
          makeCand (30.0, 30.0, 20.0, 10.0, 0.0),
          makeCand (51.0, 30.0, 20.0, 10.0, 0.5), (* gap 1.0 < padding 2.0 -> conflicts *)
          makeCand (53.0, 30.0, 20.0, 10.0, 1.0)  (* gap 3.0 >= padding 2.0 -> fits *)
        ]
      }
      val res = VizLabel.place opts (Vector.fromList [item10, item3, item1])
      val emptyRes = VizLabel.place VizLabel.defaultOptions (Vector.fromList [])
    in
      check ("Empty item vector yields []",
        List.null emptyRes);
      check ("All 3 items placed, sorted by #id, avoiding obstacles/bounds/padding",
        List.length res = 3
        andalso isSortedById res
        andalso #id (List.nth (res, 0)) = 1
        andalso #candidateIndex (List.nth (res, 0)) = 2
        andalso #id (List.nth (res, 1)) = 3
        andalso #candidateIndex (List.nth (res, 1)) = 0
        andalso #id (List.nth (res, 2)) = 10
        andalso #candidateIndex (List.nth (res, 2)) = 2
        andalso allPairwiseClear (2.0, res))
    end

  fun testAllowDropSuppression () =
    let
      val cShared = makeCand (10.0, 10.0, 20.0, 10.0, 0.0)
      val items = Vector.fromList [
        {id = 1, priority = 1.0, candidates = Vector.fromList [cShared]},
        {id = 2, priority = 5.0, candidates = Vector.fromList [cShared]}
      ]
      val optsDrop : VizLabel.options = {
        obstacles = Vector.fromList [],
        bounds = NONE,
        paddingPt = 2.0,
        annealIterations = 0,
        seed = 0w7,
        allowDrop = true
      }
      val optsKeep : VizLabel.options = {
        obstacles = Vector.fromList [],
        bounds = NONE,
        paddingPt = 2.0,
        annealIterations = 0,
        seed = 0w7,
        allowDrop = false
      }
      val resDrop = VizLabel.place optsDrop items
      val resKeep = VizLabel.place optsKeep items
    in
      check ("allowDrop=true suppresses lower-priority conflicting label",
        List.length resDrop = 1 andalso #id (List.hd resDrop) = 2);
      check ("allowDrop=false retains conflicting label sorted by #id",
        List.length resKeep = 2 andalso isSortedById resKeep)
    end

  fun testAnnealingDeterminismAndCluster () =
    let
      (* 6 nearby items each with 4 candidate slots, plus a central obstacle *)
      fun mkClusterItem (i : int) : VizLabel.item =
        let
          val x = 42.0 + Real.fromInt (i mod 3) * 26.0
          val y = 40.0 + Real.fromInt (i div 3) * 32.0
          val w = 18.0
          val h = 10.0
        in
          {
            id = 100 - i,
            priority = Real.fromInt (10 - i),
            candidates = Vector.fromList [
              makeCand (x + 2.0, y - h - 2.0, w, h, 0.0),
              makeCand (x - w - 2.0, y - h - 2.0, w, h, 0.4),
              makeCand (x + 2.0, y + 2.0, w, h, 0.6),
              makeCand (x - w - 2.0, y + 2.0, w, h, 0.9)
            ]
          }
        end
      val items = Vector.tabulate (6, mkClusterItem)
      val obs = Vector.fromList [{minX = 56.0, minY = 46.0, maxX = 80.0, maxY = 64.0}]
      val opts : VizLabel.options = {
        obstacles = obs,
        bounds = SOME {minX = 0.0, minY = 0.0, maxX = 160.0, maxY = 120.0},
        paddingPt = 1.5,
        annealIterations = 250,
        seed = (0wxCAFEBABE12345678 : Word64.word),
        allowDrop = true
      }
      val r1 = VizLabel.place opts items
      val r2 = VizLabel.place opts items
      fun eqPlacements (a : VizLabel.placement, b : VizLabel.placement) : bool =
        #id a = #id b andalso #candidateIndex a = #candidateIndex b
    in
      check ("Simulated annealing is deterministic for fixed seed and sorts output by #id",
        List.length r1 = 6
        andalso List.length r1 = List.length r2
        andalso ListPair.all eqPlacements (r1, r2)
        andalso isSortedById r1
        andalso allPairwiseClear (1.5, r1));
      check ("Annealed placements respect obstacle padding and viewport bounds",
        List.all (fn p : VizLabel.placement =>
          let val b = #bbox p
          in
            #minX b >= 0.0 andalso #maxX b <= 160.0
            andalso #minY b >= 0.0 andalso #maxY b <= 120.0
            andalso not (overlapStrict (G2.padBox 1.5 b, Vector.sub (obs, 0)))
          end) r1)
    end

  fun testNonFiniteInputsSafe () =
    let
      val nan = 0.0 / 0.0
      val badCand = makeCand (nan, 0.0, 10.0, 10.0, 0.0)
      val goodCand = makeCand (10.0, 10.0, 12.0, 8.0, 0.5)
      val items = Vector.fromList [
        {id = 5, priority = nan, candidates = Vector.fromList [badCand, goodCand]},
        {id = 2, priority = 1.0, candidates = Vector.fromList []},
        {id = 3, priority = 1.0, candidates = Vector.fromList [badCand]}
      ]
      val res = VizLabel.place VizLabel.defaultOptions items
    in
      check ("Non-finite candidates and empty candidate vectors do not crash",
        List.length res = 1 andalso #id (List.hd res) = 5 andalso #candidateIndex (List.hd res) = 1)
    end

  fun testDegenerateObstaclesAndExtremeCoords () =
    let
      (* 1. Point obstacle (30, 10) and horizontal line obstacle y=50 must be detected as conflicts *)
      val obs = Vector.fromList [
        {minX = 30.0, minY = 10.0, maxX = 30.0, maxY = 10.0},
        {minX = 0.0, minY = 50.0, maxX = 100.0, maxY = 50.0}
      ]
      val opts : VizLabel.options = {
        obstacles = obs,
        bounds = NONE,
        paddingPt = 1.0,
        annealIterations = 50,
        seed = 0w42,
        allowDrop = true
      }
      val itemPt : VizLabel.item = {
        id = 1,
        priority = 5.0,
        candidates = Vector.fromList [
          makeCand (20.0, 5.0, 20.0, 10.0, 0.0),   (* straddles point (30, 10) -> conflict *)
          makeCand (60.0, 5.0, 20.0, 10.0, 1.0)    (* clear *)
        ]
      }
      val itemLine : VizLabel.item = {
        id = 2,
        priority = 4.0,
        candidates = Vector.fromList [
          makeCand (20.0, 45.0, 20.0, 10.0, 0.0),  (* straddles line y=50 -> conflict *)
          makeCand (20.0, 65.0, 20.0, 10.0, 1.0)   (* clear *)
        ]
      }
      val resObs = VizLabel.place opts (Vector.fromList [itemPt, itemLine])

      (* 2. Huge paddingPt and huge candidate coordinates/penalties do not produce NaN/crash *)
      val optsHugePad : VizLabel.options = {
        obstacles = Vector.fromList [],
        bounds = NONE,
        paddingPt = 1.0e308,
        annealIterations = 20,
        seed = 0w9,
        allowDrop = true
      }
      val itemNormal : VizLabel.item = {
        id = 7,
        priority = 1.0,
        candidates = Vector.fromList [
          makeCand (0.0, 0.0, 10.0, 10.0, 1.0e308),
          makeCand (20.0, 0.0, 10.0, 10.0, ~1.0e308)
        ]
      }
      val resHugePad = VizLabel.place optsHugePad (Vector.fromList [itemNormal])
    in
      check ("Point and zero-thickness line obstacles are avoided by VizLabel.place",
        List.length resObs = 2
        andalso #id (List.nth (resObs, 0)) = 1
        andalso #candidateIndex (List.nth (resObs, 0)) = 1
        andalso #id (List.nth (resObs, 1)) = 2
        andalso #candidateIndex (List.nth (resObs, 1)) = 1);
      check ("Huge paddingPt=1e308 and extreme penalties complete deterministically",
        List.length resHugePad = 1 andalso #candidateIndex (List.hd resHugePad) = 1)
    end

  val tests =
    Test.describe "viz/label"
      [Test.it "greedy-obstacles-and-bounds" testGreedyObstaclesAndBounds,
       Test.it "allow-drop-suppression" testAllowDropSuppression,
       Test.it "annealing-determinism-and-cluster" testAnnealingDeterminismAndCluster,
       Test.it "non-finite-inputs-safe" testNonFiniteInputsSafe,
       Test.it "degenerate-obstacles-and-extreme-coords" testDegenerateObstaclesAndExtremeCoords]
end

structure VizLabelTestsMain =
  Main (struct val name = "viz/label" val tests = VizLabelTests.tests end)
val () = VizLabelTestsMain.main ()
