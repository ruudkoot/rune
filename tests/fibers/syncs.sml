(* A fiber that waits until what it wrote to a file is on the disk
   (Posix.IO.fsync) waits alone (docs/runtime.md, What fibers wait for
   outside): the others run meanwhile. Under the deterministic schedule it
   waits in place, and so it does where the system has neither a ring nor
   epoll; and of what is no disk (tmpfs) nobody waits. *)
structure FS = Posix.FileSys
structure IO = Posix.IO
fun say s = print (s ^ "\n")
fun right b = if b then "right" else "WRONG"
val files = List.tabulate (12, fn i => "syncs." ^ Int.toString i)
val some = CharVector.tabulate (9000, fn i => Char.chr (97 + i mod 26))
fun kept p =
  let val fd = FS.createf (p, FS.O_RDWR, FS.O.trunc, FS.S.flags [FS.S.irusr, FS.S.iwusr])
      val _ = IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes some))
      val () = IO.fsync fd
      val _ = IO.lseek (fd, 0, IO.SEEK_SET)
  in Byte.bytesToString (IO.readVec (fd, 10000)) = some before IO.close fd end

(* One fiber keeps the files one by one, and the other counts its turns: where
   the wait is the worker's it has at most one between two of them *)
val said = Atomic.new NONE
val _ = Fiber.spawn (fn () => Atomic.set (said, SOME (List.all kept files)))
fun turns n = case Atomic.get said of SOME ok => (ok, n) | NONE => (Fiber.yield (); turns (n + 1))
val (ok, n) = turns 0
fun file p = let val f = TextIO.openIn p val s = TextIO.inputAll f in TextIO.closeIn f; s end handle _ => ""
fun output cmd = (ignore (OS.Process.system (cmd ^ " > syncs.said 2>/dev/null")); file "syncs.said" before OS.FileSys.remove "syncs.said")
val fixed = String.isSubstring "--slice" (file "/proc/self/cmdline") orelse String.isSubstring "--slice" (Option.getOpt (OS.Process.getEnv "RUNEVM_OPTIONS", ""))
val kind = output "stat -f -c %T ."
val disk = kind <> "" andalso not (List.exists (fn t => kind = t ^ "\n") ["tmpfs", "ramfs", "v9fs"])
fun waits () =
  let
    val d = FS.opendir "/proc/self/fd"
    fun go found = case FS.readdir d of
        NONE => found
      | SOME n => go (found orelse (case FS.readlink ("/proc/self/fd/" ^ n) of "anon_inode:[io_uring]" => true | "anon_inode:[eventpoll]" => true | _ => false) handle OS.SysErr _ => found)
  in go false before FS.closedir d end handle OS.SysErr _ => false
val () = say ("what is kept: " ^ right ok)
val () = say ("others run meanwhile: " ^ right (fixed orelse not disk orelse not (waits ()) orelse n > 3 * length files))
val () =
  let
    val {infd, outfd} = IO.pipe ()
    val s = (IO.fsync infd; "WRONG") handle OS.SysErr (_, e) => right (e = SOME Posix.Error.inval)
  in say ("of a pipe there is nothing to keep: " ^ s); IO.close infd; IO.close outfd end
val () = List.app OS.FileSys.remove files
