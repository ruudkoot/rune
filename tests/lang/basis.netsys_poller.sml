(* NetSys.Poller: sockets waited on together, with the system's best set
   and the portable one: nothing ready within the limit, readiness by
   token, a socket watched for writing, forgetting one, and the records'
   layout; and NetSys.wait on one socket. *)
fun check (what, r) = NetSys.check (what, r)
fun show (what, b) = print (what ^ ": " ^ Bool.toString b ^ "\n")
val second = SOME (Time.fromSeconds 10)
val records = Word8Array.array (8 * 16, 0w0)
fun record i = (LargeWord.toInt (PackWord32Big.subArr (records, 2 * i)), LargeWord.toInt (PackWord32Big.subArr (records, 2 * i + 1)))
fun bytes s = Word8VectorSlice.full (Byte.stringToBytes s)
val buffer = Word8Array.array (32, 0w0)

fun round portable =
  let
    val (a, b) = NetSys.socketPair (NetSys.unix, NetSys.stream, true)
    val (c, d) = NetSys.socketPair (NetSys.unix, NetSys.stream, true)
    val p = check ("create", NetSys.Poller.create portable)
    val _ = check ("control", NetSys.Poller.control (p, b, NetSys.readable, 11))
    val _ = check ("control", NetSys.Poller.control (p, d, NetSys.readable, 22))
    val none = check ("wait", NetSys.Poller.wait (p, records, SOME (Time.fromMilliseconds 30)))
    val _ = check ("send", NetSys.send (c, bytes "x", 0))
    val one = check ("wait", NetSys.Poller.wait (p, records, second))
    val (token, events) = record 0
    val _ = check ("send", NetSys.send (a, bytes "y", 0))
    val two = check ("wait", NetSys.Poller.wait (p, records, second))
    val tokens = List.tabulate (two, fn i => #1 (record i))
    (* level-triggered: still ready until read *)
    val still = check ("wait", NetSys.Poller.wait (p, records, SOME (Time.fromMilliseconds 30)))
    val _ = check ("recv", NetSys.recv (b, Word8ArraySlice.full buffer, 0))
    val _ = check ("recv", NetSys.recv (d, Word8ArraySlice.full buffer, 0))
    val drained = check ("wait", NetSys.Poller.wait (p, records, SOME (Time.fromMilliseconds 30)))
    val _ = check ("control", NetSys.Poller.control (p, b, NetSys.readable + NetSys.writable, 11))
    val writable = check ("wait", NetSys.Poller.wait (p, records, second))
    val (wt, we) = record 0
    val _ = check ("forget", NetSys.Poller.control (p, b, 0, 11))
    val forgotten = check ("wait", NetSys.Poller.wait (p, records, SOME (Time.fromMilliseconds 30)))
    val _ = check ("close", NetSys.close a)
    val _ = check ("control", NetSys.Poller.control (p, b, NetSys.readable, 33))
    val hung = check ("wait", NetSys.Poller.wait (p, records, second))
    val (ht, he) = record 0
  in
    show ("nothing ready within the limit", none = 0);
    show ("one ready, by its token", one = 1 andalso token = 22 andalso events mod 2 = 1);
    show ("two ready", two = 2 andalso List.exists (fn t => t = 11) tokens andalso List.exists (fn t => t = 22) tokens);
    show ("still ready until read", still = 2);
    show ("nothing once read", drained = 0);
    show ("watched for writing", writable = 1 andalso wt = 11 andalso (we div 2) mod 2 = 1);
    show ("forgotten", forgotten = 0);
    show ("the other end closed: readable", hung = 1 andalso ht = 33 andalso he mod 2 = 1);
    List.app (fn h => ignore (NetSys.close h)) [b, c, d];
    ignore (check ("close", NetSys.Poller.close p));
    show ("a closed poller", NetSys.Poller.wait (p, records, SOME Time.zeroTime) < 0)
  end

val () = print "the system's set:\n"
val () = round false
val () = print "the portable set:\n"
val () = round true
val () = show ("the portable set is poll or WSAPoll",
               let val p = check ("create", NetSys.Poller.create true)
                   val b = NetSys.Poller.backend p
               in ignore (NetSys.Poller.close p); b = "poll" orelse b = "wsapoll" end)

val (a, b) = NetSys.socketPair (NetSys.unix, NetSys.stream, true)
val () = show ("wait: nothing within the limit", NetSys.wait (b, NetSys.readable, SOME (Time.fromMilliseconds 20)) = 0)
val () = show ("wait: writable at once", NetSys.wait (b, NetSys.writable, SOME Time.zeroTime) = NetSys.writable)
val _ = check ("send", NetSys.send (a, bytes "z", 0))
val () = show ("wait: readable", NetSys.wait (b, NetSys.readable, NONE) = NetSys.readable)
val () = List.app (fn h => ignore (NetSys.close h)) [a, b]
