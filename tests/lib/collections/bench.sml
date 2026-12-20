(* libraries: test/unit random *)
(* Deterministic microbenchmark suite for lib/collections
   (docs/plans/lib/lib-refactor1.md, M1 & D12).

   Default invocation (no --bench argument) runs fast smoke checks under
   Test.describe "collections/bench" + Main so `make test-lib` stays fast.
   Passing `--bench` runs full workloads suitable for `bin/runevm --count`. *)
structure CollectionsBench =
struct
  val check = Expect.that

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun printHeader () =
    (print "Collections M1 Benchmark Suite\n\n";
     print ("| " ^ padR (40, "Workload") ^ " | " ^ padR (18, "Scope") ^ " | "
            ^ padL (10, "Time (ms)") ^ " | Result |\n");
     print ("|" ^ CharVector.tabulate (42, fn _ => #"-")
            ^ "|" ^ CharVector.tabulate (20, fn _ => #"-")
            ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
            ^ "|--------|\n"))

  fun printRow (name, scope, ms, detail) =
    print ("| " ^ padR (40, name) ^ " | " ^ padR (18, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ detail ^ " |\n")

  (* Deterministic LCG safe on 31-bit hosts *)
  fun nextRand (state : Word32.word) : Word32.word =
    Word32.+ (Word32.* (state, 0wx0019660D), 0wx3C6EF35F)

  fun randInt (state : Word32.word) : int * Word32.word =
    let
      val s' = nextRand state
      val v = Word32.toInt (Word32.andb (Word32.>> (s', 0w8), 0wx00FFFFFF))
    in
      (v, s')
    end

  fun workOrdMap (n : int) : int =
    let
      fun build (i, st, m) =
        if i >= n then m
        else
          let
            val (k, st') = randInt st
          in
            build (i + 1, st', IntMap.insert (m, k, i))
          end
      val m = build (0, 0w12345, IntMap.empty)
      fun query (i, st, acc) =
        if i >= n then acc
        else
          let
            val (k, st') = randInt st
            val hit = case IntMap.find (m, k) of SOME v => v | NONE => 0
          in
            query (i + 1, st', acc + hit)
          end
      val hits = query (0, 0w12345, 0)
      fun delHalf (i, st, acc) =
        if i >= n div 2 then acc
        else
          let
            val (k, st') = randInt st
          in
            delHalf (i + 1, st', IntMap.remove (acc, k))
          end
      val mHalf = delHalf (0, 0w12345, m)
    in
      IntMap.size mHalf + (hits mod 1000)
    end

  fun workListSort (n : int) : int =
    let
      fun gen (0, _, acc) = acc
        | gen (i, st, acc) =
            let val (v, st') = randInt st
            in gen (i - 1, st', v :: acc) end
      val xs = gen (n, 0w54321, [])
      val sorted = ListSort.sort Int.compare xs
    in
      if ListSort.isSorted Int.compare sorted then List.length sorted else ~1
    end

  fun workArraySortReals (n : int, inPlace : bool) : int =
    let
      val st = ref 0w98765
      val arr = Array.tabulate (n, fn _ =>
        let
          val (v, s') = randInt (!st)
        in
          st := s';
          Real.fromInt v * 0.000123456
        end)
      val () =
        if inPlace then ArraySort.sortInPlace Real.compare arr
        else ArraySort.sort Real.compare arr
    in
      if ArraySort.isSorted Real.compare arr then Array.length arr else ~1
    end

  fun workHashAndIntern (n : int) : int =
    let
      val tbl = IntTable.new n
      fun fill i =
        if i >= n then ()
        else (IntTable.insert (tbl, i * 31, i); fill (i + 1))
      val () = fill 0
      fun lookupAll (i, acc) =
        if i >= n then acc
        else
          let
            val v = case IntTable.find (tbl, i * 31) of SOME x => x | NONE => 0
          in
            lookupAll (i + 1, acc + (v mod 7))
          end
      val sum = lookupAll (0, 0)
      val intern = StringIntern.new (n div 4)
      val poolSize = Int.max (1, n div 4)
      fun internLoop (i, acc) =
        if i >= n then acc
        else
          let
            val id = StringIntern.intern (intern, "k_" ^ Int.toString (i mod poolSize))
          in
            internLoop (i + 1, acc + (id mod 11))
          end
      val iSum = internLoop (0, 0)
    in
      IntTable.size tbl + StringIntern.size intern + ((sum + iSum) mod 100)
    end

  fun workCharBufAndDynArray (n : int) : int =
    let
      val buf = CharBuf.new 64
      fun appendLoop i =
        if i >= n then ()
        else (CharBuf.pushString (buf, "abcdefghij"); CharBuf.pushChar (buf, #"\n"); appendLoop (i + 1))
      val () = appendLoop 0
      val s = CharBuf.toString buf
      val da = DynArray.new (16, 0)
      fun pushLoop i = if i >= n then () else (DynArray.push (da, i); pushLoop (i + 1))
      val () = pushLoop 0
      fun popHalf i = if i >= n div 2 then () else (ignore (DynArray.pop da); popHalf (i + 1))
      val () = popHalf 0
    in
      String.size s + DynArray.length da
    end

  fun workGraph (n : int) : int =
    let
      fun dagAdj i =
        if i + 2 < n then [i + 1, i + 2]
        else if i + 1 < n then [i + 1]
        else []
      val (nc, _) = DigraphOrder.sccInt (n, dagAdj)
      val topoLen =
        case DigraphOrder.topoSortInt (n, dagAdj) of
          DigraphOrder.TopoOrder ord => List.length ord
        | DigraphOrder.TopoCycle _ => ~1
    in
      nc + topoLen
    end

  fun runBench () =
    let
      val () = printHeader ()
      val (r1, t1) = timeMs (fn () => workOrdMap 10000)
      val () = printRow ("1. OrdMap (IntMap 10k ins/find/rem)", "10,000 keys", t1, "res=" ^ Int.toString r1)
      val (r2, t2) = timeMs (fn () => workListSort 10000)
      val () = printRow ("2. ListSort.sort (random ints)", "10,000 elems", t2, "len=" ^ Int.toString r2)
      val (r3, t3) = timeMs (fn () => workArraySortReals (10000, false))
      val () = printRow ("3a. ArraySort.sort (stable reals)", "10,000 reals", t3, "len=" ^ Int.toString r3)
      val (r4, t4) = timeMs (fn () => workArraySortReals (10000, true))
      val () = printRow ("3b. ArraySort.sortInPlace (reals)", "10,000 reals", t4, "len=" ^ Int.toString r4)
      val (r5, t5) = timeMs (fn () => workHashAndIntern 10000)
      val () = printRow ("4. IntTable + StringIntern", "10,000 ops", t5, "res=" ^ Int.toString r5)
      val (r6, t6) = timeMs (fn () => workCharBufAndDynArray 20000)
      val () = printRow ("5. CharBuf + DynArray", "20,000 ops", t6, "res=" ^ Int.toString r6)
      val (r7, t7) = timeMs (fn () => workGraph 10000)
      val () = printRow ("6. DigraphOrder.sccInt + topoSortInt", "10,000 nodes", t7, "res=" ^ Int.toString r7)
      val total = t1 + t2 + t3 + t4 + t5 + t6 + t7
    in
      printRow ("TOTAL", "M1 collections", total, "deterministic")
    end

  fun smoke () =
    (check ("ord-map smoke", workOrdMap 200 > 0);
     check ("list-sort smoke", workListSort 200 = 200);
     check ("array-sort smoke", workArraySortReals (200, false) = 200 andalso workArraySortReals (200, true) = 200);
     check ("hash-intern smoke", workHashAndIntern 200 > 0);
     check ("charbuf-dynarray smoke", workCharBufAndDynArray 200 = 200 * 11 + 100);
     check ("graph smoke", workGraph 200 = 400))

  val tests =
    Test.describe "collections/bench"
      [Test.it "smoke" smoke]
end

structure CollectionsBenchMain =
  Main (struct val name = "collections/bench" val tests = CollectionsBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then CollectionsBench.runBench ()
    else CollectionsBenchMain.main ()
  end
