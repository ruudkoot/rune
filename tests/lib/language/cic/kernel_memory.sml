(* libraries: test/unit test/property collections *)
(* The memory of a kernel and the limits of a check (lib/language/cic). That a
   program which passes a limit ends with its verdict and code, the stack's
   among them, is a test of rtt's: rtt/limits. *)
structure KernelMemoryTest =
struct
  structure M = KernelMemory

  val eqInt = Expect.eq Int.toString
  val eqInts = Expect.eq (fn xs => String.concatWith " " (map Int.toString xs))

  fun runsOut (what, f) =
    Expect.raises (what, fn Verdict.Stop (Verdict.OutOfResources, _) => true | _ => false, fn () => ignore (f ()))
  fun domain (what, f) = Expect.raises (what, fn Domain => true | _ => false, fn () => ignore (f ()))

  fun memory (most, kept, identities) = M.new {most = most, kept = kept, identities = identities}
  fun counts m = let val {entries, within, after, identities} = M.counts m in [entries, within, after, identities] end
  fun number m = M.number (M.fresh m)

  val top = 65536 * 32768

  val identities =
    Test.it "identities" (fn () =>
      let
        val m = memory (10, 0, 5)
      in
        eqInts ("in order", [0, 1, 2, 3, 4], fn () => List.tabulate (5, fn _ => number m));
        runsOut ("past the bound", fn () => M.fresh m);
        runsOut ("and again", fn () => M.fresh m);
        M.declared m;
        eqInts ("they begin again where half are gone", [0, 1], fn () => List.tabulate (2, fn _ => number m));
        eqInts ("all are counted", [0, 0, 1, 7], fn () => counts m);
        eqInt ("a number", top - 1, fn () => M.number (M.id (top - 1)));
        app (fn n => runsOut ("the number " ^ Int.toString n, fn () => M.id n)) [top, valOf Int.maxInt, ~1, valOf Int.minInt];
        domain ("identities past 2^31", fn () => memory (1, 0, top + 1));
        domain ("no identities", fn () => memory (1, 0, 0));
        domain ("no entries", fn () => memory (0, 0, 1));
        domain ("less than none kept", fn () => memory (1, ~1, 1));
        Expect.that ("the standard bounds", (ignore (M.new M.standard); true))
      end)

  (* As many as a table's piece of them and more. *)
  val many =
    Test.it "a great many identities" (fn () =>
      let
        val m = memory (10, 0, 200001)
        fun go i = if i = 200001 then true else number m = i andalso go (i + 1)
      in
        Expect.that ("200,001 in order", go 0);
        runsOut ("and no more", fn () => M.fresh m)
      end)

  val half = Gen.frequency [(1, Gen.elements (Vector.fromList [0, 1, top - 2, top - 1])), (2, Gen.intRange (0, top - 1)), (2, Gen.intRange (0, 5))]

  val pairs =
    Test.property "a key of two is of no other two" (fn () =>
      Prop.forAllGen (Gen.pair (Gen.pair (half, half), Gen.pair (half, half)),
                      Show.pair (Show.pair (Show.int, Show.int), Show.pair (Show.int, Show.int)))
        (fn (p, q) =>
           let
             val m = memory (2, 0, 1)
             val t = M.table (m, ~1)
             fun key (i, j) = M.pair (M.id i, M.id j)
           in
             M.add (t, key p, 1);
             Prop.holds (M.find (t, key q) = (if p = q then 1 else ~1))
           end))

  val emptying =
    Test.it "emptying" (fn () =>
      let
        val m = memory (4, 2, 1000)
        val a = M.table (m, ~1)
        val b = M.table (m, "")
        val told = ref 0
        val () = M.onEmpty (m, fn () => told := !told + 1)
        fun add n = app (fn i => M.add (a, M.one (M.id i), i)) (List.tabulate (n, fn i => i))
        fun has i = M.find (a, M.one (M.id i))
        val () = app (fn _ => ignore (M.fresh m)) [1, 2, 3]
      in
        add 2;
        M.declared m;
        eqInts ("two may be kept", [2, 0, 0, 3], fn () => counts m);
        eqInt ("and the identities go on", 3, fn () => number m);
        M.add (b, M.one (M.id 0), "b");
        M.declared m;
        eqInts ("three may not", [0, 0, 1, 4], fn () => counts m);
        eqInt ("nor what is kept elsewhere", 1, fn () => !told);
        Expect.that ("both are empty", has 0 = ~1 andalso M.find (b, M.one (M.id 0)) = "");
        eqInt ("and the identities begin again", 0, fn () => number m);
        add 4;
        eqInt ("four are held", 3, fn () => has 3);
        M.add (a, M.one (M.id 4), 4);
        eqInts ("five are not", [1, 1, 1, 5], fn () => counts m);
        eqInt ("nor then what is kept elsewhere", 2, fn () => !told);
        eqInt ("the identities go on within a declaration", 1, fn () => number m);
        M.empty m;
        eqInts ("nothing is left where two may be kept", [0, 1, 2, 6], fn () => counts m);
        eqInt ("nor what is kept elsewhere", 3, fn () => !told);
        eqInt ("and the identities begin again", 0, fn () => number m)
      end)

  val nothingKept =
    Test.it "nothing kept after a declaration" (fn () =>
      let
        val m = memory (100, 0, 1000)
        val t = M.table (m, ~1)
        fun declaration n =
          let val i = M.fresh m
          in
            M.add (t, M.one i, n);
            Expect.that ("its own answer", M.find (t, M.one i) = n);
            M.declared m;
            M.number i
          end
      in
        eqInts ("each begins anew", [0, 0, 0], fn () => map declaration [1, 2, 3]);
        eqInts ("counts", [0, 0, 3, 3], fn () => counts m)
      end)

  (* A table that answers what a function says, whatever the bound does. *)
  val answers =
    Test.property "an answer is the right one or none" (fn () =>
      Prop.forAllGen (Gen.triple (Gen.intRange (1, 30), Gen.intRange (0, 30),
                                  Gen.list (Gen.option (Gen.pair (Gen.intRange (0, 9), Gen.intRange (0, 9))))),
                      Show.triple (Show.int, Show.int, Show.list (Show.option (Show.pair (Show.int, Show.int)))))
        (fn (most, kept, steps) =>
           let
             val m = memory (most, kept, top)
             val t = M.table (m, ~1)
             fun step NONE = (M.declared m; #entries (M.counts m) <= kept)
               | step (SOME (i, j)) =
                   let
                     val k = M.pair (M.id i, M.id j)
                     val right = 10 * i + j
                     val got = M.find (t, k)
                   in
                     M.add (t, k, right);
                     (got = right orelse got = ~1) andalso M.find (t, k) = right andalso #entries (M.counts m) <= most
                   end
           in
             Prop.holds (List.all step steps)
           end))

  (* ---- Limits ---- *)

  fun limits (heap, time) = {heap = heap, time = time}
  fun stops (what, part, f) =
    Expect.raises (what, fn Verdict.Stop (Verdict.OutOfResources, why) => String.isSubstring part why | _ => false,
                   fn () => ignore (f ()))

  val time =
    Test.it "time" (fn () =>
      let
        val m = M.new M.standard
        fun forever () = (ignore (M.fresh m); forever ())
      in
        stops ("none", "0 s", fn () => CheckLimits.start (limits (NONE, SOME Time.zeroTime)));
        stops ("still none", "time", CheckLimits.poll);
        stops ("as identities are given", "time",
               fn () => (CheckLimits.start (limits (NONE, SOME (Time.fromMilliseconds 20))); forever ()));
        stops ("at a declaration's end", "time", fn () => M.declared m);
        CheckLimits.start (limits (NONE, NONE));
        M.declared m;
        CheckLimits.start (limits (NONE, SOME (Time.fromSeconds 1000000)));
        M.declared m
      end)

  val heap =
    Test.it "the heap" (fn () =>
      let
        val m = M.new M.standard
        fun grow (xs, 0) = (M.declared m; grow (xs, 1000))
          | grow (xs, i) = grow (i :: xs, i - 1)
      in
        domain ("of nothing", fn () => CheckLimits.start (limits (SOME 0, NONE)));
        CheckLimits.start (limits (SOME (32 * 1048576), NONE));
        stops ("a list without end", "memory, 32 MiB", fn () => grow ([], 1000));
        CheckLimits.start (limits (SOME (32 * 1048576), NONE));
        stops ("a second time", "memory", fn () => grow ([], 1000));
        CheckLimits.start (limits (NONE, NONE));
        Expect.that ("afterwards there is room", List.length (List.tabulate (3000000, fn i => i)) = 3000000)
      end)

  val reasons =
    Test.it "what an exception says" (fn () =>
      let
        fun of' e = Option.map (Verdict.toString o #1) (CheckLimits.reason e)
      in
        Expect.that ("a verdict", CheckLimits.reason (Verdict.Stop (Verdict.Rejected, "x")) = SOME (Verdict.Rejected, "x"));
        Expect.that ("no exception accepts", CheckLimits.reason (Verdict.Stop (Verdict.Accepted, "x")) = NONE);
        Expect.that ("a size", of' Size = SOME "out of resources");
        Expect.that ("a full store", of' TermStore.Full = SOME "out of resources");
        Expect.that ("a fault", map of' [Div, Subscript, Fail "x", Overflow] = [NONE, NONE, NONE, NONE])
      end)

  val suite =
    Test.describe "language/cic/kernel_memory"
      [identities, many, pairs, emptying, nothingKept, answers, reasons, time, heap]
end

structure KernelMemoryMain = Main (struct val name = "language/cic/kernel_memory" val tests = KernelMemoryTest.suite end)
val () = KernelMemoryMain.main ()
