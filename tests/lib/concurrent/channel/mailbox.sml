(* libraries: concurrent/lock test/unit *)
(* Mailbox: what is said holds in every order that fibers may run in, and the
   runner has the suite run in many (tests/runner/concurrent.sml). *)
structure MailboxTest =
struct
  val ints = Expect.eq (fn l => String.concatWith " " (List.map Int.toString l))
  val option = Expect.eq (fn NONE => "NONE" | SOME i => "SOME " ^ Int.toString i)
  fun spawn f = ignore (Fiber.spawn f)
  fun range (i, n) = List.tabulate (n, fn k => i + k)
  fun times (n, f) = List.app (fn _ => f ()) (range (0, n))
  fun receives (m, n) = List.tabulate (n, fn _ => Mailbox.receive m)
  fun sort l =
    let fun put (x : int, []) = [x] | put (x, y :: r) = if x <= y then x :: y :: r else y :: put (x, r)
    in List.foldl put [] l end
  fun soon n = Time.+ (Runtime.clock (), Time.fromMilliseconds n)

  (* alone, nothing waits *)
  fun alone () =
    let val m = Mailbox.new ()
    in
      List.app (fn i => Mailbox.send (m, i)) (range (0, 50));
      ints ("the first ten", range (0, 10), fn () => receives (m, 10));
      List.app (fn i => Mailbox.send (m, i)) (range (50, 10));
      ints ("the others", range (10, 50), fn () => receives (m, 50));
      option ("nothing left", NONE, fn () => Mailbox.tryReceive m)
    end

  fun many () =
    let
      val m = Mailbox.new () and got = Mailbox.new ()
      val senders = 4 and each = 15 and receivers = 3
      val () = times (receivers, fn () => spawn (fn () => Mailbox.send (got, receives (m, senders * each div receivers))))
      val () = List.app (fn s => spawn (fn () => List.app (fn i => Mailbox.send (m, s * each + i)) (range (0, each)))) (range (0, senders))
      val parts = receives (got, receivers)
    in
      ints ("each value once", range (0, senders * each), fn () => sort (List.concat parts));
      List.app (fn part =>
                  List.app (fn s =>
                              let val mine = List.filter (fn i => i div each = s) part
                              in ints ("one sender's in their order", sort mine, fn () => mine) end)
                           (range (0, senders))) parts
    end

  (* a value that is there is taken though the time has passed; one that comes
     after it was given up stays *)
  fun untilATime () =
    let val m = Mailbox.new ()
    in
      Mailbox.send (m, 1);
      option ("there, and the time passed", SOME 1, fn () => Mailbox.receiveUntil (m, Time.zeroTime));
      option ("not there, and the time passed", NONE, fn () => Mailbox.receiveUntil (m, Time.zeroTime));
      option ("not there until the time", NONE, fn () => Mailbox.receiveUntil (m, soon 3));
      Mailbox.send (m, 2);
      option ("who gave up has not taken it", SOME 2, fn () => Mailbox.tryReceive m);
      spawn (fn () => Mailbox.send (m, 3));
      option ("long before the time", SOME 3, fn () => Mailbox.receiveUntil (m, soon 60000))
    end

  fun interrupted () =
    let
      val m = Mailbox.new () and ready = Mailbox.new () and told = Mailbox.new ()
      val f = Fiber.spawn (fn () => (Mailbox.send (ready, ());
                                     ignore (Mailbox.receive m) handle SML90.Interrupt => Mailbox.send (told, "interrupted")))
    in
      Mailbox.receive ready;
      Fiber.interrupt f;
      Expect.eq (fn s => s) ("one that receives", "interrupted", fn () => Mailbox.receive told);
      Mailbox.send (m, 1);
      option ("has not taken it", SOME 1, fn () => Mailbox.tryReceive m)
    end

  val tests =
    Test.describe "mailbox"
      [Test.it "alone" alone, Test.it "many" many, Test.it "until-a-time" untilATime, Test.it "interrupted" interrupted]
end

structure MailboxMain = Main (struct val name = "concurrent/channel/mailbox" val tests = MailboxTest.tests end)
val () = MailboxMain.main ()
