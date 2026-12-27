(* Interrupts that come to a fiber at the end of the program
   (lib/basis/runeexit.sml, runtime/fiber.c, fiber_ends_program): another
   fiber's takes nothing from what is written, and the user's ends the wait
   for a reader that never comes. Either way the end goes on, with the status
   that was asked for, and where the standard output itself is such a pipe the
   user's next one ends the process. Each case is a child of its own, which leaves by the
   end of the program or as the case says; exitcut.sml has the plainest. *)
structure IO = Posix.IO
structure FS = Posix.FileSys
structure P = Posix.Process
val stat = _prim "fiber_stat" : int -> int
val kill = _prim "posix_kill" : int * int -> int
val pid = _prim "posix_getpid" : unit -> int
val under_way = 10
val spawn = _prim "posix_spawn" : string * string list * string list * int * int list -> int
fun drain () = if stat 1 > 0 then (Fiber.yield (); drain ()) else ()
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
val big = again ("0123456789abcdef", 300000)
fun times (0, _) = () | times (n, f) = (f (); times (n - 1, f))
fun exits status = (OS.Process.exit status : unit) handle e => print ("raised " ^ exnName e ^ "\n")
(* a status that no other end has *)
fun leaves () = (Unix.exit 0w3 : unit) handle e => print ("raised " ^ exnName e ^ "\n")

(* a write to a pipe of the program's own under way: what a fiber does that
   reads it, saying so once that is more than the pipe leaves room for *)
fun writes () =
  let
    val {infd, outfd} = IO.pipe ()
    val out = TextIO.openOut ("/dev/fd/" ^ SysWord.fmt StringCvt.DEC (FS.fdToWord outfd))
    fun reads n =
      let val got = Word8Vector.length (IO.readVec (infd, 60000))
      in if n < 200000 andalso n + got >= 200000 then print "read\n" else (); if got = 0 then () else reads (n + got) end
    val _ = Fiber.spawn (fn () => TextIO.output (out, big))
    val () = drain ()
    (* or the case shows nothing *)
    val () = if stat under_way = 1 then () else P.exit 0w9
  in fn () => reads 0 end
(* a fiber that begins once the others wait, those at the end among them *)
fun later f = let val w : unit Fiber.wait ref = ref (Fiber.wait ())
                  val _ = Fiber.spawn (fn () => (w := Fiber.wait (); Fiber.park (!w); Fiber.yield (); drain (); f ()))
              in drain (); fn () => ignore (Fiber.unpark (!w, ())) end
fun interrupts (f, reads) () = (times (3, fn () => (Fiber.interrupt f; drain ())); reads ())
fun user () = (print "interrupted\n"; ignore (kill (pid (), 2)); Fiber.yield ())
(* again and again, from outside, until the process has gone; begun by what it
   gives, since a program that is started waits for the files too *)
fun users () =
  let
    val {infd, outfd} = IO.pipe ()
    val _ = spawn ("/bin/sh", ["sh", "-c", "read x; while kill -INT $PPID; do sleep 0.1; done 2> /dev/null"], [], 0, [SysWord.toInt (FS.fdToWord infd), ~1, ~1])
  in fn () => ignore (IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes "\n"))) end
fun ever () = Fiber.park (Fiber.wait () : unit Fiber.wait)

val cases : (string * (unit -> unit)) list =
  [("the last declaration", fn () => later (interrupts (Fiber.self (), writes ())) ()),
   ("exit", fn () => (later (interrupts (Fiber.self (), writes ())) (); exits OS.Process.failure)),
   (* each action is the program's, and an interrupt ends the one it comes in *)
   ("in an action", fn () =>
      (OS.Process.atExit (fn () => print "the first\n"); OS.Process.atExit (fn () => (ever (); print "WRONG\n"));
       later (interrupts (Fiber.self (), writes ())) (); exits OS.Process.failure)),
   ("the user's, the last declaration", fn () => (Runtime.catchInterrupt (); ignore (writes ()); later user ())),
   ("the user's, exit", fn () => (Runtime.catchInterrupt (); ignore (writes ()); later user (); exits OS.Process.failure)),
   ("the user's, masked", fn () =>
      (Runtime.catchInterrupt (); ignore (Runtime.maskInterrupt true); ignore (writes ()); later user (); exits OS.Process.failure)),
   (* which another fiber catches, that waits for something else or for the end *)
   ("the user's, another's", fn () =>
      (Runtime.catchInterrupt (); ignore (writes ()); later user (); ignore (Fiber.spawn leaves); ever ())),
   ("the user's, two at the end", fn () =>
      (Runtime.catchInterrupt (); ignore (writes ()); later user (); ignore (Fiber.spawn leaves); Fiber.yield (); leaves ())),
   ("the user's, in an action", fn () =>
      (Runtime.catchInterrupt (); OS.Process.atExit (fn () => print "the first\n"); OS.Process.atExit (fn () => (ever (); print "WRONG\n"));
       later user (); ignore (Fiber.spawn leaves); Fiber.yield (); leaves ())),
   ("the user's, nobody reads the standard output", fn () =>
      let
        val () = ignore (Runtime.catchInterrupt ())
        val {infd = _, outfd} = IO.pipe ()
        val () = (IO.dup2 {old = outfd, new = FS.stdout}; IO.close outfd)
        val asks = users ()
        val _ = Fiber.spawn (fn () => TextIO.output (TextIO.stdOut, big))
      in drain (); if stat under_way = 1 then () else P.exit 0w9; later asks (); exits OS.Process.success end)]

(* the child returns, and so comes to the end of the program *)
fun run [] = ()
  | run ((name, leave) :: rest) =
      let val {infd, outfd} = IO.pipe ()
      in
        case P.fork () of
          NONE => (IO.close infd; IO.dup2 {old = outfd, new = FS.stdout}; IO.close outfd; leave ())
        | SOME p =>
            let
              val () = IO.close outfd
              fun all got = case Byte.bytesToString (IO.readVec (infd, 60000)) of "" => got | s => all (got ^ s)
              val got = all ""
              val () = IO.close infd
              val status = case #2 (P.waitpid (P.W_CHILD p, [])) of
                             P.W_EXITED => "0" | P.W_EXITSTATUS w => Word8.toString w | P.W_SIGNALED _ => "a signal" | _ => "WRONG"
            in print (name ^ ": " ^ status ^ String.concat (List.map (fn s => ", " ^ s) (String.tokens (fn c => c = #"\n") got)) ^ "\n"); run rest end
      end
val () = run cases
