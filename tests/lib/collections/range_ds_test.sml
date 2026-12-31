(* libraries: test/unit *)
(* Tier-A portable unit, edge-case, and randomized differential tests for
   FenwickTree, SegmentTree, and SparseTable (`lib/collections`). *)
structure RangeDsTest =
struct
  val check = Expect.that

  fun raisesSize f = (ignore (f ()); false) handle Size => true | _ => false
  fun raisesSubscript f = (ignore (f ()); false) handle Subscript => true | _ => false

  (* Deterministic 31-bit-safe PRNG (Word32 LCG). *)
  fun nextSeed (st : Word32.word) : Word32.word =
    Word32.+ (Word32.* (st, 0wx0019660D), 0wx3C6EF35F)

  fun randBound (st : Word32.word, bound : int) : int * Word32.word =
    let
      val st' = nextSeed st
      val raw = Word32.toInt (Word32.andb (Word32.>> (st', 0w16), 0wx7FFF))
    in
      (raw mod bound, st')
    end

  fun gcd (a : int, b : int) : int =
    let
      fun absInt x = if x < 0 then ~x else x
      fun go (x, y) = if y = 0 then x else go (y, x mod y)
    in
      go (absInt a, absInt b)
    end

  (* ---- 1. FenwickTree ---- *)

  fun testFenwickEdgeCases () =
    let
      val t0 = FenwickTree.create {size = 0, zero = 0, add = op +}
      val t0v = FenwickTree.fromVector {zero = 0, add = op +} (Vector.fromList [])
      val t1 = FenwickTree.create {size = 1, zero = 0, add = op +}
      val () = FenwickTree.addAt (t1, 0, 7)
      val () = FenwickTree.addAt (t1, 0, ~3)
      val t1v = FenwickTree.fromVector {zero = 0, add = op +} (Vector.fromList [42])
    in
      check ("Fenwick negative size raises Size",
             raisesSize (fn () => FenwickTree.create {size = ~1, zero = 0, add = op +})
             andalso raisesSize (fn () => FenwickTree.create {size = ~100, zero = 0, add = op +}));
      check ("Fenwick empty length, prefixSum, rangeSum, Subscript",
             FenwickTree.length t0 = 0
             andalso FenwickTree.length t0v = 0
             andalso FenwickTree.prefixSum (t0, ~1) = 0
             andalso FenwickTree.prefixSum (t0, ~5) = 0
             andalso FenwickTree.rangeSum (op -) (t0, 0, ~1) = 0
             andalso FenwickTree.rangeSum (op -) (t0, 3, 1) = 0
             andalso raisesSubscript (fn () => FenwickTree.prefixSum (t0, 0))
             andalso raisesSubscript (fn () => FenwickTree.addAt (t0, 0, 1))
             andalso raisesSubscript (fn () => FenwickTree.addAt (t0, ~1, 1))
             andalso raisesSubscript (fn () => FenwickTree.rangeSum (op -) (t0, 0, 0))
             andalso raisesSubscript (fn () => FenwickTree.rangeSum (op -) (t0, ~1, 0)));
      check ("Fenwick singleton create/fromVector/updates/bounds",
             FenwickTree.length t1 = 1
             andalso FenwickTree.prefixSum (t1, ~1) = 0
             andalso FenwickTree.prefixSum (t1, 0) = 4
             andalso FenwickTree.rangeSum (op -) (t1, 0, 0) = 4
             andalso FenwickTree.rangeSum (op -) (t1, 1, 0) = 0
             andalso FenwickTree.prefixSum (t1v, 0) = 42
             andalso raisesSubscript (fn () => FenwickTree.addAt (t1, ~1, 1))
             andalso raisesSubscript (fn () => FenwickTree.addAt (t1, 1, 1))
             andalso raisesSubscript (fn () => FenwickTree.prefixSum (t1, 1))
             andalso raisesSubscript (fn () => FenwickTree.rangeSum (op -) (t1, ~1, 0))
             andalso raisesSubscript (fn () => FenwickTree.rangeSum (op -) (t1, 0, 1)))
    end

  fun testFenwickSizesAndGroups () =
    let
      fun verifyAgainstRef (arr : int array, ft : int FenwickTree.t) : bool =
        let
          val n = Array.length arr
          fun naiveSum (lo, hi) =
            let
              fun go (i, acc) = if i > hi then acc else go (i + 1, acc + Array.sub (arr, i))
            in
              go (lo, 0)
            end
          fun checkPrefixes i =
            if i >= n then true
            else FenwickTree.prefixSum (ft, i) = naiveSum (0, i) andalso checkPrefixes (i + 1)
          fun checkRanges lo =
            if lo >= n then true
            else
              let
                fun inner hi =
                  if hi >= n then true
                  else
                    FenwickTree.rangeSum (op -) (ft, lo, hi) = naiveSum (lo, hi)
                    andalso inner (hi + 1)
              in
                inner lo andalso checkRanges (lo + 1)
              end
        in
          FenwickTree.length ft = n
          andalso FenwickTree.prefixSum (ft, ~1) = 0
          andalso checkPrefixes 0
          andalso checkRanges 0
        end

      fun checkSize n =
        let
          val v = Vector.tabulate (n, fn i => (i * 7 - 11) mod 19)
          val refArr = Array.tabulate (n, fn i => Vector.sub (v, i))
          val ftVec = FenwickTree.fromVector {zero = 0, add = op +} v
          val ftInc = FenwickTree.create {size = n, zero = 0, add = op +}
          fun initInc i =
            if i >= n then ()
            else (FenwickTree.addAt (ftInc, i, Vector.sub (v, i)); initInc (i + 1))
          val () = initInc 0
          val okBefore = verifyAgainstRef (refArr, ftVec) andalso verifyAgainstRef (refArr, ftInc)
          fun applyUpdates i =
            if i >= n then ()
            else
              let
                val delta = if i mod 2 = 0 then i + 3 else ~(i * 2 + 1)
              in
                Array.update (refArr, i, Array.sub (refArr, i) + delta);
                FenwickTree.addAt (ftVec, i, delta);
                FenwickTree.addAt (ftInc, i, delta);
                applyUpdates (i + 1)
              end
          val () = applyUpdates 0
          val okAfter = verifyAgainstRef (refArr, ftVec) andalso verifyAgainstRef (refArr, ftInc)
        in
          okBefore andalso okAfter
        end

      (* Commutative XOR group over Word32.word *)
      val xorVec = Vector.fromList [0wx12, 0wx34, 0wx56, 0wx78, 0wx9A, 0wxBC, 0wxDE]
      val ftXor = FenwickTree.fromVector {zero = 0w0, add = Word32.xorb} xorVec
      val () = FenwickTree.addAt (ftXor, 2, 0wxFF)
      val expectedXor24 = Word32.xorb (Word32.xorb (Word32.xorb (0wx56, 0wxFF), 0wx78), 0wx9A)
    in
      check ("Fenwick power-of-2 and non-power-of-2 sizes",
             List.all checkSize [2, 3, 4, 5, 7, 8, 9, 13, 16, 17, 31]);
      check ("Fenwick XOR commutative group",
             FenwickTree.rangeSum Word32.xorb (ftXor, 2, 4) = expectedXor24
             andalso FenwickTree.rangeSum Word32.xorb (ftXor, 4, 2) = 0w0)
    end

  fun testFenwickRandom () =
    let
      fun runTrials (0, _) = true
        | runTrials (k, st) =
            let
              val (n, st1) = randBound (st, 35)
              val refArr = Array.array (n, 0)
              fun fill (i, s) =
                if i >= n then s
                else
                  let
                    val (r, s') = randBound (s, 41)
                  in
                    Array.update (refArr, i, r - 20);
                    fill (i + 1, s')
                  end
              val st2 = fill (0, st1)
              val ft = FenwickTree.fromVector {zero = 0, add = op +} (Array.vector refArr)
              fun naiveSum (lo, hi) =
                let
                  fun go (i, acc) = if i > hi then acc else go (i + 1, acc + Array.sub (refArr, i))
                in
                  if lo > hi then 0 else go (lo, 0)
                end
              fun ops (0, s) = (true, s)
                | ops (m, s) =
                    if n = 0 then (FenwickTree.prefixSum (ft, ~1) = 0, s)
                    else
                      let
                        val (kind, s1) = randBound (s, 3)
                      in
                        if kind = 0 then
                          let
                            val (idx, s2) = randBound (s1, n)
                            val (d, s3) = randBound (s2, 31)
                            val delta = d - 15
                          in
                            Array.update (refArr, idx, Array.sub (refArr, idx) + delta);
                            FenwickTree.addAt (ft, idx, delta);
                            ops (m - 1, s3)
                          end
                        else if kind = 1 then
                          let
                            val (idx, s2) = randBound (s1, n)
                          in
                            if FenwickTree.prefixSum (ft, idx) = naiveSum (0, idx) then
                              ops (m - 1, s2)
                            else
                              (false, s2)
                          end
                        else
                          let
                            val (a, s2) = randBound (s1, n)
                            val (b, s3) = randBound (s2, n)
                            val expected = naiveSum (a, b)
                          in
                            if FenwickTree.rangeSum (op -) (ft, a, b) = expected then
                              ops (m - 1, s3)
                            else
                              (false, s3)
                          end
                      end
              val (ok, st3) = ops (40, st2)
            in
              ok andalso runTrials (k - 1, st3)
            end
    in
      check ("Fenwick 60 randomized differential trials", runTrials (60, 0wx13579BDF))
    end

  (* ---- 2. SegmentTree ---- *)

  (* Non-commutative 2x2 matrices modulo 10007 (safe on 31-bit signed int). *)
  type mat2 = int * int * int * int

  val matMod : int = 10007
  val matId : mat2 = (1, 0, 0, 1)

  fun normMod (x : int) : int =
    let
      val r = x mod matMod
    in
      if r < 0 then r + matMod else r
    end

  fun matMul ((a1, b1, c1, d1) : mat2, (a2, b2, c2, d2) : mat2) : mat2 =
    (normMod (a1 * a2 + b1 * c2),
     normMod (a1 * b2 + b1 * d2),
     normMod (c1 * a2 + d1 * c2),
     normMod (c1 * b2 + d1 * d2))

  fun testSegmentTreeEdgeCases () =
    let
      val s0 = SegmentTree.create {size = 0, identity = "", combine = op ^}
      val s0v = SegmentTree.fromVector {identity = "", combine = op ^} (Vector.fromList [])
      val s1 = SegmentTree.create {size = 1, identity = "", combine = op ^}
      val () = SegmentTree.update (s1, 0, "solo")
      val s1v = SegmentTree.fromVector {identity = "", combine = op ^} (Vector.fromList ["one"])
    in
      check ("SegmentTree negative size raises Size",
             raisesSize (fn () => SegmentTree.create {size = ~1, identity = 0, combine = op +})
             andalso raisesSize (fn () => SegmentTree.create {size = ~50, identity = "", combine = op ^}));
      check ("SegmentTree empty length, result, query, Subscript",
             SegmentTree.length s0 = 0
             andalso SegmentTree.length s0v = 0
             andalso SegmentTree.result s0 = ""
             andalso SegmentTree.result s0v = ""
             andalso SegmentTree.query (s0, 0, ~1) = ""
             andalso SegmentTree.query (s0, 5, 2) = ""
             andalso raisesSubscript (fn () => SegmentTree.sub (s0, 0))
             andalso raisesSubscript (fn () => SegmentTree.update (s0, 0, "x"))
             andalso raisesSubscript (fn () => SegmentTree.query (s0, 0, 0))
             andalso raisesSubscript (fn () => SegmentTree.query (s0, ~1, 0)));
      check ("SegmentTree singleton create/fromVector/update/query/bounds",
             SegmentTree.length s1 = 1
             andalso SegmentTree.sub (s1, 0) = "solo"
             andalso SegmentTree.result s1 = "solo"
             andalso SegmentTree.query (s1, 0, 0) = "solo"
             andalso SegmentTree.query (s1, 1, 0) = ""
             andalso SegmentTree.sub (s1v, 0) = "one"
             andalso SegmentTree.result s1v = "one"
             andalso raisesSubscript (fn () => SegmentTree.sub (s1, ~1))
             andalso raisesSubscript (fn () => SegmentTree.sub (s1, 1))
             andalso raisesSubscript (fn () => SegmentTree.update (s1, ~1, "a"))
             andalso raisesSubscript (fn () => SegmentTree.update (s1, 1, "a"))
             andalso raisesSubscript (fn () => SegmentTree.query (s1, ~1, 0))
             andalso raisesSubscript (fn () => SegmentTree.query (s1, 0, 1)))
    end

  fun testSegmentTreeNonCommutative () =
    let
      (* Non-commutative string concatenation across power-of-2 and non-power-of-2 sizes *)
      fun verifyStrings (refArr : string array, st : string SegmentTree.t) : bool =
        let
          val n = Array.length refArr
          fun naiveConcat (lo, hi) =
            let
              fun go (i, acc) = if i > hi then acc else go (i + 1, acc ^ Array.sub (refArr, i))
            in
              go (lo, "")
            end
          fun checkSubs i =
            if i >= n then true
            else SegmentTree.sub (st, i) = Array.sub (refArr, i) andalso checkSubs (i + 1)
          fun checkAll lo =
            if lo >= n then true
            else
              let
                fun inner hi =
                  if hi >= n then true
                  else
                    SegmentTree.query (st, lo, hi) = naiveConcat (lo, hi)
                    andalso inner (hi + 1)
              in
                inner lo andalso checkAll (lo + 1)
              end
        in
          SegmentTree.length st = n
          andalso SegmentTree.result st = naiveConcat (0, n - 1)
          andalso SegmentTree.query (st, 1, 0) = ""
          andalso checkSubs 0
          andalso checkAll 0
        end

      fun checkStringSize n =
        let
          val v = Vector.tabulate (n, fn i => "[" ^ Int.toString i ^ "]")
          val refArr = Array.tabulate (n, fn i => Vector.sub (v, i))
          val st = SegmentTree.fromVector {identity = "", combine = op ^} v
          val ok1 = verifyStrings (refArr, st)
          val () =
            if n > 0 then
              (Array.update (refArr, 0, "<A>");
               SegmentTree.update (st, 0, "<A>");
               Array.update (refArr, n - 1, "<Z>");
               SegmentTree.update (st, n - 1, "<Z>");
               Array.update (refArr, n div 2, "<M>");
               SegmentTree.update (st, n div 2, "<M>"))
            else ()
          val ok2 = verifyStrings (refArr, st)
        in
          ok1 andalso ok2
        end

      (* Non-commutative 2x2 matrix multiplication monoid *)
      val mats = Vector.fromList
        [(1, 2, 0, 1),
         (2, 1, 3, 4),
         (0, 1, 1, 0),
         (5, 7, 2, 3),
         (3, 0, 4, 2),
         (1, 1, 1, 2),
         (6, 5, 4, 3),
         (2, 9, 1, 5),
         (4, 3, 7, 1)]
      val nMat = Vector.length mats
      val matRef = Array.tabulate (nMat, fn i => Vector.sub (mats, i))
      val matTree = SegmentTree.fromVector {identity = matId, combine = matMul} mats
      fun naiveMatProd (lo, hi) =
        let
          fun go (i, acc) =
            if i > hi then acc
            else go (i + 1, matMul (acc, Array.sub (matRef, i)))
        in
          go (lo, matId)
        end
      fun checkAllMats () =
        let
          fun outer lo =
            if lo >= nMat then true
            else
              let
                fun inner hi =
                  if hi >= nMat then true
                  else
                    SegmentTree.query (matTree, lo, hi) = naiveMatProd (lo, hi)
                    andalso inner (hi + 1)
              in
                inner lo andalso outer (lo + 1)
              end
        in
          SegmentTree.result matTree = naiveMatProd (0, nMat - 1) andalso outer 0
        end
      val matOk1 = checkAllMats ()
      val () = Array.update (matRef, 3, (7, 2, 5, 9))
      val () = SegmentTree.update (matTree, 3, (7, 2, 5, 9))
      val () = Array.update (matRef, 8, (0, 3, 8, 1))
      val () = SegmentTree.update (matTree, 8, (0, 3, 8, 1))
      val matOk2 = checkAllMats ()
      (* Sanity check that multiplication genuinely fails commutativity *)
      val nonCommWitness = matMul ((1, 2, 0, 1), (2, 1, 3, 4)) <> matMul ((2, 1, 3, 4), (1, 2, 0, 1))
    in
      check ("SegmentTree non-commutative string concat across sizes",
             List.all checkStringSize [2, 3, 4, 5, 7, 8, 9, 13, 16, 17]);
      check ("SegmentTree non-commutative 2x2 matrix monoid before & after updates",
             nonCommWitness andalso matOk1 andalso matOk2)
    end

  fun testSegmentTreeRandom () =
    let
      fun randMat st =
        let
          val (a, s1) = randBound (st, 17)
          val (b, s2) = randBound (s1, 17)
          val (c, s3) = randBound (s2, 17)
          val (d, s4) = randBound (s3, 17)
        in
          ((a, b, c, d), s4)
        end
      fun runTrials (0, _) = true
        | runTrials (k, st) =
            let
              val (n, st1) = randBound (st, 28)
              val refArr = Array.array (n, matId)
              fun fill (i, s) =
                if i >= n then s
                else
                  let
                    val (m, s') = randMat s
                  in
                    Array.update (refArr, i, m);
                    fill (i + 1, s')
                  end
              val st2 = fill (0, st1)
              val tree = SegmentTree.fromVector {identity = matId, combine = matMul} (Array.vector refArr)
              fun naiveProd (lo, hi) =
                let
                  fun go (i, acc) =
                    if i > hi then acc
                    else go (i + 1, matMul (acc, Array.sub (refArr, i)))
                in
                  if lo > hi then matId else go (lo, matId)
                end
              fun ops (0, s) = (SegmentTree.result tree = naiveProd (0, n - 1), s)
                | ops (m, s) =
                    if n = 0 then (SegmentTree.result tree = matId, s)
                    else
                      let
                        val (kind, s1) = randBound (s, 3)
                      in
                        if kind = 0 then
                          let
                            val (idx, s2) = randBound (s1, n)
                            val (mat, s3) = randMat s2
                          in
                            Array.update (refArr, idx, mat);
                            SegmentTree.update (tree, idx, mat);
                            ops (m - 1, s3)
                          end
                        else
                          let
                            val (a, s2) = randBound (s1, n)
                            val (b, s3) = randBound (s2, n)
                          in
                            if SegmentTree.query (tree, a, b) = naiveProd (a, b) then
                              ops (m - 1, s3)
                            else
                              (false, s3)
                          end
                      end
              val (ok, st3) = ops (35, st2)
            in
              ok andalso runTrials (k - 1, st3)
            end
    in
      check ("SegmentTree 50 randomized 2x2-matrix differential trials",
             runTrials (50, 0wx2468ACE1))
    end

  (* ---- 3. SparseTable ---- *)

  fun testSparseTableEdgeCases () =
    let
      val emptyV : int vector = Vector.fromList []
      val t0 = SparseTable.build Int.min emptyV
      val t0Min = SparseTable.buildArgMin Int.compare emptyV
      val t0Max = SparseTable.buildArgMax Int.compare emptyV
      val singleV = Vector.fromList [~77]
      val t1 = SparseTable.build Int.min singleV
      val t1Min = SparseTable.buildArgMin Int.compare singleV
      val t1Max = SparseTable.buildArgMax Int.compare singleV
    in
      check ("SparseTable empty length and Subscript bounds",
             SparseTable.length t0 = 0
             andalso SparseTable.length t0Min = 0
             andalso SparseTable.length t0Max = 0
             andalso raisesSubscript (fn () => SparseTable.query (t0, 0, 0))
             andalso raisesSubscript (fn () => SparseTable.query (t0, 0, ~1))
             andalso raisesSubscript (fn () => SparseTable.query (t0Min, 0, 0))
             andalso raisesSubscript (fn () => SparseTable.query (t0Max, 0, 0)));
      check ("SparseTable singleton queries and Subscript bounds",
             SparseTable.length t1 = 1
             andalso SparseTable.query (t1, 0, 0) = ~77
             andalso SparseTable.query (t1Min, 0, 0) = 0
             andalso SparseTable.query (t1Max, 0, 0) = 0
             andalso raisesSubscript (fn () => SparseTable.query (t1, ~1, 0))
             andalso raisesSubscript (fn () => SparseTable.query (t1, 0, 1))
             andalso raisesSubscript (fn () => SparseTable.query (t1, 1, 0))
             andalso raisesSubscript (fn () => SparseTable.query (t1, 0, ~1)))
    end

  fun testSparseTableQueriesAndTies () =
    let
      fun verifyAll (v : int vector) : bool =
        let
          val n = Vector.length v
          val stMin = SparseTable.build Int.min v
          val stMax = SparseTable.build Int.max v
          val stGcd = SparseTable.build gcd v
          val stArgMin = SparseTable.buildArgMin Int.compare v
          val stArgMax = SparseTable.buildArgMax Int.compare v
          fun naive (lo, hi) =
            let
              val x0 = Vector.sub (v, lo)
              fun go (i, mn, mx, g, iMin, iMax) =
                if i > hi then (mn, mx, g, iMin, iMax)
                else
                  let
                    val x = Vector.sub (v, i)
                    val (mn', iMin') = if x < mn then (x, i) else (mn, iMin)
                    val (mx', iMax') = if x > mx then (x, i) else (mx, iMax)
                  in
                    go (i + 1, mn', mx', gcd (g, x), iMin', iMax')
                  end
            in
              go (lo + 1, x0, x0, x0, lo, lo)
            end
          fun outer lo =
            if lo >= n then true
            else
              let
                fun inner hi =
                  if hi >= n then true
                  else
                    let
                      val (mn, mx, g, iMin, iMax) = naive (lo, hi)
                    in
                      SparseTable.query (stMin, lo, hi) = mn
                      andalso SparseTable.query (stMax, lo, hi) = mx
                      andalso SparseTable.query (stGcd, lo, hi) = g
                      andalso SparseTable.query (stArgMin, lo, hi) = iMin
                      andalso SparseTable.query (stArgMax, lo, hi) = iMax
                      andalso inner (hi + 1)
                    end
              in
                inner lo andalso outer (lo + 1)
              end
        in
          SparseTable.length stMin = n
          andalso SparseTable.length stArgMin = n
          andalso SparseTable.length stArgMax = n
          andalso outer 0
        end

      val allEqual = Vector.fromList [5, 5, 5, 5, 5, 5, 5, 5]
      val alternating = Vector.fromList [6, 2, 6, 2, 6, 2, 6, 2, 6]
      val plateau = Vector.fromList [12, 6, 6, 18, 18, 6, 3, 3, 9, 3, 18, 18, 12]
      val pow2Sizes =
        List.map (fn n => Vector.tabulate (n, fn i => ((i * 11 + 3) mod 7) * 6 + 6))
          [2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 25]

      (* Custom comparator: compare pairs by first element only, verifying leftmost tie-breaking *)
      val pairVec = Vector.fromList [(4, "a"), (2, "b"), (2, "c"), (5, "d"), (5, "e"), (2, "f")]
      fun cmpFst ((a, _), (b, _)) = Int.compare (a, b)
      val pairArgMin = SparseTable.buildArgMin cmpFst pairVec
      val pairArgMax = SparseTable.buildArgMax cmpFst pairVec
    in
      check ("SparseTable all-equal, alternating, plateau tie-breaking & GCD",
             verifyAll allEqual andalso verifyAll alternating andalso verifyAll plateau);
      check ("SparseTable power-of-2 and non-power-of-2 sizes",
             List.all verifyAll pow2Sizes);
      check ("SparseTable custom comparator leftmost tie-breaking",
             SparseTable.query (pairArgMin, 0, 5) = 1
             andalso SparseTable.query (pairArgMin, 2, 5) = 2
             andalso SparseTable.query (pairArgMin, 3, 5) = 5
             andalso SparseTable.query (pairArgMax, 0, 5) = 3
             andalso SparseTable.query (pairArgMax, 4, 5) = 4
             andalso raisesSubscript (fn () => SparseTable.query (pairArgMin, 4, 3))
             andalso raisesSubscript (fn () => SparseTable.query (pairArgMax, ~1, 2))
             andalso raisesSubscript (fn () => SparseTable.query (pairArgMax, 0, 6)))
    end

  fun testSparseTableRandom () =
    let
      fun runTrials (0, _) = true
        | runTrials (k, st) =
            let
              val (nRaw, st1) = randBound (st, 30)
              val n = nRaw + 1
              val (spreadRaw, st2) = randBound (st1, 6)
              val spread = spreadRaw + 1
              fun mkList (0, s, acc) = (Vector.fromList acc, s)
                | mkList (m, s, acc) =
                    let
                      val (x, s') = randBound (s, spread)
                    in
                      mkList (m - 1, s', (x - spread div 2) :: acc)
                    end
              val (v, st3) = mkList (n, st2, [])
              val stMin = SparseTable.build Int.min v
              val stArgMin = SparseTable.buildArgMin Int.compare v
              val stArgMax = SparseTable.buildArgMax Int.compare v
              fun verify lo =
                if lo >= n then true
                else
                  let
                    fun inner hi =
                      if hi >= n then true
                      else
                        let
                          fun scan (i, mn, iMin, mx, iMax) =
                            if i > hi then (mn, iMin, mx, iMax)
                            else
                              let
                                val x = Vector.sub (v, i)
                                val (mn', iMin') = if x < mn then (x, i) else (mn, iMin)
                                val (mx', iMax') = if x > mx then (x, i) else (mx, iMax)
                              in
                                scan (i + 1, mn', iMin', mx', iMax')
                              end
                          val x0 = Vector.sub (v, lo)
                          val (mn, iMin, _, iMax) = scan (lo + 1, x0, lo, x0, lo)
                        in
                          SparseTable.query (stMin, lo, hi) = mn
                          andalso SparseTable.query (stArgMin, lo, hi) = iMin
                          andalso SparseTable.query (stArgMax, lo, hi) = iMax
                          andalso inner (hi + 1)
                        end
                  in
                    inner lo andalso verify (lo + 1)
                  end
            in
              verify 0 andalso runTrials (k - 1, st3)
            end
    in
      check ("SparseTable 40 randomized exhaustive-range differential trials",
             runTrials (40, 0wxCAFEBABE))
    end

  val tests =
    Test.describe "collections/range-ds"
      [Test.it "fenwick-edge-cases" testFenwickEdgeCases,
       Test.it "fenwick-sizes-and-groups" testFenwickSizesAndGroups,
       Test.it "fenwick-random" testFenwickRandom,
       Test.it "segment-tree-edge-cases" testSegmentTreeEdgeCases,
       Test.it "segment-tree-non-commutative" testSegmentTreeNonCommutative,
       Test.it "segment-tree-random" testSegmentTreeRandom,
       Test.it "sparse-table-edge-cases" testSparseTableEdgeCases,
       Test.it "sparse-table-queries-and-ties" testSparseTableQueriesAndTies,
       Test.it "sparse-table-random" testSparseTableRandom]
end

structure RangeDsTestMain =
  Main (struct val name = "collections/range-ds" val tests = RangeDsTest.tests end)
val () = RangeDsTestMain.main ()
