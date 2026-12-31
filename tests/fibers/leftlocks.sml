(* A lock that a helper waits for where nothing can end its call (docs/runtime.md,
   What a helper does): the fiber is interrupted all the same, and the lock,
   which comes later, is given back. So it is where somebody has the signal for
   that already: the program begins again by a shell that ignores it. *)
exception Cut
structure IO = Posix.IO
structure FS = Posix.FileSys
fun say s = print (s ^ "\n")
val () =
  case OS.Process.getEnv "LEFTLOCKS" of
    SOME _ => ()
  | NONE =>
      let
        val f = TextIO.openIn "/proc/self/cmdline"
        val command = String.tokens (fn c => c = #"\000") (TextIO.inputAll f)
      in
        TextIO.closeIn f;
        Posix.Process.exece ("/bin/sh", ["sh", "-c", "trap '' 62; exec \"$@\"", "sh"] @ command, "LEFTLOCKS=1" :: Posix.ProcEnv.environ ())
      end

fun nap ms = OS.Process.sleep (Time.fromMilliseconds (Int.toLarge ms))
fun begun f =
  let
    val said = Atomic.new NONE
    fun get () = case Atomic.get said of SOME s => s | NONE => (nap 1; get ())
  in ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (fn () => Atomic.set (said, SOME (f () handle Cut => "cut")), Fail "blocked"), get) end
val interrupt = _prim "fiber_interrupt" : unit ref * exn -> unit
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
fun write (fd, s) = ignore (IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s)))

(* ten bytes of a file, each with a lock of its own, which a child has (l), gives
   back (u), and takes one after another as soon as each is free (t) *)
val name = "leftlocks.file"
val bytes = List.tabulate (10, fn i => i)
fun range (kind, start, len) = IO.FLock.flock {ltype = kind, whence = IO.SEEK_SET, start = Position.fromInt start, len = Position.fromInt len, pid = NONE}
val told = IO.pipe () and answers = IO.pipe ()
val fd = FS.createf (name, FS.O_RDWR, FS.O.flags [], FS.S.irwxu)
val () = OS.FileSys.remove name
fun child () =
  let
    fun answer s = (write (#outfd answers, s); child ())
    fun got (i, 0) = false
      | got (i, n) = (ignore (IO.setlk (fd, range (IO.F_WRLCK, i, 1))); true) handle OS.SysErr _ => (nap 5; got (i, n - 1))
  in
    case read (#infd told, 1) of
      "l" => (ignore (IO.setlkw (fd, range (IO.F_WRLCK, 0, 10))); answer "l")
    | "u" => (ignore (IO.setlk (fd, range (IO.F_UNLCK, 0, 10))); answer "u")
    | "t" => answer (Int.toString (List.length (List.filter (fn i => got (i, 1000)) bytes)))
    | _ => Posix.Process.exit 0w0
  end
val () = case Posix.Process.fork () of
           NONE => (IO.close (#outfd told); IO.close (#infd answers); child ())
         | SOME _ => ()
val () = (IO.close (#infd told); IO.close (#outfd answers))
fun ask s = (write (#outfd told, s); read (#infd answers, 2))
fun waits i = begun (fn () => (ignore (IO.setlkw (fd, range (IO.F_WRLCK, i, 1))); "locked"))

val _ = ask "l"
val them = List.map waits bytes
val () = nap 10
val () = List.app (fn (f, _) => interrupt (f, Cut)) them
val () = say ("interrupted: " ^ String.concatWith " " (List.map (fn (_, said) => said ()) them))
val _ = ask "u"
val () = nap 50
val () = say ("free: " ^ ask "t")
(* one is left in a helper as the program ends, which waits for none *)
val (f, said) = waits 0
val () = nap 10
val () = interrupt (f, Cut)
val () = say ("and at the end: " ^ said ())
