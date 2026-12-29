(* Receives that make a vector of what came (net_recv_vec, net_recvfrom_vec
   and posix_read; runtime/prims.c), by fibers that wait for it: what ends the
   wait beside the bytes, that nothing of what comes is lost or a stranger's,
   and that a fiber holds no buffer meanwhile. *)
val stat = _prim "fiber_stat" : int -> int
val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
exception Cut
fun why f = (f ()) handle OS.SysErr (_, SOME e) => "error " ^ OS.errorName e | OS.SysErr (_, NONE) => "an error" | SML90.Interrupt => "interrupted"
fun met () = ignore (stat 0)
(* f in a fiber of its own: the fiber, and what waits for what f gives *)
fun begun f =
  let
    val got = ref NONE and who = ref NONE
    fun get () = case !got of SOME s => s | NONE => let val w = Fiber.wait () in who := SOME w; met (); case !got of SOME s => s | NONE => Fiber.park w end
    val it = Fiber.spawn (fn () => let val s = why f in got := SOME s; met (); case !who of SOME w => ignore (Fiber.unpark (w, s)) | NONE => () end)
  in (it, get) end
fun later f = #2 (begun f)
(* until n operations wait outside *)
fun waits n = if stat outside < n then (Fiber.yield (); waits n) else ()
fun all (what, ok) = say (what ^ ": " ^ (if ok then "right" else "WRONG"))

structure S = Socket
val bytes = Byte.stringToBytes and text = Byte.bytesToString
fun pair () : S.active UnixSock.stream_sock * S.active UnixSock.stream_sock = UnixSock.Strm.socketPair ()
fun send (s, t) = ignore (S.sendVec (s, Word8VectorSlice.full (bytes t)))
fun recv (s, n) = text (S.recvVec (s, n))
fun udp () = let val s : INetSock.dgram_sock = INetSock.UDP.socket () in S.bind (s, INetSock.toAddr (valOf (NetHostDB.fromString "127.0.0.1"), 0)); s end
val out = udp ()
fun sendTo (s, t) = S.sendVecTo (out, S.Ctl.getSockName s, Word8VectorSlice.full (bytes t))
fun recvFrom (s, n) =
  let val (v, a) = S.recvVecFrom (s, n) in if S.sameAddr (a, S.Ctl.getSockName out) then text v else "WRONG address" end

