(* Children (posix_waitpid; runtime/prims.c) by the shell of whatever system
   this is: the fiber that waits for one waits alone. What POSIX has beside
   that is in children.sml. *)
val stat = _prim "fiber_stat" : int -> int
val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
val spawn = _prim "posix_spawn" : string * string list * string list * int * int list -> int
structure IO = Posix.IO
structure P = Posix.Process
fun say s = print (s ^ "\n")
val posix = OS.FileSys.access ("/bin/sh", [])
fun child (command, stdin) =
  let
    val shell = if posix then "/bin/sh" else valOf (OS.Process.getEnv "ComSpec")
    val args = if posix then ["sh", "-c", command] else ["cmd", "/c", command]
  in P.wordToPid (SysWord.fromInt (spawn (shell, args, Posix.ProcEnv.environ (), 0, [stdin, ~1, ~1]))) end
fun ended pid =
  case P.waitpid (P.W_CHILD pid, []) of
    (_, P.W_EXITED) => "0"
  | (_, P.W_EXITSTATUS n) => Word8.fmt StringCvt.DEC n
  | _ => "otherwise"

val heard = ref ""
fun note s = heard := !heard ^ s
(* one that ends when it is told to *)
val {infd, outfd} = IO.pipe ()
val () = IO.setfd (outfd, IO.FD.cloexec)
val told = child (if posix then "read line; exit 3" else "set /p line= & exit 3", SysWord.toInt (Posix.FileSys.fdToWord infd))
val _ = Fiber.spawn (fn () => note (", and the one told: " ^ ended told))
val () = drain ()
val () = say (Int.toString (stat outside) ^ " waits")

(* and five that end by themselves meanwhile *)
val pids = List.tabulate (5, fn i => child ("exit " ^ Int.toString i, ~1))
val got = List.map (fn pid => let val r = ref "" in ignore (Fiber.spawn (fn () => r := ended pid)); r end) pids
fun until p = if p () then () else (OS.Process.sleep (Time.fromMilliseconds 5); until p)
val () = until (fn () => List.all (fn r => !r <> "") got)
val () = note ("the others: " ^ String.concatWith " " (List.map ! got))
val () = say (Int.toString (stat outside) ^ " waits")
val _ = IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes "go\n"))
val () = until (fn () => String.isSubstring "told" (!heard))
val () = say (!heard)
val () = List.app IO.close [infd, outfd]
(* the wait of Windows' own (Windows.reap), which gives all of the code that a
   child ended with; elsewhere the one of POSIX in its place *)
val reap = _prim "win_wait" : int -> int list
fun reaped pid =
  if posix then ended pid
  else case reap (SysWord.toInt (P.pidToWord pid)) of [n] => Int.toString n | _ => "otherwise"
val {infd, outfd} = IO.pipe ()
val () = IO.setfd (outfd, IO.FD.cloexec)
val told = child (if posix then "read line; exit 4" else "set /p line= & exit 4", SysWord.toInt (Posix.FileSys.fdToWord infd))
val heard = ref ""
val _ = Fiber.spawn (fn () => heard := reaped told)
val () = drain ()
val () = say (Int.toString (stat outside) ^ " waits")
val _ = IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes "go\n"))
val () = until (fn () => !heard <> "")
val () = say ("and by Windows' own: " ^ !heard)
val () = List.app IO.close [infd, outfd]
