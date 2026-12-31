(* libraries: test/unit *)
(* Lock and Line: what is said holds in every order that fibers may run in, and
   the runner has the suite run in many (tests/runner/concurrent.sml). *)
structure LockTest =
struct
  val int = Expect.eq Int.toString
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun each (n, f) =   (* in fibers of their own, until all are done *)
    let
      val left = Atomic.new n and w = Fiber.wait ()
      fun one i () = (f i : unit; if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (w, ())) else ())
    in List.app (fn i => ignore (Fiber.spawn (one i))) (range (0, n)); Fiber.park w end
  fun locked lock f =
    let val was = Lock.mask () val () = Lock.acquire (lock, was) val x = f ()
    in Lock.release lock; Lock.unmask was; x end

  (* two cells that are changed together, in steps that a turn may end between *)
  fun together () =
    let
      val lock = Lock.new () and a = ref 0 and b = ref 0 and wrong = Atomic.new 0
      fun slowly (r, x) = (times (3, fn () => ()); r := x)
      fun step () =
        locked lock (fn () =>
          let val x = !a and y = !b
          in if x <> y then ignore (Atomic.fetchAdd (wrong, 1)) else (); slowly (a, x + 1); slowly (b, y + 1) end)
    in
      each (6, fn _ => times (15, step));
      int ("never one without the other", 0, fn () => Atomic.get wrong);
      ints ("each step counted", [90, 90], fn () => [!a, !b])
    end

  fun mask () =
    let
      fun on () = let val was = Lock.mask () in Lock.unmask was; was end
      val before' = on ()
      val outer = Lock.mask ()
      val inner = Lock.mask ()
      val () = Lock.unmask inner
      val between = on ()
      val () = Lock.unmask outer
    in
      Expect.that ("off, and off again", not before' andalso not (on ()));
      Expect.that ("on until the outer is given back", not outer andalso inner andalso between)
    end

  fun drain l = case Line.take l of NONE => [] | SOME x => x :: drain l

  fun order () =
    let
      val l = Line.new () and n = Line.none
      val c = Line.count l
      fun add i = Line.add (l, i, Line.place ())
    in
      Expect.that ("nobody", Line.isEmpty l andalso n c);
      List.app add (range (0, 5));
      Expect.that ("somebody", not (Line.isEmpty l) andalso not (n c));
      Expect.that ("the first", Line.take l = SOME 0);
      List.app add (range (5, 5));
      ints ("then the others", range (1, 9), fn () => drain l);
      Expect.that ("nobody again", Line.isEmpty l andalso n c)
    end

  (* who has left is passed over, wherever in the line, and one place serves
     for many lines *)
  fun left () =
    let
      val l = Line.new () and m = Line.new () and p = Line.place ()
      fun add (i, p) = (Line.add (l, i, p); Line.add (m, 10 * i, p))
    in
      List.app (fn i => add (i, if i mod 3 = 0 then p else Line.place ())) (range (0, 10));
      Line.leave p;
      ints ("in one", [1, 2, 4, 5, 7, 8], fn () => drain l);
      ints ("in the other", [10, 20, 40, 50, 70, 80], fn () => drain m)
    end

  (* the bytes of what lives in the heap *)
  fun live () = (Runtime.collect (); #live (Runtime.stats ()))

  (* a line in which fibers come and give up does not grow with them: two
     thousand that have left, each with a string of a kilobyte, and one that
     stays *)
  fun swept () =
    let
      val l = Line.new ()
      val () = Line.add (l, "stays", Line.place ())
      val before' = live ()
      val text = CharVector.tabulate (1001, fn _ => #"x")
      fun go 0 = ()
        | go k = let val p = Line.place () in Line.add (l, String.substring (text, k mod 2, 1000), p); Line.leave p; go (k - 1) end
      val () = go 1000
      val more = live () - before'
    in
      Expect.that ("a line of those who left takes " ^ Int.toString more ^ " bytes more", more < 200000);
      Expect.eq (String.concatWith " ") ("and one is left", ["stays"], fn () => drain l)
    end

  (* the line in use: each is served once, though some leave as an interrupt
     comes to them *)
  fun served () =
    let
      val lock = Lock.new () and line = Line.new () and got = Atomic.new 0 and gone = Atomic.new 0 and ready = Atomic.new 0
      fun waiter () =
        let
          val () = ignore (Atomic.fetchAdd (ready, 1))
          val was = Lock.mask ()
          val () = Lock.acquire (lock, was)
          val w = Fiber.wait () and p = Line.place ()
        in
          Line.add (line, w, p); Lock.release lock;
          ignore (Atomic.fetchAdd (got, Line.park (w, p, was))) handle SML90.Interrupt => ignore (Atomic.fetchAdd (gone, 1))
        end
      fun serve x =
        let
          fun go () = case Line.take line of NONE => false | SOME w => Fiber.unpark (w, x) orelse go ()
        in locked lock go end
      val fs = List.map (fn i => (i, Fiber.spawn waiter)) (range (0, 12))
      fun until f = if f () then () else (Fiber.yield (); until f)
    in
      List.app (fn (i, f) => if i mod 3 = 0 then Fiber.interrupt f else ()) fs;
      until (fn () => Atomic.get gone = 4);
      times (8, fn () => until (fn () => serve 5));
      until (fn () => Atomic.get got = 40);
      Expect.that ("nobody is left", not (serve 1));
      ints ("eight served, four gone", [40, 4], fn () => [Atomic.get got, Atomic.get gone])
    end

  val tests =
    Test.describe "lock"
      [Test.it "together" together, Test.it "mask" mask, Test.it "order" order, Test.it "left" left, Test.it "swept" swept,
       Test.it "served" served]
end

structure LockMain = Main (struct val name = "concurrent/lock/lock" val tests = LockTest.tests end)
val () = LockMain.main ()
