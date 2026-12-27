(* libraries: test/unit *)
(* Actor: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml). *)
structure ActorTest =
struct
  val int = Expect.eq Int.toString
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  val option = Expect.eq (fn NONE => "NONE" | SOME i => "SOME " ^ Int.toString i)
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun until f = if f () then () else (Fiber.yield (); until f)
  fun soon n = Time.+ (Runtime.clock (), Time.fromMicroseconds n)
  fun sort l =
    let fun put (x : int, []) = [x] | put (x, y :: r) = if x <= y then x :: y :: r else y :: put (x, r)
    in List.foldl put [] l end

  datatype message = Add of int | Total of int -> unit
  fun counter () = Actor.spawn (fn self =>
    let fun go n = case Actor.receive self of Add i => go (n + i) | Total reply => (reply n; go n) in go 0 end)
  fun total c = let val w = Fiber.wait () in Actor.send (c, Total (fn n => ignore (Fiber.unpark (w, n)))); Fiber.park w end

  fun counts () =
    let
      val c = counter () and over = Atomic.new 0
    in
      int ("nothing yet", 0, fn () => total c);
      times (4, fn () => ignore (Fiber.spawn (fn () => (times (25, fn () => Actor.send (c, Add 1)); ignore (Atomic.fetchAdd (over, 1))))));
      until (fn () => Atomic.get over = 4);
      int ("what four fibers sent, before what is asked after it", 100, fn () => total c)
    end

  (* each message once, and one fiber's in its order *)
  fun order () =
    let
      val me = Actor.self () and senders = 4 and each = 30
      val () = List.app (fn s => ignore (Fiber.spawn (fn () => List.app (fn i => (if i mod (s + 3) = 0 then Fiber.yield () else (); Actor.send (me, s * each + i)))
                                                                         (range (0, each))))) (range (0, senders))
      val got = List.tabulate (senders * each, fn i => (if i mod 7 = 0 then Fiber.yield () else (); Actor.receive me))
    in
      ints ("each once", range (0, senders * each), fn () => sort got);
      List.app (fn s => let val mine = List.filter (fn i => i div each = s) got in ints ("in order", sort mine, fn () => mine) end) (range (0, senders))
    end

  (* a number that goes round a ring of actors *)
  fun ring () =
    let
      val me : int Actor.actor = Actor.self ()
      val first = List.foldl (fn (_, next) => Actor.spawn (fn self => let fun go () = (Actor.send (next, Actor.receive self + 1); go ()) in go () end)) me (range (0, 20))
      fun round (0, x) = x | round (n, x) = (Actor.send (first, x); round (n - 1, Actor.receive me))
    in int ("20 actors, five times round", 100, fn () => round (5, 0)) end

  fun another () =
    let val me : int Actor.actor = Actor.self () and said = Atomic.new 0
        val a = Actor.spawn (fn self => (Actor.receive self; ()))
    in
      ignore (Fiber.spawn (fn () => Atomic.set (said, (Actor.receive me; 1) handle Fail _ => 2)));
      until (fn () => Atomic.get said > 0);
      int ("another fiber may not receive", 2, fn () => Atomic.get said);
      Actor.send (me, 3); Actor.send (me, 4);
      int ("nor here", 3, fn () => Actor.receive me);
      Atomic.set (said, 0);
      ignore (Fiber.spawn (fn () => Atomic.set (said, (Actor.receive me; 1) handle Fail _ => 2)));
      until (fn () => Atomic.get said > 0);
      int ("nor what has come", 2, fn () => Atomic.get said);
      int ("which is there", 4, fn () => Actor.receive me);
      Expect.raises ("nor its maker", fn Fail _ => true | _ => false, fn () => Actor.receive a);
      Actor.send (a, 1)
    end

  fun untilATime () =
    let val me = Actor.self ()
    in
      option ("a time that has passed", NONE, fn () => Actor.receiveUntil (me, Time.zeroTime));
      times (40, fn () => option ("a short time", NONE, fn () => Actor.receiveUntil (me, soon 50)));
      Actor.send (me, 1);
      option ("there, and the time passed", SOME 1, fn () => Actor.receiveUntil (me, Time.zeroTime));
      ignore (Fiber.spawn (fn () => Actor.send (me, 2)));
      option ("long before the time", SOME 2, fn () => Actor.receiveUntil (me, soon 60000000));
      (* messages and times together: none is lost, and none comes twice *)
      let val n = 60
          val () = ignore (Fiber.spawn (fn () => List.app (fn i => (Actor.send (me, i); Fiber.yield ())) (range (0, n))))
          fun go (k, l) = if k = n then List.rev l
                          else case Actor.receiveUntil (me, soon 1) of SOME i => go (k + 1, i :: l) | NONE => (Fiber.yield (); go (k, l))
      in ints ("each once, in order", range (0, n), fn () => go (0, [])) end
    end

  (* an actor that is interrupted while messages come receives them all *)
  fun interrupted () =
    let
      val got = Atomic.new [] and heard = Atomic.new 0 and n = 60 and me = Fiber.self ()
      val fiber = Atomic.new me
      val a = Actor.spawn (fn self =>
        let
          fun go k = if k = n then () else case (SOME (Actor.receive self) handle SML90.Interrupt => NONE) of
                       NONE => (ignore (Atomic.fetchAdd (heard, 1)); go k)
                     | SOME i => (Atomic.set (got, i :: Atomic.get got); go (k + 1))
        in Atomic.set (fiber, Fiber.self ()); go 0 end)
    in
      until (fn () => Atomic.get fiber <> me);
      List.app (fn i => (Fiber.interrupt (Atomic.get fiber); Actor.send (a, i); if i mod 3 = 0 then times (5, Fiber.yield) else ())) (range (0, n));
      until (fn () => List.length (Atomic.get got) = n);
      ints ("each once, in order", range (0, n), fn () => List.rev (Atomic.get got))
    end

  val tests =
    Test.describe "actor"
      [Test.it "counts" counts, Test.it "order" order, Test.it "ring" ring, Test.it "another" another,
       Test.it "until-a-time" untilATime, Test.it "interrupted" interrupted]
end

structure ActorMain = Main (struct val name = "concurrent/actor/actor" val tests = ActorTest.tests end)
val () = ActorMain.main ()
