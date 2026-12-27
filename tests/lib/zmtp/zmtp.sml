(* libraries: test/unit *)
(* Zmtp: the greeting and frames as ZMTP 3.1 writes them, read back in
   every split; then the kinds of socket talking to each other over the
   loopback interface in one process. bin/rune-protocol-check interop zmtp talks to
   a peer written from the specification in Python. *)
structure ZmtpTest =
struct
  val check = Expect.that

  open ZmtpWire

  fun wire () =
    let
      val g = greeting {mechanism = "NULL", server = false}
      val frames = [Data {more = true, body = ""}, Data {more = false, body = CharVector.tabulate (300, fn i => Char.chr (i mod 256))},
                    Command {name = "PING", data = "\000\010ctx"}, ready [("Socket-Type", "ROUTER"), ("Identity", "")]]
      val bytes = String.concat (map encode frames)
      fun all parts = #1 (foldl (fn (p, (acc, r)) => let val (fs, r) = feed (r, p) in (acc @ fs, r) end) ([], reader) parts)
    in
      check ("the greeting", size g = 64 andalso String.substring (g, 0, 12) = "\255\000\000\000\000\000\000\000\000\127\003\001"
                             andalso String.substring (g, 12, 4) = "NULL");
      check ("read back", readGreeting g = SOME {major = 3, minor = 1, mechanism = "NULL", server = false});
      check ("a bad signature", readGreeting ("\000" ^ String.extract (g, 1, NONE)) = NONE);
      check ("ZMTP 2 refused", readGreeting (String.substring (g, 0, 10) ^ "\002" ^ String.extract (g, 11, NONE)) = NONE);
      check ("a short frame", encode (Data {more = true, body = "ab"}) = "\001\002ab");
      check ("a long frame", String.substring (encode (Data {more = false, body = CharVector.tabulate (300, fn _ => #"x")}), 0, 9)
                             = "\002\000\000\000\000\000\000\001\044");
      check ("a command", encode (Command {name = "READY", data = ""}) = "\004\006\005READY");
      check ("a message", message ["a", "b"] = "\001\001a\000\001b");
      check ("frames, whole", all [bytes] = frames);
      check ("frames, every split",
             List.all (fn i => all [String.substring (bytes, 0, i), String.extract (bytes, i, NONE)] = frames)
                      (List.tabulate (size bytes + 1, fn i => i)));
      check ("metadata", properties (case ready [("Socket-Type", "REQ"), ("X", "1")] of Command {data, ...} => data | _ => "")
                         = [("Socket-Type", "REQ"), ("X", "1")]);
      check ("malformed", (ignore (feed (reader, "\004\000")); false) handle Malformed _ => true)
    end

  val second = SOME (Time.fromSeconds 5)

  fun until (ss, s) =
    case Zmtp.receive s of
      SOME m => SOME m
    | NONE => (case Zmtp.wait (ss, second) of [] => NONE | _ => Zmtp.receive s)

  fun sockets () =
    let
      val router = Zmtp.bind (Zmtp.Router, {host = "127.0.0.1", port = 0})
      val dealer = Zmtp.connect (Zmtp.Dealer, {host = "127.0.0.1", port = Zmtp.port router}, {identity = SOME "client"})
      val () = Zmtp.send (dealer, ["hello", "world"])
      val got = until ([router, dealer], router)
      val () = Zmtp.send (router, ["client", "back"])
      val back = until ([router, dealer], dealer)
      val rep = Zmtp.bind (Zmtp.Rep, {host = "127.0.0.1", port = 0})
      val req = Zmtp.connect (Zmtp.Req, {host = "127.0.0.1", port = Zmtp.port rep}, {identity = NONE})
      val () = Zmtp.send (req, ["ping"])
      val asked = until ([rep, req], rep)
      val () = Zmtp.send (rep, ["pong"])
      val answered = until ([rep, req], req)
      val pub = Zmtp.bind (Zmtp.Pub, {host = "127.0.0.1", port = 0})
      val sub = Zmtp.connect (Zmtp.Sub, {host = "127.0.0.1", port = Zmtp.port pub}, {identity = NONE})
      val () = Zmtp.subscribe (sub, "a")
      (* the subscription has to arrive before anything is published *)
      fun settle 0 = () | settle k = (ignore (Zmtp.wait ([pub, sub], SOME (Time.fromMilliseconds 20))); settle (k - 1))
      val () = settle 10
      val () = Zmtp.send (pub, ["apple", "1"])
      val () = Zmtp.send (pub, ["banana", "2"])
      val () = Zmtp.send (pub, ["avocado", "3"])
      val first = until ([pub, sub], sub)
      val next = until ([pub, sub], sub)
      val none = (ignore (Zmtp.wait ([pub, sub], SOME (Time.fromMilliseconds 100))); Zmtp.receive sub)
      (* B51: Queue-backed ZMTP send/recv stress across 600 messages *)
      val r2 = Zmtp.bind (Zmtp.Router, {host = "127.0.0.1", port = 0})
      val d2 = Zmtp.connect (Zmtp.Dealer, {host = "127.0.0.1", port = Zmtp.port r2}, {identity = SOME "bulk"})
      val () =
        let fun lp 0 = () | lp k = (Zmtp.send (d2, ["m", Int.toString k]); lp (k - 1))
        in lp 600 end
      fun recvAll (0, acc) = acc
        | recvAll (rem, acc) =
            case Zmtp.receive r2 of
              SOME _ => recvAll (rem - 1, acc + 1)
            | NONE =>
                (case Zmtp.wait ([r2, d2], second) of
                   [] => acc
                 | _ => recvAll (rem, acc))
      val bulkCount = recvAll (600, 0)
    in
      check ("ROUTER receives with the identity", got = SOME ["client", "hello", "world"]);
      check ("ROUTER sends to the identity", back = SOME ["back"]);
      check ("REQ and REP", asked = SOME ["ping"] andalso answered = SOME ["pong"]);
      check ("PUB and SUB", first = SOME ["apple", "1"] andalso next = SOME ["avocado", "3"] andalso none = NONE);
      check ("SUB does not send", (Zmtp.send (sub, ["x"]); false) handle Zmtp.Error _ => true);
      check ("B51: ZMTP Queue delivers 600 queued messages", bulkCount = 600);
      List.app Zmtp.close [router, dealer, rep, req, pub, sub, r2, d2]
    end

  (* a Router and a Dealer that have greeted each other *)
  fun pair name =
    let
      val r = Zmtp.bind (Zmtp.Router, {host = "127.0.0.1", port = 0})
      val d = Zmtp.connect (Zmtp.Dealer, {host = "127.0.0.1", port = Zmtp.port r}, {identity = SOME name})
      val () = Zmtp.send (d, ["hello"])
      val _ = until ([r, d], r)
      val () = Zmtp.send (r, [name, "ready"])
      val () = Zmtp.flush (r, second)
      val _ = until ([d], d)
    in (r, d) end

  (* Two sockets that one poll finds ready: `wait` ends at the first one's
     message, and what it read of the other's comes before what is sent
     after it. *)
  fun readyAtOnce () =
    let
      val (r1, d1) = pair "one"
      val (r2, d2) = pair "two"
      fun give (r, name, m) = (Zmtp.send (r, [name, m]); Zmtp.flush (r, second))
      fun both m =
        (give (r1, "one", m); give (r2, "two", m); OS.Process.sleep (Time.fromMilliseconds 50))
      fun all d = case Zmtp.receive d of SOME m => m :: all d | NONE => []
      fun gather (0, a, b) = (a, b)
        | gather (k, a, b) =
            let val () = ignore (Zmtp.wait ([d1, d2], SOME (Time.fromMilliseconds (if k > 3 then 5000 else 50))))
                val a = a @ all d1
                val b = b @ all d2
            in gather (k - 1, a, b) end
      val () = both "first"
      val (a, b) = gather (1, [], [])
      val () = both "later"
      val (a, b) = gather (4, a, b)
    in
      check ("ready at once: the one socket's messages", a = [["first"], ["later"]]);
      check ("ready at once: the other's", b = [["first"], ["later"]]);
      List.app Zmtp.close [r1, d1, r2, d2]
    end

  (* A message larger than the system's buffers, whose flush runs out of
     time with a part of it written: the rest follows, and no part twice. *)
  fun flushedInPart () =
    let
      val (r, d) = pair "one"
      val body = CharVector.tabulate (12000000, fn i => Char.chr (i mod 251))
      val () = Zmtp.send (d, [body])
      val () = Zmtp.flush (d, SOME (Time.fromMilliseconds 50))
      val () = Zmtp.send (d, ["after"])
      fun next () = case until ([r, d], r) of SOME [_, m] => m | _ => ""
      val got = next ()
      val after = next ()
    in
      check ("flushed in part: the message is whole", got = body);
      check ("flushed in part: and the next", after = "after");
      List.app Zmtp.close [r, d]
    end

  val tests =
    Test.describe "zmtp"
      [Test.it "wire" wire, Test.it "sockets" sockets, Test.it "ready-at-once" readyAtOnce,
       Test.it "flushed-in-part" flushedInPart]
end

structure ZmtpMain = Main (struct val name = "zmtp" val tests = ZmtpTest.tests end)
val () = ZmtpMain.main ()
