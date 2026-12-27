(* What a file has under way when the program leaves it (runtime/files.c): at
   every end of a run, before a fork and before another program takes the
   process, what fibers gave a file and it has not written is written first,
   once and in order, however slowly it is read. The program has no fibers
   itself: each case is a child of its own, whose output it reads slowly. *)
structure IO = Posix.IO
structure FS = Posix.FileSys
structure P = Posix.Process
val stat = _prim "fiber_stat" : int -> int
fun drain () = if stat 1 > 0 then (Fiber.yield (); drain ()) else ()
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
val big = again ("0123456789abcdef", 300000)
val nap = Time.fromMilliseconds 200

(* a child that writes by f and then leaves by g, and what is read of it *)
fun child (name, f, g) =
  let
    val {infd, outfd} = IO.pipe ()
  in
    case P.fork () of
      NONE =>
        let
          val () = IO.close infd
          val null = FS.openf ("/dev/null", FS.O_WRONLY, FS.O.flags [])
          val () = IO.dup2 {old = null, new = FS.stderr}
          val () = IO.dup2 {old = outfd, new = FS.stdout}
          val () = IO.close outfd
          val out = f ()
          val _ = Fiber.spawn (fn () => TextIO.output (out, big))
          val _ = Fiber.spawn (fn () => (TextIO.output (out, "behind\n"); TextIO.flushOut out))
          val () = drain ()
          (* one is under way, or the case shows nothing *)
          val () = if stat 10 = 1 then () else P.exit 0w9
        in g (); OS.Process.exit OS.Process.success end
    | SOME pid =>
        let
          val () = IO.close outfd
          val () = OS.Process.sleep nap
          fun all got = case Byte.bytesToString (IO.readVec (infd, 60000)) of "" => String.concat (List.rev got) | s => all (s :: got)
          val got = all []
          val () = IO.close infd
          val status = case #2 (P.waitpid (P.W_CHILD pid, [])) of P.W_EXITED => "0" | P.W_EXITSTATUS w => Word8.toString w | _ => "WRONG"
          (* what comes after the first fiber's *)
          val rest = if String.isPrefix big got then String.toString (String.extract (got, size big, NONE)) else "WRONG: " ^ Int.toString (size got)
        in print (name ^ ": " ^ status ^ " \"" ^ rest ^ "\"\n") end
  end

fun standard () = TextIO.stdOut
(* a stream on a file of its own, which has a buffer in the heap, and a lock:
   the second fiber waits for the first, and has written nothing yet where the
   program does not go on *)
fun own () = TextIO.openOut "/dev/fd/1"
val ways : (string * (unit -> unit)) list =
  [("exit", fn () => ()),
   ("an exception", fn () => raise Fail "nobody handles this"),
   ("a deadlock", fn () => Fiber.park (Fiber.wait () : unit Fiber.wait)),
   ("fork", fn () =>
      case P.fork () of
        NONE => OS.Process.exit OS.Process.success
      (* (a child that is over already is not waited for) *)
      | SOME pid => (ignore (P.waitpid (P.W_CHILD pid, [])); drain ())),
   ("exec", fn () => P.exec ("/bin/echo", ["echo", "after"])),
   ("an image", fn () => ignore (Runtime.save "/dev/null") handle _ => ())]
val () = List.app (fn (name, leave) => child (name, standard, leave)) ways
val () = List.app (fn (name, leave) => child (name ^ ", of its own", own, leave)) ways
