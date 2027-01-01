(* What waits for one of several things, or for what a helper thread does
   (runtime/fiber.c, fiber_waits_any; runtime/prims.c, asks): OS.IO.poll,
   the pollers of NetSys, datagrams, commands, children and names. Whoever
   waits waits alone, and gets what the call gives in place. *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
fun why f = (f ()) handle OS.SysErr (_, SOME e) => "error " ^ OS.errorName e | OS.SysErr (_, NONE) => "an error"
                        | SML90.Interrupt => "interrupted"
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
structure IO = Posix.IO
structure FS = Posix.FileSys
structure P = Posix.Process
structure S = Socket
val ms = Time.fromMilliseconds
fun slice s = Word8VectorSlice.full (Byte.stringToBytes s)
fun write (fd, s) = ignore (IO.writeVec (fd, slice s))
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
(* what f gives, and whether it took from a to b milliseconds *)
fun within (a, b) f =
  let val t = Runtime.clock () val s = f () val d = Time.- (Runtime.clock (), t)
  in s ^ (if Time.< (d, ms a) then " too soon" else if Time.> (d, ms b) then " late: " ^ Time.fmt 3 d else " in time") end
val catches = Runtime.catchInterrupt ()

(* ---- OS.IO.poll *)
fun desc fd = valOf (OS.IO.pollDesc (FS.fdToIOD fd))
fun poll (fds, time) =
  let
    val infos = OS.IO.poll (List.map (OS.IO.pollIn o desc) fds, time)
    fun is fd i = OS.IO.compare (OS.IO.pollToIODesc (OS.IO.infoToPollDesc i), FS.fdToIOD fd) = EQUAL
    fun at (_, []) = ""
      | at (k, fd :: r) = (if List.exists (is fd) infos then Int.toString k else "") ^ at (k + 1, r)
  in "[" ^ at (0, fds) ^ "]" end
val pipes = List.tabulate (5, fn _ => IO.pipe ())
val ins = List.map #infd pipes and outs = List.map #outfd pipes
fun out k = List.nth (outs, k)
val a = later (fn () => poll (ins, NONE))
val b = later (fn () => poll ([List.nth (ins, 4), List.nth (ins, 3)], SOME (Time.fromSeconds 100000)))
val c = later (fn () => within (90, 5000) (fn () => poll (ins, SOME (ms 100))))
val () = drain ()
val () = say ("polls wait: " ^ Int.toString (stat outside))
val () = say ("a time: " ^ c ())
val () = write (out 1, "x")
val () = say ("the second: " ^ a ())
val () = write (out 3, "y")
val () = say ("the last: " ^ b ())
val () = say ("both at once: " ^ poll (ins, NONE) ^ poll (ins, SOME Time.zeroTime) ^ poll (List.take (ins, 1), SOME Time.zeroTime))
val () = List.app (fn k => ignore (read (List.nth (ins, k), 10))) [1, 3]
val () = say ("nothing but a time: " ^ within (50, 5000) (fn () => poll ([], SOME (ms 60))))
(* six seconds, and the interrupt after one of them *)
val a = later (fn () => within (900, 4000) (fn () => (ignore (P.alarm (Time.fromSeconds 1)); why (fn () => poll (ins, SOME (Time.fromSeconds 6))))))
val () = say ("cut: " ^ a ())
(* more than one fiber at one pipe: who finds nothing left waits on *)
val a = later (fn () => (ignore (poll ([hd ins], NONE)); read (hd ins, 1)))
val b = later (fn () => (ignore (poll ([hd ins], NONE)); read (hd ins, 1)))
val () = drain ()
val () = write (hd outs, "1")
val () = drain ()
val () = write (hd outs, "2")
val () = say ("two at one: " ^ (case Int.compare (valOf (Int.fromString (a ())), valOf (Int.fromString (b ()))) of EQUAL => "WRONG" | _ => "each has one"))
(* closed while it is polled *)
val a = later (fn () => poll (ins, SOME (Time.fromSeconds 100000)))
val () = drain ()
val () = IO.close (List.nth (ins, 2))
val () = say ("closed: " ^ a ())
(* at its end, and asked for nothing that this ends: beside it the others are
   waited for, and nobody looks at it over and over *)
val {infd = gone, outfd = other} = IO.pipe ()
val a = later (fn () =>
  let
    val t = Timer.startCPUTimer ()
    val asked = [desc gone, OS.IO.pollPri (desc gone), OS.IO.pollIn (desc (hd ins))]
    val s = within (290, 5000) (fn () => "[" ^ Int.toString (length (OS.IO.poll (asked, SOME (ms 300)))) ^ "]")
    val {usr, sys} = Timer.checkCPUTimer t
  in s ^ (if Time.< (Time.+ (usr, sys), ms 200) then "" else ", busy") ^ ", [" ^ Int.toString (length (OS.IO.poll (asked, NONE))) ^ "]" end)
val () = drain ()
val () = (IO.close other; OS.Process.sleep (ms 400); write (hd outs, "z"))
val () = say ("at its end: " ^ a ())
val () = (List.app IO.close outs; IO.close gone; List.app (fn k => IO.close (List.nth (ins, k))) [0, 1, 3, 4])

(* ---- datagrams *)
fun home port = INetSock.toAddr (valOf (NetHostDB.fromString "127.0.0.1"), port)
fun udp () = let val s : INetSock.dgram_sock = INetSock.UDP.socket () in S.bind (s, home 0); (s, #2 (INetSock.fromAddr (S.Ctl.getSockName s))) end
val (r, port) = udp ()
val (t, from) = udp ()
fun next s = let val (v, a) = S.recvVecFrom (s, 100) in Byte.bytesToString v ^ (if #2 (INetSock.fromAddr a) = from then " of the other" else " WRONG") end
val a = later (fn () => next r)
val b = later (fn () => next r)
val () = drain ()
val () = say ("datagrams wait: " ^ Int.toString (stat outside))
val () = List.app (fn s => ignore (S.sendVecTo (t, home port, slice s))) ["one", "two"]
val () = say ("datagrams: " ^ a () ^ ", " ^ b ())
(* one that is closed as a fiber waits, and its number another's by the time
   that the fiber runs: the other's datagram is not its *)
val a = later (fn () => next r)
val () = drain ()
val () = S.close r
val (r, port) = udp ()
val () = ignore (S.sendVecTo (t, home port, slice "another's"))
val () = say ("a closed one: " ^ a () ^ ", then: " ^ next r)

(* ---- a poller, which lib/net's loops and sleeps wait in *)
val p = NetSys.Poller.create false
fun waits p (time, n) =
  let
    val records = Word8Array.array (8 * n, 0w0)
    val k = NetSys.Poller.wait (p, records, time)
    fun token i = Int.toString (LargeWord.toInt (PackWord32Big.subArr (records, 2 * i)))
  in String.concatWith "+" (Int.toString k :: List.tabulate (Int.max (k, 0), token)) end
val q = NetSys.Poller.create true
val (one, other) = NetSys.socketPair (NetSys.unix, NetSys.stream, true)
val (two, _) = NetSys.socketPair (NetSys.unix, NetSys.stream, true)
val () = List.app (fn x => (ignore (NetSys.Poller.control (x, one, NetSys.readable, 7)); ignore (NetSys.Poller.control (x, two, NetSys.readable, 8)))) [p, q]
val () = say ("pollers: " ^ within (90, 5000) (fn () => waits p (SOME (ms 100), 8)) ^ ", " ^ within (90, 5000) (fn () => waits q (SOME (ms 100), 8)))
val a = later (fn () => waits p (NONE, 8))
val b = later (fn () => waits q (NONE, 8))
val () = drain ()
val () = ignore (NetSys.send (other, slice "x", 0))
val () = say ("a socket of theirs: " ^ a () ^ " " ^ b ())
val () = List.app (fn x => ignore (NetSys.Poller.close x)) [p, q]

(* a listener of the Unix domain whose queue is full, of which nothing says
   when it no longer is: the connect is tried again until it is not *)
val path = OS.FileSys.tmpName ()
val () = OS.FileSys.remove path
val l : S.passive UnixSock.stream_sock = UnixSock.Strm.socket ()
val () = (S.bind (l, UnixSock.toAddr path); S.listen (l, 0))
fun connects () = let val c : S.active UnixSock.stream_sock = UnixSock.Strm.socket () in S.connect (c, UnixSock.toAddr path); c end
val first = connects ()
val a = later (fn () => (S.close (connects ()); "connected"))
val () = drain ()
val held = stat outside
val () = (OS.Process.sleep (ms 20); S.close (#1 (S.accept l)))
val () = say ("a full queue: " ^ Int.toString held ^ ", " ^ within (0, 5000) a)
val () = (S.close (#1 (S.accept l)); S.close first; S.close l; OS.FileSys.remove path)

(* ---- commands, children and names, two at once *)
val order = ref ""
fun command (k, c) = later (fn () => let val s = if OS.Process.isSuccess (OS.Process.system c) then "success" else "failure" in order := !order ^ k; s end)
val a = command ("a", "sleep 2")
val b = command ("b", "exit 3")
val () = say ("commands: " ^ a () ^ " " ^ b () ^ ", in the order " ^ !order)
(* one whose fiber has an interrupt waiting is not begun *)
val a = later (fn () => (Fiber.interrupt (Fiber.self ()); ignore (OS.Process.system "echo WRONG"); "WRONG"))
val () = say ("a command after an interrupt: " ^ a ())
val a = later (fn () =>
  let
    val proc : (TextIO.instream, TextIO.outstream) Unix.proc = Unix.execute ("/bin/sh", ["-c", "read x; echo $x; read y; exit 4"])
    val (i, out) = Unix.streamsOf proc
    val () = (TextIO.output (out, "said\n"); TextIO.flushOut out)
    val s = valOf (TextIO.inputLine i)
    val () = (TextIO.output (out, "and more\n"); TextIO.closeOut out)
  in
    case Unix.fromStatus (Unix.reap proc) of
      Unix.W_EXITSTATUS w => String.toString s ^ " " ^ Word8.toString w
    | _ => "WRONG"
  end)
val () = say ("a child: " ^ a ())
val a = later (fn () => case NetHostDB.getByName "localhost" of SOME e => NetHostDB.toString (NetHostDB.addr e) | NONE => "none")
val b = later (fn () => case NetHostDB.getByAddr (valOf (NetHostDB.fromString "127.0.0.1")) of SOME _ => "some" | NONE => "none")
val () = say ("names: " ^ a () ^ " " ^ b ())
val () = drain ()
val () = say (Int.toString (stat live) ^ " fiber is left, " ^ Int.toString (stat outside) ^ " waits")
