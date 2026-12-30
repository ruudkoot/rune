(* libraries: test/unit net/addr *)
(* NetLoop on the sockets of the system: an echo server for many clients at
   once, timers in their order, cancellation and close (each function called
   exactly once), deadlines, refused connections, connectHost over a table
   of names, datagrams, the order of operations in one direction, runUntil,
   and watching a descriptor the library did not make. *)
structure LoopTest =
struct
  val check = Expect.that
  val lo4 = SockAddr.ip (IpAddr.loopbackV4, 0)
  datatype outcome = datatype NetError.outcome

  fun kindOf (Failed {kind, ...}) = SOME kind
    | kindOf (Done _) = NONE
  fun str s = Word8VectorSlice.full (Byte.stringToBytes s)
  fun counter () = ref 0
  fun bump r = r := !r + 1

  (* a safety net: a loop that does not finish in 10 seconds is a failure *)
  fun runBounded l =
    (NetLoop.runUntil (l, NetDeadline.after (Time.fromSeconds 10));
     check ("the loop finished in time", NetLoop.pending l = 0))

  fun echoMany () =
    let
      val l = NetLoop.create ()
      val listener = Tcp.listen lo4
      val addr = hd (NetConn.listenerAddresses listener)
      val clients = 50
      val served = counter ()
      val answered = counter ()
      fun serve c =
        let
          val b = Word8Array.array (64, 0w0)
          fun again () =
            ignore (NetLoop.read (l, c, Word8ArraySlice.full b, fn
                Done 0 => (bump served; NetConn.close c)
              | Done k => ignore (NetLoop.write (l, c, [Word8VectorSlice.full (Word8ArraySlice.vector (Word8ArraySlice.slice (b, 0, SOME k)))],
                                                 fn Done () => again () | Failed _ => NetConn.close c))
              | Failed _ => NetConn.close c))
        in again () end
      val acceptor = NetLoop.acceptEach (l, listener, fn Done c => serve c | Failed _ => ())
      fun client i =
        ignore (NetLoop.connect (l, {remote = addr, deadline = NetDeadline.never, settings = []}, fn
            Done c =>
              let val msg = "client " ^ Int.toString i
                  val b = Word8Array.array (64, 0w0)
              in
                ignore (NetLoop.write (l, c, [str msg], fn _ =>
                  ignore (NetLoop.read (l, c, Word8ArraySlice.full b, fn
                      Done k => (if Byte.unpackString (Word8ArraySlice.slice (b, 0, SOME k)) = msg then bump answered else ();
                                 NetConn.shutdownWrite c;
                                 ignore (NetLoop.read (l, c, Word8ArraySlice.full b, fn _ =>
                                   (NetConn.close c; if !answered = clients then NetLoop.cancel acceptor else ()))))
                    | Failed _ => NetConn.close c))))
              end
          | Failed _ => ()))
      val () = List.app client (List.tabulate (clients, fn i => i))
    in
      runBounded l;
      check ("every client had its message back: " ^ Int.toString (!answered), !answered = clients);
      check ("the server saw every end", !served = clients);
      check ("nothing is left", NetLoop.pending l = 0);
      NetConn.closeListener listener
    end

  fun timers () =
    let
      val l = NetLoop.create ()
      val order = ref []
      fun note s () = order := s :: !order
      val _ = NetLoop.after (l, Time.fromMilliseconds 30, note "30")
      val _ = NetLoop.after (l, Time.fromMilliseconds 10, note "10")
      val _ = NetLoop.after (l, Time.fromMilliseconds 10, note "10 again")
      val gone = NetLoop.after (l, Time.fromMilliseconds 20, note "cancelled")
      val () = NetLoop.cancel gone
      val ticks = counter ()
      val tick = ref (NONE : NetLoop.ticket option)
      val () = tick := SOME (NetLoop.every (l, Time.fromMilliseconds 5,
                                            fn () => (bump ticks; if !ticks = 3 then NetLoop.cancel (valOf (!tick)) else ())))
      val () = NetLoop.defer (l, note "deferred")
      (* Regression: zero-interval every yields to stop/defer and huge duration does not raise Time.Time *)
      val l2 = NetLoop.create ()
      val zeroTicks = counter ()
      val deferredRan = ref false
      val zt = NetLoop.every (l2, Time.zeroTime, fn () => (bump zeroTicks; if !zeroTicks >= 2 then NetLoop.stop l2 else ()))
      val () = NetLoop.defer (l2, fn () => deferredRan := true)
      val hugeT = NetLoop.after (l2, Time.fromMicroseconds (IntInf.fromInt (valOf Int.maxInt)), fn () => ())
      val () = NetLoop.run l2
      val () = NetLoop.cancel zt
      val () = NetLoop.cancel hugeT
    in
      runBounded l;
      check ("in the order they were due: " ^ String.concatWith "," (List.rev (!order)),
             List.rev (!order) = ["deferred", "10", "10 again", "30"]);
      check ("every, until cancelled", !ticks = 3);
      check ("zero-interval every respects stop and does not starve defer; huge duration safe",
             !zeroTicks = 2 andalso !deferredRan andalso NetLoop.pending l2 = 0)
    end

  fun cancellation () =
    let
      val l = NetLoop.create ()
      val listener = Tcp.listen lo4
      val c = Tcp.connect (hd (NetConn.listenerAddresses listener))
      val s = NetConn.accept listener
      val calls = ref []
      val b = Word8Array.array (8, 0w0)
      val t = NetLoop.read (l, s, Word8ArraySlice.full b, fn r => calls := kindOf r :: !calls)
      val () = NetLoop.cancel t
      val () = NetLoop.cancel t
      val () = NetConn.writeString (c, "late")
      val closedCalls = ref []
      val _ = NetLoop.read (l, c, Word8ArraySlice.full b, fn r => closedCalls := kindOf r :: !closedCalls)
      val _ = NetLoop.after (l, Time.fromMilliseconds 10, fn () => NetConn.close c)
      val acceptCalls = ref []
      val a = NetLoop.accept (l, listener, fn r => acceptCalls := (case r of Done _ => NONE | Failed {kind, ...} => SOME kind) :: !acceptCalls)
      val () = NetLoop.cancel a
      (* Regression: cancelling an immediately-completed loopback connect closes it and delivers Cancelled *)
      val connCalls = ref []
      val ct = NetLoop.connect (l, {remote = hd (NetConn.listenerAddresses listener), deadline = NetDeadline.after (Time.fromSeconds 5), settings = []},
                                fn Done c2 => (NetConn.close c2; connCalls := NONE :: !connCalls)
                                 | Failed {kind, ...} => connCalls := SOME kind :: !connCalls)
      val () = NetLoop.cancel ct
      (* Regression: past-deadline connect and connectHost deliver TimedOut asynchronously *)
      val pastConn = ref []
      val _ = NetLoop.connect (l, {remote = hd (NetConn.listenerAddresses listener), deadline = NetDeadline.now (), settings = []},
                               fn Done c2 => (NetConn.close c2; pastConn := NONE :: !pastConn)
                                | Failed {kind, ...} => pastConn := SOME kind :: !pastConn)
      val pastHost = ref []
      val _ = NetLoop.connectHost (l, {host = "localhost",
                                       port = valOf (SockAddr.port (hd (NetConn.listenerAddresses listener))),
                                       resolver = NetResolver.system, deadline = NetDeadline.now ()},
                                   fn Done c2 => (NetConn.close c2; pastHost := NONE :: !pastHost)
                                    | Failed {kind, ...} => pastHost := SOME kind :: !pastHost)
    in
      runBounded l;
      check ("a cancelled read is told once", !calls = [SOME NetError.Cancelled]);
      check ("and its buffer was not written", Word8Array.sub (b, 0) = 0w0);
      check ("a read whose socket closed is told once", !closedCalls = [SOME NetError.Closed]);
      check ("a cancelled accept is told once", !acceptCalls = [SOME NetError.Cancelled]);
      check ("a cancelled connect delivers Cancelled once", !connCalls = [SOME NetError.Cancelled]);
      check ("a past-deadline connect delivers TimedOut", !pastConn = [SOME NetError.TimedOut]);
      check ("a past-deadline connectHost delivers TimedOut", !pastHost = [SOME NetError.TimedOut]);
      NetConn.close s;
      NetConn.closeListener listener
    end

  fun deadlines () =
    let
      val l = NetLoop.create ()
      val listener = Tcp.listen lo4
      val addr = hd (NetConn.listenerAddresses listener)
      val c = Tcp.connect addr
      val s = NetConn.accept listener
      val () = NetConn.setReadDeadline (s, NetDeadline.after (Time.fromMilliseconds 20))
      val timedOut = ref []
      val _ = NetLoop.read (l, s, Word8ArraySlice.full (Word8Array.array (8, 0w0)), fn r => timedOut := kindOf r :: !timedOut)
      val () = NetConn.closeListener listener
      val refused = ref []
      val _ = NetLoop.connect (l, {remote = addr, deadline = NetDeadline.after (Time.fromSeconds 5), settings = []},
                               fn r => refused := (case r of Done c => (NetConn.close c; NONE) | Failed {kind, ...} => SOME kind) :: !refused)
    in
      runBounded l;
      check ("a read past its deadline", !timedOut = [SOME NetError.TimedOut]);
      check ("a connection refused", !refused = [SOME NetError.Refused]);
      NetConn.close c;
      NetConn.close s
    end

  fun names () =
    let
      val l = NetLoop.create ()
      val listener = Tcp.listen lo4
      val port = valOf (SockAddr.port (hd (NetConn.listenerAddresses listener)))
      val table = NetResolver.static [("loop.test", [IpAddr.loopbackV4])]
      val got = ref NONE
      val _ = NetLoop.connectHost (l, {host = "loop.test", port = port, resolver = table, deadline = NetDeadline.never},
                                   fn Done c => (got := SOME (NetConn.peerAddr c); NetConn.close c) | Failed _ => ())
    in
      runBounded l;
      check ("connected by name", Option.mapPartial SockAddr.addr (!got) = SOME IpAddr.loopbackV4);
      NetConn.closeListener listener
    end

  fun datagrams () =
    let
      val l = NetLoop.create ()
      val a = Udp.bind lo4
      val b = Udp.bind lo4
      val buf = Word8Array.array (32, 0w0)
      val got = ref []
      fun receive 0 = ()
        | receive k =
            ignore (NetLoop.recvFrom (l, b, Word8ArraySlice.full buf, fn
                Done (n, _) => (got := Byte.unpackString (Word8ArraySlice.slice (buf, 0, SOME n)) :: !got; receive (k - 1))
              | Failed _ => ()))
      val () = receive 3
      val () = List.app (fn m => ignore (NetLoop.sendTo (l, a, Udp.localAddr b, str m, fn _ => ()))) ["a", "b", "c"]
    in
      runBounded l;
      check ("datagrams in order: " ^ String.concat (List.rev (!got)), List.rev (!got) = ["a", "b", "c"]);
      Udp.close a;
      Udp.close b
    end

  (* two writes begun together complete in order, and their bytes arrive in
     order, though the first is too big to go at once *)
  fun ordered () =
    let
      val l = NetLoop.create ()
      val listener = Tcp.listen lo4
      val c = Tcp.connect (hd (NetConn.listenerAddresses listener))
      val s = NetConn.accept listener
      val big = Word8Vector.tabulate (4194304, fn _ => 0w65)
      val done = ref []
      val _ = NetLoop.write (l, c, [Word8VectorSlice.full big], fn _ => done := "big" :: !done)
      val _ = NetLoop.write (l, c, [str "Z"], fn _ => (done := "small" :: !done; NetConn.shutdownWrite c))
      val total = ref 0
      val lastByte = ref 0w0
      val b = Word8Array.array (65536, 0w0)
      fun drain () =
        ignore (NetLoop.read (l, s, Word8ArraySlice.full b, fn
            Done 0 => ()
          | Done k => (total := !total + k; lastByte := Word8Array.sub (b, k - 1); drain ())
          | Failed _ => ()))
      val () = drain ()
    in
      runBounded l;
      check ("completed in order", List.rev (!done) = ["big", "small"]);
      check ("every byte arrived", !total = 4194305);
      check ("the small write's last", !lastByte = 0wx5A);
      NetConn.close c;
      NetConn.close s;
      NetConn.closeListener listener
    end

  fun until () =
    let
      val l = NetLoop.create ()
      val fired = ref false
      val t = NetLoop.after (l, Time.fromSeconds 60, fn () => fired := true)
      val t0 = Time.now ()
      val () = NetLoop.runUntil (l, NetDeadline.after (Time.fromMilliseconds 20))
      val waited = Time.- (Time.now (), t0)
    in
      check ("runUntil returned at its deadline", Time.< (waited, Time.fromSeconds 5) andalso not (!fired));
      check ("the timer still waits", NetLoop.pending l = 1);
      NetLoop.cancel t;
      check ("then nothing does", NetLoop.pending l = 0)
    end

  fun watching () =
    let
      val l = NetLoop.create ()
      val (a, b) : Socket.active UnixSock.stream_sock * Socket.active UnixSock.stream_sock = UnixSock.Strm.socketPair ()
      val seen = counter ()
      val t = ref (NONE : NetLoop.ticket option)
      val () = t := SOME (NetLoop.watch (l, Socket.ioDesc b, {read = true, write = false},
                                         fn () => (bump seen; ignore (Socket.recvVec (b, 10)); NetLoop.cancel (valOf (!t)))))
      val _ = NetLoop.after (l, Time.fromMilliseconds 10, fn () => ignore (Socket.sendVec (a, str "x")))
    in
      runBounded l;
      check ("the Basis socket was seen ready once", !seen = 1);
      Socket.close a;
      Socket.close b
    end

  fun queueStress () =
    let
      val l = NetLoop.create ()
      val listener = Tcp.listen lo4
      val c = Tcp.connect (hd (NetConn.listenerAddresses listener))
      val s = NetConn.accept listener
      val n = 600
      val sent = ref 0
      val payload = str "x"
      fun enqueue 0 = ()
        | enqueue k =
            (ignore (NetLoop.write (l, c, [payload], fn _ => (sent := !sent + 1; if !sent = n then NetConn.shutdownWrite c else ())));
             enqueue (k - 1))
      val () = enqueue n
      val got = ref 0
      val b = Word8Array.array (4096, 0w0)
      fun drain () =
        ignore (NetLoop.read (l, s, Word8ArraySlice.full b, fn
            Done 0 => ()
          | Done k => (got := !got + k; drain ())
          | Failed _ => ()))
      val () = drain ()
    in
      runBounded l;
      check ("B51: NetLoop Queue delivers 600 queued writes", !sent = n andalso !got = n);
      NetConn.close c;
      NetConn.close s;
      NetConn.closeListener listener
    end

  (* A write that nobody reads ends as its buffers are full: cancelled, or
     by its deadline, it says how much of it the other side will get. *)
  fun writtenInPart () =
    let
      val size = 12000000
      val bytes = Word8VectorSlice.full (Word8Vector.tabulate (size, fn i => Word8.fromInt (i mod 251)))
      fun ends (name, kind, stop) =
        let
          val l = NetLoop.create ()
          val listener = Tcp.listen lo4
          val c = Tcp.connect (hd (NetConn.listenerAddresses listener))
          val d = NetConn.accept listener
          val outcomes = ref []
          fun begin () =
            NetLoop.write (l, c, [bytes], fn out => outcomes := out :: !outcomes)
          val () = stop (l, c, begin)
          val () = NetConn.close c
          val moved = case !outcomes of
                        [Failed {kind = k, transferred, ...}] => if k = kind then transferred else ~1
                      | _ => ~1
          val b = Word8Array.array (65536, 0w0)
          fun count n = case NetConn.read (d, Word8ArraySlice.full b) of 0 => n | k => count (n + k)
          val got = count 0
        in
          check (name ^ ": a part was written", moved > 0 andalso moved < size);
          Expect.eq Int.toString (name ^ ": what it says is what came", got, fn () => moved);
          NetConn.close d;
          NetConn.closeListener listener
        end
    in
      ends ("cancelled", NetError.Cancelled, fn (l, _, begin) =>
        let val t = begin ()
        in NetLoop.runUntil (l, NetDeadline.after (Time.fromMilliseconds 50)); NetLoop.cancel t; runBounded l end);
      ends ("its deadline", NetError.TimedOut, fn (l, c, begin) =>
        (NetConn.setWriteDeadline (c, NetDeadline.after (Time.fromMilliseconds 50)); ignore (begin ()); runBounded l))
    end

  val tests =
    Test.describe "net/loop"
      [Test.it "echo" echoMany, Test.it "timers" timers, Test.it "cancellation" cancellation,
       Test.it "written-in-part" writtenInPart,
       Test.it "deadlines" deadlines, Test.it "names" names, Test.it "datagrams" datagrams,
       Test.it "ordered" ordered, Test.it "runUntil" until, Test.it "watch" watching,
       Test.it "queue-stress-b51" queueStress]
end

structure LoopMain = Main (struct val name = "net/loop" val tests = LoopTest.tests end)
val () = LoopMain.main ()
