(* libraries: concurrent/channel test/unit *)
(* Scope: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml). *)
structure ScopeTest =
struct
  val int = Expect.eq Int.toString
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  val text = Expect.eq (fn s => s)
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun until f = if f () then () else (Fiber.yield (); until f)
  fun settle () = times (100, Fiber.yield)
  fun soon n = Time.+ (Runtime.clock (), Time.fromMilliseconds n)
  fun raises (label, wanted, f) = Expect.raises (label, fn e => exnName e = wanted, f)
  fun forGood () = Fiber.park (Fiber.wait ()) : unit
  exception First and Second

  (* fibers of a scope, with a count of those that began and of those that ended,
     however they ended *)
  fun counted () =
    let val began = Atomic.new 0 and ended = Atomic.new 0
        fun one f () =
          (ignore (Atomic.fetchAdd (began, 1));
           (f () handle e => (ignore (Atomic.fetchAdd (ended, 1)); raise e));
           ignore (Atomic.fetchAdd (ended, 1)))
    in (one, fn label => int (label ^ ": all that began have ended", Atomic.get began, fn () => Atomic.get ended)) end

  fun all () =
    let val n = Atomic.new 0 and (one, over) = counted ()
        fun tree s 0 = ignore (Atomic.fetchAdd (n, 1))
          | tree s k = List.app (fn _ => Scope.fork (s, one (fn () => (Fiber.yield (); tree s (k - 1))))) [1, 2, 3]
    in
      int ("nothing begun", 1, fn () => Scope.run (fn _ => 1));
      text ("the body's value", "body", fn () => Scope.run (fn s => (tree s 3; "body")));
      over "a tree";
      int ("every leaf", 27, fn () => Atomic.get n)
    end

  fun failure () =
    let
      fun run (label, wanted, body) =
        let val (one, over) = counted () in raises (label, wanted, fn () => Scope.run (body one)); over label end
    in
      run ("the body", "First", fn one => fn s => (Scope.fork (s, one forGood); raise First));
      run ("a fiber", "First", fn one => fn s => (Scope.fork (s, one forGood); Scope.fork (s, one (fn () => raise First)); forGood ()));
      run ("a fiber, the body over", "First",
           fn one => fn s => (Scope.fork (s, one forGood); Scope.fork (s, one (fn () => (times (30, Fiber.yield); raise First)))));
      run ("what is raised after it is not heard", "First", fn one => fn s =>
             (Scope.fork (s, one (fn () => forGood () handle SML90.Interrupt => raise Second)); raise First));
      (* the program goes on, with nothing left to be raised *)
      settle ()
    end

  fun cancelled () =
    let val (one, over) = counted ()
    in
      text ("the body's value all the same", "done",
            fn () => Scope.run (fn s => (times (4, fn () => Scope.fork (s, one forGood)); Scope.cancel s; "done")));
      over "by the body";
      raises ("the body cut short", "Cancelled", fn () => Scope.run (fn s => (Scope.fork (s, one (fn () => Scope.cancel s)); forGood ())));
      over "by a fiber";
      raises ("the body's own exception", "First", fn () => Scope.run (fn s => (Scope.cancel s; raise First)));
      (* an interrupt that the body did not come to is not left behind *)
      times (20, fn () =>
        (ignore (Scope.run (fn s => Scope.fork (s, fn () => Scope.cancel s))) handle Scope.Cancelled => ();
         times (3, Fiber.yield)));
      (* one that handles it and waits again hears a second *)
      let val heard = Atomic.new 0
          fun again k () = if k = 0 then () else (forGood () handle SML90.Interrupt => ignore (Atomic.fetchAdd (heard, 1)); again (k - 1) ())
      in
        Scope.run (fn s => (Scope.fork (s, again 3); until (fn () => (Scope.cancel s; Fiber.yield (); Atomic.get heard = 3))));
        int ("as often as it is told", 3, fn () => Atomic.get heard)
      end
    end

  (* a fiber begun in a scope that was cancelled runs up to its first wait, and
     is waited for: what it is handed it gives back *)
  fun late () =
    let
      val (one, over) = counted ()
      fun gone () = (Scope.check (); false) handle SML90.Interrupt => true
      (* a pipe for a connection, whose reader comes to its end once it is closed *)
      fun handed (label, begun) =
        let
          val {infd, outfd} = Posix.IO.pipe ()
          fun serve () = forGood () handle e => (Posix.IO.close outfd; raise e)
        in
          begun (one serve);
          over label;
          int (label ^ ": it is closed", 0, fn () =>
            Scope.runUntil (soon 20000, fn _ => Word8Vector.length (Posix.IO.readVec (infd, 1))));
          Posix.IO.close infd
        end
      val heard = Atomic.new 0
      fun hears f () = f () handle SML90.Interrupt => (ignore (Atomic.fetchAdd (heard, 1)); raise SML90.Interrupt)
      val computed = Atomic.new 0
      fun computes 0 = ignore (Atomic.fetchAdd (computed, 1)) | computes n = computes (n - 1)
      (* one after another, each begun by the one before *)
      fun line (_, 0) = () | line (s, n) = (computes 1; Scope.fork (s, one (fn () => line (s, n - 1))))
    in
      handed ("handed over behind a cancellation", fn serve => Scope.run (fn s => (Scope.cancel s; Scope.fork (s, serve))));
      (* the time comes when the connection is there, and before it is handed
         over; and again where it came before the body was begun *)
      handed ("handed over behind the time", fn serve =>
        let
          val begun = ref false
          fun body s = (ignore (Runtime.maskInterrupt true); begun := true; until gone; Scope.fork (s, serve))
          fun go () = (raises ("the time", "Deadline", fn () => Scope.runUntil (soon 2, body)); if !begun then () else go ())
        in go () end);
      handed ("handed over by a fiber", fn serve =>
        Scope.run (fn s => Scope.fork (s, fn () => (Scope.cancel s; Scope.fork (s, serve)))) handle Scope.Cancelled => ());
      Scope.run (fn s => (Scope.cancel s; Scope.fork (s, one (hears forGood)); Scope.fork (s, one (hears Fiber.yield));
                          Scope.fork (s, one (hears (fn () => (computes 5; Scope.check (); computes 5))))));
      over "each has its turn";
      int ("the first wait raises, and check", 3, fn () => Atomic.get heard);
      int ("and what is before it is done", 1, fn () => Atomic.get computed);
      Scope.run (fn s => (Scope.cancel s; line (s, 20)));
      over "a line of fibers that compute";
      int ("to their end", 21, fn () => Atomic.get computed);
      (* one from outside the scope that comes as the last of the others ends: it
         is waited for, or the scope is over and it has not begun *)
      times (30, fn () =>
        let
          val inside = Atomic.new NONE and through = Atomic.new false
          fun comes () =
            case Atomic.get inside of
              NONE => (Fiber.yield (); comes ())
            | SOME s => ((Scope.fork (s, one Fiber.yield) handle Fail _ => ()); Atomic.set (through, true))
        in
          ignore (Fiber.spawn comes);
          Scope.run (fn s => (Scope.fork (s, one Fiber.yield); Atomic.set (inside, SOME s)));
          over "as the last ends";
          until (fn () => Atomic.get through);
          over "once all have come"
        end)
    end

  (* a scope in a scope: a cancellation goes through, and ends no more than what
     it is for *)
  fun nested () =
    let val (one, over) = counted ()
        val inner = Atomic.new "nothing"
    in
      int ("the inner fails, and the outer goes on", 7, fn () =>
        Scope.run (fn s =>
          (Scope.fork (s, one (fn () => times (10, Fiber.yield)));
           Scope.run (fn t => (Scope.fork (t, one forGood); raise First)) handle First => 7)));
      over "the inner fails";
      raises ("the outer fails", "Second", fn () =>
        Scope.run (fn s =>
          let val ready = Atomic.new 0
              fun wait () = (ignore (Atomic.fetchAdd (ready, 1)); forGood ())
          in
            (* one whose body waits, and one that waits for its fibers *)
            Scope.fork (s, one (fn () => Scope.run (fn t => (Scope.fork (t, one wait); wait ()))));
            Scope.fork (s, one (fn () => Scope.run (fn t => Scope.fork (t, one wait))
                                         handle e => (Atomic.set (inner, exnName e); raise e)));
            until (fn () => Atomic.get ready = 3);
            settle ();
            raise Second
          end));
      over "the outer fails";
      text ("what the inner raises", "Interrupt", fn () => Atomic.get inner)
    end

  (* `check`, which hears of the scopes around as well *)
  fun checks () =
    let val (one, over) = counted ()
        (* the mask has its yields raise nothing *)
        fun go () = (Scope.check (); Fiber.yield (); go ())
        fun compute () = (ignore (Runtime.maskInterrupt true); go ())
    in
      Scope.check ();
      raises ("one that computes", "First", fn () =>
        Scope.run (fn s => (Scope.fork (s, one compute); Scope.fork (s, one (fn () => Scope.run (fn _ => compute ())))
                            ; times (10, Fiber.yield); raise First)));
      over "computing";
      Scope.check ();
      int ("a scope of its own is not cancelled by the one inside", 3, fn () =>
        Scope.run (fn _ => (Scope.run (fn t => Scope.cancel t); Scope.check (); 3)))
    end

  fun deadline () =
    let val (one, over) = counted ()
    in
      raises ("one that has passed", "Deadline", fn () => Scope.runUntil (Time.zeroTime, fn _ => Expect.that ("not begun", false)));
      raises ("the body waits", "Deadline", fn () => Scope.runUntil (soon 2, fn s => (times (3, fn () => Scope.fork (s, one forGood)); forGood ())));
      over "the body waits";
      raises ("a fiber waits", "Deadline", fn () => Scope.runUntil (soon 2, fn s => Scope.fork (s, one forGood)));
      over "a fiber waits";
      int ("all over before it", 5, fn () => Scope.runUntil (soon 60000, fn s => (Scope.fork (s, one Fiber.yield); 5)));
      raises ("an exception before it", "First", fn () => Scope.runUntil (soon 60000, fn s => (Scope.fork (s, one (fn () => raise First)); forGood ())));
      raises ("the outer one's time", "Deadline", fn () =>
        Scope.runUntil (soon 2, fn _ => Scope.runUntil (soon 60000, fn s => (Scope.fork (s, one forGood); forGood ()))));
      over "the outer one's time";
      (* the time and the end together: one or the other, and never both *)
      times (30, fn () =>
        (ignore (Scope.runUntil (Time.+ (Runtime.clock (), Time.fromMicroseconds 40), fn s => (Scope.fork (s, one Fiber.yield); times (4, Fiber.yield))))
         handle Scope.Deadline => (); Fiber.yield ()));
      over "together"
    end

  fun first () =
    let val (one, over) = counted ()
        fun give x = fn () => (one (fn () => ()) (); x)
    in
      int ("the one that comes to an end", 2, fn () => Scope.first [fn () => (one forGood (); 1), give 2, fn () => (one forGood (); 3)]);
      over "the others";
      let val x = Scope.first (List.map (fn i => give i) (range (0, 8))) in Expect.that ("one of them", x >= 0 andalso x < 8) end;
      (* no more are begun once there is a value: where turns are taken from who
         computes, the first has given its own before the last is begun, in this
         run of many or another *)
      let
        val turned = Atomic.new false
        val _ = Fiber.spawn (fn () => Atomic.set (turned, true))
        fun taken t = Atomic.get turned orelse (Time.< (Runtime.clock (), t) andalso taken t)
        fun some t =
          let val begun = Atomic.new 0
          in
            ignore (Scope.first (List.map (fn i => fn () => (ignore (Atomic.fetchAdd (begun, 1)); i)) (range (0, 100))));
            Atomic.get begun < 100 orelse Time.< (Runtime.clock (), t) andalso some t
          end
      in Expect.that ("no more are begun", not (taken (soon 50)) orelse some (soon 5000)) end;
      raises ("one that raises", "First", fn () => Scope.first [fn () => (one forGood (); 1), fn () => raise First]);
      raises ("none", "Empty", fn () => Scope.first [] : int);
      raises ("one that raises Cancelled", "Cancelled", fn () => Scope.first [fn () => raise Scope.Cancelled] : int)
    end

  (* the one who runs a scope is interrupted, in the body and after it: the
     fibers are told, and are over as it hears of it; as often as it comes *)
  fun interrupted () =
    let
      fun one (label, body) =
        let
          val (one, over) = counted ()
          val said = Atomic.new "" and ready = Atomic.new false
          (* a fiber that takes some time to end *)
          fun slow () = (Atomic.set (ready, true); forGood () handle SML90.Interrupt => times (20, fn () => Fiber.yield () handle SML90.Interrupt => ()))
          val f = Fiber.spawn (fn () => (Scope.run (body (one, slow)); Atomic.set (said, "went on")) handle e => Atomic.set (said, exnName e))
        in
          until (fn () => Atomic.get ready);
          settle ();
          until (fn () => (Fiber.interrupt f; Fiber.yield (); Atomic.get said <> ""));
          text (label, "Interrupt", fn () => Atomic.get said);
          over label
        end
    in
      one ("in the body", fn (one, slow) => fn s => (Scope.fork (s, one slow); forGood ()));
      one ("as it waits for the others", fn (one, slow) => fn s => Scope.fork (s, one slow))
    end

  fun after () =
    let val s = Scope.run (fn s => s)
    in
      Expect.raises ("begun after the end", fn Fail _ => true | _ => false,
                     fn () => Scope.fork (s, fn () => Expect.that ("not this", false)));
      Scope.cancel s;
      Expect.raises ("and after a cancellation", fn Fail _ => true | _ => false,
                     fn () => Scope.fork (s, fn () => Expect.that ("nor this", false)));
      settle ()
    end

  (* a channel that a cancelled fiber waited at serves another *)
  fun channel () =
    let val c = Channel.new ()
    in
      Scope.run (fn s => (times (3, fn () => Scope.fork (s, fn () => ignore (Channel.receive c : int)));
                          Scope.fork (s, fn () => Event.select [Event.wrap (Event.receive c, ignore), Event.wrap (Event.receive c, ignore)]);
                          settle (); Scope.cancel s));
      Scope.run (fn s => (Scope.fork (s, fn () => Channel.send (c, 5)); int ("the next has it", 5, fn () => Channel.receive c)))
    end

  (* many that end while a scope lives leave nothing in it *)
  fun served () =
    let
      fun live () = (Runtime.collect (); #live (Runtime.stats ()))
      val done = Atomic.new 0
    in
      Scope.run (fn s =>
        let
          val before' = live ()
          (* the yields let one that has done it leave, or many would be here at
             once where this fiber's turns always end while it has the lock *)
          fun go 0 = ()
            | go k = (Scope.fork (s, fn () => ignore (Atomic.fetchAdd (done, 1))); until (fn () => Atomic.get done > 1000 - k);
                      times (5, Fiber.yield); go (k - 1))
          val () = go 1000
          val more = live () - before'
        in Expect.that ("a thousand that have ended take " ^ Int.toString more ^ " bytes more", more < 40000) end)
    end

  val tests =
    Test.describe "scope"
      [Test.it "all" all, Test.it "failure" failure, Test.it "cancelled" cancelled, Test.it "late" late, Test.it "nested" nested, Test.it "checks" checks,
       Test.it "deadline" deadline, Test.it "first" first, Test.it "interrupted" interrupted, Test.it "after" after,
       Test.it "channel" channel, Test.it "served" served]
end

structure ScopeMain = Main (struct val name = "concurrent/scope/scope" val tests = ScopeTest.tests end)
val () = ScopeMain.main ()
