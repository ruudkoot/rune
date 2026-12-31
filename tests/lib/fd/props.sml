(* libraries: test/unit test/property *)
(* QuickCheck property tests for lib/fd:
   1. FdDomain canonical invariants, Boolean set-algebra laws, and sound
      interval arithmetic.
   2. Brute-force soundness, completeness, and GAC oracle checks on small
      random CSPs for linear, mul, divMod, quotRem, absVal, allDistinct,
      allDifferent, globalCardinality, element, tuplesIn, cumulative,
      circuit, automaton, lexChain, reify/reifyLinear/Booleans, and
      checkpoint/restore reversibility. *)
structure FdProps =
struct
  structure D = FdDomain
  structure AR = AffineRelation
  structure S = FdSolver

  val ii = IntInf.fromInt
  fun fin n = D.Finite (ii n)

  (* ---- Generators & helpers ---- *)

  val genBound : D.bound Gen.gen =
    Gen.frequency
      [(1, Gen.return D.NegInf),
       (1, Gen.return D.PosInf),
       (8, Gen.map (fn n => D.Finite (ii n)) (Gen.intRange (~10, 10)))]

  val genInterval : (D.bound * D.bound) Gen.gen = Gen.pair (genBound, genBound)

  val genDomain : D.t Gen.gen =
    Gen.map D.fromIntervals (Gen.listOf (Gen.intRange (0, 4)) genInterval)

  val genSmallBoundedDom : D.t Gen.gen =
    Gen.map (fn xs => D.fromList (List.map ii xs))
      (Gen.listOf (Gen.intRange (1, 5)) (Gen.intRange (~3, 3)))

  fun genSmallPosDom (lo, hi) : D.t Gen.gen =
    Gen.map (fn xs => D.fromList (List.map ii xs))
      (Gen.listOf (Gen.intRange (1, 4)) (Gen.intRange (lo, hi)))

  fun showDom (d : D.t) : string = D.toString d

  fun showPair (a, b) = "(" ^ showDom a ^ ", " ^ showDom b ^ ")"
  fun showTriple (a, b, c) = "(" ^ showDom a ^ ", " ^ showDom b ^ ", " ^ showDom c ^ ")"

  (* Verify canonical invariants of a domain's interval list. *)
  fun isCanonical (d : D.t) : bool =
    let
      fun validIv (D.PosInf, _) = false
        | validIv (_, D.NegInf) = false
        | validIv (D.Finite a, D.Finite b) = IntInf.<= (a, b)
        | validIv _ = true
      fun go [] = true
        | go [iv] = validIv iv
        | go ((l1, h1) :: (rest as (l2, _) :: _)) =
            validIv (l1, h1)
            andalso (case (h1, l2) of
                       (D.Finite a, D.Finite b) => IntInf.< (IntInf.+ (a, ii 1), b)
                     | _ => false)
            andalso go rest
    in
      go (D.intervals d)
    end

  fun compareTuple ([], []) = EQUAL
    | compareTuple ([], _ :: _) = LESS
    | compareTuple (_ :: _, []) = GREATER
    | compareTuple (a :: xs, b :: ys) =
        case IntInf.compare (a, b) of
          EQUAL => compareTuple (xs, ys)
        | ord => ord

  fun sortTuples (ts : IntInf.int list list) : IntInf.int list list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            if compareTuple (x, y) <> GREATER then x :: merge (xs, y :: ys)
            else y :: merge (x :: xs, ys)
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: r, a, b) = split (r, x :: a, y :: b)
      fun ms [] = []
        | ms [x] = [x]
        | ms zs = let val (a, b) = split (zs, [], []) in merge (ms a, ms b) end
    in
      ms ts
    end

  fun cartesian ([] : IntInf.int list list) : IntInf.int list list = [[]]
    | cartesian (ds :: rest) =
        let val tail = cartesian rest
        in List.concat (List.map (fn x => List.map (fn t => x :: t) tail) ds) end

  fun solveVars (st : S.store, vars : S.var list) : IntInf.int list list =
    let
      val sols = ref []
      val () =
        S.label (st, {vars = vars, sel = S.FirstFail, ord = S.Up, obj = S.NoObj})
          (fn sol => (sols := List.map #2 sol :: !sols; true))
    in
      sortTuples (!sols)
    end

  fun domList (d : D.t) : IntInf.int list =
    case D.toList d of SOME xs => xs | NONE => []

  (* Check Generalized Arc Consistency: every surviving value in each var's domain
     after propagation must appear in at least one valid solution. *)
  fun checkGAC (st : S.store, vars : S.var list, sols : IntInf.int list list) : bool =
    let
      fun checkPos ([], _) = true
        | checkPos (v :: vs, col) =
            let
              val domVals = domList (S.domain (st, v))
              fun supported x = List.exists (fn sol => List.nth (sol, col) = x) sols
            in
              List.all supported domVals andalso checkPos (vs, col + 1)
            end
    in
      checkPos (vars, 0)
    end

  (* ---- 1. FdDomain Properties ---- *)

  fun propDomainCanonical () =
    Prop.forAllGen (Gen.pair (genDomain, genDomain), showPair) (fn (a, b) =>
      Prop.holds
        (isCanonical a andalso isCanonical b
         andalso isCanonical (D.union (a, b))
         andalso isCanonical (D.inter (a, b))
         andalso isCanonical (D.diff (a, b))
         andalso isCanonical (D.complement a)
         andalso isCanonical (D.neg a)
         andalso isCanonical (D.abs a)))

  fun propDomainBooleanAlgebra () =
    Prop.forAllGen (Gen.triple (genDomain, genDomain, genDomain), showTriple) (fn (a, b, c) =>
      let
        val commU = D.equal (D.union (a, b), D.union (b, a))
        val commI = D.equal (D.inter (a, b), D.inter (b, a))
        val assocU = D.equal (D.union (D.union (a, b), c), D.union (a, D.union (b, c)))
        val assocI = D.equal (D.inter (D.inter (a, b), c), D.inter (a, D.inter (b, c)))
        val dist1 = D.equal (D.inter (a, D.union (b, c)), D.union (D.inter (a, b), D.inter (a, c)))
        val dist2 = D.equal (D.union (a, D.inter (b, c)), D.inter (D.union (a, b), D.union (a, c)))
        val demorg1 = D.equal (D.complement (D.union (a, b)), D.inter (D.complement a, D.complement b))
        val demorg2 = D.equal (D.complement (D.inter (a, b)), D.union (D.complement a, D.complement b))
        val dblComp = D.equal (D.complement (D.complement a), a)
        val exclMid = D.equal (D.union (a, D.complement a), D.universal)
        val nonContr = D.equal (D.inter (a, D.complement a), D.empty)
        val diffDef = D.equal (D.diff (a, b), D.inter (a, D.complement b))
        val subDef = D.subset (a, b) = D.isEmpty (D.diff (a, b))
        val disjDef = D.disjoint (a, b) = D.isEmpty (D.inter (a, b))
        val boundsLaw =
          D.min (D.union (a, b)) = D.minBound (D.min a, D.min b)
          andalso D.max (D.union (a, b)) = D.maxBound (D.max a, D.max b)
      in
        Prop.holds
          (commU andalso commI andalso assocU andalso assocI
           andalso dist1 andalso dist2 andalso demorg1 andalso demorg2
           andalso dblComp andalso exclMid andalso nonContr andalso diffDef
           andalso subDef andalso disjDef andalso boundsLaw)
      end)

  fun propDomainArithSound () =
    Prop.forAllGen (Gen.pair (genSmallBoundedDom, genSmallBoundedDom), showPair) (fn (a, b) =>
      let
        val xs = domList a
        val ys = domList b
        val dAdd = D.add (a, b)
        val dSub = D.sub (a, b)
        val dMul = D.mul (a, b)
        val dDiv = D.divFloor (a, b)
        val dMod = D.modFloor (a, b)
        val dQuot = D.quotTrunc (a, b)
        val dRem = D.remTrunc (a, b)
        val dNeg = D.neg a
        val dAbs = D.abs a
        val okUnary =
          List.all (fn x => D.member (dNeg, IntInf.~ x) andalso D.member (dAbs, IntInf.abs x)) xs
        val okBin =
          List.all
            (fn x =>
               List.all
                 (fn y =>
                    D.member (dAdd, IntInf.+ (x, y))
                    andalso D.member (dSub, IntInf.- (x, y))
                    andalso D.member (dMul, IntInf.* (x, y))
                    andalso (if y = ii 0 then true
                             else D.member (dDiv, IntInf.div (x, y))
                                  andalso D.member (dMod, IntInf.mod (x, y))
                                  andalso D.member (dQuot, IntInf.quot (x, y))
                                  andalso D.member (dRem, IntInf.rem (x, y))))
                 ys)
            xs
      in
        Prop.holds (okUnary andalso okBin)
      end)

  (* ---- 2. Brute-force Soundness & Completeness Oracles for FdSolver ---- *)

  val genRel : S.rel Gen.gen =
    Gen.elements (Vector.fromList [S.Eq, S.Neq, S.Lt, S.Le, S.Gt, S.Ge])

  fun evalRel (S.Eq, a, b) = a = b
    | evalRel (S.Neq, a, b) = a <> b
    | evalRel (S.Lt, a, b) = IntInf.< (a, b)
    | evalRel (S.Le, a, b) = IntInf.<= (a, b)
    | evalRel (S.Gt, a, b) = IntInf.> (a, b)
    | evalRel (S.Ge, a, b) = IntInf.>= (a, b)

  fun propLinearOracle () =
    let
      val genCase =
        Gen.pair
          (Gen.triple (genSmallBoundedDom, genSmallBoundedDom, genSmallBoundedDom),
           Gen.pair
             (Gen.triple (Gen.intRange (~3, 3), Gen.intRange (~3, 3), Gen.intRange (~3, 3)),
              Gen.pair (genRel, Gen.intRange (~8, 8))))
    in
      Prop.forAllGen (genCase, fn _ => "linear-case") (fn ((d1, d2, d3), ((c1, c2, c3), (r, rhs))) =>
        let
          val st = S.create ()
          val v1 = S.freshVar (st, d1)
          val v2 = S.freshVar (st, d2)
          val v3 = S.freshVar (st, d3)
          val _ = S.linear (st, [(ii c1, v1), (ii c2, v2), (ii c3, v3)], r, ii rhs)
          val got = solveVars (st, [v1, v2, v3])
          val expected =
            sortTuples
              (List.filter
                 (fn [x1, x2, x3] =>
                    evalRel (r, IntInf.+ (IntInf.+ (IntInf.* (ii c1, x1), IntInf.* (ii c2, x2)), IntInf.* (ii c3, x3)), ii rhs)
                   | _ => false)
                 (cartesian [domList d1, domList d2, domList d3]))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propMulOracle () =
    let
      val genCase = Gen.triple (genSmallBoundedDom, genSmallBoundedDom, genSmallBoundedDom)
    in
      Prop.forAllGen (genCase, showTriple) (fn (dx, dy, dz) =>
        let
          val st = S.create ()
          val x = S.freshVar (st, dx)
          val y = S.freshVar (st, dy)
          val z = S.freshVar (st, dz)
          val _ = S.mul (st, x, y, z)
          val got = solveVars (st, [x, y, z])
          val expected =
            sortTuples
              (List.filter
                 (fn [xv, yv, zv] => IntInf.* (xv, yv) = zv | _ => false)
                 (cartesian [domList dx, domList dy, domList dz]))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propDivModOracle () =
    let
      val genCase = Gen.pair (Gen.pair (genSmallBoundedDom, genSmallBoundedDom),
                              Gen.pair (genSmallBoundedDom, genSmallBoundedDom))
    in
      Prop.forAllGen (genCase, fn _ => "divMod-case") (fn ((dx, dy), (dq, dr)) =>
        let
          val st = S.create ()
          val x = S.freshVar (st, dx)
          val y = S.freshVar (st, dy)
          val q = S.freshVar (st, dq)
          val r = S.freshVar (st, dr)
          val _ = S.divMod (st, x, y, q, r)
          val got = solveVars (st, [x, y, q, r])
          val expected =
            sortTuples
              (List.filter
                 (fn [xv, yv, qv, rv] => yv <> ii 0 andalso IntInf.divMod (xv, yv) = (qv, rv)
                   | _ => false)
                 (cartesian [domList dx, domList dy, domList dq, domList dr]))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propQuotRemOracle () =
    let
      val genCase = Gen.pair (Gen.pair (genSmallBoundedDom, genSmallBoundedDom),
                              Gen.pair (genSmallBoundedDom, genSmallBoundedDom))
    in
      Prop.forAllGen (genCase, fn _ => "quotRem-case") (fn ((dx, dy), (dq, dr)) =>
        let
          val st = S.create ()
          val x = S.freshVar (st, dx)
          val y = S.freshVar (st, dy)
          val q = S.freshVar (st, dq)
          val r = S.freshVar (st, dr)
          val _ = S.quotRem (st, x, y, q, r)
          val got = solveVars (st, [x, y, q, r])
          val expected =
            sortTuples
              (List.filter
                 (fn [xv, yv, qv, rv] => yv <> ii 0 andalso IntInf.quotRem (xv, yv) = (qv, rv)
                   | _ => false)
                 (cartesian [domList dx, domList dy, domList dq, domList dr]))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propAllDistinctOracle () =
    let
      val genDoms = Gen.listOf (Gen.intRange (2, 4)) (genSmallPosDom (1, 4))
    in
      Prop.forAllGen (genDoms, fn _ => "allDistinct-case") (fn doms =>
        let
          val st1 = S.create ()
          val vs1 = List.map (fn d => S.freshVar (st1, d)) doms
          val ok1 = S.allDistinct (st1, vs1)
          val got1 = solveVars (st1, vs1)

          val st2 = S.create ()
          val vs2 = List.map (fn d => S.freshVar (st2, d)) doms
          val _ = S.allDifferent (st2, vs2)
          val got2 = solveVars (st2, vs2)

          fun distinct [] = true
            | distinct (x :: xs) = not (List.exists (fn y => IntInf.compare (y, x) = EQUAL) xs) andalso distinct xs
          val expected = sortTuples (List.filter distinct (cartesian (List.map domList doms)))
          val gacOk =
            if List.null expected then not ok1
            else ok1 andalso checkGAC (st1, vs1, expected)
        in
          Prop.holds (got1 = expected andalso got2 = expected andalso gacOk)
        end)
    end

  fun propGccOracle () =
    let
      val genCase =
        Gen.triple
          (Gen.listOf (Gen.intRange (2, 3)) (genSmallPosDom (1, 3)),
           Gen.pair (genSmallPosDom (0, 3), genSmallPosDom (0, 3)),
           Gen.bool)
    in
      Prop.forAllGen (genCase, fn _ => "gcc-case") (fn (vDoms, (c1Dom, c2Dom), closed) =>
        let
          val st = S.create ()
          val vs = List.map (fn d => S.freshVar (st, d)) vDoms
          val c1 = S.freshVar (st, c1Dom)
          val c2 = S.freshVar (st, c2Dom)
          val _ = S.globalCardinality (st, vs, [(ii 1, c1), (ii 2, c2)], closed)
          val got = solveVars (st, vs @ [c1, c2])
          val n = List.length vs
          fun countOf (k, xs) = IntInf.fromInt (List.length (List.filter (fn x => IntInf.compare (x, k) = EQUAL) xs))
          fun checkSol sol =
            let
              val xVals = List.take (sol, n)
            in
              case List.drop (sol, n) of
                [k1, k2] =>
                  let val closedOk = not closed orelse List.all (fn x => x = ii 1 orelse x = ii 2) xVals
                  in closedOk andalso countOf (ii 1, xVals) = k1 andalso countOf (ii 2, xVals) = k2 end
              | _ => false
            end
          val expected =
            sortTuples (List.filter checkSol (cartesian (List.map domList (vDoms @ [c1Dom, c2Dom]))))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propElementOracle () =
    let
      val genCase =
        Gen.triple
          (genSmallPosDom (0, 4),
           Gen.listOf (Gen.return 3) (genSmallPosDom (1, 3)),
           genSmallPosDom (1, 3))
    in
      Prop.forAllGen (genCase, fn _ => "element-case") (fn (idxDom, arrDoms, valDom) =>
        let
          val st = S.create ()
          val idx = S.freshVar (st, idxDom)
          val arr = Vector.fromList (List.map (fn d => S.freshVar (st, d)) arrDoms)
          val v = S.freshVar (st, valDom)
          val _ = S.element (st, idx, arr, v)
          val vars = idx :: v :: Vector.foldr op:: [] arr
          val got = solveVars (st, vars)
          fun valid (i :: vv :: elems) =
                let val k = IntInf.toInt i
                in k >= 1 andalso k <= List.length elems andalso List.nth (elems, k - 1) = vv end
            | valid _ = false
          val expected =
            sortTuples (List.filter valid (cartesian (List.map domList (idxDom :: valDom :: arrDoms))))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propTuplesInOracle () =
    let
      val genTup = Gen.listOf (Gen.return 3) (Gen.map ii (Gen.intRange (1, 3)))
      val genCase =
        Gen.pair
          (Gen.listOf (Gen.return 3) (genSmallPosDom (1, 3)),
           Gen.listOf (Gen.intRange (0, 6)) genTup)
    in
      Prop.forAllGen (genCase, fn _ => "tuplesIn-case") (fn (doms, tups) =>
        let
          val st = S.create ()
          val vs = List.map (fn d => S.freshVar (st, d)) doms
          val ok = S.tuplesIn (st, [vs], tups)
          val got = solveVars (st, vs)
          val expected =
            sortTuples (List.filter (fn s => List.exists (fn t => t = s) tups)
                          (cartesian (List.map domList doms)))
          val gacOk =
            if List.null expected then not ok
            else ok andalso checkGAC (st, vs, expected)
        in
          Prop.holds (got = expected andalso gacOk)
        end)
    end

  fun propCumulativeOracle () =
    let
      val genTask =
        Gen.pair
          (Gen.pair (genSmallPosDom (0, 3), genSmallPosDom (0, 2)),
           genSmallPosDom (0, 2))
      val genCase =
        Gen.pair (Gen.triple (genTask, genTask, genTask), Gen.intRange (1, 3))
    in
      Prop.forAllGen (genCase, fn _ => "cumulative-case") (fn ((((s1d, d1d), h1d), ((s2d, d2d), h2d), ((s3d, d3d), h3d)), lim) =>
        let
          val st = S.create ()
          fun mkTask (sd, dd, hd) =
            let
              val s = S.freshVar (st, sd)
              val d = S.freshVar (st, dd)
              val e = S.freshVar (st, D.interval (fin 0, fin 10))
              val h = S.freshVar (st, hd)
            in
              {start = s, dur = d, end_ = e, height = h}
            end
          val t1 = mkTask (s1d, d1d, h1d)
          val t2 = mkTask (s2d, d2d, h2d)
          val t3 = mkTask (s3d, d3d, h3d)
          val limV = S.freshVar (st, D.singleton (ii lim))
          val _ = S.cumulative (st, [t1, t2, t3], limV)
          val vars = [#start t1, #dur t1, #height t1,
                      #start t2, #dur t2, #height t2,
                      #start t3, #dur t3, #height t3]
          val got = solveVars (st, vars)

          fun valid [s1, d1, h1, s2, d2, h2, s3, d3, h3] =
                let
                  val ts = [(s1, IntInf.+ (s1, d1), h1),
                            (s2, IntInf.+ (s2, d2), h2),
                            (s3, IntInf.+ (s3, d3), h3)]
                  fun checkTime t =
                    if t > 6 then true
                    else
                      let
                        val ti = ii t
                        val used =
                          List.foldl
                            (fn ((s, e, h), acc) =>
                               if IntInf.<= (s, ti) andalso IntInf.< (ti, e) then IntInf.+ (acc, h) else acc)
                            (ii 0) ts
                      in
                        IntInf.<= (used, ii lim) andalso checkTime (t + 1)
                      end
                in
                  checkTime 0
                end
            | valid _ = false

          val expected =
            sortTuples
              (List.filter valid
                 (cartesian (List.map domList [s1d, d1d, h1d, s2d, d2d, h2d, s3d, d3d, h3d])))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propCircuitOracle () =
    let
      val genDoms = Gen.listOf (Gen.return 4) (genSmallPosDom (1, 4))
    in
      Prop.forAllGen (genDoms, fn _ => "circuit-case") (fn doms =>
        let
          val st = S.create ()
          val vs = Vector.fromList (List.map (fn d => S.freshVar (st, d)) doms)
          val _ = S.circuit (st, vs)
          val vList = Vector.foldr op:: [] vs
          val got = solveVars (st, vList)
          fun isHamiltonian sol =
            let
              val vec = Vector.fromList (List.map (fn x => IntInf.toInt x - 1) sol)
              val n = Vector.length vec
              val seen = Array.array (n, false)
              fun walk (cur, steps) =
                if steps = n then cur = 0
                else if Array.sub (seen, cur) then false
                else (Array.update (seen, cur, true); walk (Vector.sub (vec, cur), steps + 1))
            in
              walk (0, 0)
            end
          val expected =
            sortTuples (List.filter isHamiltonian (cartesian (List.map domList doms)))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propAutomatonOracle () =
    let
      val genTrans =
        Gen.listOf (Gen.intRange (1, 8))
          (Gen.triple (Gen.intRange (0, 2), Gen.map ii (Gen.intRange (0, 2)), Gen.intRange (0, 2)))
      val genCase =
        Gen.triple
          (Gen.listOf (Gen.return 3) (genSmallPosDom (0, 2)),
           Gen.listOf (Gen.intRange (1, 2)) (Gen.intRange (0, 2)),
           genTrans)
    in
      Prop.forAllGen (genCase, fn _ => "automaton-case") (fn (doms, accepts, trans) =>
        let
          val st = S.create ()
          val vs = List.map (fn d => S.freshVar (st, d)) doms
          val ok = S.automaton (st, vs, 0, accepts, trans)
          val got = solveVars (st, vs)
          fun accepted (q, []) = List.exists (fn a => a = q) accepts
            | accepted (q, sym :: rest) =
                List.exists (fn (q1, s, q2) => q1 = q andalso s = sym andalso accepted (q2, rest)) trans
          val expected =
            sortTuples (List.filter (fn sol => accepted (0, sol)) (cartesian (List.map domList doms)))
          val gacOk =
            if List.null expected then not ok
            else ok andalso checkGAC (st, vs, expected)
        in
          Prop.holds (got = expected andalso gacOk)
        end)
    end

  fun propLexChainOracle () =
    let
      val genRow = Gen.listOf (Gen.return 2) (genSmallPosDom (0, 2))
      val genCase = Gen.triple (genRow, genRow, genRow)
    in
      Prop.forAllGen (genCase, fn _ => "lexChain-case") (fn (r1d, r2d, r3d) =>
        let
          val st = S.create ()
          val r1 = List.map (fn d => S.freshVar (st, d)) r1d
          val r2 = List.map (fn d => S.freshVar (st, d)) r2d
          val r3 = List.map (fn d => S.freshVar (st, d)) r3d
          val _ = S.lexChain (st, [r1, r2, r3])
          val allVars = r1 @ r2 @ r3
          val got = solveVars (st, allVars)
          fun lexLe (xs, ys) = compareTuple (xs, ys) <> GREATER
          fun valid [a1, a2, b1, b2, c1, c2] =
                lexLe ([a1, a2], [b1, b2]) andalso lexLe ([b1, b2], [c1, c2])
            | valid _ = false
          val expected =
            sortTuples (List.filter valid (cartesian (List.map domList (r1d @ r2d @ r3d))))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propReifyAndTrailOracle () =
    let
      val genCase =
        Gen.triple
          (Gen.pair (genSmallBoundedDom, genSmallBoundedDom),
           Gen.pair (genRel, Gen.intRange (~4, 4)),
           Gen.intRange (0, 1))
    in
      Prop.forAllGen (genCase, fn _ => "reify-case") (fn ((dx, dy), (r, rhs), bMode) =>
        let
          val st = S.create ()
          val x = S.freshVar (st, dx)
          val y = S.freshVar (st, dy)
          val b = S.freshVar (st, D.interval (fin 0, fin 1))
          val cp = S.checkpoint st
          (* Post reifyLinear, solve, then restore and check exact original state *)
          val _ = S.reifyLinear (st, b, [(ii 1, x), (ii ~1, y)], r, ii rhs)
          val got1 = solveVars (st, [x, y, b])
          val () = S.restore (st, cp)
          val trailRestored =
            D.equal (S.domain (st, x), dx)
            andalso D.equal (S.domain (st, y), dy)
            andalso S.degree (st, x) = 0
            andalso S.degree (st, y) = 0
          (* Also check generic reify with exact same expected set *)
          val negR =
            case r of
              S.Eq => S.Neq | S.Neq => S.Eq | S.Lt => S.Ge
            | S.Le => S.Gt | S.Gt => S.Le | S.Ge => S.Lt
          val _ = S.reify (st, b,
            fn s => S.linear (s, [(ii 1, x), (ii ~1, y)], r, ii rhs),
            fn s => S.linear (s, [(ii 1, x), (ii ~1, y)], negR, ii rhs))
          val _ = ignore bMode
          val got2 = solveVars (st, [x, y, b])
          val expected =
            sortTuples
              (List.filter
                 (fn [xv, yv, bv] =>
                    let val cond = evalRel (r, IntInf.- (xv, yv), ii rhs)
                    in (bv = ii 1) = cond end
                   | _ => false)
                 (cartesian [domList dx, domList dy, [ii 0, ii 1]]))
        in
          Prop.holds (trailRestored andalso got1 = expected andalso got2 = expected)
        end)
    end

  fun propAbsAndSquareOracle () =
    let
      val genCase = Gen.pair (genSmallBoundedDom, genSmallBoundedDom)
    in
      Prop.forAllGen (genCase, showPair) (fn (dx, dy) =>
        let
          val st1 = S.create ()
          val x1 = S.freshVar (st1, dx)
          val y1 = S.freshVar (st1, dy)
          val _ = S.absVal (st1, x1, y1)
          val gotAbs = solveVars (st1, [x1, y1])
          val expAbs =
            sortTuples
              (List.filter (fn [xv, yv] => IntInf.abs xv = yv | _ => false)
                 (cartesian [domList dx, domList dy]))

          val st2 = S.create ()
          val x2 = S.freshVar (st2, dx)
          val z2 = S.freshVar (st2, dy)
          val _ = S.mul (st2, x2, x2, z2)
          val gotSq = solveVars (st2, [x2, z2])
          val expSq =
            sortTuples
              (List.filter (fn [xv, zv] => IntInf.* (xv, xv) = zv | _ => false)
                 (cartesian [domList dx, domList dy]))
        in
          Prop.holds (gotAbs = expAbs andalso gotSq = expSq)
        end)
    end

  fun propBooleansAndReifyDomOracle () =
    let
      val genBoolDom = genSmallPosDom (0, 1)
      val genCase =
        Gen.pair
          (Gen.triple (genBoolDom, genBoolDom, genBoolDom),
           Gen.pair (genSmallBoundedDom, genSmallBoundedDom))
    in
      Prop.forAllGen (genCase, fn _ => "booleans-case") (fn ((dr, dx, dy), (domX, target)) =>
        let
          fun checkOp (postOp, pred) =
            let
              val st = S.create ()
              val r = S.freshVar (st, dr)
              val x = S.freshVar (st, dx)
              val y = S.freshVar (st, dy)
              val _ = postOp (st, r, x, y)
              val got = solveVars (st, [r, x, y])
              val exp =
                sortTuples
                  (List.filter
                     (fn [rv, xv, yv] => pred (rv = ii 1, xv = ii 1, yv = ii 1) | _ => false)
                     (cartesian [domList dr, domList dx, domList dy]))
            in
              got = exp
            end
          val okAnd = checkOp (S.boolAnd, fn (r, x, y) => r = (x andalso y))
          val okOr = checkOp (S.boolOr, fn (r, x, y) => r = (x orelse y))
          val okXor = checkOp (S.boolXor, fn (r, x, y) => r = (x <> y))
          val okImp = checkOp (S.boolImp, fn (r, x, y) => r = ((not x) orelse y))
          val okEquiv = checkOp (S.boolEquiv, fn (r, x, y) => r = (x = y))

          val stN = S.create ()
          val nx = S.freshVar (stN, dx)
          val ny = S.freshVar (stN, dy)
          val _ = S.boolNot (stN, nx, ny)
          val gotNot = solveVars (stN, [nx, ny])
          val expNot =
            sortTuples
              (List.filter (fn [xv, yv] => (xv = ii 1) <> (yv = ii 1) | _ => false)
                 (cartesian [domList dx, domList dy]))

          val stD = S.create ()
          val b = S.freshVar (stD, dr)
          val x = S.freshVar (stD, domX)
          val _ = S.reifyDomain (stD, b, x, target)
          val gotDom = solveVars (stD, [b, x])
          val expDom =
            sortTuples
              (List.filter (fn [bv, xv] => (bv = ii 1) = D.member (target, xv) | _ => false)
                 (cartesian [domList dr, domList domX]))
        in
          Prop.holds (okAnd andalso okOr andalso okXor andalso okImp andalso okEquiv
                      andalso gotNot = expNot andalso gotDom = expDom)
        end)
    end

  fun propSearchHeuristicsAndOptOracle () =
    let
      val genCase =
        Gen.pair
          (Gen.triple (genSmallBoundedDom, genSmallBoundedDom, genSmallBoundedDom),
           Gen.triple (Gen.intRange (~2, 2), Gen.intRange (~2, 2), Gen.intRange (~2, 2)))
      val sels = [S.Leftmost, S.FirstFail, S.FirstFailConstrained, S.MinBound, S.MaxBound]
      val ords = [S.Up, S.Down, S.Bisect]
    in
      Prop.forAllGen (genCase, fn _ => "search-opt-case") (fn ((d1, d2, d3), (w1, w2, w3)) =>
        let
          val st = S.create ()
          val v1 = S.freshVar (st, d1)
          val v2 = S.freshVar (st, d2)
          val v3 = S.freshVar (st, d3)
          val objV = S.freshVar (st, D.universal)
          val _ = S.allDifferent (st, [v1, v2, v3])
          val _ = S.linear (st, [(ii w1, v1), (ii w2, v2), (ii w3, v3), (ii ~1, objV)], S.Eq, ii 0)
          val vars = [v1, v2, v3]

          fun runCfg (sel, ord) =
            let
              val sols = ref []
              val () =
                S.label (st, {vars = vars, sel = sel, ord = ord, obj = S.NoObj})
                  (fn sol => (sols := List.map #2 sol :: !sols; true))
            in
              sortTuples (!sols)
            end

          val base = runCfg (S.Leftmost, S.Up)
          val allModesMatch =
            List.all (fn sel => List.all (fn ord => runCfg (sel, ord) = base) ords) sels

          fun objOf [x1, x2, x3] = IntInf.+ (IntInf.+ (IntInf.* (ii w1, x1), IntInf.* (ii w2, x2)), IntInf.* (ii w3, x3))
            | objOf _ = ii 0

          fun lastOpt objSpec =
            let
              val last = ref NONE
              val () =
                S.label (st, {vars = vars, sel = S.FirstFailConstrained, ord = S.Bisect, obj = objSpec})
                  (fn sol => (last := SOME (objOf (List.map #2 sol)); true))
            in
              !last
            end

          val minGot = lastOpt (S.Minimize objV)
          val maxGot = lastOpt (S.Maximize objV)
          val (minExp, maxExp) =
            case List.map objOf base of
              [] => (NONE, NONE)
            | x :: xs =>
                (SOME (List.foldl (fn (a, b) => if IntInf.< (a, b) then a else b) x xs),
                 SOME (List.foldl (fn (a, b) => if IntInf.> (a, b) then a else b) x xs))
        in
          Prop.holds (allModesMatch andalso minGot = minExp andalso maxGot = maxExp)
        end)
    end

  (* ---- 3. Pillar 0 M2 Properties: FdDomain ext, AffineRelation, CP Oracles ---- *)

  fun propDomainOrToolsLaws () =
    let
      val genCase =
        Gen.triple
          (Gen.pair (genDomain, genDomain),
           Gen.intRange (1, 4),
           Gen.intRange (~4, 4))
    in
      Prop.forAllGen (genCase, fn _ => "domain-ortools-case") (fn ((a, b), maxK, cInt) =>
        let
          val c = if cInt = 0 then ii 1 else ii cInt
          val simp = D.simplifyUsingDomain (a, b)
          val relx = D.relaxMaxIntervals (maxK, a)
          val invM = D.inverseMul (a, c)
          val contM = D.continuousMul (a, ii cInt)
          val flatOk =
            case D.toFlatIntervals a of
              NONE => not (D.isBounded a)
            | SOME xs => D.isBounded a andalso D.equal (D.fromFlatIntervals xs, a)
          val simpOk =
            isCanonical simp
            andalso D.subset (a, simp)
            andalso D.equal (D.inter (simp, b), D.inter (a, b))
            andalso List.length (D.intervals simp) <= List.length (D.intervals a)
          val relxOk =
            isCanonical relx
            andalso D.subset (a, relx)
            andalso List.length (D.intervals relx) <= maxK
          val probeXs = List.tabulate (31, fn i => ii (i - 15))
          val invOk =
            isCanonical invM
            andalso List.all (fn x => D.member (invM, x) = D.member (a, IntInf.* (c, x))) probeXs
          val contOk =
            isCanonical contM
            andalso List.all (fn x => if D.member (a, x) then D.member (contM, IntInf.* (ii cInt, x)) else true) probeXs
        in
          Prop.holds (flatOk andalso simpOk andalso relxOk andalso invOk andalso contOk)
        end)
    end

  fun propAffineRelationSound () =
    let
      val genStep =
        Gen.pair
          (Gen.pair (Gen.intRange (0, 5), Gen.intRange (0, 5)),
           Gen.pair (Gen.elements (Vector.fromList [~3, ~2, ~1, 1, 2, 3]), Gen.intRange (~5, 5)))
      val genCase =
        Gen.pair
          (Gen.listOf (Gen.intRange (1, 8)) genStep,
           Gen.listOf (Gen.return 6) (Gen.intRange (~10, 10)))
    in
      Prop.forAllGen (genCase, fn _ => "affine-case") (fn (steps, rootVals) =>
        let
          val rvVec = Vector.fromList (List.map ii rootVals)
          fun evalRel (rel, x) =
            let val {representative, coeff, offset} = AR.get (x, rel)
            in IntInf.+ (IntInf.* (coeff, Vector.sub (rvVec, representative)), offset) end
          fun run ([], rel, okAcc) = (rel, okAcc)
            | run (((x, y), (cInt, oInt)) :: rest, rel, okAcc) =
                let
                  val c = ii cInt
                  val off = ii oInt
                in
                  case AR.tryAdd (x, y, c, off) rel of
                    AR.Added rel' =>
                      let val eqOk = evalRel (rel', x) = IntInf.+ (IntInf.* (c, evalRel (rel', y)), off)
                      in run (rest, rel', okAcc andalso eqOk) end
                  | AR.AlreadyImplied =>
                      let val eqOk = evalRel (rel, x) = IntInf.+ (IntInf.* (c, evalRel (rel, y)), off)
                      in run (rest, rel, okAcc andalso eqOk) end
                  | AR.Conflicting => run (rest, rel, okAcc)
                end
          val (finalRel, stepsOk) = run (steps, AR.empty, true)
          val allR = AR.allRelations finalRel
          fun strictlyAsc ((a, _) :: (rest as (b, _) :: _)) = a < b andalso strictlyAsc rest
            | strictlyAsc _ = true
          val allMatch =
            List.length allR = AR.numRelations finalRel
            andalso strictlyAsc allR
            andalso List.all (fn (v, r) => r = AR.get (v, finalRel) andalso #representative r <> v) allR
        in
          Prop.holds (stepsOk andalso allMatch)
        end)
    end

  fun propInverseOracle () =
    let
      val genDoms = Gen.listOf (Gen.return 3) (genSmallPosDom (0, 2))
    in
      Prop.forAllGen (Gen.pair (genDoms, genDoms), fn _ => "inverse-case") (fn (fDoms, invDoms) =>
        let
          val st = S.create ()
          val f = Vector.fromList (List.map (fn d => S.freshVar (st, d)) fDoms)
          val inv = Vector.fromList (List.map (fn d => S.freshVar (st, d)) invDoms)
          val ok = S.inverse (st, f, inv)
          val vars = Vector.foldr op:: [] f @ Vector.foldr op:: [] inv
          val got = solveVars (st, vars)
          fun valid [f0, f1, f2, i0, i1, i2] =
                let
                  val fv = Vector.fromList (List.map IntInf.toInt [f0, f1, f2])
                  val iv = Vector.fromList (List.map IntInf.toInt [i0, i1, i2])
                  fun chk j =
                    if j >= 3 then true
                    else
                      let val k = Vector.sub (fv, j)
                      in k >= 0 andalso k < 3 andalso Vector.sub (iv, k) = j andalso chk (j + 1) end
                  fun chk2 j =
                    if j >= 3 then true
                    else
                      let val k = Vector.sub (iv, j)
                      in k >= 0 andalso k < 3 andalso Vector.sub (fv, k) = j andalso chk2 (j + 1) end
                in
                  chk 0 andalso chk2 0
                end
            | valid _ = false
          val expected =
            sortTuples (List.filter valid (cartesian (List.map domList (fDoms @ invDoms))))
          val gacOk =
            if List.null expected then not ok
            else ok andalso checkGAC (st, vars, expected)
        in
          Prop.holds (got = expected andalso gacOk)
        end)
    end

  fun propTableNegatedOracle () =
    let
      val genTup = Gen.listOf (Gen.return 3) (Gen.map ii (Gen.intRange (1, 3)))
      val genCase =
        Gen.pair
          (Gen.listOf (Gen.return 3) (genSmallPosDom (1, 3)),
           Gen.listOf (Gen.intRange (0, 8)) genTup)
    in
      Prop.forAllGen (genCase, fn _ => "tableNegated-case") (fn (doms, forb) =>
        let
          val st = S.create ()
          val vs = List.map (fn d => S.freshVar (st, d)) doms
          val ok = S.tableNegated (st, vs, forb)
          val got = solveVars (st, vs)
          val expected =
            sortTuples (List.filter (fn s => not (List.exists (fn t => t = s) forb))
                          (cartesian (List.map domList doms)))
          val gacOk =
            if List.null expected then not ok
            else ok andalso checkGAC (st, vs, expected)
        in
          Prop.holds (got = expected andalso gacOk)
        end)
    end

  fun propDiffnOracle () =
    let
      val genRect =
        Gen.pair
          (Gen.pair (genSmallPosDom (0, 3), genSmallPosDom (0, 2)),
           Gen.pair (genSmallPosDom (0, 3), genSmallPosDom (0, 2)))
    in
      Prop.forAllGen (Gen.triple (genRect, genRect, genRect), fn _ => "diffn-case") (fn (r1d, r2d, r3d) =>
        let
          val st = S.create ()
          fun mk ((xd, dxd), (yd, dyd)) =
            {x = S.freshVar (st, xd), dx = S.freshVar (st, dxd),
             y = S.freshVar (st, yd), dy = S.freshVar (st, dyd)}
          val r1 = mk r1d val r2 = mk r2d val r3 = mk r3d
          val _ = S.diffn (st, [r1, r2, r3])
          val vars = [#x r1, #dx r1, #y r1, #dy r1,
                      #x r2, #dx r2, #y r2, #dy r2,
                      #x r3, #dx r3, #y r3, #dy r3]
          val got = solveVars (st, vars)
          fun disj ((x1, dx1, y1, dy1), (x2, dx2, y2, dy2)) =
            dx1 = ii 0 orelse dy1 = ii 0 orelse dx2 = ii 0 orelse dy2 = ii 0
            orelse IntInf.<= (IntInf.+ (x1, dx1), x2)
            orelse IntInf.<= (IntInf.+ (x2, dx2), x1)
            orelse IntInf.<= (IntInf.+ (y1, dy1), y2)
            orelse IntInf.<= (IntInf.+ (y2, dy2), y1)
          fun valid [x1, dx1, y1, dy1, x2, dx2, y2, dy2, x3, dx3, y3, dy3] =
                let val a = (x1, dx1, y1, dy1) val b = (x2, dx2, y2, dy2) val c = (x3, dx3, y3, dy3)
                in disj (a, b) andalso disj (a, c) andalso disj (b, c) end
            | valid _ = false
          val allDoms =
            let fun flat ((xd, dxd), (yd, dyd)) = [xd, dxd, yd, dyd]
            in flat r1d @ flat r2d @ flat r3d end
          val expected = sortTuples (List.filter valid (cartesian (List.map domList allDoms)))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propPackOracle () =
    let
      val genCase =
        Gen.triple
          (Gen.listOf (Gen.return 3) (genSmallPosDom (0, 2)),
           Gen.listOf (Gen.return 3) (Gen.intRange (~2, 3)),
           Gen.pair (genSmallPosDom (~2, 6), genSmallPosDom (~2, 6)))
    in
      Prop.forAllGen (genCase, fn _ => "pack-case") (fn (bDoms, wsInt, (l0d, l1d)) =>
        let
          val ws = Vector.fromList (List.map ii wsInt)
          val st = S.create ()
          val bs = Vector.fromList (List.map (fn d => S.freshVar (st, d)) bDoms)
          val l0 = S.freshVar (st, l0d)
          val l1 = S.freshVar (st, l1d)
          val _ = S.pack (st, {bins = bs, weights = ws, loads = Vector.fromList [l0, l1]})
          val vars = Vector.foldr op:: [] bs @ [l0, l1]
          val got = solveVars (st, vars)
          fun valid [b0, b1, b2, lv0, lv1] =
                let
                  val bList = [b0, b1, b2]
                  val inRange = List.all (fn b => IntInf.>= (b, ii 0) andalso IntInf.<= (b, ii 1)) bList
                  fun binSum target =
                    List.foldl
                      (fn ((b, w), acc) => if b = target then IntInf.+ (acc, w) else acc)
                      (ii 0)
                      [(b0, Vector.sub (ws, 0)), (b1, Vector.sub (ws, 1)), (b2, Vector.sub (ws, 2))]
                in
                  inRange andalso binSum (ii 0) = lv0 andalso binSum (ii 1) = lv1
                end
            | valid _ = false
          val expected =
            sortTuples (List.filter valid (cartesian (List.map domList (bDoms @ [l0d, l1d]))))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propReservoirOracle () =
    let
      val genEv =
        Gen.triple (genSmallPosDom (0, 3), Gen.intRange (~3, 3), genSmallPosDom (0, 1))
      val genCase =
        Gen.pair
          (Gen.triple (genEv, genEv, genEv),
           Gen.pair (Gen.intRange (~2, 0), Gen.intRange (0, 4)))
    in
      Prop.forAllGen (genCase, fn _ => "reservoir-case") (fn (((t1d, c1, a1d), (t2d, c2, a2d), (t3d, c3, a3d)), (lo, hi)) =>
        let
          val st = S.create ()
          val t1 = S.freshVar (st, t1d) val a1 = S.freshVar (st, a1d)
          val t2 = S.freshVar (st, t2d) val a2 = S.freshVar (st, a2d)
          val t3 = S.freshVar (st, t3d) val a3 = S.freshVar (st, a3d)
          val _ = S.reservoir (st, {minLevel = ii lo, maxLevel = ii hi,
                                    events = [{time = t1, change = ii c1, active = SOME a1},
                                              {time = t2, change = ii c2, active = SOME a2},
                                              {time = t3, change = ii c3, active = NONE}]})
          val vars = [t1, a1, t2, a2, t3]
          val got = solveVars (st, vars)
          fun valid [tv1, av1, tv2, av2, tv3] =
                let
                  val evs = [(tv1, if av1 = ii 1 then ii c1 else ii 0),
                             (tv2, if av2 = ii 1 then ii c2 else ii 0),
                             (tv3, ii c3)]
                  fun checkT t =
                    if t > 3 then true
                    else
                      let
                        val ti = ii t
                        val lvl =
                          List.foldl (fn ((et, ec), acc) => if IntInf.<= (et, ti) then IntInf.+ (acc, ec) else acc)
                            (ii 0) evs
                      in
                        IntInf.>= (lvl, ii lo) andalso IntInf.<= (lvl, ii hi) andalso checkT (t + 1)
                      end
                in
                  checkT 0
                end
            | valid _ = false
          val expected =
            sortTuples (List.filter valid (cartesian (List.map domList [t1d, a1d, t2d, a2d, t3d])))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propCountOracle () =
    let
      val genCase =
        Gen.triple
          (Gen.listOf (Gen.return 3) (genSmallPosDom (0, 2)),
           Gen.intRange (0, 2),
           genSmallPosDom (0, 3))
    in
      Prop.forAllGen (genCase, fn _ => "count-case") (fn (doms, targetInt, cntDom) =>
        let
          val target = ii targetInt
          val st = S.create ()
          val vs = List.map (fn d => S.freshVar (st, d)) doms
          val c = S.freshVar (st, cntDom)
          val ok = S.count (st, vs, target, c)
          val vars = vs @ [c]
          val got = solveVars (st, vars)
          fun valid [x0, x1, x2, cv] =
                let
                  val cnt =
                    IntInf.fromInt (List.length (List.filter (fn x => x = target) [x0, x1, x2]))
                in
                  cnt = cv
                end
            | valid _ = false
          val expected =
            sortTuples (List.filter valid (cartesian (List.map domList (doms @ [cntDom]))))
          val gacOk =
            if List.null expected then not ok
            else ok andalso checkGAC (st, vars, expected)
        in
          Prop.holds (got = expected andalso gacOk)
        end)
    end

  fun propDeviationOracle () =
    let
      val genCase =
        Gen.triple
          (Gen.listOf (Gen.return 3) (genSmallPosDom (~2, 2)),
           genSmallPosDom (~4, 4),
           genSmallPosDom (0, 12))
    in
      Prop.forAllGen (genCase, fn _ => "deviation-case") (fn (doms, sumDom, devDom) =>
        let
          val st = S.create ()
          val vs = List.map (fn d => S.freshVar (st, d)) doms
          val sv = S.freshVar (st, sumDom)
          val dv = S.freshVar (st, devDom)
          val _ = S.deviation (st, vs, sv, dv)
          val vars = vs @ [sv, dv]
          val got = solveVars (st, vars)
          fun valid [x0, x1, x2, s, d] =
                let
                  val sAct = IntInf.+ (IntInf.+ (x0, x1), x2)
                  val devAct =
                    IntInf.+
                      (IntInf.+ (IntInf.abs (IntInf.- (IntInf.* (ii 3, x0), s)),
                                 IntInf.abs (IntInf.- (IntInf.* (ii 3, x1), s))),
                       IntInf.abs (IntInf.- (IntInf.* (ii 3, x2), s)))
                in
                  sAct = s andalso IntInf.<= (devAct, d) andalso IntInf.>= (d, ii 0)
                end
            | valid _ = false
          val expected =
            sortTuples (List.filter valid (cartesian (List.map domList (doms @ [sumDom, devDom]))))
        in
          Prop.holds (got = expected)
        end)
    end

  fun propAllDiffExcept0Oracle () =
    let
      val genDoms = Gen.listOf (Gen.intRange (2, 4)) (genSmallPosDom (0, 3))
    in
      Prop.forAllGen (genDoms, fn _ => "allDiffExcept0-case") (fn doms =>
        let
          val st = S.create ()
          val vs = List.map (fn d => S.freshVar (st, d)) doms
          val ok = S.allDifferentExcept0 (st, vs)
          val got = solveVars (st, vs)
          fun valid [] = true
            | valid (x :: xs) =
                (x = ii 0 orelse not (List.exists (fn y => IntInf.compare (y, x) = EQUAL) xs))
                andalso valid xs
          val expected =
            sortTuples (List.filter valid (cartesian (List.map domList doms)))
          val gacOk =
            if List.null expected then not ok
            else ok andalso checkGAC (st, vs, expected)
        in
          Prop.holds (got = expected andalso gacOk)
        end)
    end

  val tests =
    Test.describe "fd/props"
      [Test.property "domain/canonical" propDomainCanonical,
       Test.property "domain/boolean-algebra" propDomainBooleanAlgebra,
       Test.property "domain/arithmetic-sound" propDomainArithSound,
       Test.property "domain/ortools-laws" propDomainOrToolsLaws,
       Test.property "affine-relation/sound" propAffineRelationSound,
       Test.property "solver/linear-oracle" propLinearOracle,
       Test.property "solver/mul-oracle" propMulOracle,
       Test.property "solver/divMod-oracle" propDivModOracle,
       Test.property "solver/quotRem-oracle" propQuotRemOracle,
       Test.property "solver/abs-and-square-oracle" propAbsAndSquareOracle,
       Test.property "solver/booleans-and-reifyDom-oracle" propBooleansAndReifyDomOracle,
       Test.property "solver/allDistinct-oracle-gac" propAllDistinctOracle,
       Test.property "solver/allDiffExcept0-oracle-gac" propAllDiffExcept0Oracle,
       Test.property "solver/gcc-oracle" propGccOracle,
       Test.property "solver/count-oracle-gac" propCountOracle,
       Test.property "solver/element-oracle" propElementOracle,
       Test.property "solver/inverse-oracle-gac" propInverseOracle,
       Test.property "solver/tuplesIn-oracle-gac" propTuplesInOracle,
       Test.property "solver/tableNegated-oracle-gac" propTableNegatedOracle,
       Test.property "solver/cumulative-oracle" propCumulativeOracle,
       Test.property "solver/diffn-oracle" propDiffnOracle,
       Test.property "solver/pack-oracle" propPackOracle,
       Test.property "solver/reservoir-oracle" propReservoirOracle,
       Test.property "solver/deviation-oracle" propDeviationOracle,
       Test.property "solver/circuit-oracle" propCircuitOracle,
       Test.property "solver/automaton-oracle-gac" propAutomatonOracle,
       Test.property "solver/lexChain-oracle" propLexChainOracle,
       Test.property "solver/reify-and-trail-oracle" propReifyAndTrailOracle,
       Test.property "solver/search-heuristics-and-opt-oracle" propSearchHeuristicsAndOptOracle]
end

structure FdPropsMain = Main (struct val name = "fd/props" val tests = FdProps.tests end)
val () = FdPropsMain.main ()
