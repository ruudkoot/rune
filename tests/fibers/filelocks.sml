(* A lock of a file that another process holds (setlkw): a helper waits for it,
   and the other fibers run (docs/runtime.md, What fibers wait for outside). The
   other process is a child that does as it is told by a pipe, a letter at a
   time, and answers by another. *)
structure IO = Posix.IO
structure FS = Posix.FileSys
fun say s = print (s ^ "\n")
fun openf path = FS.openf (path, FS.O_RDWR, FS.O.flags [])
fun why f = (f ()) handle OS.SysErr (_, SOME e) => "error " ^ OS.errorName e | OS.SysErr (_, NONE) => "an error"
fun nap ms = OS.Process.sleep (Time.fromMilliseconds (Int.toLarge ms))
fun later f =
  let
    val said = Atomic.new NONE
    fun get () = case Atomic.get said of SOME s => s | NONE => (nap 1; get ())
  in ignore (Fiber.spawn (fn () => Atomic.set (said, SOME (why f)))); get end
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
fun write (fd, s) = ignore (IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s)))
fun range (start, len) = IO.FLock.flock {ltype = IO.F_WRLCK, whence = IO.SEEK_SET, start = start, len = len, pid = NONE}
fun none (start, len) = IO.FLock.flock {ltype = IO.F_UNLCK, whence = IO.SEEK_SET, start = start, len = len, pid = NONE}

val path = "filelocks.file"
val () = IO.close (FS.createf (path, FS.O_RDWR, FS.O.trunc, FS.S.irwxu))
val told = IO.pipe () and answers = IO.pipe ()
(* the child: l and u take and give back all but the first ten bytes; f and g
   wait for the first ten and give them back, and where the system tells the
   child of the deadlock it gives the others back and says e; t says whether it can have all but
   the first ten; h whether somebody has the byte 15 *)
fun child fd =
  let
    fun answer s = (write (#outfd answers, s); child fd)
    fun can lock = (ignore (IO.setlk (fd, lock)); "y") handle OS.SysErr _ => "n"
  in
    case read (#infd told, 1) of
      "l" => (ignore (IO.setlkw (fd, range (10, 0))); answer "l")
    | "u" => (ignore (IO.setlk (fd, none (10, 0))); answer "u")
    | "f" => answer ((ignore (IO.setlkw (fd, range (0, 10))); "f") handle OS.SysErr _ => (ignore (IO.setlk (fd, none (10, 0))); "e"))
    | "g" => (ignore (IO.setlk (fd, none (0, 10))); answer "g")
    | "t" => (case can (range (10, 0)) of "y" => (ignore (IO.setlk (fd, none (10, 0))); answer "y") | s => answer s)
    | "h" => answer (case IO.FLock.ltype (IO.getlk (fd, range (15, 1))) of IO.F_UNLCK => "n" | _ => "y")
    | _ => Posix.Process.exit 0w0
  end
val pid = case Posix.Process.fork () of
            NONE => (IO.close (#outfd told); IO.close (#infd answers); child (openf path))
          | SOME p => p
val () = (IO.close (#infd told); IO.close (#outfd answers))
fun tell s = write (#outfd told, s)
fun hear () = read (#infd answers, 1)
fun ask s = (tell s; hear ())
val fd = openf path

(* one waits, and the others go on *)
val () =
  let
    val _ = ask "l"
    val got = later (fn () => let val l = IO.setlkw (fd, range (10, 0))
                                   in "locked from " ^ Position.toString (IO.FLock.start l) ^ (if IO.FLock.whence l = IO.SEEK_SET then "" else " WRONG") end)
    fun turns 0 = () | turns n = (nap 1; turns (n - 1))
    val () = turns 5
    val _ = ask "u"
    val s = got ()
    val held = ask "t"
    val _ = IO.setlk (fd, none (10, 0))
  in say (s ^ "; the other has it: " ^ held ^ ", and then: " ^ ask "t") end

(* by a fiber that is bound to another thread, which sleeps meanwhile *)
val () =
  let
    val _ = ask "l"
    val got = later (fn () => Fiber.bound (Fiber.Own, fn () => (ignore (IO.setlkw (fd, range (10, 0))); "locked")))
    val () = nap 5
    val _ = ask "u"
    val s = got ()
    val _ = IO.setlk (fd, none (10, 0))
  in say ("on a thread of its own: " ^ s ^ ", free: " ^ ask "t") end

(* a child forked meanwhile, which waits for the same by itself: each has it once *)
val () =
  let
    val _ = ask "l"
    val got = later (fn () => (ignore (IO.setlkw (fd, range (10, 0))); "locked"))
    val () = nap 5
    val other = case Posix.Process.fork () of
                  NONE => (ignore (IO.setlkw (fd, range (10, 0))); Posix.Process.exit 0w0)
                | SOME p => p
    val () = nap 5
    val _ = ask "u"
    val s = got ()
    val held = ask "h"
    val _ = IO.setlk (fd, none (10, 0))
    val ended = case #2 (Posix.Process.waitpid (Posix.Process.W_CHILD other, [])) of Posix.Process.W_EXITED => "ended" | _ => "WRONG"
  in say ("beside another child: " ^ s ^ ", held: " ^ held ^ ", that one " ^ ended ^ ", free: " ^ ask "t") end

(* the descriptor closed by another fiber *)
val () =
  let
    val _ = ask "l"
    val other = openf path
    val said = later (fn () => (ignore (IO.setlkw (other, range (10, 0))); "locked"))
    val () = nap 5
    val () = IO.close other
    val s = said ()
    val _ = ask "u"
  in say ("closed: " ^ s ^ ", free: " ^ ask "t") end

(* the range is that of when it was asked for, wherever the descriptor is by the
   time that the lock comes *)
val () =
  let
    val _ = ask "l"
    val _ = IO.lseek (fd, 10, IO.SEEK_SET)
    val asks = Atomic.new false
    val wanted = IO.FLock.flock {ltype = IO.F_WRLCK, whence = IO.SEEK_CUR, start = 5, len = 1, pid = NONE}
    val got = later (fn () => let val l = (Atomic.set (asks, true); IO.setlkw (fd, wanted))
                                   in "locked from " ^ Position.toString (IO.FLock.start l) ^ (if IO.FLock.whence l = IO.SEEK_CUR then " on" else " WRONG") end)
    fun begun () = if Atomic.get asks then () else (nap 1; begun ())
    val () = (begun (); nap 20)   (* (nothing says that it waits; the descriptor is moved some time after it is about to) *)
    val _ = IO.lseek (fd, 0, IO.SEEK_SET)
    val _ = ask "u"
    val s = got ()
  in say (s ^ ": " ^ ask "h"); ignore (IO.setlk (fd, none (0, 0))) end

(* each waits for the other: the system says so to who asks last. That is to be
   this program: where the child was slower it is all done again, with more time *)
fun each ms =
  let
    val _ = ask "l"
    val _ = IO.setlk (fd, range (0, 10))
    val () = tell "f"
    val () = nap ms
    val said = later (fn () => (ignore (IO.setlkw (fd, range (10, 0))); "locked"))
    val s = said ()
    val _ = IO.setlk (fd, none (0, 10))
  in
    case hear () of
      "e" => (ignore (IO.setlk (fd, none (0, 0))); each (2 * ms + 1))
    | c => say ("each for the other: " ^ s ^ ", " ^ c ^ ask "g" ^ ask "u")
  end
val () = each 50

val () = (tell "x"; ignore (Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])); OS.FileSys.remove path)
