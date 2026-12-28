(* libraries: test/unit *)
(* Condition: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml). *)
structure ConditionTest =
struct
  val int = Expect.eq Int.toString
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun until f = if f () then () else (Fiber.yield (); until f)
  fun fibers (n, f) =
    let
      val over = Atomic.new 0
      val fs = List.map (fn i => Fiber.spawn (fn () => (f i; ignore (Atomic.fetchAdd (over, 1))))) (range (0, n))
    in (fs, fn () => until (fn () => Atomic.get over = n)) end
  fun isFree (label, m) = Expect.that (label, Mutex.tryLock m andalso (Mutex.unlock m; true))
  fun soon n = Time.+ (Runtime.clock (), Time.fromMicroseconds n)

  (* a place for one value, its mutex and two conditions: what is put in is
     taken once, by whoever it is, and everybody comes to an end *)
  fun monitor () =
    let
      val m = Mutex.new () and full = Condition.new () and empty = Condition.new ()
      val place = ref NONE and got = Atomic.new 0 and sum = Atomic.new 0
      fun put x = Mutex.protect (m, fn () =>
        let fun go () = case !place of NONE => place := SOME x | SOME _ => (Condition.wait (empty, m); go ())
        in go (); Condition.signal full end)
      fun get () = Mutex.protect (m, fn () =>
        let fun go () = case !place of SOME x => (place := NONE; x) | NONE => (Condition.wait (full, m); go ())
            val x = go ()
        in Condition.signal empty; x end)
      val (_, makers) = fibers (3, fn k => List.app (fn i => put (20 * k + i)) (range (0, 20)))
      val (_, users) = fibers (4, fn _ => times (15, fn () => (ignore (Atomic.fetchAdd (sum, get ())); ignore (Atomic.fetchAdd (got, 1)))))
    in
      makers (); users ();
      ints ("all of them, once", [60, 60 * 59 div 2], fn () => [Atomic.get got, Atomic.get sum]);
      isFree ("free at the end", m)
    end

  (* a signal after the mutex was let go, too: nobody sleeps through it *)
  fun after () =
    let
      val m = Mutex.new () and c = Condition.new () and queue = ref []
      fun next () = Mutex.protect (m, fn () =>
        let fun look () = case !queue of [] => (Condition.wait (c, m); look ()) | x :: rest => (queue := rest; x) in look () end)
      val sum = Atomic.new 0
      val (_, over) = fibers (3, fn _ => times (10, fn () => ignore (Atomic.fetchAdd (sum, next ()))))
    in
      List.app (fn i => (Mutex.protect (m, fn () => queue := !queue @ [i]); Condition.signal c)) (range (1, 30));
      over ();
      int ("each once", 465, fn () => Atomic.get sum)
    end

  fun broadcast () =
    let
      val m = Mutex.new () and c = Condition.new () and go = ref false and waiting = ref 0
      val (_, over) = fibers (8, fn _ => Mutex.protect (m, fn () =>
        let fun look () = if !go then () else (Condition.wait (c, m); look ()) in waiting := !waiting + 1; look () end))
    in
      until (fn () => Mutex.protect (m, fn () => !waiting = 8));
      Mutex.protect (m, fn () => go := true);
      Condition.broadcast c;
      over ();
      isFree ("free at the end", m);
      (* nobody waits: nothing *)
      Condition.broadcast c; Condition.signal c
    end

  fun times' () =
    let val m = Mutex.new () and c = Condition.new ()
        fun wait t = Mutex.protect (m, fn () => (Condition.waitUntil (c, m, t), not (Mutex.tryLock m)))
        val both = Expect.eq (fn (a, b) => Bool.toString a ^ ", held " ^ Bool.toString b)
    in
      both ("a time that has passed", (false, true), fn () => wait Time.zeroTime);
      times (30, fn () => both ("a short time", (false, true), fn () => wait (soon 50)));
      let val go = ref false
          val (_, over) = fibers (1, fn _ => (Mutex.protect (m, fn () => go := true); Condition.signal c))
      in
        Expect.that ("a signal long before it",
          Mutex.protect (m, fn () => let fun look () = !go orelse (Condition.waitUntil (c, m, soon 60000000) andalso look ()) in look () end));
        over ()
      end;
      (* who went as its time came takes no signal from another *)
      let val woken = Atomic.new false and waits = ref false
          val () = Mutex.protect (m, fn () => ignore (Condition.waitUntil (c, m, soon 10)))
          val (_, over) = fibers (1, fn _ => Mutex.protect (m, fn () => (waits := true; Condition.wait (c, m); Atomic.set (woken, true))))
      in until (fn () => Mutex.protect (m, fn () => !waits)); Condition.signal c; over (); Expect.that ("the one that waits is woken", Atomic.get woken) end;
      isFree ("free at the end", m)
    end

  (* one that waits is interrupted: it has the mutex as it hears of it *)
  fun interrupted () =
    let
      val m = Mutex.new () and c = Condition.new () and waits = ref 0 and held = Atomic.new 0 and woken = Atomic.new 0
      val (fs, over) = fibers (1, fn _ =>
        Mutex.protect (m, fn () => (waits := 1; Condition.wait (c, m))
                                   handle SML90.Interrupt => Atomic.set (held, if Mutex.tryLock m then 1 else 2)))
    in
      until (fn () => Mutex.protect (m, fn () => !waits = 1));
      List.app Fiber.interrupt fs;
      over ();
      int ("the mutex held", 2, fn () => Atomic.get held);
      (* and the signal is another's *)
      let val (_, over) = fibers (1, fn _ => Mutex.protect (m, fn () => (waits := 2; Condition.wait (c, m); Atomic.set (woken, 1))))
      in until (fn () => Mutex.protect (m, fn () => !waits = 2)); Condition.signal c; over () end;
      int ("another is woken", 1, fn () => Atomic.get woken);
      isFree ("free at the end", m)
    end

  (* interrupts and signals together: a signal given to one that is interrupted
     would leave another asleep *)
  fun manyInterrupted () =
    let
      val m = Mutex.new () and c = Condition.new () and items = ref 0 and used = Atomic.new 0 and all = 40
      fun use () = Mutex.protect (m, fn () =>
        let fun look () = if !items > 0 then items := !items - 1 else (Condition.wait (c, m); look ())
        in look (); ignore (Atomic.fetchAdd (used, 1)) end)
      val stop = Atomic.new false
      val (victims, over) = fibers (2, fn _ =>
        let fun go () = if Atomic.get stop then () else ((use () handle SML90.Interrupt => ()); go ()) in go () end)
      val (_, others) = fibers (1, fn _ => let fun go () = if Atomic.get used >= all then () else (use (); go ()) in go () end)
    in
      times (all, fn () => (Mutex.protect (m, fn () => items := !items + 1); Condition.signal c; List.app Fiber.interrupt victims));
      until (fn () => Atomic.get used = all);
      Atomic.set (stop, true); List.app Fiber.interrupt victims; over ();
      (* the other may want one more than there was *)
      Mutex.protect (m, fn () => items := !items + 1); Condition.signal c; others ();
      isFree ("free at the end", m)
    end

  fun unheld () =
    let val m = Mutex.new () and c = Condition.new ()
    in
      Expect.raises ("wait without the mutex", fn Fail _ => true | _ => false, fn () => Condition.wait (c, m));
      isFree ("free after it", m)
    end

  (* `first i` for i from 1 in a fiber whose turn ends one step later in it each
     time, or before it, and `second i` in this one's next turn; before both,
     `ready i` here. Each round is over in some turns, or it never is. *)
  fun steps (n, ready, first, second) =
    let
      val begin = Atomic.new 0 and begun = Atomic.new 0 and over = Atomic.new 0
      fun spin 0 = () | spin k = spin (k - 1)
      (* a turn for the others: of several workers, whose turns a yield does not
         count, some time *)
      fun turn () = if Fiber.workers () = 1 then Fiber.yield () else OS.Process.sleep (Time.fromMilliseconds 1)
      fun within (0, f) = f () | within (k, f) = f () orelse (turn (); within (k - 1, f))
      fun reached (count, i) () = Atomic.get count >= i
      fun one i =
        (until (reached (begin, i)); Fiber.yield (); Atomic.set (begun, i); spin (n - i); first i; Atomic.set (over, i))
      val _ = Fiber.spawn (fn () => List.app one (range (1, n)))
    in
      List.app (fn i =>
        (ready i; Atomic.set (begin, i); until (reached (begun, i)); second i;
         if within (5000, reached (over, i)) then () else raise Fail ("round " ^ Int.toString i ^ " is not over"))) (range (1, n))
    end

  (* two signals at once, and two that wait *)
  fun justThen () =
    let
      val m = Mutex.new () and c = Condition.new () and round = ref 0 and waiting = ref 0 and woken = Atomic.new 0 and n = 150
      fun wait i =
        Mutex.protect (m, fn () =>
          let fun look () = if !round >= i then () else (Condition.wait (c, m); look ())
          in waiting := !waiting + 1; look (); ignore (Atomic.fetchAdd (woken, 1)) end)
      val (_, over) = fibers (2, fn _ => List.app wait (range (1, n)))
      fun ready i = (until (fn () => Mutex.protect (m, fn () => !waiting = 2 * i)); Mutex.protect (m, fn () => round := i))
      fun both i = Atomic.get woken >= 2 * i
    in
      steps (n, ready, fn i => (Condition.signal c; until (fn () => both i)), fn _ => Condition.signal c);
      over ();
      int ("both, each time", 2 * n, fn () => Atomic.get woken)
    end

  val tests =
    Test.describe "condition"
      [Test.it "monitor" monitor, Test.it "after" after, Test.it "broadcast" broadcast, Test.it "times" times',
       Test.it "interrupted" interrupted, Test.it "many-interrupted" manyInterrupted, Test.it "unheld" unheld,
       Test.it "just-then" justThen]
end

structure ConditionMain = Main (struct val name = "concurrent/sync/condition" val tests = ConditionTest.tests end)
val () = ConditionMain.main ()
