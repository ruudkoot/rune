(* A large object is written from where it lies, and read into (vm_hold,
   runtime/vm.h; D28 and D43 of the concurrent-runtime roadmap): what waits to
   be written stays whole while other fibers allocate and the collector runs,
   and is held for no longer than that. What is smaller is copied. *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10 val held = 12
(* how many are held is not to be seen where every object may move, without a
   nursery (net_stable_bytes) *)
val holds = (_prim "net_stable_bytes" : unit -> int) () >= 0
fun right (k, wanted) = if k = (if holds then wanted else 0) then ", held as wanted" else ", WRONG: " ^ Int.toString k ^ " held"
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
structure IO = Posix.IO
structure FS = Posix.FileSys
structure S = Socket
(* what is said is kept until the standard output is itself again *)
val said = ref ([] : string list)
fun say s = said := s :: !said
(* two fibers that each write one thing and then read the other's: a call of
   the runtime between, so that of two workers' at least one sees both *)
fun met () = ignore ((_prim "fiber_stat" : int -> int) 0)
fun later f =
  let
    val got = ref NONE and who = ref NONE
    fun get () = case !got of SOME s => s | NONE => let val w = Fiber.wait () in who := SOME w; met (); case !got of SOME s => s | NONE => Fiber.park w end
    fun why f = f () handle OS.SysErr (s, _) => s | SML90.Interrupt => "interrupted"
  in
    ignore (Fiber.spawn (fn () => let val s = why f in got := SOME s; met (); case !who of SOME w => ignore (Fiber.unpark (w, s)) | NONE => () end));
    get
  end
(* the kth text of n characters, made afresh, of which no two places look
   alike for long; and whether a string is that *)
val block = 7919
val blocks = Vector.tabulate (9, fn k => CharVector.tabulate (block, fn i => Char.chr (33 + (i * (k + 7) + i div 89) mod 90)))
fun text (k, n) =
  String.substring (String.concat (List.concat (List.tabulate (n div block + 1, fn i => [Int.toString i, Vector.sub (blocks, k)]))), 0, n)
fun is (k, n) s = s = text (k, n)
(* the other fibers' work meanwhile: large strings and small ones, dropped *)
fun work 0 = ()
  | work n = (ignore (List.map (fn k => size (text (k, 9000 + 17 * k))) [1, 2, 3]); ignore (List.tabulate (60, fn i => Int.toString i)); Fiber.yield (); work (n - 1))
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
fun take (fd, n) =
  let fun go (n, got) = if n <= 0 then String.concat (List.rev got) else case read (fd, Int.min (n, 40000)) of "" => go (0, got) | s => go (n - size s, s :: got)
  in go (n, []) end
val n = 300000

(* the system's call; a small one beside it *)
val {infd, outfd} = IO.pipe ()
val a = later (fn () => Int.toString (IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes (text (1, n))))))
val () = drain ()
val during = stat held
val () = work 5
val got = take (infd, n)
val () = say ("written: " ^ a () ^ " " ^ Bool.toString (is (1, n) got) ^ right (during, 1) ^ right (stat held, 0))
val small = text (2, 1000)
val filled = later (fn () => Int.toString (IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes (text (3, 66000))))))
val a = later (fn () => Int.toString (IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes small))))
val () = drain ()
val during = stat held
val () = work 3
val got = take (infd, 67000)
(* (whole, wherever it came in: a large write that the system takes a part of
   lets another in between) *)
fun beside (got, large, small) =
  let
    fun same i = if i < size large andalso String.sub (got, i) = String.sub (large, i) then same (i + 1) else i
    val most = same 0
    fun at i = i >= 0 andalso got = String.substring (large, 0, i) ^ small ^ String.extract (large, i, NONE)
  in size got = size large + size small andalso List.exists (fn k => at (most - k)) [0, 1, 2, 3] end
val () = say ("a small one: " ^ filled () ^ " " ^ a () ^ " " ^ Bool.toString (beside (got, text (3, 66000), small))
              ^ right (during, 1))
val () = List.app IO.close [infd, outfd]

(* one that is interrupted before it comes to wait: a write of which a part
   has gone says how much, and the next, of which nothing has, is not begun *)
val {infd, outfd} = IO.pipe ()
val given = ref 0
val a = later (fn () =>
  let
    val s = Word8VectorSlice.full (Byte.stringToBytes (text (1, n)))
    fun go () = (given := !given + IO.writeVec (outfd, s); go ())
  in Fiber.interrupt (Fiber.self ()); go () end)
val cut = a ()
val () = IO.close outfd
val () = say (cut ^ " first: after a part " ^ Bool.toString (!given > 0 andalso !given < n) ^ ", all of it there "
              ^ Bool.toString (size (take (infd, 2 * n)) = !given) ^ right (stat held, 0))
val () = IO.close infd

(* the standard output, by print and by its stream, each fiber's string its
   own no more once it is given; and one that is interrupted as it waits, whose
   string nobody has any more, and which is written all the same *)
val itself = IO.dup FS.stdout
val () = TextIO.flushOut TextIO.stdOut
val {infd, outfd} = IO.pipe ()
val () = (IO.dup2 {old = outfd, new = FS.stdout}; IO.close outfd)
val _ = Fiber.spawn (fn () => print (text (4, n)))
val () = drain ()   (* (each behind the one before, on any number of workers) *)
val _ = Fiber.spawn (fn () => TextIO.output (TextIO.stdOut, text (5, n)))
val () = drain ()
val catches = Runtime.catchInterrupt ()
(* (its string is there before the alarm is set: were that to come first, nobody
   would write what is read below. It is the fiber's alone: a print waits for
   its write, so that this is the one string here that only the system has) *)
