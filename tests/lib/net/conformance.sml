(* libraries: test/unit net/addr net/sim *)
(* The conformance suite of lib/net's drivers (docs/plans/lib/net.md, R1 to
   R9 and Part D): the same scenarios under each driver -- the system's
   (`NetDriver.sync`, on 127.0.0.1 and on ::1 where the machine has it) and
   the simulated one (lib/net/sim, between two hosts, by IPv4 and by IPv6) --
   each run with `NetDriver.using`; and the system's again in a program with
   fibers, where a wait is the calling fiber's alone and another runs
   meanwhile. A driver that is to become a default passes it first. A
   scenario that a driver cannot run is listed as skipped, with the reason. *)

(* What the suite needs of a driver: two ends, A and B, that reach each
   other, made afresh for each scenario. *)
signature CONFORMANCE_DRIVER =
sig
  val name : string
  type env
  val fresh : unit -> env
  val a : env -> NetDriver.t
  val b : env -> NetDriver.t
  val addrA : env -> IpAddr.t
  val addrB : env -> IpAddr.t
  (* an address of B's other family, where nothing listens *)
  val otherB : env -> IpAddr.t
  (* a loop of the driver, and running it until it has nothing to do *)
  val loop : env -> NetLoop.loop
  val runLoop : env -> unit
  (* `meanwhile (env, f)` has `f ()` run 50 ms later, while the caller waits *)
  val meanwhile : env * (unit -> unit) -> unit
  (* a scenario, run where the driver is to be tried *)
  val run : (unit -> unit) -> unit
  (* why the driver cannot run a scenario, if it cannot *)
  val skip : string -> string option
end

functor Conformance (D : CONFORMANCE_DRIVER) =
struct
  structure E = NetError

  fun at d f = NetDriver.using (d, f)
  fun bytes s = Word8VectorSlice.full (Byte.stringToBytes s)
  fun text (arr, n) = Byte.bytesToString (Word8ArraySlice.vector (Word8ArraySlice.slice (arr, 0, SOME n)))
  fun seconds n = Time.fromSeconds n
  val ms = Time.fromMilliseconds
  fun kindText NONE = "no error"
    | kindText (SOME k) = E.kindToString k
  fun kindOf f = (ignore (f ()); NONE) handle E.Error {kind, ...} => SOME kind
  fun expectKind (label, kind, f) = Expect.eq kindText (label, SOME kind, fn () => kindOf f)
  val poison : Word8.word = 0wxEE
  fun poisoned arr = Word8Array.all (fn x => x = poison) arr
  fun fresh n = Word8Array.array (n, poison)

  (* a listener at B, a connection from A to it, and the connection B
     accepted *)
  fun listenB (env, settings) = at (D.b env) (fn () => Tcp.listen' {addr = SockAddr.ip (D.addrB env, 0), backlog = 16, settings = settings})
  fun portOf l = valOf (SockAddr.port (hd (NetConn.listenerAddresses l)))
  fun connectA (env, port, settings) =
    at (D.a env) (fn () => Tcp.connect' {remote = SockAddr.ip (D.addrB env, port), source = NONE,
                                         deadline = NetDeadline.after (seconds 10), settings = settings})
  fun acceptB (env, l) = at (D.b env) (fn () => NetConn.accept' (l, NetDeadline.after (seconds 10)))
  fun pair' (env, listenerSettings, settings) =
    let
      val l = listenB (env, listenerSettings)
      val c = connectA (env, portOf l, settings)
      val s = acceptB (env, l)
    in (l, c, s) end
  fun pair env = pair' (env, [], [])
  fun closeAll (l, c, s) = (NetConn.close c; NetConn.close s; NetConn.closeListener l)

  (* `n` bytes read whole from c, by A's or B's clock *)
  fun readText (d, c, n) =
    at d (fn () =>
            let val buf = Word8Array.array (n, 0w0)
            in NetConn.setReadDeadline (c, NetDeadline.after (seconds 10));
               NetConn.readExactly (c, Word8ArraySlice.full buf);
               text (buf, n)
            end)
  (* everything c reads until the end of the stream *)
  fun readAll (d, c) =
    at d (fn () =>
            let
              val buf = Word8Array.array (65536, 0w0)
              val () = NetConn.setReadDeadline (c, NetDeadline.after (seconds 10))
              fun go k = case NetConn.read (c, Word8ArraySlice.full buf) of 0 => k | n => go (k + n)
            in go 0 end)

  fun echo env =
    let val (l, c, s) = pair env
    in
      at (D.a env) (fn () => NetConn.writeString (c, "hello"));
      Expect.eq (fn x => x) ("B reads what A wrote", "hello", fn () => readText (D.b env, s, 5));
      at (D.b env) (fn () => NetConn.writeString (s, "world"));
      Expect.eq (fn x => x) ("A reads what B wrote", "world", fn () => readText (D.a env, c, 5));
      Expect.check ("the ends' addresses", fn () => NetConn.peerAddr s = NetConn.localAddr c
                                                    andalso NetConn.peerAddr c = NetConn.localAddr s);
      closeAll (l, c, s)
    end

  fun halfClose env =
    let val (l, c, s) = pair env
    in
      at (D.a env) (fn () => (NetConn.writeString (c, "abc"); NetConn.shutdownWrite c));
      Expect.eq Int.toString ("B reads to the end", 3, fn () => readAll (D.b env, s));
      at (D.b env) (fn () => NetConn.writeString (s, "xyz"));
      Expect.eq (fn x => x) ("A still reads", "xyz", fn () => readText (D.a env, c, 3));
      NetConn.close s;
      Expect.eq Int.toString ("then the end", 0, fn () => readAll (D.a env, c));
      NetConn.close c;
      NetConn.closeListener l
    end

  fun reset env =
    let val (l, c, s) = pair env
    in
      at (D.b env) (fn () => NetConn.abort s);
      at (D.a env) (fn () => NetConn.setReadDeadline (c, NetDeadline.after (seconds 10)));
      expectKind ("A's read is reset", E.Reset, fn () => NetConn.read (c, Word8ArraySlice.full (fresh 8)));
      expectKind ("and A's write", E.Reset, fn () => at (D.a env) (fn () => NetConn.writeString (c, "x")));
      NetConn.close c;
      NetConn.closeListener l
    end

  fun refused env =
    let
      val l = listenB (env, [])
      val port = portOf l
      val () = NetConn.closeListener l
    in expectKind ("connecting where nothing listens", E.Refused, fn () => connectA (env, port, [])) end

  fun addressInUse env =
    let
      val l = listenB (env, [])
      val addr = SockAddr.ip (D.addrB env, portOf l)
    in
      expectKind ("a second listener", E.AddressInUse, fn () => at (D.b env) (fn () => Tcp.listen addr));
      NetConn.closeListener l;
      Expect.check ("free again once closed", fn () => (NetConn.closeListener (at (D.b env) (fn () => Tcp.listen addr)); true))
    end

  fun pastDeadline env =
    let
      val (l, c, s) = pair env
      val buf = fresh 16
    in
      at (D.a env) (fn () => NetConn.setReadDeadline (c, NetDeadline.now ()));
      expectKind ("a read with its deadline gone", E.TimedOut, fn () => NetConn.read (c, Word8ArraySlice.full buf));
      Expect.that ("nothing read", poisoned buf);
      at (D.b env) (fn () => NetConn.writeString (s, "x"));
      Expect.eq (fn x => x) ("what comes later is read", "x", fn () => readText (D.a env, c, 1));
      closeAll (l, c, s)
    end

  fun midRead env =
    let
      val (l, c, s) = pair env
      val buf = fresh 16
    in
      at (D.a env) (fn () => NetConn.setReadDeadline (c, NetDeadline.after (ms 50)));
      expectKind ("a read that waits past its deadline", E.TimedOut, fn () => NetConn.read (c, Word8ArraySlice.full buf));
      Expect.that ("nothing read", poisoned buf);
      at (D.b env) (fn () => NetConn.writeString (s, "late"));
      Expect.eq (fn x => x) ("nothing lost", "late", fn () => readText (D.a env, c, 4));
      Expect.that ("the buffer of the read that timed out is left alone", poisoned buf);
      closeAll (l, c, s)
    end

  fun backPressure env =
    let
      val small = 4096
      val (l, c, s) = pair' (env, [SockOpt.set (SockOpt.receiveBuffer, small)], [SockOpt.set (SockOpt.sendBuffer, small)])
      val chunk = Word8VectorSlice.full (Word8Vector.tabulate (small, fn i => Word8.fromInt (i mod 251)))
      val () = at (D.a env) (fn () => NetConn.setWriteDeadline (c, NetDeadline.after (ms 200)))
      (* what the writes said they wrote, until one timed out, and what that
         one moved *)
      val last = ref ~1
      fun fill (k, rounds) =
        if rounds > 100000 then (k, NONE)
        else
          case (SOME (at (D.a env) (fn () => NetConn.write (c, [chunk])))
                handle E.Error {kind = E.TimedOut, transferred, ...} => (last := transferred; NONE)) of
            SOME n => fill (k + n, rounds + 1)
          | NONE => (k, SOME (!last))
      val (written, moved) = fill (0, 0)
    in
      Expect.eq (fn NONE => "no timeout" | SOME n => Int.toString n)
                ("the writer waits, then times out having moved nothing", SOME 0, fn () => moved);
      at (D.a env) (fn () => NetConn.shutdownWrite c);
      Expect.eq Int.toString ("the reader has what the writes said they wrote", written, fn () => readAll (D.b env, s));
      closeAll (l, c, s)
    end

  fun closeThenUse env =
    let val (l, c, s) = pair env
    in
      NetConn.close c;
      Expect.that ("closed", NetConn.isClosed c);
      expectKind ("a read", E.Closed, fn () => NetConn.read (c, Word8ArraySlice.full (fresh 4)));
      expectKind ("a write", E.Closed, fn () => NetConn.write (c, [bytes "x"]));
      expectKind ("an option", E.Closed, fn () => at (D.a env) (fn () => NetConn.get (c, SockOpt.noDelay)));
      Expect.check ("closing again does nothing", fn () => (NetConn.close c; true));
      Expect.eq Int.toString ("the peer reads the end", 0, fn () => readAll (D.b env, s));
      NetConn.close s;
      NetConn.closeListener l
    end

  fun closeWakes env =
    let
      val (l, c, s) = pair env
      val () = D.meanwhile (env, fn () => at (D.a env) (fn () => NetConn.close c))
    in
      expectKind ("a read that waits is woken by close", E.Closed, fn () => at (D.a env) (fn () => NetConn.read (c, Word8ArraySlice.full (fresh 4))));
      NetConn.close s;
      NetConn.closeListener l
    end

  fun udpPair env =
    let
      val ub = at (D.b env) (fn () => Udp.bind (SockAddr.ip (D.addrB env, 0)))
      val ua = at (D.a env) (fn () => Udp.bind (SockAddr.ip (D.addrA env, 0)))
    in (ua, ub, SockAddr.ip (D.addrB env, valOf (SockAddr.port (Udp.localAddr ub)))) end

  fun truncation env =
    let
      val (ua, ub, to) = udpPair env
      val payload = Word8Vector.tabulate (100, Word8.fromInt)
      val () = at (D.a env) (fn () => Udp.sendTo (ua, to, Word8VectorSlice.full payload))
      val buf = Word8Array.array (10, 0w0)
      val (n, info) = at (D.b env) (fn () => (Udp.setReadDeadline (ub, NetDeadline.after (seconds 10));
                                              Udp.recvMsg (ub, Word8ArraySlice.full buf)))
    in
      Expect.eq Int.toString ("what fits is read", 10, fn () => n);
      Expect.that ("and said to be cut", #truncated info);
      Expect.that ("the first bytes", Word8Array.vector buf = Word8Vector.tabulate (10, Word8.fromInt));
      Expect.eq (fn x => x) ("from A", SockAddr.toString (Udp.localAddr ua), fn () => SockAddr.toString (#source info));
      Udp.close ua;
      Udp.close ub
    end

  fun tooLong env =
    let val (ua, ub, to) = udpPair env
    in
      expectKind ("a datagram larger than any", E.MessageTooLong,
                  fn () => at (D.a env) (fn () => Udp.sendTo (ua, to, Word8VectorSlice.full (Word8Vector.tabulate (70000, fn _ => 0w1)))));
      Udp.close ua;
      Udp.close ub
    end

  fun cancellation env =
    let
      val (l, c, s) = pair env
      val lp = D.loop env
      val calls = ref []
      val t = at (D.a env) (fn () => NetLoop.read (lp, c, Word8ArraySlice.full (fresh 8), fn r => calls := r :: !calls))
      val () = NetLoop.cancel t
      val () = NetLoop.cancel t
      val () = D.runLoop env
    in
      Expect.eq Int.toString ("the function is called once", 1, fn () => length (!calls));
      Expect.that ("with Cancelled", case !calls of [E.Failed {kind = E.Cancelled, ...}] => true | _ => false);
      closeAll (l, c, s)
    end

  fun buffers env =
    let
      val (l, c, s) = pair env
      val lp = D.loop env
      val first = fresh 5
      val () = at (D.b env) (fn () => NetConn.writeString (s, "first"))
      val () = at (D.a env) (fn () => (NetConn.setReadDeadline (c, NetDeadline.after (seconds 10));
                                       NetConn.readExactly (c, Word8ArraySlice.full first)))
      val () = Expect.eq (fn x => x) ("the read", "first", fn () => text (first, 5))
      val () = Word8Array.modify (fn _ => poison) first
      val timedOut = fresh 8
      val () = at (D.a env) (fn () => NetConn.setReadDeadline (c, NetDeadline.after (ms 20)))
      val () = ignore (NetConn.read (c, Word8ArraySlice.full timedOut)) handle E.Error _ => ()
      val () = at (D.b env) (fn () => NetConn.writeString (s, "second"))
      val () = Expect.eq (fn x => x) ("a read after", "second", fn () => readText (D.a env, c, 6))
      val byLoop = fresh 5
      val got = ref ~1
      val () = at (D.b env) (fn () => NetConn.writeString (s, "third"))
      val () = at (D.a env) (fn () => NetConn.setReadDeadline (c, NetDeadline.after (seconds 10)))
      val _ = at (D.a env) (fn () => NetLoop.read (lp, c, Word8ArraySlice.full byLoop,
                                                   fn E.Done n => (got := n; Word8Array.modify (fn _ => poison) byLoop)
                                                    | E.Failed _ => ()))
      val () = D.runLoop env
      val () = at (D.b env) (fn () => NetConn.writeString (s, "fourth"))
      val () = Expect.eq (fn x => x) ("a read after the loop's", "fourth", fn () => readText (D.a env, c, 6))
    in
      Expect.that ("the loop's read read", !got > 0);
      Expect.that ("a buffer poisoned after its read returned stays so", poisoned first);
      Expect.that ("so does that of a read that timed out", poisoned timedOut);
      Expect.that ("and that of the loop's read", poisoned byLoop);
      closeAll (l, c, s)
    end

  fun happyEyeballs env =
    let
      val l = listenB (env, [])
      val port = portOf l
      val resolver = NetResolver.static [("dual.test", [D.otherB env, D.addrB env])]
      val c = at (D.a env) (fn () =>
                 Tcp.connectHost' {host = "dual.test", port = port, resolver = resolver, family = NetResolver.AnyFamily,
                                   deadline = NetDeadline.after (seconds 10), attemptDelay = ms 250, settings = []})
    in
      Expect.eq (fn x => x) ("the family that listens", SockAddr.toString (SockAddr.ip (D.addrB env, port)),
                 fn () => SockAddr.toString (NetConn.peerAddr c));
      NetConn.close c;
      NetConn.closeListener l
    end

  val scenarios =
    [("echo", echo), ("half-close", halfClose), ("reset", reset), ("refused", refused),
     ("address in use", addressInUse), ("a read deadline in the past", pastDeadline),
     ("a deadline that passes mid-read", midRead), ("write back-pressure under a deadline", backPressure),
     ("close then use", closeThenUse), ("close wakes a pending read", closeWakes),
     ("datagram truncation", truncation), ("message too long", tooLong),
     ("loop cancellation", cancellation), ("buffers after return", buffers),
     ("happy eyeballs falls back", happyEyeballs)]

  val tests =
    Test.describe D.name
      (List.map (fn (name, f) =>
                   case D.skip name of
                     SOME why => Test.pending why (Test.it name (fn () => ()))
                   | NONE => Test.it name (fn () => D.run (fn () => f (D.fresh ()))))
                scenarios)
end

(* The system's driver on the loopback interface. *)
structure SyncV4 =
struct
  val name = "sync/127.0.0.1"
  type env = NetLoop.loop
  fun fresh () = NetDriver.using (NetDriver.sync, NetLoop.create)
  fun a _ = NetDriver.sync
  fun b _ = NetDriver.sync
  fun addrA _ = IpAddr.loopbackV4
  fun addrB _ = IpAddr.loopbackV4
  fun otherB _ = IpAddr.loopbackV6
  fun loop l = l
  fun runLoop l = NetLoop.run l
  fun meanwhile _ = ()
  fun run f = f ()
  fun skip "close wakes a pending read" =
        SOME "only another thread of control can close a socket while a read waits, and the sync driver runs one"
    | skip _ = NONE
end

structure SyncV6 =
struct
  open SyncV4
  val name = "sync/::1"
  fun addrA _ = IpAddr.loopbackV6
  fun addrB _ = IpAddr.loopbackV6
  fun otherB _ = IpAddr.loopbackV4
  val here =
    (NetConn.closeListener (NetDriver.using (NetDriver.sync, fn () => Tcp.listen (SockAddr.ip (IpAddr.loopbackV6, 0)))); true)
    handle NetError.Error _ => false
  fun skip name = if here then SyncV4.skip name else SOME "this machine has no ::1"
end

(* The system's driver in a program with fibers: a scenario runs in one, and
   another counts how often it has its turn meanwhile. *)
structure FibersV4 =
struct
  open SyncV4
  val name = "sync/127.0.0.1, in fibers"
  fun spawn (f : unit -> unit) = Fiber.spawn f
  val here = (ignore (spawn (fn () => ())); true) handle _ => false
  fun meanwhile (_, f) = ignore (spawn (fn () => (OS.Process.sleep (Time.fromMilliseconds 50); f ())))
  fun run f =
    let
      val over = ref NONE
      val w : unit Fiber.wait = Fiber.wait ()
      fun ticks () = if isSome (!over) then () else (OS.Process.sleep (Time.fromMilliseconds 1); ticks ())
    in
      ignore (spawn (fn () => ((f (); over := SOME NONE) handle e => over := SOME (SOME e); ignore (Fiber.unpark (w, ())))));
      ignore (spawn ticks);
      Fiber.park w;
      case !over of SOME (SOME e) => raise e | _ => ()
    end
  fun skip _ = if here then NONE else SOME "this machine runs no fibers"
end
structure FibersV6 =
struct
  open SyncV6
  val name = "sync/::1, in fibers"
  val meanwhile = FibersV4.meanwhile
  val run = FibersV4.run
  fun skip name = if not FibersV4.here then FibersV4.skip name else if SyncV6.here then NONE else SyncV6.skip name
end

(* The simulated driver: two hosts a millisecond or more apart. *)
structure SimV4 =
struct
  val name = "sim/ipv4"
  type env = {world : SimNet.world, a : SimNet.host, b : SimNet.host}
  val ip = valOf o IpAddr.fromString
  fun fresh () =
    let
      val w = SimNet.world {seed = 0w7, latency = (Time.fromMilliseconds 1, Time.fromMilliseconds 5), loss = 0.0,
                            reorder = 0.0, mtu = 1500}
    in
      {world = w, a = SimNet.host (w, {name = "a", addresses = [ip "10.0.0.1", ip "fd00::1"]}),
       b = SimNet.host (w, {name = "b", addresses = [ip "10.0.0.2", ip "fd00::2"]})}
    end
  fun a ({world, a, ...} : env) = SimNet.driver (world, a)
  fun b ({world, b, ...} : env) = SimNet.driver (world, b)
  fun addrA (_ : env) = ip "10.0.0.1"
  fun addrB (_ : env) = ip "10.0.0.2"
  fun otherB (_ : env) = ip "fd00::2"
  fun loop ({world, ...} : env) = SimNet.loop world
  fun runLoop ({world, ...} : env) = SimNet.run (world, fn () => ())
  fun meanwhile (env, f) = ignore (NetDriver.using (a env, fn () => NetLoop.after (loop env, Time.fromMilliseconds 50, f)))
  fun run f = f ()
  fun skip _ = NONE
end

structure SimV6 =
struct
  open SimV4
  val name = "sim/ipv6"
  fun addrA (_ : env) = ip "fd00::1"
  fun addrB (_ : env) = ip "fd00::2"
  fun otherB (_ : env) = ip "10.0.0.2"
end

structure ConformanceSyncV4 = Conformance (SyncV4)
structure ConformanceSyncV6 = Conformance (SyncV6)
structure ConformanceFibersV4 = Conformance (FibersV4)
structure ConformanceFibersV6 = Conformance (FibersV6)
structure ConformanceSimV4 = Conformance (SimV4)
structure ConformanceSimV6 = Conformance (SimV6)

structure ConformanceMain =
  Main (struct
          val name = "net/conformance"
          val tests = Test.describe "net/conformance"
                        [ConformanceSyncV4.tests, ConformanceSyncV6.tests, ConformanceFibersV4.tests, ConformanceFibersV6.tests,
                         ConformanceSimV4.tests, ConformanceSimV6.tests]
        end)
val () = ConformanceMain.main ()
