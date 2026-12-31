(* libraries: test/unit *)
(* Promise: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml). *)
structure PromiseTest =
struct
  val int = Expect.eq Int.toString
  val option = Expect.eq (fn NONE => "NONE" | SOME i => "SOME " ^ Int.toString i)
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun until f = if f () then () else (Fiber.yield (); until f)
  fun soon n = Time.+ (Runtime.clock (), Time.fromMilliseconds n)
  fun twice (label, f) = Expect.raises (label, fn Promise.Twice => true | _ => false, f)

  fun once () =
    let val p = Promise.new ()
    in
      option ("nothing yet", NONE, fn () => Promise.poll p);
      Promise.fulfil (p, 1);
      option ("a value", SOME 1, fn () => Promise.poll p);
      int ("which stays", 1, fn () => (ignore (Promise.await p); Promise.await p));
      twice ("a second value", fn () => Promise.fulfil (p, 2));
      twice ("an exception after it", fn () => Promise.break (p, Empty));
      int ("changes nothing", 1, fn () => Promise.await p)
    end

  fun broken () =
    let
      val p : int Promise.promise = Promise.new ()
      fun raises (label, f) = Expect.raises (label, fn Fail "broken" => true | _ => false, f)
      val w = Promise.async (fn () => Promise.await p handle Fail "broken" => 5)
    in
      times (20, Fiber.yield);
      Promise.break (p, Fail "broken");
      raises ("await", fn () => Promise.await p);
      raises ("poll", fn () => Promise.poll p);
      raises ("awaitUntil", fn () => Promise.awaitUntil (p, Time.zeroTime));
      int ("one that waited", 5, fn () => Promise.await w);
      twice ("a value after it", fn () => Promise.fulfil (p, 2))
    end

  (* all who wait have it, whenever they came *)
  fun many () =
    let
      val p = Promise.new ()
      val ws = List.map (fn i => Promise.async (fn () => (times (i, Fiber.yield); i * Promise.await p))) (range (0, 20))
    in
      times (10, Fiber.yield);
      Promise.fulfil (p, 3);
      ints ("each", List.map (fn i => 3 * i) (range (0, 20)), fn () => List.map Promise.await ws)
    end

  (* of several that give it one is first, and the others are told *)
  fun racing () =
    let
      val p = Promise.new ()
      val ws = List.map (fn i => Promise.async (fn () => (Promise.fulfil (p, i); 1) handle Promise.Twice => 0)) (range (0, 10))
      val won = List.map Promise.await ws
    in
      int ("one was first", 1, fn () => List.foldl op + 0 won);
      Expect.that ("its value is there", List.nth (won, Promise.await p) = 1)
    end

  fun async () =
    (int ("a value", 42, fn () => Promise.await (Promise.async (fn () => 6 * 7)));
     Expect.raises ("an exception", fn Empty => true | _ => false, fn () => Promise.await (Promise.async (fn () => hd [] : int)));
     (* one that somebody else has fulfilled is no matter to the function *)
     let val go = Promise.new () and over = Promise.new ()
         val p = Promise.async (fn () => (Promise.await go; Promise.fulfil (over, ()); 1))
     in
       Promise.fulfil (p, 2); Promise.fulfil (go, ()); Promise.await over; times (30, Fiber.yield);
       int ("the first value", 2, fn () => Promise.await p)
     end)

  fun untilATime () =
    let val p = Promise.new ()
    in
      option ("a time that has passed", NONE, fn () => Promise.awaitUntil (p, Time.zeroTime));
      times (40, fn () => option ("a short time", NONE, fn () => Promise.awaitUntil (p, Time.+ (Runtime.clock (), Time.fromMicroseconds 50))));
      ignore (Fiber.spawn (fn () => Promise.fulfil (p, 1)));
      option ("long before the time", SOME 1, fn () => Promise.awaitUntil (p, soon 60000));
      option ("there, and the time passed", SOME 1, fn () => Promise.awaitUntil (p, Time.zeroTime))
    end

  fun interrupted () =
    let
      val p = Promise.new () and said = Promise.new () and ready = Promise.new ()
      val f = Fiber.spawn (fn () => (Promise.fulfil (ready, ()); Promise.fulfil (said, Promise.await p handle SML90.Interrupt => ~1)))
    in
      Promise.await ready;
      Fiber.interrupt f;
      int ("one that waits", ~1, fn () => Promise.await said);
      Promise.fulfil (p, 4);
      int ("the promise", 4, fn () => Promise.await p)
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

  (* a value that comes just as a fiber gets in line for it *)
  fun justThen () =
    let val ps = Vector.tabulate (151, fn _ => Promise.new ()) and sum = ref 0
    in
      steps (150, fn _ => (), fn i => sum := !sum + Promise.await (Vector.sub (ps, i)), fn i => Promise.fulfil (Vector.sub (ps, i), i));
      int ("each value", 150 * 151 div 2, fn () => !sum)
    end

  val tests =
    Test.describe "promise"
      [Test.it "once" once, Test.it "broken" broken, Test.it "many" many, Test.it "racing" racing, Test.it "async" async,
       Test.it "until-a-time" untilATime, Test.it "interrupted" interrupted,
       Test.it "just-then" justThen]
end

structure PromiseMain = Main (struct val name = "concurrent/task/promise" val tests = PromiseTest.tests end)
val () = PromiseMain.main ()
