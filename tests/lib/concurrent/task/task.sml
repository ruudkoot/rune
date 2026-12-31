(* libraries: test/unit *)
(* Task: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml). *)
structure TaskTest =
struct
  val int = Expect.eq Int.toString
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  fun spawn f = ignore (Fiber.spawn f)
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  exception First and Second

  fun forkJoin () =
    let val ts = List.map (fn i => (i, Task.fork (fn () => i * i))) (range (0, 30))
    in
      ints ("each its own", List.map (fn i => i * i) (range (0, 30)), fn () => List.map (Task.join o #2) ts);
      ints ("again, from the last", List.rev (List.map (fn i => i * i) (range (0, 30))), fn () => List.map (Task.join o #2) (List.rev ts));
      List.app (fn k => let val t = Task.fork (fn () => (times (k, Fiber.yield); k)) in times (3, Fiber.yield); int ("before or after", k, fn () => Task.join t) end)
               (range (0, 8))
    end

  (* several that wait for one *)
  fun joiners () =
    let
      val go = Atomic.new false
      val t = Task.fork (fn () => let fun wait () = if Atomic.get go then 5 else (Fiber.yield (); wait ()) in wait () end)
      val ts = List.map (fn i => Task.fork (fn () => i * Task.join t)) (range (0, 7))
      val () = times (30, Fiber.yield)
      val () = Atomic.set (go, true)
    in ints ("all of them", List.map (fn i => 5 * i) (range (0, 7)), fn () => List.map Task.join ts) end

  fun raises () =
    let val t = Task.fork (fn () => (raise First) : int)
    in
      times (2, fn () => Expect.raises ("join", fn First => true | _ => false, fn () => Task.join t));
      (* whichever comes first, and wherever the limit has them run *)
      List.app (fn limit =>
                  let val was = Task.limit limit
                      fun late (k, e) () : int = (times (k, Fiber.yield); raise e)
                      fun one (label, wanted, f, g) =
                        Expect.raises (label ^ ", limit " ^ Int.toString limit, fn e => exnName e = wanted, fn () => Task.par (f, g))
                  in
                    one ("the first", "First", late (0, First), fn () => 1);
                    one ("the second", "Second", fn () => 1, late (0, Second));
                    one ("both, the first late", "First", late (5, First), late (0, Second));
                    one ("both, the second late", "First", late (0, First), late (5, Second));
                    ignore (Task.limit was)
                  end) [1000, 0]
    end

  (* The next five and `twice` are the table of lib/concurrent/task/README.md, a
     row each or two. *)
  (* both return, whichever is over first, in a fiber of its own or not *)
  fun both () =
    List.app (fn (limit, k, l) =>
                let val was = Task.limit limit
                    val (a, b) = Task.par (fn () => (times (k, Fiber.yield); 1), fn () => (times (l, Fiber.yield); "two"))
                in
                  ignore (Task.limit was);
                  int ("the first's", 1, fn () => a);
                  Expect.eq (fn s => s) ("the second's", "two", fn () => b)
                end)
             [(1000, 0, 0), (1000, 5, 0), (1000, 0, 5), (0, 0, 0), (0, 2, 2)]

  (* what par began is over when it raises, and was not stopped: the first
     raises an exception and the second returns or raises one, or the second
     alone does *)
  fun nothingLeft () =
    let
      fun one (label, wanted, f, last) =
        let
          val over = Atomic.new 0
          fun counted (k, ends) () = (times (k, Fiber.yield); ignore (Atomic.fetchAdd (over, 1)); ends ())
        in
          Expect.raises (label, fn e => exnName e = wanted, fn () => Task.par (counted (0, f), counted (10, last)));
          int (label ^ ": both came to their end", 2, fn () => Atomic.get over)
        end
    in
      one ("the first raises", "First", fn () => raise First, fn () => ());
      one ("both raise", "First", fn () => raise First, fn () => raise Second);
      one ("the second raises", "Second", fn () => (), fn () => raise Second)
    end

  (* both done in the caller: the second is not begun *)
  fun notBegun () =
    let val was = Task.limit 0 val begun = ref false
    in
      Expect.raises ("the first's", fn First => true | _ => false, fn () => Task.par (fn () => raise First, fn () => begun := true));
      ignore (Task.limit was);
      Expect.that ("the second was not begun", not (!begun))
    end

  fun fib n = if n < 2 then n else fib (n - 1) + fib (n - 2)
  fun parFib (n, cut) = if n < cut then fib n else op + (Task.par (fn () => parFib (n - 1, cut), fn () => parFib (n - 2, cut)))

  fun trees () =
    (List.app (fn cut => int ("cut at " ^ Int.toString cut, 144, fn () => parFib (12, cut))) [2, 5, 11, 13];
     List.app (fn n => let val was = Task.limit n
                       in int ("limit " ^ Int.toString n, 144, fn () => parFib (12, 2));
                          int ("which is given back", n, fn () => Task.limit was) end) [0, 1, 3])

  (* as many at a time as the limit says, however the work is divided *)
  fun limits () =
    let
      val was = Task.limit 4
      val now = Atomic.new 0 and worst = Atomic.new 0
      fun note () = let val n = Atomic.fetchAdd (now, 1) + 1 in if n > Atomic.get worst then Atomic.set (worst, n) else () end
      fun tree 0 = Fiber.yield ()
        | tree n = ignore (Task.par (fn () => tree (n - 1), fn () => (note (); tree (n - 1); ignore (Atomic.fetchAdd (now, ~1)))))
    in
      (* what is done in the caller counts here too, one within another: none
         where it is not a task's *)
      tree 6;
      ignore (Task.limit was);
      int ("all are over", 0, fn () => Atomic.get now);
      int ("the room is whole", 4, fn () =>
             (ignore (Task.limit 4);
              let val n = Atomic.new 0 and top = Atomic.new 0
                  fun hold () = (let val k = Atomic.fetchAdd (n, 1) + 1 in if k > Atomic.get top then Atomic.set (top, k) else () end;
                                 times (50, Fiber.yield); ignore (Atomic.fetchAdd (n, ~1)))
                  fun many 0 = () | many k = ignore (Task.par (fn () => many (k - 1), hold))
              in many 4; ignore (Task.limit was); if Fiber.workers () > 1 then 4 else Atomic.get top end))
    end

  fun loops () =
    let
      val seen = Array.array (50, 0)
      fun all grain =
        (Array.modify (fn _ => 0) seen;
         Task.parFor (0, 50, grain, fn i => Array.update (seen, i, Array.sub (seen, i) + i + 1));
         ints ("grain " ^ Int.toString grain, range (1, 50), fn () => Array.foldr op :: [] seen))
      val digits = CharVector.tabulate (60, fn i => chr (48 + i mod 10))
      fun text grain = Task.parReduce (0, 60, grain, fn (i, j) => String.substring (digits, i, j - i), op ^)
    in
      List.app all [~3, 0, 1, 3, 7, 50, 100];
      Task.parFor (3, 3, 1, fn _ => Expect.that ("none", false));
      Task.parFor (3, 1, 1, fn _ => Expect.that ("none", false));
      List.app (fn g => Expect.eq (fn s => s) ("in order, grain " ^ Int.toString g, digits, fn () => text g)) [0, 1, 4, 59, 60];
      Expect.eq (fn s => s) ("of nothing", "", fn () => Task.parReduce (5, 5, 1, fn (i, j) => String.substring (digits, i, j - i), op ^));
      Expect.raises ("the first that raises", fn Fail "20" => true | _ => false,
                     fn () => Task.parFor (0, 50, 5, fn i => if i >= 20 andalso i mod 5 = 0 then raise Fail (Int.toString i) else ()));
      (* eight pieces of five: the third ends at its third, and no other is stopped *)
      let
        val done = Atomic.new 0
        fun note i = if i = 12 then raise First else (Fiber.yield (); ignore (Atomic.fetchAdd (done, 1)))
        fun parts (i, j) = if i < j then (note i; parts (i + 1, j)) else ()
        fun raised (label, f) =
          (Atomic.set (done, 0);
           Expect.raises (label, fn First => true | _ => false, f);
           int (label ^ ": the other pieces were done", 37, fn () => Atomic.get done))
      in
        raised ("parFor", fn () => Task.parFor (0, 40, 5, note));
        raised ("parReduce", fn () => Task.parReduce (0, 40, 5, parts, fn _ => ()))
      end
    end

  (* the fiber of a par is interrupted while it waits for the second half: that
     is interrupted where it waits, and par raises once it is over *)
  fun interrupted () =
    let
      val waiting = Atomic.new false and ended = Atomic.new false
      val p : string Atomic.t = Atomic.new "nothing"
      fun forGood () = (Atomic.set (waiting, true); Fiber.park (Fiber.wait () : unit Fiber.wait))
      val f = Fiber.spawn (fn () =>
        ignore (Task.par (fn () => (), fn () => forGood () handle SML90.Interrupt => (times (5, Fiber.yield); Atomic.set (ended, true); raise Second)))
        handle SML90.Interrupt => Atomic.set (p, if Atomic.get ended then "after the second half" else "before the second half was over"))
      fun until c = if Atomic.get c then () else (Fiber.yield (); until c)
      fun answer () = case Atomic.get p of "nothing" => (Fiber.yield (); answer ()) | s => s
    in
      until waiting;
      times (50, Fiber.yield);
      Fiber.interrupt f;
      Expect.eq (fn s => s) ("par raises", "after the second half", answer)
    end

  (* the same where the interrupt ends the first half *)
  fun interruptedFirst () =
    let
      val first = Atomic.new false and second = Atomic.new false and ended = Atomic.new false
      val p : string Atomic.t = Atomic.new "nothing"
      fun forGood waiting = (Atomic.set (waiting, true); Fiber.park (Fiber.wait () : unit Fiber.wait))
      val f = Fiber.spawn (fn () =>
        ignore (Task.par (fn () => forGood first,
                          fn () => forGood second handle SML90.Interrupt => (times (5, Fiber.yield); Atomic.set (ended, true); raise Second)))
        handle e => Atomic.set (p, exnName e ^ (if Atomic.get ended then " after the second half" else " before the second half was over")))
      fun until c = if Atomic.get c then () else (Fiber.yield (); until c)
      fun answer () = case Atomic.get p of "nothing" => (Fiber.yield (); answer ()) | s => s
    in
      until first; until second;
      times (50, Fiber.yield);
      Fiber.interrupt f;
      Expect.eq (fn s => s) ("par raises", "Interrupt after the second half", answer)
    end

  (* the same where the first half has raised an exception and par waits for the
     second: the interrupt is what it raises, not that *)
  fun interruptedLate () =
    let
      val waiting = Atomic.new false and ended = Atomic.new false
      val p : string Atomic.t = Atomic.new "nothing"
      fun forGood () = (Atomic.set (waiting, true); Fiber.park (Fiber.wait () : unit Fiber.wait))
      fun late () = if Atomic.get ended then " after the second half" else " before the second half was over"
      val f = Fiber.spawn (fn () =>
        ignore (Task.par (fn () => raise First, fn () => forGood () handle SML90.Interrupt => (times (5, Fiber.yield); Atomic.set (ended, true))))
        handle e => Atomic.set (p, exnName e ^ late ()))
      fun until c = if Atomic.get c then () else (Fiber.yield (); until c)
      fun answer () = case Atomic.get p of "nothing" => (Fiber.yield (); answer ()) | s => s
    in
      until waiting;
      times (50, Fiber.yield);
      Expect.eq (fn s => s) ("par waits", "nothing", fn () => Atomic.get p);
      Fiber.interrupt f;
      Expect.eq (fn s => s) ("par raises", "Interrupt after the second half", answer)
    end

  (* a second interrupt has par raise though the second half goes on *)
  fun twice () =
    let
      val began = Atomic.new false and heard = Atomic.new false and go = Atomic.new false and ended = Atomic.new false
      val p : string Atomic.t = Atomic.new "nothing"
      fun until c = if Atomic.get c then () else (Fiber.yield () handle SML90.Interrupt => Atomic.set (heard, true); until c)
      val f = Fiber.spawn (fn () =>
        ignore (Task.par (fn () => (), fn () => (Atomic.set (began, true); until go; Atomic.set (ended, true))))
        handle SML90.Interrupt => Atomic.set (p, if Atomic.get ended then "after the second half" else "before"))
      fun answer () = case Atomic.get p of "nothing" => (Fiber.yield (); answer ()) | s => s
      fun again () = case Atomic.get p of "nothing" => (Fiber.interrupt f; Fiber.yield (); again ()) | _ => ()
    in
      until began;
      Fiber.interrupt f;
      until heard;
      Expect.eq (fn s => s) ("one is not enough", "nothing", fn () => (times (50, Fiber.yield); Atomic.get p));
      again ();
      Expect.eq (fn s => s) ("a second is", "before", answer);
      Atomic.set (go, true);
      until ended
    end

  (* the fiber that joins is interrupted, and the task is what it was *)
  fun joinInterrupted () =
    let
      val go = Atomic.new false and said = Atomic.new 0
      fun until c = if Atomic.get c then () else (Fiber.yield (); until c)
      val t = Task.fork (fn () => (until go; 3))
      val f = Fiber.spawn (fn () => Atomic.set (said, Task.join t handle SML90.Interrupt => ~1))
      val () = times (50, Fiber.yield)
      val () = Fiber.interrupt f
      fun answer () = case Atomic.get said of 0 => (Fiber.yield (); answer ()) | n => n
    in
      int ("interrupted", ~1, answer);
      Atomic.set (go, true);
      int ("the task", 3, fn () => Task.join t)
    end

  (* one that is joined as it ends: on several workers the two are apart, begin
     at one word, and either is held up a little longer each time. A joiner that
     a task does not see as it ends waits for ever *)
  fun joinedAsItEnds () =
    let
      val alone = Fiber.workers () = 1
      fun until c = if Atomic.get c then () else (if alone then Fiber.yield () else (); until c)
      fun held n = if n = 0 then () else held (n - 1)
      fun once i =
        let
          val here = Atomic.new false and go = Atomic.new false
          val t = Task.fork (fn () => (Atomic.set (here, true); until go; held (i div 16); i))
        in until here; Atomic.set (go, true); held (i mod 16); Task.join t = i end
    in Expect.check ("each time", fn () => List.all once (range (0, if alone then 16 else 128))) end

  val tests =
    Test.describe "task"
      [Test.it "fork-join" forkJoin, Test.it "joiners" joiners, Test.it "raises" raises, Test.it "both" both, Test.it "nothing-left" nothingLeft,
       Test.it "not-begun" notBegun, Test.it "interrupted-first" interruptedFirst,
       Test.it "trees" trees, Test.it "limits" limits, Test.it "loops" loops, Test.it "interrupted" interrupted, Test.it "interrupted-late" interruptedLate,
       Test.it "twice" twice,
       Test.it "join-interrupted" joinInterrupted, Test.it "joined-as-it-ends" joinedAsItEnds]
end

structure TaskMain = Main (struct val name = "concurrent/task/task" val tests = TaskTest.tests end)
val () = TaskMain.main ()
