(* libraries: concurrent/sync test/unit *)
(* Thread, Poly/ML's: what is said holds in every order that fibers may run in,
   and the runner has the suite run in many (tests/runner/concurrent.sml). *)
structure ThreadTest =
struct
  structure T = Thread.Thread
  structure M = Thread.Mutex
  structure C = Thread.ConditionVar
  val int = Expect.eq Int.toString
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  val text = Expect.eq (fn s => s)
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun until f = if f () then () else (Fiber.yield (); until f)
  fun over t = until (fn () => not (T.isActive t))
  fun soon n = Time.+ (Time.now (), Time.fromMicroseconds n)
  fun locked (m, f) = (M.lock m; f () before M.unlock m)
  fun fork f = T.fork (f, [])
  fun forGood () = Fiber.park (Fiber.wait ()) : unit

  fun threads () =
    let
      val m = M.mutex () and sum = ref 0 and me = T.self ()
      val go = Atomic.new false
      val ts = List.map (fn i => fork (fn () => (until (fn () => Atomic.get go); locked (m, fn () => sum := !sum + i)))) (range (1, 10))
    in
      Expect.that ("under way", List.all T.isActive ts);
      Atomic.set (go, true);
      List.app over ts;
      int ("all of them", 55, fn () => !sum);
      Expect.that ("one is itself", T.equal (me, T.self ()) andalso me = T.self () andalso not (T.equal (me, hd ts)));
      let val seen = ref (T.self ()) val t = fork (fn () => locked (m, fn () => seen := T.self ()))
      in over t; Expect.that ("and what fork gave", locked (m, fn () => !seen = t)) end
    end

  (* a thread ends by an exception, or exit, and the program goes on *)
  fun ends () =
    let val said = Atomic.new 0
        fun ends (label, f) = let val t = fork f in over t; int (label, 0, fn () => Atomic.get said) end
    in
      ends ("an exception", fn () => (ignore (hd [] : int); Atomic.set (said, 1)));
      ends ("exit", fn () => (T.exit (); Atomic.set (said, 2)));
      Expect.raises ("interrupt of one that is over", fn Thread.Thread _ => true | _ => false,
                     fn () => let val t = fork (fn () => ()) in over t; T.interrupt t end)
    end

  fun show a = case a of
      T.EnableBroadcastInterrupt b => "broadcast " ^ Bool.toString b
    | T.InterruptState s => (case s of T.InterruptDefer => "defer" | T.InterruptSynch => "synch" | T.InterruptAsynch => "asynch" | T.InterruptAsynchOnce => "once")
    | T.MaximumMLStack NONE => "stack NONE" | T.MaximumMLStack (SOME n) => "stack " ^ Int.toString n
  fun shown () = String.concatWith ", " (List.map show (T.getAttributes ()))
  fun attributes () =
    let
      fun wrong (label, f) = Expect.raises (label, fn Thread.Thread _ => true | _ => false, f)
      fun within list = let val m = M.mutex () val s = ref "" val t = T.fork (fn () => let val x = shown () in locked (m, fn () => s := x) end, list)
                        in over t; locked (m, fn () => !s) end
    in
      text ("those of a new one", "stack NONE, broadcast false, synch", fn () => within []);
      text ("those it is given", "stack 5, broadcast true, defer", fn () => within [T.InterruptState T.InterruptDefer, T.MaximumMLStack (SOME 5), T.EnableBroadcastInterrupt true]);
      text ("this one's", "stack NONE, broadcast false, synch", shown);
      T.setAttributes [T.InterruptState T.InterruptAsynchOnce];
      text ("changed", "stack NONE, broadcast false, once", shown);
      wrong ("twice", fn () => T.setAttributes [T.InterruptState T.InterruptDefer, T.InterruptState T.InterruptDefer]);
      wrong ("fork, twice", fn () => ignore (T.fork (fn () => (), [T.EnableBroadcastInterrupt true, T.EnableBroadcastInterrupt true])));
      wrong ("a stack of nothing", fn () => T.setAttributes [T.MaximumMLStack (SOME 0)]);
      T.setAttributes [T.InterruptState T.InterruptSynch];
      text ("and back", "stack NONE, broadcast false, synch", shown)
    end

  fun interrupts () =
    let
      val said = Atomic.new "" and ready = Atomic.new false and go = Atomic.new false
      fun one (label, wanted, attributes, f) =
        let
          val () = (Atomic.set (said, ""); Atomic.set (ready, false); Atomic.set (go, false))
          val t = T.fork (fn () => f () handle T.Interrupt => Atomic.set (said, Atomic.get said ^ "interrupted"), attributes)
        in until (fn () => Atomic.get ready); T.interrupt t; Atomic.set (go, true); over t; text (label, wanted, fn () => Atomic.get said) end
      fun set s = Atomic.set (said, Atomic.get said ^ s ^ ", ")
      (* without a wait that an interrupt ends *)
      fun waitDeferred () = (Atomic.set (ready, true); let fun go' () = if Atomic.get go then () else ((Fiber.yield () handle SML90.Interrupt => set "yield"); go' ()) in go' () end)
    in
      one ("where it waits", "interrupted", [], fn () => (Atomic.set (ready, true); forGood ()));
      one ("where it asks", "interrupted", [], fn () => (Atomic.set (ready, true); let fun go () = (T.testInterrupt (); go ()) in go () end));
      one ("deferred until it is not", "waited, interrupted", [T.InterruptState T.InterruptDefer],
           fn () => (waitDeferred (); T.testInterrupt (); set "waited"; T.setAttributes [T.InterruptState T.InterruptSynch]; T.testInterrupt (); set "missed"));
      one ("and at once where that is asked", "waited, interrupted", [T.InterruptState T.InterruptDefer],
           fn () => (waitDeferred (); set "waited"; T.setAttributes [T.InterruptState T.InterruptAsynch]; set "missed"));
      Expect.raises ("this one's own", fn T.Interrupt => true | _ => false, fn () => (T.interrupt (T.self ()); T.testInterrupt ()))
    end

  fun broadcasts () =
    let
      val heard = Atomic.new [] and ready = Atomic.new 0 and m = M.mutex ()
      fun one (i, b) = T.fork (fn () => (ignore (Atomic.fetchAdd (ready, 1)); forGood () handle T.Interrupt => locked (m, fn () => Atomic.set (heard, i :: Atomic.get heard))),
                               [T.EnableBroadcastInterrupt b])
      val ts = List.map (fn i => (i, one (i, i mod 2 = 0))) (range (0, 6))
      val () = until (fn () => Atomic.get ready = 6)
      val () = T.broadcastInterrupt ()
      val () = List.app (fn (i, t) => if i mod 2 = 0 then over t else ()) ts
    in
      int ("those that asked for it", 3, fn () => List.length (Atomic.get heard));
      Expect.that ("and no other", List.all (fn i => i mod 2 = 0) (Atomic.get heard) andalso List.all (fn (i, t) => i mod 2 = 0 orelse T.isActive t) ts);
      List.app (fn (i, t) => if i mod 2 = 1 then T.interrupt t else ()) ts;
      List.app (over o #2) ts;
      (* nobody listens any more *)
      T.broadcastInterrupt ();
      Fiber.yield ()
    end

  (* no interrupt ends the wait for a mutex *)
  fun mutexes () =
    let
      val m = M.mutex () and said = Atomic.new "" and ready = Atomic.new false
      val () = M.lock m
      val t = fork (fn () => (Atomic.set (ready, true); M.lock m; Atomic.set (said, "has it"); M.unlock m;
                              T.testInterrupt () handle T.Interrupt => Atomic.set (said, "has it, and was interrupted")))
    in
      until (fn () => Atomic.get ready);
      T.interrupt t;
      times (100, Fiber.yield);
      text ("it waits", "", fn () => Atomic.get said);
      Expect.that ("held", not (M.trylock m));
      M.unlock m;
      over t;
      text ("and has it", "has it, and was interrupted", fn () => Atomic.get said);
      Expect.that ("free", M.trylock m)
    end

  fun conditions () =
    let
      val m = M.mutex () and c = C.conditionVar () and ready = ref 0 and go = ref false and said = Atomic.new []
      fun note s = Atomic.set (said, s :: Atomic.get said)
      val both = Expect.eq (fn b => Bool.toString b)
    in
      M.lock m;
      both ("a time that has passed", false, fn () => C.waitUntil (c, m, Time.zeroTime));
      times (20, fn () => both ("a short time", false, fn () => C.waitUntil (c, m, soon 50)));
      Expect.that ("held after it", not (M.trylock m));
      M.unlock m;
      let
        val t = fork (fn () => (M.lock m; ready := !ready + 1; C.wait (c, m) handle T.Interrupt => note (if M.trylock m then "without the mutex" else "with the mutex"); M.unlock m))
        val () = until (fn () => locked (m, fn () => !ready = 1))
      in T.interrupt t; over t; text ("interrupted", "with the mutex", fn () => hd (Atomic.get said)) end;
      let
        fun waits () = (M.lock m; ready := !ready + 1; let fun look () = if !go then () else (ignore (C.waitUntil (c, m, soon 60000000)); look ()) in look () end; M.unlock m)
        val ts = List.map (fn _ => fork waits) (range (0, 5))
        val () = until (fn () => locked (m, fn () => !ready = 6))
      in
        locked (m, fn () => go := true); C.broadcast c; List.app over ts;
        Expect.that ("all are woken", M.trylock m)
      end
    end

  (* a store of a thread's own *)
  fun store () =
    let
      val a = Universal.tag () and b : string Universal.tag = Universal.tag () and seen = Atomic.new (SOME 9)
      val () = (T.setLocal (a, 1); T.setLocal (b, "b"); T.setLocal (a, 2))
      val t = fork (fn () => (Atomic.set (seen, T.getLocal a); T.setLocal (a, 3)))
    in
      over t;
      Expect.that ("a new thread has none", not (isSome (Atomic.get seen)));
      Expect.that ("this one's stay", T.getLocal a = SOME 2 andalso T.getLocal b = SOME "b");
      Expect.raises ("a value of another tag", fn Match => true | _ => false, fn () => Universal.tagProject b (Universal.tagInject (Universal.tag ()) "x"))
    end

  (* as programs for Poly/ML have them: a future, and a limit of time *)
  datatype 'a result = Value of 'a | Raised of exn
  fun future f =
    let
      val m = M.mutex () and c = C.conditionVar () and r = ref NONE
      fun body () = let val x = Value (f ()) handle e => Raised e in M.lock m; r := SOME x; M.unlock m; C.broadcast c end
      val t = fork body
      fun join () = (M.lock m; let fun look () = case !r of SOME x => x | NONE => (C.wait (c, m); look ()) val x = look () in M.unlock m; x end)
    in (t, fn () => case join () of Value x => x | Raised e => raise e) end
  exception TimeOut
  fun limited (d, f) =
    let
      val m = M.mutex () and c = C.conditionVar () and r = ref NONE
      val t = fork (fn () => let val x = Value (f ()) handle e => Raised e in M.lock m; r := SOME x; M.unlock m; C.signal c end)
      val until = soon d
      val () = M.lock m
      fun look () = case !r of SOME x => SOME x | NONE => if C.waitUntil (c, m, until) then look () else !r
      val x = look ()
      val () = M.unlock m
    in
      case x of
        SOME (Value x) => x
      | SOME (Raised e) => raise e
      | NONE => (T.interrupt t handle Thread.Thread _ => (); over t; raise TimeOut)
    end
  fun programs () =
    let
      val fs = List.map (fn i => #2 (future (fn () => i * i))) (range (0, 10))
      fun fib n = if n < 2 then n else let val (_, a) = future (fn () => fib (n - 1)) in fib (n - 2) + a () end
    in
      ints ("futures", List.map (fn i => i * i) (range (0, 10)), fn () => List.map (fn f => f ()) fs);
      Expect.raises ("one that raises", fn Empty => true | _ => false, fn () => #2 (future (fn () => hd [] : int)) ());
      int ("a tree of them", 21, fn () => fib 8);
      int ("within the time", 7, fn () => limited (60000000, fn () => 7));
      Expect.raises ("not within it", fn TimeOut => true | _ => false, fn () => limited (2000, forGood))
    end

  (* the two structures called Mutex, in one program *)
  fun both () =
    let val m = Mutex.new () and n = M.mutex ()
    in Expect.that ("each by its name", Mutex.protect (m, fn () => (M.lock n; not (Mutex.tryLock m) andalso not (M.trylock n)))) end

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

  (* one thread wants no broadcast any more as another begins to want one *)
  fun justThen () =
    let
      fun wants b = T.setAttributes [T.EnableBroadcastInterrupt b]
      val heard = ref 0
      fun hear _ =
        (wants true; times (3, Fiber.yield); T.broadcastInterrupt (); T.testInterrupt (); wants false) handle T.Interrupt => (heard := !heard + 1; wants false)
      (* two that want one meanwhile, for the list to be longer *)
      val others = List.map (fn _ => T.fork (fn () => forGood (), [T.EnableBroadcastInterrupt true, T.InterruptState T.InterruptDefer])) (range (0, 2))
    in
      steps (150, fn _ => (), fn _ => (T.setAttributes [T.EnableBroadcastInterrupt true, T.InterruptState T.InterruptDefer]; wants false), hear);
      int ("each time", 150, fn () => !heard)
    end

  val tests =
    Test.describe "thread"
      [Test.it "threads" threads, Test.it "ends" ends, Test.it "attributes" attributes, Test.it "interrupts" interrupts,
       Test.it "broadcasts" broadcasts, Test.it "mutexes" mutexes, Test.it "conditions" conditions, Test.it "store" store,
       Test.it "programs" programs, Test.it "both" both,
       Test.it "just-then" justThen]
end

structure ThreadMain = Main (struct val name = "concurrent/polyml/thread" val tests = ThreadTest.tests end)
val () = ThreadMain.main ()
