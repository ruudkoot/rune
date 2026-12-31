(* The open of a pipe that has a name waits for who opens its other end, which
   may be another fiber of the same worker: the open is a helper's then, and
   the others run (docs/runtime.md, What fibers wait for outside). Of a file
   an open is what it is without fibers. *)
exception Io = IO.Io
structure IO = Posix.IO
structure FS = Posix.FileSys
fun say s = print (s ^ "\n")
fun upto n = List.tabulate (n, fn i => i)
fun name i = "namedpipes." ^ Int.toString i
fun pipe i = FS.mkfifo (name i, FS.S.irwxu)
fun gone i = OS.FileSys.remove (name i)
fun openf (path, mode) = FS.openf (path, mode, FS.O.flags [])
fun why f = (f ()) handle OS.SysErr (_, SOME e) => "error " ^ OS.errorName e | OS.SysErr (_, NONE) => "an error"
fun nap ms = OS.Process.sleep (Time.fromMilliseconds (Int.toLarge ms))
(* f in a fiber of its own: what waits for what it gives *)
fun later f =
  let
    val said = Atomic.new NONE
    fun get () = case Atomic.get said of SOME s => s | NONE => (nap 1; get ())
  in ignore (Fiber.spawn (fn () => Atomic.set (said, SOME (why f)))); get end
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
fun write (fd, s) = ignore (IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s)))

(* two fibers, an end each; and whoever is neither goes on *)
val () =
  let
    val () = pipe 0
    val reader = later (fn () => let val fd = openf (name 0, FS.O_RDONLY) in read (fd, 10) before IO.close fd end)
    fun turns 0 = () | turns n = (nap 1; turns (n - 1))
    val () = turns 5
    val writer = later (fn () => let val fd = openf (name 0, FS.O_WRONLY) in write (fd, "met"); IO.close fd; "wrote" end)
  in say ("two ends: " ^ writer () ^ ", " ^ reader ()); gone 0 end

(* more readers than helpers make other calls, and then the writer of each *)
val () =
  let
    val n = 20
    val () = List.app pipe (upto n)
    val readers = List.map (fn i => later (fn () => let val s = TextIO.openIn (name i) in TextIO.inputAll s before TextIO.closeIn s end)) (upto n)
    val () = nap 20
    val found = if OS.Process.isSuccess (OS.Process.system "true") then "a command beside them" else "WRONG: no command"
    val writers = List.map (fn i => later (fn () => let val s = TextIO.openOut (name i) in TextIO.output (s, "line " ^ Int.toString i ^ "\n"); TextIO.closeOut s; "" end)) (upto n)
    val () = List.app (fn w => ignore (w ())) writers
    val right = ListPair.foldl (fn (r, i, k) => if r () = "line " ^ Int.toString i ^ "\n" then k + 1 else k) 0 (readers, upto n)
  in say (found ^ "; each to its own: " ^ Int.toString right); List.app gone (upto n) end

(* the same by a fiber that is bound to another thread, which sleeps meanwhile *)
val () =
  let
    val () = pipe 0
    val got = later (fn () => Fiber.bound (Fiber.Own, fn () => let val fd = openf (name 0, FS.O_RDONLY) in read (fd, 10) before IO.close fd end))
    val () = nap 5
    val fd = openf (name 0, FS.O_WRONLY)
  in write (fd, "there"); IO.close fd; say ("on a thread of its own: " ^ got ()); gone 0 end

(* The child of a fork has none of the parent's helpers, and makes its own: the
   open that waits is the parent's *)
val () =
  let
    val () = List.app pipe [0, 1]
    fun both i =
      let
        val r = later (fn () => let val fd = openf (name i, FS.O_RDONLY) in read (fd, 10) before IO.close fd end)
        val () = nap 5
      in (r, fn s => let val fd = openf (name i, FS.O_WRONLY) in write (fd, s); IO.close fd; r () end) end
    val {infd, outfd} = IO.pipe ()
    val (_, met) = both 0
    val pid = case Posix.Process.fork () of
                SOME pid => pid
              | NONE => (write (outfd, #2 (both 1) "its own"); Posix.Process.exit 0w0)
    val s = read (infd, 10)
    val _ = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
  in say ("beside a child: " ^ s ^ ", " ^ met "the parent"); IO.close infd; IO.close outfd; List.app gone [0, 1] end

(* a file is open at once, waits as it did, and stands where it did *)
val () =
  let
    val path = "namedpipes.file"
    fun shown fd = let val (flags, mode) = IO.getfl fd
                   in (if IO.O.anySet (IO.O.nonblock, flags) then "does not wait" else "waits")
                      ^ (if mode = IO.O_RDWR then ", both" else if mode = IO.O_RDONLY then ", to read" else ", to write")
                      ^ (if IO.O.anySet (IO.O.append, flags) then ", at the end" else "") end
    val fd = FS.createf (path, FS.O_RDWR, FS.O.trunc, FS.S.irwxu)
    val () = (write (fd, "one"); say ("a file: " ^ shown fd); IO.close fd)
    val fd = FS.openf (path, FS.O_WRONLY, FS.O.append)
    val () = (write (fd, "two"); say ("a file: " ^ shown fd); IO.close fd)
    val fd = FS.openf (path, FS.O_RDONLY, FS.O.nonblock)
    val () = (say ("a file: " ^ shown fd); IO.close fd)
    val s = TextIO.openAppend path
    val () = (TextIO.output (s, "three"); TextIO.closeOut s)
    val s = TextIO.openIn path
    val () = (say ("what is in it: " ^ TextIO.inputAll s); TextIO.closeIn s)
    val () = say ("there already: " ^ why (fn () => (ignore (FS.createf (path, FS.O_RDWR, FS.O.excl, FS.S.irwxu)); "made")))
    val () = OS.FileSys.remove path
    val () = say ("not there: " ^ why (fn () => (ignore (openf (path, FS.O_RDONLY)); "opened")))
    val () = say ("by TextIO: " ^ ((ignore (TextIO.openIn path); "opened") handle Io {cause = OS.SysErr (_, SOME e), ...} => "error " ^ OS.errorName e | e => exnName e))
    val () = say ("a directory to write: " ^ why (fn () => (ignore (openf (".", FS.O_WRONLY)); "opened")))
  in () end
(* what only a helper is told, since it might have waited *)
val () =
  let
    val path = "namedpipes.socket"
    val s = UnixSock.Strm.socket ()
    val () = Socket.bind (s, UnixSock.toAddr path)
    val () = say ("a socket: " ^ why (fn () => (ignore (openf (path, FS.O_RDWR)); "opened")))
  in Socket.close s; OS.FileSys.remove path end
