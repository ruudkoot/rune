(* libraries: test/unit *)
(* Mutex, Condition and MVar in the fiber that catches the user's interrupt,
   which has one raised at any call and not only where it waits: what `protect`
   and `modify` took is given back wherever it comes. A suite of its own, since a
   program catches it from then on.

   Another fiber interrupts this one again and again, each time once the last
   was heard and some turns after, so that they come to it everywhere. *)
structure CaughtTest =
struct
  val int = Expect.eq Int.toString
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun until f = if f () then () else (Fiber.yield (); until f)
  fun fibers (n, f) =
    let
      val over = Atomic.new 0
      val () = List.app (fn i => ignore (Fiber.spawn (fn () => (f i; ignore (Atomic.fetchAdd (over, 1)))))) (range (0, n))
    in fn () => until (fn () => Atomic.get over = n) end

  (* `f ()` n times, each cut short by an interrupt or not. None is where the
     runtime ends no turn that does not wait (`runevm --slice=0`). *)
  fun hammered (n, f) =
    let
      val me = Fiber.self ()
      val heard = Atomic.new 0 and stop = Atomic.new false
      fun hammer k =
        if Atomic.get stop then ()
        else
          let val h = Atomic.get heard
          in
            Fiber.interrupt me;
            until (fn () => Atomic.get heard > h orelse Atomic.get stop);
            times (k mod 13, Fiber.yield);
            hammer (k + 1)
          end
      val was = Runtime.maskInterrupt true
      val over = fibers (1, fn _ => hammer 0)
      fun go 0 = ()
        | go k =
            (((ignore (Runtime.maskInterrupt false); f (); ignore (Runtime.maskInterrupt true))
              handle SML90.Interrupt => (ignore (Runtime.maskInterrupt true); ignore (Atomic.fetchAdd (heard, 1))));
             go (k - 1))
    in
      go n;
      Atomic.set (stop, true);
      over ();
      (* the last one, if it was not heard *)
      ignore (Runtime.maskInterrupt was) handle SML90.Interrupt => ()
    end

  fun mutex () =
    let
      val m = Mutex.new () and total = ref 0 and inside = ref 0 and worst = ref 0
      fun add () =
        let val x = !total
        in
          inside := !inside + 1; worst := Int.max (!worst, !inside);
          Fiber.yield () handle SML90.Interrupt => ();
          total := x + 1; inside := !inside - 1
        end
      val over = fibers (2, fn _ => times (60, fn () => Mutex.protect (m, add)))
      val () = hammered (150, fn () => Mutex.protect (m, fn () => ()))
    in
      over ();
      int ("all of the others'", 120, fn () => !total);
      int ("one at a time", 1, fn () => !worst);
      Expect.that ("free at the end", Mutex.tryLock m)
    end

  (* the mutex alone, and nothing that waits in it *)
  fun free () =
    let val m = Mutex.new () val () = hammered (300, fn () => Mutex.protect (m, fn () => ()))
    in Expect.that ("free at the end", Mutex.tryLock m) end

  (* lock has the mutex where it returns, and not where it raises *)
  fun locks () =
    let
      val m = Mutex.new () and has = ref false
      val over = fibers (2, fn _ => times (60, fn () => Mutex.protect (m, Fiber.yield)))
      (* the assignment is no call *)
      val () = hammered (150, fn () =>
                ((Mutex.lock m; has := true; Fiber.yield ()) handle e => (ignore (Runtime.maskInterrupt true); if !has then (has := false; Mutex.unlock m) else (); raise e);
                 ignore (Runtime.maskInterrupt true); has := false; Mutex.unlock m))
    in over (); Expect.that ("free at the end", Mutex.tryLock m) end

  (* a signal that comes to this fiber with an interrupt is not lost to the
     other that waits *)
  fun condition () =
    let
      val m = Mutex.new () and c = Condition.new () and items = ref 0 and used = Atomic.new 0 and all = 150
      fun look () = if !items > 0 then (items := !items - 1; ignore (Atomic.fetchAdd (used, 1))) else (Condition.wait (c, m); look ())
      val over = fibers (1, fn _ => let fun go () = if Atomic.get used >= all then () else (Mutex.protect (m, look); go ()) in go () end)
      (* one more than are wanted, for whoever waits last *)
      val made = fibers (1, fn _ => times (all + 1, fn () =>
                   (Mutex.protect (m, fn () => items := !items + 1); Condition.signal c; until (fn () => Atomic.get used >= all orelse Mutex.protect (m, fn () => !items = 0)))))
      val () = hammered (100, fn () => Mutex.protect (m, fn () => if Atomic.get used >= all then () else look ()))
    in
      over (); made ();
      Expect.that ("free at the end", Mutex.tryLock m)
    end

  fun mvar () =
    let
      val m = MVar.new 0
      val over = fibers (2, fn _ => times (60, fn () => MVar.modify (m, fn x => (Fiber.yield (); x + 1))))
      val () = hammered (150, fn () => MVar.modify (m, fn x => x))
    in over (); int ("a value, the others'", 120, fn () => MVar.take m) end

  val tests =
    Test.describe "caught"
      [Test.it "free" free, Test.it "mutex" mutex, Test.it "locks" locks, Test.it "condition" condition, Test.it "mvar" mvar]
end

val () = ignore (Runtime.catchInterrupt ())
structure CaughtMain = Main (struct val name = "concurrent/sync/caught" val tests = CaughtTest.tests end)
val () = CaughtMain.main ()
