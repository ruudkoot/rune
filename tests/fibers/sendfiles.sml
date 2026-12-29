(* The system's copy of a file to a socket (net_sendfile) waits for who
   receives, and the other fibers run meanwhile (docs/runtime.md, What fibers
   wait for outside). One that is interrupted says how much went by then, and
   where nothing went it is raised at once. To the program the socket is what
   it was. *)
exception Cut
structure S = Socket
structure FS = Posix.FileSys
fun say s = print (s ^ "\n")
fun nap ms = OS.Process.sleep (Time.fromMilliseconds (Int.toLarge ms))
fun begun f =
  let
    val said = Atomic.new NONE
    fun get () = case Atomic.get said of SOME s => s | NONE => (nap 1; get ())
  in ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (fn () => Atomic.set (said, SOME (f () handle Cut => "cut")), Fail "blocked"), said, get) end
val interrupt = _prim "fiber_interrupt" : unit ref * exn -> unit
fun turns 0 = () | turns n = (nap 1; turns (n - 1))
fun number s = SysWord.toInt (FS.fdToWord (valOf (FS.iodToFD (S.ioDesc s))))
fun pair () : S.active UnixSock.stream_sock * S.active UnixSock.stream_sock = UnixSock.Strm.socketPair ()
fun send (s, t) = ignore (S.sendVec (s, Word8VectorSlice.full (Byte.stringToBytes t)))
fun receive (s, n) =
  let fun more (0, got) = String.concat (List.rev got)
        | more (n, got) = case Byte.bytesToString (S.recvVec (s, Int.min (n, 65536))) of
                            "" => String.concat (List.rev got) | t => more (n - size t, t :: got)
  in more (n, []) end
fun right b = if b then "right" else "WRONG"

val path = "sendfiles.file"
val dots = CharVector.tabulate (9990, fn _ => #".")
val text = String.concat (List.concat (List.tabulate (300, fn i => [dots, StringCvt.padLeft #"0" 9 (Int.toString i), "\n"])))
val () = let val f = TextIO.openOut path in TextIO.output (f, text); TextIO.closeOut f end
val file = FS.openf (path, FS.O_RDONLY, FS.O.flags [])
val copy = _prim "net_sendfile" : int * int * int * int -> int
fun sent (s, at, n) = copy (number s, SysWord.toInt (FS.fdToWord file), at, n)

val (a, b) = pair ()
val () =
  let
    val (_, said, get) = begun (fn () => Int.toString (sent (a, 0, size text)))
    val () = turns 5
    val early = Option.isSome (Atomic.get said)
    val got = receive (b, size text)
  in say ("all of it: " ^ get () ^ ", " ^ right (got = text andalso not early)) end
val () =
  let val k = sent (a, size text - 10, 1000)
  in say ("past its end: " ^ Int.toString k ^ ", " ^ Int.toString (sent (a, size text, 1000)) ^ ", " ^ right (receive (b, 10) = "000000299\n")) end

(* interrupted once some has gone: that many bytes, and the interrupt after it *)
val () =
  let
    val went = Atomic.new ~1
    val (f, _, get) = begun (fn () => (Atomic.set (went, sent (a, 0, size text)); nap 100000; "WRONG"))
    val () = turns 5
    val () = interrupt (f, Cut)
    val s = get ()
    val k = Atomic.get went
    val _ = begun (fn () => (send (a, "end"); ""))
  in say ("interrupted: " ^ s ^ ", " ^ right (k > 0 andalso k < size text andalso receive (b, k + 3) = String.substring (text, 0, k) ^ "end")) end

(* a socket that takes nothing *)
fun fill (s, n) =
  case S.sendVecNB (s, Word8VectorSlice.full (Byte.stringToBytes dots)) of
    NONE => n | SOME k => fill (s, n + k)
val full = fill (a, 0)
val () =
  let
    val (f, _, get) = begun (fn () => Int.toString (sent (a, 0, size text)))
    val () = turns 5
    val () = interrupt (f, Cut)
    val s = get ()
    val waits = (_prim "net_nonblocking" : int * int -> int) (number a, ~1) = 0
    val (_, _, said) = begun (fn () => (send (a, "end"); "sent"))
    val got = receive (b, full + 3)
  in say ("nothing went: " ^ s ^ ", " ^ said () ^ ", " ^ right (waits andalso String.isSuffix ".end" got)) end
val () =
  let
    val _ = fill (a, 0)
    val (_, _, get) = begun (fn () => if sent (a, 0, size text) < 0 then "refused" else "WRONG")
    val () = turns 5
  in S.close a; say ("closed: " ^ get ()) end
val () = (S.close b; Posix.IO.close file; OS.FileSys.remove path)
