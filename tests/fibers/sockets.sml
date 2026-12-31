(* Sockets (net_accept, net_connect, net_recv, net_send, net_wait;
   runtime/prims.c): a fiber that waits for one waits alone, and gets what
   the call gives in place. All on the loopback interface. *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
fun why f = (f ()) handle OS.SysErr (_, SOME e) => "error " ^ OS.errorName e | OS.SysErr (_, NONE) => "an error"
(* two fibers that each write one thing and then read the other's: a call of
   the runtime between, so that of two workers' at least one sees both *)
fun met () = ignore ((_prim "fiber_stat" : int -> int) 0)
(* f in a fiber of its own, and what waits for what it gives *)
fun later f =
  let
    val got = ref NONE and who = ref NONE
    fun get () = case !got of SOME s => s | NONE => let val w = Fiber.wait () in who := SOME w; met (); case !got of SOME s => s | NONE => Fiber.park w end
  in
    ignore (Fiber.spawn (fn () => let val s = why f in got := SOME s; met (); case !who of SOME w => ignore (Fiber.unpark (w, s)) | NONE => () end));
    get
  end
fun result f = later f ()
structure S = Socket
fun home port = INetSock.toAddr (valOf (NetHostDB.fromString "127.0.0.1"), port)
fun listener () =
  let val l : S.passive INetSock.stream_sock = INetSock.TCP.socket ()
  in S.Ctl.setREUSEADDR (l, true); S.bind (l, home 0); S.listen (l, 64); (l, #2 (INetSock.fromAddr (S.Ctl.getSockName l))) end
fun client port = let val c : S.active INetSock.stream_sock = INetSock.TCP.socket () in S.connect (c, home port); c end
fun send (s, text) = S.sendVec (s, Word8VectorSlice.full (Byte.stringToBytes text))
fun recv (s, n) = Byte.bytesToString (S.recvVec (s, n))
fun recvAll (s, n) =
  let fun go (0, got) = String.concat (List.rev got) | go (n, got) = case recv (s, n) of "" => go (0, got) | t => go (n - size t, t :: got)
  in go (n, []) end

(* a server with a fiber a connection, and thirty clients at once *)
val (l, port) = listener ()
fun serve c = case recv (c, 100000) of "" => S.close c | s => (ignore (send (c, s)); serve c)
fun accepts 0 = ()
  | accepts n = let val (c, _) = S.accept l in ignore (Fiber.spawn (fn () => serve c)); accepts (n - 1) end
val accepted = later (fn () => (accepts 32; "every one"))
fun session i () =
  let
    val c = client port
    fun ask 0 = true
      | ask k = let val s = "session " ^ Int.toString i ^ " " ^ Int.toString k
                in ignore (send (c, s)); recvAll (c, size s) = s andalso ask (k - 1) end
  in Bool.toString (ask 5) before S.close c end
val all = List.map (fn i => later (session i)) (List.tabulate (30, fn i => i))
val () = say ("sessions: " ^ Bool.toString (List.all (fn get => get () = "true") all))

(* a hundred fibers wait at once, each for its own connection, and each is
   served, the last first *)
val () =
  let
    val (l, port) = listener ()
    val pairs = List.tabulate (100, fn _ => let val c = client port in (c, #1 (S.accept l)) end)
    val gets = List.map (fn (c, _) => later (fn () => recv (c, 100))) pairs
    val () = drain ()
    val held = stat outside
    val text = fn i => "to number " ^ Int.toString i
    val () = List.app (fn (i, (_, d)) => ignore (send (d, text i))) (List.rev (ListPair.zip (List.tabulate (100, fn i => i), pairs)))
    val got = ListPair.allEq (fn (i, get) => get () = text i) (List.tabulate (100, fn i => i), gets)
  in
    List.app (fn (c, d) => (S.close c; S.close d)) pairs; S.close l;
    say ("a hundred receive: " ^ Bool.toString got ^ ", " ^ Bool.toString (held >= 100) ^ " that they waited at once")
  end

(* more than the system holds of a stream, both ways at once *)
(* n bytes of a text said again and again, made of few objects *)
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
val big = 3000000
val () =
  let
    val c = client port
    val text = again (CharVector.tabulate (997, fn i => Char.chr (97 + (i div 11) mod 26)), big)
    val sent = later (fn () => Int.toString (send (c, text)))
    val back = recvAll (c, big)
  in S.close c; say ("a long one: " ^ sent () ^ " " ^ Bool.toString (back = text)) end

(* nobody listens; a connection that ends while a fiber reads; one that is
   closed while a fiber reads it, and while one accepts *)
val (l2, port2) = listener ()
val () = S.close l2
val () = say ("nobody there: " ^ result (fn () => (S.close (client port2); "connected")))
val () =
  let
    val c = client port
    val get = later (fn () => recv (c, 10))
    val () = drain ()
    val () = S.shutdown (c, S.NO_RECVS_OR_SENDS)
    val a = get ()
    val () = S.close c
    val (l3, port3) = listener ()
    val get = later (fn () => (ignore (S.accept l3); "accepted"))
    val () = drain ()
    val () = S.close l3
  in say ("over: " ^ Bool.toString (a = "") ^ ", closed: " ^ get ()) end

(* a wait with a time, and one that something comes to (net_wait) *)
val netWait = _prim "net_wait" : int * int * int -> int
val pairOf = _prim "net_socketpair" : int * int * int -> int list
val netSend = _prim "net_send" : int * string * int * int * int -> int
val netClose = _prim "net_close" : int -> int
val (a, b) = case pairOf (2, 0, 0) of [a, b] => (a, b) | l => (say ("WRONG: no pair " ^ Int.toString (length l)); (~1, ~1))
val () =
  let
    val start = Runtime.clock ()
    val none = result (fn () => Int.toString (netWait (a, 1, 20000)))
    val took = Time.>= (Time.- (Runtime.clock (), start), Time.fromMilliseconds 20)
    val get = later (fn () => Int.toString (netWait (a, 1, 1000000000)))
    val () = drain ()
    val held = stat outside
    val _ = netSend (b, "x", 0, 1, 0)
  in
    say ("ready: " ^ none ^ " " ^ Bool.toString took ^ ", " ^ get () ^ " " ^ Int.toString held);
    say ("at once: " ^ result (fn () => Int.toString (netWait (a, 1, ~1))) ^ " " ^ result (fn () => Int.toString (netWait (a, 2, 0))))
  end
(* on a socket that a wait has made non-blocking for the interface the next
   receive waits as well: by the primitive, since the structure Socket would
   wait itself where that answered that there is nothing yet *)
type bytes = _prim "bytearray"
val netRecv = _prim "net_recv" : int * bytes * int * int * int -> int
val room = (_prim "bytes_new" : int * int -> bytes) (8, 0)
fun twice (0, got) = String.concatWith " " (List.rev got)
  | twice (k, got) =
      let
        val get = later (fn () => Int.toString (netRecv (a, room, 0, 8, 0)))
        val () = drain ()
        val held = stat outside
        val _ = netSend (b, "late", 0, 4, 0)
      in twice (k - 1, get () ^ "/" ^ Int.toString held :: got) end
val () = say ("left: " ^ Int.toString (netRecv (a, room, 0, 8, 0)))   (* the byte that net_wait told of *)
val () = say ("again: " ^ twice (3, []))
val _ = (netClose a, netClose b)

(* a socket that the interface has made non-blocking for itself still waits
   for the program: in a foreign callback, say, but here by its options *)
val () =
  let
    val (l4, port4) = listener ()
    val c = client port4
    val (d, _) = S.accept l4
    val nb = Option.isSome (S.recvVecNB (d, 10))
    val get = later (fn () => recv (d, 10))
    val () = drain ()
    val _ = send (c, "late")
    val a = get ()
  in List.app S.close [c, d]; S.close l4; say ("by itself: " ^ Bool.toString nb ^ ", waited for: " ^ a) end
(* a client is connected before its server hears of it: the last accept may
   still wait, and a close would end it *)
val _ = accepted ()
val () = S.close l

(* a poller of either sort that is closed while a fiber waits for it, its
   number another's before the fiber runs again; one that is given a socket,
   and one that is given its first, as a fiber waits; and that a time holds
   which was begun before that *)
structure P = NetSys.Poller
val () =
  let
    val (a, b) = case pairOf (2, 0, 0) of [a, b] => (a, b) | _ => (~1, ~1)
    val (c, d) = case pairOf (2, 0, 0) of [c, d] => (c, d) | _ => (~1, ~1)
    fun waits (p, time) =
      later (fn () =>
        let
          val records = Word8Array.array (64, 0w0)
          val n = P.wait (p, records, Option.map Time.fromMilliseconds time)
        in if n < 0 then "error " ^ Int.toString n else Int.toString n ^ (if n = 1 then " of " ^ Int.toString (LargeWord.toInt (PackWord32Big.subArr (records, 0))) else "") end)
    fun has (p, h, token) = if P.control (p, h, NetSys.readable, token) = 0 then () else say "WRONG: no control"
    fun both portable =
      let
        val p = P.create portable
        val () = has (p, a, 1)
        val closed = waits (p, NONE) and too = waits (p, SOME 100000000)
        val () = drain ()
        val r = P.close p
        val q = P.create portable
        val () = has (q, c, 2)
        val _ = netSend (d, "x", 0, 1, 0)
        val s = "closed: " ^ Int.toString r ^ ", " ^ closed () ^ ", " ^ too () ^ (if p = q then ", its number again" else "")
        val () = ignore (P.close q)
        val p = P.create portable
        val start = Runtime.clock ()
        val first = waits (p, SOME 20000)
        val () = drain ()
        val () = has (p, a, 3)
        val () = drain ()
        val () = has (p, c, 4)
        val s = s ^ "; given: " ^ first ()
        val s = if Time.< (Time.- (Runtime.clock (), start), Time.fromMilliseconds 20000) then s else s ^ " as its time was over"
        val _ = netRecv (c, room, 0, 8, 0)
        val start = Runtime.clock ()
        val none = waits (p, SOME 60)
        val () = drain ()
        val () = has (p, c, 5)
        val none = none ()
        val took = Time.- (Runtime.clock (), start)
        val () = ignore (P.close p)
      in s ^ "; in time: " ^ none ^ " " ^ Bool.toString (Time.>= (took, Time.fromMilliseconds 60)) end
  in
    say ("a poller " ^ both false);
    say ("a list " ^ both true);
    List.app (ignore o netClose) [a, b, c, d]
  end
val () = drain ()
val () = say (Int.toString (stat live) ^ " fiber is left, " ^ Int.toString (stat outside) ^ " waits")
