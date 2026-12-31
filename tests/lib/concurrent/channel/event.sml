(* libraries: concurrent/lock test/unit *)
(* Event: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml).

   `both-sides` and `in-step` are for the two faults of the first form of
   choice, which looked at its channels one by one and took its wait back where
   somebody had come meanwhile: a choice that offers both sides of a channel met
   itself and went round for good (without preemption, --slice=0), and two
   choices between the same channels in opposite order undid each other for good
   (at most slices from 2 to 44, compiled at -O0). *)
structure EventTest =
struct
  open Event
  val int = Expect.eq Int.toString
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  val text = Expect.eq (fn s => s)
  fun spawn f = ignore (Fiber.spawn f)
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun ms n = Time.fromMilliseconds n
  fun late e = wrap (e, fn () => "late")
  fun value e = wrap (e, fn s => s)
  fun from (l : (unit -> 'a) list) = List.map (fn f => f ()) l

  (* what can happen at once: the first of them *)
  fun now () =
    let val c = Channel.new () and d = Channel.new () and ready = Channel.new ()
    in
      int ("always", 1, fn () => select [always 1, always 2]);
      int ("never", 2, fn () => select [never, always 2]);
      int ("nobody there", 3, fn () => select [receive c, wrap (send (c, 9), fn () => 8), always 3]);
      int ("a choice of choices", 4, fn () => select [choose [], choose [never, choose [always 4]], always 5]);
      int ("functions in their order", 42, fn () => sync (wrap (wrap (always 20, fn n => n + 1), fn n => 2 * n)));
      if Fiber.workers () > 1 then ()
      else   (* where one fiber runs at a time, so many turns bring it in line *)
        (spawn (fn () => (Channel.send (ready, ()); Channel.send (d, 6)));
         Channel.receive ready;
         times (200, Fiber.yield);
         int ("one that somebody waits at", 6, fn () => select [receive c, receive d, always 7]))
    end

  (* a choice with a choice, a send with a choice, a choice with a receive *)
  fun meetings () =
    let
      val c = Channel.new () and d = Channel.new () and n = 20
      fun sum (0, s) = s | sum (k, s) = sum (k - 1, s + select [receive c, receive d])
    in
      spawn (fn () => List.app (fn i => select [send (c, i), send (d, i)]) (range (0, n)));
      int ("choices of either side", n * (n - 1) div 2, fn () => sum (n, 0));
      spawn (fn () => List.app (fn i => Channel.send (if i mod 3 = 0 then c else d, i)) (range (0, n)));
      int ("sends to a choice", n * (n - 1) div 2, fn () => sum (n, 0));
      spawn (fn () => List.app (fn i => select [send (c, i), send (d, i)]) (range (0, n)));
      ints ("choices to receives", range (0, n), fn () => List.tabulate (n, fn i => Channel.receive (if i mod 2 = 0 then c else d)))
    end

  (* several that send, each at a channel of its own, and several that choose
     between all: each value once *)
  fun many () =
    let
      val senders = 6 and each = 10 and choosers = 3
      val cs = List.tabulate (senders, fn _ => Channel.new ())
      val got = Channel.new ()
      val () = List.app (fn (c, s) => spawn (fn () => List.app (fn i => Channel.send (c, s * each + i)) (range (0, each))))
                        (ListPair.zip (cs, range (0, senders)))
      fun turned (l, k) = List.drop (l, k) @ List.take (l, k)
      val () = List.app (fn k =>
                           let val e = choose (List.map receive (turned (cs, k)))
                           in spawn (fn () => Channel.send (got, List.tabulate (senders * each div choosers, fn _ => sync e))) end)
                        (range (0, choosers))
      val all = List.concat (List.tabulate (choosers, fn _ => Channel.receive got))
      val seen = Array.array (senders * each, 0)
      val () = List.app (fn i => Array.update (seen, i, Array.sub (seen, i) + 1)) all
    in Expect.that ("each value once", Array.all (fn n => n = 1) seen) end

  (* what was not chosen has not happened: a choice of two sends gives its
     value to one *)
  fun one () =
    let
      val c = Channel.new () and d = Channel.new () and stop = Channel.new ()
      val taken = Atomic.new 0
      fun taker ch = spawn (fn () =>
        let fun go () = select [wrap (receive ch, fn () => (ignore (Atomic.fetchAdd (taken, 1)); go ())), receive stop] in go () end)
    in
      taker c; taker d;
      times (25, fn () => select [send (c, ()), send (d, ())]);
      times (2, fn () => Channel.send (stop, ()));
      int ("as many taken as sent", 25, fn () => Atomic.get taken)
    end

  fun bothSides () =
    let val c = Channel.new () and got = Atomic.new 0 and back = Channel.new ()
    in
      spawn (fn () => (Atomic.set (got, select [wrap (send (c, 1), fn () => 1), receive c]); Channel.send (back, ())));
      Fiber.yield ();
      Channel.send (c, 7);
      Channel.receive back;
      int ("it has met another", 7, fn () => Atomic.get got);
      spawn (fn () => (Atomic.set (got, select [receive c, wrap (send (c, 5), fn () => 0)]); Channel.send (back, ())));
      Fiber.yield ();
      int ("from either side", 5, fn () => Channel.receive c);
      Channel.receive back;
      int ("and it too", 0, fn () => Atomic.get got);
      int ("one channel twice on one side", 8, fn () => (spawn (fn () => Channel.send (c, 8)); select [receive c, receive c]))
    end

  (* each of the two begins a few steps later than the other, by one more each time *)
  fun inStep () =
    let
      val n = 6
      fun later 0 = () | later k = later (k - 1)
      fun round k =
        let
          val a = Channel.new () and b = Channel.new ()
          fun sum (0, s) = s | sum (k, s) = sum (k - 1, s + select [receive a, receive b])
        in
          spawn (fn () => (later k; times (n, fn () => select [send (b, 1), send (a, 1)])));
          later (20 - k);
          int ("two that choose in opposite order, " ^ Int.toString k, n, fn () => sum (n, 0))
        end
    in List.app round (range (0, 20)) end

  (* a time that comes with nothing else; of a time and a value that are both
     there the one that stands first; a value long before a time *)
  fun clock () =
    let val c = Channel.new () and ready = Channel.new ()
    in
      text ("nothing before the time", "late", fn () => select [value (receive c), late (after (ms 3))]);
      text ("a time alone", "late", fn () => sync (late (after (ms 1))));
      text ("the earlier of two", "1", fn () => select [wrap (after (ms 40000), fn () => "2"), wrap (after (ms 1), fn () => "1")]);
      text ("one that has passed", "late", fn () => sync (late (at Time.zeroTime)));
      text ("it stands first", "late", fn () => select [late (at Time.zeroTime), always "now"]);
      text ("it stands last", "now", fn () => select [always "now", late (at Time.zeroTime)]);
      text ("a length below nothing", "late", fn () => select [late (after (Time.- (Time.zeroTime, ms 5))), always "now"]);
      text ("one past every time", "late", fn () =>
              select [wrap (after (Time.fromMicroseconds (Int.toLarge (valOf Int.maxInt))), fn () => "never"), late (after (ms 1))]);
      spawn (fn () => Channel.send (c, "a value"));
      text ("long before the time", "a value", fn () => select [value (receive c), late (after (ms 60000))]);
      if Fiber.workers () > 1 then ()
      else
        (spawn (fn () => (Channel.send (ready, ()); Channel.send (c, "a value")));
         Channel.receive ready;
         times (200, Fiber.yield);
         text ("a value there and a time passed, the value first", "a value", fn () => select [value (receive c), late (at Time.zeroTime)]))
    end

  (* a choice whose time came is in no line: what is sent after it is for
     whoever comes next *)
  fun gaveUp () =
    let val c = Channel.new ()
    in
      times (5, fn () => text ("no value", "late", fn () => select [value (receive c), late (after (ms 1))]));
      spawn (fn () => Channel.send (c, "a value"));
      text ("the value", "a value", fn () => Channel.receive c)
    end

  (* nor does a channel that nobody comes to keep them all: a loop that listens
     at one for the word to stop *)
  fun bounded () =
    let
      val work = Channel.new () and stop : unit Channel.channel = Channel.new ()
      val n = 1500
      fun live () = (Runtime.collect (); #live (Runtime.stats ()))
      fun go (0, s) = s
        | go (k, s) = go (k - 1, s + select [receive work, wrap (receive stop, fn () => 0)])
      val () = spawn (fn () => times (n + 10, fn () => Channel.send (work, 1)))
      val sum = go (10, 0)
      val before' = live ()
      val sum = go (n, sum)
      val more = live () - before'
    in
      int ("all the work", n + 10, fn () => sum);
      Expect.that ("the word to stop takes " ^ Int.toString more ^ " bytes more", more < 20000)
    end

  fun interrupted () =
    let
      val c = Channel.new () and d = Channel.new () and ready = Channel.new () and told = Channel.new ()
      val f = Fiber.spawn (fn () => (Channel.send (ready, ());
                                     select [wrap (receive c, fn _ => Channel.send (told, "went on")), wrap (send (d, 1), fn () => Channel.send (told, "went on"))]
                                     handle SML90.Interrupt => Channel.send (told, "interrupted")))
    in
      Channel.receive ready;
      Fiber.interrupt f;
      text ("the choice", "interrupted", fn () => Channel.receive told);
      spawn (fn () => Channel.send (c, 2));
      spawn (fn () => Channel.send (d, 3));
      ints ("the values are another's", [2, 3], fn () => from [fn () => Channel.receive c, fn () => Channel.receive d])
    end

  (* what a function of wrap raises is raised by sync, and it may wait *)
  fun functions () =
    let val c = Channel.new ()
    in
      Expect.raises ("raised", fn Fail "wrapped" => true | _ => false, fn () => sync (wrap (always (), fn () => raise Fail "wrapped")));
      spawn (fn () => List.app (fn i => Channel.send (c, i)) [1, 2, 3]);
      ints ("a wait in it", [1, 2, 3], fn () =>
              sync (wrap (receive c, fn x => x :: sync (wrap (receive c, fn y => [y, Channel.receive c])))))
    end

  val tests =
    Test.describe "event"
      [Test.it "now" now, Test.it "meetings" meetings, Test.it "many" many, Test.it "one" one, Test.it "both-sides" bothSides,
       Test.it "in-step" inStep, Test.it "clock" clock, Test.it "gave-up" gaveUp, Test.it "bounded" bounded, Test.it "interrupted" interrupted,
       Test.it "functions" functions]
end

structure EventMain = Main (struct val name = "concurrent/channel/event" val tests = EventTest.tests end)
val () = EventMain.main ()
