(* libraries: test/unit *)
(* Stm: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml). *)
structure StmTest =
struct
  open Stm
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
  fun sort l =
    let fun put (x : int, []) = [x] | put (x, y :: r) = if x <= y then x :: y :: r else y :: put (x, r)
    in List.foldl put [] l end
  fun value v = atomically (fn t => read (t, v))
  fun set (v, x) = atomically (fn t => write (t, v, x))
  fun add (v, n) = atomically (fn t => write (t, v, read (t, v) + n))
  exception Own

  fun alone () =
    let
      val v = new 1 and s = new "a" and times = ref 0
      val both = atomically (fn t =>
        (times := !times + 1; write (t, v, 2); write (t, s, read (t, s) ^ "b"); write (t, v, read (t, v) + 3); (read (t, v), read (t, s))))
    in
      Expect.that ("what it has written itself", both = (5, "ab"));
      int ("done once", 1, fn () => !times);
      int ("kept", 5, fn () => value v);
      Expect.eq String.toString ("and the other", "ab", fn () => value s)
    end
  (* two variables of one type, and two of different types with values alike *)
  fun apart () =
    let val a = new 0 and b = new 0 and c = new false
    in
      atomically (fn t => (write (t, a, 1); write (t, c, true); write (t, b, 2)));
      ints ("each its own", [1, 2], fn () => [value a, value b]);
      Expect.that ("and the third", value c)
    end
  fun raised () =
    let val v = new 1
    in
      Expect.that ("goes through", (atomically (fn t => (write (t, v, 2); raise Own)); false) handle Own => true);
      int ("nothing kept", 1, fn () => value v);
      add (v, 1);
      int ("and it goes on", 2, fn () => value v)
    end

  (* the turn is given away between the reading and the writing *)
  fun counted () =
    let
      val v = new 0
      val (_, over) = fibers (5, fn _ => times (40, fn () =>
        atomically (fn t => let val x = read (t, v) in Fiber.yield (); write (t, v, x + 1) end)))
    in over (); int ("none lost", 200, fn () => value v) end
  (* none of what a transaction sees is of two moments, though it may be given up *)
  fun together () =
    let
      val a = new 0 and b = new 0 and apart = Atomic.new 0 and stop = Atomic.new false
      val (_, written) = fibers (2, fn _ => times (60, fn () => (atomically (fn t => (write (t, a, read (t, a) + 1); write (t, b, read (t, b) + 1))); Fiber.yield ())))
      val (_, looked) = fibers (3, fn i => until (fn () =>
        (atomically (fn t =>
           let val x = read (t, a) val () = if i = 0 then Fiber.yield () else () val y = read (t, b)
           in if x = y then () else ignore (Atomic.fetchAdd (apart, 1)) end);
         Atomic.get stop)))
    in
      written (); Atomic.set (stop, true); looked ();
      int ("never apart", 0, fn () => Atomic.get apart);
      ints ("all written", [120, 120], fn () => [value a, value b])
    end
  fun accounts () =
    let
      val all = Vector.tabulate (6, fn _ => new 100) and wrong = Atomic.new 0
      fun total () = atomically (fn t => Vector.foldl (fn (v, n) => n + read (t, v)) 0 all)
      val (_, over) = fibers (5, fn i =>
        let
          fun go (0, _) = ()
            | go (n, s) =
                let val a = Vector.sub (all, s mod 6) and b = Vector.sub (all, (s div 6 + 1) mod 6)
                in
                  atomically (fn t => (write (t, a, read (t, a) - 7); write (t, b, read (t, b) + 7)));
                  if n mod 4 = 0 andalso total () <> 600 then ignore (Atomic.fetchAdd (wrong, 1)) else ();
                  go (n - 1, (s * 137 + 59) mod 4096)
                end
        in go (40, i * 311) end)
    in
      over ();
      int ("at every moment", 0, fn () => Atomic.get wrong);
      int ("at the end", 600, total)
    end

  (* a buffer of two places, of three variables *)
  fun buffer () =
    let
      val count = new 0 and items = new [] and got = new []
      fun put x = atomically (fn t =>
        if read (t, count) = 2 then retry t else (write (t, count, read (t, count) + 1); write (t, items, read (t, items) @ [x])))
      fun take () = atomically (fn t =>
        case read (t, items) of [] => retry t | x :: rest => (write (t, count, read (t, count) - 1); write (t, items, rest); x))
      val (_, put) = fibers (3, fn i => List.app put (range (20 * i, 20)))
      val (_, taken) = fibers (2, fn _ => times (30, fn () => let val x = take () in atomically (fn t => write (t, got, x :: read (t, got))) end))
    in
      put (); taken ();
      ints ("each once", range (0, 60), fn () => sort (value got));
      int ("and it is empty", 0, fn () => value count)
    end
  (* who waits has read both, and either wakes it *)
  fun either () =
    let
      val a = new 0 and b = new 0 and woken = Atomic.new 0
      fun wait (v, n) = atomically (fn t => if read (t, v) < n then retry t else (write (t, v, 0); n))
      val (_, over) = fibers (4, fn _ => times (15, fn () =>
        (ignore (atomically (fn t => orElse (t, fn t => (write (t, b, 99); if read (t, a) = 0 then retry t else (write (t, b, 0); write (t, a, read (t, a) - 1))),
                                                 fn t => if read (t, b) = 0 then retry t else write (t, b, read (t, b) - 1))));
         ignore (Atomic.fetchAdd (woken, 1)))))
      (* the first of the two sets b to nought where it takes, so b is given only once it is taken *)
      fun give (v, n) = if n = 0 then () else (atomically (fn t => if read (t, a) + read (t, b) > 0 then retry t else write (t, v, 1)); give (if n mod 3 = 0 then b else a, n - 1))
    in
      give (a, 60); over ();
      int ("each woken", 60, fn () => Atomic.get woken);
      ints ("nothing over", [0, 0], fn () => [value a, value b]);
      int ("and one that is there at once", 3, fn () => (set (a, 5); wait (a, 3)))
    end
  fun choice () =
    let val v = new 1
    in
      int ("the first where it can", 10, fn () => atomically (fn t => orElse (t, fn t => (write (t, v, 10); read (t, v)), fn _ => 0)));
      int ("the second without what the first wrote", 10, fn () => atomically (fn t => orElse (t, fn t => (write (t, v, 20); retry t), fn t => read (t, v))));
      int ("three", 3, fn () => atomically (fn t => orElse (t, retry, fn t => orElse (t, retry, fn _ => 3))));
      Expect.that ("an exception is no giving up", (atomically (fn t => orElse (t, fn _ => raise Own, fn _ => false))) handle Own => true);
      int ("nothing kept of all that", 10, fn () => value v)
    end
  (* a handler for every exception does not keep a transaction that is to be done again *)
  fun handled () =
    let
      val v = new 0 and seen = new 0
      val (_, over) = fibers (1, fn _ => set (seen, atomically (fn t => (if read (t, v) = 0 then retry t else read (t, v)) handle _ => ~1)))
    in
      times (5, Fiber.yield);
      int ("it waits", 0, fn () => value seen);
      set (v, 4); over ();
      int ("and has what came", 4, fn () => value seen)
    end

  (* a fiber interrupted while it waits is in no line, and has kept nothing *)
  fun interrupted () =
    let
      val v = new 0 and w = new 0 and heard = Atomic.new 0
      val (fs, over) = fibers (4, fn i =>
        atomically (fn t => (write (t, w, 1); if read (t, v) = 0 then retry t else write (t, v, read (t, v) - 1)))
        handle SML90.Interrupt => ignore (Atomic.fetchAdd (heard, 1)))
    in
      times (5, Fiber.yield);
      List.app Fiber.interrupt (List.take (fs, 3));
      until (fn () => Atomic.get heard = 3);
      int ("nothing kept", 0, fn () => value w);
      set (v, 1); over ();
      ints ("the fourth goes on", [0, 1], fn () => [value v, value w]);
      int ("three heard it", 3, fn () => Atomic.get heard)
    end
  (* who has waited often at one variable while another is written *)
  fun quiet () =
    let
      val never = new 0 and often = new 0
      val (_, over) = fibers (2, fn _ => atomically (fn t => if read (t, never) + read (t, often) < 200 then retry t else ()))
    in
      times (200, fn () => (add (often, 1); Fiber.yield ()));
      over ();
      int ("both have gone on", 200, fn () => value often)
    end

  val tests =
    Test.describe "stm"
      [Test.it "alone" alone, Test.it "apart" apart, Test.it "raised" raised, Test.it "counted" counted, Test.it "together" together,
       Test.it "accounts" accounts, Test.it "buffer" buffer, Test.it "either" either, Test.it "choice" choice, Test.it "handled" handled,
       Test.it "interrupted" interrupted, Test.it "quiet" quiet]
end

structure StmMain = Main (struct val name = "concurrent/stm/stm" val tests = StmTest.tests end)
val () = StmMain.main ()
