(* E2 of docs/plans/lib/net.md: how a wait of NetSys's poller costs with
   idle sockets beside one that is ready, for epoll (Linux's default) and
   poll (the portable mode, which Windows's WSAPoll is like): for each
   count, the microseconds of a round of one byte written, waited for and
   read, over 2000 rounds. A benchmark, not a test: run it by hand,
     bin/rune tests/lib/net/bench/readiness.sml -o /tmp/r.rbc && bin/runevm /tmp/r.rbc
   and read its table. *)
val rounds = 2000
val one = Word8VectorSlice.full (Word8Vector.fromList [0w1])
val buf = Word8Array.array (1, 0w0)
val records = Word8Array.array (8 * 64, 0w0)

fun pairs n = List.tabulate (n, fn _ => NetSys.socketPair (NetSys.unix, NetSys.stream, true))

fun measure (portable, idle) =
  let
    val p = NetSys.Poller.create portable
    val sleepers = pairs idle
    val () = List.app (fn (a, _) => ignore (NetSys.Poller.control (p, a, NetSys.readable, a))) sleepers
    val (x, y) = NetSys.socketPair (NetSys.unix, NetSys.stream, true)
    val _ = NetSys.Poller.control (p, y, NetSys.readable, y)
    val t0 = Time.now ()
    fun go 0 = ()
      | go k =
          (ignore (NetSys.send (x, one, 0));
           ignore (NetSys.Poller.wait (p, records, SOME (Time.fromSeconds 1)));
           ignore (NetSys.recv (y, Word8ArraySlice.full buf, 0));
           go (k - 1))
    val () = go rounds
    val us = Time.toMicroseconds (Time.- (Time.now (), t0))
  in
    List.app (fn (a, b) => (ignore (NetSys.close a); ignore (NetSys.close b))) ((x, y) :: sleepers);
    ignore (NetSys.Poller.close p);
    Real.fromLargeInt us / Real.fromInt rounds
  end

val () = print "idle sockets   epoll (us/round)   poll (us/round)\n"
val () = List.app (fn n =>
                     print (StringCvt.padLeft #" " 12 (Int.toString n) ^ "   "
                            ^ StringCvt.padLeft #" " 16 (Real.fmt (StringCvt.FIX (SOME 2)) (measure (false, n))) ^ "   "
                            ^ StringCvt.padLeft #" " 15 (Real.fmt (StringCvt.FIX (SOME 2)) (measure (true, n))) ^ "\n"))
                  [10, 100, 1000, 10000]
