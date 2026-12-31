(* A function that C calls back waits in place, whatever it waits for, and
   among several workers another may collect meanwhile (docs/runtime.md, In C):
   what it writes, and the bytes it receives into, lie in the heap and may
   have moved by then. C's qsort of two calls it once. A build without the
   foreign functions has nothing to show. Named libc.so.6, so for this system
   alone. *)
val there = RuneForeign.available ()
fun calling f =
  let
    open RuneForeign
    val libc = openLibrary "libc.so.6"
    val sort = prepare {symbol = symbol (libc, "qsort"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}
    val space = allocate 0w8
    val () = write (space, 0w0, "bbbbaaaa")
    val back = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0),
                         function = fn _ => (f (); Signed 0)}
  in fn () => ignore (invoke (sort, [Address (SOME space), Unsigned 0w2, Unsigned 0w4, Address (SOME back)])) end
fun times (0, _) = () | times (n, f) = (f (); times (n - 1, f))

(* two others allocate *)
val over = Atomic.new false
fun build (0, xs) = xs | build (n, xs) = build (n - 1, n :: xs)
fun busy () = if Atomic.get over then () else (ignore (List.length (build (1000, []))); busy ())
val () = List.app (fn _ => ignore (Fiber.spawn busy)) [1, 2]

val lines = 300 and length = 300
fun written () =
  let
    val path = OS.FileSys.tmpName ()
    val h = valOf ((_prim "file_open" : string * int -> int option) (path, 1))
    val n = ref 0
    fun line () =
      let val c = Char.chr (97 + !n mod 26)
      in
        n := !n + 1;
        ignore ((_prim "file_write" : int * string -> bool) (h, CharVector.tabulate (length, fn i => if i = length - 1 then #"\n" else c)))
      end
    val () = times (lines, calling line)
    val _ = (_prim "file_close" : int -> bool) h
    val f = TextIO.openIn path
    fun right (n, wrong) =
      case TextIO.inputLine f of
        NONE => (n, wrong)
      | SOME l => right (n + 1, if size l = length andalso CharVector.all (fn c => c = Char.chr (97 + n mod 26) orelse c = #"\n") l then wrong else wrong + 1)
    val r = right (0, 0)
  in TextIO.closeIn f; OS.FileSys.remove path; r end
val (n, wrong) = if there then written () else (lines, 0)
val () = print ("written: " ^ Int.toString n ^ " lines, " ^ Int.toString wrong ^ " wrong\n")

(* what a process sends a while later, on a socket that a fiber has connected *)
val spawn = _prim "posix_spawn" : string * string list * string list * int * int list -> int
fun fd s = SysWord.toInt (Posix.FileSys.fdToWord (valOf (Posix.FileSys.iodToFD (Socket.ioDesc s))))
fun received k =
  let
    val l : Socket.passive INetSock.stream_sock = INetSock.TCP.socket ()
    val () = Socket.bind (l, INetSock.toAddr (valOf (NetHostDB.fromString "127.0.0.1"), 0))
    val () = Socket.listen (l, 1)
    val c : Socket.active INetSock.stream_sock = INetSock.TCP.socket ()
    val () = Socket.connect (c, Socket.Ctl.getSockName l)
    val (s, _) = Socket.accept l
    val right = ref 0
    fun receive () =
      let
        val a = Word8Array.array (10, 0w0)
        val n = Socket.recvArr (c, Word8ArraySlice.full a)
        val v = Socket.recvVec (c, 100)
      in if n = 10 andalso Byte.bytesToString (Word8Array.vector a) = "0123456789" andalso Byte.bytesToString v = "abcdefghij" then right := !right + 1 else () end
    val call = calling receive
    fun once () =
      let val child = spawn ("/bin/sh", ["sh", "-c", "sleep 0.03; printf 0123456789; sleep 0.03; printf abcdefghij"], [], 0, [~1, fd s, ~1])
      in
        call ();
        ignore (Posix.Process.waitpid (Posix.Process.W_CHILD (Posix.Process.wordToPid (SysWord.fromInt child)), []))
      end
  in
    times (k, once);
    List.app Socket.close [c, s];
    Socket.close l;
    !right
  end
val times = 10
val () = print ("received: " ^ Int.toString (if there then received times else times) ^ " right of " ^ Int.toString times ^ "\n")
val () = Atomic.set (over, true)
