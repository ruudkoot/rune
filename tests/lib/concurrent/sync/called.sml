(* libraries: concurrent/lock concurrent/actor concurrent/channel concurrent/task concurrent/scope concurrent/stm concurrent/polyml test/unit *)
(* The structures of lib/concurrent in a function that C calls back. No other
   fiber of its worker runs until it returns, so nothing there can wait, and that
   for a lock whose holder lost its turn is a wait as any other: what is done
   there either succeeds or raises Fail and has done nothing. Then no lock is
   held, the mask is as it was, and every fiber goes on.

   Other fibers are at the same structure all the while, and it is the slices of
   the runner (tests/runner/concurrent.sml) that have them lose their turns in
   the middle of what they do. A build without the foreign functions has none of
   it to do: there who waits does wait. Named libc.so.6, so for this system
   alone. *)
structure CalledTest =
struct
  val int = Expect.eq Int.toString
  val text = Expect.eq (fn s => s)
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  (* whether f holds within so many turns: a lock that nobody lets go is no
     reason to wait for good (of several workers, whose turns a yield does not count, within a minute) *)
  fun turn () = if Fiber.workers () = 1 then Fiber.yield () else OS.Process.sleep (Time.fromMilliseconds 1)
  fun within f = let fun go k = f () orelse k > 0 andalso (turn (); go (k - 1)) in go (if Fiber.workers () = 1 then 200000 else 60000) end
  (* n fibers, and whether all of them have ended *)
  fun fibers (n, f) =
    let
      val over = Atomic.new 0
      val () = List.app (fn i => ignore (Fiber.spawn (fn () => (f i; ignore (Atomic.fetchAdd (over, 1)))))) (range (0, n))
    in fn () => within (fn () => Atomic.get over = n) end
  (* a fiber of its own can do f *)
  fun can (what, f) = Expect.that (what, fibers (1, fn _ => f ()) ())

  (* f done as C's qsort asks which of two numbers comes first *)
  val todo = ref (fn () => ())
  fun next () = let val f = !todo in todo := (fn () => ()); f () end
  val sort =
    if not (RuneForeign.available ()) then fn () => raise Fail "no foreign functions"
    else
      let
        open RuneForeign
        val libc = openLibrary "libc.so.6"
        val qsort = prepare {symbol = symbol (libc, "qsort"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}
        val compare = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0),
                                function = fn _ => (next (); Signed 0)}
        val space = allocate 0w8
        val () = write (space, 0w0, "abcdefgh")
      in fn () => ignore (invoke (qsort, [Address (SOME space), Unsigned 0w2, Unsigned 0w4, Address (SOME compare)])) end
  datatype 'a outcome = None | Value of 'a | Raised of exn
  (* The interrupt is masked as C calls, and a function that is called may do
     without. How often it was masked after f, which is then the library's. *)
  val masked = ref 0
  fun called f =
    let val outcome = ref None
    in
      todo := (fn () =>
        (ignore (Runtime.maskInterrupt false);
         outcome := (Value (f ()) handle e => Raised e);
         if Runtime.maskInterrupt false then masked := !masked + 1 else ()));
      sort ();
      case !outcome of Value x => x | Raised e => raise e | None => raise Fail "C has not called"
    end
  (* whether it succeeded there *)
  fun tried f = (called f; true) handle Fail _ => false
  (* f tried n times, some turns apart, while others are about; how often it
     succeeded *)
  fun often (n, f) =
    let
      val done = ref 0
      fun go k = if k = n then () else (times (k mod 3 + 1, Fiber.yield); if tried f then done := !done + 1 else (); go (k + 1))
    in go 0; !done end
  (* two fibers that do f until they are told to stop, and lose their turns where
     the slices end them for the most part; but some they give away, as they
     have to where there are none *)
  fun busy (stop, f) =
    let fun go k = if Atomic.get stop then () else (f (); if k mod 5 = 0 then Fiber.yield () else (); go (k + 1))
    in fibers (2, fn _ => go 0) end
  fun unmasked () = (int ("the mask is as it was", 0, fn () => !masked); masked := 0)

  val rounds = 60

  fun lock () =
    let
      val l = Lock.new () and stop = Atomic.new false and count = ref 0
      (* a turn may end at each call *)
      fun spin 0 = () | spin k = spin (k - 1)
      fun add () = let val was = Lock.mask () in Lock.acquire (l, was); count := !count + 1; spin 5; Lock.release l; Lock.unmask was end
      val others = Atomic.new 0
      val over = busy (stop, fn () => (add (); ignore (Atomic.fetchAdd (others, 1))))
      val done = often (rounds, add)
    in
      Atomic.set (stop, true);
      Expect.that ("the others end", over ());
      unmasked ();
      int ("what succeeded was done", Atomic.get others + done, fn () => !count)
    end

  (* On several workers who has a lock may go on at another, and is waited for
     a while: here a fiber that is ready at the worker of the function that
     waits, which another has to take from it; and one that cannot go on, as it
     calls C itself, where one call is under way at a time. *)
  fun soon () =
    let
      val l = Lock.new () and was = Lock.mask ()
      fun taken () = tried (fn () => (ignore (Fiber.spawn (fn () => Lock.release l)); Lock.acquire (l, false)))
      (* (the machine may have other things to do for as long: once is enough) *)
      fun go k = k > 0 andalso (within (fn () => Lock.tryAcquire l) andalso (taken () orelse go (k - 1)))
    in
      Expect.that ("a worker takes who has it from the one that waits", Fiber.workers () = 1 orelse go 50);
      Lock.unmask was
    end
  fun never () =
    if Fiber.workers () = 1 then ()
    else
      let
        val l = Lock.new () and calls = Atomic.new false and has = Atomic.new false and raised = ref false and took = ref Time.zeroTime
        fun waits a = if Atomic.get a then () else waits a
        val over = fibers (1, fn _ =>
          (while not (Atomic.get calls) do turn ();
           let val was = Lock.mask () in Lock.acquire (l, was); Atomic.set (has, true); sort (); Lock.release l; Lock.unmask was end))
        fun acquires () =
          let val () = (Atomic.set (calls, true); waits has)
              val at = Runtime.clock ()
          in Lock.acquire (l, Lock.mask ()) handle e => (took := Time.- (Runtime.clock (), at); raise e) end
        val () = raised := not (tried acquires)
      in
        Expect.that ("who cannot get it is told so", !raised);
        Expect.that ("after a while", Time.>= (!took, Time.fromMilliseconds 200));
        Expect.that ("and who had it goes on", over ());
        can ("the lock is free then", fn () => let val was = Lock.mask () in Lock.acquire (l, was); Lock.release l; Lock.unmask was end)
      end

  (* A value is sent there to a fiber that receives. `~1` is the last. *)
  fun sends (send, receive) () =
    let
      val sum = Atomic.new 0
      fun take () = case receive () of ~1 => () | n => (ignore (Atomic.fetchAdd (sum, n)); take ())
      val over = fibers (2, fn _ => take ())
      val done = often (rounds, fn () => send 1)
      val told = fibers (1, fn _ => (send ~1; send ~1))
    in
      Expect.that ("it can be used still", told ());
      Expect.that ("the others end", over ());
      unmasked ();
      int ("what succeeded was received", done, fn () => Atomic.get sum)
    end
  val channel = sends (let val c = Channel.new () in (fn n => Channel.send (c, n), fn () => Channel.receive c) end)
  val mailbox = sends (let val m = Mailbox.new () in (fn n => Mailbox.send (m, n), fn () => Mailbox.receive m) end)
  val buffer = sends (let val b = Buffer.new 4 in (fn n => Buffer.send (b, n), fn () => Buffer.receive b) end)
  val mvar = sends (let val m = MVar.empty () in (fn n => MVar.put (m, n), fn () => MVar.take m) end)

  (* The fibers of other workers go on meanwhile, and one may take the value
     between the refusal of the wait there and its end: then it was sent. That
     is a moment, so it is tried for a second. *)
  fun given () =
    if Fiber.workers () = 1 then ()
    else
      let
        val c = Channel.new () and got = Atomic.new 0 and start = Runtime.clock ()
        fun take () = case Channel.receive c of ~1 => () | n => (ignore (Atomic.fetchAdd (got, n)); take ())
        val over = fibers (3, fn _ => take ())
        fun go n =
          if Time.>= (Time.- (Runtime.clock (), start), Time.fromSeconds 1) then n
          else go (if tried (fn () => Channel.send (c, 1)) then n + 1 else n)
        val done = go 0
      in
        times (3, fn () => Channel.send (c, ~1));
        Expect.that ("the others end", over ());
        unmasked ();
        int ("what was received had been sent", done, fn () => Atomic.get got)
      end

  (* Two channels are locked in their order, and a fiber is at the second alone.
     The first can be used after it. *)
  fun event () =
    let
      val a : int Channel.channel = Channel.new () and b : int Channel.channel = Channel.new () and stop = Atomic.new false
      fun ask () = Event.select [Event.wrap (Event.receive b, SOME), Event.wrap (Event.at Time.zeroTime, fn () => NONE)]
      val over = busy (stop, ignore o ask)
      val done = often (rounds, fn () => Event.select [Event.wrap (Event.receive a, ignore), Event.wrap (Event.receive b, ignore)])
      val () = can ("the first channel can be used still", fn () =>
                 (ignore (Fiber.spawn (fn () => Channel.send (a, 1))); ignore (Channel.receive a)))
    in
      Atomic.set (stop, true);
      Expect.that ("the others end", over ());
      unmasked ();
      int ("nobody was there to meet", 0, fn () => done)
    end

  (* a promise is given what it is there, or by whoever called *)
  fun promise () =
    let
      val right = Atomic.new 0
      fun one k =
        let
          val p = Promise.new ()
          (* not as many turns apart each time: two that take the lock over and
             over in step with their turns keep it from everybody else *)
          fun ask n =
            case Promise.awaitUntil (p, Time.zeroTime) of
              NONE => (times (n mod 4 + 1, Fiber.yield); ask (n + 1))
            | SOME x => if x = k then ignore (Atomic.fetchAdd (right, 1)) else ()
          val over = fibers (2, fn i => ask (2 * i))
        in
          times (k mod 3 + 1, Fiber.yield);
          if tried (fn () => Promise.fulfil (p, k)) then () else can ("it can be given a value still", fn () => Promise.fulfil (p, k));
          Expect.that ("who asks has it", over ())
        end
    in
      List.app one (range (0, 20));
      unmasked ();
      int ("each the value", 40, fn () => Atomic.get right);
      Expect.raises ("a wait", fn Fail _ => true | _ => false, fn () => called (fn () => Promise.await (Promise.new () : int Promise.promise)))
    end

  fun mutexes (protect : (unit -> unit) -> unit) () =
    let
      val stop = Atomic.new false and count = ref 0 and others = Atomic.new 0 and inside = ref 0 and worst = ref 0
      fun add rest () =
        let val n = !count in inside := !inside + 1; worst := Int.max (!worst, !inside); rest (); count := n + 1; inside := !inside - 1 end
      val over = busy (stop, fn () => (protect (add Fiber.yield); ignore (Atomic.fetchAdd (others, 1))))
      val done = often (rounds, fn () => protect (add ignore))
    in
      Atomic.set (stop, true);
      Expect.that ("the others end", over ());
      unmasked ();
      int ("one at a time", 1, fn () => !worst);
      int ("what succeeded was done", Atomic.get others + done, fn () => !count)
    end
  val mutex = mutexes (let val m = Mutex.new () in fn f => Mutex.protect (m, f) end)
  val thread = mutexes (let val m = Thread.Mutex.mutex () in fn f => (Thread.Mutex.lock m; f (); Thread.Mutex.unlock m) end)

  (* A mutex that was locked before the call, and that others want, is held after
     a wait there: nobody else has had it meanwhile, nor has it before it is
     let go. *)
  fun condition () =
    let
      val m = Mutex.new () and c = Condition.new () and stop = Atomic.new false and entered = ref 0 and between = ref 0 and went = ref 0
      val over = busy (stop, fn () => Mutex.protect (m, fn () => (entered := !entered + 1; Fiber.yield ())))
      fun one () =
        let
          val () = Mutex.lock m
          val before' = !entered
          (* they come to want it, or not *)
          val () = times (!went mod 4, Fiber.yield)
          val waited = tried (fn () => Condition.wait (c, m))
        in
          went := !went + 1;
          times (5, Fiber.yield);
          if waited orelse !entered <> before' then between := !between + 1 else ();
          Mutex.unlock m;
          Fiber.yield ()
        end
      val ended = fibers (1, fn _ => times (rounds, one))
    in
      Expect.that ("the mutex can be used still", ended ());
      Atomic.set (stop, true);
      Expect.that ("the others end", over ());
      unmasked ();
      int ("nobody came between", 0, fn () => !between)
    end
  (* nor has one that only tries, of whom who has the mutex knows nothing *)
  fun tries () =
    let
      val m = Mutex.new () and c = Condition.new () and stop = Atomic.new false and had = Atomic.new 0
      fun go () =
        if Atomic.get stop then ()
        else (if Mutex.tryLock m then (ignore (Atomic.fetchAdd (had, 1)); Mutex.unlock m) else (); Fiber.yield (); go ())
      val over = fibers (2, fn _ => go ())
      val () = Mutex.lock m
      val before' = Atomic.get had
      val waited = often (rounds, fn () => Condition.wait (c, m))
    in
      int ("no wait there comes to an end", 0, fn () => waited);
      int ("nobody had the mutex meanwhile", before', fn () => Atomic.get had);
      Mutex.unlock m;
      Atomic.set (stop, true);
      Expect.that ("the others end", over ());
      unmasked ()
    end

  (* who waits is woken there or by whoever called *)
  fun signal () =
    let
      val m = Mutex.new () and c = Condition.new () and items = ref 0 and used = ref 0
      fun look () = if !items > 0 then (items := !items - 1; used := !used + 1) else (Condition.wait (c, m); look ())
      val over = fibers (2, fn _ => times (rounds div 2, fn () => Mutex.protect (m, look)))
      fun one () =
        (Mutex.protect (m, fn () => items := !items + 1);
         if tried (fn () => Condition.signal c) then () else Condition.signal c;
         Fiber.yield ())
      val made = fibers (1, fn _ => times (rounds, one))
    in
      Expect.that ("all were made", made ());
      Expect.that ("the others end", over ());
      unmasked ();
      int ("each was used", rounds, fn () => !used)
    end

  (* what a scope begins there is told to end once the call is over, and the
     scope takes no more *)
  val began = ref 0 and ended = Atomic.new 0
  fun begin s =
    (began := !began + 1;
     Scope.fork (s, fn () => Fiber.park (Fiber.wait ()) handle e => (ignore (Atomic.fetchAdd (ended, 1)); raise e)))
  fun allEnd () = Expect.that ("they end", within (fn () => Atomic.get ended = !began))
  fun scope () =
    let val kept = ref NONE
    in
      Expect.raises ("the fibers are not waited for", fn Fail _ => true | _ => false,
                     fn () => called (fn () => Scope.run (fn s => (kept := SOME s; begin s; begin s))));
      allEnd ();
      Expect.raises ("what the body raised", fn Empty => true | _ => false, fn () => called (fn () => Scope.run (fn s => (begin s; raise Empty))));
      allEnd ();
      unmasked ();
      Expect.raises ("it is over", fn Fail _ => true | _ => false, fn () => Scope.fork (valOf (!kept), fn () => ()));
      int ("a scope of no fibers", 1, fn () => called (fn () => Scope.run (fn _ => 1)))
    end

  (* the second half is done later, or by another worker meanwhile, and an
     exception of the first is what is raised *)
  val halves = Atomic.new 0
  fun half () = ignore (Atomic.fetchAdd (halves, 1))
  fun allDone n = (Expect.that ("the second halves are done", within (fn () => Atomic.get halves = n)); Atomic.set (halves, 0))
  fun task () =
    (Expect.that ("par", not (tried (fn () => ignore (Task.par (ignore, half)))) orelse Fiber.workers () > 1);
     Expect.raises ("the first half's", fn Empty => true | _ => false, fn () => called (fn () => Task.par (fn () => raise Empty, half)));
     allDone 2;
     unmasked ())

  fun stm () =
    let
      val a = Stm.new 0 and b = Stm.new 0 and stop = Atomic.new false and others = Atomic.new 0
      fun add () = Stm.atomically (fn t => (Stm.write (t, a, Stm.read (t, a) + 1); Stm.write (t, b, Stm.read (t, b) + 1)))
      val over = busy (stop, fn () => (add (); ignore (Atomic.fetchAdd (others, 1))))
      val done = often (rounds, add)
      fun now v = Stm.atomically (fn t => Stm.read (t, v))
    in
      Atomic.set (stop, true);
      Expect.that ("the others end", over ());
      unmasked ();
      int ("what succeeded was done", Atomic.get others + done, fn () => now a);
      int ("and all of it", Atomic.get others + done, fn () => now b)
    end

  (* an actor can always be sent something *)
  fun actor () =
    let
      val sum = ref 0
      val a = Actor.spawn (fn self => let fun go () = case Actor.receive self of 0 => () | n => (sum := !sum + n; go ()) in go () end)
      val stop = Atomic.new false and others = Atomic.new 0
      val over = busy (stop, fn () => (Actor.send (a, 1); ignore (Atomic.fetchAdd (others, 1))))
      val done = often (rounds, fn () => Actor.send (a, 1))
    in
      int ("each time", rounds, fn () => done);
      Atomic.set (stop, true);
      Expect.that ("the others end", over ());
      Expect.that ("all were received", within (fn () => !sum = Atomic.get others + rounds));
      unmasked ()
    end

  (* a thread has all of what it sets or nothing *)
  fun attributes () =
    let
      val hears = Thread.Thread.EnableBroadcastInterrupt and stop = Atomic.new false and has = ref false and wrong = ref 0
      fun set b = Thread.Thread.setAttributes [hears b]
      val over = busy (stop, fn () => (set true; set false))
      fun one () =
        (if tried (fn () => set (not (!has))) then has := not (!has) else ();
         if List.exists (fn a => a = hears (!has)) (Thread.Thread.getAttributes ()) then () else wrong := !wrong + 1)
    in
      times (rounds, fn () => (one (); Fiber.yield ()));
      Atomic.set (stop, true);
      Expect.that ("the others end", over ());
      unmasked ();
      int ("what succeeded was set, and nothing else", 0, fn () => !wrong)
    end

  (* An interrupt of the program's user that comes there is raised, and not the
     Fail of the wait that follows it. The last test, since the program catches
     it from then on. *)
  fun caught () =
    let
      val _ = Runtime.catchInterrupt ()
      val me = Fiber.self ()
      fun interrupted (what, f) = Expect.raises (what, fn SML90.Interrupt => true | _ => false, fn () => called f)
    in
      (* once the body is over, and the mask is off again *)
      interrupted ("in a scope", fn () => Scope.run (fn s => (begin s; ignore (Runtime.maskInterrupt true); Fiber.interrupt me)));
      allEnd ();
      interrupted ("in par", fn () => Task.par (fn () => (Fiber.interrupt me; within (fn () => false)), half));
      allDone 1;
      unmasked ()
    end

  val tests =
    (if RuneForeign.available () then fn t => t else Test.pending "no foreign functions") (Test.describe "called"
      [Test.it "lock" lock, Test.it "soon" soon, Test.it "never" never, Test.it "channel" channel, Test.it "given" given, Test.it "mailbox" mailbox, Test.it "buffer" buffer, Test.it "event" event,
       Test.it "promise" promise, Test.it "mutex" mutex, Test.it "condition" condition, Test.it "tries" tries, Test.it "signal" signal, Test.it "mvar" mvar,
       Test.it "scope" scope, Test.it "task" task, Test.it "stm" stm, Test.it "actor" actor, Test.it "thread" thread, Test.it "attributes" attributes,
       Test.it "caught" caught])
end

structure CalledMain = Main (struct val name = "concurrent/sync/called" val tests = CalledTest.tests end)
val () = CalledMain.main ()
