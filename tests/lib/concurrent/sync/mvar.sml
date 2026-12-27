(* libraries: test/unit *)
(* MVar: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml). *)
structure MVarTest =
struct
  val int = Expect.eq Int.toString
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  val option = Expect.eq (fn NONE => "NONE" | SOME i => "SOME " ^ Int.toString i)
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun until f = if f () then () else (Fiber.yield (); until f)
  fun fibers (n, f) =
    let
      val over = Atomic.new 0
      val fs = List.map (fn i => Fiber.spawn (fn () => (f i; ignore (Atomic.fetchAdd (over, 1))))) (range (0, n))
    in (fs, fn () => until (fn () => Atomic.get over = n)) end
  fun sort l =
    let fun put (x : int, []) = [x] | put (x, y :: r) = if x <= y then x :: y :: r else y :: put (x, r)
    in List.foldl put [] l end

  fun alone () =
    let val m = MVar.empty ()
    in
      option ("empty", NONE, fn () => MVar.tryTake m);
      MVar.put (m, 1);
      Expect.that ("full", not (MVar.tryPut (m, 2)));
      int ("read", 1, fn () => MVar.read m);
      int ("and there still", 1, fn () => MVar.take m);
      option ("empty again", NONE, fn () => MVar.tryTake m);
      Expect.that ("put where there is room", MVar.tryPut (m, 3));
      MVar.modify (m, fn x => x + 1);
      int ("modified", 4, fn () => MVar.read m);
      Expect.raises ("an exception", fn Empty => true | _ => false, fn () => MVar.modify (m, fn _ => hd []));
      int ("the value put back", 4, fn () => MVar.take m);
      int ("a new one", 5, fn () => MVar.take (MVar.new 5))
    end

  (* values that go from hand to hand: each once, and one fiber's in its order *)
  fun handed () =
    let
      val m = MVar.empty () and got = MVar.new []
      val (_, makers) = fibers (3, fn k => List.app (fn i => MVar.put (m, 10 * k + i)) (range (0, 10)))
      val (_, users) = fibers (2, fn _ => let val mine = List.tabulate (15, fn _ => MVar.take m) in MVar.modify (got, fn l => mine :: l) end)
      val () = (makers (); users ())
      val parts = MVar.take got
    in
      ints ("each once", range (0, 30), fn () => sort (List.concat parts));
      List.app (fn part => List.app (fn k => let val mine = List.filter (fn i => i div 10 = k) part
                                             in ints ("in order", sort mine, fn () => mine) end) (range (0, 3))) parts
    end

  fun modified () =
    let
      val m = MVar.new 0
      val (_, over) = fibers (5, fn i => times (12, fn () =>
        if i = 0 then MVar.modify (m, fn _ => raise Empty) handle Empty => ()
        else MVar.modify (m, fn x => (if i mod 2 = 0 then Fiber.yield () else (); x + 1))))
    in over (); int ("each once", 48, fn () => MVar.read m) end

  fun settle () = times (100, Fiber.yield)
  (* those who read share a value with the one that takes it, where they are in
     line before it is *)
  fun readers () =
    if Fiber.workers () > 1 then ()
    else
      let
        val m = MVar.empty () and sum = Atomic.new 0
        val (_, over) = fibers (6, fn _ => ignore (Atomic.fetchAdd (sum, MVar.read m)))
        val () = settle ()
        val (_, taken) = fibers (1, fn _ => ignore (Atomic.fetchAdd (sum, 100 * MVar.take m)))
      in
        settle ();
        MVar.put (m, 1); over (); taken ();
        int ("six readers and one who takes", 106, fn () => Atomic.get sum);
        option ("which leaves it empty", NONE, fn () => MVar.tryTake m)
      end

  fun interrupted () =
    let
      val m : int MVar.mvar = MVar.empty () and said = Atomic.new 0
      fun one f = fibers (1, fn _ => (f (); Atomic.set (said, 1)) handle SML90.Interrupt => Atomic.set (said, 2))
      fun cut (label, (fs, over)) = (settle (); List.app Fiber.interrupt fs; over (); int (label, 2, fn () => Atomic.get said))
    in
      cut ("one that takes", one (fn () => ignore (MVar.take m)));
      cut ("one that reads", one (fn () => ignore (MVar.read m)));
      cut ("one that modifies", one (fn () => MVar.modify (m, fn x => x)));
      MVar.put (m, 1);
      int ("the value is another's", 1, fn () => MVar.read m);
      cut ("one that puts", one (fn () => MVar.put (m, 2)));
      cut ("one that modifies, in its function", one (fn () => MVar.modify (m, fn _ => (Fiber.park (Fiber.wait ()) : unit; 3))));
      int ("the value is there", 1, fn () => MVar.take m);
      option ("and no other", NONE, fn () => MVar.tryTake m)
    end

  (* a cell in use, whatever interrupts come *)
  fun manyInterrupted () =
    let
      val m = MVar.new 0 and told = Atomic.new 0
      val (fs, over) = fibers (5, fn i => times (12, fn () =>
        (MVar.modify (m, fn x => (if i mod 2 = 0 then Fiber.yield () else (); x + 1)); ignore (Atomic.fetchAdd (told, 1)))
        handle SML90.Interrupt => ()))
    in
      times (15, fn () => (List.app Fiber.interrupt fs; times (7, Fiber.yield)));
      over ();
      int ("as many as said so", Atomic.get told, fn () => MVar.read m)
    end

  val tests =
    Test.describe "mvar"
      [Test.it "alone" alone, Test.it "handed" handed, Test.it "modified" modified, Test.it "readers" readers,
       Test.it "interrupted" interrupted, Test.it "many-interrupted" manyInterrupted]
end

structure MVarMain = Main (struct val name = "concurrent/sync/mvar" val tests = MVarTest.tests end)
val () = MVarMain.main ()
