(* A place in a file beyond the numbers of an int is an error of the system's,
   OS.SysErr with overflow. The two seeks are each of a distance that an int
   holds, in a file system that lets a place be that far (Linux's
   /dev/shm); elsewhere there is nothing to ask. *)
val far = Position.fromInt (valOf Int.maxInt)
val path = "/dev/shm/rune-seek-far-" ^ SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
fun seek fd =
  if Posix.IO.lseek (fd, far, Posix.IO.SEEK_SET) <> far then "overflow"
  else Position.toString (Posix.IO.lseek (fd, 1, Posix.IO.SEEK_CUR))
val () =
  print ((case SOME (Posix.FileSys.creat (path, Posix.FileSys.S.irwxu)) handle OS.SysErr _ => NONE of
            NONE => "overflow"
          | SOME fd => (OS.FileSys.remove path; seek fd handle OS.SysErr (_, SOME e) => if e = Posix.Error.inval then "overflow" else OS.errorName e))
         ^ "\n")
