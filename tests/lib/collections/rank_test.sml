(* libraries: test/unit *)
(* Unit, edge-case, and randomized property tests for Rank (lib/collections):
   orderBy, orderReal, rankBy, rankReal (all 5 tie rules), isValidPerm,
   invertPerm, applyPerm, and applyPermInPlace. *)
structure RankTest =
struct
  val check = Expect.that

  fun raisesDomain f = (ignore (f ()); false) handle Domain => true | _ => false

  fun intVecToList (v : int vector) : int list = Vector.foldr (op ::) [] v
  fun arrToList (a : 'a array) : 'a list = Array.foldr (op ::) [] a

  fun sameRealVec (a : real vector, b : real vector) : bool =
    Vector.length a = Vector.length b
    andalso
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else Real.== (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun realVecEqList (v : real vector, xs : real list) : bool =
    sameRealVec (v, Vector.fromList xs)

  val allTies : Rank.tie_method list =
    [Rank.Average, Rank.Min, Rank.Max, Rank.Dense, Rank.Ordinal]

  val nanVal : real = 0.0 / 0.0
  val negNanVal : real = Real.~ nanVal
  val negZero : real = Real.~ 0.0

  (* ---- 1. Empty and singleton inputs ---- *)

  fun testEmptyAndSingleton () =
    let
      val emptyInt : int vector = Vector.fromList []
      val emptyReal : real vector = Vector.fromList []
      val singleInt = Vector.fromList [42]
      val singleReal = Vector.fromList [~3.5]
      val emptyArr : int array = Array.fromList []
      val singleArr = Array.fromList ["only"]
      val () = Rank.applyPermInPlace (Vector.fromList [], emptyArr)
      val () = Rank.applyPermInPlace (Vector.fromList [0], singleArr)
    in
      check ("empty orderBy/orderReal",
             intVecToList (Rank.orderBy Int.compare emptyInt) = []
             andalso intVecToList (Rank.orderReal emptyReal) = []);
      check ("singleton orderBy/orderReal",
             intVecToList (Rank.orderBy Int.compare singleInt) = [0]
             andalso intVecToList (Rank.orderReal singleReal) = [0]);
      check ("empty rankBy/rankReal all ties",
             List.all (fn t =>
               realVecEqList (Rank.rankBy t Int.compare emptyInt, [])
               andalso realVecEqList (Rank.rankReal t emptyReal, [])) allTies);
      check ("singleton rankBy/rankReal all ties",
             List.all (fn t =>
               realVecEqList (Rank.rankBy t Int.compare singleInt, [1.0])
               andalso realVecEqList (Rank.rankReal t singleReal, [1.0])) allTies);
      check ("empty & singleton perms",
             Rank.isValidPerm emptyInt
             andalso Rank.isValidPerm (Vector.fromList [0])
             andalso intVecToList (Rank.invertPerm emptyInt) = []
             andalso intVecToList (Rank.invertPerm (Vector.fromList [0])) = [0]
             andalso intVecToList (Rank.applyPerm (emptyInt, emptyInt)) = []
             andalso intVecToList (Rank.applyPerm (Vector.fromList [0], singleInt)) = [42]
             andalso arrToList emptyArr = []
             andalso arrToList singleArr = ["only"])
    end

  (* ---- 2. orderBy and stability ---- *)

  fun testOrderBy () =
    let
      fun cmpFst ((a, _), (b, _)) = Int.compare (a, b)
      fun cmpDesc (a, b) = Int.compare (b, a)

      val already = Vector.fromList [1, 2, 2, 3, 5]
      val revVec = Vector.fromList [5, 4, 3, 2, 1]
      val tiesSmall = Vector.fromList [30, 10, 20, 20, 20, 40]
      val allEq = Vector.fromList [7, 7, 7, 7, 7]

      (* Stability above ArraySort insertion cutoff (200 elements) *)
      val taggedList = List.tabulate (200, fn i => ((i * 37) mod 13, i))
      val vTagged = Vector.fromList taggedList
      val pTagged = Rank.orderBy cmpFst vTagged
      val reordered = Rank.applyPerm (pTagged, vTagged)
      val expected = VectorSort.sort cmpFst vTagged
      fun checkStable i =
        if i + 1 >= Vector.length pTagged then true
        else
          let
            val i1 = Vector.sub (pTagged, i)
            val i2 = Vector.sub (pTagged, i + 1)
            val (k1, t1) = Vector.sub (vTagged, i1)
            val (k2, t2) = Vector.sub (vTagged, i2)
          in
            (k1 < k2 orelse (k1 = k2 andalso i1 < i2 andalso t1 < t2))
            andalso checkStable (i + 1)
          end

      (* Descending comparator stability *)
      val descTies = Vector.fromList [1, 3, 2, 3, 1, 2]
      val pDesc = Rank.orderBy cmpDesc descTies
    in
      check ("already sorted & reversed & all equal",
             intVecToList (Rank.orderBy Int.compare already) = [0, 1, 2, 3, 4]
             andalso intVecToList (Rank.orderBy Int.compare revVec) = [4, 3, 2, 1, 0]
             andalso intVecToList (Rank.orderBy Int.compare tiesSmall) = [1, 2, 3, 4, 0, 5]
             andalso intVecToList (Rank.orderBy Int.compare allEq) = [0, 1, 2, 3, 4]);
      check ("200-element stability & VectorSort agreement",
             Rank.isValidPerm pTagged
             andalso checkStable 0
             andalso Vector.foldr (op ::) [] reordered = Vector.foldr (op ::) [] expected);
      check ("descending stability",
             intVecToList pDesc = [1, 3, 2, 5, 0, 4])
    end

  (* ---- 3. orderReal: negatives, -0.0/+0.0, infinities, NaN ---- *)

  fun testOrderReal () =
    let
      val z1 = Vector.fromList [negZero, 0.0]
      val z2 = Vector.fromList [0.0, negZero]
      val mixed = Vector.fromList [1.5, negZero, ~2.5, 0.0, ~2.5, negZero, Real.posInf, Real.negInf]
      val infTies = Vector.fromList [Real.posInf, Real.negInf, 0.0, Real.posInf, Real.negInf]
      val subnormals = Vector.fromList [Real.minPos, ~Real.minPos, 0.0, Real.maxFinite, ~Real.maxFinite]
    in
      check ("IEEE fixtures valid", Real.isNan nanVal andalso Real.isNan negNanVal andalso Real.signBit negZero);
      check ("-0.0 and +0.0 stability both orders",
             intVecToList (Rank.orderReal z1) = [0, 1]
             andalso intVecToList (Rank.orderReal z2) = [0, 1]);
      check ("mixed negatives, zeros, ties, infinities",
             intVecToList (Rank.orderReal mixed) = [7, 2, 4, 1, 3, 5, 0, 6]
             andalso intVecToList (Rank.orderReal infTies) = [1, 4, 2, 0, 3]
             andalso intVecToList (Rank.orderReal subnormals) = [4, 1, 2, 0, 3]);
      check ("orderReal raises Domain on NaN",
             raisesDomain (fn () => Rank.orderReal (Vector.fromList [nanVal]))
             andalso raisesDomain (fn () => Rank.orderReal (Vector.fromList [negNanVal]))
             andalso raisesDomain (fn () => Rank.orderReal (Vector.fromList [nanVal, 1.0, 2.0]))
             andalso raisesDomain (fn () => Rank.orderReal (Vector.fromList [1.0, nanVal, 2.0]))
             andalso raisesDomain (fn () => Rank.orderReal (Vector.fromList [1.0, 2.0, nanVal])))
    end

  (* ---- 4. rankBy and rankReal for all 5 tie rules ---- *)

  fun testRankAllTieRules () =
    let
      val v1 = Vector.fromList [30, 10, 20, 20, 20, 40]
      val v2 = Vector.fromList [10, 20, 20, 30]
      val vEq = Vector.fromList [7, 7, 7, 7]
      val vDist = Vector.fromList [40, 10, 30, 20]
      val vReal = Vector.fromList [2.5, negZero, ~3.5, 0.0, ~3.5, 2.5, negZero]
      val vInf = Vector.fromList [Real.posInf, Real.negInf, 1.0, Real.negInf, Real.posInf]
      fun cmpDesc (a, b) = Int.compare (b, a)
    in
      check ("odd tie group [30, 10, 20, 20, 20, 40]",
             realVecEqList (Rank.rankBy Rank.Average Int.compare v1, [5.0, 1.0, 3.0, 3.0, 3.0, 6.0])
             andalso realVecEqList (Rank.rankBy Rank.Min Int.compare v1, [5.0, 1.0, 2.0, 2.0, 2.0, 6.0])
             andalso realVecEqList (Rank.rankBy Rank.Max Int.compare v1, [5.0, 1.0, 4.0, 4.0, 4.0, 6.0])
             andalso realVecEqList (Rank.rankBy Rank.Dense Int.compare v1, [3.0, 1.0, 2.0, 2.0, 2.0, 4.0])
             andalso realVecEqList (Rank.rankBy Rank.Ordinal Int.compare v1, [5.0, 1.0, 2.0, 3.0, 4.0, 6.0]));
      check ("even tie group half-integer midrank [10, 20, 20, 30]",
             realVecEqList (Rank.rankBy Rank.Average Int.compare v2, [1.0, 2.5, 2.5, 4.0])
             andalso realVecEqList (Rank.rankBy Rank.Min Int.compare v2, [1.0, 2.0, 2.0, 4.0])
             andalso realVecEqList (Rank.rankBy Rank.Max Int.compare v2, [1.0, 3.0, 3.0, 4.0])
             andalso realVecEqList (Rank.rankBy Rank.Dense Int.compare v2, [1.0, 2.0, 2.0, 3.0])
             andalso realVecEqList (Rank.rankBy Rank.Ordinal Int.compare v2, [1.0, 2.0, 3.0, 4.0]));
      check ("all equal [7, 7, 7, 7]",
             realVecEqList (Rank.rankBy Rank.Average Int.compare vEq, [2.5, 2.5, 2.5, 2.5])
             andalso realVecEqList (Rank.rankBy Rank.Min Int.compare vEq, [1.0, 1.0, 1.0, 1.0])
             andalso realVecEqList (Rank.rankBy Rank.Max Int.compare vEq, [4.0, 4.0, 4.0, 4.0])
             andalso realVecEqList (Rank.rankBy Rank.Dense Int.compare vEq, [1.0, 1.0, 1.0, 1.0])
             andalso realVecEqList (Rank.rankBy Rank.Ordinal Int.compare vEq, [1.0, 2.0, 3.0, 4.0]));
      check ("all distinct agree across all 5 tie rules",
             List.all (fn t => realVecEqList (Rank.rankBy t Int.compare vDist, [4.0, 1.0, 3.0, 2.0])) allTies);
      check ("descending comparator ties",
             realVecEqList (Rank.rankBy Rank.Average cmpDesc v2, [4.0, 2.5, 2.5, 1.0])
             andalso realVecEqList (Rank.rankBy Rank.Ordinal cmpDesc v2, [4.0, 2.0, 3.0, 1.0]));
      check ("rankReal with negatives and -0.0/+0.0 ties",
             realVecEqList (Rank.rankReal Rank.Average vReal, [6.5, 4.0, 1.5, 4.0, 1.5, 6.5, 4.0])
             andalso realVecEqList (Rank.rankReal Rank.Min vReal, [6.0, 3.0, 1.0, 3.0, 1.0, 6.0, 3.0])
             andalso realVecEqList (Rank.rankReal Rank.Max vReal, [7.0, 5.0, 2.0, 5.0, 2.0, 7.0, 5.0])
             andalso realVecEqList (Rank.rankReal Rank.Dense vReal, [3.0, 2.0, 1.0, 2.0, 1.0, 3.0, 2.0])
             andalso realVecEqList (Rank.rankReal Rank.Ordinal vReal, [6.0, 3.0, 1.0, 4.0, 2.0, 7.0, 5.0]));
      check ("rankReal with infinities",
             realVecEqList (Rank.rankReal Rank.Average vInf, [4.5, 1.5, 3.0, 1.5, 4.5])
             andalso realVecEqList (Rank.rankReal Rank.Dense vInf, [3.0, 1.0, 2.0, 1.0, 3.0])
             andalso realVecEqList (Rank.rankReal Rank.Ordinal vInf, [4.0, 1.0, 3.0, 2.0, 5.0]));
      check ("rankReal raises Domain on NaN for all 5 tie rules",
             List.all (fn t =>
               raisesDomain (fn () => Rank.rankReal t (Vector.fromList [nanVal]))
               andalso raisesDomain (fn () => Rank.rankReal t (Vector.fromList [1.0, nanVal, 2.0]))
               andalso raisesDomain (fn () => Rank.rankReal t (Vector.fromList [1.0, 2.0, negNanVal]))) allTies)
    end

  (* ---- 5. Permutation validation, inversion, applyPerm, and applyPermInPlace ---- *)

  fun testPermutations () =
    let
      val p3 = Vector.fromList [1, 2, 0]
      val p4 = Vector.fromList [2, 0, 3, 1]
      val pMulti = Vector.fromList [2, 1, 0, 5, 3, 4]
      val badPerms =
        [Vector.fromList [1],
         Vector.fromList [~1],
         Vector.fromList [0, 0],
         Vector.fromList [~1, 0],
         Vector.fromList [0, 2],
         Vector.fromList [0, 1, 2, 1],
         Vector.fromList [3, 2, 1, 4]]

      val v3 = Vector.fromList ["A", "B", "C"]
      val a3 = Array.fromList ["A", "B", "C"]
      val () = Rank.applyPermInPlace (p3, a3)

      val vMulti = Vector.fromList [10, 20, 30, 40, 50, 60]
      val aMulti = Array.fromList [10, 20, 30, 40, 50, 60]
      val () = Rank.applyPermInPlace (pMulti, aMulti)
      val invMulti = Rank.invertPerm pMulti
      val aMultiBack = Array.fromList (arrToList aMulti)
      val () = Rank.applyPermInPlace (invMulti, aMultiBack)

      (* Non-eqtype elements (functions) *)
      val fnVec = Vector.fromList [fn x => x + 1, fn x => x * 10, fn x => x - 3]
      val fnPerm = Rank.applyPerm (p3, fnVec)
      val fnArr = Array.fromList [fn x => x + 1, fn x => x * 10, fn x => x - 3]
      val () = Rank.applyPermInPlace (p3, fnArr)

      (* Exception safety / atomicity: invalid perm must not mutate array *)
      val untouched = Array.fromList [100, 200, 300]
      val failLenShort = raisesDomain (fn () => Rank.applyPermInPlace (Vector.fromList [0, 1], untouched))
      val failLenLong = raisesDomain (fn () => Rank.applyPermInPlace (Vector.fromList [0, 1, 2, 3], untouched))
      val failDup = raisesDomain (fn () => Rank.applyPermInPlace (Vector.fromList [1, 2, 1], untouched))
      val failNeg = raisesDomain (fn () => Rank.applyPermInPlace (Vector.fromList [1, ~1, 0], untouched))
      val failHi = raisesDomain (fn () => Rank.applyPermInPlace (Vector.fromList [1, 3, 0], untouched))
      val stillIntact = arrToList untouched = [100, 200, 300]

      (* Stack-safety stress: single 10,000-element cycle *)
      val bigN = 10000
      val bigCycle = Vector.tabulate (bigN, fn i => (i + 1) mod bigN)
      val bigInv = Rank.invertPerm bigCycle
      val bigArr = Array.tabulate (bigN, fn i => i * 3)
      val () = Rank.applyPermInPlace (bigCycle, bigArr)
      val bigShiftedOk =
        let
          fun go i =
            if i >= bigN then true
            else Array.sub (bigArr, i) = ((i + 1) mod bigN) * 3 andalso go (i + 1)
        in
          go 0
        end
      val () = Rank.applyPermInPlace (bigInv, bigArr)
      val bigRestoredOk =
        let
          fun go i =
            if i >= bigN then true
            else Array.sub (bigArr, i) = i * 3 andalso go (i + 1)
        in
          go 0
        end
    in
      check ("isValidPerm valid & invalid",
             Rank.isValidPerm p3 andalso Rank.isValidPerm p4 andalso Rank.isValidPerm pMulti
             andalso List.all (fn bp => not (Rank.isValidPerm bp)) badPerms);
      check ("invertPerm exact & involution & Domain",
             intVecToList (Rank.invertPerm p3) = [2, 0, 1]
             andalso intVecToList (Rank.invertPerm p4) = [1, 3, 0, 2]
             andalso intVecToList (Rank.invertPerm (Rank.invertPerm p4)) = intVecToList p4
             andalso List.all (fn bp => raisesDomain (fn () => Rank.invertPerm bp)) badPerms);
      check ("applyPerm & applyPermInPlace 3-cycle direction",
             Vector.foldr (op ::) [] (Rank.applyPerm (p3, v3)) = ["B", "C", "A"]
             andalso arrToList a3 = ["B", "C", "A"]);
      check ("applyPerm & applyPermInPlace multi-cycle & round-trip",
             Vector.foldr (op ::) [] (Rank.applyPerm (pMulti, vMulti)) = [30, 20, 10, 60, 40, 50]
             andalso arrToList aMulti = [30, 20, 10, 60, 40, 50]
             andalso arrToList aMultiBack = [10, 20, 30, 40, 50, 60]
             andalso Vector.foldr (op ::) [] (Rank.applyPerm (invMulti, Rank.applyPerm (pMulti, vMulti)))
                     = [10, 20, 30, 40, 50, 60]);
      check ("polymorphic non-eqtype elements",
             (Vector.sub (fnPerm, 0)) 5 = 50
             andalso (Vector.sub (fnPerm, 1)) 5 = 2
             andalso (Vector.sub (fnPerm, 2)) 5 = 6
             andalso (Array.sub (fnArr, 0)) 5 = 50
             andalso (Array.sub (fnArr, 1)) 5 = 2
             andalso (Array.sub (fnArr, 2)) 5 = 6);
      check ("applyPerm & applyPermInPlace Domain & atomicity",
             raisesDomain (fn () => Rank.applyPerm (Vector.fromList [0, 1], v3))
             andalso raisesDomain (fn () => Rank.applyPerm (Vector.fromList [0, 1, 2, 3], v3))
             andalso raisesDomain (fn () => Rank.applyPerm (Vector.fromList [0, 0, 1], v3))
             andalso failLenShort andalso failLenLong andalso failDup andalso failNeg andalso failHi
             andalso stillIntact);
      check ("10,000-element single-cycle stack-safety & round-trip",
             Rank.isValidPerm bigCycle andalso Rank.isValidPerm bigInv
             andalso bigShiftedOk andalso bigRestoredOk)
    end

  (* ---- 6. Deterministic QuickCheck-style randomized property checks ---- *)

  fun nextSeed (st : Word32.word) : Word32.word =
    Word32.+ (Word32.* (st, 0wx0019660D), 0wx3C6EF35F)

  fun randBound (st : Word32.word, bound : int) : int * Word32.word =
    let
      val st' = nextSeed st
      val raw = Word32.toInt (Word32.andb (Word32.>> (st', 0w16), 0wx7FFF))
    in
      (raw mod bound, st')
    end

  fun checkRankInvariants (cmp, v) =
    let
      val n = Vector.length v
      val p = Rank.orderBy cmp v
      val q = Rank.invertPerm p
      val sorted = Rank.applyPerm (p, v)
      val rAvg = Rank.rankBy Rank.Average cmp v
      val rMin = Rank.rankBy Rank.Min cmp v
      val rMax = Rank.rankBy Rank.Max cmp v
      val rDen = Rank.rankBy Rank.Dense cmp v
      val rOrd = Rank.rankBy Rank.Ordinal cmp v

      val permOk =
        Vector.length p = n
        andalso Rank.isValidPerm p
        andalso VectorSort.isSorted cmp sorted

      (* Stability of orderBy: equal adjacent elements keep ascending input indices *)
      fun stableOk k =
        if k + 1 >= n then true
        else
          let
            val i1 = Vector.sub (p, k)
            val i2 = Vector.sub (p, k + 1)
          in
            (case cmp (Vector.sub (v, i1), Vector.sub (v, i2)) of
               LESS => true
             | EQUAL => i1 < i2
             | GREATER => false)
            andalso stableOk (k + 1)
          end

      (* Pairwise monotonicity & tie consistency *)
      fun pairsOk i =
        if i >= n then true
        else
          let
            val vi = Vector.sub (v, i)
            val avgI = Vector.sub (rAvg, i)
            val minI = Vector.sub (rMin, i)
            val maxI = Vector.sub (rMax, i)
            val denI = Vector.sub (rDen, i)
            val ordI = Vector.sub (rOrd, i)
            val localBounds =
              minI >= 1.0 andalso maxI <= Real.fromInt n
              andalso minI <= avgI andalso avgI <= maxI
              andalso minI <= ordI andalso ordI <= maxI
              andalso denI >= 1.0 andalso denI <= minI
              andalso Real.== (avgI, 0.5 * (minI + maxI))
              andalso Real.== (ordI, Real.fromInt (Vector.sub (q, i) + 1))
            fun inner j =
              if j >= n then true
              else
                let
                  val vj = Vector.sub (v, j)
                  val avgJ = Vector.sub (rAvg, j)
                  val minJ = Vector.sub (rMin, j)
                  val maxJ = Vector.sub (rMax, j)
                  val denJ = Vector.sub (rDen, j)
                  val ordJ = Vector.sub (rOrd, j)
                  val ok =
                    case cmp (vi, vj) of
                      LESS =>
                        avgI < avgJ andalso minI < minJ andalso maxI < maxJ
                        andalso denI < denJ andalso ordI < ordJ
                    | GREATER =>
                        avgI > avgJ andalso minI > minJ andalso maxI > maxJ
                        andalso denI > denJ andalso ordI > ordJ
                    | EQUAL =>
                        Real.== (avgI, avgJ) andalso Real.== (minI, minJ)
                        andalso Real.== (maxI, maxJ) andalso Real.== (denI, denJ)
                        andalso (if i < j then ordI < ordJ else if i > j then ordI > ordJ else Real.== (ordI, ordJ))
                in
                  ok andalso inner (j + 1)
                end
          in
            localBounds andalso inner (i + 1) andalso pairsOk (i + 1)
          end

      val expectedSum = 0.5 * Real.fromInt n * Real.fromInt (n + 1)
      val sumAvg = Vector.foldl (op +) 0.0 rAvg
      val sumOrd = Vector.foldl (op +) 0.0 rOrd
      val distinctCount = Vector.length (VectorSort.sortUnique cmp v)
      val maxDense = Vector.foldl Real.max 0.0 rDen
    in
      permOk
      andalso stableOk 0
      andalso pairsOk 0
      andalso Real.== (sumAvg, expectedSum)
      andalso Real.== (sumOrd, expectedSum)
      andalso Real.== (maxDense, Real.fromInt distinctCount)
    end

  fun testRandomProperties () =
    let
      (* 150 random int vectors with frequent ties *)
      fun runIntTrials (0, st) = (true, st)
        | runIntTrials (k, st) =
            let
              val (len, st1) = randBound (st, 35)
              val (modVal, st2) = randBound (st1, 9)
              val range = modVal + 1
              fun mkList (0, s, acc) = (Vector.fromList acc, s)
                | mkList (m, s, acc) =
                    let
                      val (x, s') = randBound (s, range)
                    in
                      mkList (m - 1, s', (x - range div 2) :: acc)
                    end
              val (v, st3) = mkList (len, st2, [])
              val ok = checkRankInvariants (Int.compare, v)
            in
              if ok then runIntTrials (k - 1, st3) else (false, st3)
            end

      (* 100 random real vectors with -0.0, +0.0, negatives, infinities, ties *)
      val realPool =
        Vector.fromList [Real.negInf, ~10.5, ~1.0, ~0.25, negZero, 0.0, 0.25, 1.0, 10.5, Real.posInf]
      fun runRealTrials (0, st) = (true, st)
        | runRealTrials (k, st) =
            let
              val (len, st1) = randBound (st, 30)
              fun mkList (0, s, acc) = (Vector.fromList acc, s)
                | mkList (m, s, acc) =
                    let
                      val (idx, s') = randBound (s, Vector.length realPool)
                    in
                      mkList (m - 1, s', Vector.sub (realPool, idx) :: acc)
                    end
              val (v, st2) = mkList (len, st1, [])
              val pOrd = Rank.orderReal v
              val ok =
                intVecToList pOrd = intVecToList (Rank.orderBy Real.compare v)
                andalso List.all (fn t => sameRealVec (Rank.rankReal t v, Rank.rankBy t Real.compare v)) allTies
                andalso checkRankInvariants (Real.compare, v)
            in
              if ok then runRealTrials (k - 1, st2) else (false, st2)
            end

      (* 150 random Fisher-Yates permutations: round-trip & in-place agreement *)
      fun runPermTrials (0, st) = (true, st)
        | runPermTrials (k, st) =
            let
              val (n, st1) = randBound (st, 45)
              val permArr = Array.tabulate (n, fn i => i)
              fun shuffle (i, s) =
                if i <= 1 then s
                else
                  let
                    val (j, s') = randBound (s, i)
                    val tmp = Array.sub (permArr, i - 1)
                  in
                    Array.update (permArr, i - 1, Array.sub (permArr, j));
                    Array.update (permArr, j, tmp);
                    shuffle (i - 1, s')
                  end
              val st2 = shuffle (n, st1)
              val p = Array.vector permArr
              val q = Rank.invertPerm p
              val v = Vector.tabulate (n, fn i => i * 17 - 100)
              val w = Rank.applyPerm (p, v)
              val a = Array.tabulate (n, fn i => Vector.sub (v, i))
              val () = Rank.applyPermInPlace (p, a)
              val backVec = Rank.applyPerm (q, w)
              val () = Rank.applyPermInPlace (q, a)
              val ok =
                Rank.isValidPerm p
                andalso Rank.isValidPerm q
                andalso intVecToList (Rank.invertPerm q) = intVecToList p
                andalso intVecToList w = arrToList (let val b = Array.tabulate (n, fn i => Vector.sub (v, i)) in Rank.applyPermInPlace (p, b); b end)
                andalso intVecToList backVec = intVecToList v
                andalso arrToList a = intVecToList v
            in
              if ok then runPermTrials (k - 1, st2) else (false, st2)
            end

      val (intOk, st1) = runIntTrials (150, 0wx12345678)
      val (realOk, st2) = runRealTrials (100, st1)
      val (permOk, _) = runPermTrials (150, st2)
    in
      check ("150 randomized int orderBy/rankBy invariants", intOk);
      check ("100 randomized real orderReal/rankReal invariants", realOk);
      check ("150 randomized permutation round-trip & in-place invariants", permOk)
    end

  val tests =
    Test.describe "collections/rank"
      [Test.it "empty-and-singleton" testEmptyAndSingleton,
       Test.it "order-by" testOrderBy,
       Test.it "order-real" testOrderReal,
       Test.it "rank-all-tie-rules" testRankAllTieRules,
       Test.it "permutations" testPermutations,
       Test.it "random-properties" testRandomProperties]
end

structure RankTestMain =
  Main (struct val name = "collections/rank" val tests = RankTest.tests end)
val () = RankTestMain.main ()