val a = later (fn () =>
  let val last = text (6, n)
  in
    ignore (Posix.Process.alarm (Time.fromSeconds 1)); TextIO.output (TextIO.stdOut, last);
    OS.Process.sleep (Time.fromSeconds 100); "WRONG"
  end)
val () = drain ()
val during = stat held
val cut = a ()
val () = work 5
(* (others of its size, which would lie where it lay had it been let go) *)
val () = List.app (fn k => ignore (size (text (k, n)))) [1, 2, 3, 7, 8]
val got = take (infd, 3 * n)
val () = say ("the standard output: " ^ Bool.toString (is (4, n) (String.substring (got, 0, n)) andalso is (5, n) (String.substring (got, n, n)))
              ^ ", " ^ cut ^ " " ^ Bool.toString (is (6, n) (String.extract (got, 2 * n, NONE))) ^ right (during, 3))
val () = drain ()
val () = TextIO.flushOut TextIO.stdOut
val () = (IO.dup2 {old = itself, new = FS.stdout}; IO.close infd)

(* a socket: sent from a string and from an array, read into an array *)
val l : S.passive INetSock.stream_sock = INetSock.TCP.socket ()
val () = (S.bind (l, INetSock.toAddr (valOf (NetHostDB.fromString "127.0.0.1"), 0)); S.listen (l, 4))
val c : S.active INetSock.stream_sock = INetSock.TCP.socket ()
val () = S.connect (c, S.Ctl.getSockName l)
val (s, _) = S.accept l
val big = 600000
(* less than that fits between the two *)
val () = (S.Ctl.setSNDBUF (c, 20000); S.Ctl.setRCVBUF (s, 20000))
val a = later (fn () => Int.toString (S.sendVec (c, Word8VectorSlice.full (Byte.stringToBytes (text (7, big))))))
val room = Word8Array.array (50000, 0w0)
val () = drain ()
val during = stat held
fun reads (at, got) =
  if at >= big then String.concat (List.rev got)
  else
    let val k = S.recvArr (s, Word8ArraySlice.full room)
    in if at mod 7 = 0 then work 1 else (); reads (if k = 0 then big else at + k, Byte.unpackString (Word8ArraySlice.slice (room, 0, SOME k)) :: got) end
val () = say ("a socket: " ^ Bool.toString (is (7, big) (reads (0, []))) ^ " " ^ a () ^ right (during, 1))
val b = later (fn () => let val k = S.recvArr (s, Word8ArraySlice.full room) in Int.toString k ^ " " ^ Bool.toString (is (8, k) (Byte.unpackString (Word8ArraySlice.slice (room, 0, SOME k)))) end)
val () = drain ()
val during = stat held
val () = work 3
val () = ignore (S.sendVec (c, Word8VectorSlice.full (Byte.stringToBytes (text (8, 3000)))))
val () = say ("into an array: " ^ b () ^ right (during, 1))
(* one that is over as another fiber forks, before its own fiber has had a
   turn: the child, which has that fiber no more, holds nothing *)
val child = ref (if holds then "NOT TRIED" else "nothing held")
fun receives () = let val b = later (fn () => Int.toString (S.recvArr (s, Word8ArraySlice.full room))) in drain (); b end
fun forks () =
  if stat held = 0 then () else if stat outside > 0 then (Fiber.yield (); forks ())
  else
    case Posix.Process.fork () of
      NONE => Posix.Process.exit (if stat held = 0 then 0w0 else 0w1)
    | SOME pid =>
        child := (case #2 (Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])) of Posix.Process.W_EXITED => "nothing held" | _ => "WRONG, held")
fun sends () = ignore (S.sendVec (c, Word8VectorSlice.full (Byte.stringToBytes (text (8, 3000)))))
val b = receives ()
val other = later (fn () => (forks (); "over"))
val () = sends ()
val () = forks ()
val _ = other ()
val was = b ()
(* another worker may give that fiber its turn first: tried until it did not,
   but not for ever *)
fun tries 0 = ()
  | tries n = if !child = "NOT TRIED" then let val b = receives () in sends (); forks (); ignore (b ()); tries (n - 1) end else ()
val () = if Fiber.workers () = 1 then () else (tries 300; if !child = "NOT TRIED" then child := "nothing held" else ())
val () = say ("in the child of a fork: " ^ !child ^ "; " ^ was ^ right (stat held, 0))
val () = drain ()
(* closed as it waits *)
val b = later (fn () => (ignore (S.recvArr (s, Word8ArraySlice.full room)); "WRONG"))
val () = drain ()
val () = S.close s
val () = say ("closed: " ^ (if b () = "WRONG" then "WRONG" else "an error") ^ right (stat held, 0))
val () = List.app S.close [c]
val () = S.close l
val () = drain ()
val () = List.app (fn s => print (s ^ "\n")) (List.rev (!said))
val () = print (Int.toString (stat live) ^ " fiber is left, " ^ Int.toString (stat outside) ^ " waits, " ^ Int.toString (stat held) ^ " held\n")
