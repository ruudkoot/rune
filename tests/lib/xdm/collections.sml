(* libraries: test/unit *)
(* Unit tests for Xdm lazy sequences, persistent maps, persistent arrays
   and function items (docs/plans/lib/xml-part2.md, M4). *)
structure XdmCollectionsTests =
struct
  val check = Expect.that

  fun intAtom n = XdmAtomic.mkAtomic (XdmAtomic.Integer, XdmAtomic.AInteger (IntInf.fromInt n))
  fun intItem n = Xdm.Atomic (intAtom n)
  fun intSeq n = Xdm.singleton (intItem n)
  fun itemToInt (Xdm.Atomic {value = XdmAtomic.AInteger n, ...}) = IntInf.toInt n
    | itemToInt _ = ~999999

  fun testLazySeq () =
    let
      val evals = ref 0
      fun naturalsFrom k =
        Xdm.fromThunk (fn () =>
          (evals := !evals + 1;
           SOME (intItem k, naturalsFrom (k + 1))))
      val nats = naturalsFrom 1
      val first5 = Xdm.takeSeq (5, nats)
      val firstList = List.map itemToInt (Xdm.toList first5)
      val evalsAfterFirst = !evals
      (* Re-traversing the exact same memoized lazy sequence must not re-evaluate *)
      val secondList = List.map itemToInt (Xdm.toList first5)
      val evalsAfterSecond = !evals

      val evens = Xdm.filterSeq (fn it => itemToInt it mod 2 = 0) (naturalsFrom 1)
      val doubled = Xdm.mapSeq (fn it => intItem (itemToInt it * 10)) (Xdm.takeSeq (4, evens))
      val expanded = Xdm.concatMapSeq (fn it => Xdm.fromList [it, intItem (itemToInt it + 100)]) (Xdm.fromList [intItem 1, intItem 2])
      val dropped = Xdm.takeSeq (3, Xdm.dropSeq (10, naturalsFrom 1))

      (* Deep left-nested append chain to test stack safety *)
      fun buildLeftNested (0, acc) = acc
        | buildLeftNested (k, acc) = buildLeftNested (k - 1, Xdm.append (acc, intSeq k))
      val deep = buildLeftNested (2000, Xdm.empty)
    in
      check ("empty", Xdm.isEmpty Xdm.empty andalso Xdm.count Xdm.empty = 0 andalso not (isSome (Xdm.head Xdm.empty)));
      check ("take 5 from infinite", firstList = [1, 2, 3, 4, 5]);
      check ("evaluated only 5 thunks", evalsAfterFirst = 5);
      check ("memoized re-traversal", secondList = [1, 2, 3, 4, 5] andalso evalsAfterSecond = 5);
      check ("filter + map lazy", List.map itemToInt (Xdm.toList doubled) = [20, 40, 60, 80]);
      check ("concatMapSeq", List.map itemToInt (Xdm.toList expanded) = [1, 101, 2, 102]);
      check ("dropSeq + takeSeq", List.map itemToInt (Xdm.toList dropped) = [11, 12, 13]);
      check ("deep left-nested append count", Xdm.count deep = 2000);
      check ("deep head", Option.map itemToInt (Xdm.head deep) = SOME 2000)
    end

  fun testPersistentMap () =
    let
      val kInt = XdmAtomic.parseLexical (XdmAtomic.Integer, "9007199254740993")
      val kDbl = XdmAtomic.parseLexical (XdmAtomic.Double, "9007199254740992.0e0")
      val kStr = XdmAtomic.parseLexical (XdmAtomic.String, "hello")
      val kUri = XdmAtomic.parseLexical (XdmAtomic.AnyURI, "hello")
      val kUnt = XdmAtomic.parseLexical (XdmAtomic.UntypedAtomic, "hello")
      val kNanF = XdmAtomic.parseLexical (XdmAtomic.Float, "NaN")
      val kNanD = XdmAtomic.parseLexical (XdmAtomic.Double, "NaN")
      val kNegZ = XdmAtomic.parseLexical (XdmAtomic.Double, "-0.0")
      val kZero = intAtom 0

      val m0 = Xdm.mapEmpty
      val m1 = Xdm.mapPut (m0, kInt, intSeq 1)
      val m2 = Xdm.mapPut (m1, kDbl, intSeq 2)
      val m3 = Xdm.mapPut (m2, kStr, intSeq 3)
      val m4 = Xdm.mapPut (m3, kNanF, intSeq 4)
      val m5 = Xdm.mapPut (m4, kNegZ, intSeq 5)
      (* Updating with unified key replaces entry without growing size *)
      val m6 = Xdm.mapPut (m5, kUri, intSeq 30)
      val m7 = Xdm.mapRemove (m6, kZero)

      (* Stress AVL with 200 inserts and 100 deletes *)
      fun insRange (i, n, m) =
        if i > n then m
        else insRange (i + 1, n, Xdm.mapPut (m, intAtom ((i * 37) mod 200), intSeq i))
      val big = insRange (1, 200, Xdm.mapEmpty)
      fun delEven (i, m) =
        if i >= 200 then m
        else delEven (i + 2, Xdm.mapRemove (m, intAtom i))
      val bigHalf = delEven (0, big)
      fun valOfInt sOpt = Option.map (fn s => itemToInt (valOf (Xdm.head s))) sOpt
    in
      check ("immutable m0 empty", Xdm.mapSize m0 = 0);
      check ("distinct 2^53+1 vs 2^53 double", Xdm.mapSize m2 = 2);
      check ("lookup 2^53+1", valOfInt (Xdm.mapGet (m5, kInt)) = SOME 1);
      check ("lookup 2^53 double", valOfInt (Xdm.mapGet (m5, kDbl)) = SOME 2);
      check ("lookup string via anyURI & untyped",
        valOfInt (Xdm.mapGet (m5, kUri)) = SOME 3 andalso
        valOfInt (Xdm.mapGet (m5, kUnt)) = SOME 3);
      check ("lookup float NaN via double NaN", valOfInt (Xdm.mapGet (m5, kNanD)) = SOME 4);
      check ("lookup -0.0 via int 0", valOfInt (Xdm.mapGet (m5, kZero)) = SOME 5);
      check ("update via unified key keeps size", Xdm.mapSize m6 = 5 andalso valOfInt (Xdm.mapGet (m6, kStr)) = SOME 30);
      check ("m5 untouched after m6 update", valOfInt (Xdm.mapGet (m5, kStr)) = SOME 3);
      check ("remove -0.0 via int 0", Xdm.mapSize m7 = 4 andalso not (Xdm.mapContains (m7, kNegZ)));
      check ("entries count matches size", List.length (Xdm.mapEntries m6) = 5 andalso List.length (Xdm.mapKeys m6) = 5);
      check ("AVL 200 inserts", Xdm.mapSize big = 200);
      check ("AVL 100 deletes", Xdm.mapSize bigHalf = 100);
      check ("AVL odds present, evens gone",
        Xdm.mapContains (bigHalf, intAtom 199) andalso not (Xdm.mapContains (bigHalf, intAtom 198)))
    end

  fun testPersistentArray () =
    let
      val a0 = Xdm.arrayEmpty
      val a1 = Xdm.arrayFromList (List.tabulate (300, fn i => intSeq (i + 1)))
      val a2 = Xdm.arrayPut (a1, 1, intSeq 999)
      val a3 = Xdm.arrayPut (a2, 300, intSeq 888)
      val a4 = Xdm.arrayAppend (a3, intSeq 777)
      val sub = Xdm.arraySubarray (a1, 15, 5)
      val subEmptyEnd = Xdm.arraySubarray (a1, 301, 0)
      fun getInt (a, i) = itemToInt (valOf (Xdm.head (Xdm.arrayGet (a, i))))
    in
      check ("empty size 0", Xdm.arraySize a0 = 0);
      check ("300-elem size", Xdm.arraySize a1 = 300);
      check ("all 300 readable across radix levels",
        List.all (fn i => getInt (a1, i + 1) = i + 1) (List.tabulate (300, fn i => i)));
      check ("persistent put leaves a1 intact",
        getInt (a1, 1) = 1 andalso getInt (a2, 1) = 999 andalso getInt (a3, 300) = 888 andalso getInt (a1, 300) = 300);
      check ("append grows to 301", Xdm.arraySize a4 = 301 andalso getInt (a4, 301) = 777);
      check ("subarray 15..19",
        List.map (fn s => itemToInt (valOf (Xdm.head s))) (Xdm.arrayToList sub) = [15, 16, 17, 18, 19]);
      check ("subarray empty at size+1", Xdm.arraySize subEmptyEnd = 0);
      check ("get 0 raises Subscript",
        (ignore (Xdm.arrayGet (a1, 0)); false) handle Subscript => true);
      check ("get 301 raises Subscript",
        (ignore (Xdm.arrayGet (a1, 301)); false) handle Subscript => true);
      check ("put 0 raises Subscript",
        (ignore (Xdm.arrayPut (a1, 0, Xdm.empty)); false) handle Subscript => true);
      check ("subarray start=maxInt raises Subscript without Overflow",
        case Int.maxInt of
          SOME mx => ((ignore (Xdm.arraySubarray (a1, mx, 1)); false) handle Subscript => true)
        | NONE => true);
      check ("subarray len=maxInt raises Subscript without Overflow",
        case Int.maxInt of
          SOME mx => ((ignore (Xdm.arraySubarray (a1, 2, mx)); false) handle Subscript => true)
        | NONE => true);
      let
        (* Large left-nested append chain verifies O(N) re-association and stack safety *)
        fun buildLeft (0, acc) = acc
          | buildLeft (k, acc) = buildLeft (k - 1, Xdm.append (acc, intSeq k))
        val seq5000 = buildLeft (5000, Xdm.empty)
        val fromLarge = Xdm.fromList (List.tabulate (5000, fn i => intItem i))
      in
        check ("5000 left-nested appends drain cleanly in O(N)", Xdm.count seq5000 = 5000);
        check ("5000-item fromList stack-safe", Xdm.count fromLarge = 5000)
      end
    end

  fun testFuncItem () =
    let
      val addFn = Xdm.makeFunc {
        name = SOME {uri = SOME "urn:test", localName = "add", prefix = SOME "t"},
        arity = 2,
        call = fn [a, b] =>
          intSeq (itemToInt (valOf (Xdm.head a)) + itemToInt (valOf (Xdm.head b)))
        | _ => raise Domain
      }
      val res = Xdm.callFunc (addFn, [intSeq 17, intSeq 25])
    in
      check ("funcArity", Xdm.funcArity addFn = 2);
      check ("funcName", Option.map #localName (Xdm.funcName addFn) = SOME "add");
      check ("callFunc result", Option.map itemToInt (Xdm.head res) = SOME 42);
      check ("arity mismatch raises Domain",
        (ignore (Xdm.callFunc (addFn, [intSeq 1])); false) handle Domain => true)
    end

  val tests =
    Test.describe "xdm/collections"
      [Test.it "lazy-sequences" testLazySeq,
       Test.it "persistent-maps" testPersistentMap,
       Test.it "persistent-arrays" testPersistentArray,
       Test.it "function-items" testFuncItem]
end

structure XdmCollectionsTestsMain = Main (struct val name = "xdm/collections" val tests = XdmCollectionsTests.tests end)
val () = XdmCollectionsTestsMain.main ()
