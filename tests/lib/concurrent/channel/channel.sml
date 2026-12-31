(* libraries: concurrent/lock test/unit *)
(* Channel: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml). *)
structure ChannelTest =
struct
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  fun spawn f = ignore (Fiber.spawn f)
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun receives (c, n) = List.tabulate (n, fn _ => Channel.receive c)
  fun sort l =
    let fun put (x : int, []) = [x] | put (x, y :: r) = if x <= y then x :: y :: r else y :: put (x, r)
    in List.foldl put [] l end

  fun inOrder () =
    let val c = Channel.new ()
    in
      spawn (fn () => List.app (fn i => Channel.send (c, i)) (range (0, 40)));
      ints ("one sender, one receiver", range (0, 40), fn () => receives (c, 40))
    end

  (* who sends and who receives waits, by turns *)
  fun bothWays () =
    let
      val ask = Channel.new () and answer = Channel.new ()
      fun serve () = (Channel.send (answer, 2 * Channel.receive ask); serve ())
    in
      spawn serve;
      ints ("asked and answered", List.map (fn i => 2 * i) (range (0, 30)),
            fn () => List.map (fn i => (Channel.send (ask, i); Channel.receive answer)) (range (0, 30)))
    end

  (* each value once, whoever has it, and each sender's in its order *)
  fun many () =
    let
      val c = Channel.new () and got = Channel.new ()
      val senders = 5 and each = 12 and receivers = 3
      val all = range (0, senders * each)
    in
      List.app (fn s => spawn (fn () => List.app (fn i => Channel.send (c, s * each + i)) (range (0, each)))) (range (0, senders));
      times (receivers, fn () => spawn (fn () => Channel.send (got, receives (c, senders * each div receivers))));
      let val parts = receives (got, receivers)
      in
        ints ("each value once", all, fn () => sort (List.concat parts));
        List.app (fn part =>
                    List.app (fn s =>
                                let val mine = List.filter (fn i => i div each = s) part
                                in ints ("one sender's in their order", sort mine, fn () => mine) end)
                             (range (0, senders))) parts
      end
    end

  (* send comes back once the value was received, and not before *)
  fun meets () =
    let
      val c = Channel.new () and back = Channel.new ()
      val sent = Atomic.new false
    in
      spawn (fn () => (Channel.send (c, ()); Atomic.set (sent, true); Channel.send (back, ())));
      times (20, Fiber.yield);
      Expect.that ("not before", not (Atomic.get sent));
      Channel.receive c;
      Channel.receive back;
      Expect.that ("and then", Atomic.get sent)
    end

  (* where one fiber runs at a time, who has said that it is there is in line
     once it has had so many turns; with several workers nothing says so *)
  fun settle () = times (100, Fiber.yield)
  fun firstComeFirstServed () =
    if Fiber.workers () > 1 then ()
    else
    let
      val c = Channel.new () and ready = Channel.new () and got = Channel.new ()
      (* each says that it is there and gets in line, before the next is let come *)
      fun one i = spawn (fn () => (Channel.send (ready, ()); Channel.send (c, i)))
    in
      List.app (fn i => (one i; Channel.receive ready; settle ())) (range (0, 6));
      ints ("those who send, in the order they came", range (0, 6), fn () => receives (c, 6));
      List.app (fn i => (spawn (fn () => (Channel.send (ready, ()); let val x = Channel.receive c in Channel.send (got, (i, x)) end));
                         Channel.receive ready; settle ())) (range (0, 6));
      List.app (fn i => Channel.send (c, i)) (range (0, 6));
      let val pairs = receives (got, 6)
      in Expect.that ("those who receive too", List.all (fn (i, x) => i = x) pairs) end
    end

  (* a ring through which a number goes round *)
  fun ring () =
    let
      val first : int Channel.channel = Channel.new ()
      fun link from = let val to = Channel.new () in spawn (fn () => let fun go () = (Channel.send (to, Channel.receive from + 1); go ()) in go () end); to end
      val last = List.foldl (fn (_, c) => link c) first (range (0, 20))
      fun round (0, x) = x | round (n, x) = (Channel.send (first, x); round (n - 1, Channel.receive last))
    in ints ("a ring of 20, five times round", [100], fn () => [round (5, 0)]) end

  (* a fiber interrupted where it waits has left the line: what is sent then
     is for another, and what it was to send is not received *)
  fun interrupted () =
    let
      val c = Channel.new () and ready = Channel.new () and told = Channel.new ()
      fun victim act =
        let val f = Fiber.spawn (fn () => (Channel.send (ready, ()); (act (); Channel.send (told, "went on"))
                                                                     handle SML90.Interrupt => Channel.send (told, "interrupted")))
        in Channel.receive ready; f end
      val text = Expect.eq (fn s => s)
      val a = victim (fn () => ignore (Channel.receive c))
      val () = Fiber.interrupt a
      val () = text ("one that receives", "interrupted", fn () => Channel.receive told)
      val () = spawn (fn () => Channel.send (told, Int.toString (Channel.receive c)))
      val () = Channel.send (c, 7)
      val () = text ("the value is another's", "7", fn () => Channel.receive told)
      val b = victim (fn () => Channel.send (c, 8))
      val () = Fiber.interrupt b
      val () = text ("one that sends", "interrupted", fn () => Channel.receive told)
      val () = spawn (fn () => Channel.send (c, 9))
    in ints ("its value is not received", [9], fn () => [Channel.receive c]) end

  (* the mask that the caller has is the one it has afterwards *)
  fun masked () =
    let
      val c = Channel.new ()
      fun mask () = let val was = Runtime.maskInterrupt true in ignore (Runtime.maskInterrupt was); was end
      val () = spawn (fn () => (Channel.send (c, 1); Channel.send (c, Channel.receive c)))
      val first = mask ()
      val x = Channel.receive c
      val without = mask ()
      val was = Runtime.maskInterrupt true
      val () = Channel.send (c, x)
      val y = Channel.receive c
      val within = mask ()
      val () = ignore (Runtime.maskInterrupt was)
    in
      Expect.that ("off before and after", not first andalso not without);
      Expect.that ("on before and after", within);
      ints ("and the values", [1], fn () => [y])
    end

  val tests =
    Test.describe "channel"
      [Test.it "in-order" inOrder, Test.it "both-ways" bothWays, Test.it "many" many, Test.it "meets" meets,
       Test.it "first-come-first-served" firstComeFirstServed, Test.it "ring" ring, Test.it "interrupted" interrupted,
       Test.it "masked" masked]
end

structure ChannelMain = Main (struct val name = "concurrent/channel/channel" val tests = ChannelTest.tests end)
val () = ChannelMain.main ()
