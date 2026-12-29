(* An interrupt ends the call of the system's that a helper waits in for a fiber
   (docs/runtime.md, What a helper does): no reader is left at a pipe that has a
   name, and no lock comes later. Where the system has nothing by which a helper
   can be told, as an emulator may not, it is left in its call, so this is of
   systems that have it. *)
exception Cut
structure IO = Posix.IO
structure FS = Posix.FileSys
fun say s = print (s ^ "\n")
fun why f = (f ()) handle OS.SysErr (_, SOME e) => "error " ^ OS.errorName e | OS.SysErr (_, NONE) => "an error" | Cut => "cut"
fun nap ms = OS.Process.sleep (Time.fromMilliseconds (Int.toLarge ms))
(* f in a fiber of its own: that, and what waits for what it gives *)
fun begun f =
  let
    val said = Atomic.new NONE
    fun get () = case Atomic.get said of SOME s => s | NONE => (nap 1; get ())
  in ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (fn () => Atomic.set (said, SOME (why f)), Fail "blocked"), get) end
val interrupt = _prim "fiber_interrupt" : unit ref * exn -> unit
fun cut (f, said) = (interrupt (f, Cut); said ())
(* the same by a fiber that is bound to another thread, which sleeps meanwhile *)
fun there f = begun (fn () => Fiber.bound (Fiber.Own, f)) before nap 5
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
fun write (fd, s) = ignore (IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s)))
(* how many of ten do as they should, interrupted at once, after a while and later *)
fun ten f = Int.toString (List.foldl (fn (i, k) => if f (fn () => if i mod 3 = 0 then () else nap (i mod 3 * 3)) i then k + 1 else k) 0 (List.tabulate (10, fn i => i)))

val name = "cutcalls.pipe"
val () = FS.mkfifo (name, FS.S.irwxu)
fun opens mode () = (IO.close (FS.openf (name, mode, FS.O.flags [])); "opened")
fun nobody () = why (fn () => (IO.close (FS.openf (name, FS.O_WRONLY, FS.O.nonblock)); "somebody"))
val () = say ("a pipe: " ^ ten (fn wait => fn i =>
  let
    val it = begun (opens (if i mod 2 = 0 then FS.O_RDONLY else FS.O_WRONLY))
    val () = wait ()
    val s = cut it
  in s = "cut" andalso nobody () = "error nxio" orelse (say ("WRONG: " ^ s); false) end))
val () = say ("on a thread of its own: " ^ cut (there (opens FS.O_RDONLY)) ^ ", " ^ nobody ())
(* The child of a fork, which comes while the helper waits, has nothing of what
   it opens *)
val () =
  let
    val {infd, outfd} = IO.pipe ()
    val it = begun (opens FS.O_RDONLY)
    val () = nap 5
    val pid = case Posix.Process.fork () of
                NONE => (IO.close outfd; ignore (read (infd, 1)); Posix.Process.exit 0w0)
              | SOME pid => pid
    val s = cut it
  in
    say ("beside a child: " ^ s ^ ", " ^ nobody ());
    IO.close outfd; IO.close infd;
    ignore (Posix.Process.waitpid (Posix.Process.W_CHILD pid, []))
  end
(* and it can be waited for again *)
val () =
  let
    val (_, got) = begun (fn () => let val fd = FS.openf (name, FS.O_RDONLY, FS.O.flags []) in read (fd, 10) before IO.close fd end)
    val fd = FS.openf (name, FS.O_WRONLY, FS.O.flags [])
  in write (fd, "after"); IO.close fd; say ("and then: " ^ got ()); OS.FileSys.remove name end

(* the locks of a child, which takes the file but for its first ten bytes (l),
   gives it back (u), and says whether it can have it (t) and whether another
   has the byte 5 (h) *)
val name = "cutcalls.file"
fun range (kind, start, len) = IO.FLock.flock {ltype = kind, whence = IO.SEEK_SET, start = start, len = len, pid = NONE}
val rest = range (IO.F_WRLCK, 10, 0) and free = range (IO.F_UNLCK, 10, 0)
val told = IO.pipe () and answers = IO.pipe ()
fun child fd =
  let
    fun answer s = (write (#outfd answers, s); child fd)
  in
    case read (#infd told, 1) of
      "l" => (ignore (IO.setlkw (fd, rest)); answer "l")
    | "u" => (ignore (IO.setlk (fd, free)); answer "u")
    | "t" => answer (case why (fn () => (ignore (IO.setlk (fd, rest)); ignore (IO.setlk (fd, free)); "y")) of "y" => "y" | _ => "n")
    | "h" => answer (case IO.FLock.ltype (IO.getlk (fd, range (IO.F_WRLCK, 5, 1))) of IO.F_UNLCK => "n" | _ => "y")
    | _ => Posix.Process.exit 0w0
  end
fun opened () = FS.createf (name, FS.O_RDWR, FS.O.flags [], FS.S.irwxu)
val pid = case Posix.Process.fork () of
            NONE => (IO.close (#outfd told); IO.close (#infd answers); child (opened ()))
          | SOME p => p
val () = (IO.close (#infd told); IO.close (#outfd answers))
fun ask s = (write (#outfd told, s); read (#infd answers, 1))
val fd = opened ()
fun locks () = (ignore (IO.setlkw (fd, rest)); "locked")
val () = say ("a lock: " ^ ten (fn wait => fn _ =>
  let
    val _ = ask "l"
    val it = begun locks
    val () = wait ()
    val s = cut it
    val _ = ask "u"
    val () = nap 2
  in s = "cut" andalso ask "t" = "y" orelse (say ("WRONG: " ^ s); false) end))
val () = let val _ = ask "l" val s = cut (there locks) val _ = ask "u" in say ("on a thread of its own: " ^ s ^ ", free: " ^ ask "t") end
(* What it has of the range already it keeps, whether it waits by then or not *)
val () =
  let
    val _ = ask "l"
    val _ = IO.setlk (fd, range (IO.F_WRLCK, 0, 10))
    val const = _prim "posix_const" : string -> int
    val all = (SysWord.toInt (FS.fdToWord fd), const "F_SETLKW", const "F_WRLCK", 0, 0, 0)
    val me = (_prim "fiber_self" : unit -> unit ref) ()
    val before' = (interrupt (me, Cut); ignore ((_prim "posix_lock" : int * int * int * int * int * int -> int list) all); "locked") handle Cut => "cut"
    val had = ask "h"
    val it = begun (fn () => (ignore (IO.setlkw (fd, range (IO.F_WRLCK, 0, 0))); "locked"))
    val () = nap 5
    val s = cut it
  in say ("what it had: " ^ before' ^ ", " ^ had ^ "; " ^ s ^ ", " ^ ask "h") end
val () = (write (#outfd told, "x"); ignore (Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])); OS.FileSys.remove name)
