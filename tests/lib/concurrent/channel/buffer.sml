(* libraries: concurrent/lock test/unit *)
(* Buffer: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml). *)
structure BufferTest =
struct
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  val truths = Expect.eq (fn l => String.concatWith " " (List.map Bool.toString l))
  fun spawn f = ignore (Fiber.spawn f)
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun receives (b, n) = List.tabulate (n, fn _ => Buffer.receive b)
  fun sort l =
    let fun put (x : int, []) = [x] | put (x, y :: r) = if x <= y then x :: y :: r else y :: put (x, r)
    in List.foldl put [] l end

  (* alone: what fits goes in without a wait, and comes out in order, however
     often the circle is gone round *)
  fun alone () =
    List.app (fn n =>
                let val b = Buffer.new n
                in
                  List.app (fn k =>
                              (List.app (fn i => Buffer.send (b, i)) (range (k, n));
                               ints ("room for " ^ Int.toString n, range (k, n), fn () => receives (b, n));
                               Buffer.send (b, k);
                               ints ("one of them", [k], fn () => receives (b, 1))))
                           (range (0, 2 * n + 1))
                end) [1, 2, 3, 7]

  fun tries () =
    let val b = Buffer.new 2
    in
      Expect.that ("empty", Buffer.tryReceive b = NONE);
      truths ("two fit", [true, true, false], fn () => List.map (fn i => Buffer.trySend (b, i)) [1, 2, 3]);
      Expect.that ("the first", Buffer.tryReceive b = SOME 1);
      truths ("one fits again", [true, false], fn () => List.map (fn i => Buffer.trySend (b, i)) [4, 5]);
      ints ("the others", [2, 4], fn () => receives (b, 2));
      Expect.that ("and no more", Buffer.tryReceive b = NONE)
    end

  fun sizes () =
    (List.app (fn n => Expect.raises ("no room: " ^ Int.toString n, fn Size => true | _ => false, fn () => Buffer.new n : int Buffer.buffer))
              [0, ~1];
     Expect.raises ("too much", fn Size => true | _ => false, fn () => Buffer.new (Array.maxLen + 1) : int Buffer.buffer))

  (* each value once and one sender's in their order, at several sizes *)
  fun many () =
    List.app (fn n =>
                let
                  val b = Buffer.new n and got = Channel.new ()
                  val senders = 4 and each = 15 and receivers = 3
                  val () = List.app (fn s => spawn (fn () => List.app (fn i => Buffer.send (b, s * each + i)) (range (0, each)))) (range (0, senders))
                  val () = times (receivers, fn () => spawn (fn () => Channel.send (got, receives (b, senders * each div receivers))))
                  val parts = List.tabulate (receivers, fn _ => Channel.receive got)
                in
                  ints ("each value once", range (0, senders * each), fn () => sort (List.concat parts));
                  List.app (fn part =>
                              List.app (fn s =>
                                          let val mine = List.filter (fn i => i div each = s) part
                                          in ints ("one sender's in their order", sort mine, fn () => mine) end)
                                       (range (0, senders))) parts;
                  Expect.that ("nothing left", Buffer.tryReceive b = NONE)
                end) [1, 2, 5, 100]

  (* never more in it than there is room for: who sends counts before, who
     receives after, so that the difference is no less than what is in it and
     no more than that and one a fiber *)
  fun bounded () =
    let
      val b = Buffer.new 3 and sent = Atomic.new 0 and worst = ref 0
      val () = spawn (fn () => List.app (fn i => (Buffer.send (b, i); ignore (Atomic.fetchAdd (sent, 1)))) (range (0, 60)))
      fun take k = if k = 60 then () else
        (times (3, Fiber.yield); worst := Int.max (!worst, Atomic.get sent - k); ignore (Buffer.receive b); take (k + 1))
    in take 0; Expect.that ("at most three ahead, " ^ Int.toString (!worst), !worst <= 3) end

  (* one that waits to send is let in as a value goes, before whoever comes
     later. Where one fiber runs at a time, who has said that it is there is in
     line once it has had so many turns; with several workers nothing says so *)
  fun letIn () =
    if Fiber.workers () > 1 then ()
    else
    let val b = Buffer.new 1 and ready = Channel.new ()
    in
      Buffer.send (b, 0);
      spawn (fn () => (Channel.send (ready, ()); Buffer.send (b, 1)));
      Channel.receive ready;
      times (100, Fiber.yield);
      ints ("the first", [0], fn () => receives (b, 1));
      Expect.that ("its place is taken", not (Buffer.trySend (b, 2)));
      ints ("by who waited", [1], fn () => receives (b, 1))
    end

  fun interrupted () =
    let
      val b = Buffer.new 1 and ready = Channel.new () and told = Channel.new ()
      fun victim act =
        let val f = Fiber.spawn (fn () => (Channel.send (ready, ()); (act (); Channel.send (told, "went on"))
                                                                     handle SML90.Interrupt => Channel.send (told, "interrupted")))
        in Channel.receive ready; f end
      val text = Expect.eq (fn s => s)
      val r = victim (fn () => ignore (Buffer.receive b))
      val () = Fiber.interrupt r
      val () = text ("one that receives", "interrupted", fn () => Channel.receive told)
      val () = Buffer.send (b, 1)
      val s = victim (fn () => Buffer.send (b, 2))
      val () = Fiber.interrupt s
      val () = text ("one that sends", "interrupted", fn () => Channel.receive told)
      val () = ints ("the value is there", [1], fn () => receives (b, 1))
    in Expect.that ("and the other never was", Buffer.tryReceive b = NONE) end

  (* The array is made as the first value is sent, and the heap may have no room
     for it, as under the limit that the runner gives (`--heap-limit`) while
     another array is there. Nothing is held then: the buffer is as it was, and
     takes the value once there is room. *)
  fun large () =
    let
      val n = 500000
      val b = Buffer.new n and other = ref (Array.array (n, 0)) and seen = Atomic.new false
      val sent = (Buffer.send (b, 1); true) handle Size => false
      val () = Expect.that ("the mask is as it was", not (Runtime.maskInterrupt false))
      val () = spawn (fn () => (ignore (Buffer.tryReceive b); Atomic.set (seen, true)))
      (* a turn for the others: of several workers, whose turns a yield does not
         count, some time *)
      fun turn () = if Fiber.workers () = 1 then Fiber.yield () else OS.Process.sleep (Time.fromMilliseconds 1)
      fun within k = Atomic.get seen orelse k > 0 andalso (turn (); within (k - 1))
    in
      if not (within 100000) then Expect.that ("others can use it", false)
      else
        (Expect.that ("the second as the first", sent = (Buffer.trySend (b, 2) handle Size => false));
         Expect.that ("the other array was there", Array.length (!other) = n);
         other := Array.fromList [];
         Buffer.send (b, 3);
         ints ("there is room", if sent then [2, 3] else [3], fn () => receives (b, if sent then 2 else 1)))
    end

  val tests =
    Test.describe "buffer"
      [Test.it "alone" alone, Test.it "tries" tries, Test.it "sizes" sizes, Test.it "many" many, Test.it "bounded" bounded,
       Test.it "let-in" letIn, Test.it "interrupted" interrupted, Test.it "large" large]
end

structure BufferMain = Main (struct val name = "concurrent/channel/buffer" val tests = BufferTest.tests end)
val () = BufferMain.main ()
