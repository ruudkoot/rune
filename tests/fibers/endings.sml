(* The end of a run whose files are not written yet, where who reads one is
   another fiber (runtime/files.c, files_last): after the program's last
   declaration and OS.Process.exit the others go on until what the files had
   been given by then has gone; an uncaught exception or a fatal error waits
   for no fiber, and ends all the same. The program has no fibers itself:
   each case is a child of its own, which leaves by the end of the program or
   as the case says. *)
structure IO = Posix.IO
structure FS = Posix.FileSys
structure P = Posix.Process
val stat = _prim "fiber_stat" : int -> int
fun drain () = if stat 1 > 0 then (Fiber.yield (); drain ()) else ()
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
val big = again ("0123456789abcdef", 300000)

(* a stream on a pipe of the program's own, one fiber in the middle of a write
   to it, and one that reads it once it is told: it says when it has read more
   than the pipe leaves room for, and before the write could be over *)
fun inside () =
  let
    val {infd, outfd} = IO.pipe ()
    val out = TextIO.openOut ("/dev/fd/" ^ SysWord.fmt StringCvt.DEC (FS.fdToWord outfd))
    val go : unit Fiber.wait ref = ref (Fiber.wait ())
    fun reads n =
      let val got = Word8Vector.length (IO.readVec (infd, 60000))
      in if n < 150000 andalso n + got >= 150000 then print "read" else (); if got = 0 then () else reads (n + got) end
    val _ = Fiber.spawn (fn () => TextIO.output (out, big))
    val _ = Fiber.spawn (fn () => (go := Fiber.wait (); Fiber.park (!go); reads 0))
    val () = drain ()
    (* the write is under way, or the case shows nothing *)
    val () = if stat 10 = 1 then () else P.exit 0w9
  in ignore (Fiber.unpark (!go, ())) end
(* one that writes for as long as it is let, to a reader outside *)
fun without () =
  let
    val out = TextIO.openOut "/dev/fd/1"
    fun writes () = (TextIO.output (out, big); writes ())
    (* until it is in the middle of a write: the parent reads meanwhile, and a worker may hear of the end of one at any time *)
    fun waits 0 = P.exit 0w9
      | waits k = if stat 10 = 1 then () else (Fiber.yield (); waits (k - 1))
  in ignore (Fiber.spawn writes); drain (); waits 1000000 end

(* what is no wait, given a value *)
fun fatal () = ignore ((_prim "fiber_wait_unpark" : unit ref * unit -> bool) (ref (), ()))
val cases : (string * (unit -> unit)) list =
  [("the last declaration", inside),
   ("exit", fn () => (inside (); OS.Process.exit OS.Process.success)),
   ("exit by an action", fn () => (inside (); OS.Process.atExit (fn () => OS.Process.exit OS.Process.failure))),
   ("an exception", fn () => (inside (); raise Fail "nobody handles this")),
   ("a fatal error", fn () => (inside (); fatal ())),
   ("the last declaration, one writes without end", without),
   ("an exception, one writes without end", fn () => (without (); raise Fail "nobody handles this"))]

(* the child returns, and so comes to the end of the program *)
fun run [] = ()
  | run ((name, leave) :: rest) =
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
            in leave () end
        | SOME pid =>
            let
              val () = IO.close outfd
              fun all got = case Byte.bytesToString (IO.readVec (infd, 60000)) of "" => got | s => all (if size got > 100 then got else got ^ s)
              val got = all ""
              val () = IO.close infd
              val status = case #2 (P.waitpid (P.W_CHILD pid, [])) of P.W_EXITED => "0" | P.W_EXITSTATUS w => Word8.toString w | _ => "WRONG"
              val said = if size got > 100 then "much" else if String.isPrefix "an exception" name orelse String.isPrefix "a fatal" name then "ended" else got
            in print (name ^ ": " ^ status ^ " " ^ said ^ "\n"); run rest end
      end
val () = run cases
