(* libraries: test/unit *)
(* Mutex: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml). *)
structure MutexTest =
struct
  val int = Expect.eq Int.toString
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun until f = if f () then () else (Fiber.yield (); until f)
  (* n fibers that do f i, and all of them over *)
  fun fibers (n, f) =
    let
      val over = Atomic.new 0
      val fs = List.map (fn i => Fiber.spawn (fn () => (f i; ignore (Atomic.fetchAdd (over, 1))))) (range (0, n))
    in (fs, fn () => until (fn () => Atomic.get over = n)) end
  fun isFree (label, m) = Expect.that (label, Mutex.tryLock m andalso (Mutex.unlock m; true))

  fun alone () =
    let val m = Mutex.new ()
    in
      isFree ("a new one", m);
      Mutex.lock m;
      Expect.that ("held", not (Mutex.tryLock m));
      Mutex.unlock m;
      int ("a value", 3, fn () => Mutex.protect (m, fn () => (Expect.that ("held inside", not (Mutex.tryLock m)); 3)));
      isFree ("free after it", m);
      Expect.raises ("an exception", fn Empty => true | _ => false, fn () => Mutex.protect (m, fn () => hd [] : int));
      isFree ("free after that", m);
      Expect.raises ("unlock of a free one", fn Fail _ => true | _ => false, fn () => Mutex.unlock m);
      isFree ("still free", m)
    end

  (* one at a time, though each loses its turn inside *)
  fun exclusive () =
    let
      val m = Mutex.new () and total = ref 0 and inside = Atomic.new 0 and worst = Atomic.new 0
      fun add () =
        let val n = Atomic.fetchAdd (inside, 1) + 1 and x = !total
        in
          if n > Atomic.get worst then Atomic.set (worst, n) else ();
          Fiber.yield ();
          total := x + 1;
          ignore (Atomic.fetchAdd (inside, ~1))
        end
      val (_, over) = fibers (6, fn i => times (15, fn () =>
        if i mod 2 = 0 then Mutex.protect (m, add) else (Mutex.lock m; add (); Mutex.unlock m)))
    in
      over ();
      int ("all of them", 90, fn () => !total);
      int ("one inside at a time", 1, fn () => Atomic.get worst);
      isFree ("free at the end", m)
    end

  (* the same without a yield inside: turns end where the runtime ends them *)
  fun short () =
    let
      val m = Mutex.new () and total = ref 0
      val (_, over) = fibers (4, fn _ => times (50, fn () => Mutex.protect (m, fn () => total := !total + 1)))
    in over (); int ("all of them", 200, fn () => !total); isFree ("free at the end", m) end

  (* where one fiber runs at a time, one that has had so many turns is in line;
     with several workers nothing says so *)
  fun settle () = times (100, Fiber.yield)
  fun inOrder () =
    if Fiber.workers () > 1 then ()
    else
      let
        val m = Mutex.new () and got = ref []
        val () = Mutex.lock m
        val ends = List.map (fn i =>
                     let val (_, over) = fibers (1, fn _ => (Mutex.lock m; got := i :: !got; times (3, Fiber.yield); Mutex.unlock m))
                     in settle (); over end) (range (0, 6))
      in
        Mutex.unlock m;
        (* it is the first's that waited, whether that has run or not *)
        Expect.that ("handed over, and not free", not (Mutex.tryLock m));
        List.app (fn over => over ()) ends;
        ints ("in the order they came", range (0, 6), fn () => List.rev (!got));
        isFree ("free at the end", m)
      end

  (* one that waits is interrupted: it does not have the mutex, and it is not
     given it *)
  fun interrupted () =
    let
      val m = Mutex.new () and said = Atomic.new 0 and later = Atomic.new false
      val () = Mutex.lock m
      val (fs, over) = fibers (1, fn _ =>
        Mutex.protect (m, fn () => Atomic.set (said, 1)) handle SML90.Interrupt => Atomic.set (said, 2))
      val (_, others) = fibers (3, fn _ => Mutex.protect (m, fn () => Atomic.set (later, true)))
    in
      settle ();
      List.app Fiber.interrupt fs;
      over ();
      int ("interrupted", 2, fn () => Atomic.get said);
      Expect.that ("nobody else had it", not (Atomic.get later));
      Mutex.unlock m;
      others ();
      isFree ("free at the end", m)
    end

  (* many that come and are interrupted, wherever they are *)
  fun manyInterrupted () =
    let
      val m = Mutex.new () and total = ref 0 and told = Atomic.new 0
      fun add () = (let val x = !total in Fiber.yield () handle SML90.Interrupt => (); total := x + 1 end; ignore (Atomic.fetchAdd (told, 1)))
      val (fs, over) = fibers (5, fn i => times (12, fn () =>
        (if i mod 2 = 0 then Mutex.protect (m, add) else (Mutex.lock m; add (); Mutex.unlock m)) handle SML90.Interrupt => ()))
    in
      times (15, fn () => (List.app Fiber.interrupt fs; times (7, Fiber.yield)));
      over ();
      int ("as many as said so", Atomic.get told, fn () => !total);
      isFree ("free at the end", m)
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

  (* a mutex that is unlocked just as a fiber gets in line for it *)
  fun justThen () =
    let val m = Mutex.new () and n = ref 0
    in
      steps (150, fn _ => Mutex.lock m, fn _ => (Mutex.lock m; n := !n + 1; Mutex.unlock m), fn _ => Mutex.unlock m);
      int ("each time", 150, fn () => !n)
    end

  val tests =
    Test.describe "mutex"
      [Test.it "alone" alone, Test.it "exclusive" exclusive, Test.it "short" short, Test.it "in-order" inOrder,
       Test.it "interrupted" interrupted, Test.it "many-interrupted" manyInterrupted,
       Test.it "just-then" justThen]
end

structure MutexMain = Main (struct val name = "concurrent/sync/mutex" val tests = MutexTest.tests end)
val () = MutexMain.main ()
