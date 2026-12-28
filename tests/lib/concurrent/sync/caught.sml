(* libraries: concurrent/lock concurrent/actor concurrent/task concurrent/scope concurrent/stm test/unit *)
(* Mutex, Condition, MVar, Actor and Stm, and Task.par and Scope.run, in the fiber that
   catches the user's interrupt, which has one raised at any call and not only
   where it waits: what they took is given back, and what they began is over,
   wherever it comes. A suite of its own, since a program catches it from then
   on.

   Another fiber interrupts this one again and again, each time once the last
   was heard and some turns after, so that they come to it everywhere; and so do
   those that hand it something, just before they do. *)
structure CaughtTest =
struct
  val () = ignore (Runtime.catchInterrupt ())
  val int = Expect.eq Int.toString
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun until f = if f () then () else (Fiber.yield (); until f)
  fun fibers (n, f) =
    let
      val over = Atomic.new 0
      val () = List.app (fn i => ignore (Fiber.spawn (fn () => (f i; ignore (Atomic.fetchAdd (over, 1)))))) (range (0, n))
    in fn () => until (fn () => Atomic.get over = n) end

  (* a turn for the others: of several workers, whose turns a yield does not
     count, some time *)
  fun turn () = if Fiber.workers () = 1 then Fiber.yield () else OS.Process.sleep (Time.fromMilliseconds 1)
  fun within (0, f) = f () | within (k, f) = f () orelse (turn (); within (k - 1, f))

  (* an interrupt for this fiber, unless one is under way that it has not heard *)
  val me = Fiber.self () and sent = Atomic.new false
  fun poke () = if Atomic.exchange (sent, true) then () else Fiber.interrupt me
  (* f with the mask off, and on as it returns, whether it was cut short or not *)
  fun open' f =
    (ignore (Runtime.maskInterrupt false); f (); ignore (Runtime.maskInterrupt true))
    handle SML90.Interrupt => (ignore (Runtime.maskInterrupt true); Atomic.set (sent, false))
  (* the mask is on from here to the end of `hammered` *)
  fun begin () = (ignore (Runtime.maskInterrupt true); Atomic.set (sent, false))
  (* `f ()` n times, each cut short by an interrupt or not. None is where the
     runtime ends no turn that does not wait (`runevm --slice=0`). *)
  fun hammered (n, f) =
    let
      val stop = Atomic.new false
      fun hammer k = if Atomic.get stop then () else (poke (); times (k mod 13 + 1, Fiber.yield); hammer (k + 1))
      val over = fibers (1, fn _ => hammer 0)
      (* the last is heard, and none is sent after it. One may wait that `sent`
         no longer tells of, where two came together (hammeredMore). *)
      fun quiet () = (open' Fiber.yield; if Atomic.exchange (sent, true) then quiet () else ())
    in times (n, fn () => open' f); Atomic.set (stop, true); over (); quiet (); ignore (Runtime.maskInterrupt false) end
  (* the same where one may be lost: no two of them are kept apart, and a scope
     takes one of somebody else's for its own where the two come together. The
     next is sent once the mask is on, or a second could come before a handler
     has begun. *)
  fun hammeredMore (n, f) =
    let fun heard () = (ignore (Runtime.maskInterrupt true); Atomic.set (sent, false))
    in hammered (n, fn () => (f () handle e => (heard (); raise e); heard ())) end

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
      val () = begin ()
      val over = fibers (2, fn _ => times (60, fn () => Mutex.protect (m, fn () => (add (); poke ()))))
      val () = hammered (150, fn () => Mutex.protect (m, fn () => ()))
    in
      over ();
      int ("all of the others'", 120, fn () => !total);
      int ("one at a time", 1, fn () => !worst);
      Expect.that ("free at the end", Mutex.tryLock m)
    end

  (* the mutex alone, and nothing that waits in it *)
  fun free () =
    let val m = Mutex.new () val () = begin () val () = hammered (300, fn () => Mutex.protect (m, fn () => ()))
    in Expect.that ("free at the end", Mutex.tryLock m) end

  (* lock has the mutex where it returns, and not where it raises *)
  fun locks () =
    let
      val m = Mutex.new () and has = ref false
      val () = begin ()
      val over = fibers (2, fn _ => times (60, fn () => Mutex.protect (m, fn () => (Fiber.yield (); poke ()))))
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
      val () = begin ()
      val over = fibers (1, fn _ => let fun go () = if Atomic.get used >= all then () else (Mutex.protect (m, look); go ()) in go () end)
      (* one more than are wanted, for whoever waits last *)
      val made = fibers (1, fn _ => times (all + 1, fn () =>
                   (Mutex.protect (m, fn () => items := !items + 1); poke (); Condition.signal c; until (fn () => Atomic.get used >= all orelse Mutex.protect (m, fn () => !items = 0)))))
      val () = hammered (100, fn () => Mutex.protect (m, fn () => if Atomic.get used >= all then () else look ()))
    in
      over (); made ();
      Expect.that ("free at the end", Mutex.tryLock m)
    end

  (* A signal is given to this fiber, which then waits for the mutex, and the
     interrupt comes while it does: it is raised as the mask goes, and the
     signal is the next one's. *)
  fun passed () =
    let
      val m = Mutex.new () and c = Condition.new () and waits = Atomic.new 0 and heard = ref false and woken = Atomic.new false
      fun waiting n = until (fn () => Atomic.get waits = n andalso Mutex.tryLock m)   (* (it has the mutex then) *)
      val () = begin ()
      val over = fibers (2, fn who =>
        if who = 0 then
          (waiting 2; Condition.signal c; times (20, turn); poke (); times (20, turn); Mutex.unlock m)
        else
          (until (fn () => Atomic.get waits = 1);
           Mutex.protect (m, fn () => (Atomic.set (waits, 2); Condition.wait (c, m); Atomic.set (woken, true)))))
    in
      open' (fn () => Mutex.protect (m, fn () => (Atomic.set (waits, 1); Condition.wait (c, m)) handle e => (heard := true; raise e)));
      Expect.that ("it hears of the interrupt", !heard);
      let val had = within (5000, fn () => Atomic.get woken)
      in if had then () else Condition.signal c; over (); Expect.that ("and the next is woken", had) end;
      ignore (Runtime.maskInterrupt false);
      Expect.that ("free at the end", Mutex.tryLock m)
    end

  (* A signal is given to this fiber, which is first in line, just as an interrupt
     comes to it, and the item that it tells of is for the other then. This one's
     turn ends one step later each time: once where it is in line, holds the
     mutex no more and does not wait yet, for as long as the others need. *)
  fun signalled () =
    let
      val m = Mutex.new () and c = Condition.new () and items = ref 0 and used = ref 0 and lost = ref 0 and n = 250
      val round = Atomic.new 0 and inLine = Atomic.new 0 and made = Atomic.new 0 and ended = Atomic.new 0 and left = Atomic.new 0
      fun look i =
        if !items > 0 then (items := 0; used := !used + 1)
        else if Atomic.get ended >= i then () else (Condition.wait (c, m); look i)
      fun reached (count, i) = until (fn () => Atomic.get count >= i)
      fun rounds f = List.app f (range (1, n))
      fun spin 0 = () | spin k = spin (k - 1)
      val () = begin ()
      val others = fibers (2, fn who => rounds (fn i =>
        if who = 0 then (reached (round, i); Mutex.protect (m, fn () => (Atomic.set (inLine, i); look i)); Atomic.set (left, i))
        else (reached (inLine, i); Mutex.protect (m, fn () => items := 1); poke (); Condition.signal c; Atomic.set (made, i))))
      fun nobody () = Mutex.protect (m, fn () => !items = 0)
    in
      rounds (fn i =>
        (Fiber.yield ();
         Atomic.set (round, i);
         open' (fn () => (spin i; Mutex.protect (m, fn () => look i)));
         reached (made, i);
         if within (if Fiber.workers () = 1 then 300 else 5000, nobody) then () else (lost := !lost + 1; Mutex.protect (m, fn () => items := 0));
         Atomic.set (ended, i); Mutex.protect (m, fn () => Condition.broadcast c);
         reached (left, i);
         if Atomic.get sent then open' (fn () => until (fn () => false)) else ()));
      ignore (Runtime.maskInterrupt false);
      others ();
      int ("no signal was lost", 0, fn () => !lost);
      int ("each item was used", n, fn () => !used)
    end

  fun mvar () =
    let
      val m = MVar.new 0
      val () = begin ()
      val over = fibers (2, fn _ => times (60, fn () => MVar.modify (m, fn x => (Fiber.yield (); poke (); x + 1))))
      val () = hammered (150, fn () => MVar.modify (m, fn x => x))
    in over (); int ("a value, the others'", 120, fn () => MVar.take m) end

  (* no message is lost to an interrupt, and this fiber is told that it has one
     only where it has: the assignment is no call *)
  fun actor () =
    let
      val self = Actor.self () and sum = ref 0
      val () = begin ()
      val over = fibers (2, fn _ => times (60, fn () => (poke (); Actor.send (self, 1))))
      val () = hammered (100, fn () => sum := !sum + Actor.receive self)
    in
      over ();
      let fun rest () = case Actor.receiveUntil (self, Time.zeroTime) of NONE => () | SOME n => (sum := !sum + n; rest ())
      in rest () end;
      int ("every message", 120, fn () => !sum)
    end

  (* A message is given to this fiber, which waits for it, just as an interrupt
     comes: this one's turn ends one step later each time, as in `signalled`. *)
  fun given () =
    let
      val self = Actor.self () and n = 200 and got = ref 0 and lost = ref 0
      val round = Atomic.new 0 and sent' = Atomic.new 0
      fun reached (count, i) = until (fn () => Atomic.get count >= i)
      fun spin 0 = () | spin k = spin (k - 1)
      val () = begin ()
      val other = fibers (1, fn _ => List.app (fn i => (reached (round, i); poke (); Actor.send (self, i); Atomic.set (sent', i))) (range (1, n)))
    in
      List.app (fn i =>
        (Fiber.yield ();
         Atomic.set (round, i);
         open' (fn () => (spin i; got := Actor.receive self));
         reached (sent', i);
         if !got = i then ()
         else case Actor.receiveUntil (self, Time.zeroTime) of SOME k => got := k | NONE => lost := !lost + 1;
         if Atomic.get sent then open' (fn () => until (fn () => false)) else ())) (range (1, n));
      ignore (Runtime.maskInterrupt false);
      other ();
      int ("no message was lost", 0, fn () => !lost);
      int ("the last of them", n, fn () => !got)
    end

  (* fibers that count themselves, other than this one, which may be cut short
     between the two, and whether all that began have ended *)
  fun counted () =
    let
      val began = Atomic.new 0 and ended = Atomic.new 0 and left = ref false
      fun one f () =
        (ignore (Atomic.fetchAdd (began, 1));
         (f () handle e => (ignore (Atomic.fetchAdd (ended, 1)); raise e));
         ignore (Atomic.fetchAdd (ended, 1)))
      (* f, and then the count, with the mask on *)
      fun whole f () =
        let fun count () = (ignore (Runtime.maskInterrupt true); if Atomic.get began <> Atomic.get ended then left := true else ())
        in f () handle e => (count (); raise e); count () end
    in (one, whole, fn () => Expect.that ("no fiber was left", not (!left))) end

  (* one interrupt at a time: a second would have par leave *)
  fun par () =
    let
      val (one, whole, over) = counted ()
      val was = Task.limit 4
      val () = begin ()
      val () = hammered (200, whole (fn () => ignore (Task.par (Fiber.yield, one (fn () => times (3, Fiber.yield))))))
      val now = Atomic.new 0 and most = Atomic.new 0
      fun hold () =
        let val n = Atomic.fetchAdd (now, 1) + 1
        in if n > Atomic.get most then Atomic.set (most, n) else (); times (100, Fiber.yield); ignore (Atomic.fetchAdd (now, ~1)) end
      fun many 0 = () | many k = ignore (Task.par (fn () => many (k - 1), hold))
    in
      over ();
      (* as many at once as there may be: none was counted that is over *)
      many 4;
      if Fiber.workers () = 1 then int ("the room is whole", 4, fn () => Atomic.get most) else ();
      ignore (Task.limit was)
    end

  (* scopes with `body`, which begins three fibers, cut short as `hammer` does *)
  fun scopes hammer =
    let
      val (one, whole, over) = counted ()
      fun body s = (times (3, fn () => Scope.fork (s, one (fn () => times (4, Fiber.yield)))); Fiber.yield ())
      val () = begin ()
      val () = hammer (one, whole, body)
    in
      over ();
      (* none is left for later *)
      times (100, Fiber.yield);
      Scope.check ();
      int ("a scope after them", 1, fn () => Scope.run (fn _ => 1))
    end
  fun scope () = scopes (fn (_, whole, body) => hammered (150, whole (fn () => Scope.run body)))
  (* some that are cancelled by a fiber of theirs, whose interrupt comes as the
     body ends *)
  fun cancelled () =
    scopes (fn (one, whole, body) =>
      hammeredMore (150, whole (fn () =>
        Scope.run (fn s => (body s; Scope.fork (s, one (fn () => Scope.cancel s)); Fiber.yield ())) handle Scope.Cancelled => ())))
  (* There the scope's interrupt and one of somebody else's may come together,
     the second as the handler of the first begins. It leaves the handler where
     Lock.mask is a call, as compiled at -O0 (LOCK, `mask`), and the scope's
     fibers are left. So this asks for one that does, and `cancelled` is left out
     where it is so. *)
  val handlersMask =
    let
      exception Stop
      val masked = ref false
      fun handler () = (Fiber.interrupt me; raise Stop) handle Stop => (ignore (Lock.mask ()); masked := true; Lock.unmask false)
    in handler () handle SML90.Interrupt => (); !masked end

  (* all of a transaction or nothing, and its lock is given back *)
  fun stm () =
    let
      val a = Stm.new 0 and b = Stm.new 0 and turn = Stm.new 0 and apart = ref 0
      fun both t = (Stm.write (t, a, Stm.read (t, a) + 1); Stm.write (t, b, Stm.read (t, b) - 1))
      (* turns are taken, so that each waits for the other *)
      fun taking (mine, other) t = if Stm.read (t, turn) <> mine then Stm.retry t else (both t; Stm.write (t, turn, other))
      val stop = Atomic.new false
      val () = begin ()
      val over = fibers (2, fn i =>
        until (fn () => (if i = 0 then Stm.atomically both else Stm.atomically (fn t => if Atomic.get stop then () else taking (1, 0) t); poke (); Atomic.get stop)))
      val () = hammered (150, fn () =>
        (Stm.atomically (taking (0, 1));
         Stm.atomically (fn t => if Stm.read (t, a) + Stm.read (t, b) = 0 then () else apart := !apart + 1)))
    in
      Atomic.set (stop, true); Stm.atomically (fn t => Stm.write (t, turn, 1)); over ();
      int ("never half of one", 0, fn () => !apart);
      int ("nor at the end", 0, fn () => Stm.atomically (fn t => Stm.read (t, a) + Stm.read (t, b)))
    end

  val tests =
    Test.describe "caught"
      [Test.it "free" free, Test.it "mutex" mutex, Test.it "locks" locks, Test.it "condition" condition, Test.it "passed" passed, Test.it "signalled" signalled, Test.it "mvar" mvar, Test.it "actor" actor, Test.it "given" given,
       Test.it "par" par, Test.it "scope" scope,
       (if handlersMask then (fn t => t) else Test.pending "Lock.mask is a call at this level of optimisation, at which a second interrupt leaves a handler")
         (Test.it "cancelled" cancelled),
       Test.it "stm" stm]
end

structure CaughtMain = Main (struct val name = "concurrent/sync/caught" val tests = CaughtTest.tests end)
val () = CaughtMain.main ()
