(* libraries: test/unit math/opt *)
(* Comprehensive unit, algebraic-law, arbitrary-precision, and error-case tests
   for PiecewiseLinear (`lib/math/opt`). *)
structure PiecewiseLinearTest =
struct
  val check = Expect.that

  fun ii (n : int) : IntInf.int = IntInf.fromInt n

  fun parseI (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => raise Fail ("invalid IntInf literal: " ^ s)

  fun seg (a : int, b : int, y : int, m : int) : PiecewiseLinear.segment =
    {startX = ii a, endX = ii b, startY = ii y, slope = ii m}

  fun expectsInvalidModel (label : string, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle OptError.Error {code, ...} => SOME code
    in
      case got of
        SOME OptError.InvalidModel => check (label, true)
      | SOME other =>
          Expect.fail (label ^ ": expected InvalidModel, got " ^ OptError.codeToString other)
      | NONE => Expect.fail (label ^ ": expected OptError.InvalidModel")
    end

  fun optEq (a : IntInf.int option, b : IntInf.int option) : bool =
    case (a, b) of
      (NONE, NONE) => true
    | (SOME x, SOME y) => x = y
    | _ => false

  fun boundsEq (a : {minY : IntInf.int, maxY : IntInf.int} option,
                b : {minY : IntInf.int, maxY : IntInf.int} option) : bool =
    case (a, b) of
      (NONE, NONE) => true
    | (SOME {minY = a1, maxY = a2}, SOME {minY = b1, maxY = b2}) =>
        a1 = b1 andalso a2 = b2
    | _ => false

  (* ---- 1. Empty, construction, sorting, and collinear merging ---- *)

  fun testConstructionAndMerging () =
    let
      val e = PiecewiseLinear.empty
      (* Unsorted collinear segments that should merge into a single segment [0, 10] *)
      val merged1 = PiecewiseLinear.fromSegments
        [seg (6, 10, 12, 2), seg (0, 3, 0, 2), seg (3, 6, 6, 2)]
      (* Overlapping agreeing collinear segments + contained collinear segment *)
      val merged2 = PiecewiseLinear.fromSegments
        [seg (0, 6, 1, 3), seg (4, 10, 13, 3), seg (2, 5, 7, 3)]
      (* Point segments: standalone, absorbed left/right/interior, duplicate *)
      val ptAlone = PiecewiseLinear.fromSegments [seg (5, 5, 10, 99)]
      val ptDup = PiecewiseLinear.fromSegments [seg (5, 5, 10, 3), seg (5, 5, 10, ~7)]
      val ptAbsorbed = PiecewiseLinear.fromSegments
        [seg (0, 0, 0, 9), seg (0, 6, 0, 2), seg (3, 3, 6, ~5), seg (6, 6, 12, 4), seg (6, 10, 12, ~1)]
      (* fromPoints: empty, singleton, and multi-knot collinear merge *)
      val fpEmpty = PiecewiseLinear.fromPoints []
      val fpSingle = PiecewiseLinear.fromPoints [(ii ~4, ii 17)]
      val fpMulti = PiecewiseLinear.fromPoints
        [(ii ~2, ii ~4), (ii 0, ii 0), (ii 3, ii 6), (ii 5, ii 2), (ii 8, ii ~4)]
    in
      check ("empty invariants",
             PiecewiseLinear.segments e = []
             andalso not (PiecewiseLinear.inDomain (e, ii 0))
             andalso optEq (PiecewiseLinear.eval (e, ii 0), NONE)
             andalso boundsEq (PiecewiseLinear.rangeBounds (e, ii ~10, ii 10), NONE)
             andalso PiecewiseLinear.isConvex e
             andalso PiecewiseLinear.isNonDecreasing e
             andalso PiecewiseLinear.segments (PiecewiseLinear.addConstantX (ii 5, e)) = []
             andalso PiecewiseLinear.segments (PiecewiseLinear.addConstantY (ii 5, e)) = []
             andalso PiecewiseLinear.segments (PiecewiseLinear.scaleY (ii 3, e)) = []);
      check ("unsorted contiguous collinear merge",
             PiecewiseLinear.segments merged1 = [seg (0, 10, 0, 2)]);
      check ("overlapping & contained collinear merge",
             PiecewiseLinear.segments merged2 = [seg (0, 10, 1, 3)]);
      check ("point segment normalization and deduplication",
             PiecewiseLinear.segments ptAlone = [seg (5, 5, 10, 0)]
             andalso PiecewiseLinear.segments ptDup = [seg (5, 5, 10, 0)]);
      check ("point segments absorbed at endpoints and interior",
             PiecewiseLinear.segments ptAbsorbed = [seg (0, 6, 0, 2), seg (6, 10, 12, ~1)]);
      check ("fromPoints empty, singleton, and collinear merging",
             PiecewiseLinear.segments fpEmpty = []
             andalso PiecewiseLinear.segments fpSingle = [seg (~4, ~4, 17, 0)]
             andalso PiecewiseLinear.segments fpMulti = [seg (~2, 3, ~4, 2), seg (3, 8, 6, ~2)])
    end

  (* ---- 2. Disjoint gaps, inDomain, eval, and rangeBounds ---- *)

  fun testDomainEvalAndRangeBounds () =
    let
      (* Domain: [-10, -5] (slope -1), [0, 4] (slope 2), [4, 8] (slope -3),
                 [12, 12] (point y=100), [15, 20] (slope 1) *)
      val f = PiecewiseLinear.fromSegments
        [seg (~10, ~5, 10, ~1),
         seg (0, 4, 0, 2),
         seg (4, 8, 8, ~3),
         seg (12, 12, 100, 0),
         seg (15, 20, ~20, 1)]
      (* Adjacent integer intervals with open gap (2, 3) *)
      val gGap = PiecewiseLinear.fromSegments [seg (0, 2, 0, 1), seg (3, 5, 3, 1)]
    in
      check ("inDomain and eval across segments, shared knots, and gaps",
             PiecewiseLinear.inDomain (f, ii ~10)
             andalso optEq (PiecewiseLinear.eval (f, ii ~10), SOME (ii 10))
             andalso optEq (PiecewiseLinear.eval (f, ii ~7), SOME (ii 7))
             andalso optEq (PiecewiseLinear.eval (f, ii ~5), SOME (ii 5))
             andalso not (PiecewiseLinear.inDomain (f, ii ~11))
             andalso not (PiecewiseLinear.inDomain (f, ii ~4))
             andalso not (PiecewiseLinear.inDomain (f, ii ~1))
             andalso optEq (PiecewiseLinear.eval (f, ii 0), SOME (ii 0))
             andalso optEq (PiecewiseLinear.eval (f, ii 4), SOME (ii 8))
             andalso optEq (PiecewiseLinear.eval (f, ii 6), SOME (ii 2))
             andalso optEq (PiecewiseLinear.eval (f, ii 8), SOME (ii ~4))
             andalso optEq (PiecewiseLinear.eval (f, ii 9), NONE)
             andalso optEq (PiecewiseLinear.eval (f, ii 12), SOME (ii 100))
             andalso optEq (PiecewiseLinear.eval (f, ii 13), NONE)
             andalso optEq (PiecewiseLinear.eval (f, ii 15), SOME (ii ~20))
             andalso optEq (PiecewiseLinear.eval (f, ii 20), SOME (ii ~15))
             andalso optEq (PiecewiseLinear.eval (f, ii 21), NONE));
      check ("disjoint [0, 2] and [3, 5] stay two segments",
             List.length (PiecewiseLinear.segments gGap) = 2
             andalso not (PiecewiseLinear.isConvex gGap));
      check ("rangeBounds empty, out-of-domain, and gap queries",
             boundsEq (PiecewiseLinear.rangeBounds (f, ii 5, ii 2), NONE)
             andalso boundsEq (PiecewiseLinear.rangeBounds (f, ii ~20, ii ~11), NONE)
             andalso boundsEq (PiecewiseLinear.rangeBounds (f, ii ~4, ii ~1), NONE)
             andalso boundsEq (PiecewiseLinear.rangeBounds (f, ii 9, ii 11), NONE)
             andalso boundsEq (PiecewiseLinear.rangeBounds (f, ii 21, ii 30), NONE));
      check ("rangeBounds partial overlaps, interior knots, and point segments",
             (* Partial interior of negative-slope [-10, -5]: [-8, -6] -> y in [6, 8] *)
             boundsEq (PiecewiseLinear.rangeBounds (f, ii ~8, ii ~6),
                       SOME {minY = ii 6, maxY = ii 8})
             (* Partial left overlap of [0, 4]: [-2, 2] -> [0, 2] -> y in [0, 4] *)
             andalso boundsEq (PiecewiseLinear.rangeBounds (f, ii ~2, ii 2),
                               SOME {minY = ii 0, maxY = ii 4})
             (* Spanning tent peak at x=4: [1, 7] -> f(1)=2, f(4)=8, f(7)=-1 *)
             andalso boundsEq (PiecewiseLinear.rangeBounds (f, ii 1, ii 7),
                               SOME {minY = ii ~1, maxY = ii 8})
             (* Spanning gap + point segment at 12 + start of [15, 20]: [6, 17] -> f(6)=2, f(8)=-4, f(12)=100, f(15)=-20, f(17)=-18 *)
             andalso boundsEq (PiecewiseLinear.rangeBounds (f, ii 6, ii 17),
                               SOME {minY = ii ~20, maxY = ii 100})
             (* Exact single-point query at shared knot x=4 and isolated point x=12 *)
             andalso boundsEq (PiecewiseLinear.rangeBounds (f, ii 4, ii 4),
                               SOME {minY = ii 8, maxY = ii 8})
             andalso boundsEq (PiecewiseLinear.rangeBounds (f, ii 12, ii 12),
                               SOME {minY = ii 100, maxY = ii 100})
             (* Full domain query *)
             andalso boundsEq (PiecewiseLinear.rangeBounds (f, ii ~100, ii 100),
                               SOME {minY = ii ~20, maxY = ii 100}))
    end

  (* ---- 3. Convexity and monotonicity ---- *)

  fun testConvexityAndMonotonicity () =
    let
      val convexV = PiecewiseLinear.fromPoints
        [(ii ~3, ii 9), (ii 0, ii 0), (ii 2, ii 0), (ii 5, ii 9)]
      val convexInc = PiecewiseLinear.fromPoints
        [(ii 0, ii 0), (ii 2, ii 0), (ii 4, ii 2), (ii 6, ii 10)]
      val concaveInc = PiecewiseLinear.fromPoints
        [(ii 0, ii 0), (ii 2, ii 6), (ii 4, ii 8)]
      val gapInc = PiecewiseLinear.fromSegments
        [seg (0, 2, 0, 1), seg (5, 7, 2, 2)]
      val gapDrop = PiecewiseLinear.fromSegments
        [seg (0, 2, 0, 2), seg (5, 7, 3, 2)]
      val singleNeg = PiecewiseLinear.fromSegments [seg (0, 5, 10, ~2)]
      val singlePt = PiecewiseLinear.fromSegments [seg (3, 3, 7, 0)]
      val twoPtsInc = PiecewiseLinear.fromSegments [seg (1, 1, 5, 0), seg (4, 4, 5, 0)]
      val twoPtsDec = PiecewiseLinear.fromSegments [seg (1, 1, 5, 0), seg (4, 4, 4, 0)]
    in
      check ("convex V-shape is convex but not non-decreasing",
             PiecewiseLinear.isConvex convexV
             andalso not (PiecewiseLinear.isNonDecreasing convexV));
      check ("convex non-decreasing",
             PiecewiseLinear.isConvex convexInc
             andalso PiecewiseLinear.isNonDecreasing convexInc);
      check ("concave non-decreasing",
             not (PiecewiseLinear.isConvex concaveInc)
             andalso PiecewiseLinear.isNonDecreasing concaveInc);
      check ("disjoint non-decreasing vs drop across gap",
             not (PiecewiseLinear.isConvex gapInc)
             andalso PiecewiseLinear.isNonDecreasing gapInc
             andalso not (PiecewiseLinear.isConvex gapDrop)
             andalso not (PiecewiseLinear.isNonDecreasing gapDrop));
      check ("single segments and point segments",
             PiecewiseLinear.isConvex singleNeg
             andalso not (PiecewiseLinear.isNonDecreasing singleNeg)
             andalso PiecewiseLinear.isConvex singlePt
             andalso PiecewiseLinear.isNonDecreasing singlePt
             andalso not (PiecewiseLinear.isConvex twoPtsInc)
             andalso PiecewiseLinear.isNonDecreasing twoPtsInc
             andalso not (PiecewiseLinear.isConvex twoPtsDec)
             andalso not (PiecewiseLinear.isNonDecreasing twoPtsDec))
    end

  (* ---- 4. Affine shifts and scaling ---- *)

  fun testShiftsAndScaling () =
    let
      val f = PiecewiseLinear.fromSegments
        [seg (0, 4, 1, 2), seg (4, 8, 9, ~1), seg (12, 15, 0, 3)]
      val fxRight = PiecewiseLinear.addConstantX (ii 5, f)
      val fxLeft = PiecewiseLinear.addConstantX (ii ~3, f)
      val fyUp = PiecewiseLinear.addConstantY (ii 10, f)
      val fScaleNeg = PiecewiseLinear.scaleY (ii ~2, f)
      val fScaleZero = PiecewiseLinear.scaleY (ii 0, f)
      fun checkRange (lo, hi, pred) =
        let
          fun go x =
            if x > hi then true
            else pred (ii x) andalso go (x + 1)
        in
          go lo
        end
    in
      check ("addConstantX shifts domain right and left: g(x) = f(x - dx)",
             checkRange (~10, 25, fn x =>
               optEq (PiecewiseLinear.eval (fxRight, x),
                      PiecewiseLinear.eval (f, IntInf.- (x, ii 5)))
               andalso optEq (PiecewiseLinear.eval (fxLeft, x),
                              PiecewiseLinear.eval (f, IntInf.+ (x, ii 3)))));
      check ("addConstantY shifts values vertically",
             checkRange (~5, 20, fn x =>
               optEq (PiecewiseLinear.eval (fyUp, x),
                      Option.map (fn y => IntInf.+ (y, ii 10)) (PiecewiseLinear.eval (f, x)))));
      check ("scaleY by negative factor flips values and slopes",
             checkRange (~5, 20, fn x =>
               optEq (PiecewiseLinear.eval (fScaleNeg, x),
                      Option.map (fn y => IntInf.* (ii ~2, y)) (PiecewiseLinear.eval (f, x)))));
      check ("scaleY by 0 merges contiguous segments while preserving gaps",
             PiecewiseLinear.segments fScaleZero = [seg (0, 8, 0, 0), seg (12, 15, 0, 0)]);
      check ("original f remains immutable after transforms",
             PiecewiseLinear.segments f =
               [seg (0, 4, 1, 2), seg (4, 8, 9, ~1), seg (12, 15, 0, 3)])
    end

  (* ---- 5. Pointwise add and sub over intersecting multi-segment domains ---- *)

  fun testAddAndSub () =
    let
      (* Staggered breakpoints + gaps + shared boundary point *)
      val f = PiecewiseLinear.fromSegments
        [seg (~4, 0, 8, ~2),
         seg (0, 5, 0, 3),
         seg (5, 10, 15, ~1),
         seg (14, 18, 2, 1)]
      val g = PiecewiseLinear.fromSegments
        [seg (~2, 3, 1, 1),
         seg (3, 7, 6, ~3),
         seg (10, 16, 4, 2)]
      val fgAdd = PiecewiseLinear.add (f, g)
      val gfAdd = PiecewiseLinear.add (g, f)
      val fgSub = PiecewiseLinear.sub (f, g)
      val fgSubViaScale = PiecewiseLinear.add (f, PiecewiseLinear.scaleY (ii ~1, g))
      val fDoubleAdd = PiecewiseLinear.add (f, f)
      val fDoubleScale = PiecewiseLinear.scaleY (ii 2, f)
      val fZero = PiecewiseLinear.sub (f, f)

      fun optBin opF (a, b) =
        case (a, b) of
          (SOME x, SOME y) => SOME (opF (x, y))
        | _ => NONE

      fun checkAllX (lo, hi) =
        let
          fun go x =
            if x > hi then true
            else
              let
                val xi = ii x
                val ef = PiecewiseLinear.eval (f, xi)
                val eg = PiecewiseLinear.eval (g, xi)
              in
                optEq (PiecewiseLinear.eval (fgAdd, xi), optBin IntInf.+ (ef, eg))
                andalso optEq (PiecewiseLinear.eval (fgSub, xi), optBin IntInf.- (ef, eg))
                andalso go (x + 1)
              end
        in
          go lo
        end

      (* Collinear cancellation: slopes sum to 5 across [0, 5] and [5, 10] -> single segment [0, 10] *)
      val c1 = PiecewiseLinear.fromSegments [seg (0, 5, 0, 2), seg (5, 10, 10, 5)]
      val c2 = PiecewiseLinear.fromSegments [seg (0, 5, 1, 3), seg (5, 10, 16, 0)]
      val cSum = PiecewiseLinear.add (c1, c2)

      (* Point-only intersection: [0, 5] intersect [5, 10] = {5} *)
      val leftOnly = PiecewiseLinear.fromSegments [seg (0, 5, 0, 2)]
      val rightOnly = PiecewiseLinear.fromSegments [seg (5, 10, 3, 4)]
      val touchSum = PiecewiseLinear.add (leftOnly, rightOnly)

      (* Gap + touching boundary: ([0, 3] U [5, 10]) intersect [0, 5] = [0, 3] U {5} *)
      val withGap = PiecewiseLinear.fromSegments [seg (0, 3, 0, 1), seg (5, 10, 10, 2)]
      val coverLeft = PiecewiseLinear.fromSegments [seg (0, 5, 1, 1)]
      val gapTouchSum = PiecewiseLinear.add (withGap, coverLeft)

      (* Disjoint domains intersect to empty *)
      val disj = PiecewiseLinear.add
        (PiecewiseLinear.fromSegments [seg (0, 2, 0, 1)],
         PiecewiseLinear.fromSegments [seg (3, 5, 0, 1)])
    in
      check ("add and sub match pointwise arithmetic across [-6, 20]",
             checkAllX (~6, 20));
      check ("exact domain intersection includes isolated point x=10",
             PiecewiseLinear.inDomain (fgAdd, ii 10)
             andalso optEq (PiecewiseLinear.eval (fgAdd, ii 10), SOME (ii 14))
             andalso not (PiecewiseLinear.inDomain (fgAdd, ii 9))
             andalso not (PiecewiseLinear.inDomain (fgAdd, ii 11)));
      check ("add commutativity and algebraic identities on canonical segments",
             PiecewiseLinear.segments fgAdd = PiecewiseLinear.segments gfAdd
             andalso PiecewiseLinear.segments fgSub = PiecewiseLinear.segments fgSubViaScale
             andalso PiecewiseLinear.segments fDoubleAdd = PiecewiseLinear.segments fDoubleScale
             andalso PiecewiseLinear.segments fZero = [seg (~4, 10, 0, 0), seg (14, 18, 0, 0)]);
      check ("add collinear slope cancellation merges into one segment",
             PiecewiseLinear.segments cSum = [seg (0, 10, 1, 5)]);
      check ("point-only intersection [0,5] and [5,10]",
             PiecewiseLinear.segments touchSum = [seg (5, 5, 13, 0)]);
      check ("gap plus touching endpoint intersection yields [0,3] U {5}",
             PiecewiseLinear.segments gapTouchSum = [seg (0, 3, 1, 2), seg (5, 5, 16, 0)]);
      check ("disjoint add yields empty",
             PiecewiseLinear.segments disj = [])
    end

  (* ---- 6. Huge arbitrary-precision IntInf values ---- *)

  fun testHugeIntInf () =
    let
      val bigX0 = parseI "~1000000000000000000000000000000"
      val bigX1 = parseI "0"
      val bigX2 = parseI "1000000000000000000000000000000"
      val bigSlope1 = parseI "~1000000000000000"
      val bigSlope2 = parseI "2000000000000000"
      val bigY0 = parseI "1000000000000000000000000000000000000000000000"
      val bigY1 = ii 0
      val bigY2 = parseI "2000000000000000000000000000000000000000000000"
      val f = PiecewiseLinear.fromPoints [(bigX0, bigY0), (bigX1, bigY1), (bigX2, bigY2)]
      val g = PiecewiseLinear.addConstantY (parseI "7", PiecewiseLinear.scaleY (ii 3, f))
      val h = PiecewiseLinear.sub (g, f)
      val expectedAtX2 = IntInf.+ (IntInf.* (ii 2, bigY2), ii 7)
    in
      check ("huge IntInf slopes, eval, rangeBounds, convexity, and add/sub",
             PiecewiseLinear.isConvex f
             andalso not (PiecewiseLinear.isNonDecreasing f)
             andalso List.length (PiecewiseLinear.segments f) = 2
             andalso optEq (PiecewiseLinear.eval (f, bigX0), SOME bigY0)
             andalso optEq (PiecewiseLinear.eval (f, bigX1), SOME bigY1)
             andalso optEq (PiecewiseLinear.eval (f, bigX2), SOME bigY2)
             andalso optEq (PiecewiseLinear.eval (h, bigX2), SOME expectedAtX2)
             andalso boundsEq (PiecewiseLinear.rangeBounds (f, bigX0, bigX2),
                               SOME {minY = bigY1, maxY = bigY2})
             andalso #slope (List.nth (PiecewiseLinear.segments f, 0)) = bigSlope1
             andalso #slope (List.nth (PiecewiseLinear.segments f, 1)) = bigSlope2)
    end

  (* ---- 7. Error cases (OptError.InvalidModel) ---- *)

  fun testErrors () =
    (expectsInvalidModel ("fromSegments rejects startX > endX",
       fn () => PiecewiseLinear.fromSegments [seg (5, 4, 0, 1)]);
     expectsInvalidModel ("fromSegments rejects shared endpoint value mismatch",
       fn () => PiecewiseLinear.fromSegments [seg (0, 5, 0, 2), seg (5, 10, 11, 1)]);
     expectsInvalidModel ("fromSegments rejects overlapping value mismatch",
       fn () => PiecewiseLinear.fromSegments [seg (0, 6, 0, 2), seg (3, 8, 7, 2)]);
     expectsInvalidModel ("fromSegments rejects overlapping slope mismatch",
       fn () => PiecewiseLinear.fromSegments [seg (0, 6, 0, 2), seg (3, 8, 6, 3)]);
     expectsInvalidModel ("fromSegments rejects interior disagreeing point segment",
       fn () => PiecewiseLinear.fromSegments [seg (0, 10, 0, 2), seg (5, 5, 11, 0)]);
     expectsInvalidModel ("fromSegments rejects duplicate disagreeing point segments",
       fn () => PiecewiseLinear.fromSegments [seg (5, 5, 10, 0), seg (5, 5, 11, 0)]);
     expectsInvalidModel ("fromPoints rejects duplicate x",
       fn () => PiecewiseLinear.fromPoints [(ii 0, ii 0), (ii 0, ii 0)]);
     expectsInvalidModel ("fromPoints rejects decreasing x",
       fn () => PiecewiseLinear.fromPoints [(ii 5, ii 10), (ii 2, ii 4)]);
     expectsInvalidModel ("fromPoints rejects non-integral positive slope",
       fn () => PiecewiseLinear.fromPoints [(ii 0, ii 0), (ii 2, ii 3)]);
     expectsInvalidModel ("fromPoints rejects non-integral negative slope",
       fn () => PiecewiseLinear.fromPoints [(ii 0, ii 10), (ii 3, ii 5)]))

  val tests =
    Test.describe "math/opt/piecewise-linear"
      [Test.it "construction-and-merging" testConstructionAndMerging,
       Test.it "domain-eval-and-range-bounds" testDomainEvalAndRangeBounds,
       Test.it "convexity-and-monotonicity" testConvexityAndMonotonicity,
       Test.it "shifts-and-scaling" testShiftsAndScaling,
       Test.it "add-and-sub" testAddAndSub,
       Test.it "huge-intinf" testHugeIntInf,
       Test.it "error-cases" testErrors]
end

structure PiecewiseLinearTestMain =
  Main (struct val name = "math/opt/piecewise-linear" val tests = PiecewiseLinearTest.tests end)
val () = PiecewiseLinearTestMain.main ()
