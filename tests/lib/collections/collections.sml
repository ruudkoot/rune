(* libraries: test/unit random *)
(* Unit and edge-case tests for all 15 modules of lib/collections:
   OrdMapFn/StringMap/IntMap, OrdSetFn/StringSet/IntSet, Hash,
   HashTableFn/StringTable/IntTable, InternTableFn/StringIntern, DynArray,
   CharBuf, Queue, ListSort, ArraySort, VectorSort, BinarySearch, and DigraphOrder
   (including 50,000-node stack-safety stress tests). *)
structure CollectionsTest =
struct
  val check = Expect.that

  fun raisesDomain f = (ignore (f ()); false) handle Domain => true | _ => false
  fun raisesSubscript f = (ignore (f ()); false) handle Subscript => true | _ => false
  fun raisesNotFoundMap f = (ignore (f ()); false) handle IntMap.NotFound => true | _ => false
  fun raisesNotFoundTbl f = (ignore (f ()); false) handle StringTable.NotFound => true | _ => false
  fun raisesNotFoundIntern f = (ignore (f ()); false) handle StringIntern.NotFound => true | _ => false
  fun raisesCapExceeded f = (ignore (f ()); false) handle CharBuf.CapacityExceeded => true | _ => false

  (* ---- 1. OrdMapFn / StringMap / IntMap ---- *)

  structure PairKey : ORD_KEY =
  struct
    type ord_key = int * string
    fun compare ((a1, s1), (a2, s2)) =
      case Int.compare (a1, a2) of
        EQUAL => String.compare (s1, s2)
      | ord => ord
  end
  structure PairMap = OrdMapFn (PairKey)
  structure PairSet = OrdSetFn (PairKey)

  fun testOrdMap () =
    let
      val e : int IntMap.map = IntMap.empty
      val s = IntMap.singleton (10, 100)
      val m1 = IntMap.fromList [(3, "c"), (1, "a"), (2, "b"), (1, "a2")]
      val m2 = IntMap.insertWith (fn (old, new) => old ^ "+" ^ new) (m1, 2, "B")
      val m3 = IntMap.insertWith (fn (old, new) => old ^ "+" ^ new) (m2, 4, "d")
      val m4 = IntMap.insertIfAbsent (m3, 2, "IGNORED")
      val m5 = IntMap.insertIfAbsent (m4, 5, "e")

      (* Monotonic predicates: firstNot and lastWhere *)
      val mPred = IntMap.fromList [(10, ()), (20, ()), (30, ()), (40, ()), (50, ())]

      (* foldRange *)
      val rangeAll = IntMap.foldRange (fn (k, _, acc) => k :: acc) [] (0, 100) mPred
      val rangeMid = IntMap.foldRange (fn (k, _, acc) => k :: acc) [] (20, 40) mPred
      val rangeEmpty = IntMap.foldRange (fn (k, _, acc) => k :: acc) [] (40, 20) mPred
      val rangeEq = IntMap.foldRange (fn (k, _, acc) => k :: acc) [] (20, 20) mPred

      (* mapKeep *)
      val ticks = ref 0w0
      val mNums = IntMap.fromList [(1, 10), (2, 20), (3, 30), (4, 40)]
      val mSame = IntMap.mapKeep (fn () => !ticks) (fn v => v) mNums
      val mChanged = IntMap.mapKeep (fn () => !ticks)
                       (fn v => if v = 20 then (ticks := !ticks + 0w1; 200) else v) mNums

      (* Bulk set ops: asymmetric sizes both ways and comparable sizes *)
      val big = IntMap.fromList (List.tabulate (200, fn i => (i * 2, i)))
      val small = IntMap.fromList [(0, 1000), (3, 3000), (4, 4000)]
      val med1 = IntMap.fromList (List.tabulate (80, fn i => (i * 2, i + 1)))
      val med2 = IntMap.fromList (List.tabulate (80, fn i => (i * 3, i + 100)))
      val u1 = IntMap.unionWith (fn (v1, v2) => v1 * 10 + v2) (big, small)
      val u2 = IntMap.unionWith (fn (v1, v2) => v1 * 10 + v2) (small, big)
      val inter1 = IntMap.interWith (fn (a, b) => a * 10000 + b) (big, small)
      val inter2 = IntMap.interWith (fn (a, b) => a * 10000 + b) (small, big)
      val interMed = IntMap.interWith (fn (a, b) => a * 1000 + b) (med1, med2)
      val diff1 = IntMap.diff (big, small)
      val diff2 = IntMap.diff (small, big)
      val diffMed = IntMap.diff (med1, med2)
      val diffHetero = IntMap.diff (small, IntMap.fromList [(0, "zero"), (4, "four")])

      (* Custom functor & StringMap *)
      val pm = PairMap.fromList [((2, "a"), 1), ((1, "z"), 2), ((1, "a"), 3)]
      val sm = StringMap.fromList [("beta", 2), ("alpha", 1), ("gamma", 3)]

      (* Drain via minView and maxView *)
      fun drainMin (m, acc) =
        case IntMap.minView m of
          NONE => List.rev acc
        | SOME ((k, _), m') => drainMin (m', k :: acc)
      fun drainMax (m, acc) =
        case IntMap.maxView m of
          NONE => List.rev acc
        | SOME ((k, _), m') => drainMax (m', k :: acc)

      (* Stress 2000 keys *)
      val keys = List.tabulate (2000, fn i => (i * 7919) mod 2000)
      val m2k = List.foldl (fn (k, acc) => IntMap.insert (acc, k, k * 3)) IntMap.empty keys
      val allFound2k = List.all (fn i => IntMap.find (m2k, i) = SOME (i * 3)) (List.tabulate (2000, fn i => i))
      val m1k = List.foldl (fn (i, acc) => IntMap.remove (acc, i * 2)) m2k (List.tabulate (1000, fn i => i))
      val halfOk = IntMap.size m1k = 1000
        andalso List.all (fn i => IntMap.member (m1k, i) = (i mod 2 = 1)) (List.tabulate (2000, fn i => i))

      val appLog = ref []
      val () = IntMap.appi (fn (k, v) => appLog := (k, v) :: !appLog) m1
    in
      check ("empty", IntMap.isEmpty e andalso IntMap.size e = 0
                      andalso IntMap.firsti e = NONE andalso IntMap.lasti e = NONE
                      andalso not (Option.isSome (IntMap.minView e))
                      andalso not (Option.isSome (IntMap.maxView e)));
      check ("singleton", not (IntMap.isEmpty s) andalso IntMap.size s = 1
                          andalso IntMap.lookup (s, 10) = 100 andalso IntMap.member (s, 10));
      check ("lookup NotFound", raisesNotFoundMap (fn () => IntMap.lookup (s, 99)));
      check ("fromList override", IntMap.toList m1 = [(1, "a2"), (2, "b"), (3, "c")]
                                  andalso IntMap.keys m1 = [1, 2, 3]
                                  andalso IntMap.values m1 = ["a2", "b", "c"]);
      check ("insertWith order", IntMap.find (m3, 2) = SOME "b+B" andalso IntMap.find (m3, 4) = SOME "d");
      check ("insertIfAbsent", IntMap.find (m5, 2) = SOME "b+B" andalso IntMap.find (m5, 5) = SOME "e"
                               andalso IntMap.size m5 = 5);
      check ("remove absent & present",
             IntMap.size (IntMap.remove (m5, 999)) = 5
             andalso IntMap.find (IntMap.remove (m5, 2), 2) = NONE
             andalso IntMap.size (IntMap.remove (m5, 2)) = 4);
      check ("firsti/lasti", IntMap.firsti mPred = SOME (10, ()) andalso IntMap.lasti mPred = SOME (50, ()));
      check ("minView/maxView drain",
             drainMin (mPred, []) = [10, 20, 30, 40, 50]
             andalso drainMax (mPred, []) = [50, 40, 30, 20, 10]);
      check ("firstNot/lastWhere",
             IntMap.firstNot (fn k => k < 30) mPred = SOME 30
             andalso IntMap.firstNot (fn _ => true) mPred = NONE
             andalso IntMap.firstNot (fn _ => false) mPred = SOME 10
             andalso IntMap.lastWhere (fn k => k <= 35) mPred = SOME 30
             andalso IntMap.lastWhere (fn _ => false) mPred = NONE
             andalso IntMap.lastWhere (fn _ => true) mPred = SOME 50);
      check ("foldl/foldr/appi",
             IntMap.foldl (fn (v, acc) => v :: acc) [] m1 = ["c", "b", "a2"]
             andalso IntMap.foldr (fn (v, acc) => v :: acc) [] m1 = ["a2", "b", "c"]
             andalso List.rev (!appLog) = [(1, "a2"), (2, "b"), (3, "c")]);
      check ("foldRange", List.rev rangeAll = [10, 20, 30, 40, 50]
                          andalso List.rev rangeMid = [20, 30]
                          andalso null rangeEmpty andalso null rangeEq);
      check ("map/mapi/mapKeep",
             IntMap.toList (IntMap.map (fn v => v + 1) mNums) = [(1, 11), (2, 21), (3, 31), (4, 41)]
             andalso IntMap.toList (IntMap.mapi (fn (k, v) => k + v) mNums) = [(1, 11), (2, 22), (3, 33), (4, 44)]
             andalso IntMap.toList mSame = [(1, 10), (2, 20), (3, 30), (4, 40)]
             andalso IntMap.toList mChanged = [(1, 10), (2, 200), (3, 30), (4, 40)]);
      check ("filter/filteri",
             IntMap.toList (IntMap.filter (fn v => v >= 30) mNums) = [(3, 30), (4, 40)]
             andalso IntMap.toList (IntMap.filteri (fn (k, _) => k mod 2 = 1) mNums) = [(1, 10), (3, 30)]);
      check ("unionWith/interWith/diff",
             IntMap.size u1 = 201 andalso IntMap.find (u1, 4) = SOME 4020
             andalso IntMap.size u2 = 201 andalso IntMap.find (u2, 4) = SOME 40002
             andalso IntMap.toList inter1 = [(0, 1000), (4, 24000)]
             andalso IntMap.toList inter2 = [(0, 10000000), (4, 40000002)]
             andalso IntMap.size interMed = 27
             andalso IntMap.find (interMed, 6) = SOME (4 * 1000 + 102)
             andalso IntMap.size diff1 = 198 andalso not (IntMap.member (diff1, 4))
             andalso IntMap.toList diff2 = [(3, 3000)]
             andalso IntMap.size diffMed = 53 andalso not (IntMap.member (diffMed, 6))
             andalso IntMap.toList diffHetero = [(3, 3000)]);
      check ("PairMap/StringMap",
             PairMap.keys pm = [(1, "a"), (1, "z"), (2, "a")]
             andalso StringMap.keys sm = ["alpha", "beta", "gamma"]);
      check ("equal/collate/exists/all",
             IntMap.equal (op =) (m1, IntMap.fromList [(1, "a2"), (2, "b"), (3, "c")])
             andalso not (IntMap.equal (op =) (m1, IntMap.fromList [(1, "a2"), (2, "X"), (3, "c")]))
             andalso IntMap.collate String.compare (m1, m1) = EQUAL
             andalso IntMap.collate String.compare (IntMap.fromList [(1, "a")], IntMap.fromList [(1, "b")]) = LESS
             andalso IntMap.collate String.compare (m1, IntMap.fromList [(1, "a2"), (2, "b")]) = GREATER
             andalso IntMap.exists (fn v => v = "b") m1
             andalso not (IntMap.exists (fn v => v = "z") m1)
             andalso IntMap.all (fn v => String.size v >= 1) m1
             andalso not (IntMap.all (fn v => String.size v >= 2) m1));
      check ("2000-key stress", IntMap.size m2k = 2000 andalso allFound2k andalso halfOk)
    end

  (* ---- 2. OrdSetFn / StringSet / IntSet ---- *)

  fun testOrdSet () =
    let
      val s1 = IntSet.fromList [5, 1, 3, 1, 5, 2]
      val s2 = IntSet.fromList [3, 4, 5, 6]
      val ss = StringSet.fromList ["pear", "apple", "orange", "apple"]
      val ps = PairSet.fromList [(2, "b"), (1, "a"), (2, "a")]
      val seen = ref []
      val () = IntSet.app (fn x => seen := x :: !seen) s1
      val bigS = IntSet.fromList (List.tabulate (200, fn i => i * 2))
      val smallSub = IntSet.fromList [0, 40, 198, 398]
      val smallNotSub = IntSet.fromList [0, 40, 41, 398]
      val smallDisj = IntSet.fromList [1, 3, 5, 399]
      val medA = IntSet.fromList (List.tabulate (100, fn i => i * 2))
      val medB = IntSet.fromList (List.tabulate (120, fn i => i * 2))
      val medOdd = IntSet.fromList (List.tabulate (100, fn i => i * 2 + 1))
      val medOverlap = IntSet.add (medOdd, 198)
    in
      check ("empty/singleton",
             IntSet.isEmpty IntSet.empty andalso IntSet.size IntSet.empty = 0
             andalso not (Option.isSome (IntSet.minView IntSet.empty))
             andalso not (Option.isSome (IntSet.maxView IntSet.empty))
             andalso IntSet.toList (IntSet.singleton 7) = [7]);
      check ("add/member/delete",
             IntSet.toList s1 = [1, 2, 3, 5] andalso IntSet.size s1 = 4
             andalso IntSet.size (IntSet.add (s1, 3)) = 4
             andalso IntSet.member (s1, 3) andalso not (IntSet.member (s1, 4))
             andalso IntSet.toList (IntSet.remove (s1, 3)) = [1, 2, 5]
             andalso IntSet.size (IntSet.remove (s1, 99)) = 4);
      check ("minView/maxView",
             (case IntSet.minView s1 of SOME (1, r) => IntSet.toList r = [2, 3, 5] | _ => false)
             andalso (case IntSet.maxView s1 of SOME (5, r) => IntSet.toList r = [1, 2, 3] | _ => false));
      check ("set algebra",
             IntSet.toList (IntSet.union (s1, s2)) = [1, 2, 3, 4, 5, 6]
             andalso IntSet.toList (IntSet.intersection (s1, s2)) = [3, 5]
             andalso IntSet.toList (IntSet.difference (s1, s2)) = [1, 2]
             andalso IntSet.isSubset (IntSet.empty, s1)
             andalso IntSet.isSubset (IntSet.fromList [1, 5], s1)
             andalso not (IntSet.isSubset (s1, s2))
             andalso IntSet.isSubset (s1, s1));
      check ("fold/app/filter",
             IntSet.foldl (op ::) [] s1 = [5, 3, 2, 1]
             andalso IntSet.foldr (op ::) [] s1 = [1, 2, 3, 5]
             andalso List.rev (!seen) = [1, 2, 3, 5]
             andalso IntSet.toList (IntSet.filter (fn x => x mod 2 = 1) s1) = [1, 3, 5]);
      check ("StringSet/PairSet",
             StringSet.toList ss = ["apple", "orange", "pear"]
             andalso PairSet.toList ps = [(1, "a"), (2, "a"), (2, "b")]);
      check ("first/last/equal/compare/disjoint/exists/all",
             IntSet.first IntSet.empty = NONE andalso IntSet.last IntSet.empty = NONE
             andalso IntSet.first s1 = SOME 1 andalso IntSet.last s1 = SOME 5
             andalso IntSet.equal (s1, IntSet.fromList [5, 3, 2, 1])
             andalso not (IntSet.equal (s1, s2))
             andalso IntSet.compare (s1, s1) = EQUAL
             andalso IntSet.compare (IntSet.fromList [1, 2], s1) = LESS
             andalso IntSet.disjoint (IntSet.fromList [1, 2], IntSet.fromList [3, 4])
             andalso not (IntSet.disjoint (s1, s2))
             andalso IntSet.exists (fn x => x = 3) s1
             andalso not (IntSet.exists (fn x => x = 99) s1)
             andalso IntSet.all (fn x => x > 0) s1
             andalso not (IntSet.all (fn x => x < 5) s1));
      check ("asymmetric & zipper subset/disjoint/difference",
             IntSet.isSubset (smallSub, bigS)
             andalso not (IntSet.isSubset (smallNotSub, bigS))
             andalso not (IntSet.isSubset (bigS, smallSub))
             andalso IntSet.isSubset (medA, medB)
             andalso not (IntSet.isSubset (medB, medA))
             andalso not (IntSet.isSubset (IntSet.add (medA, ~2), medB))
             andalso not (IntSet.isSubset (IntSet.add (medA, 999), medB))
             andalso IntSet.disjoint (smallDisj, bigS)
             andalso IntSet.disjoint (bigS, smallDisj)
             andalso not (IntSet.disjoint (smallSub, bigS))
             andalso not (IntSet.disjoint (bigS, smallSub))
             andalso IntSet.disjoint (medA, medOdd)
             andalso not (IntSet.disjoint (medA, medOverlap))
             andalso IntSet.size (IntSet.difference (bigS, smallSub)) = 196
             andalso IntSet.toList (IntSet.difference (smallNotSub, bigS)) = [41]
             andalso IntSet.size (IntSet.difference (medB, medA)) = 20)
    end

  (* ---- 3. Hash ---- *)

  fun testHash () =
    let
      val allCharsMatch =
        List.all (fn i => let val c = Char.chr i in Hash.char c = Hash.string (String.str c) end)
                 (List.tabulate (256, fn i => i))
      val s = "hello world 12345"
      val b = Byte.stringToBytes s
      val h1 = Hash.int 1
      val h2 = Hash.int 2
      val xs = ["alpha", "beta", "gamma"]
      val idxOk =
        List.all (fn (w, n) => let val i = Hash.toIndex (w, n) in i >= 0 andalso i < n end)
                 [(0w0, 1), (0wxFFFFFFFF, 1), (0wxFFFFFFFF, 7), (0wx80000000, 16),
                  (0wxDEADBEEF, 1000), (0wxFFFFFFFF, 1073741823)]
    in
      check ("FNV-1a 32-bit KATs",
             Hash.seed = 0wx811C9DC5
             andalso Hash.string "" = 0wx811C9DC5
             andalso Hash.string "a" = 0wxE40C292C
             andalso Hash.string "foobar" = 0wxBF9CF968);
      check ("char/bytes match string", allCharsMatch andalso Hash.bytes b = Hash.string s);
      check ("int/word32 distinct",
             Hash.int 0 <> Hash.int 1 andalso Hash.int ~1 <> Hash.int 1
             andalso Hash.int 1073741823 <> Hash.int ~1073741824
             andalso (case Int.minInt of
                        SOME m => Hash.int m <> Hash.int (m + 1)
                      | NONE => true)
             andalso (case Int.maxInt of
                        SOME m => Hash.int m <> Hash.int (m - 1)
                      | NONE => true)
             andalso Hash.word32 0w0 <> Hash.word32 0w1
             andalso Hash.word32 0wxFFFFFFFF <> Hash.word32 0w0);
      check ("combine asymmetric", Hash.combine (h1, h2) <> Hash.combine (h2, h1));
      check ("pair/triple/list/vector",
             Hash.pair (Hash.int, Hash.string) (1, "a") <> Hash.pair (Hash.int, Hash.string) (2, "a")
             andalso Hash.triple (Hash.int, Hash.int, Hash.int) (1, 2, 3)
                     <> Hash.triple (Hash.int, Hash.int, Hash.int) (3, 2, 1)
             andalso Hash.list Hash.string xs = Hash.vector Hash.string (Vector.fromList xs)
             andalso Hash.list Hash.string ["a", "b"] <> Hash.list Hash.string ["b", "a"]);
      check ("toIndex range & Domain",
             idxOk andalso raisesDomain (fn () => Hash.toIndex (0w1, 0))
             andalso raisesDomain (fn () => Hash.toIndex (0w1, ~7)))
    end

  (* ---- 4. HashTableFn / StringTable / IntTable ---- *)

  structure CollideKey : HASH_KEY =
  struct
    type hash_key = int
    fun hash _ : Word32.word = 0w0
    fun same (a, b) = a = b
  end
  structure CollideTable = HashTableFn (CollideKey)

  fun testHashTable () =
    let
      val st = StringTable.new 0
      val () = StringTable.insert (st, "a", 1)
      val () = StringTable.insert (st, "b", 2)
      val () = StringTable.insert (st, "a", 10)
      val () = StringTable.update (st, "c", fn NONE => 30 | SOME x => x + 1)
      val () = StringTable.update (st, "a", fn NONE => 0 | SOME x => x + 5)

      (* Exception safety in update *)
      val exnSafe =
        (StringTable.update (st, "d", fn _ => raise Fail "boom"); false)
        handle Fail "boom" => not (StringTable.member (st, "d")) andalso StringTable.size st = 3

      (* Reentrant resize inside update *)
      val () = StringTable.update (st, "reent", fn _ =>
        let
          fun fill i =
            if i >= 40 then ()
            else (StringTable.insert (st, "pad" ^ Int.toString i, i); fill (i + 1))
        in
          fill 0; 999
        end)

      (* Copy independence *)
      val stCopy = StringTable.copy st
      val () = StringTable.insert (stCopy, "onlyCopy", 77)
      val removedB = StringTable.remove (st, "b")
      val removedMissing = StringTable.remove (st, "missing")

      (* Heavy collision bucket test *)
      val ct = CollideTable.new 4
      fun insC i = if i >= 50 then () else (CollideTable.insert (ct, i, i * 2); insC (i + 1))
      val () = insC 0
      val () = CollideTable.insert (ct, 25, 2500)
      val rem20 = CollideTable.remove (ct, 20)
      val cOk = CollideTable.size ct = 49
        andalso CollideTable.find (ct, 25) = SOME 2500
        andalso rem20 = SOME 40
        andalso CollideTable.find (ct, 20) = NONE
        andalso CollideTable.find (ct, 0) = SOME 0
        andalso CollideTable.find (ct, 49) = SOME 98

      (* 5000-entry resize stress on IntTable *)
      val itbl = IntTable.new 1
      fun insI i = if i >= 5000 then () else (IntTable.insert (itbl, i, i * 7 + 1); insI (i + 1))
      val () = insI 0
      val all5k = List.all (fn i => IntTable.find (itbl, i) = SOME (i * 7 + 1)) (List.tabulate (5000, fn i => i))
      fun remEven i = if i >= 5000 then () else (ignore (IntTable.remove (itbl, i)); remEven (i + 2))
      val () = remEven 0
      val remOk = IntTable.size itbl = 2500
        andalso List.all (fn i => IntTable.member (itbl, i) = (i mod 2 = 1)) (List.tabulate (5000, fn i => i))
      val () = IntTable.clear itbl
      val () = IntTable.insert (itbl, 42, 420)
      (* Verify HashTable works with non-eqtype values (int -> int) *)
      val fnTbl : (int -> int) StringTable.table = StringTable.new 4
      val () = StringTable.insert (fnTbl, "inc", fn x => x + 1)
      val () = StringTable.update (fnTbl, "inc", fn SOME f => (fn x => f x * 2) | NONE => (fn x => x))
      val fnOk = (StringTable.lookup (fnTbl, "inc")) 5 = 12
    in
      check ("StringTable basics",
             StringTable.lookup (st, "a") = 15
             andalso StringTable.find (st, "c") = SOME 30
             andalso StringTable.find (st, "reent") = SOME 999
             andalso fnOk
             andalso raisesNotFoundTbl (fn () => StringTable.lookup (st, "nope")));
      check ("update exception & reentrancy", exnSafe);
      check ("remove & copy independence",
             removedB = SOME 2 andalso removedMissing = NONE
             andalso StringTable.find (st, "b") = NONE
             andalso StringTable.find (stCopy, "b") = SOME 2
             andalso StringTable.find (st, "onlyCopy") = NONE
             andalso StringTable.find (stCopy, "onlyCopy") = SOME 77);
      check ("all-collide custom key", cOk);
      check ("5000-entry resize & clear",
             all5k andalso remOk andalso IntTable.size itbl = 1 andalso IntTable.find (itbl, 42) = SOME 420)
    end

  (* ---- 5. InternTableFn / StringIntern ---- *)

  val internThrowCount = ref 0

  structure FlakyInternKey : HASH_KEY =
  struct
    type hash_key = string
    fun hash s =
      if s = "BOOM" then
        (internThrowCount := !internThrowCount + 1;
         if !internThrowCount = 2 then raise Fail "hash-boom"
         else Hash.string s)
      else Hash.string s
    fun same (a : string, b : string) = a = b
  end
  structure FlakyIntern = InternTableFn (FlakyInternKey)

  fun testInternTable () =
    let
      val t = StringIntern.new 2
      val wasEmpty = StringIntern.isEmpty t
      val id0 = StringIntern.intern (t, "alpha")
      val id1 = StringIntern.intern (t, "beta")
      val id0Again = StringIntern.intern (t, "alpha")
      val id2 = StringIntern.intern (t, "gamma")
      val vec = StringIntern.toVector t

      (* Exception safety: failed Table.insert must not corrupt len or byId *)
      val () = internThrowCount := 0
      val ft = FlakyIntern.new 2
      val _ = FlakyIntern.intern (ft, "ok0")
      val flakyCaught =
        (ignore (FlakyIntern.intern (ft, "BOOM")); false)
        handle Fail "hash-boom" => true
      val flakyConsistent =
        flakyCaught
        andalso FlakyIntern.size ft = 1
        andalso FlakyIntern.find (ft, "BOOM") = NONE
        andalso Vector.foldr (op ::) [] (FlakyIntern.toVector ft) = ["ok0"]
        andalso FlakyIntern.intern (ft, "ok1") = 1
        andalso FlakyIntern.get (ft, 1) = "ok1"

      (* fromVector with duplicates *)
      val t2 = StringIntern.fromVector (Vector.fromList ["x", "y", "x", "z", "y"])

      (* Growth past 2000 distinct strings *)
      val tBig = StringIntern.new 0
      val idsOk =
        List.all (fn i => StringIntern.intern (tBig, "sym_" ^ Int.toString i) = i)
                 (List.tabulate (2000, fn i => i))
      val getOk =
        List.all (fn i => StringIntern.get (tBig, i) = "sym_" ^ Int.toString i)
                 (List.tabulate (2000, fn i => i))
    in
      check ("dense sequential IDs",
             wasEmpty andalso not (StringIntern.isEmpty t)
             andalso id0 = 0 andalso id1 = 1 andalso id0Again = 0 andalso id2 = 2
             andalso StringIntern.size t = 3
             andalso StringIntern.find (t, "beta") = SOME 1
             andalso StringIntern.find (t, "delta") = NONE
             andalso StringIntern.get (t, 2) = "gamma");
      check ("get Subscript",
             raisesSubscript (fn () => StringIntern.get (t, ~1))
             andalso raisesSubscript (fn () => StringIntern.get (t, 3)));
      check ("lookup & NotFound",
             StringIntern.lookup (t, "beta") = 1
             andalso raisesNotFoundIntern (fn () => StringIntern.lookup (t, "delta")));
      check ("toVector & fromVector",
             Vector.foldr (op ::) [] vec = ["alpha", "beta", "gamma"]
             andalso StringIntern.size t2 = 3
             andalso Vector.foldr (op ::) [] (StringIntern.toVector t2) = ["x", "y", "z"]);
      check ("2000 interned strings", idsOk andalso getOk andalso StringIntern.size tBig = 2000);
      check ("intern exception safety", flakyConsistent)
    end

  (* ---- 6. DynArray ---- *)

  fun testDynArray () =
    let
      val a = DynArray.new (0, ~1)
      val () = DynArray.push (a, 10)
      val () = DynArray.push (a, 20)
      val () = DynArray.push (a, 30)
      val () = DynArray.update (a, 1, 25)
      val p1 = DynArray.pop a
      val () = DynArray.ensure (a, 32)
      val subBeyondLen = raisesSubscript (fn () => DynArray.sub (a, 2))
      val () = DynArray.push (a, 40)
      val () = DynArray.push (a, 50)
      val () = DynArray.truncate (a, 100)
      val lenAfterNoop = DynArray.length a
      val () = DynArray.truncate (a, 2)
      val afterTrunc = DynArray.toList a
      val () = DynArray.truncate (a, ~5)
      val emptyAfterNeg = DynArray.isEmpty a

      val b = DynArray.new (~3, 0)
      fun pushN i = if i >= 5000 then () else (DynArray.push (b, i); pushN (i + 1))
      val () = pushN 0
      val sum = DynArray.foldl (op +) 0 b
      val expectedSum = 5000 * 4999 div 2
      val vec = DynArray.toVector b
      val appSum = ref 0
      val () = DynArray.app (fn x => appSum := !appSum + x) b
      val () = DynArray.clear b
      val daList = DynArray.fromList [100, 200, 300]
      val daVec = DynArray.fromVector (Vector.fromList ["x", "y", "z"])
      val appiAcc = ref ([] : (int * int) list)
      val () = DynArray.appi (fn (i, v) => appiAcc := (i, v) :: !appiAcc) daList
      val foldliRes = DynArray.foldli (fn (i, v, acc) => (i, v) :: acc) [] daList
      val foldrRes = DynArray.foldr (op ::) [] daVec
    in
      check ("push/sub/update/pop",
             p1 = SOME 30 andalso subBeyondLen
             andalso raisesSubscript (fn () => DynArray.sub (a, ~1))
             andalso raisesSubscript (fn () => DynArray.update (a, 10, 0)));
      check ("truncate & clear",
             lenAfterNoop = 4 andalso afterTrunc = [10, 25] andalso emptyAfterNeg
             andalso DynArray.pop a = NONE);
      check ("fromList/fromVector/appi/foldli/foldr/peek",
             DynArray.peek (fn x => x > 150) daList = SOME 200
             andalso DynArray.peek (fn x => x > 999) daList = NONE
             andalso DynArray.peek (fn _ => true) (DynArray.new (0, 0)) = NONE
             andalso List.rev (!appiAcc) = [(0, 100), (1, 200), (2, 300)]
             andalso foldliRes = [(2, 300), (1, 200), (0, 100)]
             andalso foldrRes = ["x", "y", "z"]);
      check ("5000 pushes, foldl, app, toVector, clear",
             sum = expectedSum andalso !appSum = expectedSum
             andalso Vector.length vec = 5000 andalso Vector.sub (vec, 4999) = 4999
             andalso DynArray.isEmpty b andalso DynArray.length b = 0)
    end

  (* a walk whose function changes the array: `walk` is given the array and
     what to do with each element, and the elements that it reached are the
     answer *)
  fun testDynArrayChanged () =
    let
      fun reached walk change =
        let
          val a = DynArray.new (3, "dummy")
          val () = List.app (fn x => DynArray.push (a, x)) ["a", "b", "c"]
          val seen = ref []
        in
          walk (fn x => (seen := x :: !seen; change (a, x))) a;
          rev (!seen)
        end
      val walks =
        [("app", DynArray.app),
         ("appi", fn f => DynArray.appi (fn (_, x) => f x)),
         ("foldl", fn f => DynArray.foldl (fn (x, ()) => f x) ()),
         ("foldli", fn f => DynArray.foldli (fn (_, x, ()) => f x) ()),
         ("peek", fn f => fn a => ignore (DynArray.peek (fn x => (f x; false)) a))]
      fun clear (a, _) = DynArray.clear a
      fun pop (a, _) = ignore (DynArray.pop a)
      fun push (a, x) = DynArray.push (a, x ^ x)
      fun update (a, _) = (DynArray.push (a, "d"); DynArray.update (a, 1, "B"))
      fun right f = DynArray.foldr (fn (x, ()) => f x) ()
    in
      List.app
        (fn (name, walk) =>
           (check (name ^ ", cleared meanwhile", reached walk clear = ["a"]);
            check (name ^ ", popped meanwhile", reached walk pop = ["a", "b"]);
            check (name ^ ", pushed to meanwhile", reached walk push = ["a", "b", "c"]);
            check (name ^ ", grown and updated meanwhile", reached walk update = ["a", "B", "c"])))
        walks;
      check ("foldr, changed meanwhile",
             reached right clear = ["c"] andalso reached right pop = ["c", "b", "a"]
             andalso reached right push = ["c", "b", "a"] andalso reached right update = ["c", "B", "a"]
             andalso reached right (fn (a, _) => DynArray.truncate (a, 1)) = ["c", "a"])
    end

  (* ---- 7. CharBuf ---- *)

  fun testCharBuf () =
    let
      val b = CharBuf.new 0
      val () = CharBuf.pushString (b, "hello")
      val () = CharBuf.pushChar (b, #",")
      val () = CharBuf.pushSubstring (b, Substring.substring ("--- world!!!", 3, 6))
      val () = CharBuf.pushString (b, "")
      val () = CharBuf.pushSubstring (b, Substring.substring ("abc", 1, 0))
      val got1 = CharBuf.toString b
      val len1 = CharBuf.length b
      val () = CharBuf.clear b
      val () = CharBuf.pushString (b, "reused")
      val got2 = CharBuf.toString b

      val bnd = CharBuf.newBounded {initial = 1000, maxLen = 5}
      val () = CharBuf.pushString (bnd, "abc")
      val failPushStr = raisesCapExceeded (fn () => CharBuf.pushString (bnd, "def"))
      val stillAbc = CharBuf.toString bnd = "abc" andalso CharBuf.length bnd = 3
      val () = CharBuf.pushSubstring (bnd, Substring.substring ("XXdeYY", 2, 2))
      val full = CharBuf.toString bnd = "abcde" andalso CharBuf.length bnd = 5
      val failOneMore = raisesCapExceeded (fn () => CharBuf.pushChar (bnd, #"f"))
      val failReserveMax =
        case Int.maxInt of
          SOME m => raisesCapExceeded (fn () => CharBuf.reserve (bnd, m))
        | NONE => raisesCapExceeded (fn () => CharBuf.reserve (bnd, 1000000))

      val bZero = CharBuf.newBounded {initial = 0, maxLen = 0}
      val () = CharBuf.pushString (bZero, "")
      val failZero = raisesCapExceeded (fn () => CharBuf.pushChar (bZero, #"a"))

      val bExtra = CharBuf.new 0
      val wasEmpty = CharBuf.isEmpty bExtra
      val () = CharBuf.ensure (bExtra, 64)
      val () = CharBuf.pushString (bExtra, "abcdef")
      val ch2 = CharBuf.sub (bExtra, 2)
      val () = CharBuf.truncate (bExtra, 100)
      val lenNoop = CharBuf.length bExtra
      val () = CharBuf.truncate (bExtra, 3)
      val truncStr = CharBuf.toString bExtra
      val () = CharBuf.truncate (bExtra, ~1)
    in
      check ("unbounded push/clear/toString",
             got1 = "hello, world" andalso len1 = 12 andalso got2 = "reused");
      check ("ensure/isEmpty/sub/truncate",
             wasEmpty andalso not (CharBuf.isEmpty b) andalso ch2 = #"c"
             andalso lenNoop = 6 andalso truncStr = "abc" andalso CharBuf.isEmpty bExtra
             andalso raisesSubscript (fn () => CharBuf.sub (b, ~1))
             andalso raisesSubscript (fn () => CharBuf.sub (b, 999)));
      check ("bounded cap & atomicity",
             failPushStr andalso stillAbc andalso full andalso failOneMore andalso failReserveMax);
      check ("zero bound & negative Domain",
             failZero andalso raisesDomain (fn () => CharBuf.newBounded {initial = 0, maxLen = ~1}))
    end

  (* ---- 8. Queue ---- *)

  fun testQueue () =
    let
      val q0 = Queue.empty
      val q1 = Queue.enqueue (q0, 1)
      val q2 = Queue.enqueue (q1, 2)
      val q3 = Queue.enqueue (q2, 3)
      val (x1, q3a) = valOf (Queue.dequeue q3)
      (* Persistence: branching from q3a *)
      val branchA = Queue.enqueue (q3a, 10)
      val branchB = Queue.enqueue (q3a, 20)

      (* 5000-element FIFO stress + 50,000-element stack-safe toList *)
      fun enqAll (n, i, q) = if i >= n then q else enqAll (n, i + 1, Queue.enqueue (q, i))
      fun deqCheck (n, i, q) =
        case Queue.dequeue q of
          NONE => i = n
        | SOME (x, q') => x = i andalso deqCheck (n, i + 1, q')
      val q5k = enqAll (5000, 0, Queue.empty)
      val q50k0 = enqAll (50000, 0, Queue.empty)
      val (_, q50k1) = valOf (Queue.dequeue q50k0)
      val q50k2 = Queue.enqueue (q50k1, 50000)
      val bigList = Queue.toList q50k2
      fun checkSeq ([], expected) = expected = 50001
        | checkSeq (x :: xs, expected) = x = expected andalso checkSeq (xs, expected + 1)
    in
      check ("empty", Queue.isEmpty q0 andalso Queue.length q0 = 0 andalso Queue.size q0 = 0
                      andalso Queue.peek q0 = NONE
                      andalso not (Option.isSome (Queue.dequeue q0))
                      andalso Queue.toList q0 = []);
      check ("FIFO & peek & persistence",
             x1 = 1 andalso Queue.peek q3 = SOME 1 andalso Queue.length q3 = 3 andalso Queue.size q3 = 3
             andalso Queue.toList q3 = [1, 2, 3]
             andalso Queue.toList branchA = [2, 3, 10]
             andalso Queue.toList branchB = [2, 3, 20]);
      check ("fromList/toList", Queue.toList (Queue.fromList [9, 8, 7]) = [9, 8, 7]
                                andalso Queue.length (Queue.fromList [9, 8, 7]) = 3);
      check ("5000 FIFO stress & 50000 stack-safe toList",
             Queue.length q5k = 5000 andalso deqCheck (5000, 0, q5k)
             andalso Queue.length q50k2 = 50000 andalso checkSeq (bigList, 1))
    end

  (* ---- 9. ListSort ---- *)

  fun testListSort () =
    let
      fun cmpFst ((a, _), (b, _)) = Int.compare (a, b)
      val tagged =
        [(3, 0), (1, 1), (2, 2), (1, 3), (3, 4), (2, 5), (1, 6), (0, 7), (3, 8), (2, 9)]
      val sorted = ListSort.sort cmpFst tagged
      val unique = ListSort.sortUnique cmpFst tagged

      (* Strictly descending with equal adjacent elements (stability trap!) *)
      val descTrap = [(3, 0), (2, 1), (2, 2), (1, 3), (1, 4), (0, 5)]
      val descSorted = ListSort.sort cmpFst descTrap

      (* merge & mergeUnique *)
      val merged = ListSort.merge cmpFst ([(1, 0), (2, 1)], [(1, 2), (2, 3), (3, 4)])
      val mergedUniq = ListSort.mergeUnique cmpFst ([(1, 0), (1, 1), (2, 2)], [(1, 3), (2, 4), (3, 5)])

      (* 50,000-element stack-safety sort (31-bit safe LCG) *)
      fun makeBig (0, _, acc) = acc
        | makeBig (n, st, acc) =
            let
              val st' = Word32.+ (Word32.* (st, 0wx0019660D), 0wx3C6EF35F)
              val v = Word32.toInt (Word32.andb (Word32.>> (st', 0w16), 0wx3FFF))
            in
              makeBig (n - 1, st', v :: acc)
            end
      val big50k = ListSort.sort Int.compare (makeBig (50000, 0w42, []))
    in
      check ("empty/singleton",
             ListSort.sort Int.compare [] = []
             andalso ListSort.sort Int.compare [42] = [42]
             andalso ListSort.sortUnique Int.compare [] = []
             andalso ListSort.sortUnique Int.compare [42] = [42]
             andalso ListSort.isSorted Int.compare []
             andalso ListSort.isSorted Int.compare [1, 1, 2]
             andalso not (ListSort.isSorted Int.compare [1, 3, 2]));
      check ("stability & sortUnique",
             sorted = [(0, 7), (1, 1), (1, 3), (1, 6), (2, 2), (2, 5), (2, 9), (3, 0), (3, 4), (3, 8)]
             andalso unique = [(0, 7), (1, 1), (2, 2), (3, 0)]
             andalso descSorted = [(0, 5), (1, 3), (1, 4), (2, 1), (2, 2), (3, 0)]);
      check ("merge/mergeUnique/dedupSorted",
             merged = [(1, 0), (1, 2), (2, 1), (2, 3), (3, 4)]
             andalso mergedUniq = [(1, 0), (2, 2), (3, 5)]
             andalso ListSort.dedupSorted cmpFst [(1, 0), (1, 1), (2, 2), (2, 3)] = [(1, 0), (2, 2)]);
      check ("50000-element stack-safe sort",
             List.length big50k = 50000 andalso ListSort.isSorted Int.compare big50k)
    end

  (* ---- 10. ArraySort & VectorSort ---- *)

  fun testArrayAndVectorSort () =
    let
      fun cmpFst ((a, _), (b, _)) = Int.compare (a, b)
      (* Stability of ArraySort.sort across > cutoff (200 elements) *)
      val taggedList = List.tabulate (200, fn i => ((i * 37) mod 13, i))
      val arrStable = Array.fromList taggedList
      val () = ArraySort.sort cmpFst arrStable
      val expectedStable = ListSort.sort cmpFst taggedList
      val stableOk = Array.foldr (op ::) [] arrStable = expectedStable

      (* sortInPlace on sorted, reverse, all-equal, pipe-organ, sawtooth, random *)
      fun checkInPlace xs =
        let
          val a = Array.fromList xs
          val () = ArraySort.sortInPlace Int.compare a
        in
          ArraySort.isSorted Int.compare a
          andalso Array.foldr (op ::) [] a = ListSort.sort Int.compare xs
        end
      val n = 500
      val sortedIn = List.tabulate (n, fn i => i)
      val revIn = List.tabulate (n, fn i => n - i)
      val eqIn = List.tabulate (n, fn _ => 7)
      val pipeIn = List.tabulate (n, fn i => if i < n div 2 then i else n - i)
      val sawIn = List.tabulate (n, fn i => i mod 17)
      val randIn = List.tabulate (n, fn i => (i * 48271 + 97) mod 313)

      (* Slice sorts keep prefix and suffix untouched (both <= cutoff and > cutoff) *)
      val sArr1 = Array.fromList [99, 98, 5, 1, 4, 2, 3, ~1, ~2]
      val () = ArraySort.sortSlice Int.compare (sArr1, 2, 5)
      val sArr2 = Array.fromList [99, 98, 5, 1, 4, 2, 3, ~1, ~2]
      val () = ArraySort.sortSliceInPlace Int.compare (sArr2, 2, 5)
      val () = ArraySort.sortSlice Int.compare (sArr1, Array.length sArr1, 0)
      val () = ArraySort.sortSliceInPlace Int.compare (sArr2, Array.length sArr2, 0)

      val bigSliceInit =
        [(999, ~3), (998, ~2), (997, ~1)]
        @ List.tabulate (40, fn i => ((i * 19) mod 7, i))
        @ [(~999, 100), (~998, 101)]
      val bigSliceStable = Array.fromList bigSliceInit
      val () = ArraySort.sortSlice cmpFst (bigSliceStable, 3, 40)
      val expectedMid = ListSort.sort cmpFst (List.tabulate (40, fn i => ((i * 19) mod 7, i)))
      val bigSliceStableOk =
        Array.foldr (op ::) [] bigSliceStable
        = [(999, ~3), (998, ~2), (997, ~1)] @ expectedMid @ [(~999, 100), (~998, 101)]

      val bigSliceInPlace = Array.fromList (List.map #1 bigSliceInit)
      val () = ArraySort.sortSliceInPlace Int.compare (bigSliceInPlace, 3, 40)
      val bigSliceInPlaceOk =
        Array.foldr (op ::) [] bigSliceInPlace
        = [999, 998, 997] @ List.map #1 expectedMid @ [~999, ~998]

      (* Boundary sizes around insertionCutoff=16 plus organ-pipe/equal/2-value *)
      val cutoffOk =
        List.all (fn k =>
          checkInPlace (List.tabulate (k, fn i => k - i))
          andalso checkInPlace (List.tabulate (k, fn i => i mod 2)))
          [0, 1, 2, 15, 16, 17, 32, 33]

      (* VectorSort *)
      val vTagged = Vector.fromList taggedList
      val vSorted = VectorSort.sort cmpFst vTagged
      val vUnique = VectorSort.sortUnique cmpFst vTagged
      val vAlready = Vector.fromList [1, 2, 3, 4]
    in
      check ("ArraySort.sort stability (200 elems)", stableOk andalso ArraySort.isSorted cmpFst arrStable);
      check ("ArraySort.sortInPlace patterns",
             checkInPlace [] andalso checkInPlace [5]
             andalso checkInPlace sortedIn andalso checkInPlace revIn
             andalso checkInPlace eqIn andalso checkInPlace pipeIn
             andalso checkInPlace sawIn andalso checkInPlace randIn
             andalso cutoffOk);
      check ("ArraySort slice isolation",
             Array.foldr (op ::) [] sArr1 = [99, 98, 1, 2, 3, 4, 5, ~1, ~2]
             andalso Array.foldr (op ::) [] sArr2 = [99, 98, 1, 2, 3, 4, 5, ~1, ~2]
             andalso bigSliceStableOk andalso bigSliceInPlaceOk);
      check ("ArraySort slice Subscript",
             raisesSubscript (fn () => ArraySort.sortSlice Int.compare (sArr1, ~1, 2))
             andalso raisesSubscript (fn () => ArraySort.sortSlice Int.compare (sArr1, 0, ~1))
             andalso raisesSubscript (fn () => ArraySort.sortSlice Int.compare (sArr1, 5, 10))
             andalso raisesSubscript (fn () => ArraySort.sortSliceInPlace Int.compare (sArr2, 9, 1))
             andalso (case Int.maxInt of
                        SOME m => raisesSubscript (fn () => ArraySort.sortSliceInPlace Int.compare (sArr2, m, 1))
                      | NONE => true));
      check ("VectorSort sort/sortUnique/isSorted",
             Vector.foldr (op ::) [] vSorted = expectedStable
             andalso Vector.foldr (op ::) [] vUnique = ListSort.sortUnique cmpFst taggedList
             andalso VectorSort.isSorted Int.compare vAlready
             andalso Vector.foldr (op ::) [] (VectorSort.sort Int.compare vAlready) = [1, 2, 3, 4])
    end

  (* ---- 11. BinarySearch ---- *)

  fun testBinarySearch () =
    let
      val v = Vector.fromList [1, 3, 3, 3, 5, 8]
      val a = Array.fromList [1, 3, 3, 3, 5, 8]
      val emptyV : int vector = Vector.fromList []
      val emptyA : int array = Array.fromList []
      val pairs = Vector.fromList [(10, "a"), (20, "b"), (20, "c"), (30, "d")]
      fun cmpKey ((k, _), target) = Int.compare (k, target)
      val extremumOk =
        case (Int.minInt, Int.maxInt) of
          (SOME lo, SOME hi) =>
            BinarySearch.partitionPoint (fn i => i < ~1) (lo, 0) = ~1
            andalso BinarySearch.partitionPoint (fn _ => true) (lo, 0) = 0
            andalso BinarySearch.partitionPoint (fn _ => false) (lo, 0) = lo
            andalso BinarySearch.partitionPoint (fn i => i < 0) (lo, hi) = 0
            andalso BinarySearch.partitionPoint (fn i => i < hi - 1) (lo, hi) = hi - 1
            andalso BinarySearch.partitionPoint (fn i => i <= lo) (lo, lo + 2) = lo + 1
            andalso BinarySearch.partitionPoint (fn _ => true) (hi - 1, hi) = hi
        | _ =>
            BinarySearch.partitionPoint (fn i => i < ~1) (~1073741824, 0) = ~1
            andalso BinarySearch.partitionPoint (fn i => i < 0) (~1073741824, 1073741823) = 0
    in
      check ("partitionPoint edges & overflow safety",
             BinarySearch.partitionPoint (fn i => i < 7) (0, 10) = 7
             andalso BinarySearch.partitionPoint (fn _ => true) (0, 10) = 10
             andalso BinarySearch.partitionPoint (fn _ => false) (0, 10) = 0
             andalso BinarySearch.partitionPoint (fn _ => true) (5, 5) = 5
             andalso BinarySearch.partitionPoint (fn _ => true) (6, 5) = 6
             andalso BinarySearch.partitionPoint (fn i => i < 0) (~10, 10) = 0
             andalso extremumOk);
      check ("vector lowerBound/upperBound/find",
             BinarySearch.lowerBound Int.compare (v, 0) = 0
             andalso BinarySearch.lowerBound Int.compare (v, 3) = 1
             andalso BinarySearch.upperBound Int.compare (v, 3) = 4
             andalso BinarySearch.lowerBound Int.compare (v, 9) = 6
             andalso BinarySearch.upperBound Int.compare (v, 9) = 6
             andalso BinarySearch.find Int.compare (v, 4) = NONE
             andalso BinarySearch.find Int.compare (v, 5) = SOME 4
             andalso (case BinarySearch.find Int.compare (v, 3) of SOME i => Vector.sub (v, i) = 3 | NONE => false)
             andalso BinarySearch.lowerBound Int.compare (emptyV, 1) = 0
             andalso BinarySearch.find Int.compare (emptyV, 1) = NONE);
      check ("heterogeneous comparator",
             BinarySearch.lowerBound cmpKey (pairs, 20) = 1
             andalso BinarySearch.upperBound cmpKey (pairs, 20) = 3
             andalso BinarySearch.find cmpKey (pairs, 30) = SOME 3);
      check ("array lowerBound/upperBound/find",
             BinarySearch.lowerBoundArray Int.compare (a, 3) = 1
             andalso BinarySearch.upperBoundArray Int.compare (a, 3) = 4
             andalso BinarySearch.findArray Int.compare (a, 8) = SOME 5
             andalso BinarySearch.findArray Int.compare (a, 2) = NONE
             andalso BinarySearch.lowerBoundArray Int.compare (emptyA, 1) = 0
             andalso BinarySearch.findArray Int.compare (emptyA, 1) = NONE)
    end

  (* ---- 12. Graph (including 50,000-node stack safety) ---- *)

  fun testGraph () =
    let
      (* CLRS-style graph: {0,1,4} cycle, {2,3} cycle, {5,6} cycle, {7} sink
         with 0->1, 1->2, 1->4, 1->5, 2->3, 2->6, 3->2, 3->7, 4->0, 4->5, 5->6, 6->5, 6->7, 7->7 *)
      fun clrs 0 = [1]
        | clrs 1 = [2, 4, 5]
        | clrs 2 = [3, 6]
        | clrs 3 = [2, 7]
        | clrs 4 = [0, 5]
        | clrs 5 = [6]
        | clrs 6 = [5, 7]
        | clrs 7 = [7, 99, ~1] (* self-loop + out-of-range neighbors ignored *)
        | clrs _ = []
      val (nc, compOf) = DigraphOrder.sccInt (8, clrs)
      fun c i = Array.sub (compOf, i)
      val clrsOk =
        nc = 4
        andalso c 0 = c 1 andalso c 1 = c 4
        andalso c 2 = c 3
        andalso c 5 = c 6
        andalso c 0 > c 2 andalso c 0 > c 5
        andalso c 2 > c 5 andalso c 2 > c 7
        andalso c 5 > c 7

      (* sccs determinism across permuted inputs & independent component ordering *)
      fun gStr "a" = ["c", "outside"]
        | gStr "b" = []
        | gStr "c" = []
        | gStr _ = []
      val sccs1 = DigraphOrder.sccs String.compare (["c", "a", "b", "a"], gStr)
      val sccs2 = DigraphOrder.sccs String.compare (["b", "c", "a"], gStr)

      (* topoSortInt min-index Kahn tie-breaking: 2 -> 0, 1 isolated => [1, 2, 0] *)
      fun dag3 2 = [0]
        | dag3 _ = []
      val topoDag = DigraphOrder.topoSortInt (3, dag3)

      (* Cycle with dead-end downstream node: 0 -> 1 -> 0, 1 -> 2.
         Cycle witness must contain ONLY cycle vertices [0, 1], not 2! *)
      fun cycTail 0 = [1]
        | cycTail 1 = [0, 2]
        | cycTail _ = []
      val topoCyc = DigraphOrder.topoSortInt (3, cycTail)

      (* Self-loop cycle witness *)
      val topoSelf = DigraphOrder.topoSortInt (1, fn 0 => [0] | _ => [])

      (* General topoSort *)
      val topoGen =
        DigraphOrder.topoSort String.compare
          (["c", "a", "b"], fn "c" => ["a"] | _ => [])

      (* 50,000-node linear chain: stack safety for sccInt and topoSortInt *)
      val chainN = 50000
      fun chainAdj i = if i + 1 < chainN then [i + 1] else []
      val (chainCompCnt, chainComp) = DigraphOrder.sccInt (chainN, chainAdj)
      val chainSccOk =
        chainCompCnt = chainN
        andalso Array.sub (chainComp, 0) = chainN - 1
        andalso Array.sub (chainComp, chainN - 1) = 0
        andalso Array.sub (chainComp, 12345) = chainN - 1 - 12345
      val chainTopoOk =
        case DigraphOrder.topoSortInt (chainN, chainAdj) of
          DigraphOrder.TopoOrder ord =>
            let
              fun verify ([], i) = i = chainN
                | verify (x :: xs, i) = x = i andalso verify (xs, i + 1)
            in
              verify (ord, 0)
            end
        | DigraphOrder.TopoCycle _ => false

      (* 50,000-node single cycle: stack safety for sccInt popComp and topoSortInt findCycle *)
      fun cycleAdj i = [(i + 1) mod chainN]
      val (cycCompCnt, cycComp) = DigraphOrder.sccInt (chainN, cycleAdj)
      val bigCycSccOk =
        cycCompCnt = 1 andalso Array.sub (cycComp, 0) = 0 andalso Array.sub (cycComp, chainN - 1) = 0
      val bigCycTopoOk =
        case DigraphOrder.topoSortInt (chainN, cycleAdj) of
          DigraphOrder.TopoCycle cyc => List.length cyc = chainN
        | DigraphOrder.TopoOrder _ => false
    in
      check ("Domain & empty",
             raisesDomain (fn () => DigraphOrder.sccInt (~1, fn _ => []))
             andalso raisesDomain (fn () => DigraphOrder.topoSortInt (~1, fn _ => []))
             andalso #1 (DigraphOrder.sccInt (0, fn _ => [])) = 0
             andalso DigraphOrder.topoSortInt (0, fn _ => []) = DigraphOrder.TopoOrder []
             andalso DigraphOrder.sccs Int.compare ([], fn _ => []) = []
             andalso DigraphOrder.topoSort Int.compare ([], fn _ => []) = DigraphOrder.TopoOrder []);
      check ("CLRS 8-node SCC", clrsOk);
      check ("sccs deterministic & independent order",
             sccs1 = [["b"], ["c"], ["a"]] andalso sccs1 = sccs2);
      check ("topoSortInt min-index Kahn", topoDag = DigraphOrder.TopoOrder [1, 2, 0]);
      check ("topoSortInt cycle witness excludes tail", topoCyc = DigraphOrder.TopoCycle [0, 1]);
      check ("topoSortInt self-loop", topoSelf = DigraphOrder.TopoCycle [0]);
      check ("topoSort general", topoGen = DigraphOrder.TopoOrder ["b", "c", "a"]);
      check ("50000-node chain sccInt & topoSortInt (stack-safe)", chainSccOk andalso chainTopoOk);
      check ("50000-node cycle sccInt & topoSortInt (stack-safe)", bigCycSccOk andalso bigCycTopoOk)
    end

  (* ---- 13. PriorityQueue ---- *)

  fun testPriorityQueue () =
    let
      val pq = PriorityQueue.new Int.compare
      val emptyOk =
        PriorityQueue.isEmpty pq andalso PriorityQueue.size pq = 0
        andalso PriorityQueue.peek pq = NONE andalso PriorityQueue.pop pq = NONE
      val rEmpty = PriorityQueue.replaceTop (pq, 42)
      val pop42 = PriorityQueue.pop pq
      val emptyAfterPop = PriorityQueue.isEmpty pq
      val () = List.app (fn x => PriorityQueue.push (pq, x)) [5, 1, 9, 3, 7, 1, 4]
      val szBefore = PriorityQueue.size pq
      val pkBefore = PriorityQueue.peek pq
      val rTop = PriorityQueue.replaceTop (pq, 6)
      val sorted = PriorityQueue.toSortedList pq
      val emptyAfterDrain = PriorityQueue.isEmpty pq
      val () = List.app (fn x => PriorityQueue.push (pq, x)) [10, 2, 8]
      val () = PriorityQueue.clear pq

      (* Singleton & 2-element replaceTop + 2000-element stress *)
      val () = PriorityQueue.push (pq, 5)
      val rSingle1 = PriorityQueue.replaceTop (pq, 2)
      val rSingle2 = PriorityQueue.replaceTop (pq, 9)
      val popSingle = PriorityQueue.pop pq
      val pqBig = PriorityQueue.new Int.compare
      fun pushBig i =
        if i >= 2000 then ()
        else (PriorityQueue.push (pqBig, (i * 7919) mod 503); pushBig (i + 1))
      val () = pushBig 0
      val bigSorted = PriorityQueue.toSortedList pqBig
      val expectedBig = ListSort.sort Int.compare (List.tabulate (2000, fn i => (i * 7919) mod 503))
    in
      check ("empty & replaceTop on empty", emptyOk andalso rEmpty = NONE andalso pop42 = SOME 42 andalso emptyAfterPop);
      check ("push/peek/replaceTop/toSortedList",
             szBefore = 7 andalso pkBefore = SOME 1 andalso rTop = SOME 1
             andalso sorted = [1, 3, 4, 5, 6, 7, 9] andalso emptyAfterDrain
             andalso rSingle1 = SOME 5 andalso rSingle2 = SOME 2 andalso popSingle = SOME 9);
      check ("clear & 2000-elem stress",
             PriorityQueue.isEmpty pq andalso PriorityQueue.size pq = 0 andalso PriorityQueue.peek pq = NONE
             andalso bigSorted = expectedBig andalso PriorityQueue.isEmpty pqBig)
    end

  (* ---- 14. LruCacheFn ---- *)

  structure StrKey : HASH_KEY =
  struct
    type hash_key = string
    val hash = Hash.string
    fun same (a : string, b : string) = a = b
  end
  structure StrLru = LruCacheFn (StrKey)

  fun testLruCache () =
    let
      val c = StrLru.new {maxEntries = 3, maxWeight = NONE}
      val wasEmpty = StrLru.isEmpty c
      val () = StrLru.insert (c, "a", 1)
      val () = StrLru.insert (c, "b", 2)
      val () = StrLru.insert (c, "c", 3)
      (* peek does NOT promote "a"; find promotes "a" over "b" *)
      val pA = StrLru.peek (c, "a")
      val fA = StrLru.find (c, "a")
      (* inserting "d" should now evict "b" (oldest since "a" was touched by find) *)
      val () = StrLru.insert (c, "d", 4)
      val bGone = StrLru.peek (c, "b") = NONE
      val aKept = StrLru.peek (c, "a") = SOME 1
      (* overwrite updates value & promotes *)
      val () = StrLru.insert (c, "c", 30)
      val remD = StrLru.remove (c, "d")
      val remMissing = StrLru.remove (c, "missing")
      val () = StrLru.clear c

      (* Weighted cache *)
      val wc = StrLru.new {maxEntries = 10, maxWeight = SOME 5}
      val () = StrLru.insertWeighted (wc, "k1", 10, 2)
      val () = StrLru.insertWeighted (wc, "k2", 20, 3)
      val w1 = StrLru.totalWeight wc
      (* k3 has weight 4 -> must evict k1 (2) and k2 (3) so totalWeight = 4 *)
      val () = StrLru.insertWeighted (wc, "k3", 30, 4)
      val w2 = StrLru.totalWeight wc
      val sz2 = StrLru.size wc
      (* Oversized single item (> maxWeight) must NOT clear unrelated cached entries,
         but must remove any stale binding of the same key. *)
      val () = StrLru.insertWeighted (wc, "k4", 40, 1) (* k3=4, k4=1, totalWeight=5 *)
      val () = StrLru.insertWeighted (wc, "huge", 999, 6)
      val hugeNotCached =
        StrLru.peek (wc, "huge") = NONE
        andalso StrLru.peek (wc, "k3") = SOME 30
        andalso StrLru.peek (wc, "k4") = SOME 40
        andalso StrLru.size wc = 2
        andalso StrLru.totalWeight wc = 5
      val () = StrLru.insertWeighted (wc, "k3", 300, 6)
      val staleRemovedKeepOther =
        StrLru.peek (wc, "k3") = NONE
        andalso StrLru.peek (wc, "k4") = SOME 40
        andalso StrLru.size wc = 1
        andalso StrLru.totalWeight wc = 1

      (* Zero-weight entries and maxEntries=1 *)
      val c1 = StrLru.new {maxEntries = 1, maxWeight = SOME 5}
      val () = StrLru.insertWeighted (c1, "z", 0, 0)
      val () = StrLru.insertWeighted (c1, "z", 1, 0)
      val zUpdated = StrLru.find (c1, "z") = SOME 1 andalso StrLru.size c1 = 1 andalso StrLru.totalWeight c1 = 0
      val () = StrLru.insertWeighted (c1, "y", 2, 0)
      val zEvicted = StrLru.peek (c1, "z") = NONE andalso StrLru.peek (c1, "y") = SOME 2 andalso StrLru.size c1 = 1
    in
      check ("Domain on invalid args",
             raisesDomain (fn () => StrLru.new {maxEntries = 0, maxWeight = NONE})
             andalso raisesDomain (fn () => StrLru.new {maxEntries = 2, maxWeight = SOME 0})
             andalso raisesDomain (fn () => StrLru.insertWeighted (wc, "bad", 0, ~1)));
      check ("entry cap, find vs peek, overwrite, remove, clear",
             wasEmpty andalso not (StrLru.isEmpty wc)
             andalso pA = SOME 1 andalso fA = SOME 1 andalso bGone andalso aKept
             andalso remD = SOME 4 andalso remMissing = NONE
             andalso StrLru.size c = 0 andalso StrLru.isEmpty c andalso StrLru.totalWeight c = 0);
      check ("weight cap, oversized preservation, zero-weight & cap=1",
             w1 = 5 andalso w2 = 4 andalso sz2 = 1
             andalso hugeNotCached andalso staleRemovedKeepOther
             andalso zUpdated andalso zEvicted);
      case Int.maxInt of
        NONE => ()
      | SOME most =>
          let
            val o1 = StrLru.new {maxEntries = 3, maxWeight = NONE}
            val () = StrLru.insertWeighted (o1, "a", 1, most)
            val refused = (StrLru.insertWeighted (o1, "b", 2, 1); false) handle Overflow => true
            val kept = StrLru.size o1 = 1 andalso StrLru.totalWeight o1 = most
                       andalso StrLru.peek (o1, "b") = NONE andalso StrLru.peek (o1, "a") = SOME 1
            val () = StrLru.insertWeighted (o1, "a", 3, 1)
            val () = StrLru.insertWeighted (o1, "b", 4, 1)
          in
            check ("a total weight above the largest int is refused, and the cache goes on",
                   refused andalso kept andalso StrLru.size o1 = 2 andalso StrLru.totalWeight o1 = 2
                   andalso StrLru.peek (o1, "a") = SOME 3 andalso StrLru.peek (o1, "b") = SOME 4)
          end
    end

  (* ---- 15. Glob ---- *)

  fun testGlob () =
    let
      val longAs = String.implode (List.tabulate (200, fn _ => #"a"))
      val pathoPat = String.concat (List.tabulate (40, fn _ => "a*")) ^ "b"
      val pathoMatch = longAs ^ "b"
      val pathoFail = longAs ^ "c"
      val compGreek = Glob.compileUtf8 "[\206\177-\207\137]?*"
      val compPatho = Glob.compileUtf8 (String.concat (List.tabulate (40, fn _ => "\228\184\173*")) ^ "\240\159\152\128")
      val longCjk = String.concat (List.tabulate (200, fn _ => "\228\184\173"))
      (* O(n) compile regression against unclosed '[' quadratic DoS & stack depth *)
      val manyOpen = String.implode (List.tabulate (20000, fn _ => #"["))
      val manyStars = String.implode (List.tabulate (20000, fn _ => #"*")) ^ "a"
      val manyOpenUtf8 = manyOpen ^ "\195\169"
    in
      check ("basic wildcards",
             Glob.matches ("", "")
             andalso not (Glob.matches ("", "a"))
             andalso Glob.matches ("*", "")
             andalso Glob.matches ("*", "anything/at/all")
             andalso Glob.matches ("***", "")
             andalso Glob.matches ("a**b", "ab")
             andalso Glob.matches ("a?c", "abc")
             andalso not (Glob.matches ("a?c", "ac"))
             andalso Glob.matches ("lib/*/test_[0-9]?.sml", "lib/io/test_4a.sml")
             andalso not (Glob.matches ("lib/*/test_[0-9]?.sml", "lib/io/test_aa.sml")));
      check ("char classes, negation & edge cases",
             Glob.matches ("[abc]", "b")
             andalso Glob.matches ("[a-z]", "m")
             andalso Glob.matches ("[!0-9]", "x")
             andalso not (Glob.matches ("[!0-9]", "5"))
             andalso Glob.matches ("[^a-f]", "z")
             andalso not (Glob.matches ("[^a-f]", "c"))
             andalso Glob.matches ("[]a]", "]")
             andalso Glob.matches ("[]a]", "a")
             andalso not (Glob.matches ("[]a]", "b"))
             andalso Glob.matches ("[!]]", "a")
             andalso not (Glob.matches ("[!]]", "]"))
             andalso Glob.matches ("[^]]", "a")
             andalso not (Glob.matches ("[^]]", "]"))
             andalso Glob.matches ("[]-a]", "]")
             andalso Glob.matches ("[]-a]", "^")
             andalso Glob.matches ("[]-a]", "a")
             andalso not (Glob.matches ("[]-a]", "b"))
             andalso Glob.matches ("[a-]", "a")
             andalso Glob.matches ("[a-]", "-")
             andalso not (Glob.matches ("[a-]", "b"))
             andalso Glob.matches ("[-a]", "-")
             andalso Glob.matches ("[-a]", "a")
             andalso Glob.matches ("[--0]", ".")
             andalso Glob.matches ("[-]", "-")
             andalso Glob.matches ("[]", "[]")
             andalso Glob.matches ("[!]", "[!]")
             andalso Glob.matches ("[^]", "[^]")
             andalso Glob.matches ("[a-z", "[a-z")
             andalso Glob.matches ("[!a", "[!a")
             andalso Glob.matches ("[[a]", "[")
             andalso not (Glob.matches ("[z-a]", "m"))
             andalso Glob.matches ("[!z-a]", "m"));
      check ("case insensitive",
             Glob.matchesCaseInsensitive ("*.SML", "foo.sml")
             andalso Glob.matchesCaseInsensitive ("ReadMe.[tT][xX][tT]", "readme.TXT")
             andalso Glob.matchesCaseInsensitive ("[a-z]", "M")
             andalso Glob.matchesCaseInsensitive ("[A-Z]", "m")
             andalso Glob.matchesCaseInsensitive ("[!a-z]", "5")
             andalso not (Glob.matchesCaseInsensitive ("[!a-z]", "M"))
             andalso Glob.matchesCaseInsensitive ("[Z-a]", "z")
             andalso Glob.matchesCaseInsensitive ("[Z-a]", "A")
             andalso not (Glob.matches ("*.SML", "foo.sml")));
      check ("linear-time pathological backtracking & unclosed '[' DoS",
             Glob.matches (pathoPat, pathoMatch)
             andalso not (Glob.matches (pathoPat, pathoFail))
             andalso Glob.matches (manyOpen, manyOpen)
             andalso not (Glob.matches (manyOpen, "x"))
             andalso Glob.matches (manyOpen ^ "[]", "[")
             andalso not (Glob.matches (manyOpen ^ "[]", manyOpen ^ "[]"))
             andalso Glob.matches ("]" ^ manyOpen, "]" ^ manyOpen)
             andalso Glob.matches (manyStars, "xxxa")
             andalso not (Glob.matches (manyStars, "xxxb"))
             andalso Glob.matchesUtf8 (manyOpenUtf8, manyOpenUtf8)
             andalso not (Glob.matchesUtf8 (manyOpenUtf8, "x")));
      check ("utf8 codepoint matching and compileUtf8",
             Glob.matchesUtf8 ("a?c", "a\195\169c")
             andalso Glob.matchesUtf8 ("a?c", "a\228\184\173c")
             andalso Glob.matchesUtf8 ("a?c", "a\240\159\152\128c")
             andalso not (Glob.matches ("a?c", "a\195\169c"))
             andalso not (Glob.matchesUtf8 ("a?c", "a\195\169\195\169c"))
             andalso Glob.matchesUtf8 ("[!a-z]", "\195\169")
             andalso not (Glob.matchesUtf8 ("[a-z]", "\195\169"))
             andalso Glob.matchesUtf8 ("[]\195\169]", "]")
             andalso Glob.matchesUtf8 ("[]\195\169]", "\195\169")
             andalso Glob.matchesCompiledUtf8 (compGreek, "\206\178x")
             andalso Glob.matchesCompiledUtf8 (compGreek, "\206\177\240\159\152\128tail")
             andalso not (Glob.matchesCompiledUtf8 (compGreek, "a\206\178"))
             andalso Glob.matchesUtf8 ("?", "\255")
             andalso Glob.matchesUtf8 ("\239\191\189", "\255")
             andalso Glob.matchesUtf8 ("???", "\224\159\128")
             andalso Glob.matchesUtf8 ("?", "\224\160")
             andalso Glob.matchesUtf8 ("??", "\192\175")
             andalso Glob.matchesCompiledUtf8 (compPatho, longCjk ^ "\240\159\152\128")
             andalso not (Glob.matchesCompiledUtf8 (compPatho, longCjk ^ "x")))
    end

  val tests =
    Test.describe "collections"
      [Test.it "ord-map" testOrdMap,
       Test.it "ord-set" testOrdSet,
       Test.it "hash" testHash,
       Test.it "hash-table" testHashTable,
       Test.it "intern-table" testInternTable,
       Test.it "dyn-array" testDynArray,
       Test.it "dyn-array-changed" testDynArrayChanged,
       Test.it "char-buf" testCharBuf,
       Test.it "queue" testQueue,
       Test.it "list-sort" testListSort,
       Test.it "array-and-vector-sort" testArrayAndVectorSort,
       Test.it "binary-search" testBinarySearch,
       Test.it "graph" testGraph,
       Test.it "priority-queue" testPriorityQueue,
       Test.it "lru-cache" testLruCache,
       Test.it "glob" testGlob]
end

structure CollectionsMain =
  Main (struct val name = "collections" val tests = CollectionsTest.tests end)
val () = CollectionsMain.main ()