(* an interrupt, at once and after a time, ends each sort of receive of each
   size, and what comes then is the next one's, whole *)
val sizes = [1, 10, 4096, 4097, 65536, 200000]
val {infd, outfd} = Posix.IO.pipe ()
val (a, b) = pair ()
val u = udp ()
fun ways n =
  [(fn () => recv (a, n), fn t => send (b, t)),
   (fn () => recvFrom (u, n), fn t => sendTo (u, t)),
   (fn () => text (Posix.IO.readVec (infd, n)), fn t => ignore (Posix.IO.writeVec (outfd, Word8VectorSlice.full (bytes t))))]
fun cut (receive, give) =
  let
    val (it, get) = begun receive
    val () = waits 1
    val () = Fiber.interrupt it
    val first = get ()
    val get = later (fn () =>
      let val me = Fiber.self () in
        ignore (Fiber.spawn (fn () => (OS.Process.sleep (Time.fromMilliseconds 2); Fiber.interrupt me)));
        receive ()
      end)
    val second = get ()
    val get = later receive
    val () = waits 1
    val () = give "x"
  in [first, second, get ()] = ["interrupted", "interrupted", "x"] end
val () = all ("cut short", List.all (fn n => List.all cut (ways n)) sizes)

(* what comes in pieces and in one, longer than a block of the runtime's *)
val long = CharVector.tabulate (50000, fn i => Char.chr (97 + (i div 7) mod 26))
fun whole n =
  let
    val get = later (fn () =>
      let fun go (0, got) = String.concat (List.rev got) | go (k, got) = let val t = recv (a, n) in if t = "" then "ended" else go (k - size t, t :: got) end
      in go (size long, []) end)
    val () = waits 1
  in send (b, long); get () = long end
val () = all ("a long one", List.all whole [1000, 4096, 5000, 65536, 200000])
fun datagram (n, t) =
  let val get = later (fn () => recvFrom (u, n)) val () = waits 1
  in sendTo (u, t); get () = (if size t > n then String.substring (t, 0, n) else t) end
val () = all ("datagrams", List.all datagram [(0, "gone"), (4, "cut short"), (5000, String.substring (long, 0, 5000)), (4096, String.substring (long, 0, 8000)), (65536, long), (200000, long), (10, "")])

(* a look leaves it there; one that need not wait; of urgent data, that there
   is none is an error, also where a fiber may wait *)
val look = {peek = true, oob = false}
val get = later (fn () => text (S.recvVec' (a, 100, look)) ^ " " ^ recv (a, 100))
val () = waits 1
val () = send (b, "twice")
val () = say ("looked at: " ^ get ())
fun shown NONE = "nothing" | shown (SOME v) = text v
val () = say ("at once: " ^ shown (S.recvVecNB (a, 100)) ^ ", " ^ shown (Option.map #1 (S.recvVecFromNB (u, 100))) ^ ", "
              ^ (send (b, "there"); shown (S.recvVecNB (a, 100))) ^ ", " ^ (sendTo (u, "here"); shown (Option.map #1 (S.recvVecFromNB (u, 100)))))
val () = say ("urgent: " ^ (if String.isPrefix "error" (later (fn () => text (S.recvVec' (a, 1, {peek = false, oob = true}))) ()) then "an error" else "WRONG"))

(* the end, an error, and a close while they wait *)
val get = later (fn () => recv (a, 10))
val () = waits 1
val () = S.close b
val () = say ("the end: \"" ^ get () ^ "\"")
val (c, d) = pair ()
val gets = [later (fn () => recv (c, 10)), later (fn () => recvFrom (u, 10))]
val () = waits 2
val () = (S.close c; S.close u; S.close d; S.close a)
val () = say ("closed: " ^ String.concatWith " " (List.map (fn get => get ()) gets))

(* Two fibers are ready at once. The first that runs closes what the second
   waited for and opens another, which has the number, and in which there is
   something: that is not the second's. `opened` gives something to receive
   from: what receives, what gives and what closes it. What a second got that it
   should not have is said, for that tells whose it was. *)
fun again (what, opened) =
  let
    val (goes, go, over) = opened ()
    val (receive, give, close) = opened ()
    val last = ref (fn () => ())
    val first = later (fn () =>
      let val _ = goes () val () = close () val (_, give, close) = opened () in give "another's"; last := close; "first" end)
    val () = waits 1
    val second = later receive
    val () = waits 2
    (* (the first may be through by then, on another worker) *)
    val () = (go "go"; give "its own" handle OS.SysErr _ => ())
    val _ = first ()
    val got = second ()
  in over (); !last (); say (what ^ ": " ^ (if got = "its own" orelse String.isPrefix "error" got then "right" else "WRONG: " ^ got)) end
(* (an array for each receive: on several workers both are filled at once) *)
fun into receive =
  let val room = Word8Array.array (100, 0w0) val n = receive (Word8ArraySlice.full room)
  in text (Word8ArraySlice.vector (Word8ArraySlice.slice (room, 0, SOME n))) end
fun datagrams receive () = let val s = udp () in (fn () => receive s, fn t => sendTo (s, t), fn () => S.close s) end
fun streams receive () = let val (a, b) = pair () in (fn () => receive a, fn t => send (b, t), fn () => (S.close a; S.close b)) end
val () = again ("another's datagram", datagrams (fn s => recvFrom (s, 100)))
val () = again ("and into an array", datagrams (fn s => into (fn room => #1 (S.recvArrFrom (s, room)))))
val () = again ("another's stream", streams (fn a => recv (a, 100)))
val () = again ("and into an array", streams (fn a => into (fn room => S.recvArr (a, room))))
val () = again ("another's pipe", fn () =>
  let
    val {infd, outfd} = Posix.IO.pipe ()
    val other = Posix.IO.dup infd   (* (so that who gives as the first closes never writes to a pipe without a reader, by which SIGPIPE ends the program) *)
  in (fn () => text (Posix.IO.readVec (infd, 100)), fn t => ignore (Posix.IO.writeVec (outfd, Word8VectorSlice.full (bytes t))),
      fn () => (Posix.IO.close infd; Posix.IO.close outfd; Posix.IO.close other)) end)

(* a hundred that wait for 65536 bytes hold a little each, in the heap *)
fun live () = (Runtime.collect (); #live (Runtime.stats ()))
val pairs = List.tabulate (50, fn _ => pair ())
val us = List.tabulate (50, fn _ => udp ())
val before' = live ()
val gets = List.map (fn (a, _) => later (fn () => recv (a, 65536))) pairs @ List.map (fn u => later (fn () => recvFrom (u, 65536))) us
val () = waits 100
val held = (live () - before') div 100
val () = List.app (fn (_, b) => send (b, "it")) pairs
val () = List.app (fn u => sendTo (u, "it")) us
val () = say ("a hundred: " ^ (if List.all (fn get => get () = "it") gets then "received" else "WRONG") ^ (if held < 4000 then ", and held no buffer" else ", WRONG: each held " ^ Int.toString held))
